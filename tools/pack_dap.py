#!/usr/bin/env python3
"""
Lumi Read Pico (read_0) DAP v1 打包与校验工具（对齐 Dot Builder DAP v1 外层协议）。

用法：
    python3 tools/pack_dap.py <app_dir> [-o <out_dir>]

输入目录结构（与 Dot Application Studio 保持一致）：
    <app_dir>/
    ├── manifest.json     (formatVersion=1, appId, version, name, device, capabilities, [store])
    └── src/
        ├── main.lua
        ├── icons/read_0.png
        └── ...           (可选子模块与只读资源，原样打入 payload/)

输出产物：
    <out_dir>/<appId>.dap （无压缩 STORE ZIP，固定时间戳 1980-01-01，确定性 SHA-256）
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

APP_ID_RE = re.compile(r"^[a-z0-9]+(?:[._-][a-z0-9]+)*$")
SEMVER_RE = re.compile(r"^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-(alpha|beta)\.[1-9]\d*)?$")
REQUIRED_LANGS = ("zh-Hans-CN", "zh-Hant-TW", "en-US")
FIXED_ZIP_TIME = (1980, 1, 1, 0, 0, 0)


def fail(msg: str) -> None:
    print(f"ERROR: {msg}", file=sys.stderr)
    sys.exit(1)


def to_payload_rel(src_rel: str) -> str:
    norm = src_rel.replace("\\", "/").lstrip("/")
    if norm.startswith("src/"):
        return "payload/" + norm[4:]
    if norm.startswith("payload/"):
        return norm
    return "payload/" + norm


def check_lua_syntax(lua_path: Path) -> None:
    luac = shutil.which("luac")
    if not luac:
        return
    res = subprocess.run([luac, "-p", str(lua_path)], capture_output=True, text=True)
    if res.returncode != 0:
        fail(f"Lua syntax error in {lua_path}:\n{res.stderr.strip()}")


def pack_dap(app_dir: Path, out_dir: Path) -> Path:
    man_path = app_dir / "manifest.json"
    src_dir = app_dir / "src"
    if not man_path.is_file():
        fail(f"missing {man_path}")
    if not src_dir.is_dir():
        fail(f"missing {src_dir}")

    try:
        man = json.loads(man_path.read_text(encoding="utf-8"))
    except Exception as exc:
        fail(f"invalid manifest.json: {exc}")

    if man.get("formatVersion") != 1:
        fail("manifest.formatVersion must be 1")

    app_id = man.get("appId", "")
    if not isinstance(app_id, str) or not (1 <= len(app_id) <= 32) or not APP_ID_RE.match(app_id):
        fail(f"invalid appId: {app_id!r} (must be 1..32 ASCII [a-z0-9._-])")

    version = man.get("version", "")
    if not isinstance(version, str) or len(version) > 31 or not SEMVER_RE.match(version):
        fail(f"invalid version: {version!r} (must be SemVer <= 31 chars)")

    name_obj = man.get("name")
    if not isinstance(name_obj, dict):
        fail("manifest.name must be an object with zh-Hans-CN / zh-Hant-TW / en-US")
    i18n: dict[str, str] = {}
    for lang in REQUIRED_LANGS:
        val = name_obj.get(lang)
        if not isinstance(val, str) or not val.strip():
            fail(f"manifest.name missing required key {lang!r}")
        raw_bytes = val.strip().encode("utf-8")
        if not (1 <= len(raw_bytes) <= 48):
            fail(f"manifest.name[{lang!r}] must be 1..48 UTF-8 bytes")
        i18n[lang] = val.strip()

    i18n_bytes = json.dumps(i18n, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    if len(i18n_bytes) > 256:
        fail(f"payload/i18n.json exceeds 256 bytes ({len(i18n_bytes)} bytes)")

    devices = man.get("device")
    if not isinstance(devices, list) or not devices:
        fail("manifest.device must be a non-empty array")

    packed_devices = []
    has_read_0 = False
    for dev in devices:
        if not isinstance(dev, dict):
            fail("manifest.device entry must be an object")
        series = dev.get("series")
        model = dev.get("model")
        edition = dev.get("edition")
        icon = dev.get("icon", "")
        if not isinstance(series, str) or not isinstance(model, str) or not isinstance(edition, int):
            fail(f"invalid device target: {dev!r}")
        if series == "read" and model == "read_0" and edition == 1:
            has_read_0 = True
        entry = {"series": series, "model": model, "edition": edition}
        if isinstance(icon, str) and icon:
            icon_file = app_dir / icon
            if not icon_file.is_file():
                fail(f"missing device icon: {icon_file}")
            if icon_file.stat().st_size > 64 * 1024:
                fail(f"device icon exceeds 64 KiB: {icon_file}")
            entry["icon"] = to_payload_rel(icon)
        if isinstance(dev.get("entry"), str) and dev["entry"]:
            entry["entry"] = to_payload_rel(dev["entry"])
        packed_devices.append(entry)

    if not has_read_0:
        fail("manifest.device does not declare Read Pico target (series=read, model=read_0, edition=1)")

    caps = man.get("capabilities", [])
    if not isinstance(caps, list) or any(not isinstance(c, str) or not c for c in caps):
        fail("manifest.capabilities must be a string array")
    if len(set(caps)) != len(caps):
        fail("manifest.capabilities contains duplicates")

    packed_manifest = {
        "formatVersion": 1,
        "appId": app_id,
        "version": version,
        "device": packed_devices,
        "capabilities": caps,
    }
    manifest_bytes = json.dumps(packed_manifest, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    if len(manifest_bytes) > 1024:
        fail(f"packed manifest.json exceeds 1024 bytes ({len(manifest_bytes)} bytes)")

    main_lua = src_dir / "main.lua"
    if not main_lua.is_file():
        fail(f"missing {main_lua}")
    main_bytes = main_lua.read_bytes()
    if b"\x00" in main_bytes:
        fail("src/main.lua must not contain NUL bytes")
    try:
        main_bytes.decode("utf-8")
    except UnicodeDecodeError as exc:
        fail(f"src/main.lua must be valid UTF-8: {exc}")
    check_lua_syntax(main_lua)

    # 收集所有待打包条目（无目录项、确定性排序）
    entries: dict[str, bytes] = {
        "manifest.json": manifest_bytes,
        "payload/i18n.json": i18n_bytes,
    }
    for p in sorted(src_dir.rglob("*")):
        if not p.is_file():
            continue
        if any(part.startswith(".") for part in p.relative_to(src_dir).parts):
            continue
        rel = "payload/" + p.relative_to(src_dir).as_posix()
        try:
            rel.encode("ascii")
        except UnicodeEncodeError:
            fail(f"non-ASCII path in src/: {rel}")
        if len(rel) > 63:
            fail(f"path exceeds 63 bytes: {rel}")
        if p.suffix == ".lua":
            check_lua_syntax(p)
        entries[rel] = p.read_bytes()

    out_dir.mkdir(parents=True, exist_ok=True)
    dap_path = out_dir / f"{app_id}.dap"
    with zipfile.ZipFile(dap_path, "w", compression=zipfile.ZIP_STORED) as zf:
        for arcname in sorted(entries.keys()):
            zi = zipfile.ZipInfo(filename=arcname, date_time=FIXED_ZIP_TIME)
            zi.compress_type = zipfile.ZIP_STORED
            zi.create_system = 3
            zi.external_attr = 0o100644 << 16
            zf.writestr(zi, entries[arcname])

    raw = dap_path.read_bytes()
    sha = hashlib.sha256(raw).hexdigest()
    print(f"Packed: {dap_path}")
    print(f"Size:   {len(raw)} bytes ({len(entries)} files, STORE)")
    print(f"SHA256: {sha}")
    for k in sorted(entries.keys()):
        print(f"  {len(entries[k]):>7}  {k}")
    return dap_path


def main() -> None:
    ap = argparse.ArgumentParser(description="Pack a Read Pico (read_0) DAP v1 package")
    ap.add_argument("app_dir", type=Path, help="Application source directory containing manifest.json and src/")
    ap.add_argument("-o", "--output", type=Path, default=Path("build/dap"), help="Output directory (default: build/dap)")
    args = ap.parse_args()
    pack_dap(args.app_dir.resolve(), args.output.resolve())


if __name__ == "__main__":
    main()
