# Lumi Read Pico — DAP v1 应用开发手册

> 面向 **Read Pico（`read_0`）/ Lumi OS** 第三方应用开发者的完整开发文档。  
> 覆盖 **DAP v1 应用包协议**、**Lua 5.4 沙盒运行时**、**全部 14 个原生模块 API**、**墨水屏交互与横竖屏规范**、**本地打包侧载**及**完整实战代码**。

---

## 目录

1. [概览与硬件规格](#1-概览与硬件规格)
2. [5 分钟快速开始](#2-5-分钟快速开始)
3. [DAP v1 包结构与清单规范](#3-dap-v1-包结构与清单规范)
4. [应用生命周期与事件回调](#4-应用生命周期与事件回调)
5. [墨水屏显示、坐标与交互规范](#5-墨水屏显示坐标与交互规范)
6. [Lua 5.4 API 完整参考（14 个模块）](#6-lua-54-api-完整参考14-个模块)
   - [6.0 语言子集与沙盒 `require`](#60-语言子集与沙盒-require)
   - [6.1 `gfx` — 墨水屏绘图与刷新](#61-gfx--墨水屏绘图与刷新)
   - [6.2 `sys` — 系统状态、定时器、音效与硬件控制](#62-sys--系统状态定时器音效与硬件控制)
   - [6.3 `fs` — 沙盒文件与包内只读资源](#63-fs--沙盒文件与包内只读资源)
   - [6.4 `kv` — 原子键值存储](#64-kv--原子键值存储)
   - [6.5 `json` — JSON 编解码](#65-json--json-编解码)
   - [6.6 `net` — 异步 HTTP / HTTPS 网络](#66-net--异步-http--https-网络)
   - [6.7 `crypto` — 哈希与编解码](#67-crypto--哈希与编解码)
   - [6.8 `library` — 书库查询、指纹与入库](#68-library--书库查询指纹与入库)
   - [6.9 `reader` — 阅读进度、书签与开书](#69-reader--阅读进度书签与开书)
   - [6.10 `quotes` — 系统书摘管理](#610-quotes--系统书摘管理)
   - [6.11 `alarm` — 系统闹钟管理](#611-alarm--系统闹钟管理)
   - [6.12 `lock` — 自定义锁屏与动态覆盖层](#612-lock--自定义锁屏与动态覆盖层)
   - [6.13 `ui` — 系统托管控件](#613-ui--系统托管控件)
   - [6.14 `zip` — 流式 ZIP / EPUB 打包](#614-zip--流式-zip--epub-打包)
7. [典型实战模式](#7-典型实战模式)
8. [性能、省电与发布前自检](#8-性能省电与发布前自检)

---

## 1. 概览与硬件规格

**DAP（Dot Application Package，`.dap`）** 是 Lumi OS 采用的统一应用分发包格式。开发者使用 **Lua 5.4** 编写应用逻辑，经打包工具封装为无压缩 `STORE` ZIP 格式的 `.dap` 文件，放入存储卡 `/sdcard/apps/` 即可在 Read Pico 上直接运行。

### 1.1 目标设备规格（Read Pico / `read_0`）

| 项目 | 规格 |
| --- | --- |
| 设备标识 | `series: "read"`, `model: "read_0"`, `edition: 1` |
| 屏幕 | 4.7 寸 16 级灰阶电子纸（E-Ink） |
| 逻辑分辨率（整屏） | 竖屏 `684 × 1216`，横屏 `1216 × 684` |
| 应用可用画布（默认带三键标签） | 竖屏 `684 × 1182`，横屏 `1182 × 684`（可调用 `sys.keys(false)` 释放 34 px 边缘） |
| 输入方式 | 电容触摸屏（点击、拖动、左右/上下滑动）+ 屏下三颗物理触控键 + 蓝牙翻页器 |
| 音频输出 | 内置蜂鸣器（支持自定义频率音调、提示音、软滴答声） |
| 连接能力 | Wi-Fi（HTTP/HTTPS TLS 校验证书）、BLE 蓝牙翻页器 |
| 存储介质 | microSD（TF）卡，应用数据隔离在 `/sdcard/apps/data/<appId>/` |

### 1.2 运行时沙盒与硬性配额

| 资源项 | 限制 / 策略 |
| --- | --- |
| Lua 引擎 | Lua 5.4（文本源码加载，禁止二进制字节码） |
| Lua 虚拟机堆上限 | **384 KiB**（独立 PSRAM 配额，绝不侵占系统内部 RAM） |
| 单次回调执行超时 | **2.5 秒**（每 4,096 条 VM 指令检查一次；宿主同步 SD 落盘耗时自动暂停计费，不计入超时） |
| 防困死机制 | 任何时候短按机身**中键（Home）**均由系统强制返回首页 |
| 入口脚本 / 单模块大小 | 最大 **256 KiB**（`main.lua`）/ **128 KiB**（`require` 子模块与 `fs.read_asset`） |
| 应用总数上限 | 整机最多 **32** 个应用（含系统预装与存储卡应用） |
| 网络并发 | 最多 **4** 个并发异步 HTTP/HTTPS 任务 |
| 错误兜底 | 脚本语法错、OOM 或运行异常不会导致整机重启，系统自动弹出错误页并允许安全返回 |

---

## 2. 5 分钟快速开始

### 2.1 创建项目目录

新建一个目录，例如 `hello_counter/`：

```text
hello_counter/
├── manifest.json           # DAP v1 清单
└── src/
    ├── main.lua            # 应用入口脚本
    └── icons/
        └── read_0.png      # 应用页显示图标（建议 120×120 白底黑图 PNG，≤64 KiB）
```

### 2.2 编写 `manifest.json`

```json
{
  "formatVersion": 1,
  "appId": "dev.hello_counter",
  "version": "1.0.0",
  "name": {
    "zh-Hans-CN": "计数器",
    "zh-Hant-TW": "計數器",
    "en-US": "Counter"
  },
  "device": [
    {
      "series": "read",
      "model": "read_0",
      "edition": 1,
      "icon": "src/icons/read_0.png"
    }
  ],
  "capabilities": [
    "STORAGE.PREFERENCES"
  ]
}
```

### 2.3 编写 `src/main.lua`

下面的最小示例演示了：**响应式横竖屏布局**、**持久化保存**、**点击按钮局刷**与**物理按键联动**：

```lua
local count = 0
local btn_add = { x = 0, y = 0, w = 0, h = 0 }
local btn_rst = { x = 0, y = 0, w = 0, h = 0 }

local function hit(r, x, y)
    return x >= r.x and x < r.x + r.w and y >= r.y and y < r.y + r.h
end

local function layout()
    local w, h = gfx.size()
    local bw = math.min(360, w - 96)
    btn_add = { x = math.floor((w - bw) / 2), y = math.floor(h * 0.56), w = bw, h = 88 }
    btn_rst = { x = math.floor((w - bw) / 2), y = btn_add.y + 108, w = bw, h = 76 }
end

function on_init()
    count = tonumber(kv.get("count", 0)) or 0
    sys.keys("重置", "加一")
end

function on_draw()
    layout()
    local w, h = gfx.size()
    local G = gfx.G

    gfx.clear(G.PAPER)
    gfx.text(w / 2, 48, "DAP 计数器", 36, true, G.INK, 1)
    gfx.text(w / 2, math.floor(h * 0.28), tostring(count), 140, true, G.INK, 1)

    -- 主按钮（黑底白字）
    gfx.rrect(btn_add.x, btn_add.y, btn_add.w, btn_add.h, 24, G.INK)
    gfx.text(btn_add.x + btn_add.w / 2, btn_add.y + (btn_add.h - 30 * 1.15) / 2,
             "+1 计数", 30, true, G.PAPER, 1)

    -- 次按钮（浅灰底黑字）
    gfx.rrect(btn_rst.x, btn_rst.y, btn_rst.w, btn_rst.h, 24, G.SURFACE)
    gfx.text(btn_rst.x + btn_rst.w / 2, btn_rst.y + (btn_rst.h - 26 * 1.15) / 2,
             "归零", 26, true, G.INK, 1)
end

local function bump(delta)
    count = delta == 0 and 0 or (count + delta)
    kv.set("count", count)
    sys.tick()
    -- 使用 fast 快灰阶局刷，手感接近瞬时响应
    gfx.flush("fast")
end

function on_touch(ev, x, y)
    if ev ~= "up" then return end
    if hit(btn_add, x, y) then
        bump(1)
    elseif hit(btn_rst, x, y) then
        bump(0)
    end
end

function on_key(key)
    if key == 0 then
        bump(0)
    elseif key == 2 then
        bump(1)
    end
end

function on_exit()
    kv.set("count", count)
end
```

### 2.4 打包为 `.dap`

使用仓库自带的无第三方依赖 Python 工具打包（如本机安装了 `luac`，还会自动执行 Lua 语法预检）：

```bash
python3 tools/pack_dap.py ./hello_counter -o ./dist
```

成功后会生成 `./dist/dev.hello_counter.dap` 并输出文件清单与确定性 SHA-256。

### 2.5 安装到 Read Pico 并运行

1. 通过 USB 读卡模式（设置 → 存储卡 → 连接电脑）或直接插拔 TF 卡，将 `dev.hello_counter.dap` 复制到存储卡 `/sdcard/apps/` 目录。
2. 安全弹出后回到设备，打开 **设置 → 未知来源应用** 并确认开启（未签名本地测试包需要开启此开关，详见 [3.4 节](#34-签名校验与未知来源侧载)）。
3. 进入底部 **应用** 页，找到「计数器」图标即可点击启动。

---

## 3. DAP v1 包结构与清单规范

### 3.1 源码目录 vs `.dap` 归档结构

`tools/pack_dap.py` 会把开发者源码目录编译打包为符合 **DAP v1** 外层协议的 `.dap` 文件：

```text
# 源码目录                              # 打包后的 <appId>.dap (STORE ZIP)
my_app/                                 dev.my_app.dap
├── manifest.json       ────────────▶   ├── manifest.json            (精简运行时清单，≤1024 B)
└── src/                                └── payload/
    ├── main.lua        ────────────▶       ├── i18n.json            (由 manifest.name 生成，≤256 B)
    ├── lib/util.lua    ────────────▶       ├── main.lua             (入口脚本，UTF-8 无 NUL)
    ├── data/cfg.json   ────────────▶       ├── lib/util.lua         (require("lib.util"))
    └── icons/                              ├── data/cfg.json        (fs.read_asset("data/cfg.json"))
        └── read_0.png  ────────────▶       └── icons/read_0.png     (设备图标，≤64 KiB)
```

**归档格式硬性要求（固件零拷贝解析依赖以下约束）**：
- 必须是标准 PKZIP，且**所有条目压缩方式必须为 `STORE`（无压缩，method = 0）**。
- **不得包含目录项**（仅包含文件条目），忽略隐藏点文件（`.` 开头）。
- 所有归档内路径必须是 **纯 ASCII**，使用 `/` 分隔，长度 **≤ 63 字节**，且禁止包含 `..` 或反斜杠 `\`。
- 打包工具统一固定时间戳 `1980-01-01 00:00:00` 并按路径字典序写入，保证相同输入产物 SHA-256 完全一致。

### 3.2 `manifest.json` 字段详解

| 字段 | 必填 | 类型 | 校验规则与说明 |
| --- | :---: | --- | --- |
| `formatVersion` | 是 | integer | 固定为 `1` |
| `appId` | 是 | string | 全局唯一 ID，1–32 字符，正则 `^[a-z0-9]+(?:[._-][a-z0-9]+)*$`（建议用反向域名或 `作者名.应用名`，**不要使用 `mindreset.*` 官方保留前缀**） |
| `version` | 是 | string | SemVer 版本号，≤31 字符，如 `"1.0.0"`、`"1.2.0-beta.1"`、`"0.1.0-alpha.2"` |
| `name` | 是 | object | 必须同时包含 `"zh-Hans-CN"`、`"zh-Hant-TW"`、`"en-US"` 三个非空键；每项 1–48 字节 UTF-8；打包后转为 `payload/i18n.json`（总计 ≤256 字节）。设备会根据当前系统语言自动匹配显示名 |
| `device` | 是 | array | 至少包含一条 Read Pico 目标项：`{"series":"read", "model":"read_0", "edition":1, "icon":"src/icons/read_0.png"}`；可选字段 `"entry"` 指定自定义入口（默认 `"payload/main.lua"`） |
| `capabilities` | 否 | array | 字符串数组，声明应用所用能力，不可重复，最多 12 项；无特殊需求可写 `[]` |

打包后写入 `.dap` 根目录的运行时 `manifest.json` 大小**不得超过 1024 字节**（`name` 已自动剥离进 `payload/i18n.json`，商店扩展字段不会打进包内）。

#### 常用 `capabilities` 标识约定

能力名采用大写 `分类.能力` 形式（多个词用下划线连接），建议按实际调用如实声明，便于用户和审核了解权限用途：

| 标识 | 说明 |
| --- | --- |
| `STORAGE.PREFERENCES` | 使用 `kv.*` 保存偏好设置与状态 |
| `STORAGE.FILES` | 使用 `fs.*` 在应用沙盒目录读写文件 |
| `NETWORK.HTTP` | 使用 `net.*` 访问 Wi-Fi 网络接口 |
| `LIBRARY.READ` | 使用 `library.*` / `reader.*` / `quotes.*` 读取书库、进度或书摘 |
| `LIBRARY.WRITE` | 使用 `library.import_book` / `reader.set_progress` 导入电子书或写入阅读进度 |
| `LOCKSCREEN.CUSTOM` | 使用 `lock.*` 导出自定义锁屏或覆盖层 |
| `ALARM.MANAGE` | 使用 `alarm.*` 读写系统闹钟 |
| `AUDIO.BUZZER` | 使用 `sys.beep` / `chime` / `tick` 播放提示音 |
| `POWER.KEEP_AWAKE` | 使用 `sys.keep_awake(true)` 阻止自动锁屏 |
| `BLUETOOTH.REMOTE` | 使用 `sys.ble_capture(true)` 接管蓝牙翻页器 |

### 3.3 应用图标规范

- 路径通过 `device[].icon` 声明（推荐 `src/icons/read_0.png`）。
- 支持 **PNG / JPEG**，文件大小 **≤ 64 KiB**，推荐 **120 × 120 px** 正方形。
- **墨水屏视觉建议**：采用**纯白底 + 黑色清晰线条/剪影**（线条不要过细，建议 ≥ 4 px）；系统会自动把白底融合到应用页卡片底色中，并在深色模式下自动反色适配。

### 3.4 签名校验与未知来源侧载

- 固件扫描 `/sdcard/apps/*.dap` 时，会自动校验同路径伴随签名 `<appId>.dap.sig`（Base64 编码的 ECDSA P-256 签名，签名原文为 `"dot-application-v1\n" + lowercase_sha256_hex(dap)`）。
- 预装内置应用默认受信任（`signed = true`）；若存储卡上放有**相同 `appId`** 的 `.dap`，将覆盖预装版本（便于调试或升级，删除卡上文件即可恢复内置版）。
- 未签名或验签未通过的 `.dap` 会标记为「未知来源」：
  - 默认状态下点击启动会弹出安全提示并拦截。
  - 在设备 **设置 → 未知来源应用** 中开启后，即可直接运行自己打包的未签名 `.dap`。

---

## 4. 应用生命周期与事件回调

在 `src/main.lua` 中按需定义以下全局函数（未定义的函数系统会自动跳过，无任何开销）：

```text
启动应用 ─▶ 创建 384 KiB PSRAM Lua VM ─▶ 加载并执行 main.lua 顶层代码
         ─▶ on_init()
         ─▶ 首帧 on_draw() + 全屏 GL16 刷屏
         ─▶ 事件循环：
              ├─ 触摸：on_touch(ev, x, y) / on_swipe(dir) / on_vswipe(dir)
              ├─ 按键：on_key(key) / on_ble(action)
              ├─ 异步：on_timer(now_ms, timer_id) / on_net(...) / on_wifi(...)
              ├─ 控件：on_input(ok, text)
              └─ 唤醒：on_wake()
              (任意回调若调用了 gfx.flush(...) 或修改了状态，主循环随即调用 on_draw() 并按策略刷屏)
         ─▶ 退出应用 ─▶ on_exit() ─▶ 中止网络、停蜂鸣器、恢复方向、销毁 VM、回收全部 PSRAM
```

### 全局回调速查表

| 回调签名 | 参数说明 | 触发时机与注意事项 |
| --- | --- | --- |
| `on_init()` | 无 | 顶层代码执行完后调用一次，适合加载 `kv` 数据、设置 `sys.keys(...)`、启动定时器 |
| `on_draw()` | 无 | 每次重绘屏幕时调用；**仅在此回调内调用 `gfx.clear/fill/text/...` 有效** |
| `on_touch(ev, x, y)` | `ev`: `"down"` / `"move"` / `"up"`；`x, y`: 应用画布逻辑坐标 | 默认仅派发 `"down"` 与 `"up"`；调用 `sys.drag_mode(true)` 后额外派发 `"move"` |
| `on_swipe(dir)` | `dir`: `-1`（左滑）或 `1`（右滑） | 水平滑动超过 56 px 时触发 |
| `on_vswipe(dir)` | `dir`: `-1`（上滑）或 `1`（下滑） | 垂直滑动触发（注意：从最顶边下滑会呼出系统快捷面板） |
| `on_key(key)` | `key`: `0`（左/上键）或 `2`（右/下键） | 屏下物理键或点击对应边缘标签触发；**中键 `1` 永远由系统保留用于返回首页** |
| `on_ble(action)` | `action`: `"prev"` 或 `"next"` | 需先调用 `sys.ble_capture(true)`，蓝牙翻页器按键时触发 |
| `on_timer(now_ms, timer_id)` | `now_ms`: 开机毫秒数；`timer_id`: `0..7` | 定时器到期时触发（`0` 为 `sys.set_timer`，`1..7` 为 `sys.timer_start`） |
| `on_net(req_id, ok, status, payload, headers)` | 详见 [6.6 节](#66-net--异步-http--https-网络) | 异步 HTTP/HTTPS 完成或失败时在主循环安全回调 |
| `on_wifi(connected, ssid)` | `connected`: bool；`ssid`: string | Wi-Fi 连接状态或 SSID 变化时通知 |
| `on_input(ok, text)` | `ok`: bool（确认/取消）；`text`: string | `ui.input()` 系统软键盘关闭时回调 |
| `on_wake()` | 无 | 开启 `sys.doze(true)` 进入打盹浅睡后，被电源键唤醒时触发 |
| `on_exit()` | 无 | 应用退出前调用，适合保存最终状态（不要在其中发起新网络请求） |

> **重要**：在事件回调中修改状态后，**必须显式调用 `gfx.flush(...)`** 才会触发下一轮 `on_draw()` 与墨水屏刷新（仅使用 `gfx.du(...)` 涂鸦模式除外）。

---

## 5. 墨水屏显示、坐标与交互规范

### 5.1 逻辑画布与横竖屏倒置透明适配

Read Pico 支持 **正竖屏、倒置竖屏、正横屏、倒置横屏** 四种方向。系统对 DAP 应用提供了全自动的边缘键位标签与坐标偏移机制：

| 当前方向 | `sys.keys_visible()` = `true`（默认） | `sys.keys_visible()` = `false`（全屏） | 三键标签停靠边 |
| --- | --- | --- | --- |
| 竖屏（正 / 倒） | `gfx.size()` → **`684, 1182`** | **`684, 1216`** | 底边（高 34 px） |
| 正横屏（`land=true, flip=false`） | `gfx.size()` → **`1182, 684`** | **`1216, 684`** | 右边（宽 34 px） |
| 倒置横屏（`land=true, flip=true`） | `gfx.size()` → **`1182, 684`** | **`1216, 684`** | 左边（宽 34 px） |

> **倒置横屏零改动适配**：当处于倒置横屏时，物理三键位于机身左侧，三键标签会自动贴靠屏幕左边缘 `0..34 px`，同时运行时会自动把所有 `gfx.*` 绘制坐标右移 34 px、把 `on_touch` 传入的 `x` 左移 34 px 并裁剪保护左标签区。**开发者永远只需以 `(0, 0) .. (w, h)` 为有效画布编写代码，无需单独判断横屏倒置！**

### 5.2 墨水屏刷新模式选择指南

墨水屏刷新速度和画质是此消彼长的，选对 `gfx.flush(mode [, x, y, w, h])` 能让应用又快又干净：

| `mode` | 底层波形 | 典型耗时（常温） | 适用场景 |
| --- | --- | --- | --- |
| `"fast"` | 快灰阶局刷（25 相） | ~250–300 ms | 按钮按下反馈、计算器/计数器数字变化、棋子落子、翻页切项（最常用！） |
| `"diff"` | 差分局刷 | ~250–350 ms | 局部黑白小改动 |
| `"page"` | 校准界面 GL16（默认） | ~550–650 ms | 整页切换、弹窗开合、带浅灰卡片的完整界面重绘 |
| `"gray"` | 16 级灰阶差分 GC16 | ~700–900 ms | 绘制了 `gfx.image` 照片/封面/插图后，需要细腻 16 级灰阶过渡时 |
| `"full"` | 整屏 GC16 全刷（黑闪清残影） | ~850–1000 ms | 连续多次 `"fast"` 后定期清残影、切大图或重置画面 |

- **局刷优化**：支持传入局部脏矩形 `gfx.flush("fast", x, y, w, h)`，只刷新变动的区域，避免整屏闪烁。
- **多次合并规则**：同一事件周期内多次调用 `gfx.flush()` 会自动合并，优先级为 **`full > gray > page > diff/fast`**，脏矩形取并集。
- **低温提示**：电子纸在低温环境下（如 ≤ 20 °C）波形相数会自动拉长以保证墨水粒子到位，单次刷新耗时会相应增加，不要把 UI 逻辑强绑定在固定帧率上。

### 5.3 主题灰度表与深色模式

系统提供 7 个语义灰度常量（`gfx.G.*`，范围 `0..255`，数值越小越黑）：

| 常量 | 灰度值 | 16 级档位 | 推荐用途 |
| --- | :---: | :---: | --- |
| `gfx.G.PAPER` | `255` | 15（纯白） | 页面底色、深色按钮上的文字 |
| `gfx.G.SURFACE` | `204` | 12（浅灰） | 卡片背景、次级按钮底色 |
| `gfx.G.RULE` | `187` | 11 | 分隔线、弱边框 |
| `gfx.G.PRESS` | `170` | 10 | 按钮按下态底色、禁用态元素 |
| `gfx.G.LINE` | `153` | 9 | 进度条轨道、输入框描边 |
| `gfx.G.MUTED` | `87` | 5（中深灰） | 副标题、辅助说明文字 |
| `gfx.G.INK` | `13` | 0（纯黑） | 正文、标题、主按钮底色、主要图标 |

**深色模式自动适配**：系统开启深色模式时，宿主会在刷屏前自动对应用画布做反色处理，因此开发者**正常按白底黑字（`PAPER` / `INK`）绘制即可自动适配深色模式**。如遇特殊需求（如区分显示提示），可通过 `sys.dark()` 获知当前状态。

### 5.4 文字垂直居中公式

`gfx.text(x, y, str, px, ...)` 的 `y` 参数是**行盒顶边**，系统按 **`1.15 × px`** 的行高将字形在行盒内垂直居中。  
要在高为 `H`、顶边为 `Y` 的按钮内精准垂直居中显示字号为 `px` 的文字，直接套用公式：

```lua
local text_y = Y + (H - px * 1.15) / 2
gfx.text(X + W / 2, text_y, "确认", px, true, gfx.G.PAPER, 1)
```

---

## 6. Lua 5.4 API 完整参考（14 个模块）

### 6.0 语言子集与沙盒 `require`

- **已启用标准库**：`_G`（`base`）、`table`、`string`、`math`、`utf8`。
- **已移除/受限项**：
  - 禁用 `io`、`os`、`package`、`debug`、`coroutine`、`dofile`、`loadfile`。
  - `load(chunk [, chunkname [, mode [, env]]])` 被强制锁定为文本模式 `"t"`，禁止加载二进制 Lua 字节码。
- **沙盒 `require(modname)`**：
  - 将点号映射为路径并在当前 `.dap` 的 `payload/` 下加载纯文本源码。例如 `require("lib.fmt")` 读取 `payload/lib/fmt.lua`（对应源码 `src/lib/fmt.lua`）。
  - 模块名仅允许 `[A-Za-z0-9_.-]`，长度 ≤ 96，单文件 ≤ 128 KiB，带结果缓存与循环引用检测。

---

### 6.1 `gfx` — 墨水屏绘图与刷新

| 函数签名 | 返回值 | 说明 |
| --- | --- | --- |
| `gfx.size()` | `w, h` | 当前应用可用逻辑画布宽高（受横竖屏与 `sys.keys_visible` 影响） |
| `gfx.clear([gray])` | — | 用指定灰度清屏，默认 `gfx.G.PAPER` |
| `gfx.fill(x, y, w, h [, gray])` | — | 填充直角矩形，默认 `gfx.G.INK` |
| `gfx.rrect(x, y, w, h, radius [, gray])` | — | 填充圆角矩形，默认 `gfx.G.SURFACE` |
| `gfx.ring(x, y, w, h, radius [, border_w [, gray]])` | — | 圆角矩形描边，`border_w` 默认 `2.0`，`gray` 默认 `gfx.G.INK` |
| `gfx.circle(cx, cy, r [, gray])` | — | 填充实心圆，默认 `gfx.G.INK` |
| `gfx.line(x0, y0, x1, y1 [, width [, gray]])` | — | 绘制线段，`width` 默认 `2.0`，`gray` 默认 `gfx.G.INK` |
| `gfx.text(x, y, str [, px [, bold [, gray [, align [, max_w]]]]])` | — | 绘制单行文字。`px` 默认 `28`（范围 `10..260`）；`align`: `0` 左 / `1` 中 / `2` 右；指定 `max_w > 0` 时超宽自动截断加省略号 |
| `gfx.text_w(str [, px [, bold]])` | `width` | 测量单行文字像素宽度 |
| `gfx.text_lines(x, y, max_w, str [, px [, bold [, gray [, max_lines [, align [, byte_off [, line_h]]]]]]])` | `lines, next_byte_off` | 自动换行绘制多行文本（保留 `\n` 分段）。`byte_off` 为 1-based 字节偏移实现零拷贝续排；`line_h` 为行高像素（`0` 为默认） |
| `gfx.measure_lines(max_w, str [, px [, bold [, max_lines [, byte_off]]]])` | `lines, next_byte_off` | 仅测量不绘制，用于长文本精准分页 |
| `gfx.icon(name, x, y [, size [, stroke_w [, gray]]])` | — | 绘制内置矢量图标。`size` 默认 `28`，`stroke_w` 默认 `2.2`，`gray` 默认 `gfx.G.INK` |
| `gfx.image(rel_path, x, y, w, h [, fit])` | `ok, iw_or_err [, ih]` | 解码并绘制沙盒 `data/` 中的 JPEG/PNG 图片（带 4×4 Bayer 抖动与 4 槽位 ≤64 KB PSRAM 缓存，零 Lua 堆占用）。`fit` 支持 `"fit"`（默认，完整居中）或 `"fill"` / `"cover"`（裁切铺满） |
| `gfx.qr(x, y, size, text [, fg [, bg]])` | `ok` | 绘制带 2 模块静音白边的二维码，`size >= 42`，适合扫码登录/配对链接 |
| `gfx.flush([mode [, x, y, w, h]])` | — | 预约刷新。`mode`: `"page"` / `"fast"` / `"diff"` / `"full"` / `"gray"`；可选脏矩形 |
| `gfx.du(x, y, w, h, black)` | — | 低延迟连续 DU 涂鸦打点（不触发 `on_draw`，每轮主循环只推 1 相，队列容量 64 条） |
| `gfx.du_end(x, y, w, h)` | — | 结束连续 DU 涂鸦并登记包围盒，抬手闲置 700 ms 后自动快灰阶收尾消除残影 |

#### 全部 33 个内置矢量图标名（`gfx.icon` 与 `sys.keys` 共用）

`"home"`、`"info"`、`"back"`、`"ret"`、`"refresh"`、`"plus"`、`"minus"`、`"check"`、`"x"`、`"trash"`、`"clock"`、`"timer"`、`"bell"`、`"wifi"`、`"image"`、`"apps"`、`"chev"`、`"reset"`、`"play"`、`"star"`、`"mark"`、`"quote"`、`"pen"`、`"moon"`、`"sun"`、`"rotate"`、`"bolt"`、`"swap"`、`"power"`、`"lock"`、`"first"`、`"last"`、`"sliders"`。

---

### 6.2 `sys` — 系统状态、定时器、音效与硬件控制

#### 版本、能力与内存自省

| 函数签名 | 返回值 | 说明 |
| --- | --- | --- |
| `sys.api_version()` | `1` | SDK API 版本号 |
| `sys.os_version()` | `string` | 固件版本号（如 `"1.0.8"`） |
| `sys.caps()` | `table` | 能力自省表：`{ api_version, net_request, net_headers, net_concurrent=4, fs_stream, fs_asset_ro, kv, crypto, library, reader_progress, koreader_hash, ui_input, multi_timer, orientation, vswipe, ble, require, zip, follow_redirects, qr }` |
| `sys.app_info()` | `table` | 当前应用元信息：`{ id, name, version, from_sd, signed, capabilities = { ... } }` |
| `sys.mem()` | `table` | Lua 堆实时统计（字节）：`{ used, peak, limit, free }` |

#### 时钟、电量、主题、语言与阅读统计

| 函数签名 | 返回值 | 说明 |
| --- | --- | --- |
| `sys.millis()` | `int` | 系统开机以来的单调递增毫秒数 |
| `sys.time()` | `table` | 本地时间：`{ year, month, day, hour, min, sec, wday, unix, ok }`（`wday`: 0=周日..6=周六） |
| `sys.battery()` | `pct, charging` | 电量百分比（`0..100`）与是否插 USB 充电（`bool`） |
| `sys.dark()` | `bool` | 当前系统是否开启深色模式 |
| `sys.lang()` | `string` | 系统语言代码：`"zh-CN"` / `"zh-TW"` / `"zh-HK"` / `"en"` / `"ja"` / `"ko"` / `"vi"` / `"ru"` / `"es"` / `"fr"` / `"de"` |
| `sys.tr(zh_str)` | `string` | 查询系统内置多语言翻译词条，未命中返回原文 |
| `sys.read_stats()` | `table` | 实时阅读统计：`{ book_count, has_book, title, author, chapter, chapter_idx, chapters, pct, today_min, goal_min, goal_pct, session_min, streak, month_min, month_days }` |

#### 多定时器（共 8 槽位：`0..7`，最小间隔 100 ms）

| 函数签名 | 返回值 | 说明 |
| --- | --- | --- |
| `sys.timer_start(ms [, repeat])` | `id` 或 `nil, "timer_limit"` | 从槽位 `1..7` 分配一个定时器。`repeat` 默认 **`true`**（周期触发）；传 `false` 为单次触发 |
| `sys.timer_cancel(id)` | `bool` | 取消指定 `id`（`0..7`）的定时器 |
| `sys.timer_clear()` | — | 清除全部 8 个定时器 |
| `sys.set_timer(ms)` | — | 兼容旧写法：固定操作 0 号槽周期定时器，`ms <= 0` 停止 |

#### 音效、交互、方向、电源与日志

| 函数签名 | 返回值 | 说明 |
| --- | --- | --- |
| `sys.beep([freq [, dur_ms]])` | — | 蜂鸣器发声，`freq` `200..8000` Hz（默认 2000），`dur_ms` `10..1500` ms（默认 100） |
| `sys.chime()` | — | 播放系统默认提示铃声片段 |
| `sys.tick()` | — | 播放极轻的按键触控软滴答声 |
| `sys.beep_stop()` | — | 立即停止当前应用触发的蜂鸣声（不影响正在响铃的系统闹钟） |
| `sys.toast(msg)` | — | 弹出系统底部提示条（2.2 秒后自动收起） |
| `sys.exit()` | — | 主动退出应用，返回应用页 |
| `sys.keys(left, right)` / `sys.keys(visible)` | — | 设左右两颗屏下键的标签文字或内置图标名（传 `nil`/`""` 隐藏单侧，中键固定为「首页」）；单参传布尔值等同于 `sys.keys_visible(visible)` |
| `sys.keys_visible([on])` | `bool` | 查询或切换三键标签显隐；隐藏后释放 34 px 边缘画布并触发整屏重绘 |
| `sys.orientation()` | `table` | 返回 `{ land, flip, w, h }` |
| `sys.set_orientation(land [, flip])` | `bool` | 临时切换应用内横竖屏方向（**退出应用时自动还原用户原方向**） |
| `sys.drag_mode(on)` | — | 开启/关闭 `on_touch("move", x, y)` 连续拖动事件 |
| `sys.ble_capture([on])` | `bool` | 查询或开启蓝牙翻页器接管（开启后转发至 `on_ble("prev"|"next")`） |
| `sys.keep_awake(on)` | — | 设为 `true` 时阻止自动锁屏（适合番茄钟、翻页钟、棋盘等；注意耗电） |
| `sys.doze(on)` | — | 设为 `true` 且存在活跃定时器、无在途网络时，空闲一段时间后允许宿主浅睡到下次定时器唤醒（极大省电，期间按电源键触发 `on_wake()`） |
| `sys.wifi_status()` | `connected, ssid, wifi_on` | 查询当前 Wi-Fi 连接态、SSID 与射频开关状态 |
| `sys.wifi_ensure()` | — | 声明应用需要联网，若 Wi-Fi 未开启则由系统自动拉起并回连已保存网络 |
| `sys.open_wifi()` | — | 关闭当前应用并跳转到系统 Wi-Fi 设置页 |
| `sys.log(msg)` | — | 写入 4 KiB 应用环形日志缓冲（附带毫秒时间戳） |
| `sys.logs()` | `string` | 读取全部已记录的环形日志文本 |

---

### 6.3 `fs` — 沙盒文件与包内只读资源

所有读写路径均为**相对路径**，严格映射至 `/sdcard/apps/data/<appId>/<rel>`（禁止 `/` 开头、`\` 或 `..` 穿越，路径 ≤ 96 字节）。

| 函数签名 | 返回值 | 说明 |
| --- | --- | --- |
| `fs.read(rel)` | `data` 或 `nil, err` | 一次性读取沙盒文件（上限 **256 KiB**） |
| `fs.write(rel, data)` | `ok [, err]` | 原子写文件（写 `.tmp` 再 `rename`，上限 **256 KiB**，自动创建父目录） |
| `fs.exists(rel)` | `bool` | 判断文件或目录是否存在 |
| `fs.remove(rel)` | `bool` | 删除沙盒内文件 |
| `fs.list([sub])` | `table` | 列出目录下文件名数组（跳过点文件，最多 64 项） |
| `fs.stat(rel)` | `{ size, is_dir, mtime }` 或 `nil` | 获取文件/目录元信息 |
| `fs.mkdir(rel)` | `ok [, err]` | 递归创建目录 |
| `fs.rename(old_rel, new_rel)` | `ok [, err]` | 移动/重命名沙盒内文件 |
| `fs.read_chunk(rel, offset, len)` | `data` 或 `nil, err` | 流式按偏移读取大文件（单次上限 **64 KiB**，适合省内存读长文本/大资源） |
| `fs.write_chunk(rel, offset, data [, truncate])` | `written` 或 `nil, err` | 流式写入（单次上限 **64 KiB**；`offset = -1` 追加写入；`truncate = true` 清空重写） |
| `fs.readdir([sub [, cursor [, limit]]])` | `entries, next_cursor` | 分页列目录（`limit` 默认 64、最大 128），每项 `{ name, size, is_dir }` |
| `fs.read_asset(rel)` | `data` 或 `nil, err` | 读取 `.dap` 包内 `payload/<rel>` 只读资源（上限 **128 KiB**，支持省略或带 `payload/` 前缀） |

---

### 6.4 `kv` — 原子键值存储

适合保存设置项、登录凭证、进度状态，底层原子落盘至 `/sdcard/apps/data/<appId>/.kv.json`（带 `fsync` + `rename` 掉电保护，总文件上限 **64 KiB**）：

| 函数签名 | 返回值 | 说明 |
| --- | --- | --- |
| `kv.get(key [, default])` | `val` | 读取键值，不存在或为 `null` 时返回 `default`（默认 `nil`） |
| `kv.set(key, value)` | `ok [, err]` | 写入 `string` / `number` / `boolean` / `table`；传 `nil` 等价删除 |
| `kv.delete(key)` | `ok [, err]` | 删除指定键 |
| `kv.keys()` | `table` | 返回全部键名字符串数组 |
| `kv.clear()` | `ok [, err]` | 清空全部键值 |

---

### 6.5 `json` — JSON 编解码

基于 C 层 `cJSON` 实现（最大嵌套深度 16 层，带 GC 托管防 OOM 泄漏）：

| 函数签名 | 返回值 | 说明 |
| --- | --- | --- |
| `json.decode(str)` | `val` 或 `nil, "invalid_json"` | 解析 JSON 字符串为 Lua table/基础类型 |
| `json.encode(val)` | `str` 或 `nil` | 序列化为紧凑 JSON 字符串（连续 `1..N` 整数键表编码为数组，其余为对象） |

---

### 6.6 `net` — 异步 HTTP / HTTPS 网络

网络任务运行在独立 PSRAM 栈后台线程（Core 1），绝不阻塞 UI 刷新，最多 **4 个并发槽位**。传输期间系统自动引用计数关闭 Wi-Fi 省电以提升吞吐，全部完成后自动恢复。

| 函数签名 | 返回值 | 说明 |
| --- | --- | --- |
| `net.request(opts)` | `req_id` 或 `nil, err` | 发起全方法异步请求（见下表参数） |
| `net.get(url [, opts])` | `req_id` 或 `nil, err` | `GET` 便捷封装 |
| `net.download(url, save_to [, opts])` | `req_id` 或 `nil, err` | 流式下载落盘便捷封装（写 `.part` 后原子 `rename`，最大 **8 MiB**，不占 Lua 堆） |
| `net.status([req_id])` | `table` 或 `"pending"/"done"/nil` | 无参返回 `{ wifi_on, connected, ssid, level, active, max_slots }`；传 `req_id` 返回单请求状态 |
| `net.busy()` | `bool` | 是否有活跃请求 |
| `net.active()` | `int` | 当前活跃请求数（`0..4`） |
| `net.cancel([req_id])` | — | 取消指定请求或全部请求 |
| `net.wifi_ensure()` / `net.open_wifi()` | — | 同 `sys.wifi_ensure()` / `sys.open_wifi()` |

#### `net.request(opts)` 参数说明

| 字段 | 类型 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `url` | string | 必填 | `http://` 或 `https://`，长度 < 1024 字节 |
| `method` | string | `"GET"` | 支持 `"GET"` / `"POST"` / `"PUT"` / `"PATCH"` / `"DELETE"` / `"HEAD"` |
| `headers` | table | — | 最多 **12** 条，单值最长 **4 KiB**、总计 **6 KiB**（自动支持长 `Cookie` / `Authorization`） |
| `body` | string | — | 请求体，最大 **64 KiB** |
| `save_to` | string | — | 沙盒相对路径；设置后转为流式下载（上限 **8 MiB**） |
| `max_bytes` | int | `131072` | 内存响应上限（最大 `262144`，即 256 KiB） |
| `timeout_ms` | int | `15000` | 超时毫秒（`1000..60000`） |
| `follow_redirects` | bool | `true` | 设为 `false` 可直接捕获 `302` 的 `location` 与 `set-cookie` |
| `max_redirects` | int | `4` | 最大重定向次数（`0..8`） |
| `ua` | string | `"Lumi-Lua/1.0"` | 自定义 `User-Agent`（≤63 字节） |
| `insecure` | bool | `false` | 默认使用系统内置根证书校验 HTTPS；仅在连接内网自签名服务时设为 `true` |

> **自动 gzip 处理**：请求默认携带 `Accept-Encoding: identity`；若服务端仍强制返回 gzip 内存响应，固件会在 PSRAM 中自动流式解压（受 `max_bytes` 防爆限制）。

#### `on_net(req_id, ok, status, payload, headers)` 回调详解

- `req_id`：与 `net.request/get/download` 返回的整数 ID 对应。
- `ok`：`true` 表示传输成功且状态码为 `2xx`；`false` 表示网络错误、超时、取消或非 `2xx` 状态码。
- `status`：HTTP 状态码（如 `200`、`302`、`401`、`404`；连接未建立时为 `0`）。
- `payload`：
  - 下载模式成功时：返回沙盒相对路径 `save_to`。
  - 内存请求时：**无论 `2xx` 还是 `4xx/5xx`，只要服务端返回了正文都会完整透传**（方便解析 REST 错误 JSON）；底层连接失败时返回错误码字符串（如 `"connect_fail"`、`"no_wifi"`、`"too_large"`、`"canceled"`）。
- `headers`：小写键表，保留最多 9 个常用响应头：`content-type`、`content-length`、`content-encoding`、`etag`、`last-modified`、`location`、`retry-after`、`set-cookie`、`content-range`。若服务端返回多条 `Set-Cookie`，会以换行符 `\n` 无损拼接（上限 4 KiB），可用 `for c in (headers["set-cookie"] or ""):gmatch("[^\n]+") do ... end` 逐条解析。

---

### 6.7 `crypto` — 哈希与编解码

| 函数签名 | 返回值 | 说明 |
| --- | --- | --- |
| `crypto.md5(str)` | `string` | 32 位小写十六进制 MD5 |
| `crypto.sha256(str)` | `string` | 64 位小写十六进制 SHA-256 |
| `crypto.base64_encode(str)` | `string` 或 `nil, err` | 标准 Base64 编码（输入 ≤ 128 KiB） |
| `crypto.base64_decode(str)` | `string` 或 `nil, err` | 兼容标准与 URL-Safe Base64 解码 |
| `crypto.url_encode(str)` | `string` 或 `nil, err` | RFC 3986 百分号编码 |
| `crypto.url_decode(str [, plus_as_space])` | `string` 或 `nil, err` | URL 解码，`plus_as_space` 为 `true` 时将 `+` 转为空格 |

---

### 6.8 `library` — 书库查询、指纹与入库

| 函数签名 | 返回值 | 说明 |
| --- | --- | --- |
| `library.count()` | `int` | 书库总书数（`0..2048`） |
| `library.current()` | `book_id` 或 `nil` | 当前在读书籍的 `0-based` ID |
| `library.get(book_id)` | `table` 或 `nil` | 书籍对象：`{ id, title, author, file, format, size, pct, chapter, chapters, byte_off, order, fav, has_pos }` |
| `library.list([offset [, limit]])` | `table` | 分页返回书籍数组（默认 `offset=0, limit=50`，`limit` 最大 `100`） |
| `library.find_by_file(filename)` | `book_id` 或 `nil` | 不区分大小写按文件名查找 |
| `library.hash(book_id [, algo])` | `hex` 或 `nil, err` | 计算书文件哈希。`algo`: `"koreader"`（默认，**精确实现 KOReader `util.partialMD5`**，直接兼容 kosync）、`"md5"`、`"sha256"`（整文件上限 64 MiB） |
| `library.import_book(sandbox_rel [, dest_name])` | `ok, book_id_or_err` | 将沙盒内电子书（支持 `.epub`/`.txt`/`.mobi`/`.azw3`/`.fb2`/`.cbz`）原子导入 `/sdcard/books/` 并立即重扫书库 |

---

### 6.9 `reader` — 阅读进度、书签与开书

| 函数签名 | 返回值 | 说明 |
| --- | --- | --- |
| `reader.get_progress([book_id])` | `table` 或 `nil` | 默认取当前书，返回 `{ book_id, pct, percentage, chapter, chapters, byte_off, file_size, has_pos }` |
| `reader.set_progress(book_id, opts)` | `ok [, err]` | 同步更新内存与 NVS 持久进度。`opts` 支持 `pct`（`0..100`）、`percentage`（`0.0..1.0`）、`chapter`、`byte_off`；仅传百分比时自动按总章数估算目标章 |
| `reader.open(book_id)` | `bool` | 关闭当前应用并直接用系统原生阅读器打开该书 |
| `reader.bookmarks([book_id])` | `table` | 返回书签数组（不传则返全库），每项 `{ book_id, chapter, frac, text }` |

---

### 6.10 `quotes` — 系统书摘管理

| 函数签名 | 返回值 | 说明 |
| --- | --- | --- |
| `quotes.count()` | `int` | 系统书摘总数 |
| `quotes.list()` | `table` | 书摘数组，每项 `{ index, text, book, chapter, book_hash, created_at }`（`index` 为 0-based） |
| `quotes.delete(index)` | `bool` | 删除指定 `index` 的书摘并同步卡上摘录文件 |
| `quotes.open(index)` | `bool` | 关闭当前应用并直接打开该书摘所属书籍的对应位置 |

---

### 6.11 `alarm` — 系统闹钟管理

| 函数签名 | 返回值 | 说明 |
| --- | --- | --- |
| `alarm.list()` | `table` | 闹钟数组，每项 `{ id, enabled, hour, min, repeat_mask, label }`（`repeat_mask` bit0..bit6 对应周日..周六，`0` 表示单次） |
| `alarm.add(hour, min [, repeat_mask [, label]])` | `id` 或 `nil` | 新增系统闹钟（同步写入硬件 PMU RTC，关机/浅睡也能准时唤醒） |
| `alarm.update(id, enabled, hour, min [, repeat_mask [, label]])` | `bool` | 修改闹钟 |
| `alarm.remove(id)` | `bool` | 删除闹钟 |
| `alarm.next()` | `sec, hour, min, label` 或 `nil` | 查询距下一次响铃的剩余秒数及闹钟信息 |
| `alarm.tone_hz()` / `alarm.set_tone_hz(hz)` | `int` / — | 读写闹钟提示音主频 |
| `alarm.ring()` / `alarm.set_ring(ring_id)` | `int` / — | 读写闹钟预设铃声编号 |

---

### 6.12 `lock` — 自定义锁屏与动态覆盖层

DAP 应用可以通过三种方式定制设备锁屏（自动切换至系统锁屏样式「应用壁纸」），即使应用已关闭，锁屏时依然生效：

| 函数签名 | 返回值 | 说明 |
| --- | --- | --- |
| `lock.status()` | `table` | `{ active, style, exists, has_image, has_canvas, has_overlay, owner, source, rev }` |
| `lock.set_image(rel_path [, opts])` | `ok [, err]` | 将沙盒内 JPEG/PNG（≤ 8 MiB）设为锁屏底图。`opts`: `{ activate = true, clear_overlay = false }` |
| `lock.capture([opts])` | `ok [, err]` | 抓取当前应用画面作为 4bpp 锁屏底图（深色模式下自动还原正色，零额外 PSRAM）。`opts` 同上 |
| `lock.set_overlay(spec_or_json [, opts])` | `ok [, err]` | 设置声明式动态覆盖层（Lua table 或 JSON 字符串，≤ 16 KiB），**每次锁屏时由系统原生实时渲染动态数据**，无需启动 Lua 虚拟机！ |
| `lock.clear([what])` | `bool` | 清除自定义锁屏。`what`: `"all"`（默认）/ `"image"` / `"overlay"`；清空后自动恢复用户之前的原生锁屏样式 |

#### 声明式锁屏覆盖层（`lock.set_overlay`）JSON 协议

顶层字段：
- `base`（可选）：底图来源，支持 `"auto"`（默认，优先应用导出图/画布，否则白底）、`"image"`、`"canvas"`、`"paper"`、`"ink"`、`"title"`、`"cover"`、`"shelf"`、`"wall"`、`"read"`。
- `hide_wake_tab`（可选 bool）：是否隐藏右侧锁屏小锁标。
- `quotes`（可选字符串数组，最多 64 条）与 `quote_mode`（`"seq"` 顺序轮换 / `"daily"` 按日固定 / `"random"` 每次真锁屏随机）。
- `items`（元素数组，最多 **24** 项）：支持 `unit: "pct"`（按画布百分比 `0..100` 定位，否则为像素）。

支持的元素 `type`：
- `"rect"` / `"rrect"` / `"fill"`：`x, y, w, h, r, fill/color, stroke, sw`
- `"circle"`：`x, y, r, fill/color, stroke, sw`
- `"line"`：`x0, y0, x1, y1, w, color`
- `"bar"`：`x, y, w, h, r, bg, fg, border, sw, value`（`value` 可为 `0..100` 数字，或 `"pct"`/`"book"`、`"goal"`、`"battery"` 动态绑定）
- `"icon"`：`name`（同 `gfx.icon` 图标名）, `x, y, size, sw, color`
- `"text"`：`text, x, y, w, size, bold, color, align`（`"left"`/`"center"`/`"right"`）, `max_lines`（`1..8`）, `lh`（行距倍数 `1.0..3.0`）

`text` 支持的实时模板变量（单花括号）：  
`{book}` / `{title}`、`{author}`、`{chapter}`、`{pct}`、`{chapter_idx}`、`{chapters}`、`{book_count}`、`{today_min}`、`{goal_min}`、`{goal_pct}`、`{streak}`、`{month_min}`、`{month_days}`、`{session_min}`、`{battery}`、`{date}`（`YYYY-MM-DD`）、`{md}`（`MM/DD`）、`{weekday}`、`{quote}`、`{dev_name}`、`{owner}`。

> 提示：系统在横屏模式下锁屏也保持正竖屏（`684 × 1216`），覆盖层按竖屏坐标或 `unit: "pct"` 编排即可在所有模式下保持一致美观。

---

### 6.13 `ui` — 系统托管控件

| 函数签名 | 返回值 | 说明 |
| --- | --- | --- |
| `ui.input(opts_or_title)` | `bool` | 调起系统原生多语言全键盘（中/英/符号/密码掩码），结束后触发 `on_input(ok, text)` |

```lua
ui.input({
    title = "输入同步服务器地址",
    value = kv.get("server", "https://sync.koreader.rocks"),
    placeholder = "https://...",
    max_len = 128,     -- 范围 1..190
    password = false,
})
```

---

### 6.14 `zip` — 流式 ZIP / EPUB 打包

| 函数签名 | 返回值 | 说明 |
| --- | --- | --- |
| `zip.pack(out_rel, entries)` | `ok, total_bytes_or_err` | 将 `entries` 流式打包为标准无压缩 `STORE` ZIP 并原子落盘至沙盒 `out_rel`（最多 **256** 条目，单包上限 **16 MiB**） |

每个条目支持两种来源：
- **内存字符串**：`{ name = "mimetype", data = "application/epub+zip" }`
- **沙盒文件流式引用**（C 层 4 KiB 分块算 CRC-32 并写入，**零 Lua 堆开销**）：`{ name = "OEBPS/ch1.xhtml", file = "tmp/ch1.xhtml" }`

---

## 7. 典型实战模式

### 7.1 联网请求 + 软键盘输入 + `kv` 持久化

```lua
local state = { server = "", msg = "点击按键开始同步", req_id = nil }

function on_init()
    state.server = kv.get("server", "https://example.com/api/ping")
    sys.keys("设置地址", "请求")
end

function on_draw()
    local w, h = gfx.size()
    local G = gfx.G
    gfx.clear(G.PAPER)
    gfx.text(32, 36, "联网演示", 34, true, G.INK)
    gfx.text(32, 100, state.server, 22, false, G.MUTED, 0, w - 64)
    gfx.text_lines(32, 160, w - 64, state.msg, 26, false, G.INK, 12)
end

function on_key(key)
    if key == 0 then
        ui.input({ title = "服务器地址", value = state.server, max_len = 160 })
    elseif key == 2 then
        local st = net.status()
        if not st.connected then
            net.wifi_ensure()
            state.msg = "正在连接 Wi-Fi，请稍候..."
            gfx.flush("fast")
            return
        end
        local id, err = net.request({
            url = state.server,
            method = "GET",
            headers = { ["Accept"] = "application/json" },
            timeout_ms = 12000,
        })
        if id then
            state.req_id = id
            state.msg = "请求中 (#" .. id .. ")..."
        else
            state.msg = "发起失败: " .. tostring(err)
        end
        gfx.flush("fast")
    end
end

function on_input(ok, text)
    if ok and #text > 0 then
        state.server = text
        kv.set("server", text)
        gfx.flush("page")
    end
end

function on_net(req_id, ok, status, payload, headers)
    if req_id ~= state.req_id then return end
    state.req_id = nil
    if ok then
        local obj = json.decode(payload)
        state.msg = obj and ("成功: " .. tostring(obj.message or payload)) or payload
    else
        state.msg = string.format("失败 (HTTP %d): %s", status, tostring(payload))
    end
    gfx.flush("page")
end
```

### 7.2 拼装标准 EPUB 并一键导入原生阅读器

适用于在线书源、RSS 期刊、新闻日报等应用——将排版和翻页交给 Read Pico 原生阅读器，体验最佳：

```lua
local function publish_daily_epub(title, body_xhtml)
    fs.write("tmp/ch1.xhtml", body_xhtml)
    local ok, res = zip.pack("tmp/daily.epub", {
        { name = "mimetype", data = "application/epub+zip" },
        { name = "META-INF/container.xml", data =
            '<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
            .. '<rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>' },
        { name = "OEBPS/content.opf", data =
            '<?xml version="1.0" encoding="utf-8"?><package xmlns="http://www.idpf.org/2007/opf" version="2.0" unique-identifier="id">'
            .. '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>' .. title .. '</dc:title></metadata>'
            .. '<manifest><item id="c1" href="ch1.xhtml" media-type="application/xhtml+xml"/></manifest>'
            .. '<spine><itemref idref="c1"/></spine></package>' },
        { name = "OEBPS/ch1.xhtml", file = "tmp/ch1.xhtml" },
    })
    if not ok then
        sys.toast("打包失败: " .. tostring(res))
        return
    end
    local imp_ok, book_id = library.import_book("tmp/daily.epub", "daily.epub")
    if imp_ok and book_id then
        reader.open(book_id) -- 直接跳转至原生阅读器打开
    end
end
```

### 7.3 设置动态阅读统计锁屏（`lock.set_overlay`）

```lua
lock.set_overlay({
    base = "paper",
    quote_mode = "seq",
    quotes = {
        "读书破万卷，下笔如有神。",
        "Stay hungry, stay foolish.",
        "不积跬步，无以至千里。"
    },
    items = {
        { type = "text", text = "{date}  {weekday}", x = 48, y = 72, w = 588, size = 28, color = 87 },
        { type = "line", x0 = 48, y0 = 124, x1 = 636, y1 = 124, w = 2, color = 187 },
        { type = "text", text = "正在阅读：《{book}》", x = 48, y = 160, w = 588, size = 34, bold = true, max_lines = 2 },
        { type = "bar", x = 48, y = 264, w = 588, h = 14, value = "pct", bg = 204, fg = 13 },
        { type = "text", text = "进度 {pct}% · 连续阅读 {streak} 天 · 今日 {today_min} 分钟", x = 48, y = 296, w = 588, size = 24, color = 87 },
        { type = "rrect", x = 48, y = 920, w = 588, h = 200, r = 24, fill = 204 },
        { type = "text", text = "{quote}", x = 80, y = 960, w = 524, size = 28, max_lines = 4, align = "center" },
    }
}, { activate = true })
sys.toast("已设为锁屏样式")
```

---

## 8. 性能、省电与发布前自检

### 8.1 内存控制（384 KiB Lua 堆最佳实践）

- **避免大字符串拼接**：不要用 `s = s .. chunk` 在循环里拼接几十 KB 文本，改用 `table.concat(parts)` 或直接用 `fs.write_chunk` 流式落盘。
- **大文件绝不整读入 Lua**：
  - 图片展示用 `gfx.image(rel, ...)`（C 层借用系统预留缓冲解码，不耗 Lua 堆）。
  - 网络大文件用 `net.download(url, save_to)`，不要用 `net.get`。
  - 打包大文件用 `zip.pack` 的 `{ file = "..." }` 模式。
- **及时释放引用**：解析完大 JSON 后把临时字符串置 `nil`，必要时在切换页面时调用一次 `collectgarbage("collect")`，开发期可用 `sys.mem()` 观察 `peak`（建议常驻控制在 `220 KiB` 以内，留足峰值余量）。

### 8.2 续航与省电建议

- **时钟/看板/倒计时类应用**：务必开启 `sys.doze(true)` 并使用合理定时器周期（如每 60,000 ms 刷一次分钟），系统会在两次刷新之间自动浅睡，续航可提升数倍；切勿无必要地开 100 ms 高频空跑定时器。
- **按需使用 `sys.keep_awake(true)`**：仅在番茄钟计时、棋局对弈等确实不能锁屏的场景开启，结束后及时 `sys.keep_awake(false)`。
- **按需联网**：只有真正发起网络请求时才调用 `net.wifi_ensure()`；无网络需求的应用不要调用，避免唤醒 Wi-Fi 射频增加功耗。

### 8.3 常见问题排查

| 现象 / 错误码 | 原因与解决办法 |
| --- | --- |
| 放进 `/sdcard/apps/` 后应用页看不到 | 检查文件名是否以 `.dap` 结尾、是否为无压缩 `STORE` ZIP、`manifest.json` 是否包含 `read_0`（`series:"read", model:"read_0", edition:1`），以及应用总数是否已达 32 上限 |
| 点击图标弹出「应用来源未知」 | 未签名的本地开发包需在 **设置 → 未知来源应用** 中开启允许开关 |
| 报错 `script timeout` | 单次回调运行超过 2.5 秒：检查死循环，或把密集计算拆到多轮 `on_timer` 中分片执行 |
| 报错 `not enough memory` | 超出 384 KiB Lua 堆上限：用 `sys.mem()` 定位内存大户，改用流式 `fs.read_chunk` / `net.download` / `gfx.image` |
| `net.request` 返回 `nil, "no_wifi"` | 当前未连接 Wi-Fi：先调用 `net.wifi_ensure()` 并在 `on_wifi(true, ssid)` 回调中自动重试 |
| 报错 `bad_path` | 传入了绝对路径（`/` 开头）、反斜杠 `\`、`..` 穿越或路径超过 96 字节 |
| 倒置横屏下布局感觉被遮挡 | 请确保使用 `gfx.size()` 动态获取宽高，不要写死 `684`/`1216`；切勿自行叠加左侧 34 px 偏移（运行时已自动处理） |

### 8.4 发布前自检清单

- [ ] `python3 tools/pack_dap.py <app_dir>` 打包零报错，且确认无多余临时文件打入 `payload/`。
- [ ] `manifest.json` 三语名称（`zh-Hans-CN` / `zh-Hant-TW` / `en-US`）完整，切换系统语言显示正确。
- [ ] `src/icons/read_0.png` 在浅色与深色模式下均清晰可辨。
- [ ] 分别在**正竖屏、倒置竖屏、正横屏、倒置横屏**四种方向实机验证排版与点击命中无错位。
- [ ] 开启系统**深色模式**检查文字与自定义图形对比度。
- [ ] 用 `sys.mem()` 检查连续操作 5 分钟无内存泄漏，峰值留有足够余量。
- [ ] 断开 Wi-Fi 与拔插状态下的错误提示友好，不会卡死或白屏。
- [ ] 未声明或未保存用户数据时不会崩溃，按物理中键可随时顺畅返回首页。
