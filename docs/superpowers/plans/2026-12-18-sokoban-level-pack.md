# Sokoban Level Pack Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Upgrade `apps/sokoban/` from one level to a 12-level pack with level select, per-level save data, and a three-action completion flow.

**Architecture:** Keep the app as a single Lua file because the firmware entry point is `main.lua`. Extend the existing state machine with `screen = "select" | "game"`, cache parsed level definitions, store one v2 record per level, and reuse the current tile drawing, gesture, and partial-refresh helpers.

**Tech Stack:** Lua 5.3-compatible source for firmware Lua 5.4.7, `gfx`/`sys`/`fs`/`json` only, mock `gfx/sys/fs/json` regression harness, existing simulator runtime.

**Spec:** `docs/superpowers/specs/2026-12-18-sokoban-level-pack-design.md`

## Global Constraints

- Use only the full 684×1216 / 1216×684 real-pixel design basis and read `gfx.size()` at runtime.
- Support 684×1182, 684×1216, 1182×684, and 1216×684 without a global UI scale factor.
- Do not add a manifest `version` field; keep manifest fields within firmware byte limits.
- Keep changed-area fast refresh, 30-action full refresh, and page refresh for transitions, win, reset, and wake.
- Do not commit firmware images, runtime app data, or generated simulator data.

## Review Focus

- A v1 save with a solved level 1 must migrate to a completed record without showing a lost best.
- Switching away from an unfinished level must not discard its board, while leaving a completed level's replay must preserve its completion and best.
- The select page must remain usable when every level is complete and when the saved `last_level` record is corrupt.
- All 12 cards must remain hit-testable and non-overlapping in both orientations and with keys hidden.
- Undo from the completion overlay must restore the pre-win board without erasing the stored completion or best.

---

### Task 1: Add and verify the 12-level pack data

**Files:**
- Modify: `apps/sokoban/main.lua`

**Interfaces:**
- Consumes: existing `LEVELS`, `parse_level(definition)`.
- Produces: `LEVELS[1..12]` with fields `{name_zh, name_en, tier, map}`; all maps are 9×7 strings.

- [ ] Add levels 1–12 using the approved original maps, with names:
  1. 仓库入口 / Warehouse Entrance
  2. 双柱之间 / Between Pillars
  3. 错位货架 / Offset Shelves
  4. 三层货架 / Three Tiers
  5. 双排货架 / Double Row
  6. 四方货场 / Four Corners
  7. 回廊 / Gallery
  8. 中央货栈 / Central Depot
  9. 连环柜 / Chain Lockers
  10. 死角 / Dead Corner
  11. 迷宫仓 / Maze Warehouse
  12. 最后一箱 / Last Crate
- [ ] Set tier values: levels 1–4 = 1, 5–8 = 2, 9–12 = 3.
- [ ] Verify every map is 9×7, has one player, and has equal crate and target counts.
- [ ] Verify every map with the offline solver and retain the reference directions for the regression harness.

### Task 2: Introduce v2 per-level records and migration

**Files:**
- Modify: `apps/sokoban/main.lua`

**Interfaces:**
- Consumes: `LEVELS`, `parse_level`, existing `safe_nonneg`, `crate_list`.
- Produces: `records[level]`, `last_level`, `ensure_record(index)`, `validate_state(parsed, saved)`, `apply_state(parsed, state)`, `save_state()`, `load_state()`.

- [ ] Add a parsed-level cache and make level resets use the cached definition.
- [ ] Add default records `{completed=false, best={moves=0,pushes=0}, state=nil}` for all 12 levels.
- [ ] Validate a saved state against the level's walls, bounds, player position, crate count, and duplicate crates before applying it.
- [ ] Save v2 with `last_level`, `records[level].completed`, best moves/pushes, and only unfinished in-progress states.
- [ ] Load v2; for v1 `{level,best,state}`, migrate level 1's best and valid state, marking it completed when the saved board is solved or a best record exists.
- [ ] Preserve usable best records when a state is corrupt, and fall back to fresh records otherwise.

### Task 3: Add level-select navigation and layout

**Files:**
- Modify: `apps/sokoban/main.lua`

**Interfaces:**
- Consumes: `records`, `last_level`, `LEVELS`, cached levels, `draw_card`, `draw_progress_pips`, `flush`.
- Produces: `screen = "select" | "game"`, `continue_target()`, `select_level(index)`, `open_select()`, `layout_select_landscape()`, `layout_select_portrait()`, `draw_select()`, `draw_level_card(box, index)`.

- [ ] Compute the continue target: last unfinished resumable level, otherwise first unfinished level, otherwise last played level for replay.
- [ ] Add select-page header, exit button, three summary cards, continue card, and 12 level cards.
- [ ] Use the approved landscape 4×3 grid with a left continue card and portrait top continue card with a 3×4 grid.
- [ ] Add separate hit regions for exit, continue, and every level card; ensure the exit remains on-screen.
- [ ] Make launch open level select, card taps select/start/resume a level, and level 12 completion lead back to level select.

### Task 4: Update the game screen for pack navigation

**Files:**
- Modify: `apps/sokoban/main.lua`

**Interfaces:**
- Consumes: `select_level`, `open_select`, `current_level`, `won`, `undo_stack`.
- Produces: level badge hit region `open_select`, win actions `win_undo`, `win_restart`, `win_next`, and updated soft-key mapping.

- [ ] Change the game badge to `关卡 NN / 12` with level name and a small level-select affordance; make the badge an on-screen hit target.
- [ ] Change normal soft keys to left `选关`, right `撤销`; while won, right becomes `下一关` except on level 12.
- [ ] Replace the two-button win overlay with `撤销一步`, `重玩本关`, and primary `下一关` / `返回选关`.
- [ ] Preserve completion and best when undoing from the win overlay.
- [ ] Keep direction buttons, swipe handling, undo/reset, and the 30-action full-refresh counter working per level.

### Task 5: Extend regression coverage and update documentation

**Files:**
- Modify: `README.md`
- Modify: `docs/lumi-lua-apps.md`
- Verify with: workspace-external mock `gfx/sys/fs/json` harness and simulator runtime.

**Interfaces:**
- Consumes: all select/game/save interfaces.
- Produces: updated user documentation and a passing verification set.

- [ ] Extend the mock harness to verify every reference solution, level navigation, resume, per-level bests, last level replay, v1 migration, corrupt records, and undo-after-win.
- [ ] Re-run four-viewport and zh/en draw-bounds checks for both select and game screens.
- [ ] Verify partial refresh, 30-action full refresh, page transitions, and wake refresh.
- [ ] Update README and the Lua app guide for the 12-level pack, select page, save behavior, controls, and soft keys.
- [ ] Run `texluac -p`, manifest/icon checks, simulator rendering, and `git diff --check`.
