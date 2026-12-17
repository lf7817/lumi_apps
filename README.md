# lumi_apps

面向小纸 Pico（Lumi）墨水屏设备的第三方 Lua 应用集合。

`lumi_apps` 用来集中维护可在 Lumi 上运行的 Lua 应用，同时整理固件逆向结果、开发指引和辅助工具。当前应用集合里只有 **2048** 一个应用，后续新增应用会继续放在 `apps/` 下。

> 本项目为非官方社区项目，与设备厂商无关。固件及内置应用的版权归原权利人所有；仓库不包含官方固件二进制文件。

## 应用列表

| 应用 | 状态 | 说明 |
| --- | --- | --- |
| [`2048`](apps/2048/) | 可用 | 当前集合中的第一个应用，4×4 数字合成游戏 |

每个 `apps/<应用ID>/` 目录就是一个可独立复制到 TF 卡的应用；新增应用时沿用相同结构即可。

## 仓库结构

```text
lumi_apps/
  apps/
    2048/                 # 当前唯一应用
      main.lua
      manifest.json
      icon.png
  docs/
    lumi-lua-apps.md      # Lumi Lua 应用开发指引
  tools/
    simulator.py          # 本地预览服务器
    simulator_runtime.lua # 模拟平台接口的 Lua 运行时
    simulator_ui/         # 浏览器预览界面
    unpack_lmc.py         # 内置 LMC1 Lua 应用解包工具
```

| 路径 | 内容 |
| --- | --- |
| [`apps/`](apps/) | 应用集合；每个子目录是一个 Lua 应用，目录名即应用 ID |
| [`docs/lumi-lua-apps.md`](docs/lumi-lua-apps.md) | 开发指引：接口、生命周期、布局、手势、刷新、声音、Wi-Fi 联网、LMC1 等 |
| [`tools/simulator.py`](tools/simulator.py) | 本地 Lua 预览器：用真实 Lua 运行时驱动浏览器设备壳，可模拟触摸、手势、横竖屏、存档和自动重载 |
| [`tools/unpack_lmc.py`](tools/unpack_lmc.py) | 扫描并从固件镜像中解密内置 `LMC1` Lua 源码 |

## 当前应用：2048

<img src="apps/2048/icon.png" width="144" alt="2048 应用图标">

### 特性

- 标准 4×4 2048 数字合成规则
- 竖屏、横屏自动重新布局
- 竖屏 3×3 大方向键 + 横屏 3×3 九宫格方向键
- 支持滑动操作，带手势回退和 120ms 去重
- 新局、撤销（最多 20 步）
- 自动保存当前局面和最高分
- 达成 2048 后可继续挑战，无解时显示结束提示
- 参考内置五子棋实现电子墨水局部刷新，每 30 步完整刷新一次清残影
- 自定义应用图标

> 游戏结束提示音跟随固件全局“声音”设置。固件没有向 Lua 开放全局静音接口，因此应用内不提供无法控制系统静音的开关。

### 安装

1. 使用 FAT32 或 exFAT 格式化的 microSD 卡。
2. 将整个 `apps/2048/` 目录复制到 TF 卡根目录的 `apps/` 下。
3. 确认路径如下：

```text
/sdcard/apps/2048/main.lua
/sdcard/apps/2048/manifest.json
/sdcard/apps/2048/icon.png
```

4. 插卡、重启设备，在“应用”列表中打开 `2048`。

游戏存档由应用自动写入：

```text
/sdcard/apps/2048/data/save.json
```

### 操作方式

- 棋盘滑动：上下左右滑动合并方块
- 屏幕方向键：四向操作，竖屏和横屏都可用
- “新局 / 撤销”：屏幕按钮
- 左侧软键 `0`：撤销 / 继续 / 新局（随状态变化）
- 右侧软键 `2`：退出应用

## 开发 Lumi Lua 应用

外部应用直接使用明文 Lua 源码，不需要重刷固件，也不需要封装成 `LMC1`。在 `apps/` 下为每个新应用建立独立目录：

```text
apps/
  myapp/
    main.lua
    manifest.json   # 可选
    icon.png        # 可选
```

入口文件在顶层定义 `on_init()`、`on_draw()`、`on_touch()` 等回调。完整开发指引见 [`docs/lumi-lua-apps.md`](docs/lumi-lua-apps.md)，内容涵盖：

- 固件运行模型、应用目录、manifest 限制与图标规格
- 生命周期回调和软键
- 540×960 / 960×540 布局、旋转与安全区
- 点击、`drag_mode`、系统手势方向与去重
- 绘图 API 和电子墨水局部刷新策略
- 声音接口及固件全局静音限制
- 文件存储、Wi-Fi 联网与异步网络请求、常用模块、应用骨架与排错清单
- 固件 7 个内置应用的实现参考
- `LMC1` 容器格式、解密算法和固件接口附录

### 本地预览（模拟器）

不需要每次改完都拷贝到 TF 卡。模拟器直接在电脑上运行 `apps/<应用ID>/main.lua`，并用浏览器模拟 Lumi 的屏幕、触摸、手势、软键和电子墨水刷新：

```bash
python3 tools/simulator.py --app 2048
```

需要本机有 Lua 5.3/5.4（优先使用系统 `lua5.4`）或 TeX Live 自带的 `texlua`。运行后会打开 `http://127.0.0.1:8765/`，也可以手动打开终端里打印的地址。

- 支持 540×960 / 960×540 旋转、`on_touch` / `on_swipe` / `on_vswipe` / `on_key` / `on_timer` / `on_wake` / `on_input` / `on_exit`
- 支持 `gfx` 基础绘图与局部刷新、`sys` 软键/声音/定时器、`fs`/`kv`/`json`/`crypto`/`alarm`/`ui.input`
- 鼠标拖动会同时模拟触摸回退和本机的反向系统手势，可在日志中查看回调方向与去重效果
- 修改 `main.lua` 或 `manifest.json` 后自动重载；应用数据保存在 `.simulator-data/<应用ID>/`，界面中可一键清空
- 网络模拟为离线状态：`net.request` 返回 `nil, "no_wifi"`，不会访问外网

常用参数：`--no-open` 不自动开浏览器，`--port 8765` 改端口，`--lua /path/to/lua5.4` 指定解释器，`--apps-dir` / `--data-dir` 改目录。字体和图标为近似渲染，刷新的真实耗时、残影和 Wi-Fi 行为仍以真机为准；发布前仍需在设备上做最终验证。

## 解包内置 LMC1 应用

`tools/unpack_lmc.py` 可以扫描固件镜像中的 `LMC1` 块，校验并通过内置算法解密为 Lua 源码。

本仓库不提交固件镜像，请使用你自己的 `lumi_ui_read_pico.bin`：

```bash
python3 tools/unpack_lmc.py /path/to/lumi_ui_read_pico.bin -o extracted_lua
```

默认会把通过校验的块输出为 `builtin_01.lua`、`builtin_02.lua` 等文件。

## 已知限制

- 固件没有公开正式的第三方 Lua SDK；本项目的接口资料来自固件 1.0.2 的静态逆向和实机测试。
- 系统全局静音、音量等设置没有暴露给 Lua，应用只能控制自己主动调用的声音接口。
- Lua 不能扫描或配置 Wi-Fi 网络，需先在系统 Wi-Fi 页面完成配网；`net.request` 在未连接时会立即返回 `nil, "no_wifi"`，不会入队或自动重试。
- 本地模拟器用于布局与交互预览；字体、图标、刷新耗时、残影和联网行为与真机存在差异，发布前仍需实机验证。
- 系统手势在实机上的触发与方向受固件和方向影响；关键操作应保留屏幕按钮或方向键。
- 升级固件后，接口地址或行为可能变化，请重新验证。

## 说明

`lumi_apps` 用于学习、互操作和扩展设备上的 Lua 应用能力。请仅使用你有权获取和处理的固件镜像，并遵守设备与原固件相关条款。
