# AGENTS.md

## Project

`lumi_apps` is a collection of Lua applications for the Lumi for Pico e-ink device.

## Documentation

- [DAP v1 developer manual](docs/dap_developer_guide.md): official API, lifecycle, layout, refresh, manifest, packaging, sandbox, and firmware-limit reference. This file is copied verbatim; do not edit or append to it.
- [Lua SDK types](types/lumi_sdk.lua): LuaLS definitions matching the official SDK.
- [`.luarc.json`](.luarc.json): editor configuration for Lua 5.4 and the shared SDK types.
- [README](README.md): application list, repository-specific UI conventions, simulator usage, and site commands.

Use the official manual as the source of truth for APIs, limits, gestures, manifest fields, and DAP behavior instead of duplicating those rules here.

## Repository Structure

```text
lumi_apps/
├── apps/
│   └── <app-id>/
│       ├── manifest.json
│       └── src/
│           ├── main.lua
│           ├── icons/read_0.png
│           └── ...                 # optional Lua modules and assets
├── docs/
│   ├── dap_developer_guide.md      # official manual, verbatim
│   └── design/                     # UI design references
├── tools/
│   ├── pack_dap.py                 # official-layout DAP packer
│   ├── pack_apps.sh                # batch/single-app dispatcher for pack_dap.py
│   ├── simulator_runtime.lua       # shared Lua simulator runtime
│   ├── eink_palette.py             # shared Python e-ink grayscale response
│   └── check_*.py|*.lua            # application-specific checks
├── types/lumi_sdk.lua
├── .luarc.json
└── web/                            # simulator, downloads, and parking site
```

The packer reads `manifest.json + src/` and emits the firmware runtime layout containing `manifest.json + payload/`. Do not store authored source directly under `payload/`.

## Development Rules

- Add applications under `apps/<app-id>/` and add them to the application table in `README.md`.
- Put reusable Lua logic in `src/lib/*.lua`, return a table, and load it with `require("lib.module")`; keep lifecycle callbacks and application state in `src/main.lua`.
- Maintainer-owned apps use a namespaced `appId`, normally `lf7817.<app-name>`. Preserve a contributor's existing valid namespace in external PRs.
- Keep `docs/dap_developer_guide.md`, `tools/pack_dap.py`, `types/lumi_sdk.lua`, and `.luarc.json` as verbatim copies of the official SDK.
- Use `tools/pack_dap.py` directly; do not add or maintain a second packaging wrapper.
- Update `README.md` when application behavior, controls, layout, simulator behavior, or repository conventions change.
- All simulator, preview, and design renderers default to the real-device 16-level e-ink grayscale response and apply its LUT at the final display layer: paper white is about `#dcdcdc`, common ink is about `#353535`. Python tools must reuse `tools/eink_palette.py`; disable calibration only for an explicit legacy comparison. Evaluate new design drafts against the calibrated final grays, do not treat source `#ffffff` / `#000000` as real-device contrast, and never bake calibrated values into app source colors or icon assets.
- Do not commit generated `dist/`, `.dap` files, runtime application data, firmware images, extracted firmware sources, `.DS_Store`, or editor artifacts.
- Keep 2048 behavior unchanged unless it is part of the task.

## Packaging

```bash
# Official SDK-compatible single-app build
python3 tools/pack_dap.py apps/<app-id> -o dist

# Pack all applications, one application, or choose an output directory
tools/pack_apps.sh
tools/pack_apps.sh <app-id>
tools/pack_apps.sh <app-id> <app-id>
tools/pack_apps.sh <app-id> -o build/dap
```

## Verification

```bash
texluac -p apps/<app-id>/src/main.lua
python3 -m unittest tests.test_pack_dap

cd web
bun run lint
bun run test
bun run build
bun run check:build
```

Run the matching `tools/check_*.py` or `tools/check_*.lua` when changing one of the maintained applications.
