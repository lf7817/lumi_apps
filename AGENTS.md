# AGENTS.md

## Project

`lumi_apps` is a collection of third-party Lua applications for the Lumi for Pico e-ink device. Target firmware 1.0.4 and newer (verified on 1.0.4 and 1.0.5; Lua and DAP APIs are unchanged in 1.0.5). Do not keep compatibility with the 1.0.2 directory layout, manifest schema, or LMC1 packaging.

## Repository Layout

- `apps/<app-id>/`: One standalone DAP-layout source directory per app (`manifest.json`, `payload/main.lua`, `payload/i18n.json`, `payload/icons/read_0.png`, optional extra files under `payload/`).
- `apps/2048/`: Reference application.
- `docs/lumi-lua-apps.md`: 1.0.4+ platform and API guide.
- `tools/build_dap.py`: Builds `/sdcard/apps/*.dap` packages from `apps/<app-id>/`.
- `lumi_ui_read_pico.bin`: Local firmware dump; ignored by Git and must not be committed.

## Development Rules

- Keep the repository framed as `lumi_apps`, an app collection. When adding an app, add it under `apps/<app-id>/` and update the app table in `README.md`.
- External apps use plain Lua 5.4 source and are distributed as `.dap` ZIP packages. Do not use `LMC1`.
- Each app uses `apps/<app-id>/payload/main.lua` as its source entry, `manifest.json` in DAP schema at the app root, `payload/i18n.json` for localized names, and `payload/icons/read_0.png` for the icon.
- `manifest.json` must use `formatVersion: 1`, `appId`, `version`, a matching `device` entry (`series: "read"`, `model: "read_0"`, `edition: 1`), and `capabilities`. Do not use the 1.0.2 fields `name`, `author`, `description`, `min_api`, or directory-style `manifest.json`.
- Keep DAP values within firmware limits: `appId` 1–32 bytes matching `[a-z0-9][a-z0-9._-]*`, `version` 1–31 bytes, localized names 1–63 bytes, up to 12 capabilities of at most 31 bytes, `manifest.json` and `payload/i18n.json` each at most 1024 bytes.
- Build packages with `python3 tools/build_dap.py`; do not commit generated `dist/` or `.dap` artifacts.
- Use the full panel `684×1216` (landscape `1216×684`) as the real-device pixel design reference for every app. Do not introduce another design canvas or a global UI scale factor such as `540×960` with `ui_scale` / `ui_px()`; write positions, dimensions, font sizes, radii, spacing, and hit areas in real pixels.
- Read the actual viewport from `gfx.size()` at runtime and support both system-key states: `684×1182` / `1182×684` with keys visible and `684×1216` / `1216×684` with keys hidden. Fixed-coordinate content must fit all four viewports; derive dynamic regions such as boards, columns, and bottom controls from the current `W, H`.
- Read `docs/lumi-lua-apps.md` before changing platform APIs, layout conventions, gestures, or e-ink refresh behavior.
- When app behavior, controls, layout, or documented APIs change, update `README.md` and `docs/lumi-lua-apps.md` in the same change.
- Do not commit firmware images, extracted built-in Lua sources, runtime app data, `.DS_Store`, or local editor/extension artifacts.

## Platform Constraints

- Target firmware: 1.0.4+ (verified on 1.0.4 / 1.0.5), Lua 5.4.7, 684×1216 panel (landscape 1216×684); with system keys visible, `gfx.size()` is 684×1182 portrait / 1182×684 landscape, and 684×1216 / 1216×684 when keys are hidden.
- Firmware scans `/sdcard/apps/*.dap` only. External DAPs are marked `from_sd = true, signed = false` and require enabling「设置 → 未知来源应用」before launch.
- App-relative file paths resolve under `/sdcard/apps/data/<appId>/`.
- Use `gfx.size()` for every layout calculation; never hard-code orientation.
- Prefer `gfx`, `sys`, `fs`, and `json`. Do not assume standard `io`/`os` or native extensions are available.
- E-ink UI should redraw into the framebuffer and flush only changed rectangles where possible. Use `"page"` for large changes and periodic `"full"` refresh to clear ghosting.
- Keep reliable on-screen controls for essential actions. System swipe callbacks have real-device quirks: `on_swipe(dir)` is reversed relative to finger direction (`dir < 0` moves right), and raw `on_touch` may duplicate a system swipe. Debounce mixed gesture paths (~120 ms).
- Firmware global sound/mute settings are not exposed to Lua. An in-app sound switch can only gate the app's own sound calls; do not claim it controls system audio.
- If enabling `sys.drag_mode(true)`, always restore `sys.drag_mode(false)` in `on_exit()`.
- `sys.app_info()` on 1.0.4+ returns `id`, `name`, `version`, `from_sd`, `signed`, and `capabilities`; do not rely on `author` or `description`.

## Verification

- Check Lua syntax with `texluac -p apps/<app-id>/payload/main.lua` when TeX Lua is available.
- Validate `manifest.json` and `payload/i18n.json` as UTF-8 JSON and verify `payload/icons/read_0.png` exists.
- Run `python3 tools/build_dap.py apps/<app-id> -o /tmp/<app-id>.dap` and verify the ZIP contains `manifest.json`, `payload/i18n.json`, `payload/icons/read_0.png`, and `payload/main.lua`.
- For any new or modified layout, test `684×1182` / `1182×684` (keys visible) and `684×1216` / `1216×684` (keys hidden) bounds and touch targets with a mock `gfx`/`sys`/`fs`/`json` environment, and confirm the app uses direct real-pixel values with no design-canvas scaling.
- Keep 2048 behavior intact unless the task explicitly changes it.
