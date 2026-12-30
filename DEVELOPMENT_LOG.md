# Development log

## 0.3.0 (2026-12-30)

- 20 more levels (31 to 50) in two new regions, The Drowned Coast and The Ashlands, each with its own ground colours.
- The army capacity is gone. Each class has a troop cap (`UnitData.cap`, `cap_every`), worked out in `EconomyManager.troop_cap`. Spearmen now unlock after level 1. The Larger Camp upgrade raises all caps, so levels already bought keep their value. Saves holding more soldiers than a cap keep them as spares.
- Fixed: `EnemyStrategy.compose` divided large budgets by an outdated sum and could overspend by about 5%.
- Levels 10, 12, 13, 17, 19 and 30 were eased for the new caps.

Tested with bots starting at different levels with an estimated purse, not with one continuous campaign.

## 0.2.0 (2026-12-30)

New look, terrain, eight classes, 20 levels, medals, 14 upgrades and five music tracks.

- `Terrain` bakes the ground into a grid of flags. Soldiers walk straight unless a wall is in the way, then follow an A* path. At most six searches run per tick.
- Cover, stealth and abilities are fields of `UnitData`; the rules are in `CombatSystem` and `UnitAI`.
- Music: menu, deployment, battle, victory and defeat, crossfaded by `AudioManager.music`.
- Enemies from level 11 on are veterans (+12% rising to +82% health and damage), because the player has upgrades by then. The level screen says so.
- Fixed: graphics batches drew uninitialised memory until their first use, seen as green streaks while deploying.

Measured alone at 2560x1600, high graphics, Radeon Pro 5500M: 120 fps with 100 and 300 soldiers, 90 fps with 500.

Bots without tactics have beaten every level, though one random army in four got stuck at level 25. Levels 11 to 30 were tested with an estimated purse instead of one continuous campaign. Nobody has judged the music by ear or the difficulty by hand.

The sections below describe 0.1.0.

## Status: beta 0.1.0 (2026-12-30)

All five phases are implemented.

| Phase | Contents |
|---|---|
| 1. Core | Menu, battlefield, placement, battle, victory and defeat |
| 2. Tactics | Eight drawing tools, undo, selection, moving, copy, save and load, five orders, camera |
| 3. Combat | Seven classes, pooled projectiles, counters, charge, brace, shields, auras, enemy AI, effects |
| 4. Campaign | 10 levels, gold, recruitment, losses, unlocks, 10 upgrades, validated saves with backup |
| 5. Polish | Sandbox, simulator, settings, synthesized audio, universal macOS app |

## Architecture

- `BattleSim` is pure data at a fixed 30 ticks per second. Drawing interpolates between ticks. There are no nodes or physics bodies per soldier.
- `SpatialGrid` answers neighbour and target queries. `Batch` draws each class with one MultiMesh.
- Interfaces are built in code, so the `.tscn` files only attach scripts. The suggested `scenes/units`, `scenes/projectiles` and `scenes/ui` folders are not needed for that reason.

## Measured performance

2019 MacBook Pro, i9-9880H, 2560x1600 pixel window, high graphics, 1x speed. macOS picked the **Intel UHD 630**, not the Radeon. The frame rate is capped at 120.

| Soldiers at start | Average fps | Slowest frame | Simulation per tick (avg / p95) |
|---|---|---|---|
| 100 | 120 | 26 ms | 0.5 / 1.1 ms |
| 300 | 120 | 13 ms | 2.3 / 3.6 ms |
| 500 | 113 | 76 ms (one spike) | 3.5 / 6.1 ms |
| 800 | not measured | | 8.7 / 10.7 ms |

A tick must stay under 33 ms at 1x and 11 ms at 3x. Frame rates at 3x were not measured. If a frame cannot keep up, the battle slows down instead of the frame rate.

## Verified

- 162 unit checks, and 58 play-test checks that use synthetic mouse and keyboard input in a real window
- The campaign was won by a bot without tactics on 4 of 4 seeds with the final balance, in 10 to 16 battles

## Not verified

- Apple Silicon: the build contains arm64 code but has only run on Intel
- Sound: files load and play without errors, but nobody has judged the mix by ear
- Trackpad pinch and scroll, and real hand play for feel and difficulty

## Bugs found and fixed

- Soldiers were invisible: Godot cached empty bounds for each batch and culled it. The play-test now checks pixels.
- Screens opened at zero size because of an anchor preset.
- Infantry beat every class at equal gold. All classes were rebalanced.

## Known limitations

- Soldiers of one formation march at the pace of its slowest member.
- Sandbox layouts are not saved between sessions; saved formations are.
- Commanders do not win fights on their own at their price, by design.

## Next

1. Play the campaign by hand and adjust `budget` and `reward` in the level files.
2. Find the cause of the single slow frame at 500 soldiers.
3. Developer ID signing and notarization, if the app will be shared.
