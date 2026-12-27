#!/usr/bin/env python3

import argparse
import json
import re
import zipfile
from pathlib import Path
from typing import Any


LOCALES = ("zh-Hans-CN", "zh-Hant-TW", "en-US")
APP_ID_PATTERN = re.compile(r"^[a-z0-9][a-z0-9._-]*$")
ENTRY_NAME = "payload/main.lua"
I18N_NAME = "payload/i18n.json"
ICON_NAME = "payload/icons/read_0.png"
PAYLOAD_DIR = "payload"
MAX_APP_ID_BYTES = 32
MAX_VERSION_BYTES = 31
MAX_LOCALIZED_NAME_BYTES = 63
MAX_RELATIVE_PATH_BYTES = 63
MAX_CAPABILITIES = 12
MAX_CAPABILITY_BYTES = 31
MAX_METADATA_BYTES = 1024


class DapError(ValueError):
    pass


def read_json_object(path: Path) -> dict[str, Any]:
    if not path.exists():
        raise DapError(f"missing required file: {path}")
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as error:
        raise DapError(f"invalid UTF-8 JSON in {path}: {error}") from error
    if not isinstance(value, dict):
        raise DapError(f"{path} must contain a JSON object")
    return value


def utf8_length(value: str) -> int:
    return len(value.encode("utf-8"))


def validate_relative_path(value: Any, label: str) -> str:
    if not isinstance(value, str) or not value:
        raise DapError(f"{label} must be a non-empty relative path")
    if value.startswith("/") or "\\" in value or "\0" in value:
        raise DapError(f"{label} must not be absolute or contain backslashes")
    if any(part in ("", ".", "..") for part in value.split("/")):
        raise DapError(f"{label} contains an unsafe path component")
    if utf8_length(value) > MAX_RELATIVE_PATH_BYTES:
        raise DapError(f"{label} exceeds {MAX_RELATIVE_PATH_BYTES} bytes")
    return value


def parse_name_overrides(values: list[str] | None) -> dict[str, str]:
    names: dict[str, str] = {}
    for value in values or []:
        if "=" not in value:
            raise DapError(f"--name must use LOCALE=TEXT: {value}")
        locale, text = value.split("=", 1)
        if locale not in LOCALES:
            raise DapError(f"unsupported locale: {locale}")
        if not text:
            raise DapError(f"localized name for {locale} must not be empty")
        names[locale] = text
    return names


def validate_i18n(raw: dict[str, Any], overrides: dict[str, str]) -> dict[str, str]:
    names: dict[str, str] = {}
    for locale in LOCALES:
        value = overrides.get(locale, raw.get(locale))
        if not isinstance(value, str) or not value:
            raise DapError(f"payload/i18n.json is missing a non-empty {locale} name")
        if utf8_length(value) > MAX_LOCALIZED_NAME_BYTES:
            raise DapError(
                f"localized name for {locale} exceeds {MAX_LOCALIZED_NAME_BYTES} bytes"
            )
        names[locale] = value
    return names


def validate_capabilities(value: Any) -> list[str]:
    if value is None:
        return []
    if not isinstance(value, list):
        raise DapError("capabilities must be an array")
    if len(value) > MAX_CAPABILITIES:
        raise DapError(f"at most {MAX_CAPABILITIES} capabilities are allowed")
    capabilities: list[str] = []
    for capability in value:
        if not isinstance(capability, str) or not capability:
            raise DapError("capabilities must be non-empty strings")
        if utf8_length(capability) > MAX_CAPABILITY_BYTES:
            raise DapError(
                f"capability {capability!r} exceeds {MAX_CAPABILITY_BYTES} bytes"
            )
        capabilities.append(capability)
    return capabilities


def validate_manifest(
    manifest: dict[str, Any],
    app_id_override: str | None,
    version_override: str | None,
    capability_overrides: list[str] | None,
) -> tuple[str, str, list[str]]:
    if manifest.get("formatVersion") != 1:
        raise DapError("manifest.json must use formatVersion 1")

    app_id = app_id_override
    if app_id is None:
        app_id = manifest.get("appId")
    if not isinstance(app_id, str) or not APP_ID_PATTERN.fullmatch(app_id):
        raise DapError(
            "appId must contain only lowercase letters, digits, '.', '_' or '-' "
            "and must not start with punctuation"
        )
    if (
        "." not in app_id
        or app_id.startswith(".")
        or app_id.endswith(".")
        or ".." in app_id
    ):
        raise DapError(
            "appId must include a namespace prefix, for example lf7817.2048"
        )
    if utf8_length(app_id) > MAX_APP_ID_BYTES:
        raise DapError(f"appId exceeds {MAX_APP_ID_BYTES} bytes")

    version = version_override
    if version is None:
        version = manifest.get("version")
    if not isinstance(version, str) or not version:
        raise DapError("version must be a non-empty string")
    if utf8_length(version) > MAX_VERSION_BYTES:
        raise DapError(f"version exceeds {MAX_VERSION_BYTES} bytes")

    devices = manifest.get("device")
    if not isinstance(devices, list) or not devices:
        raise DapError("device must be a non-empty array")
    matched_device = False
    for device in devices:
        if not isinstance(device, dict):
            raise DapError("device entries must be objects")
        if (
            device.get("series") == "read"
            and device.get("model") == "read_0"
            and device.get("edition") == 1
        ):
            if device.get("icon") != ICON_NAME:
                raise DapError(f"read_0 device icon must be {ICON_NAME!r}")
            matched_device = True
    if not matched_device:
        raise DapError(
            "device must contain series=read, model=read_0, edition=1"
        )

    entry = manifest.get("entry")
    if entry is not None and entry != ENTRY_NAME:
        raise DapError(f"entry must be omitted or set to {ENTRY_NAME!r}")

    if capability_overrides is not None:
        capabilities = validate_capabilities(capability_overrides)
    else:
        capabilities = validate_capabilities(manifest.get("capabilities"))
    return app_id, version, capabilities


def collect_payload_files(app_dir: Path) -> list[tuple[str, bytes]]:
    payload_dir = app_dir / PAYLOAD_DIR
    if not payload_dir.is_dir():
        raise DapError(f"missing payload directory: {payload_dir}")
    reserved = {I18N_NAME, ICON_NAME, ENTRY_NAME}
    entries: list[tuple[str, bytes]] = []
    for path in sorted(payload_dir.rglob("*")):
        if not path.is_file():
            continue
        relative = path.relative_to(app_dir).as_posix()
        if any(part.startswith(".") for part in path.relative_to(app_dir).parts):
            continue
        if relative in reserved:
            continue
        validate_relative_path(relative, "payload file")
        entries.append((relative, path.read_bytes()))
    return entries


def read_package_metadata(
    app_dir: Path,
    app_id_override: str | None,
    version_override: str | None,
    capability_overrides: list[str] | None,
    name_overrides: list[str] | None,
) -> dict[str, Any]:
    manifest = read_json_object(app_dir / "manifest.json")
    app_id, version, capabilities = validate_manifest(
        manifest,
        app_id_override,
        version_override,
        capability_overrides,
    )
    i18n = validate_i18n(
        read_json_object(app_dir / I18N_NAME),
        parse_name_overrides(name_overrides),
    )

    icon_path = app_dir / ICON_NAME
    main_path = app_dir / ENTRY_NAME
    if not icon_path.is_file():
        raise DapError(f"missing icon file: {icon_path}")
    if not main_path.is_file():
        raise DapError(f"missing entry file: {main_path}")
    main_bytes = main_path.read_bytes()
    if not main_bytes:
        raise DapError(f"entry is empty: {main_path}")
    if main_bytes.startswith(b"LMC1"):
        raise DapError("DAP applications must use plain Lua, not LMC1")

    output_manifest = {
        "formatVersion": 1,
        "appId": app_id,
        "version": version,
        "device": [
            {
                "series": "read",
                "model": "read_0",
                "edition": 1,
                "icon": ICON_NAME,
            }
        ],
        "capabilities": capabilities,
    }
    manifest_bytes = json.dumps(
        output_manifest, ensure_ascii=False, separators=(",", ":")
    ).encode("utf-8")
    i18n_bytes = json.dumps(
        i18n, ensure_ascii=False, separators=(",", ":")
    ).encode("utf-8")
    if len(manifest_bytes) > MAX_METADATA_BYTES:
        raise DapError(f"manifest.json exceeds {MAX_METADATA_BYTES} bytes")
    if len(i18n_bytes) > MAX_METADATA_BYTES:
        raise DapError(f"payload/i18n.json exceeds {MAX_METADATA_BYTES} bytes")

    entries: list[tuple[str, bytes]] = [
        ("manifest.json", manifest_bytes),
        (I18N_NAME, i18n_bytes),
        (ICON_NAME, icon_path.read_bytes()),
        (ENTRY_NAME, main_bytes),
    ]
    entries.extend(collect_payload_files(app_dir))
    return {
        "app_id": app_id,
        "manifest": output_manifest,
        "entries": entries,
    }


def zip_info(name: str) -> zipfile.ZipInfo:
    info = zipfile.ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0))
    info.compress_type = zipfile.ZIP_STORED
    info.create_system = 0
    info.create_version = 20
    info.extract_version = 20
    info.flag_bits = 0
    info.external_attr = 0
    return info


def write_dap(metadata: dict[str, Any], output: Path) -> dict[str, Any]:
    output.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(output, "w") as archive:
        for name, data in metadata["entries"]:
            archive.writestr(zip_info(name), data)
    return {
        "path": output,
        "app_id": metadata["app_id"],
        "manifest": metadata["manifest"],
        "size": output.stat().st_size,
    }


def output_path_for(app_id: str, output: Path | None) -> Path:
    if output is None:
        return Path("dist") / f"{app_id}.dap"
    if output.exists() and output.is_dir():
        return output / f"{app_id}.dap"
    if output.suffix.lower() == ".dap":
        return output
    return output / f"{app_id}.dap"


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Build Lumi 1.0.4+ DAP application packages."
    )
    parser.add_argument(
        "input",
        type=Path,
        help="An app directory, or the apps root when --all is used",
    )
    parser.add_argument(
        "--all",
        action="store_true",
        dest="build_all",
        help="Build every app directory under INPUT",
    )
    parser.add_argument(
        "-o",
        "--output",
        type=Path,
        help="Output .dap file, or output directory with --all",
    )
    parser.add_argument("--app-id", help="Override appId")
    parser.add_argument("--version", help="Override version")
    parser.add_argument(
        "--capability",
        action="append",
        help="Replace capabilities; repeat as needed",
    )
    parser.add_argument(
        "--name",
        action="append",
        help="Override a localized name as LOCALE=TEXT",
    )
    args = parser.parse_args()

    try:
        if args.build_all:
            if not args.input.is_dir():
                raise DapError(f"apps directory does not exist: {args.input}")
            output_dir = args.output or Path("dist")
            if output_dir.exists() and not output_dir.is_dir():
                raise DapError(f"--all requires an output directory: {output_dir}")
            if output_dir.suffix.lower() == ".dap":
                raise DapError("--all requires an output directory, not a .dap path")
            if args.app_id is not None:
                raise DapError("--app-id cannot be used with --all")
            app_dirs = sorted(
                path
                for path in args.input.iterdir()
                if path.is_dir()
                and not path.name.startswith(".")
                and (path / ENTRY_NAME).is_file()
            )
            if not app_dirs:
                raise DapError(f"no apps found under {args.input}")
            for app_dir in app_dirs:
                metadata = read_package_metadata(
                    app_dir,
                    None,
                    args.version,
                    args.capability,
                    args.name,
                )
                result = write_dap(
                    metadata, output_dir / f"{metadata['app_id']}.dap"
                )
                print(
                    f"built {result['path']} "
                    f"(appId={result['app_id']}, {result['size']} bytes)"
                )
            return 0

        if not args.input.is_dir():
            raise DapError(f"app directory does not exist: {args.input}")
        metadata = read_package_metadata(
            args.input,
            args.app_id,
            args.version,
            args.capability,
            args.name,
        )
        output = output_path_for(metadata["app_id"], args.output)
        result = write_dap(metadata, output)
        print(
            f"built {result['path']} "
            f"(appId={result['app_id']}, {result['size']} bytes)"
        )
        return 0
    except DapError as error:
        parser.exit(2, f"error: {error}\n")


if __name__ == "__main__":
    raise SystemExit(main())
