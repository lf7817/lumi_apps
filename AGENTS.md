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
- `appId` must include a namespace in the form `<namespace>.<app-name>`. Maintainer-owned apps in this repository default to `lf7817.<app-name>` (for example `lf7817.2048`). For external PRs, preserve the contributor's valid `appId` and namespace from their `manifest.json`; do not rewrite it to `lf7817.*`. Never use a bare app name or the built-in `mindreset.*` namespace.
- Keep DAP values within firmware limits: `appId` 1–32 bytes matching `[a-z0-9][a-z0-9._-]*`, `version` 1–31 bytes, localized names 1–63 bytes, up to 12 capabilities of at most 31 bytes, `manifest.json` and `payload/i18n.json` each at most 1024 bytes.
- Build packages with `python3 tools/build_dap.py`; do not commit generated `dist/` or `.dap` artifacts.
- Use the full panel `684×1216` (landscape `1216×684`) as the real-device pixel design reference for every app. Do not introduce another design canvas or a global UI scale factor such as `540×960` with `ui_scale` / `ui_px()`; write positions, dimensions, font sizes, radii, spacing, and hit areas in real pixels.
- Read the actual viewport from `gfx.size()` at runtime and support both system-key states: `684×1182` / `1182×684` with keys visible and `684×1216` / `1216×684` with keys hidden. Fixed-coordinate content must fit all four viewports; derive dynamic regions such as boards, columns, and bottom controls from the current `W, H`.
- Any modal/overlay that draws a full-screen dimmed/background backdrop (help, locked-level, win/settlement, etc.) must hide the system soft-key bar with `sys.keys_visible(false)` while it is open, so `gfx.size()` covers the full panel and the backdrop does not leave an exposed white key strip. Restore the previous visibility when the overlay closes or the user enters the next screen; only restore visible keys if they were visible before the overlay opened, and restore them as a fallback in `on_exit()` / `leave_app()`.
- Read `docs/lumi-lua-apps.md` before changing platform APIs, layout conventions, gestures, or e-ink refresh behavior.
- When app behavior, controls, layout, or documented APIs change, update `README.md` and `docs/lumi-lua-apps.md` in the same change.
- Do not commit firmware images, extracted built-in Lua sources, runtime app data, `.DS_Store`, or local editor/extension artifacts.

## Save and Persistence Rules

- Persist only small app state through app-relative `fs` + `json` (or `kv` for small settings); never use `io`/`os` or assume native extensions.
- Version every save schema with an integer `version`. Keep records sparse and store only fields needed to restore progress; never save framebuffers, static map packs, or unsolved transient data.
- Use one canonical save path (`save_now` / `persist`) with a dirty flag. Before writing, sync the active board/level state into its record. When switching levels or screens, sync the old level first, then write the old state and new selection together in one save.
- Ordinary edits (moves, undo, toggles not needing immediate persistence) only call `mark_dirty()`: set `save_dirty_at` once on the clean→dirty transition and increment a counter. Flush after 20 dirty operations or 30 seconds since the first unsaved change on the next operation. Flush immediately (once per logical action) on win/complete, restart, level/series/selection change, closing first-run help, and explicit checkpoints.
- Treat `fs.write` as failed if `pcall` errors, it returns `false`, or it returns `nil, err`. On any `json.encode` or `fs.write` failure, keep the save dirty (and timestamp) for retry on the next operation or exit. Never clear the dirty flag before a verified write.
- `on_exit()` and `leave_app()` must only write when dirty, so exit never double-writes. Do not call save from pure draw/init/wake paths.
- Load defensively: `pcall(fs.read)`, ignore missing/empty files, `pcall(json.decode)`, verify schema version and field types/ranges. Invalid per-level residual state falls back to a fresh level without discarding valid best records; corrupt top-level data or unknown versions fall back to defaults.
- Avoid save-time Lua heap spikes: reuse normalized record tables through a shallow key map instead of deep-copying every record on each save; keep test coverage at full-progress save size.

## Platform Constraints

- Target firmware: 1.0.4+ (verified on 1.0.4 / 1.0.5), Lua 5.4.7, 684×1216 panel (landscape 1216×684); with system keys visible, `gfx.size()` is 684×1182 portrait / 1182×684 landscape, and 684×1216 / 1216×684 when keys are hidden.
- Firmware scans `/sdcard/apps/*.dap` only. External DAPs are marked `from_sd = true, signed = false` and require enabling「设置 → 未知来源应用」before launch.
- App-relative file paths resolve under `/sdcard/apps/data/<appId>/`.
- Use `gfx.size()` for every layout calculation; never hard-code orientation.
- Firmware `gfx` drawing APIs validate numeric arguments with `luaL_checkinteger`: coordinates, sizes, radii, stroke widths, font sizes, alignments, `max_width`, and flush rectangles must be integers. Round computed values before calling `gfx`; simulators accepting floats is not real-device compatibility.
- Firmware Lua heap is limited to 384 KiB. Do not expand large embedded datasets or create tables of thousands of temporary strings at startup; decode data on demand, keep undo/cache bounds small, and treat the browser/host Lua heap as an approximation that does not enforce the device limit.
- Prefer `gfx`, `sys`, `fs`, and `json`. Do not assume standard `io`/`os` or native extensions are available.
- E-ink UI should redraw into the framebuffer and flush only changed rectangles where possible. Use `"page"` for large changes and periodic `"full"` refresh to clear ghosting.
- Keep reliable on-screen controls for essential actions. System swipe callbacks have real-device quirks: `on_swipe(dir)` is reversed relative to finger direction (`dir < 0` moves right), and raw `on_touch` may duplicate a system swipe. Debounce mixed gesture paths (~120 ms).
- All apps share one system soft-key convention: the physical left key (portrait `0`, landscape `2`) handles back / close / cancel, and exits the app on a root screen with no parent; the physical right key (portrait `2`, landscape `0`) handles start / continue / confirm and other primary actions but must never exit the app. Swap `sys.keys()` labels and `on_key()` branches when `W > H` so physical left/right stay consistent across orientations.
- Firmware global sound/mute settings are not exposed to Lua. An in-app sound switch can only gate the app's own sound calls; do not claim it controls system audio.
- If enabling `sys.drag_mode(true)`, always restore `sys.drag_mode(false)` in `on_exit()`.
- `sys.app_info()` on 1.0.4+ returns `id`, `name`, `version`, `from_sd`, `signed`, and `capabilities`; do not rely on `author` or `description`.

## Verification

- Check Lua syntax with `texluac -p apps/<app-id>/payload/main.lua` when TeX Lua is available.
- Validate `manifest.json` and `payload/i18n.json` as UTF-8 JSON and verify `payload/icons/read_0.png` exists.
- Run `python3 tools/build_dap.py apps/<app-id> -o /tmp/<app-id>.dap` and verify the ZIP contains `manifest.json`, `payload/i18n.json`, `payload/icons/read_0.png`, and `payload/main.lua`.
- For any new or modified layout, test `684×1182` / `1182×684` (keys visible) and `684×1216` / `1216×684` (keys hidden) bounds and touch targets with a mock `gfx`/`sys`/`fs`/`json` environment, and confirm the app uses direct real-pixel values with no design-canvas scaling.
- Mock `gfx` must reject non-integer numeric arguments (`value ~= math.floor(value)`) so real-device `luaL_checkinteger` failures are caught before deployment; verify all primitives, text, and fast flush rectangles.
- For large embedded data, long campaigns, or large saves, test startup and full-progress memory/peak allocation behavior; decode on demand instead of expanding whole packs during script load, and avoid deep-copying all progress records per save.
- For any app with persistence, test: 20-operation/30-second throttling, immediate checkpoint saves without duplicates, write failure modes (`false`, `nil + err`, thrown error) with retry, reload/round-trip restore, corrupt or unknown-version fallback, full-progress save memory/size, and single-write `on_exit`/`leave_app` behavior. Run an actual JSON save/restore cycle through `tools/simulator_runtime.lua` or the browser simulator when the app is changed.
- Keep 2048 behavior intact unless the task explicitly changes it.
