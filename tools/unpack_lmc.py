#!/usr/bin/env python3

import argparse
import struct
from pathlib import Path

MAGIC = b"LMC1"
MAX_PLAINTEXT_SIZE = 0x3FFFF
FNV_OFFSET = 0x811C9DC5
FNV_PRIME = 0x01000193
SEED_CONSTANT = 0xA54FF53A
SEED_FALLBACK = 0x9E3779B9


def decode_block(data: bytes, offset: int) -> bytes | None:
    if data[offset : offset + 4] != MAGIC:
        return None
    if offset + 16 > len(data):
        return None

    size = struct.unpack_from("<I", data, offset + 4)[0]
    if size == 0 or size > MAX_PLAINTEXT_SIZE:
        return None
    end = offset + 16 + size
    if end > len(data):
        return None

    salt = struct.unpack_from("<I", data, offset + 8)[0]
    expected_hash = struct.unpack_from("<I", data, offset + 12 + size)[0]
    state = SEED_FALLBACK if salt == SEED_CONSTANT else (salt ^ SEED_CONSTANT)
    fnv = FNV_OFFSET
    output = bytearray(size)

    for index in range(size):
        state ^= (state << 13) & 0xFFFFFFFF
        state ^= state >> 17
        state ^= (state << 5) & 0xFFFFFFFF
        key = (((-125 * index) & 0xFFFFFFFF) ^ state ^ (state >> 24)) & 0xFF
        plain = data[offset + 12 + index] ^ key
        fnv = ((fnv ^ plain) * FNV_PRIME) & 0xFFFFFFFF
        output[index] = plain

    if fnv != expected_hash:
        return None
    return bytes(output)


def find_blocks(data: bytes) -> list[tuple[int, bytes]]:
    blocks: list[tuple[int, bytes]] = []
    position = 0
    while True:
        offset = data.find(MAGIC, position)
        if offset < 0:
            break
        decoded = decode_block(data, offset)
        if decoded is None:
            position = offset + 1
            continue
        blocks.append((offset, decoded))
        position = offset + 16 + len(decoded)
    return blocks


def preview_text(raw: bytes) -> str:
    first_line = raw.splitlines()[0] if raw else b""
    return first_line[:80].decode("utf-8", errors="replace")


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Extract and decrypt LMC1 built-in Lua apps from a Lumi firmware image."
    )
    parser.add_argument("firmware", type=Path, help="Lumi ESP32-S3 firmware .bin")
    parser.add_argument(
        "-o",
        "--output",
        type=Path,
        help="Output directory (default: <firmware-stem>_lua)",
    )
    args = parser.parse_args()

    data = args.firmware.read_bytes()
    output_dir = args.output or args.firmware.with_name(args.firmware.stem + "_lua")
    blocks = find_blocks(data)
    if not blocks:
        parser.error("No valid LMC1 blocks found")

    output_dir.mkdir(parents=True, exist_ok=True)
    for index, (offset, plain) in enumerate(blocks, 1):
        target = output_dir / f"builtin_{index:02d}.lua"
        target.write_bytes(plain)
        print(
            f"[{index:02d}] offset=0x{offset:x} size={len(plain):6d} "
            f"preview={preview_text(plain)!r} -> {target}"
        )
    print(f"Extracted {len(blocks)} Lua sources to {output_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
