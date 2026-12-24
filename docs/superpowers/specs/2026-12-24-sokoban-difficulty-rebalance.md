# Sokoban Difficulty Rebalance

**Date:** 2026-12-24

## Goal

Rebalance all 48 Sokoban levels across the warehouse, factory, gate, and sorting series. The previous opening levels could be solved in 4–6 pushes and 12–18 moves, so the four series all felt flat at the start. The new pack keeps the 9×7 grid and every existing rule, but makes each series open with a real planning puzzle and then build in a visible curve through its three tiers.

## Open-Source Design Research

The rebalance uses ideas from widely available Sokoban material; no third-party maps were copied.

- **Microban (David W. Skinner):** small levels that each demonstrate one or two concepts, with simpler variants serving as an on-ramp. This informed the single-goal-area, one-mechanic openings rather than merely placing crates near goals.
- **Boxoban (Google DeepMind, Apache-2.0):** fixed-size puzzles with four crates, split into difficulty groups by how expensive they are for a solver to find. This informed using solver search size plus solution length, rather than crate count alone, as part of candidate selection.
- **Sokoban.dk level-development notes:** connect and group goals, make every block matter, remove excess floor, then iterate with a solver/optimizer because small wall changes can greatly change the optimal solution. This informed requiring every initial crate to leave its start cell and rejecting candidates with unused open space or decorative crates.
- **games4brains.de level-design guide:** use goal-area ordering, temporary parking, alternating routes, and subtle traps while avoiding repeated symmetric layouts. This informed the narrow goal clusters, plate-parking sequences, belt shortcuts, and color-order constraints.

References:

- <https://github.com/google-deepmind/boxoban-levels>
- <https://sokoban.dk/articles/1596-2/>
- <https://games4brains.de/sokoban-leveldesign.php>
- <https://au-voleur.itch.io/microban-i>

## Applied Rules

- All 48 maps use the existing 9×7 grid and all existing map symbols and rules.
- No crate starts on a target. Every crate must be moved at least once in the verified reference solution.
- The first four levels of each series stay focused: one gate group, a compact belt lesson, or one color-matching idea. Later tiers add more crates, narrower corridors, longer return trips, or more interacting constraints.
- Every candidate must be solvable by the exact offline solver. For factory levels, the solution must actually use a conveyor slide and beat the no-conveyor baseline. For gate levels, the solution must press a plate and pass a gate. For sorting levels, the color constraint must increase solution cost or search size versus treating all crates as one color.
- Warehouse, factory, gate, and sorting levels keep the existing three tier labels and level names in the app where still descriptive; gate names were updated to match the actual single-gate, vault, and same-mark twin-gate layouts.

## Resulting Curve

| Series | Level 1 (moves / pushes) | Tier 1 pushes | Tier 2 pushes | Tier 3 pushes |
| --- | --- | --- | --- | --- |
| Warehouse | 27 / 9 | 9–13 | 13–15 | 15–17 |
| Factory | 24 / 9 | 9–10 | 10–11 | 10–12 |
| Gate | 34 / 10 | 10–14 | 14–15 | 14–19 |
| Sorting | 24 / 9 | 9 | 11–13 | 14–20 |

Warehouse later levels increase from three to four/five crates, and factory tier 3 adds a five-crate layout. Gate levels 8–9 use walled goal vaults and level 10 uses two linked gates with the same mark. Sorting keeps four crates but raises the color-order cost up to 20 required pushes.

## Validation

- All 48 maps are 9×7, have equal crate/target counts, start with every crate off target, and have a verified reference solution.
- The offline solver reports minimum moves and the corresponding push count for each map.
- Factory solutions contain conveyor slides and improve on the same map without conveyors.
- Gate solutions trigger pressure plates and pass through the matching gates; the twin-gate level uses both gates.
- Sorting solutions cost more than the same geometry with all crates and targets treated as one kind.
- The real `main.lua` was executed under a mock `gfx / sys / fs / json` environment: all 48 reference move strings clear their levels, and all series, select, game, and win-overlay draw/hit regions stay inside `684×1182`, `1182×684`, `684×1216`, and `1216×684`.
