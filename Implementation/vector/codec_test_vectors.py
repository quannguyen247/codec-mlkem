import random
import sys
from pathlib import Path

VECTORS = Path(__file__).resolve().parent
Q = 3329
SUPPORTED_D = (1, 4, 5, 10, 11, 12)
POLY_COEFFS = 256
RNG_SEED = 0x434F4445

def compress_d(value, d):
    value %= Q
    if d == 12:
        return value
    return ((((value << d) + (Q // 2)) // Q) & ((1 << d) - 1))

def decompress_d(value, d):
    value &= (1 << d) - 1
    if d == 12:
        return value % Q
    return ((Q * value) + (1 << (d - 1))) >> d

def pack_values(values, d):
    output = bytearray()
    bit_buffer = 0
    bit_count = 0
    mask = (1 << d) - 1

    for value in values:
        bit_buffer |= (value & mask) << bit_count
        bit_count += d

        while bit_count >= 8:
            output.append(bit_buffer & 0xFF)
            bit_buffer >>= 8
            bit_count -= 8

    if bit_count != 0:
        raise ValueError("ML-KEM polynomial encoding must end on a byte boundary")

    return bytes(output)

def stream_patterns(d):
    domain = Q if d == 12 else (1 << d)
    maximum = domain - 1
    boundary = [0, 1, maximum // 2, maximum - 1, maximum]
    rng = random.Random(RNG_SEED ^ d)

    patterns = [
        [0] * POLY_COEFFS,
        [maximum] * POLY_COEFFS,
        [(17 * i + d) % domain for i in range(POLY_COEFFS)],
        [boundary[i % len(boundary)] for i in range(POLY_COEFFS)],
        [rng.randrange(domain) for _ in range(POLY_COEFFS)],
    ]

    decoded = [list(values) for values in patterns]

    if d == 12:
        raw_values = [
            (0, 1, Q - 1, Q, Q + 1, 4094, 4095)[i % 7]
            for i in range(POLY_COEFFS)
        ]
        patterns.append(raw_values)
        decoded.append([value % Q for value in raw_values])

    return zip(patterns, decoded)

def write_mem(path, values, width):
    hex_width = (width + 3) // 4
    with open(path, "w") as file:
        for value in values:
            file.write(f"{value:0{hex_width}x}\n")

def generate():
    compress_vectors = []
    decompress_vectors = []
    stream_d = []
    stream_values = []
    stream_decoded = []
    stream_bytes = []

    for d in SUPPORTED_D:
        for value in range(Q):
            record = d
            record |= value << 4
            record |= compress_d(value, d) << 16
            record |= 1 << 28
            compress_vectors.append(record)

        for value in range(1 << d):
            record = d
            record |= value << 4
            record |= decompress_d(value, d) << 16
            record |= 1 << 28
            decompress_vectors.append(record)

        for values, decoded in stream_patterns(d):
            encoded = pack_values(values, d)
            if len(encoded) != 32 * d:
                raise ValueError(f"Incorrect encoded length for d={d}")

            stream_d.append(d)
            stream_values.extend(values)
            stream_decoded.extend(decoded)
            stream_bytes.extend(encoded)

    write_mem(VECTORS / "compress_tv.mem", compress_vectors, 29)
    write_mem(VECTORS / "decompress_tv.mem", decompress_vectors, 29)
    write_mem(VECTORS / "stream_d.mem", stream_d, 4)
    write_mem(VECTORS / "stream_values.mem", stream_values, 12)
    write_mem(VECTORS / "stream_decoded.mem", stream_decoded, 12)
    write_mem(VECTORS / "stream_bytes.mem", stream_bytes, 8)

    (VECTORS / "codec_tv_spec.txt").write_text(
        f"compress_count={len(compress_vectors)}\n"
        f"decompress_count={len(decompress_vectors)}\n"
        f"stream_count={len(stream_d)}\n"
        f"stream_value_count={len(stream_values)}\n"
        f"stream_byte_count={len(stream_bytes)}\n"
    )

    return len(compress_vectors), len(decompress_vectors), len(stream_d)

def clear():
    for path in VECTORS.iterdir():
        if path.name != Path(__file__).name:
            path.unlink()

def main():
    if len(sys.argv) > 1 and sys.argv[1].lower() == "clear":
        clear()
        print("Cleared ML-KEM codec vectors.")
        return 0

    compress_count, decompress_count, stream_count = generate()
    print(
        f"Generated {compress_count} compression vectors, "
        f"{decompress_count} decompression vectors, and "
        f"{stream_count} streaming cases."
    )
    return 0

if __name__ == "__main__":
    sys.exit(main())
