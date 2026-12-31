#!/usr/bin/env python3
"""Validate the Weather Brief manifest, locale files, icon, runtime and DAP."""

from __future__ import annotations

import json
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "apps" / "weather"
MANIFEST = APP / "manifest.json"
ICON = APP / "src" / "icons" / "read_0.png"
MAIN = APP / "src" / "main.lua"
SOURCE_FILES = sorted((APP / "src").rglob("*.lua"))


def fail(message: str):
    raise SystemExit(f"weather check failed: {message}")


def load_json(path: Path):
    raw = path.read_bytes()
    if len(raw) > 1024:
        fail(f"{path.relative_to(ROOT)} exceeds 1024 bytes")
    try:
        return raw, json.loads(raw.decode("utf-8"))
    except Exception as exc:
        fail(f"{path.relative_to(ROOT)} is not valid UTF-8 JSON: {exc}")


def check_manifest():
    _, manifest = load_json(MANIFEST)
    if manifest.get("formatVersion") != 1:
        fail("formatVersion must be 1")
    app_id = manifest.get("appId", "")
    if not re.fullmatch(r"[a-z0-9][a-z0-9._-]*", app_id) or len(app_id.encode()) > 32:
        fail("invalid appId")
    if app_id != "lf7817.weather":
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
    for required in ("NETWORK.HTTP", "STORAGE.FILES"):
        if required not in capabilities:
            fail(f"missing capability {required}")
    if "POWER.KEEP_AWAKE" in capabilities:
        fail("weather auto-sleep uses sys.doze and must not claim POWER.KEEP_AWAKE")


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


def run_tool(args: list[str]):
    result = subprocess.run(args, cwd=ROOT, text=True, capture_output=True)
    if result.returncode != 0:
        sys.stderr.write(result.stdout)
        sys.stderr.write(result.stderr)
        fail(f"command failed: {' '.join(args)}")


def check_code():
    if shutil.which("texluac"):
        for source in SOURCE_FILES:
            run_tool(["texluac", "-p", str(source.relative_to(ROOT))])
    if shutil.which("texlua"):
        run_tool(["texlua", "tools/check_weather_runtime.lua"])

    main_text = MAIN.read_text(encoding="utf-8")
    if len(main_text.encode("utf-8")) > 160_000:
        fail("main.lua grew beyond the compact weather-app budget")
    for source in SOURCE_FILES:
        text = source.read_text(encoding="utf-8")
        if source != MAIN and len(text.encode("utf-8")) > 128 * 1024:
            fail(f"{source.relative_to(ROOT)} exceeds the 128 KiB module limit")
        for forbidden in ("io.open", "io.lines", "os.execute", "os.remove", "os.date"):
            if forbidden in text:
                fail(f"unexpected host I/O API in {source.relative_to(ROOT)}: {forbidden}")


def check_package():
    with tempfile.TemporaryDirectory(prefix="weather-check-") as directory:
        output = Path(directory) / "lf7817.weather.dap"
        run_tool(["python3", "tools/pack_dap.py", "apps/weather", "-o", directory])
        with zipfile.ZipFile(output) as archive:
            names = set(archive.namelist())
            required = {
                "manifest.json",
                "payload/i18n.json",
                "payload/icons/read_0.png",
                "payload/main.lua",
                "payload/lib/weather_data.lua",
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
    check_code()
    check_package()
    print("weather checks passed")


if __name__ == "__main__":
    main()
