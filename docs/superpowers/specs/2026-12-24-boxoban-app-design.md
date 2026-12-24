# Boxoban App Design

**Date:** 2026-12-24

## Goal

Add a separate Boxoban-based Sokoban application under `apps/boxoban/` without changing the existing `apps/sokoban/`. The new app uses the original Boxoban rules and level data from `google-deepmind/boxoban-levels` (Apache-2.0), with a larger campaign, clearer progression, gesture-only movement, and a more polished e-ink interface.

## Product Structure

- **App identity:** appId `boxoban`; launcher names `箱庭推箱子` / `箱庭推箱子` / `Boxoban`.
- **Campaign:** 360 Boxoban levels in 12 chapters of 30 levels. Chapters increase in difficulty and each chapter maps to a three-tier difficulty band.
- **Progression:** chapter 1 starts unlocked. Within a chapter, levels unlock sequentially. A chapter unlocks after 20 of the previous chapter's 30 levels are cleared, so one hard puzzle does not block the whole campaign.
- **Records:** each level stores completion, best moves, best pushes, and 1–3 stars. Moving efficiency determines stars:
  - 3 stars: moves <= reference minimum moves;
  - 2 stars: moves <= reference minimum moves + max(6, 25% of reference);
  - 1 star: cleared.
- **Continue:** the campaign page opens the last unfinished unlocked level, otherwise the first unfinished unlocked level, otherwise the most recently played level for replay.
- **Attribution:** the help screen and project docs credit Google DeepMind's Boxoban levels and Apache-2.0; no existing Sokoban levels are modified or reused by the new app.

## Visual Direction

An e-ink “archive / blueprint” look instead of the existing Game Boy-style warehouse:

- paper background, deep ink typography, five neutral grayscale tones;
- broad outlined cards, hairline construction grids, oversized level numerals;
- crates drawn as framed wooden/industrial boxes with braces and corner nails;
- walls as dark blueprint blocks with an inner highlight, goals as concentric targets, and the keeper as a compact pawn silhouette;
- no gradients, no color, no animation, and no decorative noise that harms e-ink legibility.

## Screens

### 1. Campaign / Chapter Select

Portrait (`684×1182` or `684×1216`):

| Element | Real-pixel layout |
| --- | --- |
| Brand row | `x=30`, top `24`; help button `54×54` at `x=W-84` |
| Continue hero | `x=30, y=108, w=624, h=188`; chapter/level, progress bar, primary continue action |
| Summary cards | `y=310, h=74`; three equal cards with 15px gaps |
| Chapter grid | top `402`, bottom `H-88`; 3 columns × 4 rows, 14px gaps, 198px wide |
| Footer | centered at `y=H-58` |

Landscape (`1182×684` or `1216×684`):

| Element | Real-pixel layout |
| --- | --- |
| Left panel | `x=36`, width `352`; brand, continue hero, three summary cards |
| Right chapter grid | `x=416`, width `W-452`; 4 columns × 3 rows, 14px gaps, top `94`, bottom `H-32` |
| Footer | left panel at `y=H-66` |

### 2. Chapter / Level Select

Portrait:

| Element | Real-pixel layout |
| --- | --- |
| Header | back `54×54` at `x=30, y=24`; chapter title starts `x=102`; completion text right aligned |
| Chapter summary | `x=30, y=100, w=624, h=76` |
| Level grid | `x=30`, top `196`, bottom `H-70`; 5 columns × 6 rows, 12px gaps |
| Footer | centered at `y=H-48` |

Landscape:

| Element | Real-pixel layout |
| --- | --- |
| Left panel | `x=36`, width `286`; back button, oversized chapter number, title, progress, legend |
| Right grid | `x=350`, right margin `34`, top `88`, bottom `H-30`; 6 columns × 5 rows, 12px gaps |

Locked levels are visibly hatched and muted. Completed levels show 1–3 stars; the current/last-played level uses an inverted ink tile.

### 3. Game

Movement is **gesture-only**. There is no on-screen D-pad. Swipe anywhere outside a control to move one cell. The physical/system soft keys remain for level select and undo; screen buttons duplicate undo and restart.

Portrait:

| Element | Real-pixel layout |
| --- | --- |
| Header | level-select button `58×58` at `x=24, y=20`; help button at `x=W-82`; centered level title |
| Stats | `x=24, y=92, h=72`; three equal cards for moves, pushes, reference |
| Board | 10×10; side computed from available `W,H`, capped at 630px; centered in the vertical play region |
| Gesture hint | `h=48`, directly above the bottom controls |
| Bottom controls | `y=H-128, h=86`; two equal 312px buttons: undo and restart |

Landscape:

| Element | Real-pixel layout |
| --- | --- |
| Board | 10×10; side capped at 630px, starting at `x=24, y=27` |
| Right panel | starts after board + 24px gap, width `W-panel_x-30`; level identity, stats, reference/stars, gesture hint, bottom undo/restart |
| Bottom controls | `y=H-126, h=84`; two equal buttons inside the right panel |

Board cells are at least 56px on all supported viewports. Swipe threshold is `max(24, cell * 0.22)`; raw touch and system swipe callbacks share a 120ms dedupe window. `on_swipe` horizontal sign follows the device's reversed callback; raw touch uses natural finger direction.

### 4. Win and Help Overlays

- Win overlay: centered `min(560, W-60)` wide card, three large star slots, moves/par comparison, new-record badge, secondary replay button and primary next-level button. If clearing a level unlocks the next chapter, the primary action names that chapter.
- Help overlay: centered card with gesture instructions, progression rule, and Boxoban attribution; shown on first launch and available from every top-level screen.
- Locked-chapter tap shows a compact centered explanation card with a single close action.

## Refresh and Data

- A move redraws the framebuffer and flushes only the changed board cells plus the stat strip. Victory, screen changes, restart, help, and wake use `"page"`. Every 30 effective moves uses `"full"` to clear ghosting.
- Save data is sparse and versioned:

```text
version = 1
last_level = 1..360
seen_help = boolean
records[level] = { completed, best_moves, best_pushes, stars }
```

- Ordinary moves/undo are saved with the existing low-write strategy: flush after 20 dirty operations, 30 seconds, or on immediate checkpoints (win, level change, restart, exit).
- Level map data is embedded in `payload/main.lua` as fixed-width 100-character records and parsed only when a level opens, keeping the Lua heap comfortably below the firmware 384 KiB limit.

## Validation Plan

- All 360 maps come from Boxoban data, remain 10×10, and contain four crates and four goals.
- Every selected level is solved offline to produce a verified reference path and exact minimum-move reference.
- Runtime mock tests drive every reference move through the real app, verify completion/stars/save updates and chapter unlock rules, and cover corrupted saves.
- Layout and hit areas are checked in all four viewports: `684×1182`, `1182×684`, `684×1216`, `1216×684`.
