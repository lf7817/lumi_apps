from __future__ import annotations

import re
import sys
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

import eink_palette as palette  # noqa: E402


class EinkPaletteTest(unittest.TestCase):
    def test_python_and_web_response_tables_match(self) -> None:
        source = (
            ROOT
            / "web"
            / "src"
            / "features"
            / "simulator"
            / "runtime"
            / "eink-palette.ts"
        ).read_text(encoding="utf-8")

        def response(name: str) -> tuple[tuple[int, int], ...]:
            start = source.index(f"const {name}")
            block = source[start : source.index("\n\n", start)]
            return tuple(
                (int(value), int(gray))
                for value, gray in re.findall(
                    r"\[(\d+),\s*(\d+)\]", block
                )
            )

        self.assertEqual(response("EINK_RESPONSE"), palette.EINK_RESPONSE)
        self.assertEqual(response("LEGACY_RESPONSE"), palette.LEGACY_RESPONSE)

    def test_matches_photographed_sixteen_level_response(self) -> None:
        self.assertEqual(palette.EINK_PAPER_GRAY, 220)
        self.assertEqual(palette.EINK_INK_GRAY, 53)
        self.assertEqual(
            [palette.map_eink_gray(index * 17) for index in range(16)],
            [
                44,
                56,
                64,
                79,
                94,
                105,
                119,
                130,
                148,
                161,
                176,
                188,
                197,
                205,
                212,
                220,
            ],
        )
        self.assertEqual(palette.EINK_PAPER_HEX, "#dcdcdc")
        self.assertEqual(palette.EINK_INK_HEX, "#353535")

    def test_preserves_legacy_response_for_comparison(self) -> None:
        self.assertEqual(palette.map_legacy_gray(0), 0)
        self.assertEqual(palette.map_legacy_gray(13), 38)
        self.assertEqual(palette.map_legacy_gray(87), 102)
        self.assertEqual(palette.map_legacy_gray(255), 255)


if __name__ == "__main__":
    unittest.main()
