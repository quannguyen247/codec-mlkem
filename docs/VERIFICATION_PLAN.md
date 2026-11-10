# ML-KEM Codec Verification Plan

## 1. Purpose and status

This plan defines the verification architecture, tests, coverage, and closure
criteria for the requirements in [SPEC.md](../SPEC.md). It is a plan, not a
claim that UVM, formal verification, coverage closure, or signoff has been
completed.

The current repository contains a directed SystemVerilog testbench and a Python
vector generator:

- [tb_mlkem_codec.sv](../Implementation/testbench/tb_mlkem_codec.sv)
- [codec_test_vectors.py](../Implementation/vector/codec_test_vectors.py)

Generated metadata currently describes 19,974 compression vectors, 7,218
decompression vectors, and 31 streaming cases. Pass status for any particular
tool/version/run is **UNVERIFIED** unless accompanied by an archived log.

## 2. Verification objectives

| ID | Objective |
| --- | --- |
| `CDC-V-DIR-001` | Check supported widths, constants, masks, encoded lengths, and helper-function behavior. |
| `CDC-V-EXH-001` | Exhaustively check compression for every canonical coefficient `0..3328` and each supported `d`. |
| `CDC-V-EXH-002` | Exhaustively check decompression for every value `0..2^d-1` and each supported `d`. |
| `CDC-V-STR-001` | Check 256-value encoding, byte count, order, and payload for every supported `d`. |
| `CDC-V-STR-002` | Check byte decoding, output count, order, and `d=12` canonicalization. |
| `CDC-V-BKP-001` | Check arbitrary, bursty, and prolonged input/output backpressure. |
| `CDC-V-CTL-001` | Check start acceptance, parameter latching, held start, and start while busy. |
| `CDC-V-RST-001` | Check reset in idle. |
| `CDC-V-RST-002` | Check reset at every active protocol/state boundary and clean restart. |
| `CDC-V-NEG-001` | Check all unsupported `d` values and terminal error behavior. |
| `CDC-V-SVA-001` | Prove/check transfer only on valid-and-ready. |
| `CDC-V-SVA-002` | Prove/check output stability under stall. |
| `CDC-V-SVA-003` | Prove/check active-transaction `d` stability and ignored busy-time start. |
| `CDC-V-SVA-004` | Prove/check one-cycle `done/error` behavior and count completion. |
| `CDC-V-COV-001` | Close functional and structural coverage. |
| `CDC-V-SEC-001` | Confirm release collateral contains no unsupported validation or resistance claim. |

## 3. Reference models

The primary executable reference shall be independent of RTL implementation
structure and shall implement the equations and bit ordering in FIPS 203.
Accepted implementations are:

- a Python integer model with explicit masks and rounding;
- a C/C++ model cross-checked against the Python model;
- a validated external ML-KEM implementation used only through a documented
  adapter.

The existing Python generator is suitable as an initial golden model, but
release closure shall record its revision/hash and cross-check it against an
independent implementation or authoritative known-answer data. Reusing RTL
helper functions in the reference model is prohibited.

For every mismatch, the scoreboard shall report module, seed/test ID, `d`,
transaction index, input, expected output, actual output, and cycle.

## 4. UVM architecture

### 4.1 Environment

```text
codec_env
  control_agent
  encode_input_agent
  encode_output_agent
  decode_input_agent
  decode_output_agent
  codec_combinational_monitor
  codec_reference_model
  codec_scoreboard
  codec_virtual_sequencer
  codec_coverage
```

- `control_agent` drives `start`, `d`, and reset scenarios.
- Input agents drive valid/payload and obey ready.
- Output agents drive ready and observe accepted payload.
- Monitors publish accepted transactions, terminal responses, and stalls.
- The scoreboard maintains separate encoder and decoder transaction contexts.
- The virtual sequencer coordinates simultaneous input/output pressure.

The combinational modules may be instantiated in the same harness or separate
unit-level harnesses. Their monitors shall sample only after a configured
settling interval or clocking-block skew.

### 4.2 Transactions

Required sequence items:

- `codec_control_item`: module, `d`, reset/start pattern;
- `codec_value_item`: 12-bit input value and valid-gap policy;
- `codec_byte_item`: 8-bit input byte and valid-gap policy;
- `codec_ready_item`: ready waveform or randomized stall policy;
- `codec_expected_transaction`: ordered input/output arrays and expected status.

Randomization constraints shall be explicit and seed reproducible.

## 5. Test and sequence matrix

| Test ID | Content | Requirements |
| --- | --- | --- |
| `codec_smoke_test` | One zero/ramp transaction per supported `d`; basic combinational checks | Core functional requirements |
| `codec_compress_exhaustive_test` | All `q` canonical coefficients for every supported `d` | `CDC-CMP-001` |
| `codec_decompress_exhaustive_test` | Full `2^d` encoded domain for every supported `d` | `CDC-DCM-001` |
| `codec_stream_directed_test` | Zero, maximum, alternating, walking-bit, ramp, boundary, deterministic random patterns | `CDC-ENC-001`, `CDC-DEC-001`, `CDC-BIT-001` |
| `codec_backpressure_test` | Independent random valid/ready, long stalls, alternating stalls, simultaneous transfers | `CDC-IF-001/002` |
| `codec_d12_noncanonical_test` | Values `q..4095`; raw encode and modulo-`q` decode behavior | Section 4 of the spec |
| `codec_invalid_d_test` | Every unsupported 4-bit `d`, not only `0`, `2`, and `15` | `CDC-FUNC-002`, `CDC-ERR-001/002` |
| `codec_reset_test` | Reset before start, after start, on input/output transfer, while stalled, and before completion | `CDC-RST-001/002` |
| `codec_start_protocol_test` | One-cycle start, held start, repeated start while busy, start near terminal states | `CDC-CTL-001/002` |
| `codec_random_regression_test` | Seeded random values, valid gaps, ready stalls, reset injection | All stream requirements |
| `codec_xprop_test` | Tool-supported X-propagation analysis for controls and reset | Robustness; behavior remains non-architectural |

Round-trip testing shall not replace direct checking: lossy
compression/decompression is not an identity for `d < 12`.

## 6. Assertions

Assertions should be bound without changing synthesizable RTL.

### 6.1 Interface properties

- If `output_valid && !output_ready`, then `output_valid` and output payload
  remain stable until transfer or reset.
- Input/output counters advance only on their respective handshakes.
- No input handshake occurs outside `ST_RUN`.
- No output handshake occurs outside `ST_RUN`.
- Once started, the effective `d` remains stable until terminal state or reset.

### 6.2 Control properties

- Reset implies idle state and cleared counters on the next sampled cycle.
- Unsupported `d` accepted in idle reaches `done && error` without stream
  transfer.
- A successful transaction reaches `done && !error` only after exact input and
  output counts.
- `done` and `error` are each at most one cycle wide.
- The FSM is one-hot and never remains in an illegal encoding.
- Under assumptions that required inputs eventually become valid and outputs
  eventually become ready, a supported transaction eventually completes.

Formal liveness proofs shall state fairness assumptions; unbounded
backpressure cannot be proven to complete without them.

## 7. Coverage model

### 7.1 Functional coverage

Required coverpoints and crosses:

- `d`: all six supported and all ten unsupported 4-bit values;
- module/operation: compress, decompress, encode, decode;
- coefficient classes: `0`, `1`, `q/2`, `q-1`, `q`, `q+1`, `4095`;
- encoded classes: `0`, `1`, midpoint, maximum, high-bit contamination;
- input and output handshake combinations;
- stall length buckets: `0`, `1`, `2-7`, `8-31`, `>=32`;
- reset state/boundary;
- start while idle/busy/done/error;
- `d x operation x boundary class`;
- simultaneous input and output transfer.

All required functional bins shall reach 100%. Illegal bins shall be declared
only where prohibited by the interface contract.

### 7.2 Structural coverage

Release targets:

- 100% reachable statement and branch coverage;
- 100% reachable FSM state and transition coverage;
- 100% expression/condition coverage where supported;
- at least 95% toggle coverage, with each excluded or unreachable toggle
  justified.

These are project closure gates, not current measured results. Coverage
exclusions require review and a linked waiver.

## 8. Regression tiers

| Tier | Trigger | Required content |
| --- | --- | --- |
| `T0` | Every RTL/DV change | Compile, lint smoke, directed supported/unsupported tests |
| `T1` | Pull request | Exhaustive combinational tests, all directed streams, randomized backpressure/reset seeds |
| `T2` | Nightly | Extended seeds, assertion suite, code/functional coverage, X-prop where available |
| `T3` | Release | Reproducible clean run, independent-model cross-check, full coverage closure, zero unexplained failures |

Every run shall archive the RTL revision, vector/model revision, simulator and
version, compile options, seed list, pass/fail summary, assertion summary, and
coverage database.

## 9. Current baseline and gaps

The existing testbench checks exhaustive canonical compression, exhaustive
encoded-domain decompression, deterministic stream patterns, deterministic
backpressure, and three unsupported widths. It does not constitute UVM or
coverage closure.

Known gaps before release:

- all unsupported `d` values are not exercised;
- reset interruption and restart are not exercised;
- held/repeated start behavior is not comprehensively exercised;
- no SVA package, functional coverage, code coverage, formal proof, X-prop
  result, or independent-model cross-check is archived;
- no FPGA/ASIC gate-level or timing-annotated simulation evidence exists.

## 10. Closure and waiver policy

Verification closes only when:

1. every normative requirement has at least one passing test or proof;
2. all T3 tests pass with zero unexpected errors;
3. all assertions pass and all required functional bins are covered;
4. structural coverage meets Section 7.2;
5. no open severity-1 or severity-2 defect remains;
6. reference model and regression artifacts are revision controlled;
7. implementation evidence satisfies
   [IMPLEMENTATION_SIGNOFF.md](IMPLEMENTATION_SIGNOFF.md) for the claimed target.

A waiver shall identify the requirement/coverage item, technical reason, risk,
owner, approver, expiration or review milestone, and compensating evidence.
Tool limitations alone are not sufficient justification.
