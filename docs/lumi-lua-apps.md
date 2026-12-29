# lumi_apps — Lumi for Pico Lua 应用开发指引

`lumi_apps` 是面向小纸 Pico（Lumi）墨水屏设备的第三方 Lua 应用集合。本指南适配固件 **1.0.4 及以上版本**（已在 1.0.4 / 1.0.5 验证），基于 1.0.4 内置的 8 个 DAP 应用，以及 `apps/2048/`、`apps/boxoban/`、`apps/magic-tower-classic/` 与 `apps/weather/` 的开发和多视口模拟器回归经验整理。

当前 `lumi_apps` 集合包含 `2048`、`推箱子`、`魔塔·经典` 和 `天气简报` 四个应用。后续应用请继续放在 `apps/<目录名>/` 下，并沿用同一套目录、manifest 和开发规范。

> **免责声明**
>
> 本项目是非官方社区项目，仅用于学习、研究、互操作和开发交流，与 Lumi / 小纸 Pico 的设备厂商及固件权利人不存在隶属、授权、合作或认可关系。本文档中的接口说明、分析结论和示例来自个人对自备固件的分析、互操作研究及实机测试，不代表官方文档，也不保证完整、准确或持续有效。
>
> 本仓库不包含官方固件镜像、从固件解密得到的完整内置应用源码或其他受版权保护的原始固件资源。相关名称、商标、固件及内置应用的权利归其各自权利人所有，本项目不对其主张任何权利。
>
> 如果你是本项目涉及内容的权利人或授权代表，认为本文档或仓库内容侵犯了你的合法权益，或你不希望相关内容被公开，请通过本仓库的 Issue 或 GitHub 账号 [`@lf7817`](https://github.com/lf7817) 联系维护者。收到通知后，我们会尽快核实并删除、修改或停止分发相关内容。
>
> 使用者应自行确认获取和使用固件、分析资料及相关代码的合法性，并遵守所在地法律、设备条款和第三方许可。本文档按“现状”提供，不对使用后果作任何明示或默示担保。

适用于：

- 小纸 Pico / Lumi（ESP32-S3，684×1216 电子墨水屏，横屏 1216×684）
- 固件 1.0.4 及以上（1.0.4 / 1.0.5 已验证，Lua 与 DAP 接口保持一致），内置 Lua 5.4.7
- 在 TF 卡 `/sdcard/apps/` 下运行的第三方 `.dap` 应用包

> 固件未公开正式的第三方 Lua SDK，下文接口来自运行时注册表的逆向结果。升级固件后请重新做真机验证，并在关键路径上使用 `pcall` 或能力判断。
>
> **1.0.4 必须注意：**固件改为扫描 `/sdcard/apps/*.dap`，不再识别 `/sdcard/apps/<应用ID>/main.lua` 目录式应用。应用名称、版本、图标和入口由 DAP 内的 `manifest.json` 与 `payload/i18n.json` 提供；未签名的外部 DAP 还需要在「设置 → 未知来源应用」中开启后才能启动。
>
> **1.0.4+ 兼容说明：**1.0.5 未改动 Lua 5.4 运行时、Lua API 注册表、DAP 扫描/解析逻辑和内置 8 个应用，按 1.0.4 规范打包的 `.dap`、以及本仓库的 2048 / 推箱子 / 魔塔·经典均可直接在 1.0.5 上使用。下文接口以 1.0.4 逆向结果为基线，适用于 1.0.4 及以上版本；不要精确判断 `sys.os_version() == "1.0.4"`，应使用能力判断或 `sys.api_version()`。不兼容 1.0.2 及更早版本。

## 目录

1. [最快上手](#1-最快上手)
2. [固件与运行模型](#2-固件与运行模型)
3. [源目录、DAP 与 manifest](#3-源目录dap-与-manifest)
4. [生命周期与事件](#4-生命周期与事件)
5. [屏幕、旋转与布局](#5-屏幕旋转与布局)
6. [输入、点击与手势](#6-输入点击与手势)
7. [绘图与电子墨水刷新](#7-绘图与电子墨水刷新)
8. [声音与系统限制](#8-声音与系统限制)
9. [文件、存储与网络](#9-文件存储与网络)
10. [最小骨架与常用做法](#10-最小骨架与常用做法)
11. [应用案例](#11-应用案例)
12. [固件内置应用参考](#12-固件内置应用参考)
13. [图标与发布检查](#13-图标与发布检查)
14. [排错清单](#14-排错清单)
15. [DAP 与接口附录](#15-dap-与接口附录)

---

## 1. 最快上手

### 应用集合结构

仓库的 `apps/<目录名>/` 是开发源目录，并直接采用标准 DAP 目录布局；设备上的应用是 `/sdcard/apps/<appId>.dap` 文件。打包器读取该目录并生成内容相同的 ZIP 包。

```text
lumi_apps/
  apps/
    2048/                    # 数字合成游戏
      manifest.json
      payload/
        main.lua
        i18n.json
        icons/read_0.png
    boxoban/                 # 推箱子（Boxoban 数据 12 卷 360 关）
      manifest.json
      payload/
        main.lua
        i18n.json
        icons/read_0.png
        boxoban-LICENSE.txt
        boxoban-NOTICE.txt
    parking/                 # 停车码（二维码指向配套拨号网页）
      manifest.json
      payload/
        main.lua
        i18n.json
        icons/read_0.png
  docs/
    lumi-lua-apps.md
  web/                       # React SPA：根路由重定向、模拟器、停车联系页
    src/routes/              # TanStack Router 文件路由
    src/features/            # 页面与模拟器运行时
    tests/                   # Vitest 回归
  tools/
    simulator_runtime.lua
    build_dap.py             # 生成 Lumi 1.0.4+ DAP 应用包
```

新增应用时在 `apps/` 下建立新的应用目录，例如 `apps/calculator/`、`apps/notes/`。

### 安装应用：2048（示例）

1. 用 FAT32 或 exFAT 格式化 microSD 卡。
2. 在仓库根目录生成 DAP：

```bash
python3 tools/build_dap.py apps/2048 -o dist/lf7817.2048.dap
```

3. 把 `dist/lf7817.2048.dap` 直接复制到 TF 卡根目录的 `apps/` 下，最终路径应为：

```text
/sdcard/apps/lf7817.2048.dap
```

4. 插卡并重启设备。外部 DAP 会被标记为未签名，首次使用前请在「设置 → 未知来源应用」中开启开关，然后打开“应用”列表中的 `2048`。

应用运行时，相对路径会落在自己的数据目录：

```text
/sdcard/apps/data/lf7817.2048/save.json
```

### 最小可运行应用

第三方应用使用明文 Lua 5.4，不需要重刷固件。在源目录准备好文件后，用打包器生成 DAP：

```text
apps/
  hello/
    manifest.json
    payload/
      main.lua
      i18n.json
      icons/read_0.png
```

```lua
local G = gfx.G

function on_init()
    sys.keys(nil, "退出")
end

function on_draw()
    local w, h = gfx.size()
    gfx.clear(G.PAPER)
    gfx.text(w / 2, h / 2 - 30, "Hello Lumi", 42, true, G.INK, 1)
end

function on_key(key)
    if key == 2 then
        sys.exit()
    end
end
```

```bash
python3 tools/build_dap.py apps/hello -o dist/lf7817.hello.dap
```

打包器会按该目录生成 DAP，并保持 `manifest.json` 与 `payload/` 结构不变。

### Web 站点与模拟器（Bun + React + TanStack Router）

改完应用不必每次都拷到 TF 卡。`web/` 是统一 React SPA，不需要 Python 服务或本机 Lua；它把同一个 `tools/simulator_runtime.lua` 和 `apps/` 打包为静态资源，Lua 5.4 由 wasmoon 提供的 WebAssembly 版本在 Web Worker 中执行：

```bash
cd web
bun install
bun run dev
```

`/` 暂时由客户端重定向到 `/simulator/`，另两个客户端路由是 `/simulator/` 和 `/parking/`。TanStack Router 负责文件路由与懒加载，React 负责页面和控件，模拟器的 worker、Lua、虚拟文件系统与 Canvas 渲染保留在独立的非 React 运行时中。根路由不提供视觉布局，两个子页面各自组织页面结构：模拟器恢复侧栏加设备区的原布局，停车页使用自己的聚焦布局。

模拟器覆盖的主要行为：

- 每个页面实例启动独立 Lua VM 和虚拟文件系统，多人或多标签页访问不会共享运行时状态
- 应用存档按标签页会话写入 IndexedDB，刷新后恢复；清空操作只影响当前标签页
- `on_init` / `on_draw` / `on_touch` / `on_swipe` / `on_vswipe` / `on_key` / `on_timer` / `on_wake` / `on_input` / `on_exit`
- 684×1216 与 1216×684 旋转；34px 系统软键栏；软键可见时 `gfx.size()` 为竖屏 `684×1182` / 横屏 `1182×684`，隐藏后恢复 `684×1216` / `1216×684`
- `gfx` 基础绘图、0–255 灰阶与真实 `G` 色值、1.15 倍行高文字排版、`flush("fast"/"page"/"full", ...)`、`du` / `du_end`
- `sys` 软键、`drag_mode`、`set_timer`、`beep`、`chime`、`toast`、`exit`、1.0.4 `app_info` 字段；`fs`/`kv`/`json`/`crypto`/`alarm`/`ui.input`；`quotes` 提供空列表/打开失败桩；`lock.capture` 返回成功并记录日志，但不生成真实设备锁屏缓存
- 触摸回退与真机反向的 `on_swipe` / `on_vswipe`，可用日志确认 120ms 去重
- 切换应用或点击屏幕游玩区后，键盘焦点会回到模拟屏幕，方向键和软键快捷键可直接控制应用
- 模拟器侧栏顶部提供自己的品牌区，以及 Lumi 网站（`https://sb.hi.cn/`）、小纸 Pico 文档（`https://dot.mindreset.tech/docs/read_0`）与 GitHub 仓库入口（`lf7817/lumi_apps`）；这些入口属于模拟器自身布局，不使用公共页头
- 应用面板的“下载应用”按钮指向构建生成的静态 `downloads/<appId>.dap`，可直接在 GitHub Pages 下载；复制到 TF 卡 `/sdcard/apps/` 即可使用
- `/parking` 是同一 SPA 的懒加载路由，供停车码二维码打开；页面用 React 文本节点展示经 codec 校验的联系方式，拨号入口仍是原生 `<a href="tel:…">`
- 内置应用与本地开发预览直接读取 `apps/<id>/payload/main.lua`；下载用的 `.dap` 由同一份源目录打包生成
- 支持把本地 `.dap` 包（包括刚下载的 `downloads/<appId>.dap`）直接拖到模拟器任意位置，或点击“选择 DAP 文件”预览；模拟器会解析 ZIP（stored / deflate）并校验 `manifest.json`、`payload/i18n.json`、图标与 `payload/main.lua`
- 顶部“模拟 Wi‑Fi”开关默认开启：`net.request` / `net.get` / `net.download` 经浏览器 `fetch` 访问真实网络，`sys.wifi_status()`、`net.status()` 与 `on_wifi` 回调同步反映连接状态；切到离线后请求立即返回 `nil, "no_wifi"`。联网模拟保留 4 并发上限、取消、超时、256 KiB 响应上限与 `on_net(req_id, ok, status, payload)` 回调，但受浏览器 CORS 与网络策略限制；独立 `simulator_runtime.lua` 仍为离线模拟。中文字体用系统中文字体近似真机的寒蝉端黑体，图标细节、刷新时延与残影被简化，`gfx.image`、`gfx.qr`、`gfx.text_lines`、`gfx.measure_lines` 尚未模拟

可用 `bun run lint` 检查 TypeScript/React，`bun run test` 运行 Vitest 的 Lua 会话、DAP、网络、参数解包和页面测试，`bun run build` 生成 `dist/`，`bun run check:build` 检查按路由拆包边界，`bun run preview` 按 `/lumi_apps/` 基路径本地预览。GitHub Pages 工作流会运行同一组检查并只分发静态文件，不会在服务器上执行 Lua 或保存用户状态。

模拟器 Lua 为 5.4 系列 WebAssembly 构建；少量 Lua 版本细节和真机行为仍需在 Lua 5.4.7 设备上最终确认。已提交的界面预览图、系统软键栏样式与文字基线导出约定见 [`docs/design/`](design/README.md)。

---

## 2. 固件与运行模型

### 技术栈

- 硬件：ESP32-S3
- 系统：ESP-IDF 6.1
- 脚本引擎：Lua 5.4.7
- 屏幕：684×1216 电子墨水屏（横屏 1216×684），支持竖屏/横屏旋转
- 存储：TF 卡 `/sdcard`

### 应用扫描规则

- 1.0.4 及以上版本扫描 `/sdcard/apps/` 下的普通文件，只接受小写 `.dap` 后缀；文件应直接位于该目录，不再解压到子目录。
- DAP 是 ZIP 容器，默认入口为 `payload/main.lua`，manifest 为 `manifest.json`，本地化名称为 `payload/i18n.json`。
- 应用标识来自 DAP manifest 的 `appId`，不是 `.dap` 文件名；长度 1–32 字节，只允许小写字母、数字、`.`、`_`、`-`。仓库规则要求 `appId` 必须包含命名空间（`<namespace>.<app-name>`）；仓库自有应用默认使用 `lf7817.*`，外部 PR 保留贡献者 `manifest.json` 中已有的合法命名空间和 `appId`。
- 最多 32 个应用槽位（含内置 8 个），外部 DAP 按 `appId` 去重。
- 扫描流程：打开 `/sdcard/apps` → 过滤 `.dap` 普通文件 → 打开 ZIP → 验证 `manifest.json`、`payload/i18n.json` 与入口脚本 → 写入应用记录并按 `appId` 去重。
- `payload/main.lua` 在顶层定义全局回调函数，例如 `on_init`、`on_draw`、`on_touch`，不是返回模块表。
- 顶层 `local` 变量的生命周期等于应用运行期间，可用于保存游戏状态。
- 仓库 `apps/<目录名>/` 是开发源目录，不是设备目录；安装前先执行 `python3 tools/build_dap.py` 生成 `.dap`。

### 明文源码、DAP 与内置应用

- 外部 DAP 内的 `payload/main.lua` 使用明文 Lua。
- 1.0.4 及以上固件内置 8 个应用（1.0.5 中内容不变），全部以 DAP ZIP 形式内嵌；启动时直接读取其中的 `manifest.json`、`i18n.json` 与入口脚本。
- 固件把内部包标记为 `from_sd = false, signed = true`；从 `/sdcard/apps/` 扫描到的包标记为 `from_sd = true, signed = false`，所以首次启动外部 DAP 需开启「设置 → 未知来源应用」。
- DAP ZIP 中没有签名成员或包尾签名区，SD 扫描和 manifest 解析也不读取第三方签名材料；外部应用需要开启未知来源开关。

### 关键固件位置（1.0.4 基线）

> 下表地址来自 1.0.4 镜像。1.0.5 中 Lua 运行时、应用扫描/DAP 解析相关代码整体平移 `+0x6C`（例如 DAP manifest/i18n 解析从 `0x420e92b0` 变为 `0x420e931c`），接口逻辑未变。

| 内容 | 地址/字符串 |
| --- | --- |
| 应用目录 | `/sdcard/apps`，`0x3c24e818` |
| DAP 后缀 | `.dap`，`0x3c24e828` |
| 应用文件路径 | `/sdcard/apps/%s`，`0x3c24e830` |
| 应用数据目录 | `/sdcard/apps/data/%s`，`0x3c24df64` |
| DAP manifest | `manifest.json`，`0x3c24e730` |
| DAP 本地化 | `payload/i18n.json`，`0x3c24e778` |
| 默认入口 | `payload/main.lua`，`0x3c24df40` |
| 预装与 SD 应用扫描 | `0x420e97dc`，SD 分支 `0x420e9a87` |
| DAP manifest / i18n 解析 | `0x420e92b0` |
| 内置 DAP 描述表 | `0x3c600084`（数量 8）/ `0x3c600088` |

---

## 3. 源目录、DAP 与 manifest

### 开发源目录

仓库源目录直接采用标准 DAP 结构：

```text
apps/
  myapp/
    manifest.json
    payload/
      main.lua
      i18n.json
      icons/read_0.png
      ...            # 可选的其他包内资源
```

`manifest.json` 使用 1.0.4+ DAP schema，`device[].icon` 固定写 `payload/icons/read_0.png`。打包器直接读取该目录并生成 ZIP。

```json
{
  "formatVersion": 1,
  "appId": "lf7817.example",
  "version": "1.0.0",
  "device": [
    {
      "series": "read",
      "model": "read_0",
      "edition": 1,
      "icon": "payload/icons/read_0.png"
    }
  ],
  "capabilities": ["STORAGE.FILES"]
}
```

字段约束：

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `formatVersion` | number | 固定为 `1` |
| `appId` | string | 1–32 字节，小写字母、数字、`.`、`_`、`-`；必须包含命名空间，格式为 `<namespace>.<app-name>`。仓库自有应用默认使用 `lf7817.<app-name>`（如 `lf7817.2048`）；外部 PR 保留其 `manifest.json` 中已有的合法 `appId` |
| `version` | string | 非空，最长 31 字节 |
| `device` | array | 至少含一个匹配 Lumi for Pico 的设备项 |
| `device[].series` | string | `read` |
| `device[].model` | string | `read_0` |
| `device[].edition` | number | `1` |
| `device[].icon` | string | 固定为 `payload/icons/read_0.png` |
| `entry` | string | 可选，默认 `payload/main.lua` |
| `capabilities` | array | 可选，最多 12 项，每项最长约 31 字节 |

`manifest.json` 与 `payload/i18n.json` 在固件中各有约 1024 字节读取上限。

### `payload/i18n.json`

三个语言项均为 1–63 字节 UTF-8：

```json
{
  "zh-Hans-CN": "我的应用",
  "zh-Hant-TW": "我的應用",
  "en-US": "My App"
}
```

### DAP 包布局

DAP 是普通 ZIP，建议与内置包一样使用无压缩存储（`ZIP_STORED`）。打包结果固定为：

```text
manifest.json
payload/i18n.json
payload/icons/read_0.png
payload/main.lua
```

```bash
python3 tools/build_dap.py apps/myapp -o dist/myapp.dap
python3 tools/build_dap.py --all apps -o dist
```

### 自定义图标

- 推荐 256×256、8-bit RGBA PNG。
- 图标直接放在 `payload/icons/read_0.png`；外部 DAP 当前推荐只使用 PNG。
- 图标会显示在应用列表中，建议用大色块、粗轮廓和高对比，不要依赖很细的线条或小字。
- 同时缩到 64×64 检查可读性。
- 仓库中的 `apps/2048/payload/icons/read_0.png` 就是按此规格制作的，四个方块按阅读顺序组成“2048”。

---

## 4. 生命周期与事件

### 回调表

在 `payload/main.lua` 顶层定义这些全局函数。用不到的可以不定义。

| 回调 | 触发时机与用途 |
| --- | --- |
| `on_init()` | 应用启动；加载存档、初始化状态、设置软键和模式 |
| `on_draw()` | 系统要求重绘；只负责把完整界面画进帧缓冲 |
| `on_touch(ev, x, y)` | 触摸事件；`ev` 为 `"down"`、`"move"` 或 `"up"` |
| `on_swipe(dir)` | 水平系统手势；本机实测 `dir < 0` 为右滑、`dir > 0` 为左滑 |
| `on_vswipe(dir)` | 垂直系统手势；`dir < 0` 为上滑、`dir > 0` 为下滑 |
| `on_key(key)` | 软键/物理键；`0` / `2` 为两个系统软键（竖屏左/右，横屏见第 6 节） |
| `on_timer()` | `sys.set_timer(ms)` 设置的周期定时器触发 |
| `on_wake()` | 屏幕从睡眠恢复；通常需要整页刷新恢复画面 |
| `on_exit()` | 退出应用；保存状态、关闭 `drag_mode`、停止声音 |
| `on_input(ok, text)` | `ui.input(...)` 输入框的异步结果 |
| `on_net(req_id, ok, status, payload)` | `net.request(...)` 的异步结果；`payload` 为响应体、下载保存路径或错误文本 |
| `on_wifi(connected, ssid)` | Wi-Fi 连接可用时固件尝试触发；`connected` 为布尔值，`ssid` 为当前网络名 |

固件字符串中还注册了 `on_ble`，但内置应用没有使用它，不建议依赖。`on_wifi(connected, ssid)` 虽然可用，但内置应用也都没有依赖它；关键联网流程应主动查询 `sys.wifi_status()` / `net.status()`，不能只等待该回调。

### 生命周期要点

- `on_init()` 只执行一次，适合建立默认状态和读取存档。
- 应用不会自动持久化 Lua 变量；状态变化后需写盘（可合并、节流），并在 `on_exit()` 时兜底写入未保存状态。
- `on_draw()` 不要反复调用 `gfx.flush`。把绘制和刷新分开：事件处理中重画受影响内容后，再调用一次或多次 `gfx.flush`。
- 横竖屏切换会再次触发绘制；不要在 `on_init()` 里把坐标写死，应在 `layout()` 中调用 `gfx.size()` 重新计算。
- 退出前如果开启了 `sys.drag_mode(true)`，务必在 `on_exit()` 里调用 `sys.drag_mode(false)`。
- 周期性任务用 `sys.set_timer(ms)`，结束时设为 `0`；需要保持屏幕唤醒时配合 `sys.keep_awake(true)`，完成后关闭并视需要 `sys.doze(false)`。

### 软键标签

```lua
sys.keys("撤销", "退出")
```

- 第一个参数显示在左键 `0` 上，第二个显示在右键 `2` 上。
- 横屏时系统栏位于右侧，`0` 显示在上方、`2` 显示在下方；若界面约定“返回永远在物理左侧”，需要按 `W > H` 交换参数与 `on_key` 分支。
- 传 `nil` 可以清掉对应标签。
- 中部“首页”由系统处理。
- 标签不会根据应用状态自动更新；如果状态变化后文案要变，应在 `on_draw()` 或每个事件末尾调用 `update_keys()`。1.0.4+ 的 8 个内置应用都采用包装回调的方式在事件后刷新标签。

---

## 5. 屏幕、旋转与布局

### lumi_apps 统一布局规范

仓库内所有应用统一遵循以下约束：

- 完整面板 `684×1216`（横屏 `1216×684`）是唯一真机像素设计基准。不要使用 `540×960` 等独立设计画布，也不要在整套 UI 上引入全局缩放系数（例如 `ui_scale` / `ui_px()`）。
- 坐标、宽高、字号、圆角、描边、间距与触控区直接写真实像素值；需要响应式尺寸时按当前 `W, H` 计算，不通过统一乘数缩放整个界面。
- 运行时始终以 `gfx.size()` 为准：系统软键可见为 `684×1182 / 1182×684`，隐藏为 `684×1216 / 1216×684`。不要假设启动时一定是完整面板尺寸。
- 固定坐标内容必须同时落在四种视口内；棋盘、分栏、列表宽度和底部操作区等使用当前 `W, H` 计算。
- 系统软键栏已经由 `gfx.size()` 从高度或宽度中扣除，应用无需再额外预留 34px；视觉内边距按设计直接写像素值。

### 实际尺寸与方向

始终通过 `gfx.size()` 读取当前方向：

| 方向 | `w, h` |
| --- | --- |
| 竖屏 | `684 × 1182`（软键可见）/ `684 × 1216`（软键隐藏） |
| 横屏 | `1182 × 684`（软键可见）/ `1216 × 684`（软键隐藏） |

判断方式：

```lua
local W, H = gfx.size()
local landscape = W > H
```

### 安全区域

- 完整屏幕逻辑分辨率为竖屏 `684×1216`、横屏 `1216×684`，绘图和触摸坐标使用同一套像素坐标。
- 竖屏且系统软键可见时，固件从 `gfx.size()` 的高度中扣除底部 34px 系统栏（返回 `684×1182`）；横屏且软键可见时，从宽度中扣除右侧 34px（返回 `1182×684`）。系统栏区域不属于应用帧缓冲，也不会作为应用触摸事件传入。
- `sys.keys_visible(false)` 会隐藏系统软键栏，并让 `gfx.size()` 恢复完整屏幕尺寸：竖屏 `684×1216`、横屏 `1216×684`。隐藏后用户会失去系统的左/右/首页入口，普通游戏不建议默认隐藏。
- 应用无需再为系统栏额外预留安全边距；2048 的内边距直接使用真机像素值（竖屏常规页面左右 23、首页 46，横屏右侧安全边距 51），无需额外缩放。

### 内置应用的顶部栏惯例

内置应用普遍使用：

```text
返回按钮：x=20, y=18, w=60, h=56，圆角 28，图标 "back"
标题：x=96, y=26, 字号 34，粗体
```

这能和其他应用保持视觉一致，也留出了合适的点击区域。

### 从 2048 迭代得到的布局结论

`apps/2048/` 当前采用“首页 + 棋盘 + 二级页”结构，并移除了常驻屏幕方向键。经 684×1216 真机校准后的模拟器横竖屏与多尺寸回归，确认以下经验：

1. **必须同时支持横竖屏重新布局**：在 `on_draw()`、`on_touch()`、`on_wake()` 中都可以调用 `layout()`，不要只在 `on_init()` 计算一次。
2. **移动入口改为滑动，不把方向键常驻在棋盘旁**：棋盘和底部操作区因此有更大空间，更接近常见手机 2048 的交互。
3. **竖屏按“顶栏—数据条—棋盘—操作”分层**：顶部 2048 标题与标签、右上角首页 / 设置按钮；分数 / 最高 / 用时合并为一条浅灰数据条；棋盘按 658px 上限居中并占据视觉中心；撤销 / 新局固定在视口底部；不再显示底部目标提示或全刷计数。
4. **横屏左右分栏**：左侧为标题、三行纵向数据条（分数 / 最高 / 用时）和底部撤销 / 新局，右侧棋盘按可用高度取 658px 上限；系统栏的 34px 已从 `gfx.size()` 宽度中扣除，2048 还在应用视口内保留 51px 安全边距，左右内容边距各 30px。
5. **菜单放不下就拆二级页**：首页只保留大字标题、2×2 方块主视觉、最高分 / 最大方块、开始或继续、新局和一块浅灰菜单面板（记录 / 玩法 / 设置）；棋盘尺寸、确认弹窗、自动保存、应用提示音和清残影设置放到设置页或独立页面。
6. **棋盘尺寸要动态重算格径和字号**：3×3、4×4、5×5 共用同一套布局，不写死 4×4 的像素值；大数字在 5×5 棋盘上仍需缩小字号并限制最大宽度。
7. **计时采用低频局部刷新**：棋盘页每 10 秒只刷新“用时”卡片，并在每次有效移动或撤销后同步；不要每秒整屏刷新。
8. **触摸区域要留足间距**：竖屏顶部图标按钮 62×62、横屏 56×56；主要按钮高 74–84px，游戏操作按钮高 68–70px，列表行高 70px；滑动阈值随格子大小调整，避免小棋盘误触。
9. **直接使用真机像素（项目统一规范）**：所有应用共享上方的统一布局规范；2048 是首个按该规范实现的参考应用，所有布局、字号、圆角、间距和触控区都直接写为 684×1216 / 1216×684 真机像素值，每次 `layout()` 只读取 `gfx.size()` 返回的实际可视宽高；系统软键栏导致的可视区域变化（684×1182 / 1182×684）由真实 W/H 直接参与边距、棋盘上限与底部定位，不引入独立设计画布或缩放系数。
10. **统一软键语义（项目规范）**：物理左侧按键始终是返回 / 退出侧。竖屏时绑定左键 `0`；横屏时系统栏位于右侧，上方对应 `0`、下方对应 `2`，物理左侧按键落在下方，因此 `W > H` 时必须交换 `sys.keys()` 文案与 `on_key()` 的分支。二级页、游戏页与弹窗中，物理左键负责返回、关闭或取消；根页面（首页 / 标题页 / 卷册页）没有上一级时，物理左键退出应用。物理右键负责开始、继续、确认、撤销、下一页等当前页面的主要操作，任何页面都不退出应用。2048、推箱子、魔塔·经典均采用此约定。
11. **清残影全刷设置**：有效移动与撤销都计入累计步数，达到设置间隔时执行一次 `gfx.flush("full")` 并清零计数；默认 30 步，可在 10 / 20 / 30 / 60 步之间切换；设置页提供“立即全刷一次”，新局、继续游戏和 `on_wake()` 也会全刷。全刷计数只在设置页显示，不在游戏页展示。

### 2048 当前布局参数

2048 直接按 `684×1216`（横屏 `1216×684`）真机像素编写布局，每次 `layout()` 都使用 `gfx.size()` 返回的真实 `W, H`。系统软键可见时视口为 `684×1182` / `1182×684`，高度或宽度减少 34px；棋盘尺寸、左右分栏、按钮位置与边距都随当前视口重新计算，没有独立设计画布或缩放系数。

竖屏 `684 × 1182`（软键隐藏时 `684 × 1216`）：

| 元素 | 位置/尺寸 |
| --- | --- |
| 首页布局 | 左右边距 28；标题块高 120；2×2 方块主视觉 430（单格 209、间距 12）居中；数据条高 92；主按钮高 74；有进度时“开始新局”高 58；单块菜单面板高 218（3 行 × 70，内边距 4）；页脚 18px。各块按当前 `H` 自动均分间距并垂直居中（无进度 5 个间隔，有进度 6 个） |
| 首页 1182 参考位置 | 无进度时标题 `y=31`、主视觉 `y=185`、数据条 `y=649`、主按钮 `y=775`、菜单 `y=883`、页脚 `y=1135`；有进度时主视觉上方标题块从 `y=30` 开始、菜单从 `y=899` 开始 |
| 游戏页顶部 | 左右边距 22；顶栏 `y=18, h=62`；首页 / 设置按钮均 62×62（设置 `x=600`，首页 `x=528`） |
| 游戏页数据条 | `y=96, h=86`；分数 / 最高 / 用时三列宽 224 / 224 / 172，共用 20px 圆角浅灰面板 |
| 游戏页棋盘 | 上限 658，4×4 实际 657×657（3×3 / 5×5 约 657×654），水平居中（`x=13`）；在数据条底部与操作按钮顶部之间垂直居中：`H=1182` 时 `y=306`，`H=1216` 时 `y=323` |
| 游戏页撤销/新局 | 高 68，宽 313，间隔 14，左右边距 22；按钮底部距视口底 26px（`H=1182` 时 `y=1088`，`H=1216` 时 `y=1122`） |
| 游戏页底部 | 不再显示目标提示、滑动提示卡或全刷计数 |
| 设置页卡片 | 左右边距 22，卡片宽 640：棋盘尺寸卡高 200（段控按钮高 62）、操作卡高 288（3 行 × 88，上下内边距 12）、清残影卡高 278（4 个间隔按钮高 62、立即全刷按钮 224×60）；三张卡片从 `y=126` 开始按剩余高度均分间距（`H=1182` 约 71px，`H=1216` 上限 72px），底部说明文字位于 `y=H-56` |
| 页脚/系统栏 | 软键可见时系统栏已从 `gfx.size()` 高度扣除 34px；首页页脚跟随动态布局 |

横屏 `1182 × 684`（软键隐藏时 `1216 × 684`）：

| 元素 | 位置/尺寸 |
| --- | --- |
| 游戏页棋盘 | 上限 658，4×4 实际 649×649（`W=1182` 时 `x=466, y=17`；`W=1216` 时 657×657，`x=492, y=13`），应用视口右侧保留 51px 安全边距 |
| 游戏页左侧面板 | `x=28`；1182 宽时宽 412（1216 宽时 438）；顶栏 `y=20, h=58`（首页 / 设置按钮 56×56），随后三行纵向数据条（分数 / 最高 / 用时，每行高 94、间隔 12，`y=98..404`） |
| 游戏页操作按钮 | 撤销/新局高 70，宽约 200，间隔 12，底部距视口底 26px（`y=588`） |
| 首页右栏 | `x=614`（1216 宽时 `x=632`），1182 宽时宽 487（1216 宽时为 503）；数据条高 90、主按钮高 84、有进度时新局高 60、菜单面板高 218，间隔均为 18；整组底边对齐左侧方块主视觉底边（`y=244 + hero.total`，684 高下为 576），无进度时从 `y=146` 开始（数据条 146–236、主按钮 254–338、菜单 356–574），有进度时从 `y=70` 开始（数据条 70–160、主按钮 178–262、新局 280–340、菜单 358–576），页脚固定 `y=H-48` |
| 首页左栏 | 标题块 `x=66, y=40`（“2048” 96px），2×2 方块主视觉总宽 332、`y=244` |
| 设置页双栏 | 内容左右边距 30，列宽约 525、间隔 20；左列棋盘尺寸卡 `y=104, h=196` + 清残影卡 `y=322, h=286`；右列操作卡 `y=104, h=288` + 说明卡 `y=414, h=154`；底部说明位于 `y=638` |
| 横屏安全区 | 应用视口内右侧留 51px；系统软键栏占用物理屏幕最右侧 34px，已不计入 `gfx` 宽度 |

---

## 6. 输入、点击与手势

### 点击处理

推荐“在 `down` 记住按下的控件，在 `up` 确认仍在同一控件内”的方式：

```lua
local press_id = nil

function on_touch(ev, x, y)
    if ev == "down" then
        press_id = hit_at(x, y)
    elseif ev == "up" then
        local pressed = press_id
        press_id = nil
        if pressed and hit_at(x, y) == pressed then
            activate(pressed)
        end
    end
end
```

`hit_at` 应从后往前遍历点击区，因为后加入的覆盖层/按钮优先级更高：

```lua
local function hit_at(x, y)
    for i = #hits, 1, -1 do
        local h = hits[i]
        if x >= h.x and x <= h.x + h.w
            and y >= h.y and y <= h.y + h.h then
            return h.id
        end
    end
    return nil
end
```

### 原始触摸与 `drag_mode`

- 不开启 `drag_mode` 时，普通应用的 `on_touch` 通常只关心 `"up"` 来做点击；也可以记录 `"down"` 坐标后自己计算滑动。
- 像素画板在 `on_init()` 中调用 `sys.drag_mode(true)`，从 `on_touch(ev, x, y)` 接收连续的 `"down"`、`"move"`、`"up"`，并在 `on_exit()` 中调用 `sys.drag_mode(false)`。
- 魔塔·经典明确在 `on_init()` 调用 `drag_mode(false)`，每次滑动只处理一次移动：`"move"` 事件被忽略。触摸 `"up"` 回退与系统 `on_swipe` / `on_vswipe` 都走 `gesture_move(direction, source)`，在 `fast_ops.rawAt` / `fast_ops.rawTouchAt` 中记录最近一次系统回调与触摸回退的时间，120ms 内只接受一次，避免同一手势被两条路径触发两次；超过 120ms 的连续滑动逐次生效，不设置动作完成后的输入锁。
- 需要连续轨迹（画板、拖拽）才开 `drag_mode`；魔塔这种一次手势严格走一格的界面应保持关闭。单击空地/楼梯逐格自动寻路与双击瞬移都由 `"up"` 点击序列自行识别，不依赖 `"move"`。

### 系统手势方向：实机与直觉不同

| 回调 | 实机方向 |
| --- | --- |
| `on_swipe(dir)` | `dir < 0` → 向右；`dir > 0` → 向左 |
| `on_vswipe(dir)` | `dir < 0` → 向上；`dir > 0` → 向下 |

这一点必须特别注意：

- 本机固件的 `on_swipe` 符号与手指移动方向相反。
- `on_touch` 原始坐标计算出来的方向符合直觉：`dx > 0` 向右、`dx < 0` 向左、`dy > 0` 向下、`dy < 0` 向上。
- 内置 KOReader 用 `dir < 0` 表示“下一页”，不要仅凭业务含义推断手指方向；在自己的应用里要实机确认。
- 2048 的修正写法：

```lua
function on_swipe(dir)
    if type(dir) ~= "number" then return end
    gesture_fallback(dir < 0 and "right" or "left")
end

function on_vswipe(dir)
    if type(dir) ~= "number" then return end
    gesture_fallback(dir < 0 and "up" or "down")
end
```

### 手势回退与去重

系统回调与 `on_touch` 计算可能同时触发。2048 同时做了：

1. 在 `on_touch("down")` 记录起点，在 `"up"` 计算 `dx/dy`。
2. 以 `max(28, cell * 0.24)` 作为最小位移阈值。
3. 比较 `abs(dx)` 与 `abs(dy)`，选择主导方向。
4. 用 `sys.millis()` 记录最后处理时间，做约 120ms 去重，避免同一次滑动被处理两次：

```lua
local last_raw_ms = -10000
local last_fallback_ms = -10000

local function gesture_fallback(dir)
    local now = sys.millis()
    if now - last_raw_ms < 120 or now - last_fallback_ms < 120 then
        return
    end
    last_fallback_ms = now
    perform_move(dir)
end
```

### 手势可靠性与兜底

多轮实机测试中确认了几项风险：

- 横向系统手势符号与手指方向相反，必须校正。
- 竖向系统手势在部分固件/触摸路径下可能不稳定，且旋转与滑动方式会影响识别。
- `on_touch` 原始拖动回退与系统 swipe 回调可能同时到达，需要时间戳去重。

2048 当前按产品设计移除了屏幕方向键，改以滑动作为移动入口，同时保留双路径可靠性处理：

- 系统 `on_swipe` / `on_vswipe` 负责标准手势回调，并继续按实机方向校正。
- `on_touch("down")` / `on_touch("up")` 记录位移，按主导轴和阈值 `max(28, cell * 0.22)` 做原始触摸回退。
- 两条路径使用 `sys.millis()` 做约 120ms 去重，避免同一次滑动被处理两次。
- 游戏页的棋盘和空白区域都可以启动滑动；按到按钮、打开确认弹窗或处于胜利/结束提示时不会启动回退。
- 非移动类关键操作仍保留可靠的屏幕按钮：返回首页、设置、撤销、新局、弹窗确认和提示层主操作。
- 由于方向键已移除，发布前必须在真机上重点复测四个方向，尤其是竖向滑动；若特定固件版本仍表现不稳，需要重新评估是否增加兜底控件。

### 软键与物理键

```lua
sys.keys("撤销", "退出")
```

- `sys.keys(left, right)` 的第一个参数显示在左键 `0`，第二个显示在右键 `2`。
- `on_key(0)` / `on_key(2)`：分别对应上述两个按键。项目统一约定物理左键为返回 / 关闭 / 取消，根页面为退出应用；物理右键为开始 / 继续 / 确认等主要操作，不退出应用。
- 竖屏时系统栏在底部，左键 `0` 在左、右键 `2` 在右；横屏时系统栏在右侧，上方对应 `0`、下方对应 `2`，而物理左侧按键在下方。所有应用在 `W > H` 时交换 `sys.keys()` 文案与 `on_key()` 回调分支，保证横竖屏下物理左键始终是返回 / 退出。
- `sys.keys_visible(false)` 可隐藏软键栏；`sys.keys_visible()` 返回当前显示状态。

---

## 7. 绘图与电子墨水刷新

### 绘制模型

所有 `gfx` 绘图命令先写入帧缓冲，调用 `gfx.flush(...)` 后才会更新电子墨水屏。

```lua
local G = gfx.G
local w, h = gfx.size()

gfx.clear(G.PAPER)
gfx.fill(x, y, w, h, G.INK)
gfx.rrect(x, y, w, h, radius, G.SURFACE)
gfx.ring(x, y, w, h, radius, stroke, G.LINE)
gfx.line(x1, y1, x2, y2, stroke, G.INK)
gfx.circle(cx, cy, radius, G.INK)
gfx.icon("back", x, y, 28, 2.4, G.INK)
gfx.text(x, y, "文本", 28, true, G.INK, 0, max_width)
```

### 常用 gfx 接口

| 接口 | 说明 |
| --- | --- |
| `gfx.size()` | 返回当前 `w, h` |
| `gfx.clear(color)` | 清空帧缓冲 |
| `gfx.fill(x, y, w, h, color)` | 填充矩形 |
| `gfx.rrect(x, y, w, h, radius, color)` | 圆角矩形 |
| `gfx.ring(x, y, w, h, radius, stroke, color)` | 圆角边框 |
| `gfx.circle(cx, cy, radius, color)` | 实心圆 |
| `gfx.line(x1, y1, x2, y2, stroke, color)` | 线段 |
| `gfx.icon(name, x, y, size, stroke, color)` | 内置图标 |
| `gfx.text(x, y, text, size, bold, color, align, max_width)` | 单行文字 |
| `gfx.text_w(text, size, bold)` | 返回文字宽度，用于防溢出 |
| `gfx.flush(mode, x, y, w, h)` | 刷新帧缓冲或指定区域 |

固件的 `gfx` 绘制接口通过 `luaL_checkinteger` 读取坐标、宽高、半径、线宽、字号、对齐和 `max_width`，传入小数会直接抛 `number has no integer representation`。由 `/`、`* 0.xx` 等计算出的几何值应在调用前取整；推箱子（`apps/boxoban/`）在 `gfx` 外层包了一层统一取整的绘制适配，避免漏掉某个填充或线段。

固件里还注册了 `gfx.text_lines`、`gfx.measure_lines`、`gfx.image`、`gfx.qr`、`gfx.du`、`gfx.du_end`。普通应用优先使用上面的基础接口；其中 `gfx.du` / `gfx.du_end` 被内置像素画板用于连续单色格的直接增量更新，见下文。

### `gfx.text` 参数

- `align`：`0` 左对齐、`1` 居中、`2` 右对齐。
- `size`：默认 `28`，会被限制在 `10–260`。
- `y` 是 `1.15 × size` 行框的顶部，不是基线，也不是字形墨迹的最顶端；字形在行框内垂直居中。
- `max_width`：可选，限制单行显示宽度；超出时按 UTF-8 字符截断，不画半个字形，也不做自动换行或自动省略号。对齐位置按截断后保留的文本宽度计算。
- `bold`：使用轻量加粗，不会切换到明显更粗的另一套字重。
- `gfx.text_w(text, size, bold)` 返回实际排版宽度（数字），同样受 `10–260` 字号限制。
- 先用 `gfx.text_w(text, size, bold)` 判断是否放得下，是内置五子棋的做法。

常用字号：

- 页面标题：34，粗体
- 按钮/正文：22–28
- 大数字/计时器：72–96

### 颜色常量

| 常量 | 数值 | 用途 |
| --- | --- | --- |
| `G.PAPER` | `255` | 纸面底色/最白 |
| `G.SURFACE` | `204` | 卡片、控件底色 |
| `G.RULE` | `187` | 很浅的分隔/次级色块 |
| `G.LINE` | `153` | 边线、中等灰阶 |
| `G.MUTED` | `87` | 次级文字、较深灰阶 |
| `G.INK` | `13` | 主文字、最深色块 |
| `G.PRESS` | `170` | 按压高亮 |

颜色是 0–255 的 8-bit 灰阶值（`0` 为黑，`255` 为白），不是 RGB 三元组；传入值会被裁剪到 `0–255`。`gfx.clear()` 未传颜色时默认 `255`，`gfx.rrect()` 未传颜色时默认 `204`，`gfx.fill()`、`gfx.ring()`、`gfx.circle()`、`gfx.line()`、`gfx.icon()` 和 `gfx.text()` 未传颜色时默认 `13`。模拟器按电子墨水的灰阶响应曲线近似显示这些数值，因此屏幕截图观感会比把数值直接当作普通 RGB 灰色更接近真机。

### 刷新模式

```lua
gfx.flush("page")                         -- 全屏 page 刷新
gfx.flush("full")                         -- 全屏完整刷新，主要用来清残影
gfx.flush("fast", x, y, w, h)             -- 只刷新小区域
gfx.flush("page", x, y, w, h)             -- 指定区域按 page 模式刷新
```

选择建议：

- **普通数字/棋子/棋盘变化**：`"fast"` 指定区域。
- **出现覆盖层、切页、较大面积变化**：`"page"` 指定区域或全屏。
- **新局、唤醒、布局切换**：全屏 `"page"`。
- **残影控制**：每 20–30 次局部更新做一次 `"full"`。

### 参考内置五子棋做局部刷新

五子棋在普通落子后只刷两块区域：

```lua
gfx.flush("fast", bx - 20, by - 20, bsize + 40, bsize + 40) -- 棋盘
gfx.flush("fast", status_box.x, status_box.y,
          status_box.w, status_box.h)                       -- 状态栏
```

出现胜负提示或点击新局/悔棋时，再整页 `gfx.flush("page")`。

2048 当前采用“变化区域优先”的刷新策略：

```lua
-- 普通移动：只刷新发生变化格子的包围矩形
gfx.flush("fast", changed.x, changed.y, changed.w, changed.h)
-- 分数 / 最高 / 用时合并为一条统计区域，每步刷新一次
gfx.flush("fast", stats_region.x, stats_region.y, stats_region.w, stats_region.h)
-- 定时器每 10 秒只刷新“用时”卡片
gfx.flush("fast", time_box.x, time_box.y, time_box.w, time_box.h)
```

- 有效移动与撤销都计入累计步数；达到设置的清残影间隔时调用一次 `gfx.flush("full")` 并清零计数。默认 30 步，可在设置中选择 10 / 20 / 30 / 60 步；设置页还提供“立即全刷一次”。
- 页面切换、确认弹窗与普通重绘用 `gfx.flush("page")`；新局、继续游戏、`on_wake()` 与手动立即全刷使用 `gfx.flush("full")`。
- 在 2048 中，胜利/结束覆盖层用 `gfx.flush("page", board_region...)`，避免整屏刷新拖慢操作。
- 撤销按钮只在从不可用变为可用（或覆盖层切换）时刷新，避免每步重复刷新无变化的按钮。

推箱子（`apps/boxoban/`）采用同一套“先重画帧缓冲、再刷新变化区域”的做法：

- 普通移动只刷新发生变化的棋盘格包围矩形、三张统计卡，以及归位进度或撤销按钮发生变化时的对应区域。
- 过关、选关、重开、帮助 / 未解锁弹层与 `on_wake()` 使用整页 `"page"` 刷新；每 60 次有效操作执行一次 `"full"` 清残影。

### 刷新注意事项

- 先在帧缓冲里把所有变化画完，再按区域 flush；不要只 flush 一小块却期望其他区域也更新。
- 传给 `gfx.flush` 的矩形要裁剪到屏幕范围内，避免负数或越界。
- 固件的 `sys.tick()` 会触发系统点击音（受固件全局静音控制），不是通用 yield；不要在每次重绘后自动调用。耗时任务应拆到多个回调或定时器中完成。
- 大量 `"fast"` 不清理会积累残影，尤其深色大块反复变化时；定期 `"full"` 很重要。
- 魔塔·经典的普通移动只重画旧/新角色格和本步变化格，再对包围这些小格的矩形发一次 `"fast"`；连续滑动不再被动作锁阻塞，仅用 120ms 混合路径去重防止同一次滑动被触摸回退与系统回调重复结算，撞墙文案未变化时也不会重复刷新提示区。单击空地/楼梯后立即按 BFS 路径自动寻路：每拍逻辑前进最多 2 格，并只做一次覆盖旧/新位置的 `"fast"` 刷新，完成后约 900ms 再调度下一拍；最后一步后保留一个 900ms 收尾拍，给真机墨水屏刷新结束后的输入派发留出窗口。只要本次寻路尚未结束，再次点击同一目标就会取消行走并直接瞬移；寻路期间点击另一块可达空地或楼梯会取消旧路径并重新寻路，系统滑动与触摸单步则一律忽略，只在常驻提示区显示“自动寻路中，请稍候…”，首次被滑动等不可执行操作打断时改为“自动寻路中，请稍后再试。”（提示区改用局部 `"fast"` 刷新）；寻路中到达的触摸序列会被忽略并吞掉对应系统滑动回调，结束后不设置额外输入锁；寻路时右键标签改为“取消”，按下只取消行走并恢复“菜单”，不打开菜单；左键仍为返回。HUD 按变化项分块刷新：属性变化只刷 `ui.hud_top_region`（高 114px）、钥匙变化只刷 `ui.keys_region`（高 42px）、整秒只刷 `ui.clock_region`（200×40）；常驻提示按 `ui.inspector_content_region` 记录新内容高度，`draw_inspector()` 同时生成 `ui.inspector_flush`：内容缩短时取旧/新内容的较大区域，清掉之前多行怪物属性/说明的残留，图鉴/楼层按钮解锁时另刷 `ui.utility_region`；横屏左侧提示区不再绘制重复的“最近消息”卡片。双击瞬移仅刷新旧/新两格并保留当前选择，不触发提示区 `"page"` 刷新。战斗面板、战斗结果、物品获得、信息、对话、商店、图鉴与楼层弹窗改用限定矩形的 `"page"` 刷新，避免大面积 `"fast"` 的棋盘格过渡，也不会刷整屏；物品获得弹窗收窄为横屏 540px / 竖屏 `W-90`，战斗结果卡收窄为横屏 620px，战斗进行中横屏面板宽 860px，战斗胜利/战利品/战败面板收窄为横屏 620×400、竖屏高 430；从战斗状态切换到胜利或战败时 `present("modal")` 会清一次旧战斗大面板，之后的胜利→战利品切换只刷小面板。战斗非终局进度步进必须使用限定矩形的 `"fast"`，`"page"` 阻塞过久会让真机跳过按钮收不到触摸。关闭弹窗时恢复旧弹窗矩形，再只刷新真正变化的底层格、HUD 分块与常驻提示内容区，且已完全包含在旧弹窗矩形内的变化区域会被跳过，不再重复刷新。只有换层、标题页、设置页和结局使用整屏 `"page"`。清残影由应用自己的计数器触发 `gfx.flush("full")`，间隔可在设置中选择 30 / 60 / 90 / 120 步（默认 30），不是固件强制。
- 寻路输入与提速：真机日志确认单次 `"fast"` 刷新返回后，墨水屏控制器仍会忙约 700ms；`50ms` 定时器实际约 720ms 后才触发，寻路期间输入也被积压到寻路结束。因此 `fast_ops.walk_tick()` 每拍先调用 `sys.set_timer(0)` 停表，一次逻辑推进最多 2 格、只做一次局部刷新，再以 900ms 调度下一拍；首拍提示也用 `"fast"` 刷新，最后一步后多留一个 900ms 收尾拍，确保约 200ms 输入窗口能接收并丢弃寻路中的触摸。单击目标后立即启动寻路，不再设确认等待；`on_touch()` 在寻路尚未结束时放行对同一目标（闪现）及另一块可达空地/楼梯（改道重新寻路）的点击，`fast_ops.walk_input_ignored(stage)` 则接管其余触摸和全部滑动单步。寻路中开始的滑动触摸会记下 `walk_touch`，即使路径先结束，后续移动/抬起仍被吞掉；抬起后以 `walk_swipe` 消费对应的系统滑动回调。该状态只属于寻路中开始的那串触摸，不会在寻路结束后额外锁住新的输入；`update_keys()` 在 `fast_ops.walk` 存在时把右键标签改为“取消”，`on_key()` 对右键先执行取消并直接返回，因此不会打开菜单；左键仍执行返回。
- 寻路提示文案：常驻提示区显示“自动寻路中，请稍候…”，寻路中尝试滑动单步等不可执行操作时改为“自动寻路中，请稍后再试。”；点击另一块可达空地/楼梯改道时不显示该提示；不在正文里写取消说明，仅通过寻路时系统右键切换为“取消”来提示。

### 逆向内置像素画板的增量刷新

内置像素画板的实现可确认以下调用链：

1. `on_init()` 调用 `sys.drag_mode(true)`，退出时调用 `sys.drag_mode(false)`。
2. `on_touch("down"/"move"/"up")` 接收连续坐标；`"move"` 时用 Bresenham 直线补齐上一个格到当前格之间的所有格，避免快速拖动漏格。
3. 每个真实变化的画布格调用一次 `gfx.du(bx + c * cell + 1, by + r * cell + 1, cell - 2, cell - 2, color ~= 0)`；整个拖动过程不调用 `gfx.flush`，也没有周期定时器。
4. 抬起时用本次拖动影响格的包围盒调用一次 `gfx.du_end(x, y, w, h)`；切换画槽、反转颜色等整页操作才用 `"page"`，清空用 `"full"`。
5. 因此视频中的跟手感来自“触摸事件频率 + 单格直接增量更新”，不是固定 FPS 定时器；连续绘制期间也不需要固定触发全刷。不能把这个结果直接当成所有复杂界面的 FPS。

`gfx.du` 的内置用法只提交 1-bit 单色格，不能直接替代由文字、圆形和多种灰阶组成的整块魔塔瓦片。魔塔·经典采用相同的“变化区域最小化”原则，但复杂瓦片仍走 `gfx.flush("fast", x, y, w, h)`，把每次普通移动的刷新面积从整块棋盘/HUD/提示区降到约两张 58px 格的大小。

---

## 8. 声音与系统限制

### 可用声音接口

```lua
sys.beep(freq_hz, duration_ms)
sys.beep_stop()
sys.chime()
sys.tick()
```

固件会对 `sys.beep` 的参数做范围限制：

- 频率：限制到约 200–8000Hz，默认约 2000Hz
- 时长：限制到约 10–1500ms，默认约 100ms

三个发声接口的行为不同：

- `sys.beep(freq, duration)`：按指定频率和时长播放提示音。
- `sys.chime()`：播放系统提示音（固定双音），无参数。
- `sys.tick()`：触发固件的系统点击音，内置应用常用在按钮回调里做按键反馈；它只受固件全局静音控制，不受应用内开关控制，也不是让出执行权的 yield。

模拟器会用短促的 3600Hz/80ms 点击音近似预览 `sys.tick()`；如果预览里按钮或重绘时频繁听到点击音，应检查是否在 `after_draw()` 或普通操作路径中误调用了它。

内置五子棋在胜负确定时调用：

```lua
sys.beep(2200, 100)
```

2048 参考它：

- 游戏结束（无路可走）：`sys.beep(2200, 100)`
- 达成 2048：`sys.beep(1800, 80)`
- 退出时：`sys.beep_stop()`
- 设置页提供“应用提示音”开关，仅在应用内拦截以上胜负提示音
- 普通点击、移动、撤销、页面切换和每 10 秒的计时刷新都不会调用 `sys.tick()`，避免额外播放固件系统点击音

推箱子只在过关时调用：

```lua
sys.beep(1800, 120)
```

- 普通移动、撤销、重开和选关页操作不播放提示音。
- 撤销过关、切换关卡、返回选关和退出时调用 `sys.beep_stop()`，避免提示音延续。
- 没有应用内音效开关；最终是否出声由固件全局声音设置决定。

内置闹钟应用的 Lua 侧只调用 `sys.chime()` 试听，并用 `alarm.set_ring` / `alarm.set_tone_hz` 调整系统闹钟；振铃本身由固件的 `alarm` 模块负责，不会把可复用的旋律序列暴露给第三方 Lua。第三方应用若要连续播放 BGM，需要自己用 `sys.beep(freq, duration)` 配合 `sys.set_timer` / `on_timer` 逐音排程。固件对 `sys.beep` 支持约 200–8000 Hz 可变频率，因此可以按频率驱动的无源蜂鸣器 / PWM 音频路线编排 8-bit 单声道旋律；但逆向可见 `sys.beep` 会先设置音调、同步等待 `duration` 后再停声返回（不是后台播放），长音会阻塞 Lua 回调，连续旋律应使用短促音符并在定时器里扣除已阻塞时长。电子墨水 `gfx.flush` 同样会长时间占住 Lua 回调，游戏内每次移动刷新都可能拉出数百毫秒空档，因此不要把需要持续响起的 BGM 放进频繁刷新的游戏画面；魔塔只在首页播放 BGM，游戏场景只保留事件音效。波形、音量包络与多声道混音仍由固件硬件路径决定。

### 固件全局静音无法从 Lua 控制

这是逆向中最容易误判的一点：

- 固件内部有系统设置键 `mute`，播放声音前会检查一个全局静音状态。
- 系统的“声音”设置存在，但 Lua 的 `sys` 接口没有暴露 `mute` 或音量设置。
- `kv.set("mute", ...)` 只是应用自己的键值存储，不会修改固件系统设置。
- 应用内做一个“音效开关”只能拦截应用自己调用的 `sys.beep` / `sys.chime`；它挡不住固件系统触控音、`sys.tick()` 触发的系统点击音，也无法真正控制系统全局静音。
- 2048 设置页的“应用提示音”只控制本应用的胜负提示音，界面和文档都明确标注了这一点；触摸屏幕时固件自带的系统触控音仍可能发声，最终是否出声受固件全局“声音”设置影响。

因此：

- 若应用需要静音开关，必须在 UI 上明确写成“应用提示音”或“应用音效”，且只影响本应用主动发出的声音；不要在普通操作或重绘后自动调用 `sys.tick()`。
- 不要把 `alarm.set_ring` / `alarm.set_tone_hz` 当作系统静音；它们只调整闹钟铃声。
- `sys.chime()` 是系统提示音，也不提供单独的音量参数。

---

## 9. 文件、存储与网络

### `fs` 文件接口

1.0.4 及以上版本中相对路径位于当前应用的数据目录 `/sdcard/apps/data/<appId>/`。例如 `appId = "lf7817.2048"` 时，`fs.write("save.json", raw)` 写入 `/sdcard/apps/data/lf7817.2048/save.json`。

```lua
local raw = fs.read("save.json")
if raw then
    local ok, obj = pcall(json.decode, raw)
    if ok and type(obj) == "table" then
        -- 校验字段后再使用
    end
end

fs.write("save.json", json.encode({ best = 1024 }))
```

常用函数：

```lua
fs.read(path)
fs.write(path, data)
fs.exists(path)
fs.remove(path)
fs.list(path)
```

### 保存与恢复规则（项目强制）

所有需要持久化的应用都按同一套策略实现，禁止各写一套：

1. **版本化与稀疏数据**：`save.json` 顶层必须有整数 `version`；只保存恢复进度所需的小字段（当前位置、残局、最佳记录、设置、引导标记等），不保存帧缓冲、静态地图包或可推导数据。`records` 按关卡/系列稀疏保存，撤销栈等历史数据保持内存态并设上限。
2. **脏标记与节流**：移动、撤销等普通修改只调用 `mark_dirty()`，不逐次写盘；累计 20 次未保存改动，或距首次未保存改动超过 30 秒，在下一次操作时落盘。`mark_dirty()` 只在干净→脏转换时记录起点时间，并递增计数；只有成功写盘后才清空 `save_dirty`、`save_dirty_at` 和 `save_dirty_count`。
3. **关键节点立即写盘，且每个逻辑动作最多写一次**：过关、重开、选关/切系列、关闭首次引导帮助和显式检查点立即写入。切关前先把旧关残局同步进记录，再把旧状态与新选择合并成一次写入。`leave_app()` / `on_exit()` 仅在仍为脏状态时补写，避免退出时重复写盘；不要在 `on_init()`、`on_draw()`、`on_wake()` 中写盘。
4. **写入失败必须重试**：`fs.write` 在真机上可能抛错、返回 `false`，或返回 `nil, err`。三者都必须视为失败并保留脏状态，下一次操作或退出时重试。推荐结构：

```lua
local function mark_save_failed()
    save_dirty = true
    if save_dirty_at == nil then
        save_dirty_at = current_ms()
    end
end

local function save_now()
    sync_current_state()
    local encoded_ok, raw = pcall(json.encode, data)
    if not encoded_ok or type(raw) ~= "string" then
        mark_save_failed()
        return false
    end
    local called, result, err = pcall(fs.write, SAVE_FILE, raw)
    if not called or result == false or (result == nil and err ~= nil) then
        mark_save_failed()
        return false
    end
    save_dirty = false
    save_dirty_at = nil
    save_dirty_count = 0
    return true
end
```

5. **读取必须防御式校验**：先 `pcall(fs.read)`，忽略不存在或空文件；再 `pcall(json.decode)`，校验 `version`、表和字段类型。逐关残局必须用当前地图校验玩家、箱子位置、数量与重叠；非法残局只回退该关新局，不丢弃仍合法的完成记录/最佳步数。顶层 JSON 损坏或版本未知才回退默认进度。
6. **控制保存期内存峰值**：不要把全部记录深拷贝成新表再编码；内存中的记录保持规范化字段，写盘时用浅层字符串键映射复用记录表。满进度（如 360 关）的 JSON 大小、编码峰值和真机 384 KiB Lua 堆必须纳入验证。

### 应用级键值存储 `kv`

内置 KOReader 使用 `kv` 保存服务器和账号等小配置：

```lua
local server = kv.get("server", "https://sync.koreader.rocks")
kv.set("server", server)
```

`kv` 只适合应用自己的小配置；它不是系统设置接口，不要用它控制固件声音、旋转或系统状态。

### 常用模块一览

| 模块 | 已确认的接口 | 用途 |
| --- | --- | --- |
| `json` | `encode(table)`、`decode(string)` | 存档和网络 JSON |
| `fs` | `read`、`write`、`exists`、`remove`、`list` | 应用数据目录文件 |
| `kv` | `get`、`set`、`delete`、`keys`、`clear` | 应用级键值存储 |
| `crypto` | `md5`、`sha256`、`base64_encode/decode`、`url_encode/decode` | 校验、编码 |
| `alarm` | `list/add/update/remove/next`、`ring/set_ring`、`tone_hz/set_tone_hz` | 闹钟与铃声，内置闹钟应用使用 |
| `ui` | `input(options)` | 弹出输入框，结果在 `on_input(ok, text)` |
| `net` | `request`、`get`、`download`、`cancel`、`busy`、`active`、`status`、`wifi_ensure`、`open_wifi` | 异步 HTTP(S) 请求与网络状态，结果在 `on_net` |
| `library` | `count/current/get/list`、`hash`、`find_by_file`、`import_book` | 书架数据，KOReader 同步示例使用 |
| `reader` | `get_progress`、`set_progress`、`open`、`bookmarks` | 阅读进度与打开书籍 |
| `lock` | `status`、`set_image`、`capture`、`set_overlay`、`clear` | 锁屏功能，像素画板用到 `lock.capture` |
| `quotes` | `count`、`list`、`delete`、`open` | 1.0.4+ 书摘列表、删除和打开原书 |

写普通小游戏通常只需要 `gfx`、`sys`、`fs`、`json`、`math`、`table`、`string`、`utf8`。不要把标准 `io`、`os` 或 C 扩展当作可用能力。

### 内置像素画板如何设置锁屏壁纸

像素画板按钮实际调用的是 `lock.capture`，不是 `lock.set_image`。逆向得到的完整步骤是：

```lua
local W, H = gfx.size()
local landscape = W > H
local keys_visible = sys.keys_visible and sys.keys_visible()
local frame_w = (landscape and keys_visible) and (W + 34) or W
local frame_h = (not landscape and keys_visible) and (H + 34) or H

-- 先把整张锁屏海报绘制到帧缓冲；不是只画应用当前可见区域
draw_lock_poster(frame_w, frame_h)

local ok, err = lock.capture({
    activate = true,
    clear_overlay = true,
})
```

- 像素画板在按钮回调中只设置 `pending_lock = true` 并整页刷新；真正执行时在 `on_draw()` 中先完成全屏绘制，再调用 `lock.capture`，保证捕获的是目标画面而不是旧的帧缓冲。
- `activate = true` 让捕获后的画面立即成为锁屏显示，`clear_overlay = true` 清掉应用覆盖层。内置应用成功后提示“已设为锁屏”，`err == "no_sd"` 时提示插入存储卡，其他错误提示“设置失败”。
- 固件字符串中存在 `/sdcard/.lumi/lock_%08lx.raw` 与对应的 `.ga` 文件路径，说明该路径会生成设备锁屏缓存；应用不需要自行拼这些内部文件名。
- 如果软键栏可见，`gfx.size()` 比完整面板少 34px；内置实现按方向把宽或高补回 34px 后再绘制海报，因此锁屏图覆盖完整面板。
- 这是“锁屏 / 锁屏壁纸”路径，不是把图片写入 `/sdcard/wallpapers/` 的文件浏览器壁纸列表。像素画板设置成功后没有调用休眠接口；`sys.keep_awake` / `sys.doze` 的休眠语义与组合仍需在目标固件上单独实机验证，不能从这段代码推断 `lock.capture` 会自动关机或睡眠。

### 输入框示例

```lua
ui.input({
    title = "玩家名",
    value = "",
    placeholder = "输入名字",
    max_len = 32,
})

function on_input(ok, text)
    if ok then
        player_name = text
    end
end
```

真机 1.0.4 / 1.0.5 的 `ui.input` 软键盘是固定 QWERTY / ASCII 布局，只接收 `title`、`value`、`placeholder`、`max_len`、`password`，没有中文输入法、拼音候选或字符集开关。浏览器模拟器使用 HTML 输入框，能输入中文，但这不能代表真机行为。确实需要中文内容时，应在应用内提供点选预设或自建候选，不要依赖系统输入框的自由中文输入。

### Wi-Fi 与网络请求

#### Wi-Fi 连接模型

设备 Wi-Fi 由固件系统设置管理。Lua 应用不能扫描网络、传入 SSID/密码，也不能直接切换已保存的网络；要配网或切换网络，需要进入系统 Wi-Fi 页面。

可用的 Wi-Fi 接口：

| 接口 | 行为 |
| --- | --- |
| `sys.wifi_status()` | 返回 `connected (boolean), ssid (string), radio_on (boolean，Wi-Fi 已启动)`，直接读取固件 Wi-Fi 状态 |
| `sys.wifi_ensure()` | 请求固件异步启动/确保 Wi-Fi；无返回值，也不会等待连接完成 |
| `sys.open_wifi()` | 请求打开系统 Wi-Fi 页面；会离开当前应用界面，调用前应先保存状态 |
| `net.wifi_ensure()` / `net.open_wifi()` | 与对应的 `sys` 接口相同 |
| `net.status()` | 无参时返回状态表：`wifi_on`、`connected`、`ssid`、`level`（信号档位 0–3，以 `connected` 为准）、`active`（当前请求数）、`max_slots`（4） |
| `net.status(req_id)` | 查询单个请求，返回 `"pending"`、`"done"` 或 `nil`（不存在/已回收） |

`on_wifi(connected, ssid)` 会在固件判断 Wi-Fi 可用时尝试回调，但内置应用都没有依赖它。需要稳定重试时，建议同时用 `sys.set_timer(ms)` 轮询 `sys.wifi_status()` 作为兜底。

#### `net.request` 的连接行为（重点）

`net.request(...)`（以及 `net.get` / `net.download`）在提交请求前会**自动调用一次固件的 `wifi_ensure` 钩子**，然后立刻检查当前是否已连接：

- 已连接：请求进入队列（最多 4 个并发），返回整数请求 ID；结果稍后通过 `on_net(req_id, ok, status, payload)` 返回。
- 尚未连接：**立即**返回 `nil, "no_wifi"`。请求不会进入队列，也不会触发 `on_net`；应用需要等 Wi-Fi 连上后再次调用。

因此，调用一次 `net.request` 不会阻塞等待 Wi-Fi 就绪，也不会自动重试。内置 KOReader 的同步就是这种最小用法：它没有显式调用 `sys.wifi_ensure()` / `sys.open_wifi()`，只在 `net.request` 返回 `nil, "no_wifi"` 时提示“正在连接 Wi-Fi”并结束本次操作，等用户再次点击同步。

更友好的第三方应用可以这样处理：

1. 收到 `"no_wifi"` 后显示“正在连接 Wi-Fi”，不要当作最终失败。
2. 用 `sys.set_timer()` 周期性检查 `sys.wifi_status()`；也可同时提供 `on_wifi(connected, ssid)` 立即重试，但保留定时器兜底。
3. Wi-Fi 可用后重发请求；若用户需要换网或首次配网，提供“打开 Wi-Fi 设置”按钮，保存当前状态后调用 `sys.open_wifi()`。

#### `net.request(options)`

```lua
local id, err = net.request({
    url = "https://example.com/api/progress",
    method = "GET",
    headers = {
        ["Accept"] = "application/json",
        ["X-Client"] = "my-lumi-app",
    },
    timeout_ms = 10000,
})
```

`net.request` 立即返回 `req_id`，或返回 `nil, err`。只有拿到 `req_id` 的请求才会触发 `on_net`。请求参数：

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `url` | string | 必填；支持 `http://` 和 `https://`，最长 1023 字节 |
| `method` | string | 可选，默认 `"GET"`；支持 `GET`、`POST`、`PUT`、`PATCH`、`DELETE`、`HEAD` |
| `headers` | table | 可选；字符串键值，不能含 CR/LF；最多 12 组，Header 名最长 63 字节，值总容量约 6 KiB |
| `body` | string | 可选，请求体，最长 65536 字节（64 KiB） |
| `save_to` | string | 可选；下载保存到应用数据目录的相对路径，最长 96 字节，不能以 `/` 或 `\` 开头、不能含 `\` 或 `..`；成功时 `on_net` 的 `payload` 是保存路径 |
| `timeout_ms` | number | 可选，默认 15000，固件限制在 1000–60000ms |
| `max_bytes` | number | 可选，接收数据字节上限，固件上限 262144 字节（256 KiB） |
| `insecure` | boolean | 可选，默认 `false`；为 `true` 时跳过 TLS 证书校验，仅用于调试或自签名服务 |
| `follow_redirects` | boolean | 可选，是否自动跟随 3xx 重定向 |
| `max_redirects` | number | 可选，最大 8 次 |
| `ua` | string | 可选，User-Agent，最长 63 字节；未设置时为 `Lumi-Lua/1.0` |

补充约束与返回值：

- 同时最多 4 个在途请求；槽位已满时返回 `nil, "busy"`。
- 常见立即错误还包括 `"bad_url"`、`"url_too_long"`、`"bad_method"`、`"bad_path"`、`"body_too_large"`、`"no_wifi"`、`"oom"`、`"task_fail"`。
- `sys.caps()` 可判断能力：`net_request = true`、`net_headers = true`、`net_concurrent = 4`。

便捷接口：

```lua
net.get(url, options)                 -- GET；等效于 net.request({ url = url, method = "GET", ... })
net.download(url, "file.bin", options) -- GET 并保存到应用数据目录
net.busy()                            -- 是否有在途请求
net.active()                          -- 当前在途请求数量
net.status()                          -- Wi-Fi/网络状态表
net.status(req_id)                    -- "pending" / "done" / nil
net.cancel(req_id)                    -- 取消指定请求；不传参数时取消全部
```

#### `on_net` 结果处理

```lua
function on_net(req_id, ok, status, payload)
    -- 只用 req_id 匹配自己发起的请求
end
```

- `req_id`：`net.request` 返回的请求 ID。
- `ok`：请求链路是否成功完成；不要只凭它判断业务结果。
- `status`：HTTP 状态码；连接失败、超时或取消时为 `0`。
- `payload`：成功时为响应体字符串（`save_to` / `net.download` 时为保存路径）；失败时可能是错误文本或空字符串。

处理建议：

- 用 `pending[req_id]` 记录请求类型；收到回调后先取出并删除，忽略未知或已过期的 ID。
- 先检查 `status == 0`（传输失败），再检查 401/403 等 HTTP 状态，最后处理 2xx 业务数据。
- JSON 响应必须用 `pcall(json.decode, payload)` 并校验字段类型；不要直接相信服务端数据。
- 应用退出或切换状态时可调用 `net.cancel(req_id)`，且回调里要再次确认当前页面/状态，避免旧响应覆盖新状态。
- 不要在 `on_net` 中死等或做重活；需要长时间处理时先刷新状态，把工作拆到后续回调或定时器中完成（不要把 `sys.tick()` 当 yield，它会触发系统点击音）。

#### 浏览器模拟器联网

浏览器模拟器默认开启“模拟 Wi‑Fi”，`net` 请求由宿主页面通过浏览器 `fetch` 发出，`sys.wifi_status()`、`net.status()` 和 `on_wifi(connected, ssid)` 会随开关同步变化；关闭开关即进入离线模拟，`net.request` 立即返回 `nil, "no_wifi"`。浏览器请求受目标站点 CORS、混合内容与浏览器网络策略限制，不能设置 `User-Agent`、`Cookie` 等受限请求头，也不会完整复现设备的 TLS 校验与重定向限制；独立 `tools/simulator_runtime.lua` 保持离线模拟。

#### 最小 Wi-Fi 重试示例

```lua
local pending = {}
local waiting_wifi = false
local poll_timer = 0

local function request_data()
    if waiting_wifi then return end
    local id, err = net.request({
        url = "https://example.com/api/data",
        method = "GET",
        headers = { ["Accept"] = "application/json" },
        timeout_ms = 10000,
    })
    if not id then
        if err == "no_wifi" then
            waiting_wifi = true
            poll_timer = 1000
            sys.set_timer(poll_timer)
            sys.toast("正在连接 Wi-Fi")
        elseif err == "busy" then
            sys.toast("网络正忙，请稍后重试")
        else
            sys.toast("请求失败")
        end
        return
    end
    pending[id] = "data"
end

local function retry_when_ready()
    if not waiting_wifi then return end
    local connected = sys.wifi_status()
    if not connected then return end
    waiting_wifi = false
    if poll_timer ~= 0 then
        poll_timer = 0
        sys.set_timer(0)
    end
    request_data()
end

function on_timer()
    retry_when_ready()
end

function on_wifi(connected, ssid)
    if connected then retry_when_ready() end
end

function on_net(req_id, ok, status, payload)
    local op = pending[req_id]
    pending[req_id] = nil
    if op ~= "data" then return end
    if status == 0 then
        sys.toast("网络连接失败")
        return
    end
    if status == 401 or status == 403 then
        sys.toast("认证失败")
        return
    end
    if status < 200 or status >= 300 then
        sys.toast("请求失败 (" .. tostring(status) .. ")")
        return
    end
    local decoded, data = pcall(json.decode, payload or "")
    if not decoded or type(data) ~= "table" then
        sys.toast("响应格式错误")
        return
    end
    -- 使用 data
end
```

注意：`sys.set_timer` 是应用级周期定时器；如果应用已有其他定时任务，应在同一个 `on_timer()` 中统一调度，不要互相覆盖。

#### 内置 KOReader 同步实现参考

内置 KOReader 应用（解包后的 `builtin_07.lua`）展示了完整的异步 HTTP(S) 同步流程，可直接借鉴其请求与错误处理方式：

1. **配置存储**：用 `kv` 保存 `server`、`user`、`pass_md5` 和 `last_note`。账号和服务器通过 `ui.input(...)` 输入；密码框使用 `password = true`，只把 `crypto.md5(password)` 写入 `pass_md5`，不在 `kv` 中保存明文密码。
2. **认证 Header**：

   ```lua
   {
       ["x-auth-user"] = cfg.user,
       ["x-auth-key"] = cfg.pass_md5,
       ["Accept"] = "application/vnd.koreader.v1+json",
       ["Content-Type"] = "application/json",
   }
   ```

3. **拉取远端进度**：用 `library.hash(book_id, "koreader")` 取 KOReader 文档哈希，再调用

   ```lua
   net.request({
       url = server .. "/syncs/progress/" .. crypto.url_encode(book_hash),
       method = "GET",
       headers = auth_headers(),
   })
   ```

4. **决定拉取还是推送**：`on_net` 收到 200 且服务端 `percentage` 大于本地进度 `0.005` 以上时，调用 `reader.set_progress(book_id, { percentage = data.percentage })`；否则把本地进度推送到远端。
5. **推送本地进度**：`PUT /syncs/progress`，请求体包含：

   ```lua
   {
       document = book_hash,
       progress = string.format("lumi:ch=%d:off=%d", prog.chapter or 0, prog.byte_off or 0),
       percentage = prog.percentage or 0,
       device = "Lumi-Read-Pico",
       device_id = crypto.md5("Lumi-Read-Pico:" .. cfg.user),
   }
   ```

6. **结果判断**：`status == 0` 当作网络失败；401/403 当作账号或密码错误；推送接受 200/201/202；200 的 GET 响应用 `json.decode` 并校验 `percentage` 类型后再写入阅读进度。
7. **Wi-Fi 处理**：源码没有调用 `sys.open_wifi()` 或 `sys.wifi_ensure()`；它依赖 `net.request` 内部先触发 Wi-Fi ensure，并在返回 `nil, "no_wifi"` 时显示“正在连接 Wi-Fi”。它不做自动重试，用户再次点同步才会重新发起请求。

> `crypto.md5` 在这里是 KOReader 协议的认证要求，不代表 MD5 适合作为通用密码存储方案。接入其他服务时应遵循该服务的认证方式。

---

## 10. 最小骨架与常用做法

下面是一个包含布局、点击检测和局部刷新的最小结构。示例直接使用真机像素值，不包含设计画布或缩放层，布局只通过 `gfx.size()` 适配软键栏变化：

```lua
local G = gfx.G
local W, H = 0, 0
local ui = {}
local hits = {}
local press_id = nil
local count = 0

local function add_hit(id, x, y, w, h)
    hits[#hits + 1] = { id = id, x = x, y = y, w = w, h = h }
end

local function hit_at(x, y)
    for i = #hits, 1, -1 do
        local h = hits[i]
        if x >= h.x and x <= h.x + h.w
            and y >= h.y and y <= h.y + h.h then
            return h.id
        end
    end
end

local function layout()
    W, H = gfx.size()
    hits = {}
    ui.back = { x = 20, y = 18, w = 60, h = 56 }
    ui.bump = { x = 80, y = H - 170, w = W - 160, h = 76 }
    add_hit("back", ui.back.x, ui.back.y, ui.back.w, ui.back.h)
    add_hit("bump", ui.bump.x, ui.bump.y, ui.bump.w, ui.bump.h)
end

local function draw_all()
    layout()
    gfx.clear(G.PAPER)
    gfx.rrect(ui.back.x, ui.back.y, ui.back.w, ui.back.h, 28, G.SURFACE)
    gfx.icon("back", ui.back.x + 16, ui.back.y + 14, 28, 2.4, G.INK)
    gfx.text(96, 26, "示例", 34, true, G.INK, 0)
    gfx.text(W / 2, H / 2 - 60, tostring(count), 96, true, G.INK, 1)
    gfx.rrect(ui.bump.x, ui.bump.y, ui.bump.w, ui.bump.h, 24, G.INK)
    gfx.text(ui.bump.x + ui.bump.w / 2, ui.bump.y + 20,
             "点一下", 28, true, G.PAPER, 1)
end

local function activate(id)
    if id == "back" then
        sys.exit()
    elseif id == "bump" then
        count = count + 1
        draw_all()
        -- 只刷新数字所在的小区域；实际项目中可再缩窄到数字盒
        gfx.flush("fast", W / 2 - 120, H / 2 - 70, 240, 130)
    end
end

function on_init()
    layout()
    sys.keys(nil, "退出")
end

function on_draw()
    draw_all()
end

function on_touch(ev, x, y)
    layout()
    if ev == "down" then
        press_id = hit_at(x, y)
    elseif ev == "up" then
        local pressed = press_id
        press_id = nil
        if pressed and hit_at(x, y) == pressed then
            activate(pressed)
        end
    end
end

function on_key(key)
    if key == 2 then
        sys.exit()
    end
end
```

### 常用结构顺序

1. `on_init`：读取存档、初始化状态、`layout()`、设置软键。
2. `on_draw`：调用 `layout()`（或使用缓存布局）并重画完整帧缓冲；不在这里重复 flush。
3. 点击/手势/按键：修改状态 -> 重画 -> 刷新受影响区域。
4. `on_wake`：重画并整页刷新。
5. `on_exit`：保存状态、关闭 `drag_mode`、停止提示音。

---

## 11. 应用案例

### 2048

`apps/2048/` 是当前功能最完整的参考应用。文件：

```text
apps/2048/manifest.json
apps/2048/payload/main.lua
apps/2048/payload/i18n.json
apps/2048/payload/icons/read_0.png
```

界面预览见 [`docs/design/2048/`](design/2048/README.md)。

#### 当前设计与交互

1. **页面结构**：首页、游戏页，以及最高记录、玩法说明、设置三个二级页；新局和棋盘尺寸切换使用确认弹窗。
2. **滑动优先**：移除常驻方向键，游戏页的棋盘和空白区域都可滑动；同时接入系统手势与 `on_touch` 回退，并做 120ms 去重。
3. **多尺寸与独立记录**：支持 3×3、4×4、5×5；最高分、最大方块、总局数和达成 2048 次数按尺寸分别保存。
4. **本局计时**：进入游戏后开始累计，回到首页、进入设置或出现胜利/结束提示时暂停；返回棋盘后继续。界面每 10 秒局部刷新一次，移动、撤销和结算时同步更新。
5. **设置与确认**：可切换棋盘尺寸、开关新局确认、自动保存与应用提示音，并设置清残影全刷间隔（10 / 20 / 30 / 60 步，默认 30 步）或点击“立即全刷一次”；已有进度时切换尺寸会先确认。从游戏内进入设置时，确认后会直接开始新局；从首页进入设置时，只结束当前棋局并更新棋盘尺寸，停留在设置页，返回首页后再由“开始游戏”进入新局。
6. **撤销与结束处理**：每局最多撤销 20 步，并恢复当时的得分、用时与合并状态；无路可走时仍可从提示层撤销一步。
7. **视觉层级**：采用轻量纸面风格：不再使用粗描边与硬阴影，统一用柔和灰阶色块、22–24px 大圆角与留白分层。首页为大号 2048 标题、2×2 方块主视觉、两列数据条、实心主按钮与单块浅灰菜单面板；游戏页为圆角浅灰数据条、无边框棋盘与撤销 / 新局按钮，去掉底部提示和全刷计数。棋盘底槽使用 158 灰阶建立托盘层次，空槽为 208 + 中心点；数字瓦片按 2(255) / 4(229) / 8(190) / 16(164) / 32(134) 配深色数字，64(104) / 128(74) / 256(42) / 512(13) 改用纸色数字，1024/2048 为纯黑底 + 纸色内环。
8. **电子墨水刷新**：普通移动只刷新变化格子的包围矩形和统计区域，定时器只刷新用时区域；有效移动 / 撤销累计达到设置的清残影间隔时执行 `gfx.flush("full")` 并清零计数（默认 30 步，可选 10 / 20 / 30 / 60 步）。设置页显示当前累计并支持“立即全刷一次”；新局、继续游戏和 `on_wake()` 也执行全刷；弹窗、结算层和页面切换仍用 `page` 刷新。
9. **应用提示音**：达成 2048 调用 `sys.beep(1800, 80)`，结束调用 `sys.beep(2200, 100)`；设置开关只拦截本应用的胜负提示音，不声称控制系统全局声音。普通按钮、滑动、撤销、页面重绘以及每 10 秒的计时刷新都不自动调用 `sys.tick()`，避免与固件系统点击音叠加。
10. **存档兼容与低写入策略**：`save.json` 保存 `settings`、`records` 和 `game` 三部分；旧版 `{grid, score, best, won, won_ack}` 存档会自动迁移为 4×4 记录与当前局面。普通移动与撤销只标记待保存，累计 20 次改动或距首次未保存改动超过 30 秒后落盘（游戏内 10 秒计时回调也会检查）；新局、达成 2048 / 结束、返回首页、进入设置或二级页、切换棋盘尺寸或设置与退出立即写入。`fs.write` 失败时保留待保存状态以便下次重试，退出时避免 `leave_app` 与 `on_exit` 重复写入。
11. **真实分辨率适配**：全部页面、字号、圆角、间距、刷新区域和触控区直接使用 684×1216 / 1216×684 真机像素值，每次 `layout()` 从 `gfx.size()` 读取当前可视尺寸；软键可见的 684×1182 / 1182×684 下由真实宽高自动收紧棋盘与分栏，不引入设计画布或缩放系数。
12. **软键统一返回语义**：物理左侧按键始终是返回 / 退出侧：首页左键退出应用、右键开始 / 继续；游戏页左键返回首页、右键执行撤销 / 继续 / 新局；二级页左键返回上一页、右键回到首页菜单；弹窗左键取消、右键确定。横屏时自动交换 `0`/`2` 对应关系以保持物理左侧为返回 / 退出、物理右侧为主要操作。

#### 最终功能

- 3×3 / 4×4 / 5×5 三种棋盘，横竖屏自动重新布局
- 首页继续/开始、新局、最高记录、玩法说明、设置入口
- 无屏幕方向键的滑动操作（系统回调 + `on_touch` 回退 + 120ms 去重）
- 软键返回统一在物理左侧：首页左键退出、右键开始 / 继续，游戏左键回首页，二级页左键返回上一页，弹窗左键取消
- 本局用时，菜单/设置/覆盖层暂停，恢复后继续
- 新局确认、尺寸切换确认、撤销（最多 20 步，结束后可撤销）
- 自动保存、关闭自动保存、旧版存档迁移
- 应用提示音开关（仅控制胜负提示音）
- 达成 2048 后可继续挑战；无解时显示结束提示并可再来一局
- 按尺寸独立的最高分、最大方块、局数、达成次数记录
- 自定义图标、局部刷新、可配置清残影间隔与立即全刷

#### 验证方式

开发过程中使用模拟的 `gfx / sys / fs / json` 环境和浏览器模拟器做回归，覆盖：

- 3×3、4×4、5×5 的四个方向合并、单次合并限制、无效移动
- 分数、最高分、最大方块、局数与达成次数统计
- 本局计时的启动、暂停、恢复、撤销回退与胜利/结束冻结
- 撤销、首次移动计数回滚、旧版存档迁移、自动保存开关
- 设置页尺寸切换（首页入口只更新尺寸、游戏内入口直接开始新局）、取消/确认弹窗、各开关持久化与二级页导航
- 系统 `on_swipe` / `on_vswipe` 与 `on_touch` 回退、120ms 去重
- 胜利提示、继续挑战、结束提示、再来一局、有效移动 / 撤销累计触发的 `"full"` 清残影、默认 30 步与 10 / 20 / 30 / 60 步切换、立即全刷按钮
- 设置页清残影计数显示、`settings.full_refresh_steps` 存档与旧存档默认回退 30 步、游戏页不显示全刷计数与底部提示块
- 存档写入节流：普通移动/撤销不逐次写盘，30 秒或 20 次改动后落盘，关键节点与退出立即写入且不重复
- `684×1182` / `1182×684`（软键可见）与 `684×1216` / `1216×684`（软键隐藏）下的真机像素布局绘制边界、刷新区域和点击区
- 横竖屏 `on_key(0/2)` 与 `sys.keys()` 文案映射：物理左侧始终为返回，游戏/二级页/弹窗分支一致
- `texluac -p` 语法检查、`manifest.json`/`i18n.json` 校验，以及 `tools/build_dap.py` 的 DAP 结构检查

### 停车码

`apps/parking/` 把“扫码联系车主”拆成设备端二维码与静态拨号页两部分：

```text
https://lf7817.github.io/lumi_apps/parking/?d=BhOAAAAAH___CeW8oOWFiOeUnwgGQTEyMzQ1
```

1. **二维码内容**：二维码保存 HTTPS 网页地址，不保存 `tel:`。`d` 是紧凑 Base64URL 数据：1 字节标志（是否带 `+`、称呼、车牌）+ 8 字节 BCD 电话（最多 15 位，余下半字节填 `0xF`）+ 可选称呼长度 / UTF-8 字节（最多 24 字节）+ 可选车牌省份索引（0–30）/ 后缀长度 / ASCII 后缀（5–7 位）。同时填满 15 位国际电话、8 个汉字称呼和 7 位新能源车牌后缀时，完整 URL 为 104 字节，仍低于 Version 6 / M 级的 106 字节容量。页面也继续兼容旧的 `?v=1&p=…&n=…` 链接。
2. **设备端二维码**：应用内置固定 Version 6、M 级纠错的字节模式生成器（4 个数据块，每块 27 数据码字 + 16 纠错码字），不调用真机 `gfx.qr`，所以浏览器模拟器里也能显示。二维码以 10px 模块、4 模块静区绘制，并自动在 8 个掩码中按惩罚分选优；`tools/check_parking.py` 会从模拟器最终画面的 `fill` 指令重建 41×41 矩阵，独立校验定位图形、格式信息、RS 校验子并反解出 URL。
3. **停车牌、图标与设置字段**：图标改为大字 `P` 与正面车形，强调“停车”而非二维码。停车牌采用黑白停车告示牌视觉：竖屏为黑底 `P / 临时停靠` 标题栏、两行大标题、500px 二维码框、底部三栏票据（车牌 / 称呼 / 电话）和说明；横屏为左侧黑底“扫码 / 联系 / 挪车”海报栏、右侧二维码与车牌、称呼、电话。电话在车外画面中脱敏，扫码后的网页显示完整号码。设置页拆成三个字段：电话必填，车牌号与称呼都选填。车牌选择页提供 31 个省级简称（京、沪、粤等），点省份后再用系统 ASCII 输入框输入 5–7 位、以字母开头的字母数字后缀，并支持清除车牌；称呼选择页提供 42 个常见姓氏、先生 / 女士切换、不显示与拼音 / 英文 / 数字自定义入口（如 `zhang` 转为“张先生”）。设置页、车牌页、称呼页和停车牌都调用 `sys.keys_visible(false)` 使用完整面板，退出时只恢复应用进入前原本可见的系统软键状态。
4. **常亮、控制层与壁纸**：`on_init()` / `on_wake()` 调用 `sys.keep_awake(true)` 与 `sys.doze(false)`，`on_exit()` 恢复；与内置翻页桌钟一样不主动把屏幕送入会关闭触摸的休眠。待机只显示海报，不画“修改信息 / 设为壁纸”等常驻按钮；轻触屏幕或待机时按物理右键显示悬浮控制层（退出 / 修改信息 / 设为壁纸 / 清除残影），`sys.set_timer(1000)` 配合 `sys.millis()` 在 15 秒后自动收起；首次进入或从设置返回时展示 5 秒。控制层打开后物理左键收起、右键设为壁纸。壁纸采用两阶段捕获：选择“设为壁纸”后先关闭控制层并 `gfx.flush("full")` 刷掉工具栏，用 1.2 秒定时器等待屏幕稳定；捕获前不弹 Toast，避免系统提示叠层被一起写入锁屏。定时器触发后再画无控制项的完整海报并调用 `lock.capture({ activate = true, clear_overlay = true })`，成功后才提示“已设为锁屏壁纸”并恢复纯待机海报。等待期间忽略触摸与按键，避免工具条重新出现被捕获；若软键仍可见则补回 34px 系统栏。
5. **网页拨号**：配套页面位于 `web/src/features/parking/`，是统一 React SPA 的 `/parking` 路由。`codec/parking-contact.ts` 优先解析 `d` 紧凑载荷，也兼容旧的 `p` / `n` / `v` 参数；校验电话、UTF-8 称呼、省份索引与车牌后缀后返回类型化的 `ParkingContact`，React 页面据此设置唯一主按钮的 `href="tel:" + phone`。拨号动作完全由原生 `<a>` 标签触发，不使用自定义协议或 iframe。页面显示格式化号码、车牌（如“沪A·12345”）与称呼，并提供复制备用、微信内置浏览器提示和参数错误页；所有输入都经 React 文本节点渲染，不使用 HTML 注入。
6. **布局与存档**：海报与控制层都从 `gfx.size()` 取尺寸并直接写 `684×1216 / 1216×684` 真机像素；竖屏按当前高度在 1182 / 1216 两档调整标题栏、二维码和票据的纵向位置，横屏按当前宽度收紧左侧黑栏和信息栏。所有 `gfx` 参数经统一取整层，测试同时覆盖 `684×1182 / 1182×684` 与软键隐藏的 `684×1216 / 1216×684`。`config.json` 使用版本 2 保存 `{ version, phone, label, plate }`，版本 1 存档会迁移为无车牌；字段输入按显式检查点立即写入，写入失败保留脏标记并在 `on_exit()` 重试一次，干净退出不重复写盘，损坏 JSON、未知版本与非法号码都回退首次设置页，非法车牌只丢弃车牌字段。

发布和本地验证命令：

```bash
python3 tools/check_parking.py
cd web && bun run test tests/parking && bun run build
```

`/parking/` 与根入口、`/simulator/`、`downloads/<appId>.dap` 同属一个 GitHub Pages SPA 构建。站点为已知路径生成静态文档壳，`/parking/` 直接访问返回同一应用入口；路由级懒加载保证停车页不请求模拟器的 worker、WASM 或 Lua 应用数据。fork 到其他域名或路径时，要同步修改 `apps/parking/payload/main.lua` 的 `PAGE_BASE`、重新生成 DAP，并调整 `web/vite.config.ts` 的构建基路径。

### 推箱子（Boxoban 12 卷 360 关）

`apps/boxoban/` 使用 Google DeepMind `boxoban-levels`（Apache-2.0）的 10×10 四箱地图，采用 12 卷 × 30 关的卷册式流程和纯手势操作；应用显示名为「推箱子 / Sokoban」，应用 ID、DAP 文件名与存档目录仍为 `boxoban`。文件：

```text
apps/boxoban/manifest.json
apps/boxoban/payload/main.lua
apps/boxoban/payload/i18n.json
apps/boxoban/payload/icons/read_0.png
apps/boxoban/payload/boxoban-LICENSE.txt
apps/boxoban/payload/boxoban-NOTICE.txt
```

完整界面布局与产品规格见 [`superpowers/specs/2026-12-24-boxoban-app-design.md`](superpowers/specs/2026-12-24-boxoban-app-design.md)。

#### 当前设计与交互

1. **Boxoban 数据与筛选**：从 `unfiltered/test/000.txt`、`medium/valid/000.txt` 与 `hard` 数据中用离线求解器筛出可解关卡，按“墙 + 目标”静态形状去重，再按 `推动×4 + 步数×0.8 + ln(搜索状态+1)×4` 评分。前 11 卷取可解池 10%–90% 分位的 11 段，第 12 卷取 `hard` 中最难的 30 关；每卷 30 关，全部保留原版 10×10 格、4 箱、4 目标和 1 名玩家。360 关在仓库内用 16,284 字符 RLE 串保存，打开关卡时按需解码出该关 100 字符地图并缓存最近一关；启动期不展开完整的 36,000 字符地图包，避免 384 KiB Lua 堆的启动峰值。参考步数以 1,440 位十进制数字（每关 4 位）保存，只在读取步数时切片解析。
2. **卷册与解锁**：卷册主页采用“货运档案”双栏布局：白色票据继续卡（大号完成数 + 12 段总进度 + 墨色继续按钮）、白 / 浅灰 / 中灰三张统计卡与 12 张卷卡（4×3）；横屏左栏下方另有当前卷明细卡（大卷号、分段进度、30 格矩阵与解锁提示）。首次启动或清档后显示玩法帮助，之后直接进入卷册页。第 1 卷默认解锁；卷内逐关解锁，完成当前卷 20 关解锁下一卷。首次达到 20 关时，过关层提示“第 XX 卷已解锁”，主按钮直接变成“第 XX 卷”并跳到新卷第一关；原卷剩余 10 关保持已解锁，作为补星和后期内容。全部 360 关完成后继续卡进入最近游玩的关卡重玩。
3. **选关与游戏界面**：选关页展示当前卷 30 关，区分未解锁（灰底 + 锁图标 + 弱化数字与 PAR）、当前 / 上次游玩（浅灰反白 + 墨色 NEXT 标签）、已完成（白色卡 + 完成勾 + 星级 + 最佳步数）；锁定关卡牌在锁图标之外显示该关 PAR 值，不再画斜线底纹或角标以免与文案重叠。横屏为浅灰卷册海报（大号卷号、墨色难度标签、标出当前关的 30 格矩阵、已完成 / 星章统计、“卷内目标”里程碑清单——解锁下一卷 0/20、本卷 30 关全通、集满 90 星章——与墨色继续按钮）加右侧 6×5 关卡牌；竖屏为加高的顶部进度卡（184px 高：13px 微标题、16px 高 / 4px 间距的 30 格矩阵、30px 完成数、14px 已完成 / 星章标签、12px 解锁提示与 150×58 继续按钮）+ 紧凑的 5 列 × 6 行关卡牌（每格约 117×126、行距 18，软键隐藏时 131 高），两处都有“继续挑战”按钮直接进入本卷下一关。游戏页棋盘固定 10×10，横屏为左侧棋盘加右侧关卡牌、三张统计卡、归位任务卡、当前卷明细卡、手势说明带与撤销 / 重开按钮；竖屏为顶部关卡牌与统计卡（12px 标签、32px 数值）、13px 棋盘说明、居中的 608px 棋盘、96px 高归位任务卡（48px 计数、30px 目标点、13px 提示）、60px 高手势说明带（17px 主文案、13px 副文案）和 60px 高撤销 / 重开按钮，棋盘上下留白按剩余空间居中收缩。帮助层、未解锁说明层与过关层均为居中卡片；过关层为浅灰票头 + 白色票据结算卡，显示 3 星、本次步数、参考步数、最佳步数、新纪录标记和下一步按钮。帮助 / 未解锁 / 过关层打开时调用 `sys.keys_visible(false)` 隐藏系统软键栏，让 `gfx.size()` 变成完整面板、灰底背景盖满整屏（不再在右侧或底部露出系统按键白条）；关闭弹层或点击过关层按钮后恢复系统软键栏（若启动前系统键已隐藏则保持隐藏），`leave_app()` / `on_exit()` 兜底恢复。帮助卡最大 680×560，标题 32px、规则正文 15–19px、序号圆 32px / 数字 14px、来源说明 13px。所有坐标、字号、圆角、间距和触控区直接按 684×1216 / 1216×684 真机像素编写，并由 `gfx.size()` 适配 `684×1182`、`1182×684`、`684×1216`、`1216×684`，不使用全局缩放系数。真机可读性优先：全应用最小字号为 11px（原 8–10px 的英文辅助字、锁定 / PAR 文案、图例、标签与页脚已放大），选关页再大一档：图例与关卡牌 PAR / 锁定文案 13px、NEXT 标签 12px、卷册海报难度标签与英文副标题 12px、统计标签 13px；横屏卷册主页三张统计卡改用“完成 / 星章 / 当前卷”短标签以容纳更大字号。
4. **纯手势移动与操作**：不提供屏幕方向键。游戏页在棋盘外的空白处记录 `down` / `up`，按位移方向移动一格，阈值为 `max(24, 棋盘格尺寸 × 0.22)`；系统 `on_swipe` 按 `dir < 0` 向右、反之为左，`on_vswipe` 按 `dir < 0` 向上、反之为下，以符合实机反向回调。原始触摸与系统回调共享 120ms 去重窗口；屏幕按钮保留撤销、重开、选关与帮助。每关最多撤销 **3 次**，按钮与软键实时显示剩余次数，撤销一次后计数减一，用尽后按钮禁用；重开本关恢复 3 次。撤销历史只保留最近 3 个 7 项紧凑数组快照，离开游戏页立即清空。软键在卷册页为退出 / 继续，选关页为卷册 / 继续，游戏页为选关 / 撤销 N，过关后右键变为下一关 / 下一卷 / 完成。
5. **星级、残局与存档**：每关保存完成状态、最佳步数、最佳推动数、最高星数和未完成残局。3 星要求步数不超过参考步数，2 星允许 `参考步数 + max(6, ceil(参考步数 × 25%))`，过关至少 1 星；撤销过关不会抹掉已完成和最佳记录。`save.json` 版本 2 保存 `last_level`、`seen_help`、按关压缩的 `records` 整数数组，以及只包含未完成残局的 `states` 对象（含玩家、4 个箱子、步数、推动数和剩余撤销次数 `undo_remaining`）。360 关满进度记录只占约 8 KiB；读取时仍兼容版本 1 的稀疏对象格式，在内存中迁移并在下次保存时写为版本 2，旧残局没有 `undo_remaining` 时按 3 次处理。打开关卡时用墙体、玩家与 4 个箱子的合法性校验残局，损坏残局回退新局但保留记录，损坏 JSON 或未知版本回退默认进度。普通移动 / 撤销只标记待保存，累计 20 次改动或距首次未保存改动超过 30 秒后落盘；过关、选关、重开和关闭帮助立即写入，退出前只补写脏状态，避免 `leave_app` 与 `on_exit` 重复写盘。`fs.write` 返回 `false`、`nil + 错误信息` 或抛错都按失败处理，保留脏标记并在下次操作或退出时重试；保存前释放临时数组并回收垃圾，写盘后也释放编码字符串与临时表，降低满进度保存的内存峰值。
6. **视觉、刷新与资源**：界面采用“货运档案 / Cargo Ledger”灰阶视觉：以白色 / 浅灰票据卡为主，墨黑只用于主按钮、标签、锁定图标与棋子等小面积点缀（真机反馈大块黑色过重后，继续卡、卷册海报、当前卷卡、关卡牌、统计第三卡、过关层票头、棋盘外框与手势说明带均改为浅色 / 中灰）；纸白底、4–5px 墨线、硬阴影卡片、分段进度条与 30 格卷内矩阵；棋盘墙体为中灰钢板 + 墨线包边 + 墨色角标，箱子白身墨框斜撑、归位后反色，目标为双环，玩家为帽檐剪影；不使用渐变、彩色或动画。所有 `gfx` 绘制调用通过统一适配层把坐标、尺寸、半径和线宽取整，避免固件 `luaL_checkinteger` 拒绝布局计算产生的浮点值。普通移动重画后只发 `"fast"` 刷新变化的棋盘格包围矩形、统计卡，以及归位进度或撤销按钮发生变化时的对应区域；过关、切页、重开、帮助 / 未解锁弹层与唤醒用 `"page"`；每 60 次有效操作改用 `"full"` 清残影。过关调用 `sys.beep(1800, 120)`，撤销、重开、切关和退出调用 `sys.beep_stop()`。`main.lua` 约 142 KB，地图 RLE 与参考步数仍是纯文本常量，运行时只保留 1,440 字符参考串和最近一关的 100 字符地图；数据许可全文与 NOTICE 放在 `payload/` 中随 DAP 一起分发。当前界面设计稿与真机画板已同步更新在 `docs/design/boxoban/`。为控制真机单帧耗时（过重会触发固件 `script timeout` 或明显卡顿），卷册完成数 / 星章统计与继续目标按需缓存并在过关、读档时失效；整数适配层把 `floor(x + 0.5)` 内联到各 `gfx` 方法；分段进度条与 30 格卷内矩阵用纯色 `fill` 色块（不再逐格 `ring` 描边），零进度卡只画一条轨道，锁定卷卡 / 关卡牌以灰底 + 锁图标区分、不画底纹角标，弹层背景直接用灰底填充。启动首帧（含玩法帮助）约 25k 指令 / 247 次 `gfx` 调用，卷册页约 19k / 216，选关页约 27k / 297，均远低于旧版选关页（59k / 603）与旧版游戏页帧（66k / 793）。

#### 验证方式

- 校验 360 关按需解码结果与筛选数据逐字符一致、参考步数共 1,440 位且与 360 条参考解长度一致，每张地图均有 1 名玩家、4 箱、4 目标；确认启动时不展开整包地图，打开关卡只生成 100 字符地图。
- 用真实 `main.lua` 加 mock `gfx / sys / fs / json` 运行时逐关执行 360 条参考解法（共 17,563 步），断言步数、推动数、3 星、最佳记录、过关刷新和提示音；先按正常流程完成 11×20 + 30 = 250 关，验证每次 20 关解锁下一卷、过关主按钮跳到新卷，再补齐 11×10 = 110 个补星关，最终 360 关全部完成。
- 回归继续目标、卷内 / 卷间解锁、存档重载、中途残局恢复、重开、损坏残局回退、损坏 JSON 与未知版本清档；回归每关最多撤销 3 次、重开恢复次数、剩余次数随残局保存、旧版本 1 存档迁移到版本 2；回归 20 次改动 / 30 秒节流、撞墙不写盘不刷新、快速移动 `"fast"`、过关 `"page"`、每 60 次有效操作 `"full"`。
- 回归无方向键命中区、实机反向的 `on_swipe` / `on_vswipe`、原始触摸回退和 120ms 混合去重。
- 在 360 关满进度下测试存档峰值：完成记录压缩后约 8 KiB，保存临时表与编码结果在读写后释放；同时回归 `fs.write` 的 `false`、`nil + err` 与抛错重试，确认失败时不丢失脏状态。
- 在 `684×1182`、`1182×684`、`684×1216`、`1216×684` 四种视口检查卷册、选关、游戏、帮助、未解锁、过关、完成进度和带记录页面的全部绘制 / 刷新 / 触控矩形；同时按 UTF-8 字宽检查文字不越界且未被 `max_width` 截断，并补测 360 关全通（`360 / 360`、`1080 / 1080`）时统计数字仍能完整显示。
- 通过 `texluac -p apps/boxoban/payload/main.lua`、manifest / i18n UTF-8 与字节上限校验、PNG 图标检查和 `python3 tools/build_dap.py apps/boxoban -o /tmp/boxoban.dap` 的 ZIP 结构检查。

### 魔塔·经典（胖老鼠 V1.12 复刻）

`apps/magic-tower-classic/` 按胖老鼠《魔塔》V1.12 复刻关卡、数值、剧情和隐藏篇章。原版 Flash 内嵌 26 段声音（含进入楼层后的 BGM 与各类音效），本仓库不打包或复用这些音频资源。文件：

完整流程、商店速查与隐藏线步骤见 [魔塔·经典通关指南](magic-tower-classic-walkthrough.md)。

```text
apps/magic-tower-classic/manifest.json
apps/magic-tower-classic/payload/main.lua
apps/magic-tower-classic/payload/i18n.json
apps/magic-tower-classic/payload/icons/read_0.png
tools/magic-tower-classic/main.source.lua
tools/build_classic_magic_tower.py
tools/check_classic_magic_tower.py
tools/check_classic_magic_tower_runtime.lua
```

#### 设计与实现

1. **完整地图集**：从原版 ActionScript 导出 27 张 11×11 地图，对应序章、1–21 层主线、22 层三岔枢纽、23 层左/主/右区域和地下层。地图用 27 条固定 363 字符的三位数字串保存，只在进入楼层时解析为当前 121 格表；离层后重新压回字符串，避免长流程下同时保留 27 个 Lua 数组。
2. **原版数值**：初始等级 1、生命 1000、攻击 10、防御 10；33 种怪物生命/攻防/金币/经验、装备加成、宝石药水、钥匙盒与金块均按原版脚本还原。3/11 层金币商店、5/13 层经验老人、5/12 层钥匙交易，以及 15 层 500 经验圣光剑和 500 金币星光盾都保持原价。
3. **战斗公式与逐步演出**：预计损血为 `floor(怪物生命 / (勇者攻击 - 怪物防御)) * max(0, 怪物攻击 - 勇者防御)`；麻衣法师额外 +100、红衣法师额外 +300、白衣武士额外扣除当前生命 1/4、灵法师额外扣除当前生命 1/3。默认撞向可战胜怪物后建立独立战斗快照，显示怪物/勇者头像、双方实时生命与攻防和巨大 `VS`；周期定时器驱动的 `on_timer()` 让勇士普攻与怪物反击交替更新，在设置中可切换标准 / 快速节奏。每次勇士攻击按 `等级 / 200` 概率会心造成双倍伤害。真机串口日志确认：如果战斗刷新或周期定时器占满主循环，整场战斗都收不到 `on_touch`，必须等战斗结束才恢复；因此战斗快照先完成整屏刷新再启动定时器，`battle_ops.tick()` 每拍开头先 `sys.set_timer(0)` 停表，刷新后重新按标准 / 快速 `1200ms` / `1000ms` 调度，给墨水屏刷新后的输入回调留出窗口。非终局步进合并为一次限定在战斗内容矩形内的 `"fast"` 刷新（覆盖回合标题、双方卡牌数值/伤害徽标、阶段提示和战报区域）；此前改成 `"page"` 后真机跳过按钮再次收不到触摸，已确认必须保持 `"fast"`。触摸战斗区域时通过 `touch_paused` 暂时冻结步进而不取消定时器，抬起后恢复，异常丢失抬起事件时 1.2 秒后自动恢复。战斗面板底部提供 240×52 像素的“跳过战斗”按钮，实际命中区向四周外扩 28/12px；触摸按下时立即触发并停止定时器，在只收到抬起事件的真机触摸路径下也会兜底触发；战斗中物理右键具有相同语义：按同一公式快速推进剩余回合。无动作的另一物理键标签显示“—”，避免模拟器把 `nil` 可视化回退成“左键 / 右键”。设置开启“自动跳过战斗”后，撞怪不拉起战斗画面，直接以同一公式生成合并结算卡；首领剧情、清格移动和存档仍以确认后为准。怪物生命归零后的手动流程仍先显示宝箱和“战斗胜利”，确认后进入“得到金币数 X 经验值 Y！”战利品页，再次确认才提交生命、金币、经验、清格与移动；跳过或中途退出都不会绕过确认或提前写入战斗结果。
- 自动跳过结算：`auto_skip_result` 默认开启，自动跳过战斗后仍显示可确认的合并结算卡；关闭该设置时，战斗公式和首领剧情不变，但胜利后立即写回生命、金币、经验、清格与坐标，直接返回地图，只在提示区显示“击败…损血…金币…经验…”结果，不再拉起结算弹窗。
4. **动态强化**：击败 16 层首领后，红衣魔王、灵法师、灵武士、冥队长四类怪物各项数值按 `+floor(原值/3)` 强化；19 层首领后冥灵魔王再强化 1/2；21 层首领后上述四类怪物生命变为 1.5 倍、攻防翻倍，冥灵魔王再按 1/3 强化。强化结果不写入独立怪物表，而由进度标记在读取怪物时按顺序计算，存档只保存少量布尔标记。
5. **剧情与隐藏线**：新局先以全屏纸白底墨色字播放 `STORY.opening` 的 4 页开场故事（古老王国、怪物掳走公主、国王悬赏、勇士们登岛无归），背景使用 `G.PAPER` 以与系统软键区统一，不绘制对话框、头像、页码或屏幕按钮；文字采用 30px `G.INK`、每段首行缩进两字、行间距 14px、段间距 10px、居中定宽文本列（横屏 `min(880, W-200)`、竖屏 `W-120`），底部用 `G.MUTED` 显示“轻点继续 · 左键跳过”提示。轻点屏幕或右键翻页、左键调用 `skip_dialogue()` 跳过；4 页结束或跳过后直接关闭覆盖层进入序章 0 层，不设置 `intro_delay`、不启动 2000ms 计时器，也不自动调用仙子对话。新局把玩家放在第 10 行第 5 列（最下方中央格），仙子保持原图第 8 行第 5 列、玩家与仙子之间的第 9 行第 5 列留作面前一格；玩家先向上移动一步到第 9 行第 5 列，再向上滑一次撞到第 8 行第 5 列的仙子，此时由 `talk_npc(24, 0, ...)` 调用 `talk_fairy0()` 打开序章对话。对话完成回调清掉第 8 行仙子、把仙子移到第 8 行第 4 列并发放三把钥匙，再重置计时。1 小时隐藏线从序章对话结束后开始；七层十字架交给仙子后生命、攻击、防御各增加 `floor(当前值/3)`；十六层神秘老人只在开局 1 小时内存在，所得冰之灵杖必须交给序章仙子才会记录隐藏线。若先交十字架导致仙子离开，21 层首领战后进入普通结局；满足条件则打开 21–22 层楼梯。
6. **灵杖与最终首领**：23 层左侧炎之灵杖、右侧心之灵杖与仙子处冰之灵杖组成三灵杖。集齐后先交给 22 层仙子，再触及 23 层石台，地下层中央为“血影”；未交灵杖直接进入，则地下层 3×3 首领替换为“魔龙”。两种首领战结束后均进入原版守护和平的结局字幕。
7. **玩家辅助**：一层圣光徽取得后解锁本层怪物图鉴，九层风之罗盘取得后解锁已访问楼层传送。图鉴显示当前生命、攻防、金币、经验与预计损血；楼层传送以 12 个楼层按钮分页。两者收进常驻提示区底部的“图鉴 / 楼层”按钮，未解锁时弱化显示，点击仍给出原因提示。
8. **四视口、单步手势与灰阶像素布局**：棋盘使用 58px 格与 2px 间距，总尺寸 658px；竖屏 HUD 为 `12×12 / 660×156`、棋盘起点 `13×178`、提示区 `12×846 / 660×324`；横屏棋盘贴右，左侧 HUD 与提示区随当前 `W` 计算宽度。移除方向键、顶部返回/帮助和四个动作按钮，棋盘与 HUD/提示区之外空白处滑动严格走一格；单击可达空地或楼梯后立即按 BFS 最短路径自动行走（每拍最多前进 2 格、约 900ms 刷新一次），单击其他格子查看详情；只要本次自动寻路尚未结束，再次点击同一目标就会取消行走并直接瞬移，寻路中点击另一块可达空地或楼梯会取消旧路径并重新寻路；楼梯需先到达其相邻可达空格再触发上下楼。寻路期间滑动单步一律忽略，常驻提示区显示“自动寻路中，请稍候…”，首次被滑动等不可执行操作打断时改为“自动寻路中，请稍后再试。”；寻路时右键标签改为“取消”，按下只中止行走并恢复“菜单”，左键仍返回。游戏内右键“菜单”提供“保存游戏 / 加载游戏 / 游戏说明 / 返回首页”；标题页点击“继续游戏”或菜单“加载游戏”打开存档列表：上方单独显示“当前进度（自动保存）”，下方两个手动存档为“存档 1 / 存档 2”（不再使用“槽位”文案）。HUD、提示区、标题页、设置、对话、商店、战斗、图鉴、传送和结局统一采用纸色/浅灰卡片、粗墨描边与黑底状态标签；墙体改为浅灰砖面、深灰错缝与墨色外框，外塔墙使用中灰填充，避免大面积墨黑压住棋盘；地砖使用浅灰边框与双定位点；设置说明、规则正文、HUD 标签、钥匙条和战斗数值按真机可读性放大。竖屏设置页的“战斗 / 反馈 / 界面 / 结算”分区标题放大为 20px 墨色文字，原存档卡片改为“自动跳过时显示结算”开关，反馈卡片容纳提示音与清残影间隔两行，底部说明卡不越出视口，标题与卡片不再重叠。所有坐标和点击区直接写真实像素，无 `ui_scale` / `ui_px()`，按 `gfx.size()` 适配 `684×1182 / 1182×684 / 684×1216 / 1216×684`。
9. **刷新、提示、设置与存档**：`on_init()` 固定 `drag_mode(false)`，忽略 `"move"`，只由 `"up"` 或系统手势触发一次移动；连续滑动按事件时间逐次结算，仅对 120ms 内同一手势做混合路径去重。单击空地/楼梯时 `fast_ops.begin_walk()` 用 BFS 记录路径并立即调度寻路；`on_timer()` 每拍先停表，最多处理 2 格后统一局部刷新，再以 900ms 调度下一拍，最后一步后保留 900ms 收尾拍。首拍显示“自动寻路中，请稍候…”；只要寻路未结束，再次点击同一目标会取消行走并立即闪现，点击另一块可达空地或楼梯会取消旧路径并重新寻路；寻路期间滑动单步由 `walk_input_ignored` 忽略并提示“请稍后再试”。右键可取消行走，`on_key`/`on_wake` 会清理路径。游戏页右键打开“菜单”覆盖层，提供“保存游戏 / 加载游戏 / 游戏说明 / 返回首页”；存档列表以分隔线和“存档 · 手动保存”标题把上方“当前进度（自动保存）”与下方两个手动存档“存档 1 / 存档 2”分开：当前进度为 `save.json` 自动运行档，自动保存只更新它；存档 1/2 内部对应 `slot2.json`、`slot3.json`，只能由用户在“保存游戏”中指定写入或覆盖。标题页移除独立读取入口，点击“继续游戏”打开同一列表；选择“当前进度”直接加载，选择“存档 1 / 存档 2”把对应存档载入为当前进度并同步写回 `save.json`，存档文件保留不变。列表条目显示游戏用时、当前位置（层数与坐标）、等级、生命、攻击、防御、金币、经验与三色钥匙，空存档显示“尚无存档”。为避免真机打开列表时内存溢出，当前进度直接取内存中的数据，存档 1/2 另存 `slotN.json.meta` 轻量摘要缓存，打开列表不解码整份存档；保存或加载后主动执行一次垃圾回收。不读取旧版存档格式。自动存档用 `fast_ops.save_dirty` / `save_dirty_at` 做低写入节流：普通移动、自动寻路、开门与商店连续购买只标记内存待保存，`tick_time()` 在改动超过 30 秒后兜底 `persist()`；换层、战斗结算、物品拾取、关闭对话/商店、回首页/退出与手动存档立即写入，设置只在变更时写入。普通移动和双击瞬移只重画变化格，保留当前选择；HUD 按顶部属性、钥匙条和计时分块刷新，常驻提示只刷实际内容区并在内容缩短时覆盖旧/新最大高度，清掉此前多行怪物属性/说明的残留，横屏不再显示重复的“最近消息”。弹窗改用限定矩形 `"page"`，关闭时只恢复旧弹窗矩形并补刷变化的底层格、HUD 和提示区；战斗非终局步进限定在战斗内容矩形内用 `"fast"`，保证“跳过战斗”触摸可响应。应用按设置的清残影间隔主动调用 `"full"`；换层、结局、标题页和设置页仍用整屏 `"page"`。对话左键为“跳过”，右键逐页继续。`save.json` 保存地图修改、坐标、属性、钥匙、计时、完成标记与剧情布尔值；`settings.json` 独立保存自动跳过、自动跳过后显示结算、战斗节奏、提示音、手势提示、物品弹窗与清残影间隔；重新开始和通关重玩不重置设置，设置页不再提供清档入口；战斗快照只存在内存，退出、返回标题或重开后必须调用 `sys.set_timer(0)`。
10. **384 KiB Lua 堆控制**：可读源文件约 255 KB，经 `tools/build_classic_magic_tower.py` 复用 `tools/lua_minify.py` 的去空白与局部变量短名流程生成约 142 KB 的 `apps/magic-tower-classic/payload/main.lua`，仍低于调整后的 `145 KB` 仓库检查阈值，也远低于固件 384 KiB Lua 堆限制。静态地图只占 27 条短字符串，运行时只展开当前楼层，避免加载期同时保存大表的峰值问题；开场回调直接内联进 `start_new_game()`，暂停与自动行走状态挂在 `fast_ops` 表字段上，新增音频状态、原创循环音符表与短音效表收在单个 `audio_ops` 表中，避免新增多个顶层局部变量触发 Lua 主块 200 个局部变量上限；后续修改须编辑源文件后重新运行构建脚本。
11. **标题页精简**：去掉独立的 `(ver 1.12)` 行与底部说明卡，版本信息并入存档卡右上角；存档卡在竖屏 / 横屏分别使用 126px / 108px 高度容纳楼层、属性、钥匙与隐藏线三行内容；操作区保留继续/开始、重新开始、游戏说明与设置四个入口，首页整组元素按当前 `H` 垂直居中。退出提示由系统软键栏的“退出”保留，不再重复占用卡片。
12. **8-bit 首页 BGM 与动作音效**：原版 V1.12 的 Flash 内嵌 26 段声音，但本项目只重绘图形与文字，不携带原音频；`audio_ops.bgm` 恢复为最初的 43 个原创单声部音符步进，按 220ms 八分音符推进，以清晰的高低音起伏与短音留白形成节奏感，速度较舒缓；考虑到固件 `sys.beep` 会同步阻塞时长且 `gfx.flush` 会阻塞 Lua 回调，每个音发 20% 槽长（44ms / 88ms）并在其余时间留白，再按 `current_ms()` 实测阻塞耗时扣除后补齐余下节奏。BGM 仅在首页且无覆盖层时循环，进入设置 / 说明页、打开弹层、进入游戏或退出时调用 `sys.beep_stop()` 停止，返回首页后从当前步继续；游戏内和自动寻路中关闭 BGM，从根本上避免电子墨水移动刷新造成断续。普通成功移动保持静音；边界、墙、石块、无钥匙的门、不可用楼梯、侧面首领格和无法战胜的怪物改为同步播放 `blocked` 双音（`220 → 200Hz`），给“前方不可达”明确反馈。`audio_ops.sfx_tracks` 只保留黄 / 蓝 / 红门、铁栅门、上下楼、拾取、宝物、购买、不足、灵杖与设置确认等交互短序列；战斗音效改由 `audio_ops.burst_tracks` 同步连发，不占用周期定时器：开战为低沉上行，普攻为高频上行斩击，会心为更高音重复颤音，怪物反击为下行重击，胜利 / 失败 / 奖励各有独立终止音型；设置开启自动跳过战斗后，不管合并结算卡是否显示，击败小怪都会播放 `skip + victory`，战斗弹窗点击“跳过战斗”仍播放 `skip + 胜负`。新局与继续 / 载入存档都先执行 `present("page")` 刷新，再通过 `transition` 定时器延迟约 450ms 播放 `enter_start` / `enter_continue`，避免 `gfx.flush` 已返回但墨水屏尚未完成显示时声音提前响完；非全屏对话由 `start_dialogue()` 在弹层刷新期间挂起同一 `transition` 定时器，延迟约 260ms 播放三音 `dialogue` 提示，开场全屏旁白不重复播放，对话逐页推进也不逐页响；若用户提前触发寻路、战斗或其它定时任务，则取消未播放的过渡音以免串音。退出、切换应用与关闭“应用音效”调用 `sys.beep_stop()`。`settings.bgm` 与 `settings.sound` 默认开启、独立保存，不调用 `sys.tick()`，也不声称控制系统全局静音；“反馈”卡片并排显示两个开关与一行能力边界说明。`on_timer()` 以 `audio_ops.timer_owner` 区分 `music / sfx / battle / walk / transition`，各任务只清理自己的计时所有权，避免互相覆盖；`manifest.json` 声明 `AUDIO.BUZZER`。

#### 验证方式

- `python3 tools/check_classic_magic_tower.py` 校验 27 张地图的长度、合法图块、关键坐标与整包 SHA-256（与 V1.12 原版导出一致），检查剧情说话人/文本配对、33 种怪物、manifest 字节上限及图标文件。
- 同一命令调用 `texlua tools/check_classic_magic_tower_runtime.lua`，用 mock `gfx / sys / fs / json` 跑过 `684×1182`、`1182×684`、`684×1216`、`1216×684` 四种视口，检查全部绘制矩形、圆、线、文字和刷新区域不越界，常驻提示按钮、弹窗和设置触控区不小于 44px。
- mock 流程覆盖：新局全屏开场旁白衔接序章对话与三钥匙、手势移动、十字架强化与 20 层楼梯、1 小时老人、冰之灵杖隐藏线、三层商店购买、怪物图鉴、风之罗盘传送、21 层首领战后 22 层入口、三灵杖交给仙子、地下层血影战与结局。
- 声音回归覆盖：四视口下检查首页 BGM 恢复后的 440 → 659Hz 起句、220ms 节拍、88ms / 44ms 音符时值与同步阻塞补偿；进入设置自动停止并 `sys.beep_stop()`，关闭开关后返回首页不重启，重新开启后从当前步继续；背景音乐 / 应用音效默认值与独立开关；进入游戏立即停止 BGM；游戏内普通移动不触发 `sys.beep`，也不会重新建立或重置 BGM 定时器；边界、墙和无钥匙的门都播放 `220 → 200Hz` 的 `blocked` 双音；关闭声音后门与战斗不再发声，但首页 BGM 仍可独立播放；开门 / 拾取 / 上下楼多音序列的频率与 200–8000Hz、10–1500ms 整数范围；战斗开战、会心、怪物反击、胜利与奖励的连续音型和不抢占战斗定时器；自动跳过战斗在显示 / 隐藏合并结算卡两种模式下都播放 `skip + victory`，确认使用同一胜利音型；新局与继续 / 载入存档都先产生整页刷新，再等待 450ms 的 `transition` 定时器，最后依次播放 `enter_start` / `enter_continue`；普通对话在弹层刷新后等待 260ms 才播放 `dialogue` 三音，开场全屏旁白不额外发声；退出统一停表并停声。另用 `tools/simulator_runtime.lua` 真实执行 `settings.json` 写入、重启恢复关闭状态、再次开启并重启恢复开启状态的 JSON 往返；manifest 同时校验 `AUDIO.BUZZER`。
- 设置回归覆盖：标题页进入设置、默认值、各项偏好切换（含自动跳过后显示结算弹窗、拾取物品弹窗与清残影间隔 30 / 60 / 90 / 120 步）、`settings.json` 写入、30 步与 60 步阈值的实际全刷行为、关闭拾取弹窗后捡钥匙不拉弹窗且仍写入常驻提示、自动跳过在“显示结算”开启/关闭两种模式下分别弹合并结算或直接结算、关闭自动跳过后恢复手动战斗与手动跳过、`1000ms` 快速节奏窗口、静音不触发 `sys.beep`、设置页已移除“清除当前游戏存档”及标题页左键退出。
- 存档回归覆盖：游戏内右键菜单使用“保存游戏 / 加载游戏”文案、存档列表将“当前进度（自动保存）”与下方“存档 1 / 存档 2（手动保存）”分区显示且不出现“槽位 / 快照”文案、每个条目的用时/位置/等级/生命/攻击/防御/金币/经验/钥匙信息、当前进度不可手动保存、保存到存档 1/2、当前进度直接加载、存档 1/2 加载时载入为当前进度且存档不变、空存档提示、首页“继续游戏”打开列表且无独立读取按钮；存档 1/2 同时写入轻量摘要缓存，打开列表不整份解码存档；1 小时隐藏线还验证 25 分钟不超时、超过 60 分钟才移除 16 层老人。
- 战斗回归逐次断言怪物与勇者生命按回合变化、战斗开始时地图和存档属性不变、胜利先进入宝箱再进入金币经验页、最后确认后才清格移动、定时器及时归零；断言非终局步进只发一次限定矩形的 `"fast"` 刷新，并分别验证“跳过战斗”按钮、触摸按下即跳过及慢触摸定时器竞态、触摸暂停/抬起恢复、外扩命中区、仅抬起事件兜底、物理右键跳过、物品获得横幅及四视口战斗/对话/设置弹窗边界。
- 规则说明页回归断言系统软键只有一侧显示“返回”、另一侧为“—”，按到“—”不会误关说明页。
- 移动与弹窗回归断言：慢滑即使持续收到 `"move"` 也只走一格；间隔 150ms 的连续触摸滑动与系统滑动都会逐格生效，不再出现 320ms 动作锁；同一手势的触摸回退后 40ms 内到达的系统回调会被 120ms 混合去重丢弃，不会多走一格；连续三次撞墙只产生第一次提示区刷新。单击可达空地会立即挂起下一拍寻路，之后 `on_timer()` 每拍最多推进 2 格并以 900ms 重新调度；3 步路径分两批完成，首拍提示与两次移动共产生 3 次局部 `"fast"` 刷新，且两格位移的刷新包围框不超过 `190×70`；第一拍进入提示区显示“自动寻路中，请稍候…”，期间系统滑动或触摸滑动不改变位置与剩余计时，只把提示区刷新一次为“自动寻路中，请稍后再试。”，走完后提示清除并恢复常驻消息；寻路中点击另一块可达空地或楼梯会取消旧路径并重新寻路；单击楼梯会在批处理中走到相邻格并进入下一层；自动行走开始前及开始后的滑动单步均被忽略，不能取消未完成的自动行走。寻路尚未结束时再次点击同一目标会取消行走并直接闪现到可达空地/楼梯，只分两次小块 `"fast"` 更新旧/新角色格并保留当前选择、不额外刷新提示区，不能越墙或落到非空地；双击可达楼梯会走到相邻格并成功切换上下楼层；普通移动不重画整屏、不触发 `"page"` / `"full"`。从多行怪物属性提示切到墙等短提示时，刷新区域覆盖旧内容底部，不留半截属性/说明。关闭物品获得弹窗不超过 6 次刷新，所有 page 区域高不超过 260px 且包含独立的钥匙条刷新；关闭战利品弹窗的 page 区域高不超过 460px，胜利/战利品面板高度不超过 430px；点击墙等非地面格子只刷 260px 以内的提示内容区。自动跳过战斗结果、物品获得弹窗和关闭这些弹窗均不再触发整页 `"page"`；进入和退出时 `drag_mode` 均保持关闭。
- 寻路输入与提速回归断言：自动寻路每拍刷新后以 900ms 重新调度，最后一步再经一个 900ms 收尾拍结束；寻路未结束时再次点击同一目标会取消行走并闪现；寻路中点击另一块可达空地会取消旧路径并按新目标重新寻路；寻路期间系统滑动和触摸单步都不会改变位置，刷新会先停表；寻路结束且没有未完成触摸序列时，下一次滑动立即生效为严格一格，开始于寻路中的触摸则会持续忽略到抬起并吞掉对应系统滑动回调。
- 对话回归断言：新局首先进入全屏纸白底墨色字开场（`ui.modal` 为整屏、无 `modal_secondary` / `modal_primary` 按钮），4 页文案包含截图中的原文；轻点屏幕与右键逐页推进，第 4 页结束后直接回到无遮罩的序章地图，无 `intro_delay` / 2000ms 计时器；玩家位于 `5,10`，仙子保持原图 `5,8`，第 9 行第 5 列为前方一格，HUD 用时为 `00:00`；玩家先向上一步走到仙子面前，再上滑一次撞到仙子后才打开 16 页序章对话，跳过开场或序章同样保持这一流程。竖屏对话软键为“跳过 / 继续”、横屏为“继续 / 跳过”，点击左侧“跳过”按钮或按物理左键都会直接完成整段对话并执行剧情回调（例如序章发放三把钥匙或仙子强化十字架），不返回标题页；右键与点击对话框仍保持逐页推进。
- 设置页竖屏回归断言：“战斗 / 反馈 / 界面 / 结算”分区标题与“清残影间隔”字号不小于 20px，反馈卡片与界面分组之间留足间距，新增的结算弹窗开关卡片与底部说明卡不超出 `684×1182` 与 `684×1216` 视口，且不再提供“清除当前游戏存档”。
- 另用 `tools/simulator_runtime.lua` 和浏览器模拟器在竖屏 `684×1182` 与横屏 `1182×684` 下驱动真实应用，确认开场 4 页旁白、玩家从最下方中央格先走到仙子面前再上滑撞仙子触发序章 16 页对话、658px 棋盘与手势移动、标题页/设置页（无清档入口、含结算弹窗开关）/游戏菜单/分区后的当前进度与双存档列表/对话/战斗的新版灰阶界面、浅灰砖墙、`save.json` 自动保存与续玩、`slot2.json`/`slot3.json` 手动存档、`settings.json` 独立持久化、关闭拾取弹窗后直接拾取、自动跳过按设置显示或隐藏合并结算，以及战斗内“跳过战斗”保留；同时核对放大后的文字绘制宽度不超过各自 `max_width`。
- 运行 `texluac -p` 检查 `apps/magic-tower-classic/payload/main.lua`，核对 DAP manifest、PNG 图标，并用 `tools/build_dap.py` 检查生成的 DAP。

#### 天气简报

`apps/weather/` 是联网天气与值守模式参考应用，文件：

```text
apps/weather/manifest.json
apps/weather/payload/main.lua
apps/weather/payload/i18n.json
apps/weather/payload/icons/read_0.png
```

1. **地点选择顺序与单次天气请求**：未保存自定义地点时默认使用北京市中心 `39.9042, 116.4074`，但首次启动会先尝试 IP 自动定位（`location_is_default=true`）：成功则写入城市、坐标并请求该城市天气；三个 IP 服务都失败或超时时回退默认北京并正常请求天气，`save.json` 保留默认地点标记，下次启动继续尝试 IP 定位。启动时若 Wi-Fi 未连接，自动定位不会直接放弃：先请求默认北京天气保证页面可用，同时保留 `ip.waiting_wifi`，用 1 秒定时器轮询并用 `on_wifi` 兜底，Wi-Fi 就绪后自动从第一个服务重试，成功后替换为实际城市和天气。一旦保存了 IP、城市搜索或坐标地点，就不再自动定位。`net.request` 使用固定的 Open-Meteo `/v1/forecast` URL，一次请求 `current`、`hourly` 与 `daily`；`forecast_hours=24` 从当前整点起返回 24 项，`forecast_days=7` 返回 7 天，`timezone=auto`、`wind_speed_unit=ms`、`timeformat=unixtime`。实测精简响应约 2.7 KB，URL 保持在 1023 字节限制内。
2. **自动定位（IP）**：按顺序尝试三个免密钥接口，任一成功即停止后续请求：① HTTP 的 `http://ip-api.com/json/?fields=status,message,country,regionName,city,lat,lon,query&lang=zh-CN`（英文界面传 `lang=en`；返回 `city` / `regionName` / `lat` / `lon`，免费版每分钟 45 次；当前真机唯一可用，因 ESP-IDF x509 证书库不信任 ip.sb / FreeIPAPI 的 Google Trust Services WE1、WE6 证书链，而 Open-Meteo 的 Let's Encrypt 证书链可用）；② `https://api.ip.sb/geoip`；③ `https://freeipapi.com/api/json`（显式 `follow_redirects=true`）。三个接口都直接给出城市与坐标，解析兼容 `city` / `cityName` / `city_name` 与 `region` / `regionName` / `region_name`，经纬度允许字符串数字（含 `lat` / `lon`）；单次超时 8 秒，全部失败、超时或解析无效才回退南京。已移除淘宝公开接口（`accessKey=alibaba-inc` 公共 key 易触发 `max qps`，且 `ip=myip` 可能因网络出口不同返回其他城市）与 GeoJS（部分国内 IP 无 `city` 字段且经纬度偏差较大），也不再使用 `insecure=true` 重试（真机固件会报 `No server verification option set [0x8017]`）。自动定位与手动点击遇到 `no_wifi` 都会进入 `ip.waiting_wifi` 等待态，通过 1 秒定时器轮询 `sys.wifi_status()` / `net.status()` 并用 `on_wifi` 立即重试；切换城市或坐标会取消未完成的 IP 请求。首页与地点页显示通用的 `IP 定位` 署名，并提示 VPN / 代理可能影响准确性。
3. **城市名搜索**：地点设置页的“搜索城市”和坐标备用页的“搜索城市”都通过 `ui.input` 获取查询并在 `on_input` 中启动 Open-Meteo Geocoding 请求：`https://geocoding-api.open-meteo.com/v1/search?name=...&count=5&language=zh|en&format=json`。结果页列出最多 5 个候选（名称、行政区、国家、经纬度），选择后把名称与坐标写入当前地点并立即请求天气；搜索失败或空结果可返回打开前的页面（地点设置页或坐标备用页），未保存的输入不受影响。搜索到的城市标记为 `city_source=geocoding`，跳过 Nominatim 反查。
4. **经纬度备用与城市反查**：经纬度输入不再作为默认页面，而是“设置地点”页底部的“输入经纬度（备用）”入口；展开后保留完整数字键盘、校验和预览（预填当前坐标）。Open-Meteo 天气与地理编码均不支持坐标反查，因此坐标保存后天气成功时额外请求一次 Nominatim `reverse`（`accept-language=zh-CN` / `en`，自定义 User-Agent）。中文结果从 `display_name` 提取市级名称，其他语言回退 `address.city/town/...`；结果随位置缓存，切换地点会取消旧请求，失败时仅显示坐标。界面保留 OpenStreetMap 署名，遵守 ODbL。
5. **规范化快照与小存档**：响应经 `pcall(json.decode)` 后校验字段类型、数组长度与范围，只保留界面所需字段并复用同一组规范化表。`save.json` 为 schema 版本 1，保存经纬度、可选默认地点标记、缓存城市名及来源（`ip` / `geocoding` / `osm`）、天气快照；完整 24h + 7d 快照写入后约 1.7 KB。未知版本或损坏顶层数据回退默认值，有效地点不会因坏天气快照被丢弃。
6. **写入失败重试**：地点保存、天气成功、城市搜索选择与城市反查成功都是显式 checkpoint；`json.encode` 或 `fs.write` 失败（返回 `false`、`nil + err` 或抛错）时保留 dirty 标记，下一次成功写入或退出时重试。`on_exit` / `leave_app` 共用防重清理，只写一次未落盘状态。
7. **真机像素界面**：采用单色“气象纸页”：竖屏首页地点行恢复为图钉 + `城市 · 经纬度`（默认北京或坐标兜底时显示对应名称与坐标），右侧仅用编辑图标提示可修改；横屏首页、逐时和 7 日页顶栏在同一行显示图钉 + `城市 · 经纬度 · 日期 时间 更新`，右侧用编辑图标提示可修改，不显示“修改”文字和胶囊框。点击地点行、顶栏地点信息或编辑图标进入“设置地点”页。地点页按“当前地点卡 → 自动定位主按钮 → 搜索城市 → 输入经纬度（备用）→ 定位说明”排列；竖屏单列、横屏左右分栏，坐标键盘只在备用页出现。首页大温度主卡、四项指标、未来 6 小时，横屏下右侧指标与未来 6 小时卡填满至左侧主卡底部；逐时曲线与降水概率每页 6 项（横屏 8 项），竖屏下曲线卡、详情卡和提示卡按可用高度分配尺寸，底部留白与页脚间距均衡，翻页器宽度按“页码 · 时段”实际字宽计算避免截断；未来 6 小时卡片右上角标注“降水概率”，温度与降水概率两行在所有时段格（首页与逐时页、横竖屏）都保留明确间距；所有居中温度只按数字部分对齐，度数符号绘制在数字右侧（首页 6 小时、逐时曲线与时段格、横屏值守速览与大号值守温度一致）。7 日清单共用周温标范围条。天气符号全部由 `gfx.circle / line / rrect / fill` 绘制，不依赖位图或 `gfx.image`。
8. **四视口与软键**：所有屏幕按 `gfx.size()` 直接排版，覆盖 `684×1182`、`1182×684`、`684×1216`、`1216×684`；横屏首页、逐时、7 日页顶栏共用含地点信息与编辑图标的地点入口。地点设置页左键返回、右键定位；坐标备用页左键取消、右键保存；搜索页左键返回来源页、右键重新搜索；旋转后 `draw_current` 发现横竖屏变化会重新调用 `update_keys()` 同步物理左右标签。网络失败保留旧天气；普通页面等待 Wi-Fi 时以 1 秒定时器轮询最多 60 秒；值守模式整点遇 `no_wifi` 同样进入最长 60 秒的 Wi-Fi 等待窗口，联网后重试，超时回下个整点。
9. **值守模式对齐内置翻页桌钟**：进入时 `keep_awake(true)`、`doze(false)`，记录并隐藏软键；空闲时定时器对准下一分钟，分钟回调只读 `sys.time()`，小时变化才请求天气并刷新，且自动请求之间至少间隔 45 分钟，避免 14:59 刚更新、15:00 又重复联网与刷屏。整点 `net.request` 若返回 `no_wifi`，不会像早期版本那样直接放弃整小时：会设置 `waiting_wifi`、保持 1 秒定时器检查 `sys.wifi_status()` / `net.status()` 并在 `on_wifi` 时立即重试，最多等待 60 秒；Wi‑Fi 就绪后完成本次刷新，超时后停止等待并恢复到分钟对齐定时器。每次重排值守定时器都保持 `doze(false)`；控制胶囊展开时用 1 秒定时器检查 15 秒闲置，收起后恢复隐藏软键；不调用会关闭触摸芯片的 `sys.doze(true)`。空闲时仅长按屏幕约 0.8 秒（`on_touch("down")` 起算、100ms 定时检查，手指移动超过 24px 或提前松开都会取消，触发后吞掉随后的抬起事件）才显示控制条；轻点、滑动不再唤出控制条。控制条里的“退出值守 / 立即刷新 / 清除残影”保持原单击功能不变；物理左键在控制条隐藏时只展开控制条，控制条显示后才退出值守。`on_wake` 展开控制并补刷过期数据，退出时统一 `set_timer(0)`、`doze(false)`、`keep_awake(false)` 并恢复软键。
10. **值守边界**：应用退出、用户锁屏或系统切走后没有后台定时更新；Lua 也不能关闭 Wi-Fi 射频。值守每小时最多发起一次实际联网请求；整点遇 `no_wifi` 在 60 秒窗口内等待 Wi‑Fi 并可重试，超时后下个整点再试；其他刷新失败不自动高频重试。真机发布前需验证从系统 tickless 浅睡中整点发起 Wi-Fi 请求的可靠性和一夜耗电。
11. **验证方式**：`python3 tools/check_weather.py` 统一校验 manifest、i18n、PNG 图标、Lua 语法、运行时与 DAP。`texlua tools/check_weather_runtime.lua` 覆盖严格整数 `gfx` mock、四视口全部屏幕、逐时页提示图标位置与翻页标签不截断、地点设置页层级与坐标折叠、横屏顶栏设置入口、旋转软键同步、ip-api → ip.sb → FreeIPAPI 回退顺序与响应字段解析、首次启动自动定位失败回退北京、启动 Wi-Fi 未就绪后的自动重试与 `on_wifi` 即时重试、中文城市参数、手动定位 Wi-Fi 重试、输入校验、城市名搜索候选与选点及返回来源页、城市反查与失败回退、单请求防重、过期回调忽略、换地点取消旧请求、HTTP / JSON 失败保留旧天气、三种写入失败重试、存档回环、损坏 / 未知版本回退、值守定时器 / 整点 `no_wifi` 等待与 `on_wifi` 重试 / 长按屏幕唤出控制条 / 控制条原功能 / 唤醒 / 退出清理与完整快照大小。另用 `tools/simulator_runtime.lua` 实际执行 `json.encode` / `decode` 的地点、城市与天气快照保存和重启恢复。

---

## 12. 固件内置应用参考

1.0.4 及以上固件自带以下 8 个 DAP 应用（1.0.5 中内容不变），它们不属于 `lumi_apps`，但可作为学习 DAP manifest、capabilities 和平台接口用法的参考。内置包在扫描时标记为 `from_sd = false, signed = true`。

| 应用 | 主要接口/做法 | 可借鉴点 |
| --- | --- | --- |
| `mindreset.calculator` / 计算器 | `gfx.rrect`、点击网格、数值格式化；`STORAGE.PREFERENCES` | 规则网格布局、数字显示格式化 |
| `mindreset.gomoku` / 五子棋 | `gfx.flush("fast", 棋盘)` + `"fast"` 状态栏；结束时 `"page"`；`sys.beep(2200,100)`；`STORAGE.PREFERENCES` | 电子墨水局部刷新、结束提示音、简单配置存档 |
| `mindreset.alarm` / 闹钟 | `alarm.list/add/update/remove/next/ring/set_ring`；`sys.time`；`sys.chime`；`sys.toast`；`STORAGE.PREFERENCES`、`AUDIO.BUZZER`、`POWER.KEEP_AWAKE` | 系统模块调用、时间校验、列表/编辑双页面 |
| `mindreset.pomodoro` / 番茄钟 | `sys.set_timer`、`sys.keep_awake`、`sys.doze`、`sys.chime`；`STORAGE.PREFERENCES`、`AUDIO.BUZZER`、`POWER.KEEP_AWAKE` | 定时任务、休眠控制、少量局部刷新 |
| `mindreset.flipclock` / 翻页桌钟 | `sys.time`、`sys.set_timer`、`sys.keys_visible`、`sys.dark`；`STORAGE.PREFERENCES`、`POWER.KEEP_AWAKE` | 时钟/秒表类刷新策略、深浅色适配、隐藏软键栏 |
| `mindreset.pixelpad` / 像素画板 | `sys.drag_mode(true/false)`、连续 `down/move/up`、`gfx.du/du_end`、`lock.capture({activate=true, clear_overlay=true})`；`STORAGE.FILES` | 原始拖动轨迹、单格直接增量更新、锁屏壁纸捕获；连续绘制不启动周期定时器 |
| `mindreset.quotes` / 书摘 | `quotes.list/delete/open`、`lock.capture`、本地化卡片列表；无 capability | 1.0.4 新增 `quotes` 模块、按 `book_hash` 分组和直达原书 |
| `mindreset.koreader_sync` / KOReader 同步 | `kv`、`crypto.md5`、`ui.input`、`net.request`、`on_net`、`library.hash`、`reader.get_progress/set_progress`；`STORAGE.FILES`、`NETWORK.HTTP`、`READER.PROGRESS` | 异步网络同步与 Reader/Library 模块调用 |

这些内置应用共同使用的习惯：

- 用 `sys.tr()` 包住界面文字，支持系统语言切换。
- 内置应用会在按钮回调里调用 `sys.tick()` 播放系统点击音；它受固件全局静音控制，不是应用自己的声音开关，也不是通用 yield。
- 每次 `on_draw()` 都重新读取 `gfx.size()` 计算布局，而不是依赖启动时的尺寸。
- 软键文案依赖状态时，在事件处理后调用 `update_keys()`。

KOReader 同步没有显式调用 `sys.wifi_ensure()` 或 `sys.open_wifi()`；Wi-Fi 拉起发生在 `net.request` 提交层，未连接时会立即返回 `nil, "no_wifi"`，界面只负责提示并让用户再次触发同步。

---

## 13. 图标与发布检查

### 图标规格

- 推荐 256×256、8-bit RGBA PNG。
- 背景与图案要有明确对比；电子墨水屏上细线和小字容易糊。
- 同时缩到 64×64 预览；应用列表中的图标通常比原图小很多。
- 源 manifest 的 `device[].icon` 固定为 `payload/icons/read_0.png`。
- 不要使用内置图标名再加 `.png` 这种混合写法。

### 发布前检查

- [ ] 已执行 `python3 tools/build_dap.py apps/<目录名> -o dist/<appId>.dap`，输出 DAP 是合法 ZIP。
- [ ] 已包含 `manifest.json`、`payload/i18n.json`、`payload/icons/read_0.png`、`payload/main.lua`。
- [ ] `appId` 为 1–32 字节，仅含小写字母、数字、`.`、`_`、`-`，包含命名空间（`<namespace>.<app-name>`；仓库自有应用默认为 `lf7817.*`，外部 PR 保留原 `manifest.json` 的合法命名空间），且不与内置 `mindreset.*` 或现有应用冲突。
- [ ] `version` 非空且不超过 31 字节；`manifest.json` 与 `payload/i18n.json` 各不超过 1024 字节。
- [ ] `device` 含 `series=read`、`model=read_0`、`edition=1` 的条目，图标路径合法且文件存在。
- [ ] `zh-Hans-CN`、`zh-Hant-TW`、`en-US` 名称均不超过 63 字节；`capabilities` 不超过 12 项。
- [ ] 安装时把 DAP 直接复制到 `/sdcard/apps/<名称>.dap`，没有解压成目录；未签名包已在「设置 → 未知来源应用」中开启。
- [ ] 应用总数不超过 32（含内置 8 个）；版本号写在 DAP `manifest.json` 的 `version` 字段。
- [ ] 图标为 256×256 PNG，缩到小尺寸仍能辨认。
- [ ] 使用 `684×1216 / 1216×684` 真机像素直接布局，未引入独立设计画布或整体 UI 缩放系数。
- [ ] 已测试 `684×1182 / 1182×684`（软键可见）与 `684×1216 / 1216×684`（软键隐藏）四种视口的绘制边界和点击区。
- [ ] 普通操作使用局部刷新，残影通过定期 `"full"` 控制。
- [ ] `on_wake()` 会整页重绘。
- [ ] 存档使用版本号与脏标记节流（默认 20 次改动 / 30 秒），过关、重开、切关、首次帮助关闭等关键节点立即写入且不重复。
- [ ] `fs.write` 返回 `false`、`nil + err` 或抛错时保留脏状态并在下次操作/退出时重试；`leave_app()` 与 `on_exit()` 不会重复写入。
- [ ] 空存档、损坏 JSON、未知版本和非法残局均能安全回退；非法残局不丢有效最佳记录。
- [ ] 满进度存档的 JSON 大小和 Lua 堆峰值已测试；退出前只补写未保存状态，并关闭 `drag_mode`、停止声音。
- [ ] 应用在无网络、无 TF 数据目录、无存档的情况下也能启动。
- [ ] 若应用包含第三方关卡、代码或素材，已随包附带许可证与来源 / 修改说明，并确认允许当前分发方式。
- [ ] 联网应用能处理 `no_wifi`、`busy`、HTTP 4xx/5xx、超时/取消和过期回调，不会卡死或误写状态。

---

## 14. 排错清单

| 现象 | 常见原因 | 处理 |
| --- | --- | --- |
| 1.0.4+ 应用列表看不到应用 | 仍在用旧目录 `/sdcard/apps/<id>/main.lua`，或用了解压后的 DAP 目录 | 直接放 `/sdcard/apps/<名称>.dap`；用 `tools/build_dap.py` 生成 DAP，不要解压 |
| 能看到 DAP 但提示“应用来源未知/未经官方签名” | 外部 DAP 在 1.0.4+ 中固定标记为 `signed = false` | 打开「设置 → 未知来源应用」后重试；仅运行可信来源的包 |
| DAP 能被扫描但启动失败或名称/图标不对 | `manifest.json` 字段不符合 DAP schema，缺少 `payload/i18n.json` 或入口，`appId` / capabilities 超长 | 核对 `formatVersion=1`、`device`、`payload/main.lua` 和 1024 字节元数据限制 |
| 点开应用提示“无法启动应用” | `main.lua` 源码/编译块与运行时状态超过固件 384 KiB Lua 堆上限（常见于把数百层地图或大表直接内联） | 压缩大块数据并按需解压、压缩主文件并限制撤销/缓存上限 |
| 启动后白屏/黑屏 | `on_draw` 没绘制、没 flush，或脚本抛错 | 查固件日志/串口；先做最小 `on_draw` |
| 真机报 `argument #1 to 'fill' (number has no integer representation)` | 布局里的 `/ 2`、`* 0.72` 等浮点结果直接传给了 `gfx.fill/rrect/ring/line/circle/text`，固件用 `luaL_checkinteger` 校验 | 在绘制前取整，或像推箱子一样在 `gfx` 外包一层整数适配 |
| 真机启动或切页报 `script timeout`（行号常落在 `gfx` 包装层）或切页明显卡顿 | 单次回调（尤其首帧叠加弹层）的 `gfx.ring / rrect` 描边与斜线绘制量过大，触发固件脚本超时保护 | 把满屏 / 整卡斜线底纹换成少量短角标或直接去掉；进度条 / 矩阵改用纯色 `fill` 色块而非逐格 `ring`；缓存跨函数重复的卷册统计与继续目标；内联整数取整。把最重帧控制在已验证的旧版游戏帧（约 66k 指令 / 793 次 `gfx` 调用）以下 |
| 存档路径不符合预期 | 相对路径按 `/sdcard/apps/data/<appId>/` 解析 | 核对 DAP manifest 的 `appId`，不要按 DAP 文件名猜数据目录 |
| 真机进度偶尔不保存或回退 | `fs.write` 返回 `nil, err` 被当成成功并清掉脏标记；切关前未同步旧残局 | 按 `not called or result == false or (result == nil and err ~= nil)` 判定失败并保留脏状态；切关前先同步旧关记录 |
| 退出应用时存档写两次 | `leave_app()` 和 `on_exit()` 都无条件 `save_now()` | 只有 `save_dirty` 为真时才写入，成功后立即清脏标记 |
| 横屏后点击位置不对 | 只启动了布局，没有在 `on_draw`/`on_touch` 重新计算 | 在 `layout()` 中重新调用 `gfx.size()` |
| 软键显示时底部被裁切或重叠 | 按完整 1216 设计后未使用当前 `H` 调整动态区域 | 用 `gfx.size()` 返回的 `W, H` 重算棋盘、分栏和底部按钮，并覆盖四种视口回归 |
| 手势方向反了 | 本机 `on_swipe` 符号与手指方向相反 | 对 `on_swipe` 单独做方向校正，并实机确认 |
| 一次滑动触发两次 | 系统 swipe 回调和 `on_touch` 回退同时执行 | 用毫秒时间戳做约 120ms 去重 |
| 竖向手势偶尔无效 | 触摸链路/固件手势识别不稳定 | 2048 已用系统手势 + `on_touch` 回退 + 去重；真机若仍不稳，需复测并评估是否恢复兜底控件 |
| 屏幕残影严重 | 连续大量 `"fast"`，没有清理 | 每 20–30 次局部刷新做一次 `"full"`，减少大面积深色闪烁 |
| 刷新很慢 | 每次绘制都整屏刷新 | 先画帧缓冲，只 flush 发生变化的矩形 |
| 声音开关关掉仍有声 | 固件系统触控音、`sys.tick()` 的系统点击音或全局静音；Lua 没有对应开关 | 应用内开关只拦截自己的 `sys.beep`；不要在重绘或普通操作后自动调用 `sys.tick()` |
| 退出应用后拖动模式残留 | 开了 `sys.drag_mode(true)` 但未关闭 | 在 `on_exit()` 调 `sys.drag_mode(false)` |
| 存档不保留 | 只存了 Lua 变量，没有写盘，或写盘失败被误判成功 | 用统一的 `save_now()` 写盘并按失败条件保留脏状态；关键节点立即写 |
| 应用运行一段时间崩溃 | 撤销栈/缓存无限增长，或内存占用过高 | 给历史记录、图片和缓存设上限，及时释放引用 |
| 请求直接返回 `nil, "no_wifi"` | Wi-Fi 尚未连接；`net.request` 只触发一次 ensure，不排队等待 | 提示“正在连接 Wi-Fi”，轮询 `sys.wifi_status()` / `net.status()` 后重试；首次配网可在保存状态后调用 `sys.open_wifi()` |
| `on_net` 不触发或状态被旧请求覆盖 | 把 `no_wifi` / `busy` 当作已入队请求；或多个请求未按 ID 区分 | 只有拿到 `req_id` 才等待回调；用 `pending[req_id]` 匹配并在回调中确认当前页面，必要时 `net.cancel()` |
| 第 5 个请求返回 `nil, "busy"` | 固件最多允许 4 个并发请求 | 控制并发数，或等待完成、取消旧请求后再发 |
| HTTPS 请求连接失败 | 证书校验失败、系统时间不正确，或服务使用自签名证书 | 先检查系统时间和证书；`insecure = true` 只用于临时调试 |

如果应用运行出错，可检查固件日志或串口输出，通常会看到 `app <id> error` 或 `panic` 信息。

---

## 15. DAP 与接口附录

### DAP 权限与限制

DAP 的包布局、manifest 和 i18n 字段见第 3 节。运行权限与限制：

- `/sdcard/apps/*.dap` 的 `appId` 存入应用记录；运行数据的相对路径落到 `/sdcard/apps/data/<appId>/`。
- 固件内嵌包的描述表把 `from_sd` 置为 0、`signed` 置为 1；SD 卡扫描路径把 `from_sd` 置为 1、`signed` 置为 0。
- 当前固件的 SD 扫描和 DAP manifest 解析没有读取第三方签名字段；外部 DAP 首次启动需在「设置 → 未知来源应用」中开启。
- `appId` 1–32 字节；`version` ≤ 31 字节；本地化名称 ≤ 63 字节；manifest/i18n 各 ≤ 1024 字节；capabilities ≤ 12 项。

### 固件里确认注册的核心接口

以下名称来自 1.0.4 / 1.0.5 的 Lua 注册表（1.0.5 与 1.0.4 接口一致）；实际参数和返回值仍应以内置应用用法和实机测试为准。

#### `sys`

```text
time, millis, battery, beep, chime, tick, beep_stop, toast, exit,
set_timer, timer_start, timer_cancel, timer_clear, api_version,
os_version, caps, app_info, mem, log, logs, orientation,
set_orientation, ble_capture, wifi_status, wifi_ensure, open_wifi,
keep_awake, doze, drag_mode, keys, keys_visible, lang, tr, dark,
read_stats
```

#### `gfx`

```text
size, clear, fill, rrect, ring, circle, line, text, text_w,
text_lines, measure_lines, icon, image, qr, flush, du, du_end
```

#### 其他模块

```text
fs: read, write, exists, remove, list
json: encode, decode
kv: get, set, delete, keys, clear
crypto: md5, sha256, base64_encode, base64_decode, url_encode, url_decode
alarm: list, add, update, remove, next, tone_hz, set_tone_hz, ring, set_ring
net: request, get, download, busy, active, status, cancel, wifi_ensure, open_wifi
ui: input
library: count, current, get, list, find_by_file, hash, import_book
reader: get_progress, set_progress, open, bookmarks
lock: status, set_image, capture, set_overlay, clear
zip: pack
quotes: count, list, delete, open
```

#### `quotes` 模块

- `quotes.count()` → 书摘总数。
- `quotes.list()` → 数组；每项含 `index`、`text`、`book`、`book_hash`、`chapter`、`created_at`。`index` 是传给删除/打开接口的句柄，不应假定等于 Lua 数组下标。
- `quotes.delete(index)` → 删除指定书摘，成功返回真值。
- `quotes.open(index)` → 打开原书/原页，成功返回真值。

#### `sys.app_info()` 字段

```text
1.0.4+: id, name, version, from_sd, signed, capabilities
```

`capabilities` 是字符串数组；`signed` 和 `from_sd` 是布尔值。1.0.4+ 不提供 `author` 与 `description`。

#### Wi-Fi 与网络接口签名

- `sys.wifi_status()` → `connected: boolean, ssid: string, radio_on: boolean（Wi-Fi 已启动）`
- `sys.wifi_ensure()` / `sys.open_wifi()` → 无返回值；前者请求异步确保 Wi-Fi，后者切换到系统 Wi-Fi 页面
- `net.request(opts)` / `net.get(url[, opts])` / `net.download(url, save_to[, opts])` → `req_id` 或 `nil, err`；结果通过 `on_net(req_id, ok, status, payload)` 回调
- `net.status()` → `{ wifi_on, connected, ssid, level, active, max_slots }`；`net.status(req_id)` → `"pending"` / `"done"` / `nil`
- `net.busy()` → boolean；`net.active()` → number；`net.cancel([req_id])` → 无返回值
- `net.request` 提交前会自动触发 `wifi_ensure`；尚未连接时立即返回 `nil, "no_wifi"`，不会入队或自动重试

### 关键固件地址（1.0.4 基线）

- `/sdcard/apps`：`0x3c24e818`
- `.dap`：`0x3c24e828`
- `/sdcard/apps/%s`：`0x3c24e830`
- `/sdcard/apps/data/%s`：`0x3c24df64`
- `manifest.json`：`0x3c24e730`
- `payload/i18n.json`：`0x3c24e778`
- `payload/main.lua`：`0x3c24df40`
- 内置 DAP 描述表：`0x3c600084`（数量 8）/ `0x3c600088`（每项 12 字节）
- 预装与 SD 应用扫描：`0x420e97dc`；SD 分支：`0x420e9a87`
- DAP manifest / i18n 解析：`0x420e92b0`
- `quotes` 注册表：`0x3c282854`
- `sys.app_info`：`0x420dfcc0`

> 地址来自 1.0.4 镜像；1.0.5 的对应代码整体平移 `+0x6C`（Lua 运行时与 DAP 解析逻辑保持一致）。后续固件升级后仍应重新核对。

