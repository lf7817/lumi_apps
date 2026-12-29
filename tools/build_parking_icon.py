#!/usr/bin/env python3
"""Generate the 256x256 Parking Code icon with only the Python stdlib."""

from __future__ import annotations

import struct
import zlib
from pathlib import Path


SIZE = 256
SCALE = 3
W = SIZE * SCALE
PAPER = (251, 250, 246, 255)
INK = (17, 17, 17, 255)


def _put(canvas: bytearray, x: int, y: int, color):
    if 0 <= x < W and 0 <= y < W:
        offset = (y * W + x) * 4
        canvas[offset : offset + 4] = bytes(color)


def rounded_rect(canvas: bytearray, x: float, y: float, w: float, h: float, r: float, color):
    x0, y0 = x * SCALE, y * SCALE
    x1, y1 = (x + w) * SCALE, (y + h) * SCALE
    radius = r * SCALE
    for py in range(max(0, int(y0) - 1), min(W, int(y1) + 2)):
        for px in range(max(0, int(x0) - 1), min(W, int(x1) + 2)):
            cx = min(max(px + 0.5, x0 + radius), x1 - radius)
            cy = min(max(py + 0.5, y0 + radius), y1 - radius)
            if (px + 0.5 - cx) ** 2 + (py + 0.5 - cy) ** 2 <= radius * radius:
                _put(canvas, px, py, color)


def circle(canvas: bytearray, cx: float, cy: float, radius: float, color):
    cx, cy, radius = cx * SCALE, cy * SCALE, radius * SCALE
    for py in range(max(0, int(cy - radius) - 1), min(W, int(cy + radius) + 2)):
        for px in range(max(0, int(cx - radius) - 1), min(W, int(cx + radius) + 2)):
            if (px + 0.5 - cx) ** 2 + (py + 0.5 - cy) ** 2 <= radius * radius:
                _put(canvas, px, py, color)


def line(canvas: bytearray, x1: float, y1: float, x2: float, y2: float, width: float, color):
    x1, y1, x2, y2 = x1 * SCALE, y1 * SCALE, x2 * SCALE, y2 * SCALE
    half = width * SCALE / 2
    minx, maxx = int(min(x1, x2) - half - 1), int(max(x1, x2) + half + 2)
    miny, maxy = int(min(y1, y2) - half - 1), int(max(y1, y2) + half + 2)
    dx, dy = x2 - x1, y2 - y1
    length2 = dx * dx + dy * dy or 1
    for py in range(max(0, miny), min(W, maxy)):
        for px in range(max(0, minx), min(W, maxx)):
            t = ((px + 0.5 - x1) * dx + (py + 0.5 - y1) * dy) / length2
            t = min(1.0, max(0.0, t))
            qx, qy = x1 + t * dx, y1 + t * dy
            if (px + 0.5 - qx) ** 2 + (py + 0.5 - qy) ** 2 <= half * half:
                _put(canvas, px, py, color)


def downsample(canvas: bytearray) -> bytes:
    output = bytearray(SIZE * SIZE * 4)
    total = SCALE * SCALE
    for y in range(SIZE):
        for x in range(SIZE):
            red = green = blue = alpha = 0
            for sy in range(SCALE):
                for sx in range(SCALE):
                    offset = ((y * SCALE + sy) * W + x * SCALE + sx) * 4
                    r, g, b, a = canvas[offset : offset + 4]
                    red += r * a
                    green += g * a
                    blue += b * a
                    alpha += a
            offset = (y * SIZE + x) * 4
            if alpha:
                output[offset : offset + 4] = bytes(
                    (
                        red // alpha,
                        green // alpha,
                        blue // alpha,
                        alpha // total,
                    )
                )
    return bytes(output)


def png_chunk(kind: bytes, data: bytes) -> bytes:
    return (
        struct.pack(">I", len(data))
        + kind
        + data
        + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)
    )


def write_png(path: Path, rgba: bytes):
    rows = b"".join(
        b"\x00" + rgba[y * SIZE * 4 : (y + 1) * SIZE * 4] for y in range(SIZE)
    )
    png = (
        b"\x89PNG\r\n\x1a\n"
        + png_chunk(b"IHDR", struct.pack(">IIBBBBB", SIZE, SIZE, 8, 6, 0, 0, 0))
        + png_chunk(b"IDAT", zlib.compress(rows, 9))
        + png_chunk(b"IEND", b"")
    )
    path.write_bytes(png)


def main():
    canvas = bytearray(W * W * 4)
    rounded_rect(canvas, 8, 8, 240, 240, 52, INK)
    rounded_rect(canvas, 18, 18, 220, 220, 42, PAPER)

    # Bold parking "P" sign.
    rounded_rect(canvas, 54, 34, 88, 62, 27, INK)
    rounded_rect(canvas, 82, 57, 36, 16, 8, PAPER)
    rounded_rect(canvas, 54, 34, 28, 100, 14, INK)

    # Simple front-facing car, readable at 64×64.
    rounded_rect(canvas, 80, 140, 96, 58, 28, INK)
    rounded_rect(canvas, 91, 151, 32, 23, 8, PAPER)
    rounded_rect(canvas, 133, 151, 32, 23, 8, PAPER)
    rounded_rect(canvas, 40, 174, 176, 44, 22, INK)
    for wheel_x in (83, 173):
        circle(canvas, wheel_x, 216, 21, INK)
        circle(canvas, wheel_x, 216, 9, PAPER)

    output = Path("apps/parking/payload/icons/read_0.png")
    output.parent.mkdir(parents=True, exist_ok=True)
    write_png(output, downsample(canvas))


if __name__ == "__main__":
    main()
