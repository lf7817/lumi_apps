#!/usr/bin/env python3
"""Validate the Parking Code app, QR rendering, persistence, web page and DAP."""

from __future__ import annotations

import json
import base64
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "apps" / "parking"
MANIFEST = APP / "manifest.json"
ICON = APP / "src" / "icons" / "read_0.png"
MAIN = APP / "src" / "main.lua"
SOURCE_FILES = sorted((APP / "src").rglob("*.lua"))
WEB_ROOT = ROOT / "web"
PARKING_PAGE = (
    WEB_ROOT / "src" / "features" / "parking" / "components" / "parking-page.tsx"
)
PARKING_CODEC = (
    WEB_ROOT
    / "src"
    / "features"
    / "parking"
    / "codec"
    / "parking-contact.ts"
)
WEB_ASSETS = WEB_ROOT / "build" / "lumi-assets.ts"
SURNAMES = [
    "王", "李", "张", "刘", "陈", "杨", "黄", "赵", "吴", "周",
    "徐", "孙", "马", "朱", "胡", "郭", "何", "高", "林", "罗",
    "郑", "梁", "谢", "宋", "唐", "许", "韩", "冯", "邓", "曹",
    "彭", "曾", "肖", "田", "董", "袁", "潘", "于", "蒋", "蔡",
    "余", "杜",
]
PROVINCES = [
    "京", "津", "冀", "晋", "蒙", "辽", "吉", "黑", "沪", "苏", "浙",
    "皖", "闽", "赣", "鲁", "豫", "鄂", "湘", "粤", "桂", "琼", "渝",
    "川", "贵", "云", "藏", "陕", "甘", "青", "宁", "新",
]


def fail(message: str):
    raise SystemExit(f"parking check failed: {message}")


def load_json(path: Path):
    raw = path.read_bytes()
    if len(raw) > 1024:
        fail(f"{path.relative_to(ROOT)} exceeds 1024 bytes")
    try:
        return raw, json.loads(raw.decode("utf-8"))
    except Exception as exc:
        fail(f"{path.relative_to(ROOT)} is not valid UTF-8 JSON: {exc}")


def run_tool(args: list[str], *, input_text: str | None = None):
    result = subprocess.run(
        args,
        cwd=ROOT,
        input=input_text,
        text=True,
        capture_output=True,
    )
    if result.returncode != 0:
        sys.stderr.write(result.stdout)
        sys.stderr.write(result.stderr)
        fail(f"command failed: {' '.join(args)}")
    return result.stdout


def check_manifest():
    _, manifest = load_json(MANIFEST)
    if manifest.get("formatVersion") != 1:
        fail("formatVersion must be 1")
    app_id = manifest.get("appId", "")
    if not re.fullmatch(r"[a-z0-9][a-z0-9._-]*", app_id) or len(app_id.encode()) > 32:
        fail("invalid appId")
    if app_id != "lf7817.parking":
        fail(f"unexpected appId: {app_id}")
    version = manifest.get("version", "")
    if not version or len(version.encode()) > 31:
        fail("invalid version")
    device = manifest.get("device")
    if not isinstance(device, list) or not any(
        isinstance(item, dict)
        and item.get("series") == "read"
        and item.get("model") == "read_0"
        and item.get("edition") == 1
        and item.get("icon") == "src/icons/read_0.png"
        for item in device
    ):
        fail("missing matching read_0 device entry")
    capabilities = manifest.get("capabilities", [])
    if not isinstance(capabilities, list) or len(capabilities) > 12:
        fail("invalid capabilities")
    if any(len(str(item).encode()) > 31 for item in capabilities):
        fail("capability exceeds 31 bytes")
    for required in (
        "AUDIO.BUZZER",
        "LOCKSCREEN.CUSTOM",
        "POWER.KEEP_AWAKE",
        "STORAGE.FILES",
    ):
        if required not in capabilities:
            fail(f"missing capability {required}")


def check_i18n():
    _, manifest = load_json(MANIFEST)
    names = manifest.get("name")
    if not isinstance(names, dict) or not {"zh-Hans-CN", "zh-Hant-TW", "en-US"} <= names.keys():
        fail("manifest.name must include zh-Hans-CN, zh-Hant-TW and en-US")
    for key, value in names.items():
        if not isinstance(value, str) or not 1 <= len(value.encode("utf-8")) <= 48:
            fail(f"invalid localized name for {key}")
    if len(json.dumps(names, ensure_ascii=False, separators=(",", ":")).encode()) > 256:
        fail("generated payload/i18n.json exceeds 256 bytes")


def check_icon():
    raw = ICON.read_bytes()
    if raw[:8] != b"\x89PNG\r\n\x1a\n":
        fail("icon is not PNG")
    width, height, depth, color = struct.unpack(">IIBB", raw[16:26])
    if (width, height, depth, color) != (256, 256, 8, 6):
        fail(f"icon must be 256x256 8-bit RGBA, got {width}x{height} {depth} {color}")


def check_static_source():
    if shutil.which("texluac"):
        for source in SOURCE_FILES:
            run_tool(["texluac", "-p", str(source.relative_to(ROOT))])
    main_text = MAIN.read_text(encoding="utf-8")
    if len(main_text.encode("utf-8")) > 80_000:
        fail("main.lua grew beyond the parking app code budget")
    for source in SOURCE_FILES:
        text = source.read_text(encoding="utf-8")
        if source != MAIN and len(text.encode("utf-8")) > 128 * 1024:
            fail(f"{source.relative_to(ROOT)} exceeds the 128 KiB module limit")
        for forbidden in (r"\bio\.", r"\bos\.", "io.open", "os.execute", "os.remove"):
            if re.search(forbidden, text):
                fail(f"unexpected host I/O API in {source.relative_to(ROOT)}: {forbidden}")
    if "https://lf7817.github.io/lumi_apps/parking/" not in main_text:
        fail("QR page URL is missing")
    if shutil.which("texlua"):
        run_tool(["texlua", "tools/check_parking_runtime.lua"])


def check_page():
    page = PARKING_PAGE.read_text(encoding="utf-8")
    codec = PARKING_CODEC.read_text(encoding="utf-8")
    assets = WEB_ASSETS.read_text(encoding="utf-8")
    if "href={`tel:${contact.phone}`}" not in page:
        fail("call anchor must receive a tel: URL")
    if "dangerouslySetInnerHTML" in page:
        fail("page must not render URL parameters as HTML")
    if "decodeParkingContact" not in page or "decodeCompactPayload" not in codec:
        fail("parking page must decode its URL through the typed codec")
    if "/simulator" in page or "打开模拟器" in page or "返回模拟器" in page:
        fail("parking page must not link back to the simulator")
    for required in (
        "Content-Security-Policy",
        "wasm-unsafe-eval",
        "object-src 'none'",
        "base-uri 'self'",
    ):
        if required not in assets:
            fail(f"site security policy is missing {required}")
    if shutil.which("bun"):
        run_tool(
            [
                "bun",
                "run",
                "--cwd",
                "web",
                "test",
                "tests/parking",
            ]
        )


def make_commands(
    phone: str,
    surname: str = "张",
    province: str = "沪",
    plate_number: str = "A12345",
    width: int = 684,
) -> list[dict]:
    right_key = 0 if width > 684 else 2
    if width > 684:
        plate_field = (520, 200)
        label_field = (520, 325)
        p_columns, p_gap, p_grid_x, p_grid_y, p_cell_height = 8, 10, 40, 244, 64
        s_columns, s_gap, s_grid_x, s_grid_y, s_cell_height = 7, 8, 40, 240, 60
    else:
        plate_field = (200, 390)
        label_field = (200, 535)
        p_columns, p_gap, p_grid_x, p_grid_y, p_cell_height = 5, 10, 40, 302, 74
        s_columns, s_gap, s_grid_x, s_grid_y, s_cell_height = 6, 10, 40, 368, 94

    p_cell_width = (width - 80 - p_gap * (p_columns - 1)) // p_columns
    province_index = PROVINCES.index(province)
    province_column = province_index % p_columns
    province_row = province_index // p_columns
    province_x = p_grid_x + province_column * (p_cell_width + p_gap) + p_cell_width // 2
    province_y = p_grid_y + province_row * (p_cell_height + p_gap) + p_cell_height // 2

    s_cell_width = (width - 80 - s_gap * (s_columns - 1)) // s_columns
    surname_index = SURNAMES.index(surname)
    surname_column = surname_index % s_columns
    surname_row = surname_index // s_columns
    surname_x = s_grid_x + surname_column * (s_cell_width + s_gap) + s_cell_width // 2
    surname_y = s_grid_y + surname_row * (s_cell_height + s_gap) + s_cell_height // 2
    return [
        {"cmd": "key", "key": right_key},
        {"cmd": "input", "ok": True, "text": phone},
        {"cmd": "touch", "ev": "up", "x": plate_field[0], "y": plate_field[1]},
        {"cmd": "touch", "ev": "up", "x": province_x, "y": province_y},
        {"cmd": "input", "ok": True, "text": plate_number},
        {"cmd": "touch", "ev": "up", "x": label_field[0], "y": label_field[1]},
        {"cmd": "touch", "ev": "up", "x": surname_x, "y": surname_y},
        {"cmd": "key", "key": right_key},
    ]


def run_simulator(data_dir: Path, commands: list[dict], width: int = 684, height: int = 1216):
    args = [
        "texlua",
        "tools/simulator_runtime.lua",
        "apps/parking",
        str(data_dir),
        str(width),
        str(height),
        "lf7817.parking",
        "停车码",
        "zh",
    ]
    input_text = "\n".join(json.dumps(command, ensure_ascii=False) for command in commands)
    if input_text:
        input_text += "\n"
    output = run_tool(args, input_text=input_text)
    objects = []
    for line in output.splitlines():
        try:
            objects.append(json.loads(line))
        except json.JSONDecodeError:
            fail(f"simulator emitted invalid JSON: {line[:120]}")
    for item in objects:
        if item.get("type") == "error":
            fail(f"simulator error: {item.get('message') or item}")
    return objects


def extract_matrix(objects: list[dict]) -> list[list[bool]]:
    last_clear = -1
    for index, item in enumerate(objects):
        if item.get("op") == "clear":
            last_clear = index
    if last_clear < 0:
        fail("parking card did not draw")
    fills = [
        item
        for item in objects[last_clear + 1 :]
        if item.get("op") == "fill"
        and item.get("color") == 13
        and item.get("h") == 10
        and item.get("w", 0) >= 10
    ]
    if not fills:
        fail("QR module fills were not found")
    origin_x = min(item["x"] for item in fills)
    origin_y = min(item["y"] for item in fills)
    matrix = [[False] * 41 for _ in range(41)]
    for item in fills:
        column = (item["x"] - origin_x) // 10
        row = (item["y"] - origin_y) // 10
        if not (0 <= row < 41):
            fail("QR module row outside Version 6 matrix")
        for offset in range(item["w"] // 10):
            if not (0 <= column + offset < 41):
                fail("QR module column outside Version 6 matrix")
            matrix[row][column + offset] = True
    return matrix


def check_text_fit(objects: list[dict], label: str):
    for item in objects:
        if item.get("op") != "text" or item.get("max_width") is None:
            continue
        measured = item.get("measured_width", 0)
        limit = item["max_width"]
        if measured > limit + 0.5:
            fail(
                f"{label} text was truncated: {item.get('text')!r} "
                f"({measured:.1f} > {limit})"
            )


GF_EXP = [0] * 510
GF_LOG = [0] * 256
_value = 1
for _index in range(510):
    GF_EXP[_index] = _value
    if _index < 255:
        GF_LOG[_value] = _index
    _value <<= 1
    if _value >= 256:
        _value ^= 0x11D


def gf_mul(first: int, second: int) -> int:
    if first == 0 or second == 0:
        return 0
    return GF_EXP[GF_LOG[first] + GF_LOG[second]]


def check_finder(matrix: list[list[bool]], left: int, top: int):
    pattern = (
        "1111111",
        "1000001",
        "1011101",
        "1011101",
        "1011101",
        "1000001",
        "1111111",
    )
    for y, row in enumerate(pattern):
        actual = "".join("1" if matrix[top + y][left + x] else "0" for x in range(7))
        if actual != row:
            fail(f"finder pattern mismatch at {left},{top}")


def decode_version6_m(matrix: list[list[bool]]) -> str:
    size = 41
    check_finder(matrix, 0, 0)
    check_finder(matrix, size - 7, 0)
    check_finder(matrix, 0, size - 7)
    if not all(matrix[6][x] == (x % 2 == 0) for x in range(8, size - 8)):
        fail("horizontal timing pattern is invalid")
    if not all(matrix[y][6] == (y % 2 == 0) for y in range(8, size - 8)):
        fail("vertical timing pattern is invalid")
    if not matrix[33][8]:
        fail("dark module is missing")

    first_format = 0
    for index in range(6):
        first_format |= int(matrix[index][8]) << index
    first_format |= int(matrix[7][8]) << 6
    first_format |= int(matrix[8][8]) << 7
    first_format |= int(matrix[8][7]) << 8
    for index in range(9, 15):
        first_format |= int(matrix[8][14 - index]) << index

    second_format = 0
    for index in range(8):
        second_format |= int(matrix[8][size - 1 - index]) << index
    for index in range(8, 15):
        second_format |= int(matrix[size - 15 + index][8]) << index
    if first_format != second_format:
        fail("format information copies disagree")

    unmasked_format = first_format ^ 0x5412
    format_data = unmasked_format >> 10
    format_remainder = unmasked_format & 0x3FF
    division = format_data << 10
    for index in range(14, 9, -1):
        if (division >> index) & 1:
            division ^= 0x537 << (index - 10)
    if division != format_remainder:
        fail("format BCH code is invalid")
    if format_data >> 3 != 0:
        fail("QR error correction level is not M")
    mask = format_data & 7

    fixed = [[False] * size for _ in range(size)]

    def set_fixed(x: int, y: int):
        if 0 <= x < size and 0 <= y < size:
            fixed[y][x] = True

    for index in range(size):
        set_fixed(6, index)
        set_fixed(index, 6)
    for center_x, center_y in ((3, 3), (size - 4, 3), (3, size - 4)):
        for offset_y in range(-4, 5):
            for offset_x in range(-4, 5):
                set_fixed(center_x + offset_x, center_y + offset_y)
    for offset_y in range(-2, 3):
        for offset_x in range(-2, 3):
            set_fixed(34 + offset_x, 34 + offset_y)
    for index in range(6):
        set_fixed(8, index)
    set_fixed(8, 7)
    set_fixed(8, 8)
    set_fixed(7, 8)
    for index in range(9, 15):
        set_fixed(14 - index, 8)
    for index in range(8):
        set_fixed(size - 1 - index, 8)
    for index in range(8, 15):
        set_fixed(8, size - 15 + index)
    set_fixed(8, 33)

    def mask_cell(x: int, y: int) -> bool:
        if mask == 0:
            return (x + y) % 2 == 0
        if mask == 1:
            return y % 2 == 0
        if mask == 2:
            return x % 3 == 0
        if mask == 3:
            return (x + y) % 3 == 0
        if mask == 4:
            return (y // 2 + x // 3) % 2 == 0
        if mask == 5:
            return (x * y) % 2 + (x * y) % 3 == 0
        if mask == 6:
            return ((x * y) % 2 + (x * y) % 3) % 2 == 0
        return ((x + y) % 2 + (x * y) % 3) % 2 == 0

    bits: list[int] = []
    right = size - 1
    while right >= 1:
        if right == 6:
            right = 5
        upward = ((right + 1) & 2) == 0
        for vertical in range(size):
            y = size - 1 - vertical if upward else vertical
            for offset in range(2):
                x = right - offset
                if not fixed[y][x]:
                    bits.append(int(matrix[y][x] ^ mask_cell(x, y)))
        right -= 2
    if len(bits) != 172 * 8 + 7:
        fail(f"unexpected Version 6 module bit count: {len(bits)}")

    codewords = []
    for index in range(172):
        value = 0
        for bit in bits[index * 8 : index * 8 + 8]:
            value = (value << 1) | bit
        codewords.append(value)

    data_blocks = [[] for _ in range(4)]
    ec_blocks = [[] for _ in range(4)]
    position = 0
    for _ in range(27):
        for block in range(4):
            data_blocks[block].append(codewords[position])
            position += 1
    for _ in range(16):
        for block in range(4):
            ec_blocks[block].append(codewords[position])
            position += 1
    if position != 172:
        fail("codeword deinterleave failed")

    for block in range(4):
        full_block = data_blocks[block] + ec_blocks[block]
        for syndrome_index in range(16):
            syndrome = 0
            for byte in full_block:
                syndrome = gf_mul(syndrome, GF_EXP[syndrome_index]) ^ byte
            if syndrome != 0:
                fail(f"Reed-Solomon syndrome is non-zero in block {block}")

    data_bits: list[int] = []
    for block in data_blocks:
        for byte in block:
            for shift in range(7, -1, -1):
                data_bits.append((byte >> shift) & 1)

    def take(count: int) -> int:
        value = 0
        for _ in range(count):
            value = (value << 1) | data_bits.pop(0)
        return value

    if take(4) != 4:
        fail("QR payload is not byte mode")
    length = take(8)
    payload = bytes(take(8) for _ in range(length))
    try:
        return payload.decode("utf-8")
    except UnicodeDecodeError as exc:
        fail(f"QR payload is not UTF-8: {exc}")


def decode_compact_url(url: str) -> dict[str, str]:
    prefix = "https://lf7817.github.io/lumi_apps/parking/?d="
    if not url.startswith(prefix):
        fail(f"unexpected QR page URL: {url}")
    encoded = url[len(prefix) :]
    try:
        raw = base64.urlsafe_b64decode(encoded + "=" * ((4 - len(encoded) % 4) % 4))
    except Exception as exc:
        fail(f"compact QR payload is not Base64URL: {exc}")
    if len(raw) < 10:
        fail("compact QR payload is too short")
    flags = raw[0]
    if flags & ~7:
        fail("compact QR payload has unknown flags")
    nibbles = []
    for byte in raw[1:9]:
        nibbles.extend((byte >> 4, byte & 15))
    digits = []
    index = 0
    while index < 15 and nibbles[index] != 15:
        if nibbles[index] > 9:
            fail("compact QR phone contains a non-decimal nibble")
        digits.append(str(nibbles[index]))
        index += 1
    while index < 16:
        if nibbles[index] != 15:
            fail("compact QR phone padding is invalid")
        index += 1
    phone = ("+" if flags & 1 else "") + "".join(digits)
    position = 9
    label = ""
    if flags & 2:
        if position >= len(raw):
            fail("compact QR label length is missing")
        length = raw[position]
        position += 1
        if not 1 <= length <= 24 or position + length > len(raw):
            fail("compact QR label length is invalid")
        try:
            label = raw[position : position + length].decode("utf-8")
        except UnicodeDecodeError as exc:
            fail(f"compact QR label is not UTF-8: {exc}")
        position += length
    plate = ""
    if flags & 4:
        if position + 2 > len(raw):
            fail("compact QR plate header is missing")
        province_index = raw[position]
        length = raw[position + 1]
        position += 2
        if province_index >= len(PROVINCES) or not 5 <= length <= 7 or position + length > len(raw):
            fail("compact QR plate header is invalid")
        remainder = raw[position : position + length].decode("ascii", errors="strict")
        position += length
        plate = PROVINCES[province_index] + remainder
    if position != len(raw):
        fail("compact QR payload has trailing bytes")
    return {"phone": phone, "label": label, "plate": plate}


def check_simulator():
    with tempfile.TemporaryDirectory(prefix="parking-check-") as directory:
        data_dir = Path(directory)
        commands = make_commands("13800000001", "张", "沪", "A12345")
        commands.append({"cmd": "key", "key": 2})
        commands.append({"cmd": "timer", "now_ms": 2000})
        objects = run_simulator(data_dir, commands)
        check_text_fit(objects, "portrait")
        wallpaper_toasts = [
            item.get("text")
            for item in objects
            if item.get("type") == "toast"
        ]
        if wallpaper_toasts != ["已设为锁屏壁纸"]:
            fail(f"unexpected overlays around wallpaper capture: {wallpaper_toasts}")
        if not any(
            item.get("type") == "toast" and item.get("text") == "已设为锁屏壁纸"
            for item in objects
        ):
            fail("simulated lock.capture did not complete the wallpaper action")
        payload = decode_version6_m(extract_matrix(objects))
        contact = decode_compact_url(payload)
        if contact != {
            "phone": "13800000001",
            "label": "张先生",
            "plate": "沪A12345",
        }:
            fail(f"QR payload mismatch: {contact}")
        config_path = data_dir / "config.json"
        config_raw = config_path.read_text(encoding="utf-8")
        if json.loads(config_raw) != {
            "version": 2,
            "phone": "13800000001",
            "label": "张先生",
            "plate": "沪A12345",
        }:
            fail(f"unexpected persisted config: {config_raw}")
        if len(config_raw.encode()) > 1024:
            fail("config save exceeds 1024 bytes")

        reloaded = run_simulator(
            data_dir,
            [{"cmd": "timer", "now_ms": 6000}, {"cmd": "exit"}],
        )
        if config_path.read_text(encoding="utf-8") != config_raw:
            fail("clean exit changed the saved config")
        states = [item for item in reloaded if item.get("type") == "state"]
        if not any(
            item.get("keys") == ["收起", "壁纸"]
            and item.get("keys_visible") is False
            and item.get("keep_awake") is True
            for item in states
        ):
            fail("saved config did not reload into the parking card")
        if not any(
            item.get("keys") == ["退出", "控制"]
            and item.get("keys_visible") is False
            and item.get("timer_ms") == 0
            for item in states
        ):
            fail("first-run control hint did not auto-hide")
        if not any(
            item.get("keep_awake") is False and item.get("keys_visible") is True
            for item in states
        ):
            fail("exit did not restore keep_awake and system keys")

        sleep_setup = [
            {"cmd": "timer", "now_ms": 6000},
            {"cmd": "touch", "ev": "up", "x": 10, "y": 10},
            {"cmd": "touch", "ev": "up", "x": 260, "y": 1110},
        ]
        settings_objects = run_simulator(data_dir, sleep_setup)
        check_text_fit(settings_objects, "auto-sleep settings")
        settings_texts = [
            item.get("text")
            for item in settings_objects
            if item.get("op") == "text"
        ]
        for required in (
            "自动休眠",
            "空闲约 15 秒后进入浅睡",
            "触摸或物理键暂停，按电源键唤醒并退出休眠",
            "插着电源时不会进入休眠",
            "浅睡时屏幕仍保留停车牌",
        ):
            if required not in settings_texts:
                fail(f"parking settings missing auto-sleep copy: {required}")

        sleep_objects = run_simulator(
            data_dir,
            sleep_setup + [{"cmd": "touch", "ev": "up", "x": 342, "y": 964}],
        )
        sleep_states = [
            item for item in sleep_objects if item.get("type") == "state"
        ]
        if not any(
            item.get("keep_awake") is False
            and item.get("timer_ms") == 3600000
            and item.get("keys_visible") is False
            for item in sleep_states
        ):
            fail("auto-sleep did not request light sleep and arm its timer")

        wake_objects = run_simulator(
            data_dir,
            sleep_setup
            + [
                {"cmd": "touch", "ev": "up", "x": 342, "y": 964},
                {"cmd": "wake"},
            ],
        )
        wake_states = [
            item for item in wake_objects if item.get("type") == "state"
        ]
        if not any(
            item.get("keep_awake") is True
            and item.get("timer_ms") == 1000
            and item.get("keys_visible") is False
            for item in wake_states
        ):
            fail("power wake did not exit auto-sleep and restore the controls hint")

        pinyin_commands = sleep_setup + [
            {"cmd": "touch", "ev": "up", "x": 200, "y": 535},
            {"cmd": "touch", "ev": "up", "x": 342, "y": 319},
            {"cmd": "input", "ok": True, "text": "ji"},
        ]
        pinyin_objects = run_simulator(data_dir, pinyin_commands)
        check_text_fit(pinyin_objects, "pinyin picker")
        pinyin_texts = [
            item.get("text")
            for item in pinyin_objects
            if item.get("op") == "text"
        ]
        if "拼音：ji · 第 1 / 4 页 · 共 103 个候选" not in pinyin_texts:
            fail("pinyin picker did not render the first candidate page")
        for required in ("输入拼音", "删除末字", "保存", "先生", "女士", "无称谓"):
            if required not in pinyin_texts:
                fail(f"pinyin picker missing control: {required}")

        landscape_dir = Path(directory) / "landscape"
        landscape_dir.mkdir()
        (landscape_dir / "config.json").write_text(
            json.dumps(
                {
                    "version": 2,
                    "phone": "+861380000000012",
                    "label": "张先生的停车位置",
                    "plate": "沪AD12345",
                },
                ensure_ascii=False,
            ),
            encoding="utf-8",
        )
        landscape = run_simulator(
            landscape_dir,
            [{"cmd": "exit"}],
            width=1216,
            height=684,
        )
        check_text_fit(landscape, "landscape")
        longest = decode_version6_m(extract_matrix(landscape))
        if len(longest.encode("utf-8")) > 106:
            fail(f"maximum QR URL exceeds Version 6 M: {len(longest.encode())}")
        if decode_compact_url(longest) != {
            "phone": "+861380000000012",
            "label": "张先生的停车位置",
            "plate": "沪AD12345",
        }:
            fail("maximum compact QR payload did not round-trip")

        for bad in (
            "{broken",
            '{"version":99,"phone":"13800000001","label":"张先生"}',
            '{"version":2,"phone":"###","label":"张先生","plate":"沪A12345"}',
        ):
            corrupt_dir = Path(directory) / f"corrupt-{abs(hash(bad))}"
            corrupt_dir.mkdir()
            (corrupt_dir / "config.json").write_text(bad, encoding="utf-8")
            result = run_simulator(corrupt_dir, [{"cmd": "exit"}])
            states = [item for item in result if item.get("type") == "state"]
            if not any(item.get("keys") == ["退出", "填号码"] for item in states):
                fail(f"invalid save did not fall back to setup: {bad}")


def check_package():
    with tempfile.TemporaryDirectory(prefix="parking-package-") as directory:
        output = Path(directory) / "lf7817.parking.dap"
        run_tool(["python3", "tools/pack_dap.py", "apps/parking", "-o", directory])
        with zipfile.ZipFile(output) as archive:
            names = set(archive.namelist())
            required = {
                "manifest.json",
                "payload/i18n.json",
                "payload/icons/read_0.png",
                "payload/main.lua",
                "payload/lib/contact.lua",
                "payload/lib/pinyin.lua",
            }
            if not required <= names:
                fail(f"DAP missing entries: {sorted(required - names)}")
            if archive.read("payload/main.lua") != MAIN.read_bytes():
                fail("DAP main.lua differs from source")
            for source in SOURCE_FILES:
                module = source.relative_to(APP / "src").as_posix()
                packaged = f"payload/{module}"
                if archive.read(packaged) != source.read_bytes():
                    fail(f"DAP {packaged} differs from source")


def main():
    check_manifest()
    check_i18n()
    check_icon()
    check_static_source()
    check_page()
    if shutil.which("texlua"):
        check_simulator()
    check_package()
    print("parking checks passed")


if __name__ == "__main__":
    main()
