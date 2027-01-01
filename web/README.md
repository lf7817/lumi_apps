# Lumi Apps Web

Lumi Apps 的统一浏览器应用，使用 Bun、Vite、React、TypeScript、TanStack Router、Tailwind CSS 和 Shadcn 构建。站点完全在浏览器运行，并作为静态 SPA 发布到 GitHub Pages。

浏览器运行时不依赖 Python；`dev` 的 DAP 下载端点和 `build` 的下载资源会调用仓库根目录的官方 `tools/pack_dap.py`，因此构建机需要 Python 3。生成后的 `downloads/*.dap` 是普通静态文件，GitHub Pages 运行时不执行 Python。

## Routes

| 路径 | 模块 | 责任 |
| --- | --- | --- |
| `/` | `src/routes/index.tsx` | 暂时重定向到 `/simulator/` |
| `/simulator/` | `src/features/simulator` | Lua 5.4 WASM 模拟器、DAP 预览 |
| `/parking/` | `src/features/parking` | 停车码参数解析与拨号联系页 |

TanStack Router 使用 `src/routes` 下的文件路由。根路由没有视觉外壳，每个顶层页面由一个独立 feature 模块组成并负责自己的布局；模拟器在桌面端保留侧栏加设备区结构，停车页使用独立聚焦布局。`src/shared` 只保留剪贴板等少量无布局依赖的能力，基础控件位于 `src/components/ui`。

## Boundaries

- 只有模拟器 feature 可以导入 `virtual:lumi-*`、worker、wasmoon、Canvas 渲染器和 Lua 运行时。
- `SimulatorController` 管理 worker、Canvas 与命令生命周期，React 通过外部 store 读取状态和发送命令。
- 模拟器桌面端使用 `340px` 侧栏加设备区；`980px` 以下切换为全屏模拟器布局，隐藏侧栏、运行日志与辅助设置，底部单行保留应用切换、截屏、录屏、横竖屏和清空数据。桌面端捕获按钮位于设备区底部；捕获只导出游戏画布的原生分辨率，不含设备边框、系统软键栏或刷新调试层。录屏同时捕获模拟器提示音（遵守“模拟提示音”开关，关闭时保留静音音轨），优先输出 WebM、按浏览器能力回退 MP4。原样式全部收束在 `.lumi-simulator` 作用域内，避免影响其他页面；站点其余界面继续使用 Tailwind CSS 与 Shadcn。
- 停车参数由 `features/parking/codec` 纯函数解析，页面不把 URL 数据当 HTML 渲染。
- `build/lumi-assets.ts` 负责扫描仓库根目录的 `apps/`、调用官方 `tools/pack_dap.py` 生成下载资源和静态路由壳，不进入浏览器业务层。
- `scripts/check-build.mjs` 检查生产 manifest 的静态依赖闭包，防止模拟器资源泄漏到停车页或根入口。

## Commands

```bash
bun install
bun run dev
bun run lint
bun run test
bun run build
bun run check:build
bun run preview
```

生产构建的基路径是 `/lumi_apps/`。`bun run preview` 使用相同的基路径；`bun run build` 会生成 `simulator/`、`parking/` 和 `404.html` 文档壳。

从仓库根目录更新应用后，开发服务器会热重载注入的应用目录与 `tools/simulator_runtime.lua`；生产环境需要重新构建站点。

## Agent Skills

`@tanstack/intent` 固定安装在开发依赖中，`package.json` 的 `intent.skills` 只放行 TanStack Router 相关包。修改路由、类型导航、search 参数、路由错误处理或自动拆包之前，按 `web/AGENTS.md` 的约束从本目录发现并加载版本匹配的本地 skill；模拟器运行时、停车 codec 和 DAP 构建不需要使用这些 skill。
