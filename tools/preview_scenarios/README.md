# App 预览场景

`tools/render_app_preview.py` 默认给每个 App 生成竖版与横版启动画面。如果这里存在与
`apps/<目录名>` 同名的 `<目录名>.json`，工具会自动读取该场景文件，生成更多交互状态。

当前附带三个示例：

- `2048.json`：启动画面与横竖版游戏页（使用 `key` 命令）。
- `parking.json`：预置 `config.json` 来直接生成已配置的停车牌，并用定时器命令收起控制条，或打开自动休眠设置 / 拼音选字。
- `weather.json`：启用离线网络桩，注入 IP 与 Open-Meteo 响应，再自动切换到逐时、7 日和设置页。

场景文件示例：

```json
{
  "app": "2048",
  "language": "zh",
  "network": false,
  "files": {
    "save.json": { "version": 1 }
  },
  "commands": [
    { "cmd": "key", "key": 2 }
  ],
  "scenes": [
    {
      "name": "竖版 · 启动画面",
      "orientation": "portrait"
    },
    {
      "name": "横版 · 游戏页",
      "orientation": "landscape",
      "commands": [
        { "cmd": "key", "key": 0 }
      ]
    }
  ]
}
```

- `app` 可写应用目录名或 `manifest.json` 中的 `appId`。
- `orientation` 支持 `portrait`、`landscape`；也可直接写 `width` / `height`。
- 顶层 `commands` 会在每个场景启动后执行，场景内的 `commands` 随后执行。每个场景使用全新的临时数据目录，避免互相污染。
- `files` 会在启动前写入场景的数据目录；字符串按原样写入，对象和数组按 JSON 写入。
- `network: true` 会启用离线网络桩：`net.get` / `net.request` 返回递增请求号，可通过
  `{ "cmd": "net_result", "id": 1, "ok": true, "status": 200, "payload": {...} }`
  注入响应。`payload` 不是字符串时会自动序列化为 JSON。
- 其余命令字段沿用 `tools/simulator_runtime.lua` 协议，例如 `touch`、`swipe`、`key`、
  `timer`、`input`、`resize`、`wifi` 和 `wake`。
