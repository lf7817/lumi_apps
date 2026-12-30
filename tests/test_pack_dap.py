from __future__ import annotations

import base64
import contextlib
import hashlib
import io
import json
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

from pack_dap import pack_dap  # noqa: E402


PNG_1X1 = base64.b64decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk"
    "+A8AAQUBAScY42YAAAAASUVORK5CYII="
)


def manifest() -> dict:
    return {
        "formatVersion": 1,
        "appId": "dev.sample",
        "version": "1.2.0-beta.1",
        "name": {
            "zh-Hans-CN": "示例",
            "zh-Hant-TW": "範例",
            "en-US": "Sample",
        },
        "device": [
            {
                "series": "read",
                "model": "read_0",
                "edition": 1,
                "icon": "src/icons/read_0.png",
            }
        ],
        "capabilities": ["STORAGE.FILES"],
    }


def write_app(app_dir: Path, source_manifest: dict) -> None:
    (app_dir / "src" / "icons").mkdir(parents=True)
    (app_dir / "src" / "lib").mkdir()
    (app_dir / "src" / "data").mkdir()
    (app_dir / "manifest.json").write_text(
        json.dumps(source_manifest, ensure_ascii=False),
        encoding="utf-8",
    )
    (app_dir / "src" / "main.lua").write_text(
        'local helper = require("lib.helper")\nfunction on_init() end\n',
        encoding="utf-8",
    )
    (app_dir / "src" / "lib" / "helper.lua").write_text(
        "return { value = 1 }\n",
        encoding="utf-8",
    )
    (app_dir / "src" / "data" / "value.txt").write_text(
        "asset\n",
        encoding="utf-8",
    )
    (app_dir / "src" / "icons" / "read_0.png").write_bytes(PNG_1X1)


class PackDapTest(unittest.TestCase):
    def test_sdk_source_layout_emits_firmware_runtime_layout(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            app_dir = root / "sample"
            write_app(app_dir, manifest())
            first = pack_dap(app_dir, root / "out-a")
            second = pack_dap(app_dir, root / "out-b")

            self.assertEqual(
                hashlib.sha256(first.read_bytes()).hexdigest(),
                hashlib.sha256(second.read_bytes()).hexdigest(),
            )
            with zipfile.ZipFile(first) as archive:
                self.assertEqual(
                    archive.namelist(),
                    [
                        "manifest.json",
                        "payload/data/value.txt",
                        "payload/i18n.json",
                        "payload/icons/read_0.png",
                        "payload/lib/helper.lua",
                        "payload/main.lua",
                    ],
                )
                for info in archive.infolist():
                    self.assertEqual(info.compress_type, zipfile.ZIP_STORED)
                    self.assertEqual(info.date_time, (1980, 1, 1, 0, 0, 0))
                packed_manifest = json.loads(archive.read("manifest.json"))
                self.assertNotIn("name", packed_manifest)
                self.assertEqual(
                    packed_manifest["device"][0]["icon"],
                    "payload/icons/read_0.png",
                )
                self.assertEqual(
                    json.loads(archive.read("payload/i18n.json")),
                    manifest()["name"],
                )

    def test_rejects_invalid_sdk_inputs(self) -> None:
        cases = []
        missing_name = manifest()
        del missing_name["name"]
        cases.append(("name", missing_name))
        invalid_version = manifest()
        invalid_version["version"] = "v1"
        cases.append(("version", invalid_version))
        for label, source_manifest in cases:
            with self.subTest(label=label), tempfile.TemporaryDirectory() as temporary:
                root = Path(temporary)
                app_dir = root / "sample"
                write_app(app_dir, source_manifest)
                with (
                    contextlib.redirect_stderr(io.StringIO()),
                    self.assertRaises(SystemExit),
                ):
                    pack_dap(app_dir, root / "out")

    def test_repository_apps_build_with_namespaced_ids(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            output = Path(temporary)
            for app_dir in sorted((ROOT / "apps").iterdir()):
                if not (app_dir / "manifest.json").is_file():
                    continue
                source = json.loads(
                    (app_dir / "manifest.json").read_text(encoding="utf-8")
                )
                self.assertIn(".", source["appId"])
                result = pack_dap(app_dir, output)
                self.assertTrue(result.is_file())
                expected_modules = {
                    "payload/" + path.relative_to(app_dir / "src").as_posix()
                    for path in (app_dir / "src").rglob("*.lua")
                }
                with zipfile.ZipFile(result) as archive:
                    self.assertTrue(
                        expected_modules <= set(archive.namelist()),
                        f"{app_dir.name} missing modules",
                    )

    def test_require_probe_packages_its_module(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            result = pack_dap(
                ROOT / "tools" / "require-probe",
                Path(temporary),
            )
            with zipfile.ZipFile(result) as archive:
                self.assertIn("payload/main.lua", archive.namelist())
                self.assertIn("payload/lib/probe.lua", archive.namelist())


if __name__ == "__main__":
    unittest.main()
