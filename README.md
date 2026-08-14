# ML-KEM Codec FPGA / IP Core

ML-KEM Codec is a synthesizable Verilog RTL implementation of the FIPS 203
polynomial encoding, decoding, compression, and decompression primitives.

The repository contains standalone codec modules for integration into a larger
ML-KEM accelerator. It does not include an AXI wrapper, sampler, sequencer,
Vivado project, or board-specific top level.

## Key Facts

- Compression: [Implementation/rtl/modules/compress_d.v](Implementation/rtl/modules/compress_d.v)
- Decompression: [Implementation/rtl/modules/decompress_d.v](Implementation/rtl/modules/decompress_d.v)
- Streaming encoder: [Implementation/rtl/modules/byte_encode_d.v](Implementation/rtl/modules/byte_encode_d.v)
- Streaming decoder: [Implementation/rtl/modules/byte_decode_d.v](Implementation/rtl/modules/byte_decode_d.v)
- Shared definitions: [Implementation/rtl/utils/codec_defs.vh](Implementation/rtl/utils/codec_defs.vh)
- Shared functions: [Implementation/rtl/utils/codec_funcs.vh](Implementation/rtl/utils/codec_funcs.vh)
- Testbench: [Implementation/testbench/tb_mlkem_codec.sv](Implementation/testbench/tb_mlkem_codec.sv)
- Vector generator: [Implementation/vector/codec_test_vectors.py](Implementation/vector/codec_test_vectors.py)

## Supported Widths

The runtime `d` input supports the widths used by ML-KEM:

```text
d = 1, 4, 5, 10, 11, 12
```

`Compress_d` and `Decompress_d` implement the FIPS 203 formulas for `d < 12`.
The `d = 12` mode is a lossless canonical path so the same runtime interface can
serve uncompressed polynomial coefficients.

`ByteEncode_d` packs exactly 256 values into `32 * d` output bytes.
`ByteDecode_d` consumes exactly `32 * d` bytes and emits exactly 256 values.
Values and bytes are packed least-significant bit first as specified by FIPS
203. For `d = 12`, decoded 12-bit values are reduced modulo `q = 3329`.

Unsupported widths terminate deterministically with `done = 1` and `error = 1`.
The combinational compression modules return zero and deassert `supported`.

## Streaming Interface

Both streaming modules latch `d` when `start` is accepted.

### `byte_encode_d`

- `input_valid`, `input_ready`, `input_value` transfer one input value.
- `output_valid`, `output_ready`, `output_byte` transfer one encoded byte.
- `done` pulses after 256 values and all encoded bytes are transferred.

### `byte_decode_d`

- `input_valid`, `input_ready`, `input_byte` transfer one encoded byte.
- `output_valid`, `output_ready`, `output_value` transfer one decoded value.
- `done` pulses after all bytes and 256 values are transferred.

## Directory Layout

- `Implementation/rtl/modules/` - synthesizable RTL modules
- `Implementation/rtl/utils/` - shared definitions and helper functions
- `Implementation/testbench/` - ModelSim SystemVerilog testbench
- `Implementation/vector/` - Python golden-vector generator and generated files

## Verification

Generate the golden vectors:

```powershell
python Implementation/vector/codec_test_vectors.py
```

The generated verification set covers:

- every canonical coefficient for `Compress_d`;
- every encoded value for `Decompress_d`;
- all supported values of `d`;
- zero, maximum, boundary, ramp, and deterministic random polynomials;
- streaming backpressure;
- exact encode/decode packing;
- modulo-`q` behavior of `ByteDecode_12`;
- deterministic rejection of unsupported widths.

Run `tb_mlkem_codec` with the RTL utility include directory on the compiler
include path.

## Limitations

- Input values to `ByteEncode_d` are expected to be in the FIPS 203 domain:
  `0 <= F < 2^d` for `d < 12` and `0 <= F < q` for `d = 12`.
- No synthesis, implementation, timing, utilization, or power result is implied
  by the RTL simulation.

