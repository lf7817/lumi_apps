# lumi_apps

面向小纸 Pico（Lumi）墨水屏设备的第三方 Lua 应用集合。

`lumi_apps` 用来集中维护可在 Lumi 上运行的 Lua 应用，同时整理固件分析结果、开发指引和辅助工具。当前应用集合里只有 **2048** 一个应用，后续新增应用会继续放在 `apps/` 下。

> **免责声明**
>
> 本项目是非官方社区项目，仅用于学习、研究、互操作和开发交流，与 Lumi / 小纸 Pico 的设备厂商及固件权利人不存在隶属、授权、合作或认可关系。仓库中的接口说明、分析结论和示例来自个人对自备固件的分析、互操作研究及实机测试，不代表官方文档，也不保证完整、准确或持续有效。
>
> 本仓库不包含官方固件镜像、从固件解密得到的完整内置应用源码或其他受版权保护的原始固件资源。相关名称、商标、固件及内置应用的权利归其各自权利人所有，本项目不对其主张任何权利。
>
> 如果你是本项目涉及内容的权利人或授权代表，认为仓库中的文字、代码或工具侵犯了你的合法权益，或你不希望相关内容被公开，请通过本仓库的 Issue 或 GitHub 账号 [`@lf7817`](https://github.com/lf7817) 联系维护者。收到通知后，我们会尽快核实并删除、修改或停止分发相关内容。
>
> 使用者应自行确认获取和使用固件、分析资料及相关代码的合法性，并遵守所在地法律、设备条款和第三方许可。本项目按“现状”提供，不对使用后果作任何明示或默示担保。

## 应用列表

| 应用 | 状态 | 下载 | 说明 |
| --- | --- | --- | --- |
| [`2048`](apps/2048/) | 可用 | [ZIP](https://lf7817.github.io/lumi_apps/downloads/2048.zip) | 支持 3×3 / 4×4 / 5×5 的数字合成游戏 |

每个 `apps/<应用ID>/` 目录就是一个可独立复制到 TF 卡的应用；新增应用时沿用相同结构即可。

下载包顶层已包含应用 ID 目录（例如 `2048/main.lua`），解压到 TF 卡的 `apps/` 目录即可；压缩包不包含运行时 `data/` 与隐藏文件。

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
    simulator_web/        # Bun + TypeScript 静态网页模拟器
    unpack_lmc.py         # 内置 LMC1 Lua 应用解包工具
```

| 路径 | 内容 |
| --- | --- |
| [`apps/`](apps/) | 应用集合；每个子目录是一个 Lua 应用，目录名即应用 ID |
| [`docs/lumi-lua-apps.md`](docs/lumi-lua-apps.md) | 开发指引：接口、生命周期、布局、手势、刷新、声音、Wi-Fi 联网、LMC1 等 |
| [`tools/simulator.py`](tools/simulator.py) | 本地 Lua 预览器：用真实 Lua 运行时驱动浏览器设备壳，可模拟触摸、手势、横竖屏、存档、自动重载和 ZIP 下载 |
| [`tools/simulator_web/`](tools/simulator_web/) | 可在浏览器和静态托管平台运行的 TypeScript 模拟器；Lua 5.4 WASM 运行在 Web Worker 中，每个标签页使用独立会话 |
| [`tools/unpack_lmc.py`](tools/unpack_lmc.py) | 扫描并从固件镜像中解密内置 `LMC1` Lua 源码 |

## 当前应用：2048

<img src="apps/2048/icon.png" width="144" alt="2048 应用图标">

### 特性

- 3×3、4×4、5×5 三种棋盘，最高分、最大方块、局数与达成次数按尺寸分别统计
- 首页、游戏、设置、最高记录、玩法说明的卡片式子页面结构
- 去掉屏幕方向键，改为全屏滑动操作；同时处理系统手势与触摸回退，并做 120ms 去重
- 本局用时会在进入菜单、设置、胜利/结束提示时暂停，返回棋盘后继续累计
- 新局确认、棋盘尺寸切换确认、撤销（最多 20 步，结束后也可撤销）、自动保存
- 设置项：棋盘尺寸、新局确认、滑动提示、自动保存、应用提示音
- 达成 2048 后可继续挑战，无解时显示结束提示；最高记录与当前局面自动保存
- 参考内置五子棋实现电子墨水局部刷新，每 30 步完整刷新一次清残影
- 界面以 540×960 为设计基准，按 `gfx.size()` 自动等比缩放，适配 684×1216 真机与 34px 系统软键栏（可视 684×1182 / 1182×684）
- 普通点击、滑动、页面切换和每 10 秒计时刷新不额外播放系统点击音；仅在胜负结算时按“应用提示音”开关播放提示音
- 自定义应用图标

> 设置里的“应用提示音”只控制本应用的胜负提示音；固件自带的系统触控音、系统点击音和全局音量不受它控制。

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

- 首页：开始 / 继续游戏，或进入最高记录、玩法说明、设置；有进度时可从“开始新局”重开
- 游戏界面：在屏幕任意空白处或棋盘上向上下左右滑动，移动并合并方块
- 游戏界面按钮：左上角返回首页，右上角打开设置，底部撤销 / 新局
- 提示层：达成 2048 时可继续挑战或返回首页；本局结束时再来一局或撤销一步
- 首页软键：左键开始 / 继续，右键退出应用
- 游戏软键：左键返回首页，右键撤销 / 继续 / 新局（随状态变化）
- 二级页软键：左键返回上一页，右键回到首页菜单
- 确认弹窗软键：左键取消，右键确定
- 返回统一放在物理左侧按键：竖屏为底部左键，横屏为右侧软键栏下方按键
- 设置：可切换 3×3 / 4×4 / 5×5 棋盘、开关新局确认、滑动提示、自动保存与应用提示音；从首页进入设置切换尺寸只更新棋盘、不自动进入游戏，从游戏内设置切换会直接开始新局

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
- 684×1216 / 1216×684 屏幕与逻辑坐标系、旋转、34px 系统软键栏与视口扣减规则
- 点击、`drag_mode`、系统手势方向与去重
- 绘图 API 和电子墨水局部刷新策略
- 声音接口及固件全局静音限制
- 文件存储、Wi-Fi 联网与异步网络请求、常用模块、应用骨架与排错清单
- 固件 7 个内置应用的实现参考
- `LMC1` 容器格式、解密算法和固件接口附录

### 本地预览（Python 模拟器）

不需要每次改完都拷贝到 TF 卡。模拟器直接在电脑上运行 `apps/<应用ID>/main.lua`，并用浏览器模拟 Lumi 的屏幕、触摸、手势、软键和电子墨水刷新：

```bash
python3 tools/simulator.py --app 2048
```

需要本机有 Lua 5.3/5.4（优先使用系统 `lua5.4`）或 TeX Live 自带的 `texlua`。运行后会打开 `http://127.0.0.1:8765/`，也可以手动打开终端里打印的地址。

- 支持 684×1216 / 1216×684 旋转和 34px 系统软键栏；软键可见时 `gfx.size()` 为竖屏 `684×1182` / 横屏 `1182×684`，隐藏后恢复 `684×1216` / `1216×684`
- 支持 `gfx` 基础绘图、0–255 灰阶、真实 `G` 色值、1.15 倍行高文字排版与局部刷新，以及 `sys` 软键/声音/定时器（含 `sys.tick()` 系统点击音预览）、`fs`/`kv`/`json`/`crypto`/`alarm`/`ui.input`
- 鼠标拖动会同时模拟触摸回退和本机的反向系统手势，可在日志中查看回调方向与去重效果
- 修改 `main.lua` 或 `manifest.json` 后自动重载；应用数据保存在 `.simulator-data/<应用ID>/`，界面中可一键清空
- 应用面板可下载当前应用的 ZIP（本地接口 `/api/download/<应用ID>`），内容与网页版静态下载包一致
- 网络模拟为离线状态：`net.request` 返回 `nil, "no_wifi"`，不会访问外网

常用参数：`--no-open` 不自动开浏览器，`--port 8765` 改端口，`--lua /path/to/lua5.4` 指定解释器，`--apps-dir` / `--data-dir` 改目录。中文字体使用系统字体近似真机的寒蝉端黑体，图标细节、刷新耗时、残影和 Wi-Fi 行为仍以真机为准；发布前仍需在设备上做最终验证。

### 浏览器版（Bun + TypeScript）

`tools/simulator_web/` 是独立的静态网页模拟器，不依赖 Python 服务或本机 Lua。它把同一份 `simulator_runtime.lua` 和 `apps/*` 打包为浏览器资源，Lua 5.4 通过 WebAssembly 运行在 Web Worker 中：

```bash
cd tools/simulator_web
bun install
bun run dev
```

- 每个页面实例都有独立的 Lua 虚拟机、画布和虚拟文件系统；一个访问者的操作不会同步到其他访问者
- 存档写入当前标签页自己的 IndexedDB 命名空间，刷新后保留；普通新标签页从空存档开始，“清空数据”只清当前标签页
- 侧栏品牌区提供 GitHub 仓库入口，点击会在新标签页打开 `lf7817/lumi_apps`
- 应用面板提供“下载应用”按钮；构建时会把每个应用生成为静态 `downloads/<应用ID>.zip`，GitHub Pages 和 Vercel 都无需服务端即可直接下载
- ZIP 保持 TF 卡安装结构（`<应用ID>/main.lua`、`manifest.json`、图标及其他静态文件），排除 `data/` 和隐藏文件，解压到 `/sdcard/apps/` 即可
- 应用源码和图标在构建时从仓库根目录的 `apps/` 生成；修改应用后需要重新构建或重启开发服务器
- 支持与本地 Python 版相同的触摸、反向系统手势、软键、横竖屏、灰阶绘图、局部刷新、声音、`ui.input` 和应用退出
- 联网仍固定为离线模拟；没有本地文件监听和自动重载

常用命令：

```bash
bun run build
bun run preview
bun test
```

部署静态产物（`tools/simulator_web/dist/`）：

- **Vercel**：导入仓库后将 Root Directory 设为 `tools/simulator_web`，并启用 *Include source files outside of the Root Directory in the Build Step*（构建需要读取仓库根目录的 `apps/` 与 `tools/simulator_runtime.lua`）；[`vercel.json`](tools/simulator_web/vercel.json) 已指定 Bun 安装、Vite 构建和 `dist` 输出目录
- **GitHub Pages**：在仓库 Settings → Pages 将 Source 设为 GitHub Actions；[`.github/workflows/simulator-pages.yml`](.github/workflows/simulator-pages.yml) 会运行测试、构建并发布

浏览器版使用 wasmoon 提供的 Lua 5.4 WebAssembly 运行时；最终兼容性仍以设备的 Lua 5.4.7 和真机测试为准。原有 `tools/simulator.py` 保持不变，继续用于需要直接调用本机 Lua、监听本地文件变化的开发场景。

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
- 本地与浏览器模拟器已对齐 684×1216 / 1216×684 屏幕与逻辑坐标系、34px 系统栏对应用视口的扣减、灰阶色值和字宽/字高规则；中文字体、图标细节、刷新耗时、残影和联网行为仍与真机存在差异，发布前仍需实机验证。
- 系统手势在实机上的触发与方向受固件和方向影响；2048 采用系统手势加触摸回退双路径，关键非移动操作仍保留屏幕按钮，发布前需要在真机复核滑动体验。
- 升级固件后，接口地址或行为可能变化，请重新验证。

## 说明

`lumi_apps` 用于学习、互操作和扩展设备上的 Lua 应用能力。请仅使用你有权获取和处理的固件镜像，并遵守设备与原固件相关条款。
