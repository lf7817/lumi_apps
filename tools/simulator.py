#!/usr/bin/env python3

import argparse
import io
import json
import mimetypes
import os
import queue
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import traceback
import webbrowser
import zipfile
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, quote, unquote, urlsplit


TOOLS_DIR = Path(__file__).resolve().parent
REPO_ROOT = TOOLS_DIR.parent
DEFAULT_APPS_DIR = REPO_ROOT / "apps"
DEFAULT_DATA_DIR = REPO_ROOT / ".simulator-data"
DEFAULT_UI_DIR = TOOLS_DIR / "simulator_ui"
RUNTIME_PATH = TOOLS_DIR / "simulator_runtime.lua"

DEFAULT_WIDTH = 684
DEFAULT_HEIGHT = 1216
SYSTEM_BAR_SIZE = 34
DEFAULT_TIMER_CLAMP = 0.02
MAX_REQUEST_BYTES = 1024 * 1024


def viewport_size(panel_width, panel_height, keys_visible=True):
    if not keys_visible:
        return panel_width, panel_height
    if panel_width > panel_height:
        return panel_width - SYSTEM_BAR_SIZE, panel_height
    return panel_width, panel_height - SYSTEM_BAR_SIZE

EXTERNAL_EVENTS = {
    "touch",
    "swipe",
    "vswipe",
    "key",
    "resize",
    "wake",
    "input",
    "exit",
}


def is_safe_relative_path(value):
    if not isinstance(value, str) or not value:
        return False
    if value.startswith("/") or "\\" in value or "\x00" in value:
        return False
    parts = Path(value).parts
    return all(part not in ("", ".", "..") for part in parts)


def scan_apps(apps_dir):
    apps = []
    if not apps_dir.is_dir():
        return apps

    for directory in sorted(apps_dir.iterdir(), key=lambda item: item.name.lower()):
        if not directory.is_dir() or directory.name.startswith("."):
            continue
        if len(directory.name.encode("utf-8")) > 31:
            continue
        main_file = directory / "main.lua"
        if not main_file.is_file():
            continue

        manifest = {}
        manifest_error = None
        manifest_file = directory / "manifest.json"
        if manifest_file.is_file():
            try:
                decoded = json.loads(manifest_file.read_text(encoding="utf-8"))
                if isinstance(decoded, dict):
                    manifest = decoded
                else:
                    manifest_error = "manifest.json must contain a JSON object"
            except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
                manifest_error = str(exc)

        icon = manifest.get("icon")
        icon_file = None
        if is_safe_relative_path(icon):
            candidate = directory / icon
            try:
                candidate.resolve().relative_to(directory.resolve())
                if candidate.is_file():
                    icon_file = candidate
            except (OSError, ValueError):
                icon_file = None

        apps.append(
            {
                "id": directory.name,
                "name": str(manifest.get("name") or directory.name),
                "author": str(manifest.get("author") or ""),
                "description": str(manifest.get("description") or ""),
                "icon": icon if isinstance(icon, str) else None,
                "icon_file": icon_file,
                "manifest_error": manifest_error,
                "path": directory,
            }
        )
    return apps


def public_app(app):
    return {
        "id": app["id"],
        "name": app["name"],
        "author": app["author"],
        "description": app["description"],
        "icon": app["icon"],
        "has_icon": app["icon_file"] is not None,
        "manifest_error": app["manifest_error"],
    }


def build_app_archive(app_dir, app_id):
    root = Path(app_dir)
    files = []
    for candidate in root.rglob("*"):
        if candidate.is_symlink() or not candidate.is_file():
            continue
        relative = candidate.relative_to(root)
        if relative.parts[0] == "data":
            continue
        if any(part.startswith(".") for part in relative.parts):
            continue
        files.append((relative.as_posix(), candidate))
    files.sort(key=lambda item: item[0])

    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w", compression=zipfile.ZIP_DEFLATED) as archive:
        for relative, candidate in files:
            archive.write(candidate, f"{app_id}/{relative}")
    return buffer.getvalue()


def find_lua_interpreter(explicit=None):
    candidates = []
    if explicit:
        candidates.append(explicit)
    env_lua = os.environ.get("LUMI_LUA")
    if env_lua:
        candidates.append(env_lua)
    for name in ("lua5.4", "lua54", "lua", "texlua", "lua5.3"):
        found = shutil.which(name)
        if found:
            candidates.append(found)
    for path in ("/opt/homebrew/bin/lua", "/usr/local/bin/lua"):
        if Path(path).is_file():
            candidates.append(path)

    seen = set()
    probe_dir = tempfile.TemporaryDirectory(prefix="lumi-lua-probe-")
    probe_file = Path(probe_dir.name) / "probe.lua"
    probe_file.write_text('io.write(_VERSION, "\\n")\nio.flush()\n', encoding="utf-8")
    for candidate in candidates:
        path = candidate if Path(candidate).is_file() else shutil.which(candidate)
        if not path or path in seen:
            continue
        seen.add(path)
        try:
            result = subprocess.run(
                [path, str(probe_file)],
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=3,
                check=False,
            )
        except (OSError, subprocess.SubprocessError):
            continue
        output = f"{result.stdout}\n{result.stderr}"
        match = re.search(r"Lua\s+(5\.[34](?:\.\d+)?)", output)
        if match:
            probe_dir.cleanup()
            return path, match.group(1)

    probe_dir.cleanup()
    raise RuntimeError(
        "未找到可用的 Lua 5.3/5.4 解释器。请安装 Lua 5.4，或安装 TeX Live 后使用 texlua，"
        "也可以通过 --lua 指定解释器路径。"
    )


class LuaSession:
    def __init__(
        self,
        app,
        width,
        height,
        data_root,
        lua_interpreter,
        runtime_path,
        generation,
        notify_callback,
    ):
        self.app = app
        self.generation = generation
        self.lua_interpreter = lua_interpreter
        self.runtime_path = runtime_path
        self.notify_callback = notify_callback
        self.data_dir = data_root / app["id"]
        self.data_dir.mkdir(parents=True, exist_ok=True)

        self.width = int(width)
        self.height = int(height)
        self.initial_width = self.width
        self.initial_height = self.height
        self.started_at = time.monotonic()
        self.revision = 0
        self.batches = []
        self.exited = False
        self.last_error = None
        self.crashed = False
        self.stopping = False

        viewport_width, viewport_height = viewport_size(
            self.width, self.height, True
        )
        self.state = {
            "keys": [None, None],
            "keys_visible": True,
            "drag_mode": False,
            "timer_ms": 0,
            "keep_awake": False,
            "dark": False,
            "orientation": "landscape" if self.width > self.height else "portrait",
            "width": viewport_width,
            "height": viewport_height,
            "panel_width": self.width,
            "panel_height": self.height,
            "bar": "right" if self.width > self.height else "bottom",
            "bar_size": SYSTEM_BAR_SIZE,
        }

        self.proc = None
        self.out_queue = queue.Queue()
        self.reader_thread = None
        self.stderr_thread = None
        self.stderr_lines = []

        self.cond = threading.Condition()
        self.command_lock = threading.Lock()
        self.timer_ms = 0
        self.timer_due = None
        self.timer_event = threading.Event()
        self.stop_timer = threading.Event()
        self.timer_thread = None

    def start(self):
        command = [
            self.lua_interpreter,
            str(self.runtime_path),
            str(self.app["path"]),
            str(self.data_dir),
            str(self.width),
            str(self.height),
            self.app["id"],
            self.app["name"],
            "zh",
        ]
        try:
            self.proc = subprocess.Popen(
                command,
                cwd=str(REPO_ROOT),
                stdin=subprocess.PIPE,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
                encoding="utf-8",
                errors="replace",
                bufsize=1,
            )
        except OSError as exc:
            raise RuntimeError(f"无法启动 Lua 解释器: {exc}") from exc

        self.reader_thread = threading.Thread(
            target=self._read_stdout,
            name=f"lua-stdout-{self.app['id']}",
            daemon=True,
        )
        self.stderr_thread = threading.Thread(
            target=self._read_stderr,
            name=f"lua-stderr-{self.app['id']}",
            daemon=True,
        )
        self.reader_thread.start()
        self.stderr_thread.start()

        try:
            items = self._read_batch(timeout=10)
        except Exception as exc:
            stderr_tail = "\n".join(self.stderr_lines[-12:]).strip()
            message = str(exc)
            if stderr_tail:
                message = f"{message}\n{stderr_tail}"
            self.close(call_exit=False)
            raise RuntimeError(message) from exc

        self._record_batch(items)
        self.timer_thread = threading.Thread(
            target=self._timer_loop,
            name=f"lua-timer-{self.app['id']}",
            daemon=True,
        )
        self.timer_thread.start()
        return self

    def _read_stdout(self):
        assert self.proc is not None and self.proc.stdout is not None
        for raw_line in self.proc.stdout:
            line = raw_line.strip()
            if not line:
                continue
            try:
                item = json.loads(line)
            except json.JSONDecodeError:
                item = {"type": "log", "level": "stdout", "text": line}
            if isinstance(item, dict):
                self.out_queue.put(item)
        self.out_queue.put({"type": "__eof__"})

    def _read_stderr(self):
        assert self.proc is not None and self.proc.stderr is not None
        for raw_line in self.proc.stderr:
            line = raw_line.rstrip()
            if line:
                self.stderr_lines.append(line)
                if len(self.stderr_lines) > 100:
                    self.stderr_lines = self.stderr_lines[-100:]

    def _read_batch(self, timeout=10):
        deadline = time.monotonic() + timeout
        items = []
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise TimeoutError("Lua 运行时响应超时")
            try:
                item = self.out_queue.get(timeout=remaining)
            except queue.Empty as exc:
                raise TimeoutError("Lua 运行时响应超时") from exc

            item_type = item.get("type")
            if item_type == "done":
                return items
            if item_type == "__eof__":
                code = self.proc.poll() if self.proc else None
                raise RuntimeError(f"Lua 运行时已退出（退出码 {code}）")
            items.append(item)

    def _set_timer_locked(self, milliseconds):
        value = max(0, int(milliseconds or 0))
        self.timer_ms = value
        if value > 0 and not self.exited:
            self.timer_due = time.monotonic() + max(value / 1000.0, DEFAULT_TIMER_CLAMP)
        else:
            self.timer_due = None
        self.timer_event.set()

    def _record_batch(self, items):
        clean_items = [item for item in items if item.get("type") != "done"]
        if not clean_items:
            return None

        with self.cond:
            for item in clean_items:
                item_type = item.get("type")
                if item_type == "state":
                    for key in (
                        "keys",
                        "keys_visible",
                        "drag_mode",
                        "keep_awake",
                        "dark",
                        "orientation",
                        "bar",
                    ):
                        if key in item:
                            self.state[key] = item[key]
                    if "bar_size" in item:
                        self.state["bar_size"] = int(item["bar_size"] or 0)
                    if "panel_width" in item:
                        self.state["panel_width"] = int(item["panel_width"])
                    if "panel_height" in item:
                        self.state["panel_height"] = int(item["panel_height"])
                    if "width" in item:
                        self.state["width"] = item["width"]
                    if "height" in item:
                        self.state["height"] = item["height"]
                    if "timer_ms" in item:
                        self.state["timer_ms"] = int(item["timer_ms"] or 0)
                elif item_type == "timer":
                    self.state["timer_ms"] = int(item.get("ms", 0))
                    self._set_timer_locked(item.get("ms", 0))
                elif item_type == "screen":
                    panel_width = int(item.get("panel_width", self.width))
                    panel_height = int(item.get("panel_height", self.height))
                    self.width = panel_width
                    self.height = panel_height
                    self.state["panel_width"] = panel_width
                    self.state["panel_height"] = panel_height
                    self.state["width"] = int(item.get("width", panel_width))
                    self.state["height"] = int(item.get("height", panel_height))
                    if "bar" in item:
                        self.state["bar"] = item["bar"]
                    if "bar_size" in item:
                        self.state["bar_size"] = int(item["bar_size"] or 0)
                    if item.get("orientation"):
                        self.state["orientation"] = item["orientation"]
                elif item_type == "exit":
                    self.exited = True
                    self._set_timer_locked(0)
                elif item_type == "error":
                    raw_text = str(item.get("text", ""))
                    self.last_error = raw_text.splitlines()[0] if raw_text else "Unknown Lua error"

            is_self_contained = False
            draw_items = [item for item in clean_items if "op" in item]
            if draw_items and draw_items[0].get("op") == "clear":
                for item in clean_items:
                    if item.get("op") == "flush" and (
                        float(item.get("w", 0)) >= float(self.state["width"])
                        and float(item.get("h", 0)) >= float(self.state["height"])
                        and float(item.get("x", 0)) <= 0
                        and float(item.get("y", 0)) <= 0
                    ):
                        is_self_contained = True
                        break

            self.revision += 1
            batch = {"revision": self.revision, "items": clean_items}
            self.batches.append(batch)

            if is_self_contained:
                self.batches = [batch]

            self.cond.notify_all()

        self.notify_callback()
        return batch

    def _timer_loop(self):
        while not self.stop_timer.is_set():
            with self.cond:
                due = self.timer_due if self.timer_ms > 0 and not self.exited else None
            if due is None:
                self.timer_event.wait(timeout=0.5)
                self.timer_event.clear()
                continue

            delay = due - time.monotonic()
            if delay > 0:
                self.timer_event.wait(timeout=min(delay, 0.5))
                self.timer_event.clear()
                continue

            try:
                self.send_command({"cmd": "timer"}, timeout=10)
            except Exception as exc:
                self._record_batch(
                    [
                        {
                            "type": "error",
                            "source": "timer",
                            "text": f"on_timer 执行失败: {exc}",
                        }
                    ]
                )
                break

            with self.cond:
                if not self.exited and self.timer_ms > 0:
                    self.timer_due = time.monotonic() + max(
                        self.timer_ms / 1000.0, DEFAULT_TIMER_CLAMP
                    )
                    self.timer_event.set()

    def send_command(self, payload, timeout=10):
        with self.command_lock:
            if self.stopping:
                return
            if self.proc is None or self.proc.poll() is not None:
                raise RuntimeError("Lua 运行时未在运行")
            assert self.proc.stdin is not None

            command = dict(payload)
            command["now_ms"] = int((time.monotonic() - self.started_at) * 1000)
            try:
                self.proc.stdin.write(json.dumps(command, ensure_ascii=False) + "\n")
                self.proc.stdin.flush()
            except (BrokenPipeError, OSError) as exc:
                self.crashed = True
                raise RuntimeError(f"无法写入 Lua 运行时: {exc}") from exc

            try:
                items = self._read_batch(timeout=timeout)
            except Exception as exc:
                self.crashed = True
                self._record_batch(
                    [
                        {
                            "type": "error",
                            "source": "simulator",
                            "text": str(exc),
                        }
                    ]
                )
                raise

            self._record_batch(items)

    def snapshot(self, since_generation=-1, since_revision=-1):
        with self.cond:
            reset = since_generation != self.generation or since_revision < 0
            first_revision = self.batches[0]["revision"] if self.batches else self.revision + 1
            if since_revision < first_revision - 1 or since_revision > self.revision:
                reset = True

            if reset:
                selected_batches = list(self.batches)
            else:
                selected_batches = [
                    batch for batch in self.batches if batch["revision"] > since_revision
                ]

            items = []
            for batch in selected_batches:
                items.extend(batch["items"])

            return {
                "active": True,
                "generation": self.generation,
                "revision": self.revision,
                "reset": reset,
                "app": public_app(self.app),
                "width": int(self.state["width"]),
                "height": int(self.state["height"]),
                "panel_width": self.width,
                "panel_height": self.height,
                "state": dict(self.state),
                "exited": self.exited,
                "last_error": self.last_error,
                "items": items,
            }

    def close(self, call_exit=True):
        if self.stopping:
            return
        self.stopping = True
        self.stop_timer.set()
        self.timer_event.set()

        if call_exit and self.proc is not None and self.proc.poll() is None and not self.exited:
            try:
                with self.command_lock:
                    command = {"cmd": "exit", "now_ms": 0}
                    assert self.proc.stdin is not None
                    self.proc.stdin.write(json.dumps(command, ensure_ascii=False) + "\n")
                    self.proc.stdin.flush()
                    try:
                        items = self._read_batch(timeout=2)
                        with self.cond:
                            self.batches.append(
                                {"revision": self.revision + 1, "items": items}
                            )
                            self.revision += 1
                    except (RuntimeError, TimeoutError):
                        pass
            except (BrokenPipeError, OSError):
                pass

        if self.proc is not None:
            try:
                if self.proc.stdin:
                    self.proc.stdin.close()
            except OSError:
                pass
            if self.proc.poll() is None:
                try:
                    self.proc.wait(timeout=0.3)
                except subprocess.TimeoutExpired:
                    self.proc.terminate()
                    try:
                        self.proc.wait(timeout=0.5)
                    except subprocess.TimeoutExpired:
                        self.proc.kill()

        if self.timer_thread and self.timer_thread is not threading.current_thread():
            self.timer_thread.join(timeout=0.5)


class SimulatorManager:
    def __init__(
        self,
        apps_dir,
        data_dir,
        ui_dir,
        lua_interpreter,
        runtime_path,
    ):
        self.apps_dir = Path(apps_dir)
        self.data_dir = Path(data_dir)
        self.ui_dir = Path(ui_dir)
        self.lua_interpreter = lua_interpreter
        self.runtime_path = Path(runtime_path)

        self.data_dir.mkdir(parents=True, exist_ok=True)
        self.lock = threading.RLock()
        self.cond = threading.Condition()
        self.change_version = 0
        self.session = None
        self.generation = 0
        self.auto_reload = True
        self.active_app_id = None
        self.active_fingerprint = None
        self.last_auto_reload_error = None
        self.watch_stop = threading.Event()
        self.watcher_thread = threading.Thread(
            target=self._watch_loop,
            name="lumi-simulator-watcher",
            daemon=True,
        )
        self.watcher_thread.start()

    def _notify(self):
        with self.cond:
            self.change_version += 1
            self.cond.notify_all()

    def list_apps(self):
        return scan_apps(self.apps_dir)

    def _find_app(self, app_id):
        for app in self.list_apps():
            if app["id"] == app_id:
                return app
        return None

    def _fingerprint(self, app_id):
        app_dir = self.apps_dir / app_id
        values = [app_id]
        for filename in ("main.lua", "manifest.json"):
            path = app_dir / filename
            try:
                stat = path.stat()
                values.append((filename, stat.st_mtime_ns, stat.st_size))
            except OSError:
                values.append((filename, None, None))
        return tuple(values)

    def describe(self):
        apps = [public_app(app) for app in self.list_apps()]
        with self.lock:
            active_app = self.session.app["id"] if self.session else self.active_app_id
        return {
            "apps": apps,
            "active_app": active_app,
            "auto_reload": self.auto_reload,
            "lua": self.lua_interpreter,
        }

    def icon_file(self, app_id):
        app = self._find_app(app_id)
        if not app:
            return None
        return app["icon_file"]

    def app_path(self, app_id):
        app = self._find_app(app_id)
        if not app:
            return None
        return app["path"]

    def launch(self, app_id, width=DEFAULT_WIDTH, height=DEFAULT_HEIGHT):
        app = self._find_app(app_id)
        if not app:
            raise ValueError(f"找不到应用: {app_id}")
        width = int(width)
        height = int(height)
        if not (200 <= width <= 2000 and 200 <= height <= 2000):
            raise ValueError("屏幕尺寸超出模拟器支持范围")

        with self.lock:
            old_session = self.session
            if old_session:
                old_session.close(call_exit=True)
            self.session = None
            self.generation += 1
            session = LuaSession(
                app=app,
                width=width,
                height=height,
                data_root=self.data_dir,
                lua_interpreter=self.lua_interpreter,
                runtime_path=self.runtime_path,
                generation=self.generation,
                notify_callback=self._notify,
            )
            session.start()
            self.session = session
            self.active_app_id = app_id
            self.active_fingerprint = self._fingerprint(app_id)
            self.last_auto_reload_error = None
        self._notify()
        return session.snapshot(-1, -1)

    def reload(self):
        with self.lock:
            if not self.session:
                raise ValueError("当前没有运行中的应用")
            app_id = self.session.app["id"]
            width = self.session.width
            height = self.session.height
            app = self._find_app(app_id)
            if not app:
                raise ValueError(f"应用目录已不存在: {app_id}")
            old_session = self.session
            old_session.close(call_exit=True)
            self.session = None
            self.generation += 1
            session = LuaSession(
                app=app,
                width=width,
                height=height,
                data_root=self.data_dir,
                lua_interpreter=self.lua_interpreter,
                runtime_path=self.runtime_path,
                generation=self.generation,
                notify_callback=self._notify,
            )
            session.start()
            self.session = session
            self.active_fingerprint = self._fingerprint(app_id)
            self.last_auto_reload_error = None
        self._notify()
        return session.snapshot(-1, -1)

    def clear_data(self):
        with self.lock:
            if not self.session:
                raise ValueError("当前没有运行中的应用")
            app_id = self.session.app["id"]
            target = (self.data_dir / app_id).resolve()
            root = self.data_dir.resolve()
            try:
                target.relative_to(root)
            except ValueError as exc:
                raise RuntimeError("拒绝清理数据目录之外的路径") from exc
            if target.exists():
                shutil.rmtree(target)
            target.mkdir(parents=True, exist_ok=True)
        return self.reload()

    def set_settings(self, payload):
        if "auto_reload" in payload:
            self.auto_reload = bool(payload["auto_reload"])
        return {
            "auto_reload": self.auto_reload,
        }

    def handle_event(self, event):
        if not isinstance(event, dict):
            raise ValueError("事件必须为 JSON 对象")
        command_name = event.get("cmd")
        if command_name not in EXTERNAL_EVENTS:
            raise ValueError(f"不支持的事件: {command_name}")

        with self.lock:
            session = self.session
        if not session:
            raise ValueError("当前没有运行中的应用")

        payload = {"cmd": command_name}
        if command_name == "touch":
            touch_event = str(event.get("ev", "down"))
            if touch_event not in ("down", "move", "up"):
                raise ValueError("触摸事件必须是 down、move 或 up")
            payload.update(
                {
                    "ev": touch_event,
                    "x": float(event.get("x", 0)),
                    "y": float(event.get("y", 0)),
                }
            )
        elif command_name in ("swipe", "vswipe"):
            payload["dir"] = float(event.get("dir", 0))
        elif command_name == "key":
            payload["key"] = int(event.get("key", 0))
        elif command_name == "resize":
            width = int(event.get("width", session.width))
            height = int(event.get("height", session.height))
            if not (200 <= width <= 2000 and 200 <= height <= 2000):
                raise ValueError("屏幕尺寸超出模拟器支持范围")
            payload.update({"width": width, "height": height})
        elif command_name == "input":
            payload.update(
                {
                    "ok": bool(event.get("ok", False)),
                    "text": str(event.get("text", "")),
                }
            )

        session.send_command(payload)

    def get_updates(self, since_generation=-1, since_revision=-1, wait=0):
        wait = max(0.0, min(float(wait or 0), 25.0))
        deadline = time.monotonic() + wait

        while True:
            with self.cond:
                change_version = self.change_version
            with self.lock:
                session = self.session
            if not session:
                return {
                    "active": False,
                    "auto_reload": self.auto_reload,
                    "lua": self.lua_interpreter,
                }

            snapshot = session.snapshot(since_generation, since_revision)
            if snapshot["reset"] or snapshot["items"] or time.monotonic() >= deadline:
                return snapshot

            with self.cond:
                remaining = deadline - time.monotonic()
                if remaining <= 0:
                    return snapshot
                if self.change_version == change_version:
                    self.cond.wait(timeout=remaining)

    def _watch_loop(self):
        while not self.watch_stop.wait(0.35):
            with self.lock:
                session = self.session
                auto_reload = self.auto_reload
                app_id = self.active_app_id
                known = self.active_fingerprint
            if not session or not auto_reload or not app_id:
                continue

            current = self._fingerprint(app_id)
            if current == known:
                continue

            time.sleep(0.12)
            debounced = self._fingerprint(app_id)
            if debounced != current:
                continue

            try:
                self.reload()
            except Exception as exc:
                self.last_auto_reload_error = str(exc)
                with self.lock:
                    self.active_fingerprint = debounced
                self._notify()

    def close(self):
        self.watch_stop.set()
        with self.lock:
            if self.session:
                self.session.close(call_exit=True)
                self.session = None
        self.watcher_thread.join(timeout=1.0)

    def public_info(self):
        version = 1
        return {
            "auto_reload": self.auto_reload,
            "lua": self.lua_interpreter,
            "version": version,
        }


def make_handler(manager, ui_dir, verbose=False):
    static_files = {
        "/": ("index.html", "text/html; charset=utf-8"),
        "/index.html": ("index.html", "text/html; charset=utf-8"),
        "/app.js": ("simulator.js", "text/javascript; charset=utf-8"),
        "/style.css": ("style.css", "text/css; charset=utf-8"),
    }

    class SimulatorHandler(BaseHTTPRequestHandler):
        server_version = "LumiLuaSimulator/1.0"

        def log_message(self, fmt, *args):
            if verbose:
                super().log_message(fmt, *args)

        def send_json(self, status, payload):
            data = json.dumps(payload, ensure_ascii=False, separators=(",", ":")).encode(
                "utf-8"
            )
            self.send_response(status)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.end_headers()
            try:
                self.wfile.write(data)
            except (BrokenPipeError, ConnectionResetError):
                pass

        def send_file_bytes(self, path, content_type):
            try:
                data = path.read_bytes()
            except OSError:
                self.send_error(HTTPStatus.NOT_FOUND)
                return
            self.send_response(HTTPStatus.OK)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.end_headers()
            try:
                self.wfile.write(data)
            except (BrokenPipeError, ConnectionResetError):
                pass

        def read_json_body(self):
            try:
                length = int(self.headers.get("Content-Length", "0"))
            except ValueError as exc:
                raise ValueError("无效的 Content-Length") from exc
            if length < 0 or length > MAX_REQUEST_BYTES:
                raise ValueError("请求体过大")
            raw = self.rfile.read(length) if length else b"{}"
            try:
                payload = json.loads(raw.decode("utf-8"))
            except (UnicodeDecodeError, json.JSONDecodeError) as exc:
                raise ValueError(f"JSON 格式错误: {exc}") from exc
            if not isinstance(payload, dict):
                raise ValueError("请求体必须是 JSON 对象")
            return payload

        def do_GET(self):
            parsed = urlsplit(self.path)
            path = unquote(parsed.path)

            if path in static_files:
                filename, content_type = static_files[path]
                self.send_file_bytes(ui_dir / filename, content_type)
                return

            if path == "/favicon.ico":
                self.send_response(HTTPStatus.NO_CONTENT)
                self.end_headers()
                return

            if path == "/api/apps":
                payload = manager.describe()
                payload.update(manager.public_info())
                self.send_json(HTTPStatus.OK, payload)
                return

            if path == "/api/state":
                query = parse_qs(parsed.query)
                try:
                    since_generation = int(query.get("since_generation", ["-1"])[0])
                    since_revision = int(query.get("since_revision", ["-1"])[0])
                    wait = float(query.get("wait", ["0"])[0])
                except ValueError:
                    self.send_json(HTTPStatus.BAD_REQUEST, {"error": "查询参数无效"})
                    return
                snapshot = manager.get_updates(since_generation, since_revision, wait)
                self.send_json(HTTPStatus.OK, snapshot)
                return

            if path.startswith("/api/icon/"):
                app_id = path[len("/api/icon/") :]
                icon_file = manager.icon_file(app_id)
                if not icon_file:
                    self.send_error(HTTPStatus.NOT_FOUND)
                    return
                content_type = (
                    mimetypes.guess_type(str(icon_file))[0] or "application/octet-stream"
                )
                self.send_file_bytes(icon_file, content_type)
                return

            if path.startswith("/api/download/"):
                app_id = path[len("/api/download/") :]
                app_dir = manager.app_path(app_id)
                if not app_dir:
                    self.send_error(HTTPStatus.NOT_FOUND)
                    return
                try:
                    data = build_app_archive(app_dir, app_id)
                except OSError:
                    self.send_error(HTTPStatus.NOT_FOUND)
                    return
                safe_name = re.sub(r"[^A-Za-z0-9._-]", "_", app_id).strip("._")
                if not safe_name:
                    safe_name = "app"
                encoded_name = quote(f"{app_id}.zip", safe="")
                self.send_response(HTTPStatus.OK)
                self.send_header("Content-Type", "application/zip")
                self.send_header("Content-Length", str(len(data)))
                self.send_header(
                    "Content-Disposition",
                    f'attachment; filename="{safe_name}.zip"; '
                    f"filename*=UTF-8''{encoded_name}",
                )
                self.send_header("Cache-Control", "no-store")
                self.send_header("X-Content-Type-Options", "nosniff")
                self.end_headers()
                try:
                    self.wfile.write(data)
                except (BrokenPipeError, ConnectionResetError):
                    pass
                return

            if path == "/api/health":
                self.send_json(HTTPStatus.OK, {"ok": True})
                return

            self.send_error(HTTPStatus.NOT_FOUND)

        def do_POST(self):
            parsed = urlsplit(self.path)
            path = unquote(parsed.path)
            try:
                payload = self.read_json_body()
                if path == "/api/launch":
                    app_id = str(payload.get("app_id") or "")
                    width = payload.get("width", DEFAULT_WIDTH)
                    height = payload.get("height", DEFAULT_HEIGHT)
                    snapshot = manager.launch(app_id, width, height)
                    self.send_json(HTTPStatus.OK, snapshot)
                    return

                if path == "/api/event":
                    event = payload.get("event")
                    since_generation = int(payload.get("since_generation", -1))
                    since_revision = int(payload.get("since_revision", -1))
                    manager.handle_event(event)
                    snapshot = manager.get_updates(
                        since_generation, since_revision, wait=0
                    )
                    self.send_json(HTTPStatus.OK, snapshot)
                    return

                if path == "/api/reload":
                    snapshot = manager.reload()
                    self.send_json(HTTPStatus.OK, snapshot)
                    return

                if path == "/api/clear-data":
                    snapshot = manager.clear_data()
                    self.send_json(HTTPStatus.OK, snapshot)
                    return

                if path == "/api/settings":
                    result = manager.set_settings(payload)
                    self.send_json(HTTPStatus.OK, result)
                    return

                self.send_json(HTTPStatus.NOT_FOUND, {"error": "接口不存在"})
            except ValueError as exc:
                self.send_json(HTTPStatus.BAD_REQUEST, {"error": str(exc)})
            except RuntimeError as exc:
                self.send_json(HTTPStatus.INTERNAL_SERVER_ERROR, {"error": str(exc)})
            except Exception as exc:
                if verbose:
                    traceback.print_exc()
                self.send_json(
                    HTTPStatus.INTERNAL_SERVER_ERROR,
                    {"error": f"服务器错误: {exc}"},
                )

    return SimulatorHandler


def build_parser():
    parser = argparse.ArgumentParser(
        description="Lumi Lua 模拟器：Lumi for Pico Lua 应用本地预览",
    )
    parser.add_argument("--app", help="启动时打开的应用 ID")
    parser.add_argument("--host", default="127.0.0.1", help="监听地址，默认 127.0.0.1")
    parser.add_argument("--port", type=int, default=8765, help="监听端口，默认 8765")
    parser.add_argument(
        "--apps-dir",
        type=Path,
        default=DEFAULT_APPS_DIR,
        help="应用目录，默认仓库下的 apps/",
    )
    parser.add_argument(
        "--data-dir",
        type=Path,
        default=DEFAULT_DATA_DIR,
        help="模拟器应用数据目录，默认仓库下的 .simulator-data/",
    )
    parser.add_argument("--lua", help="Lua 5.3/5.4 解释器路径")
    parser.add_argument("--no-open", action="store_true", help="不自动打开浏览器")
    parser.add_argument("--verbose", action="store_true", help="输出 HTTP 访问日志")
    return parser


def create_server(host, port, handler, attempts=10):
    last_error = None
    for candidate in range(port, port + attempts):
        try:
            server = ThreadingHTTPServer((host, candidate), handler)
            server.daemon_threads = True
            return server, server.server_address[1]
        except OSError as exc:
            last_error = exc
    raise RuntimeError(f"无法监听端口 {port}-{port + attempts - 1}: {last_error}")


def main(argv=None):
    parser = build_parser()
    args = parser.parse_args(argv)

    try:
        lua_path, lua_version = find_lua_interpreter(args.lua)
    except RuntimeError as exc:
        print(f"错误: {exc}", file=sys.stderr)
        return 2

    if not RUNTIME_PATH.is_file():
        print(f"错误: 缺少运行时文件 {RUNTIME_PATH}", file=sys.stderr)
        return 2
    if not args.apps_dir.is_dir():
        print(f"错误: 应用目录不存在 {args.apps_dir}", file=sys.stderr)
        return 2

    manager = SimulatorManager(
        apps_dir=args.apps_dir,
        data_dir=args.data_dir,
        ui_dir=DEFAULT_UI_DIR,
        lua_interpreter=lua_path,
        runtime_path=RUNTIME_PATH,
    )
    handler = make_handler(manager, DEFAULT_UI_DIR, verbose=args.verbose)

    try:
        server, actual_port = create_server(args.host, args.port, handler)
    except RuntimeError as exc:
        manager.close()
        print(f"错误: {exc}", file=sys.stderr)
        return 2

    if args.app:
        try:
            manager.launch(args.app, DEFAULT_WIDTH, DEFAULT_HEIGHT)
        except Exception as exc:
            print(f"警告: 无法预启动应用 {args.app}: {exc}", file=sys.stderr)

    url = f"http://{args.host}:{actual_port}/"
    if args.app:
        url += f"?app={quote(args.app)}"

    print("Lumi Lua 模拟器")
    print(f"  地址:   {url}")
    print(f"  Lua:    {lua_path} (Lua {lua_version})")
    print(f"  应用:   {args.apps_dir}")
    print(f"  数据:   {args.data_dir}")
    print("  按 Ctrl+C 停止")
    sys.stdout.flush()

    if not args.no_open:
        def open_browser():
            time.sleep(0.35)
            try:
                webbrowser.open(url)
            except Exception:
                pass

        threading.Thread(target=open_browser, daemon=True).start()

    try:
        server.serve_forever(poll_interval=0.25)
    except KeyboardInterrupt:
        print("\n正在停止模拟器…")
    finally:
        server.shutdown()
        server.server_close()
        manager.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
