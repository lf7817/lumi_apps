# Sokoban Level Pack Design

**Date:** 2026-12-18

## Goal

Turn the single-level Sokoban portrait into a 12-level warehouse pack with a level-select screen, per-level best records, and resumable progress while preserving the current monochrome Game Boy direction and e-ink refresh strategy.

## Pack Structure

- 12 original levels, each fitting a 9×7 ASCII grid.
- Three difficulty tiers: levels 1–4 入门, 5–8 进阶, 9–12 挑战.
- Every level is selectable immediately; no locks, star ratings, hints, or editor.
- Every level has a verified reference solution before it is added.

## User Flow

1. App launches to the level-select screen.
2. A “continue game” card targets the last resumable level, otherwise the first unfinished level, otherwise the last played level for replay.
3. Selecting an unfinished level resumes its saved board when present; selecting a completed level starts a fresh replay while preserving its best record.
4. In the game screen, the level badge is an on-screen level-select button. The physical left soft key also opens level select.
5. Normal game soft keys: left `选关`, right `撤销`. On completion: left `选关`, right `下一关` (or `选关` on level 12).
6. Completion overlay offers `撤销一步`, `重玩本关`, and primary `下一关` (level 12 uses `返回选关`).

## Level Select Layout

- Landscape: header; left continue card at `x=32, y=118, w=290`; 4×3 level grid to its right; footer at the bottom.
- Portrait: header and three summary cards; full-width continue card; 3×4 level grid; footer above the soft-key bar.
- Every card shows level number, name, tier tag, difficulty pips, and status:
  - completed: check mark and best moves;
  - in progress: `继续` tag and current moves / crates placed;
  - unstarted: `未开始`.
- The last played level is inverted for emphasis.
- Tier backgrounds use paper, surface, and muted greys; all geometry remains direct real-pixel layout with no global scale factor.

## Save Data

Version 2 stores:

```text
version = 2
last_level = 1..12
records[level] = {
  completed = boolean,
  best = { moves, pushes },
  state = { player, crates[], moves, pushes }  -- only for unfinished progress
}
```

- Current in-progress boards are saved per level when at least one move has been made.
- Best records survive replay, reset, and undo after completion.
- Version 1 single-level saves migrate into level 1 without losing a valid best record or board.
- Invalid records or states fall back to a fresh level without crashing.

## Refresh and Controls

- Level select and game page transitions use full-page refresh.
- Ordinary moves keep the existing changed-tile + stat-card refresh; target-count changes also refresh the mission card.
- Win overlay, reset, and wake use full-page refresh; every 30 effective actions use a full refresh to clear ghosting.
- All controls remain large direct-pixel targets. System gesture plus raw-touch swipe fallback and 120ms debounce remain in place.

## Validation

- All 12 maps satisfy 9×7 bounds, one player, equal crate/target counts, and have a verified solution.
- Automated mock coverage checks four viewports, both languages, navigation, resume, best-record preservation, v1 migration, corrupted saves, refresh policy, and level completion.
- Final verification includes Lua syntax, manifest/icon checks, simulator runtime rendering, and documentation updates.
