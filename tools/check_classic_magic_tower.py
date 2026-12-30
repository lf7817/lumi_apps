#!/usr/bin/env python3

import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys


ROOT = Path(__file__).resolve().parent.parent
APP_DIR = ROOT / "apps" / "magic-tower-classic"
SOURCE_FILE = ROOT / "tools" / "magic-tower-classic" / "main.source.lua"
DATA_SOURCE_FILE = ROOT / "tools" / "magic-tower-classic" / "data.source.lua"
BUILT_FILE = APP_DIR / "src" / "main.lua"
DATA_BUILT_FILE = APP_DIR / "src" / "lib" / "tower_data.lua"
ICON_FILE = APP_DIR / "src" / "icons" / "read_0.png"
MANIFEST_FILE = APP_DIR / "manifest.json"
RUNTIME_CHECK = ROOT / "tools" / "check_classic_magic_tower_runtime.lua"

EXPECTED_MAP_SHA256 = (
    "205336583acae222646c86b7928ea35157f2e92da0a50cddc1739ea0a0df7ece"
)
EXPECTED_MAPS = 27
GRID = 11
CELL_COUNT = GRID * GRID

ALLOWED_TILES = {
    0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15,
    19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 30, 31, 32, 33,
    34, 35, 36, 38, 39,
    *range(40, 81),
    97, 98, 99, 115, 119, 129,
    *range(181, 200),
    202, 203,
}

CRITICAL_TILES = {
    (0, 5, 8, 24),
    (0, 5, 9, 99),
    (1, 1, 10, 34),
    (2, 7, 10, 26),
    (2, 9, 10, 27),
    (3, 5, 0, 22),
    (4, 5, 0, 25),
    (5, 1, 7, 26),
    (5, 10, 3, 27),
    (7, 5, 4, 32),
    (9, 0, 0, 35),
    (11, 5, 8, 22),
    (12, 0, 0, 27),
    (12, 10, 0, 38),
    (13, 4, 6, 26),
    (15, 4, 3, 26),
    (15, 6, 3, 27),
    (16, 4, 4, 26),
    (16, 5, 5, 53),
    (18, 5, 4, 28),
    (19, 5, 6, 59),
    (19, 2, 7, 75),
    (19, 8, 7, 80),
    (21, 5, 1, 59),
    (22, 6, 2, 24),
    (23, 4, 5, 202),
    (24, 5, 6, 5),
    (25, 6, 5, 203),
    (26, 5, 3, 188),
}


def extract_maps(source):
    start = source.index("local MAP_DATA = {")
    end = source.index("\nlocal MONSTERS", start)
    rows = re.findall(r'^\s*"(\d+)"', source[start:end], re.MULTILINE)
    return rows


def parse_maps(source):
    maps = extract_maps(source)
    assert len(maps) == EXPECTED_MAPS, (
        f"地图数量应为 {EXPECTED_MAPS}，实际为 {len(maps)}"
    )
    parsed = []
    for floor, packed in enumerate(maps):
        assert len(packed) == CELL_COUNT * 3, (
            f"{floor} 层地图长度应为 {CELL_COUNT * 3}，实际为 {len(packed)}"
        )
        cells = [
            int(packed[index:index + 3])
            for index in range(0, len(packed), 3)
        ]
        invalid = sorted(set(cells) - ALLOWED_TILES)
        assert not invalid, f"{floor} 层存在未知图块：{invalid}"
        parsed.append(cells)
    digest = hashlib.sha256("\n".join(maps).encode()).hexdigest()
    assert digest == EXPECTED_MAP_SHA256, (
        "经典魔塔 V1.12 地图数据校验失败：\n"
        f"期望 {EXPECTED_MAP_SHA256}\n实际 {digest}"
    )
    for floor, column, row, expected in CRITICAL_TILES:
        actual = parsed[floor][row * GRID + column]
        assert actual == expected, (
            f"{floor} 层 ({column}, {row}) 应为 {expected}，实际为 {actual}"
        )
    return parsed


def check_data(data_source, main_source):
    maps = parse_maps(data_source)
    story_match = re.search(
        r"local STORY = \{(.*?)\n\}\n\nlocal HELP_CARDS",
        data_source,
        re.DOTALL,
    )
    assert story_match, "未找到剧情数据"
    stories = re.findall(r'^\s*(\w+) = "([^"]*)",$', story_match.group(1), re.M)
    assert len(stories) >= 20, "剧情条目不足"
    for name, packed in stories:
        parts = packed.split("|")
        assert len(parts) % 2 == 0, f"剧情 {name} 的说话人与文本数量不匹配"
        for code in parts[::2]:
            assert code in {"h", "f", "e", "m", "t", "p", "b", "o", "n"}, (
                f"剧情 {name} 存在未知说话人标记 {code}"
            )
    required_story = {
        "opening", "intro", "fairy_staff", "fairy_cross_ice", "fairy_hub_finish",
        "thief_first", "thief_repair", "princess", "oldman16",
        "boss16_pre", "boss19_pre", "boss19_post", "boss21_post",
        "final_shadow", "final_dragon",
    }
    assert required_story <= {name for name, _ in stories}
    monster_count = len(re.findall(
        r'^\s*\{\d+, \d+, \d+, \d+, \d+, "[^"]+", "\w+"\},$',
        data_source,
        re.M,
    ))
    assert monster_count == 33, f"怪物数量应为 33，实际为 {monster_count}"
    assert "local BOARD_SIZE = GRID * STRIDE - GAP" in main_source
    assert "local CELL = 58" in main_source
    assert "local GAP = 2" in main_source
    assert 'local SETTINGS_FILE = "settings.json"' in main_source
    assert "auto_skip_battle" in main_source
    assert "auto_skip_result" in main_source
    assert "bgm = true" in main_source
    assert "sfx_tracks" in main_source
    assert "burst_tracks" in main_source
    for source in (data_source, main_source):
        for forbidden in ("ui_scale", "ui_px", "design_width", "design_height"):
            assert forbidden not in source, f"不应引入全局缩放层：{forbidden}"
    assert maps[26][3 * GRID + 5] == 188
    assert maps[23][5 * GRID + 4] == 202
    assert maps[25][5 * GRID + 6] == 203


def check_manifest():
    raw = MANIFEST_FILE.read_bytes()
    assert len(raw) <= 1024, "manifest.json 超过 1024 字节"
    manifest = json.loads(raw.decode("utf-8"))
    assert manifest.get("formatVersion") == 1
    assert manifest.get("appId") == "lf7817.magic-tower-classic"
    version = manifest.get("version")
    assert isinstance(version, str) and 0 < len(version.encode("utf-8")) <= 31
    devices = manifest.get("device")
    assert isinstance(devices, list) and any(
        device.get("series") == "read"
        and device.get("model") == "read_0"
        and device.get("edition") == 1
        and device.get("icon") == "src/icons/read_0.png"
        for device in devices
        if isinstance(device, dict)
    )
    capabilities = manifest.get("capabilities", [])
    assert isinstance(capabilities, list) and len(capabilities) <= 12
    assert "AUDIO.BUZZER" in capabilities
    assert all(
        isinstance(capability, str)
        and 0 < len(capability.encode("utf-8")) <= 31
        for capability in capabilities
    )
    i18n = manifest.get("name")
    locales = ("zh-Hans-CN", "zh-Hant-TW", "en-US")
    assert isinstance(i18n, dict) and set(i18n) == set(locales)
    assert all(
        isinstance(i18n[locale], str)
        and 0 < len(i18n[locale].encode("utf-8")) <= 48
        for locale in locales
    )
    assert len(json.dumps(i18n, ensure_ascii=False, separators=(",", ":")).encode()) <= 256
    assert ICON_FILE.exists() and ICON_FILE.stat().st_size > 0


def check_built_file():
    assert BUILT_FILE.exists(), "缺少构建后的 main.lua"
    assert DATA_BUILT_FILE.exists(), "缺少构建后的 tower_data.lua"
    assert BUILT_FILE.stat().st_size < 145_000, "main.lua 过大"
    assert DATA_BUILT_FILE.stat().st_size <= 128 * 1024, "tower_data.lua 超过 128 KiB"
    lua = shutil.which("texluac")
    if lua:
        for path in (BUILT_FILE, DATA_BUILT_FILE):
            subprocess.run([lua, "-p", str(path)], check=True)
    runtime_lua = shutil.which("texlua") or shutil.which("lua")
    if runtime_lua:
        result = subprocess.run(
            [runtime_lua, str(RUNTIME_CHECK)],
            cwd=ROOT,
            check=True,
            capture_output=True,
            text=True,
        )
        print(result.stdout.strip())


def main():
    main_source = SOURCE_FILE.read_text(encoding="utf-8")
    data_source = DATA_SOURCE_FILE.read_text(encoding="utf-8")
    check_data(data_source, main_source)
    check_manifest()
    check_built_file()
    print("经典魔塔数据、剧情、清单与四视口运行检查通过。")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except AssertionError as error:
        print(f"检查失败：{error}", file=sys.stderr)
        raise SystemExit(1)
