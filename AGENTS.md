# AGENTS.md

## Project

`lumi_apps` is a collection of third-party Lua applications for the Lumi for Pico e-ink device. `2048` is currently the only application in the collection; do not treat it as the whole project.

## Repository Layout

- `apps/<app-id>/`: One standalone Lua application per directory.
- `apps/2048/`: Current reference application (`main.lua`, `manifest.json`, `icon.png`).
- `docs/lumi-lua-apps.md`: Reverse-engineered platform and API guide, plus layout, gesture, e-ink refresh, sound, and LMC1 notes.
- `tools/unpack_lmc.py`: Extracts built-in `LMC1` Lua apps from a user-provided firmware image.
- `lumi_ui_read_pico.bin`: Local firmware dump; ignored by Git and must not be committed.

## Development Rules

- Keep the repository framed as `lumi_apps`, an app collection. When adding an app, add it under `apps/<app-id>/` and update the app table in `README.md`.
- External apps are plain Lua 5.4 source. Do not encrypt them as `LMC1`.
- Each app should use `apps/<app-id>/main.lua` as its entry point, with optional `manifest.json` and `icon.png`.
- Do not add a `version` field to `manifest.json`; on firmware 1.0.2 it conflicts with `entry` handling. Use the default `main.lua` entry.
- Keep manifest values within firmware limits: app ID/name/author 31 bytes, description 95 bytes.
- Use the full panel `684×1216` (landscape `1216×684`) as the real-device pixel design reference for every app. Do not introduce another design canvas or a global UI scale factor such as `540×960` with `ui_scale` / `ui_px()`; write positions, dimensions, font sizes, radii, spacing, and hit areas in real pixels.
- Read the actual viewport from `gfx.size()` at runtime and support both system-key states: `684×1182` / `1182×684` with keys visible and `684×1216` / `1216×684` with keys hidden. Fixed-coordinate content must fit all four viewports; derive dynamic regions such as boards, columns, and bottom controls from the current `W, H`.
- Read `docs/lumi-lua-apps.md` before changing platform APIs, layout conventions, gestures, or e-ink refresh behavior.
- When app behavior, controls, layout, or documented APIs change, update both `README.md` and `docs/lumi-lua-apps.md` in the same change.
- Do not commit firmware images, extracted built-in Lua sources, runtime `apps/*/data/` files, `.DS_Store`, or local editor/extension artifacts.

## Platform Constraints

- Target firmware: 1.0.2, Lua 5.4.7, 684×1216 panel (landscape 1216×684); with system keys visible, `gfx.size()` is 684×1182 portrait / 1182×684 landscape, and 684×1216 / 1216×684 when keys are hidden.
- Use `gfx.size()` for every layout calculation; never hard-code orientation.
- Prefer `gfx`, `sys`, `fs`, and `json`. Do not assume standard `io`/`os` or native extensions are available.
- E-ink UI should redraw into the framebuffer and flush only changed rectangles where possible. Use `"page"` for large changes and periodic `"full"` refresh to clear ghosting.
- Keep reliable on-screen controls for essential actions. System swipe callbacks have real-device quirks: `on_swipe(dir)` is reversed relative to finger direction (`dir < 0` moves right), and raw `on_touch` may duplicate a system swipe. Debounce mixed gesture paths (~120 ms).
- Firmware global sound/mute settings are not exposed to Lua. An in-app sound switch can only gate the app's own sound calls; do not claim it controls system audio.
- If enabling `sys.drag_mode(true)`, always restore `sys.drag_mode(false)` in `on_exit()`.

## Verification

- Check Lua syntax with `texluac -p apps/<app-id>/main.lua` when TeX Lua is available.
- Validate `manifest.json` as UTF-8 JSON and verify referenced icons exist.
- For any new or modified layout, test `684×1182` / `1182×684` (keys visible) and `684×1216` / `1216×684` (keys hidden) bounds and touch targets with a mock `gfx`/`sys`/`fs`/`json` environment, and confirm the app uses direct real-pixel values with no design-canvas scaling.
- Keep 2048 behavior intact unless the task explicitly changes it.
