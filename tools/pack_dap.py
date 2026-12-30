#!/usr/bin/env python3
"""Pack a Read Pico DAP v1 source application.

This follows the official Lumi DAP v1 SDK input layout:

    <app_dir>/
      manifest.json
      src/
        main.lua
        icons/read_0.png
        ...

The generated package uses the runtime layout consumed by firmware:

    manifest.json
    payload/i18n.json
    payload/main.lua
    payload/icons/read_0.png
    ...
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import shutil
import subprocess
import zipfile
from pathlib import Path
from typing import Any


APP_ID_RE = re.compile(r"^[a-z0-9]+(?:[._-][a-z0-9]+)*$")
SEMVER_RE = re.compile(
    r"^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)"
    r"(?:-(alpha|beta)\.[1-9]\d*)?$"
)
REQUIRED_LANGS = ("zh-Hans-CN", "zh-Hant-TW", "en-US")
FIXED_ZIP_TIME = (1980, 1, 1, 0, 0, 0)
SOURCE_DIR = "src"
PAYLOAD_DIR = "payload"
MAX_APP_ID_BYTES = 32
MAX_NAME_BYTES = 48
MAX_I18N_BYTES = 256
MAX_MANIFEST_BYTES = 1024
MAX_CAPABILITIES = 12
MAX_CAPABILITY_BYTES = 31
MAX_ARCHIVE_PATH_BYTES = 63
MAX_ICON_BYTES = 64 * 1024
MAX_MAIN_BYTES = 256 * 1024
MAX_MODULE_BYTES = 128 * 1024


class DapError(ValueError):
    pass


def utf8_length(value: str) -> int:
    return len(value.encode("utf-8"))


def read_json_object(path: Path) -> dict[str, Any]:
    if not path.is_file():
        raise DapError(f"missing required file: {path}")
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as error:
        raise DapError(f"invalid UTF-8 JSON in {path}: {error}") from error
    if not isinstance(value, dict):
        raise DapError(f"{path} must contain a JSON object")
    return value


def validate_relative_path(value: Any, label: str) -> str:
    if not isinstance(value, str) or not value:
        raise DapError(f"{label} must be a non-empty relative path")
    if value.startswith("/") or "\\" in value or "\0" in value:
        raise DapError(f"{label} must be relative and use forward slashes")
    if any(part in ("", ".", "..") for part in value.split("/")):
        raise DapError(f"{label} contains an unsafe path component")
    try:
        value.encode("ascii")
    except UnicodeEncodeError as error:
        raise DapError(f"{label} must contain only ASCII characters") from error
    return value


def archive_path_for(source_rel: str, label: str) -> str:
    normalized = source_rel.replace("\\", "/").lstrip("/")
    if normalized.startswith(f"{SOURCE_DIR}/"):
        result = f"{PAYLOAD_DIR}/{normalized[len(SOURCE_DIR) + 1:]}"
    elif normalized.startswith(f"{PAYLOAD_DIR}/"):
        result = normalized
    else:
        result = f"{PAYLOAD_DIR}/{normalized}"
    validate_relative_path(result, label)
    if utf8_length(result) > MAX_ARCHIVE_PATH_BYTES:
        raise DapError(
            f"{label} exceeds {MAX_ARCHIVE_PATH_BYTES} bytes in the DAP archive"
        )
    return result


def validate_capabilities(value: Any) -> list[str]:
    if value is None:
        return []
    if not isinstance(value, list):
        raise DapError("manifest.capabilities must be a string array")
    if len(value) > MAX_CAPABILITIES:
        raise DapError(
            f"manifest.capabilities allows at most {MAX_CAPABILITIES} entries"
        )
    capabilities: list[str] = []
    for capability in value:
        if not isinstance(capability, str) or not capability:
            raise DapError("manifest.capabilities entries must be non-empty strings")
        if utf8_length(capability) > MAX_CAPABILITY_BYTES:
            raise DapError(
                f"capability {capability!r} exceeds {MAX_CAPABILITY_BYTES} bytes"
            )
        capabilities.append(capability)
    if len(set(capabilities)) != len(capabilities):
        raise DapError("manifest.capabilities contains duplicates")
    return capabilities


def validate_names(value: Any, overrides: dict[str, str] | None) -> dict[str, str]:
    if not isinstance(value, dict):
        raise DapError(
            "manifest.name must be an object with zh-Hans-CN / zh-Hant-TW / en-US"
        )
    names: dict[str, str] = {}
    for locale in REQUIRED_LANGS:
        raw = (overrides or {}).get(locale, value.get(locale))
        if not isinstance(raw, str) or not raw.strip():
            raise DapError(f"manifest.name is missing a non-empty {locale} value")
        name = raw.strip()
        if utf8_length(name) > MAX_NAME_BYTES:
            raise DapError(
                f"manifest.name[{locale!r}] exceeds {MAX_NAME_BYTES} UTF-8 bytes"
            )
        names[locale] = name
    return names


def validate_icon(path: Path) -> None:
    if not path.is_file():
        raise DapError(f"missing device icon: {path}")
    if path.stat().st_size > MAX_ICON_BYTES:
        raise DapError(f"device icon exceeds 64 KiB: {path}")
    if path.suffix.lower() not in {".png", ".jpg", ".jpeg"}:
        raise DapError(f"device icon must be PNG or JPEG: {path}")
    head = path.read_bytes()[:12]
    is_png = head.startswith(b"\x89PNG\r\n\x1a\n")
    is_jpeg = head.startswith(b"\xff\xd8\xff")
    if not (is_png or is_jpeg):
        raise DapError(f"device icon is not a valid PNG or JPEG file: {path}")


def check_lua_syntax(lua_path: Path, compiler: str | None) -> None:
    if compiler is None:
        return
    result = subprocess.run(
        [compiler, "-p", str(lua_path)],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        raise DapError(
            f"Lua syntax error in {lua_path}:\n{result.stderr.strip()}"
        )


def lua_compiler() -> str | None:
    return shutil.which("luac") or shutil.which("texluac")


def inspect_device_entries(
    app_dir: Path,
    devices: Any,
) -> list[dict[str, Any]]:
    if not isinstance(devices, list) or not devices:
        raise DapError("manifest.device must be a non-empty array")

    packed_devices: list[dict[str, Any]] = []
    has_read_0 = False
    for device in devices:
        if not isinstance(device, dict):
            raise DapError("manifest.device entries must be objects")
        series = device.get("series")
        model = device.get("model")
        edition = device.get("edition")
        if (
            not isinstance(series, str)
            or not series
            or not isinstance(model, str)
            or not model
            or not isinstance(edition, int)
            or isinstance(edition, bool)
        ):
            raise DapError(f"invalid device target: {device!r}")

        packed: dict[str, Any] = {
            "series": series,
            "model": model,
            "edition": edition,
        }
        icon = device.get("icon")
        if icon is not None:
            if not isinstance(icon, str) or not icon:
                raise DapError("device.icon must be a non-empty relative path")
            source_icon = app_dir / icon
            validate_relative_path(icon, "device.icon")
            validate_icon(source_icon)
            packed["icon"] = archive_path_for(icon, "device.icon")

        entry = device.get("entry")
        if entry is not None:
            if not isinstance(entry, str) or not entry:
                raise DapError("device.entry must be a non-empty relative path")
            packed["entry"] = archive_path_for(entry, "device.entry")

        if series == "read" and model == "read_0" and edition == 1:
            has_read_0 = True
        packed_devices.append(packed)

    if not has_read_0:
        raise DapError(
            'manifest.device must declare {"series":"read","model":"read_0","edition":1}'
        )
    return packed_devices


def read_package_metadata(
    app_dir: Path,
    *,
    app_id_override: str | None = None,
    version_override: str | None = None,
    capability_overrides: list[str] | None = None,
    name_overrides: dict[str, str] | None = None,
) -> tuple[dict[str, Any], dict[str, str]]:
    manifest = read_json_object(app_dir / "manifest.json")
    if manifest.get("formatVersion") != 1:
        raise DapError("manifest.formatVersion must be 1")

    app_id = app_id_override if app_id_override is not None else manifest.get("appId")
    if (
        not isinstance(app_id, str)
        or not (1 <= utf8_length(app_id) <= 32)
        or not APP_ID_RE.fullmatch(app_id)
    ):
        raise DapError(
            "invalid appId: expected 1..32 ASCII bytes matching "
            "lowercase dot-separated segments"
        )

    version = (
        version_override if version_override is not None else manifest.get("version")
    )
    if (
        not isinstance(version, str)
        or not (1 <= utf8_length(version) <= 31)
        or not SEMVER_RE.fullmatch(version)
    ):
        raise DapError(
            "invalid version: expected SemVer such as 1.0.0 or 1.2.0-beta.1"
        )

    names = validate_names(manifest.get("name"), name_overrides)
    i18n_bytes = json.dumps(
        names, ensure_ascii=False, separators=(",", ":")
    ).encode("utf-8")
    if len(i18n_bytes) > MAX_I18N_BYTES:
        raise DapError(
            f"generated payload/i18n.json exceeds {MAX_I18N_BYTES} bytes"
        )

    packed_devices = inspect_device_entries(app_dir, manifest.get("device"))
    capabilities = validate_capabilities(
        capability_overrides
        if capability_overrides is not None
        else manifest.get("capabilities")
    )

    packed_manifest = {
        "formatVersion": 1,
        "appId": app_id,
        "version": version,
        "device": packed_devices,
        "capabilities": capabilities,
    }
    manifest_bytes = json.dumps(
        packed_manifest, ensure_ascii=False, separators=(",", ":")
    ).encode("utf-8")
    if len(manifest_bytes) > MAX_MANIFEST_BYTES:
        raise DapError(
            f"packed manifest.json exceeds {MAX_MANIFEST_BYTES} bytes"
        )
    return packed_manifest, names


def read_text_source(path: Path, limit: int, label: str) -> bytes:
    if not path.is_file():
        raise DapError(f"missing required file: {path}")
    data = path.read_bytes()
    if len(data) > limit:
        raise DapError(f"{label} exceeds {limit // 1024} KiB: {path}")
    if not data:
        raise DapError(f"{label} is empty: {path}")
    if b"\x00" in data:
        raise DapError(f"{label} must not contain NUL bytes: {path}")
    try:
        data.decode("utf-8")
    except UnicodeDecodeError as error:
        raise DapError(f"{label} must be valid UTF-8: {path}") from error
    return data


def collect_entries(
    app_dir: Path,
    packed_manifest: dict[str, Any],
    names: dict[str, str],
) -> dict[str, bytes]:
    src_dir = app_dir / SOURCE_DIR
    if not src_dir.is_dir():
        raise DapError(f"missing source directory: {src_dir}")

    manifest_bytes = json.dumps(
        packed_manifest, ensure_ascii=False, separators=(",", ":")
    ).encode("utf-8")
    i18n_bytes = json.dumps(
        names, ensure_ascii=False, separators=(",", ":")
    ).encode("utf-8")
    entries: dict[str, bytes] = {
        "manifest.json": manifest_bytes,
        f"{PAYLOAD_DIR}/i18n.json": i18n_bytes,
    }

    compiler = lua_compiler()
    main_path = src_dir / "main.lua"
    main_bytes = read_text_source(main_path, MAX_MAIN_BYTES, "src/main.lua")
    if main_bytes.startswith(b"LMC1"):
        raise DapError("DAP applications must use plain Lua, not LMC1")
    check_lua_syntax(main_path, compiler)
    entries[f"{PAYLOAD_DIR}/main.lua"] = main_bytes

    for path in sorted(src_dir.rglob("*")):
        if not path.is_file():
            continue
        relative_to_src = path.relative_to(src_dir)
        if any(part.startswith(".") for part in relative_to_src.parts):
            continue
        source_relative = path.relative_to(app_dir).as_posix()
        validate_relative_path(source_relative, "src file")
        arcname = archive_path_for(source_relative, "src file")
        if arcname in {"manifest.json", f"{PAYLOAD_DIR}/i18n.json"}:
            raise DapError(f"src file collides with generated package file: {path}")
        if arcname in entries:
            continue
        if path.suffix.lower() == ".lua":
            data = read_text_source(path, MAX_MODULE_BYTES, "Lua source")
            check_lua_syntax(path, compiler)
        else:
            data = path.read_bytes()
            if len(data) > MAX_MODULE_BYTES:
                raise DapError(f"package asset exceeds 128 KiB: {path}")
        entries[arcname] = data

    for device in packed_manifest["device"]:
        icon = device.get("icon")
        if not icon or icon in entries:
            continue
        relative_icon = icon.removeprefix(f"{PAYLOAD_DIR}/")
        source_icon = app_dir / relative_icon
        if not source_icon.is_file():
            source_icon = app_dir / SOURCE_DIR / relative_icon
        validate_icon(source_icon)
        entries[icon] = source_icon.read_bytes()
    return entries


def pack_dap(
    app_dir: Path,
    out_dir: Path,
    *,
    app_id_override: str | None = None,
    version_override: str | None = None,
    capability_overrides: list[str] | None = None,
    name_overrides: dict[str, str] | None = None,
) -> dict[str, Any]:
    app_dir = app_dir.resolve()
    out_dir = out_dir.resolve()
    manifest, names = read_package_metadata(
        app_dir,
        app_id_override=app_id_override,
        version_override=version_override,
        capability_overrides=capability_overrides,
        name_overrides=name_overrides,
    )
    entries = collect_entries(app_dir, manifest, names)

    out_dir.mkdir(parents=True, exist_ok=True)
    dap_path = out_dir / f"{manifest['appId']}.dap"
    with zipfile.ZipFile(dap_path, "w") as archive:
        for arcname in sorted(entries):
            info = zipfile.ZipInfo(filename=arcname, date_time=FIXED_ZIP_TIME)
            info.compress_type = zipfile.ZIP_STORED
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            archive.writestr(info, entries[arcname])

    raw = dap_path.read_bytes()
    return {
        "path": dap_path,
        "app_id": manifest["appId"],
        "entries": entries,
        "size": len(raw),
        "sha256": hashlib.sha256(raw).hexdigest(),
    }


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Pack a Read Pico (read_0) DAP v1 application"
    )
    parser.add_argument(
        "app_dir",
        type=Path,
        help="application directory containing manifest.json and src/",
    )
    parser.add_argument(
        "-o",
        "--output",
        type=Path,
        default=Path("build/dap"),
        help="output directory (default: build/dap)",
    )
    args = parser.parse_args()
    try:
        result = pack_dap(args.app_dir, args.output)
    except DapError as error:
        parser.exit(2, f"error: {error}\n")

    print(f"Packed: {result['path']}")
    print(
        f"Size:   {result['size']} bytes "
        f"({len(result['entries'])} files, STORE)"
    )
    print(f"SHA256: {result['sha256']}")
    for name in sorted(result["entries"]):
        print(f"  {len(result['entries'][name]):>7}  {name}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
