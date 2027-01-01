#!/usr/bin/env python3
"""Render reusable HTML previews for Lumi apps through the Lua simulator."""

from __future__ import annotations

import argparse
import html
import json
import os
import shutil
import subprocess
import sys
import tempfile
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any


if __package__:
    from .eink_palette import EINK_RESPONSE, LEGACY_RESPONSE
else:
    from eink_palette import EINK_RESPONSE, LEGACY_RESPONSE


ROOT = Path(__file__).resolve().parent.parent
RUNTIME_PATH = ROOT / "tools" / "simulator_runtime.lua"
TEMPLATE_PATH = ROOT / "tools" / "app_preview_template.html"
SCENARIO_DIR = ROOT / "tools" / "preview_scenarios"
DEFAULT_OUTPUT = ROOT / "dist" / "app-preview.html"
ORIENTATIONS = {"portrait": (684, 1216), "landscape": (1216, 684)}


class PreviewError(RuntimeError):
    """Raised when a preview cannot be generated."""


@dataclass
class Scene:
    name: str
    width: int
    height: int
    commands: list[dict[str, Any]] = field(default_factory=list)
    files: dict[str, Any] = field(default_factory=dict)
    network: bool = False


@dataclass
class AppSpec:
    directory: Path
    manifest: dict[str, Any]
    name: str

    @property
    def folder(self) -> str:
        return self.directory.name

    @property
    def app_id(self) -> str:
        return str(self.manifest.get("appId") or self.directory.name)

    @property
    def version(self) -> str:
        return str(self.manifest.get("version") or "1.0.0")

    @property
    def capabilities(self) -> list[str]:
        value = self.manifest.get("capabilities")
        return value if isinstance(value, list) else []


ONLINE_WRAPPER = """\
local __preview_request_id = 0
_G.__lumi_host_net_connected = function() return true end
_G.__lumi_host_net_request = function()
    __preview_request_id = __preview_request_id + 1
    return __preview_request_id
end
_G.__lumi_host_net_cancel = function() return true end
_G.__lumi_host_net_status = function()
    return '{{"wifi_on":true,"connected":true,"ssid":"Preview","level":3,"active":0,"max_slots":4}}'
end
_G.__lumi_host_wifi_ensure = function() return true end
_G.__lumi_host_open_wifi = function() return true end
dofile({runtime_path})
"""


def localized_name(manifest: dict[str, Any], lang: str) -> str:
    names = manifest.get("name")
    if not isinstance(names, dict):
        return str(manifest.get("appId") or "App")
    if lang.startswith("zh"):
        order = ("zh-Hans-CN", "zh-Hant-TW", "en-US")
    else:
        order = ("en-US", "zh-Hans-CN", "zh-Hant-TW")
    for key in order:
        value = names.get(key)
        if isinstance(value, str) and value.strip():
            return value.strip()
    return next((str(value) for value in names.values() if value), "App")


def load_app(directory: Path, lang: str) -> AppSpec:
    manifest_path = directory / "manifest.json"
    try:
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    except FileNotFoundError as exc:
        raise PreviewError(f"missing manifest: {manifest_path}") from exc
    except json.JSONDecodeError as exc:
        raise PreviewError(f"invalid manifest JSON: {manifest_path}: {exc}") from exc
    if not isinstance(manifest, dict):
        raise PreviewError(f"manifest must be an object: {manifest_path}")
    return AppSpec(
        directory=directory.resolve(),
        manifest=manifest,
        name=localized_name(manifest, lang),
    )


def resolve_apps(names: list[str], lang: str) -> list[AppSpec]:
    if names:
        directories: list[Path] = []
        for name in names:
            candidate = Path(name).expanduser()
            if not candidate.is_absolute():
                for base in (Path.cwd(), ROOT, ROOT / "apps"):
                    resolved = base / candidate
                    if resolved.is_dir():
                        candidate = resolved
                        break
                else:
                    candidate = ROOT / "apps" / candidate
            directories.append(candidate)
    else:
        directories = sorted(
            path
            for path in (ROOT / "apps").iterdir()
            if path.is_dir() and (path / "manifest.json").is_file()
        )
    if not directories:
        raise PreviewError("no apps found under apps/")
    result = []
    for directory in directories:
        if not directory.is_dir():
            raise PreviewError(f"app directory not found: {directory}")
        result.append(load_app(directory, lang))
    return result


def default_scenes(lang: str) -> list[Scene]:
    if lang.startswith("zh"):
        names = ("竖版 · 启动画面", "横版 · 启动画面")
    else:
        names = ("Portrait · Startup", "Landscape · Startup")
    return [
        Scene(names[0], *ORIENTATIONS["portrait"]),
        Scene(names[1], *ORIENTATIONS["landscape"]),
    ]


def _safe_relative_path(value: str) -> Path:
    path = Path(value)
    if path.is_absolute() or ".." in path.parts or value.startswith(("/", "\\")):
        raise PreviewError(f"unsafe preload file path: {value}")
    return path


def scenario_scenes(
    payload: dict[str, Any],
    app: AppSpec,
    lang: str,
) -> tuple[list[Scene], str]:
    filename = payload.get("app")
    if filename is not None and filename not in (app.folder, app.app_id):
        raise PreviewError(
            f"scenario {filename!r} does not match app {app.folder!r} ({app.app_id})"
        )
    language = str(payload.get("language") or lang)
    network_default = payload.get("network") is True
    common_commands = payload.get("commands", [])
    if not isinstance(common_commands, list) or any(
        not isinstance(command, dict) or not isinstance(command.get("cmd"), str)
        for command in common_commands
    ):
        raise PreviewError("scenario commands must be objects with a cmd string")
    common_files = payload.get("files", {})
    if not isinstance(common_files, dict):
        raise PreviewError("scenario files must be an object")
    for path in common_files:
        _safe_relative_path(str(path))
    raw_scenes = payload.get("scenes")
    if not isinstance(raw_scenes, list) or not raw_scenes:
        raise PreviewError("scenario must contain a non-empty scenes array")
    scenes: list[Scene] = []
    for index, raw in enumerate(raw_scenes, 1):
        if not isinstance(raw, dict):
            raise PreviewError(f"scene {index} must be an object")
        name = str(raw.get("name") or f"Scene {index}")
        orientation = str(raw.get("orientation") or "").lower()
        default_width, default_height = ORIENTATIONS.get(
            orientation, ORIENTATIONS["portrait"]
        )
        width = int(raw.get("width", default_width))
        height = int(raw.get("height", default_height))
        if width < 200 or height < 200:
            raise PreviewError(f"scene {name!r} dimensions are too small")
        commands = raw.get("commands", [])
        if not isinstance(commands, list) or any(
            not isinstance(command, dict) or not isinstance(command.get("cmd"), str)
            for command in commands
        ):
            raise PreviewError(f"scene {name!r} commands must be objects with a cmd string")
        files = raw.get("files", {})
        if not isinstance(files, dict):
            raise PreviewError(f"scene {name!r} files must be an object")
        for path in files:
            _safe_relative_path(str(path))
        merged_files = dict(common_files)
        merged_files.update(files)
        scenes.append(
            Scene(
                name=name,
                width=width,
                height=height,
                commands=[*common_commands, *commands],
                files=merged_files,
                network=bool(raw.get("network", network_default)),
            )
        )
    return scenes, language


def load_scenario(
    path: Path,
    app: AppSpec,
    lang: str,
) -> tuple[list[Scene], str]:
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError as exc:
        raise PreviewError(f"scenario not found: {path}") from exc
    except json.JSONDecodeError as exc:
        raise PreviewError(f"invalid scenario JSON: {path}: {exc}") from exc
    if not isinstance(payload, dict):
        raise PreviewError(f"scenario must be an object: {path}")
    return scenario_scenes(payload, app, lang)


def _write_scene_files(root: Path, files: dict[str, Any]) -> None:
    for relative, content in files.items():
        target = root / _safe_relative_path(str(relative))
        target.parent.mkdir(parents=True, exist_ok=True)
        if isinstance(content, str):
            target.write_text(content, encoding="utf-8")
        else:
            target.write_text(
                json.dumps(content, ensure_ascii=False, indent=2),
                encoding="utf-8",
            )


def _normalize_command(command: dict[str, Any]) -> dict[str, Any]:
    normalized = dict(command)
    if normalized.get("cmd") == "net_result":
        payload = normalized.get("payload")
        if payload is not None and not isinstance(payload, str):
            normalized["payload"] = json.dumps(
                payload, ensure_ascii=False, separators=(",", ":")
            )
    return normalized


def run_scene(
    app: AppSpec,
    scene: Scene,
    lang: str,
    texlua: str,
) -> dict[str, Any]:
    with tempfile.TemporaryDirectory(prefix="lumi-preview-") as temporary:
        data_dir = Path(temporary)
        _write_scene_files(data_dir, scene.files)
        runtime_entry = RUNTIME_PATH
        if scene.network:
            runtime_entry = data_dir / "_preview_online.lua"
            runtime_entry.write_text(
                ONLINE_WRAPPER.format(runtime_path=json.dumps(str(RUNTIME_PATH))),
                encoding="utf-8",
            )
        args = [
            texlua,
            str(runtime_entry),
            str(app.directory),
            str(data_dir),
            str(scene.width),
            str(scene.height),
            app.app_id,
            app.name,
            lang,
            app.version,
            json.dumps(app.capabilities, ensure_ascii=False, separators=(",", ":")),
        ]
        process = subprocess.Popen(
            args,
            cwd=ROOT,
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            bufsize=1,
        )
        assert process.stdin is not None
        assert process.stdout is not None
        assert process.stderr is not None
        state: dict[str, Any] = {
            "ops": [],
            "screen": None,
            "state": None,
            "errors": [],
            "logs": [],
        }

        def apply_message(message: dict[str, Any]) -> None:
            kind = message.get("type")
            if kind == "screen":
                state["screen"] = message
            elif kind == "state":
                state["state"] = message
            elif kind == "error":
                state["errors"].append(
                    {
                        "source": message.get("source"),
                        "text": message.get("text"),
                    }
                )
            elif kind == "log":
                state["logs"].append(
                    {"level": message.get("level"), "text": message.get("text")}
                )
            elif "op" in message:
                op = message["op"]
                if op == "clear":
                    state["ops"] = [message]
                elif op != "flush":
                    state["ops"].append(message)

        def consume_until_done() -> None:
            while True:
                line = process.stdout.readline()
                if line == "":
                    error = process.stderr.read().strip()
                    raise PreviewError(
                        f"simulator exited before done for {app.folder}/{scene.name}"
                        + (f": {error}" if error else "")
                    )
                try:
                    message = json.loads(line)
                except json.JSONDecodeError as exc:
                    raise PreviewError(
                        f"invalid simulator output for {app.folder}/{scene.name}: {line!r}"
                    ) from exc
                if isinstance(message, dict):
                    apply_message(message)
                    if message.get("type") == "done":
                        return

        try:
            consume_until_done()
            for raw_command in scene.commands:
                command = _normalize_command(raw_command)
                process.stdin.write(
                    json.dumps(command, ensure_ascii=False, separators=(",", ":")) + "\n"
                )
                process.stdin.flush()
                consume_until_done()
            process.stdin.close()
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait(timeout=5)
            stderr = process.stderr.read().strip()
        finally:
            if process.poll() is None:
                process.kill()
                process.wait(timeout=5)
            for stream in (process.stdin, process.stdout, process.stderr):
                if stream is not None and not stream.closed:
                    stream.close()
        if process.returncode not in (0, None) and not state["errors"]:
            raise PreviewError(
                f"simulator failed for {app.folder}/{scene.name}: {stderr}"
            )
        if stderr:
            state["logs"].append({"level": "stderr", "text": stderr})
        screen = state["screen"] or {
            "width": scene.width,
            "height": scene.height,
            "panel_width": scene.width,
            "panel_height": scene.height,
            "orientation": "landscape" if scene.width > scene.height else "portrait",
            "bar": "none",
            "bar_size": 34,
        }
        if not state["ops"]:
            raise PreviewError(
                f"simulator drew no operations for {app.folder}/{scene.name}"
            )
        return {
            "name": scene.name,
            "width": scene.width,
            "height": scene.height,
            "language": lang,
            "commands": scene.commands,
            "screen": screen,
            "state": state["state"],
            "ops": state["ops"],
            "logs": state["logs"][-40:],
            "errors": state["errors"],
        }


def build_html(payload: dict[str, Any], title: str) -> str:
    template = TEMPLATE_PATH.read_text(encoding="utf-8")
    document_payload = dict(payload)
    document_payload.setdefault("eink_calibration", True)
    document_payload.setdefault(
        "eink_response", [list(stop) for stop in EINK_RESPONSE]
    )
    document_payload.setdefault(
        "legacy_response", [list(stop) for stop in LEGACY_RESPONSE]
    )
    data = json.dumps(
        document_payload, ensure_ascii=False, separators=(",", ":")
    ).replace(
        "</", "<\\/"
    )
    return (
        template.replace("__PREVIEW_TITLE__", html.escape(title))
        .replace("__PREVIEW_DATA__", data)
    )


def build_payload(
    previews: list[dict[str, Any]],
    *,
    eink_calibration: bool = True,
) -> dict[str, Any]:
    return {
        "title": "Lumi App 预览",
        "eink_calibration": eink_calibration,
        "eink_response": [list(stop) for stop in EINK_RESPONSE],
        "legacy_response": [list(stop) for stop in LEGACY_RESPONSE],
        "apps": previews,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description=(
            "Generate an HTML preview gallery for Lumi apps by recording draw "
            "operations from tools/simulator_runtime.lua."
        )
    )
    parser.add_argument("apps", nargs="*", help="app folder names or paths (default: all)")
    parser.add_argument(
        "-o",
        "--output",
        default=str(DEFAULT_OUTPUT),
        help=f"output HTML path (default: {DEFAULT_OUTPUT.relative_to(ROOT)})",
    )
    parser.add_argument("--lang", choices=("zh", "en"), default="zh")
    parser.add_argument(
        "--scenario",
        type=Path,
        help="JSON scenario file; requires selecting exactly one app",
    )
    parser.add_argument("--json", dest="json_output", type=Path)
    parser.add_argument(
        "--no-eink-calibration",
        dest="eink_calibration",
        action="store_false",
        help=(
            "use the legacy grayscale response instead of the default "
            "calibrated e-ink LUT"
        ),
    )
    parser.set_defaults(eink_calibration=True)
    parser.add_argument("--list", action="store_true", help="list available apps")
    args = parser.parse_args(argv)

    try:
        apps = resolve_apps(args.apps, args.lang)
    except PreviewError as exc:
        parser.error(str(exc))
    if args.list:
        for app in apps:
            print(f"{app.folder}\t{app.app_id}\t{app.name}")
        return 0
    if args.scenario and len(apps) != 1:
        parser.error("--scenario requires exactly one app")
    texlua = os.environ.get("TEXLUA") or shutil.which("texlua")
    if not texlua:
        parser.error("texlua not found; set TEXLUA or install TeX Live")

    previews: list[dict[str, Any]] = []
    try:
        for app in apps:
            scenario_path = args.scenario
            if scenario_path is not None and not scenario_path.is_absolute():
                candidate = scenario_path.expanduser()
                if not candidate.is_file():
                    candidate = ROOT / candidate
                scenario_path = candidate
            if scenario_path is None:
                candidate = SCENARIO_DIR / f"{app.folder}.json"
                if candidate.is_file():
                    scenario_path = candidate
            if scenario_path:
                scenes, lang = load_scenario(scenario_path.resolve(), app, args.lang)
            else:
                scenes, lang = default_scenes(args.lang), args.lang
            app_entry = {
                "folder": app.folder,
                "app_id": app.app_id,
                "version": app.version,
                "name": localized_name(app.manifest, lang),
                "scenes": [],
            }
            for scene in scenes:
                print(f"render {app.folder}: {scene.name}", file=sys.stderr)
                frame = run_scene(app, scene, lang, texlua)
                app_entry["scenes"].append(frame)
                for error in frame["errors"]:
                    print(
                        f"warning {app.folder}/{scene.name}: {error.get('text')}",
                        file=sys.stderr,
                    )
            previews.append(app_entry)
    except PreviewError as exc:
        parser.error(str(exc))

    payload = build_payload(
        previews,
        eink_calibration=args.eink_calibration,
    )
    output = args.output if args.output else str(DEFAULT_OUTPUT)
    output_path = Path(output)
    if not output_path.is_absolute():
        output_path = (Path.cwd() / output_path).resolve()
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(build_html(payload, payload["title"]), encoding="utf-8")
    if args.json_output:
        json_path = args.json_output
        if not json_path.is_absolute():
            json_path = (Path.cwd() / json_path).resolve()
        json_path.parent.mkdir(parents=True, exist_ok=True)
        json_path.write_text(
            json.dumps(payload, ensure_ascii=False, indent=2),
            encoding="utf-8",
        )
        print(f"json  {json_path}", file=sys.stderr)
    print(output_path)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
