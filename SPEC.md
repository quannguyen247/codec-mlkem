# ML-KEM Codec Specification

## 1. Document status

This document is the normative functional and integration specification for the
RTL in `Implementation/rtl/`. The RTL is the implementation source of truth;
an inconsistency between this document and released RTL is a defect that shall
be resolved before signoff.

The terms **shall**, **shall not**, **should**, **may**, **TBD**, and
**UNVERIFIED** distinguish requirements, recommendations, permitted choices,
open decisions, and claims lacking current evidence.

Related documents:

- [Verification Plan](docs/VERIFICATION_PLAN.md)
- [Implementation Signoff Plan](docs/IMPLEMENTATION_SIGNOFF.md)

## 2. Scope

The repository implements four standalone ML-KEM codec blocks:

| Module | Function | Clocked |
| --- | --- | --- |
| `compress_d` | Coefficient compression | No |
| `decompress_d` | Coefficient decompression | No |
| `byte_encode_d` | Stream 256 values into a byte string | Yes |
| `byte_decode_d` | Stream a byte string into 256 values | Yes |

The implementation uses `q = 3329`, 12-bit coefficient/value ports, a 4-bit
runtime `d`, 256 values per streaming transaction, and a 24-bit packing buffer.
Supported `d` values are `1`, `4`, `5`, `10`, `11`, and `12`.

### 2.1 Non-goals

The repository does not provide:

- a complete ML-KEM implementation or FIPS 203 validation;
- polynomial storage, DMA, AXI, APB, register, interrupt, or board wrappers;
- clock-domain crossing logic;
- authentication, access control, key zeroization, masking, redundancy, or
  fault-injection countermeasures;
- a fixed FPGA or ASIC implementation result.

## 3. Normative references

1. NIST FIPS 203, *Module-Lattice-Based Key-Encapsulation Mechanism Standard*.
2. IEEE 1800, *SystemVerilog Language Reference Manual*.
3. IEEE 1800.2, *Universal Verification Methodology Language Reference Manual*,
   for the planned verification environment.

FIPS 203 defines the target algorithmic behavior. This repository has not been
validated by NIST and shall not be described as a FIPS-validated module.

## 4. Representation and algorithm mapping

### 4.1 Integer representation

- All coefficient and encoded-value ports are unsigned binary values.
- `coefficient_in`, `compressed_in`, `compressed_out`, and `coefficient_out`
  are 12 bits.
- For any 12-bit input `x`, `codec_reduce_q(x)` returns `x` when `x < 3329`
  and `x - 3329` otherwise. Since `x < 4096 < 2q`, this is `x mod q`.
- For `d < 12`, only the least-significant `d` bits of an encoded value are
  significant.

### 4.2 Compression

For supported `d < 12`, `compress_d` shall compute:

```text
xq = coefficient_in mod q
y  = floor(((xq * 2^d) + floor(q/2)) / q) mod 2^d
```

The RTL implements multiplication by `2^d` as a shift and division by the
constant `3329` with Verilog `/`. For `d = 12`, the module shall return
`coefficient_in mod q`. The `d = 12` path is an implementation convenience for
an uncompressed coefficient representation; no claim is made that
`Compress_12` is a separately required FIPS 203 primitive.

### 4.3 Decompression

For supported `d < 12`, `decompress_d` shall compute:

```text
y  = compressed_in mod 2^d
x' = floor(((q * y) + 2^(d-1)) / 2^d)
```

The RTL realizes `q * y` as shifts and additions. For `d = 12`, the output
shall be `compressed_in mod q`.

### 4.4 Byte encoding and decoding

`byte_encode_d` maps an ordered input sequence `F[0]` through `F[255]` to
exactly `32*d` bytes. For each value, only its least-significant `d` bits are
packed. Bits are consumed least-significant bit first; the low eight buffered
bits form the next output byte. This matches the bit ordering of FIPS 203
`ByteEncode_d`.

`byte_decode_d` performs the inverse bit unpacking and emits 256 values. For
`d < 12`, each output is in `[0, 2^d-1]`. For `d = 12`, each unpacked 12-bit
value is reduced modulo `q`; therefore non-canonical 12-bit encodings are
accepted and canonicalized rather than rejected.

If a higher-level input check must detect an unpacked 12-bit value greater than
or equal to `q`, it shall inspect the raw value before this module's reduction
or use separate checking logic. `output_value` cannot distinguish such an input
from its reduced result.

No byte-array address convention beyond stream order is defined. An integration
wrapper that writes bytes to wider words shall specify its own lane and memory
endianness.

## 5. Requirements

| ID | Normative requirement |
| --- | --- |
| `CDC-FUNC-001` | All modules shall use `q = 3329` and the widths defined in `codec_defs.vh`. |
| `CDC-FUNC-002` | Only `d = 1, 4, 5, 10, 11, 12` shall be reported as supported. |
| `CDC-CMP-001` | `compress_d` shall implement Section 4.2 for every 12-bit `coefficient_in`. |
| `CDC-DCM-001` | `decompress_d` shall implement Section 4.3 for every 12-bit `compressed_in`. |
| `CDC-ENC-001` | A successful encoder transaction shall accept exactly 256 values and emit exactly `32*d` bytes. |
| `CDC-DEC-001` | A successful decoder transaction shall accept exactly `32*d` bytes and emit exactly 256 values. |
| `CDC-BIT-001` | Stream packing and unpacking shall use the ordering in Section 4.4. |
| `CDC-IF-001` | A transfer shall occur only on a rising edge for which both `valid` and `ready` are high. |
| `CDC-IF-002` | Output payload and `output_valid` shall remain stable while `output_valid=1` and `output_ready=0`. |
| `CDC-CTL-001` | `d` shall be sampled when `start` is sampled high in `ST_IDLE` and shall remain fixed for that transaction. |
| `CDC-CTL-002` | `start` sampled outside `ST_IDLE` shall not alter the active transaction. |
| `CDC-DON-001` | `done` shall be high for the single `ST_DONE` or `ST_ERROR` cycle and low after return to `ST_IDLE`. |
| `CDC-ERR-001` | Unsupported `d` shall produce a one-cycle terminal response with `done=1` and `error=1`, without a stream transfer. |
| `CDC-ERR-002` | For unsupported `d`, combinational modules shall deassert `supported` and drive their data output to zero. |
| `CDC-RST-001` | `rst_n` shall be an active-low synchronous reset sampled on `posedge clk`. |
| `CDC-RST-002` | A sampled reset shall return a streaming module to `ST_IDLE` and clear its latched `d`, buffer, and counters. |
| `CDC-INT-001` | Integrators shall not assume an AXI-compatible protocol; the interfaces are native ready/valid streams. |
| `CDC-SEC-001` | Project documentation shall not claim FIPS validation or side-channel/fault resistance without separate evidence. |

## 6. Interfaces

### 6.1 `compress_d`

| Port | Dir. | Width | Semantics |
| --- | --- | ---: | --- |
| `d` | In | 4 | Runtime compression width |
| `coefficient_in` | In | 12 | Unsigned coefficient input |
| `compressed_out` | Out | 12 | Zero-extended compressed value |
| `supported` | Out | 1 | High exactly for the supported `d` values |

This module is purely combinational. Input and output timing constraints belong
to the enclosing design.

### 6.2 `decompress_d`

| Port | Dir. | Width | Semantics |
| --- | --- | ---: | --- |
| `d` | In | 4 | Runtime decompression width |
| `compressed_in` | In | 12 | Encoded value; high bits are masked for `d < 12` |
| `coefficient_out` | Out | 12 | Decompressed coefficient |
| `supported` | Out | 1 | High exactly for the supported `d` values |

This module is purely combinational.

### 6.3 `byte_encode_d`

| Port | Dir. | Width | Semantics |
| --- | --- | ---: | --- |
| `clk` | In | 1 | Transaction clock |
| `rst_n` | In | 1 | Active-low synchronous reset |
| `d` | In | 4 | Width sampled with `start` in idle |
| `input_valid` | In | 1 | `input_value` is valid |
| `input_value` | In | 12 | Next value in coefficient order |
| `input_ready` | Out | 1 | Encoder can accept one value |
| `output_ready` | In | 1 | Consumer can accept one byte |
| `output_valid` | Out | 1 | `output_byte` is valid |
| `output_byte` | Out | 8 | Next encoded byte |
| `start` | In | 1 | Starts one 256-value transaction when idle |
| `done` | Out | 1 | One-cycle terminal indication |
| `error` | Out | 1 | High with `done` for unsupported `d` |

### 6.4 `byte_decode_d`

| Port | Dir. | Width | Semantics |
| --- | --- | ---: | --- |
| `clk` | In | 1 | Transaction clock |
| `rst_n` | In | 1 | Active-low synchronous reset |
| `d` | In | 4 | Width sampled with `start` in idle |
| `input_valid` | In | 1 | `input_byte` is valid |
| `input_byte` | In | 8 | Next byte in encoded stream order |
| `input_ready` | Out | 1 | Decoder can accept one byte |
| `output_ready` | In | 1 | Consumer can accept one value |
| `output_valid` | Out | 1 | `output_value` is valid |
| `output_value` | Out | 12 | Next decoded value |
| `start` | In | 1 | Starts one encoded-polynomial transaction when idle |
| `done` | Out | 1 | One-cycle terminal indication |
| `error` | Out | 1 | High with `done` for unsupported `d` |

### 6.5 Protocol rules

The producer shall hold an input payload stable while asserting its valid until
the corresponding ready is observed high. The consumer may apply arbitrary
backpressure. The modules allow input and output transfers on the same edge.

`start` is a request, not a ready/valid channel. Integration shall pulse it or
otherwise ensure it is sampled only once per intended transaction. Holding
`start` high through return to idle can start another transaction.

## 7. Microarchitecture

The combinational blocks use helper functions from `codec_funcs.vh`.
`compress_d` contains a 24-bit numerator and constant division. `decompress_d`
contains a 24-bit shift/add product and rounding term.

Each streaming block contains:

- one-hot states `ST_IDLE`, `ST_RUN`, `ST_DONE`, and `ST_ERROR`;
- a latched `d`;
- a 24-bit LSB-first bit buffer;
- a 6-bit buffered-bit count;
- 9-bit input/output counters;
- a 9-bit encoded-byte count.

There are no inferred arrays, explicit RAM primitives, FIFOs, or clock gates in
the source. Synthesis may map arithmetic, especially constant division, to LUTs,
carry chains, or DSP resources; mapping is tool and constraint dependent and is
**UNVERIFIED**.

## 8. Performance contract

For a successful transaction:

```text
Nvalues = 256
Nbytes  = 256*d/8 = 32*d
```

At most one value and one byte transfer can occur per cycle on their respective
interfaces. Completion latency is variable because either side may stall and
because the packing buffer couples the two streams. No fixed cycle latency,
initiation interval, maximum clock frequency, or throughput is specified.

The combinational modules have no registered latency. Their propagation delay
is implementation dependent and **UNVERIFIED**.

## 9. Error, reset, and illegal-input behavior

- Unsupported `d` values are deterministic errors as specified above.
- Unknown (`X`/`Z`) control or data behavior is not an architectural feature
  and is **UNVERIFIED**.
- Reset during a transaction aborts it without a completion response.
- There is no explicit cancel input.
- No range error is reported for non-canonical input values; masking or
  modulo-`q` behavior follows Section 4.

## 10. Memory and security considerations

The RTL has no polynomial memory. The 24-bit stream buffer and counters retain
their last transaction values after `done` until reset or the next accepted
`start`; explicit post-operation zeroization is not implemented.

Control flow and transfer counts do not depend on coefficient values, but
arithmetic switching activity does. Backpressure and integration behavior can
also affect timing. The design makes no claim of constant-power,
electromagnetic, timing side-channel, masking, glitch, probing, or
fault-injection resistance.

## 11. Integration assumptions

- All streaming signals shall be synchronous to `clk`.
- Reset deassertion quality and any reset-domain crossing shall be handled by
  the parent design.
- A wrapper shall define transaction ownership, buffering, memory layout,
  timeout policy, and software-visible error handling.
- The parent design shall provide canonical inputs where required by its ML-KEM
  dataflow and shall perform any required non-canonical-input checks before
  information is lost; this IP does not validate complete keys, ciphertexts, or
  messages.
- KV260/K26 FPGA integration and ASIC integration shall follow
  [IMPLEMENTATION_SIGNOFF.md](docs/IMPLEMENTATION_SIGNOFF.md).

## 12. Traceability

| Requirement | RTL anchor | Planned verification |
| --- | --- | --- |
| `CDC-FUNC-001/002` | `codec_defs.vh`, `codec_funcs.vh` | `CDC-V-DIR-001`, `CDC-V-COV-001` |
| `CDC-CMP-001` | `compress_d.v` | `CDC-V-EXH-001` |
| `CDC-DCM-001` | `decompress_d.v` | `CDC-V-EXH-002` |
| `CDC-ENC-001`, `CDC-BIT-001` | `byte_encode_d.v` | `CDC-V-STR-001`, `CDC-V-BKP-001` |
| `CDC-DEC-001`, `CDC-BIT-001` | `byte_decode_d.v` | `CDC-V-STR-002`, `CDC-V-BKP-001` |
| `CDC-IF-001/002` | stream ready/valid logic | `CDC-V-SVA-001/002` |
| `CDC-CTL-001/002` | stream state machines | `CDC-V-CTL-001`, `CDC-V-SVA-003` |
| `CDC-DON-001`, `CDC-ERR-001/002` | terminal states and combinational defaults | `CDC-V-NEG-001`, `CDC-V-SVA-004` |
| `CDC-RST-001/002` | sequential reset branches | `CDC-V-RST-001/002` |
| `CDC-SEC-001` | documentation/release gate | `CDC-V-SEC-001` |

Verification status and closure criteria are defined in
[VERIFICATION_PLAN.md](docs/VERIFICATION_PLAN.md). Physical evidence is
controlled by [IMPLEMENTATION_SIGNOFF.md](docs/IMPLEMENTATION_SIGNOFF.md).
