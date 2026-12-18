# Sokoban Factory Series Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a 12-level factory series with conveyor belts, a series-selection page, and per-series save data in the existing single-file Sokoban app.

**Architecture:** Replace the flat level table with an inline series map plus an active-series pointer. Keep current game logic, extend map parsing with conveyor directions, resolve conveyor movement inside the existing move transaction, and extend the save schema to v3.

**Tech Stack:** Lua 5.3-compatible source for firmware Lua 5.4.7, `gfx`/`sys`/`fs`/`json`, offline solver for level verification, mock `gfx/sys/fs/json` harness, simulator runtime.

**Spec:** `docs/superpowers/specs/2026-12-19-sokoban-factory-series-design.md`

## Global Constraints

- Keep all runtime code in `apps/sokoban/main.lua`; firmware does not support loading sibling source files.
- Keep 684×1216 / 1216×684 real-pixel layouts and all four viewports with no global scale factor.
- Preserve existing warehouse maps, records, 50-step undo, 30-action full refresh, gesture debounce, and completion beep.
- Keep the manifest within firmware byte limits and do not add `version`.

## Review Focus

- A blocked conveyor slide must still leave the crate on the conveyor without double-counting pushes.
- Undo from a conveyor win must restore both the slide destination and win state without clearing best/completion.
- Switching series must not mix records, last levels, best totals, or continue targets.
- Version 2 saves must migrate to warehouse records without losing best or in-progress state.
- Series cards must remain hit-testable and non-overlapping in landscape and with keys hidden.

---

### Task 1: Generate and verify 12 conveyor levels

**Files:**
- Modify: workspace-external solver/generator harness
- Modify: `apps/sokoban/main.lua`

- [ ] Extend the offline Sokoban solver to model conveyor resolution, one push/move cost, blocked extra moves, and no chaining.
- [ ] Design 12 original 9×7 factory levels in three tiers and verify every reference solution.
- [ ] Add series metadata and both series tables inline in `main.lua`.

### Task 2: Extend map parsing, drawing, and movement for conveyors

**Files:**
- Modify: `apps/sokoban/main.lua`

**Interfaces:**
- `parse_level` returns `conveyors[index] = "up" | "down" | "left" | "right"`.
- `draw_conveyor_tile(x, y, size, direction)` renders a directional tile.
- `move_player(direction)` resolves the pushed crate and optional one-cell conveyor slide atomically.

- [ ] Parse `^ v < >` without changing crate/target counts.
- [ ] Draw conveyor tiles beneath targets/crates/player and include them in board redraws.
- [ ] Resolve conveyor slide after a crate is pushed onto a conveyor; stop on walls, crates, or bounds; do not chain.
- [ ] Evaluate solved state after the slide and keep move/push counts at one per command.
- [ ] Ensure undo snapshots restore the full pre-push state and changed-cell flushing covers both crate cells.

### Task 3: Add series state, series page, and navigation

**Files:**
- Modify: `apps/sokoban/main.lua`

**Interfaces:**
- `active_series_id`, `series_order`, `get_series(id)`, `active_series()`.
- `screen = "series" | "select" | "game"`.
- `open_series()`, `select_series(id)`, `layout_series_landscape()`, `layout_series_portrait()`, `draw_series()`.

- [ ] Group all existing warehouse levels and new factory levels by series.
- [ ] Make the select-page header badge an on-screen series-page button.
- [ ] Add series cards with icon, title, tiers, 12-level progress, completion percentage, best total, and enter button.
- [ ] Implement series-page soft keys and on-screen back button; selecting a series opens its level select.
- [ ] Make series title, tier labels, counts, and labels data-driven.

### Task 4: Upgrade save data to per-series v3 with migration

**Files:**
- Modify: `apps/sokoban/main.lua`

**Interfaces:**
- `version = 3`, `active_series`, `series[id].last_level`, `series[id].records`.
- `save_state()`, `load_state()`, `ensure_series_records(id)`.

- [ ] Store independent last level, records, progress, and best sums per series.
- [ ] Migrate v2 records into warehouse; retain v1 migration.
- [ ] Validate per-series records and states independently.
- [ ] Ensure continue cards and series completion stats use only the active series.

### Task 5: Extend tests, verify runtime, and update docs

**Files:**
- Modify: `README.md`
- Modify: `docs/lumi-lua-apps.md`
- Verify with: mock `gfx/sys/fs/json` harness and simulator runtime

- [ ] Extend the mock harness for conveyor rules, series switching, v3 save, migration, corrupt data, and all 12 factory solutions.
- [ ] Run four-viewport and zh/en bounds checks for series, select, and game screens.
- [ ] Run actual simulator runtime through all 12 warehouse and all 12 factory levels and inspect saved data.
- [ ] Update README and Lua app guide with factory series, conveyor rules, series switching, v3 save, and controls.
- [ ] Run `texluac -p`, manifest/icon checks, truncation scan, and `git diff --check`.
