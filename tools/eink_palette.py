#!/usr/bin/env python3
"""Shared e-ink grayscale response for Python preview and design renderers."""

from __future__ import annotations

import math
from collections.abc import Sequence


GrayResponse = Sequence[tuple[int, int]]

EINK_RESPONSE: tuple[tuple[int, int], ...] = (
    (0, 44),
    (17, 56),
    (34, 64),
    (51, 79),
    (68, 94),
    (85, 105),
    (102, 119),
    (119, 130),
    (136, 148),
    (153, 161),
    (170, 176),
    (187, 188),
    (204, 197),
    (221, 205),
    (238, 212),
    (255, 220),
)

LEGACY_RESPONSE: tuple[tuple[int, int], ...] = (
    (0, 0),
    (13, 38),
    (87, 102),
    (153, 166),
    (170, 185),
    (187, 216),
    (204, 232),
    (255, 255),
)


def build_lut(response: GrayResponse) -> tuple[int, ...]:
    """Interpolate a response curve into a 256-entry grayscale lookup table."""

    lut: list[int] = []
    for value in range(256):
        mapped = value
        for index in range(1, len(response)):
            left_value, left_gray = response[index - 1]
            right_value, right_gray = response[index]
            if value <= right_value:
                ratio = (
                    0
                    if right_value == left_value
                    else (value - left_value) / (right_value - left_value)
                )
                mapped = left_gray + (right_gray - left_gray) * ratio
                break
        lut.append(math.floor(mapped + 0.5))
    return tuple(lut)


EINK_LUT = build_lut(EINK_RESPONSE)
LEGACY_LUT = build_lut(LEGACY_RESPONSE)

EINK_PAPER_GRAY = EINK_LUT[255]
EINK_INK_GRAY = EINK_LUT[13]


def normalize_gray(value: float) -> int:
    return max(0, min(255, math.floor(float(value) + 0.5)))


def map_eink_gray(value: float) -> int:
    return EINK_LUT[normalize_gray(value)]


def map_legacy_gray(value: float) -> int:
    return LEGACY_LUT[normalize_gray(value)]


def gray_hex(value: int) -> str:
    gray = max(0, min(255, int(value)))
    return f"#{gray:02x}{gray:02x}{gray:02x}"


EINK_PAPER_HEX = gray_hex(EINK_PAPER_GRAY)
EINK_INK_HEX = gray_hex(EINK_INK_GRAY)
