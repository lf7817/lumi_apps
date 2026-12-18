# Sokoban Factory Series Design

**Date:** 2026-12-19

## Goal

Add a second selectable Sokoban series, 工厂系列, with 12 conveyor-belt levels while keeping the app in the firmware-required single `main.lua` file.

## Series Model

- Inline series table in `main.lua`:

```text
series[id] = {
  id, name_zh, name_en,
  tier_labels = { {name_zh, name_en}, ... },
  levels = { {id, name_zh, name_en, tier, map}, ... }
}
```

- Series 1 remains 仓库系列 with 12 existing levels.
- Series 2 is 工厂系列 with 12 original levels and tiers 试机 / 流水线 / 高负荷.
- All series and levels are directly selectable; no locks.
- The select-page series label becomes an on-screen button opening a dedicated series page.

## Factory Mechanic

- Map characters `^`, `v`, `<`, `>` represent conveyor tiles with a direction.
- Player movement over conveyors is unchanged.
- When a push lands a crate on a conveyor, the crate moves one extra cell in that conveyor's direction if the destination is free.
- A blocked extra move leaves the crate on the conveyor.
- Conveyors do not chain: arriving on a second conveyor ends the extra movement.
- A push command resolves fully before redraw, counts as one move and one push, and undo restores the complete pre-push state.
- If the extra movement lands on a target, completion is evaluated after the slide.
- Conveyors do not overlap targets in this series.

## Series Navigation

1. Level-select header badge shows the active series and opens the series page.
2. Series page shows one large card per series with icon, name, 12-level progress, completion percentage, best total, and enter button.
3. Landscape cards are side by side; portrait cards stack vertically.
4. Series page: physical left = back, right = enter highlighted/current series; an on-screen back button is also present.
5. Entering a series opens its level-select page.

## Save Data

Version 3 stores progress per series:

```text
version = 3
active_series = "warehouse" | "factory"
series[id] = {
  last_level = 1..12,
  records[level] = {
    completed, best = {moves, pushes},
    state = {player, crates[], moves, pushes}
  }
}
```

- Version 2 single-series saves migrate into `warehouse`.
- Version 1 saves continue migrating through the existing warehouse path.
- Corrupt series/level records fall back safely without losing valid best records from other series.

## Visuals and Refresh

- Warehouse cards use the existing paper/surface/muted tier palette.
- Factory cards use industrial patterns and conveyor arrow iconography while remaining in the same five-grey palette.
- Conveyor tiles use a slightly different floor tone and two directional chevrons.
- Push + conveyor slide resolves in one state update; redraw once and flush the bounding rectangle of all changed cells. No animation.
- Page transitions use full-page refresh.

## Validation

- Every factory level is 9×7 and has a verified reference solution under conveyor rules.
- Mock regressions cover both series, switching, v3 save/migration, conveyor push/block/undo/win, all four viewports, and zh/en bounds.
- Actual simulator runtime solves all 12 factory levels and verifies per-series persistence.
