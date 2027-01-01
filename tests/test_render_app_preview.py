from __future__ import annotations

import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

import render_app_preview as preview  # noqa: E402


class RenderAppPreviewTest(unittest.TestCase):
    def test_scenario_merges_common_commands_and_files(self) -> None:
        app = preview.load_app(ROOT / "apps" / "2048", "zh")
        scenes, language = preview.scenario_scenes(
            {
                "app": "2048",
                "network": True,
                "commands": [{"cmd": "key", "key": 2}],
                "files": {"save.json": {"version": 1}},
                "scenes": [
                    {
                        "name": "游戏页",
                        "orientation": "landscape",
                        "commands": [{"cmd": "touch", "ev": "down", "x": 4, "y": 5}],
                        "files": {"note.txt": "hello"},
                    }
                ],
            },
            app,
            "zh",
        )
        self.assertEqual(language, "zh")
        self.assertEqual(len(scenes), 1)
        scene = scenes[0]
        self.assertEqual((scene.width, scene.height), (1216, 684))
        self.assertTrue(scene.network)
        self.assertEqual([item["cmd"] for item in scene.commands], ["key", "touch"])
        self.assertEqual(scene.files["save.json"], {"version": 1})
        self.assertEqual(scene.files["note.txt"], "hello")

    def test_scenario_rejects_unsafe_preload_paths(self) -> None:
        app = preview.load_app(ROOT / "apps" / "2048", "zh")
        with self.assertRaises(preview.PreviewError):
            preview.scenario_scenes(
                {
                    "files": {"../escape": "bad"},
                    "scenes": [{"name": "bad"}],
                },
                app,
                "zh",
            )

    def test_html_embedding_escapes_script_terminators(self) -> None:
        payload = {
            "title": "测试预览",
            "apps": [
                {
                    "folder": "sample",
                    "app_id": "test.sample",
                    "version": "1.0.0",
                    "name": "示例",
                    "scenes": [
                        {
                            "name": "首屏",
                            "language": "zh",
                            "width": 684,
                            "height": 1216,
                            "commands": [],
                            "screen": {
                                "width": 684,
                                "height": 1216,
                                "panel_width": 684,
                                "panel_height": 1216,
                                "bar": "none",
                                "bar_size": 34,
                            },
                            "state": {},
                            "ops": [
                                {"op": "clear", "color": 255},
                                {
                                    "op": "text",
                                    "x": 20,
                                    "y": 20,
                                    "text": "</script>",
                                    "size": 24,
                                    "color": 13,
                                },
                            ],
                            "logs": [],
                            "errors": [],
                        }
                    ],
                }
            ],
        }
        rendered = preview.build_html(payload, "测试预览")
        self.assertIn("测试预览", rendered)
        self.assertIn("drawSystemBar", rendered)
        self.assertIn("applyGrayResponse", rendered)
        self.assertNotIn("__PREVIEW_DATA__", rendered)
        self.assertIn("<\\/script>", rendered)
        self.assertIn('"eink_calibration":true', rendered)
        self.assertIn('"eink_response":[[0,44]', rendered)
        self.assertIn('"legacy_response":[[0,0]', rendered)
        self.assertNotIn("contrast(1.05)", rendered)
        self.assertNotIn("grayscale(1)", rendered)

    def test_payload_defaults_to_eink_calibration_and_can_disable_it(self) -> None:
        calibrated = preview.build_payload([])
        self.assertTrue(calibrated["eink_calibration"])
        self.assertEqual(calibrated["eink_response"][0], [0, 44])
        self.assertEqual(calibrated["eink_response"][-1], [255, 220])
        self.assertEqual(calibrated["legacy_response"][0], [0, 0])

        legacy = preview.build_payload([], eink_calibration=False)
        self.assertFalse(legacy["eink_calibration"])
        rendered = preview.build_html(legacy, "旧版")
        self.assertIn('"eink_calibration":false', rendered)

    @unittest.skipUnless(shutil.which("texlua"), "texlua is not installed")
    def test_runtime_captures_startup_and_key_command(self) -> None:
        texlua = shutil.which("texlua")
        assert texlua
        app = preview.load_app(ROOT / "apps" / "2048", "zh")
        startup = preview.run_scene(
            app,
            preview.Scene("启动", 684, 1216),
            "zh",
            texlua,
        )
        self.assertEqual(startup["screen"]["width"], 684)
        self.assertEqual(startup["screen"]["height"], 1182)
        self.assertTrue(startup["ops"])
        self.assertFalse(startup["errors"])

        game = preview.run_scene(
            app,
            preview.Scene("游戏页", 684, 1216, [{"cmd": "key", "key": 2}]),
            "zh",
            texlua,
        )
        texts = [
            str(item.get("text"))
            for item in game["ops"]
            if item.get("op") == "text"
        ]
        self.assertIn("分数 / SCORE", texts)
        self.assertNotIn("开始游戏", texts)

    @unittest.skipUnless(shutil.which("texlua"), "texlua is not installed")
    def test_online_scenario_can_complete_network_request(self) -> None:
        texlua = shutil.which("texlua")
        assert texlua
        with tempfile.TemporaryDirectory(prefix="lumi-preview-app-") as temporary:
            app_dir = Path(temporary) / "sample"
            (app_dir / "src").mkdir(parents=True)
            (app_dir / "manifest.json").write_text(
                json.dumps(
                    {
                        "formatVersion": 1,
                        "appId": "test.preview",
                        "version": "1.0.0",
                        "name": {"zh-Hans-CN": "预览测试"},
                        "capabilities": ["NETWORK.HTTP"],
                    }
                ),
                encoding="utf-8",
            )
            (app_dir / "src" / "main.lua").write_text(
                """
function on_init()
  local id = net.get("https://example.test/data")
  gfx.clear(255)
  gfx.text(20, 20, id and "waiting" or "offline", 24, true, 13, 0, 600)
  gfx.flush("page")
end
function on_net(id, ok, status, payload)
  gfx.clear(255)
  gfx.text(20, 20, tostring(payload), 24, true, 13, 0, 600)
  gfx.flush("page")
end
""".strip(),
                encoding="utf-8",
            )
            app = preview.load_app(app_dir, "zh")
            frame = preview.run_scene(
                app,
                preview.Scene(
                    "loaded",
                    684,
                    1216,
                    commands=[
                        {
                            "cmd": "net_result",
                            "id": 1,
                            "ok": True,
                            "status": 200,
                            "payload": {"value": 7},
                        }
                    ],
                    network=True,
                ),
                "zh",
                texlua,
            )
        texts = [
            str(item.get("text"))
            for item in frame["ops"]
            if item.get("op") == "text"
        ]
        self.assertEqual(texts, ['{"value":7}'])
        self.assertFalse(frame["errors"])

    @unittest.skipUnless(shutil.which("texlua"), "texlua is not installed")
    def test_bundled_weather_and_parking_scenarios_render(self) -> None:
        texlua = shutil.which("texlua")
        assert texlua
        weather = preview.load_app(ROOT / "apps" / "weather", "zh")
        weather_scenes, weather_lang = preview.load_scenario(
            preview.SCENARIO_DIR / "weather.json",
            weather,
            "zh",
        )
        weather_frame = preview.run_scene(
            weather,
            weather_scenes[0],
            weather_lang,
            texlua,
        )
        weather_texts = [
            str(item.get("text"))
            for item in weather_frame["ops"]
            if item.get("op") == "text"
        ]
        self.assertTrue(any("南京" in text for text in weather_texts))
        self.assertIn("最高 10° · 最低 1°", weather_texts)
        self.assertFalse(weather_frame["errors"])

        parking = preview.load_app(ROOT / "apps" / "parking", "zh")
        parking_scenes, parking_lang = preview.load_scenario(
            preview.SCENARIO_DIR / "parking.json",
            parking,
            "zh",
        )
        parking_frame = preview.run_scene(
            parking,
            parking_scenes[0],
            parking_lang,
            texlua,
        )
        parking_texts = [
            str(item.get("text"))
            for item in parking_frame["ops"]
            if item.get("op") == "text"
        ]
        self.assertIn("苏A·12345", parking_texts)
        self.assertFalse(parking_frame["errors"])


if __name__ == "__main__":
    unittest.main()
