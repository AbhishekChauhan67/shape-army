# Shape Legion

A 2D strategy auto-battler for macOS. Every soldier is a geometric shape. Draw formations on the battlefield, give each one an order, press FIGHT and watch two armies fight.

**[Download for macOS](https://github.com/AbhishekChauhan67/shape-army/releases/latest)** (Intel and Apple Silicon). See [Run](#run) for the first launch.

![A battle at a river crossing](docs/river.jpg)

| Deploying | Upgrades |
|---|---|
| ![Drawing up an army](docs/deploy.jpg) | ![Upgrade tree and recruiting](docs/upgrades.jpg) |

- **Campaign**: 50 levels in five regions, gold, recruitment, unlocks, medals and an upgrade tree
- **Sandbox**: place both armies by hand or fill them at random, on five battlefields
- **Battle Simulator**: set two armies by numbers and watch, with 100, 300 and 500 soldier stress tests

| Shape | Class | Unlocked by level | Troop cap then | Grows by 1 every | Ability |
|---|---|---|---|---|---|
| Circle | Infantry | start | 30 | 2 levels | Cheap and steady |
| Square | Spearman | 1 | 20 | 2 levels | Cancels cavalry charges |
| Diamond | Cavalry | 2 | 12 | 3 levels | Hits far harder at full gallop |
| Triangle | Archer | 3 | 15 | 3 levels | Long range |
| Hexagon | Shield Guard | 5 | 10 | 3 levels | Blocks the front, shields neighbours |
| Pentagon | Knight | 6 | 8 | 4 levels | Heavy armour |
| Star | Commander | 8 | 1 | 10 levels | Allies nearby deal +20% damage |
| Cross | Medic | 10 | 5 | 5 levels | Heals the most wounded ally in reach |
| Leaf | Ranger | 12 | 10 | 4 levels | Ignores mud and jungle, shoots from jungle unseen |
| Chevron | Berserker | 14 | 10 | 4 levels | Stronger and faster the more it bleeds |
| Crescent | Frost Mage | 16 | 6 | 5 levels | Slows victims to half speed |
| Kite | Assassin | 18 | 8 | 5 levels | Invisible until it strikes, hunts archers and support |
| Trapezoid | Catapult | 20 | 4 | 6 levels | Area damage, shoots over mountains |
| Hourglass | Splitter | 22 | 10 | 4 levels | Breaks into two smaller soldiers when it falls |
| Octagon | Titan | 25 | 2 | 5 levels | Blows hit a whole group and throw it back |

## Terrain

| Ground | Effect |
|---|---|
| River | Cannot be crossed except at bridges and fords (fords: 40% speed). Arrows fly over it. |
| Mountains, houses | Block movement and arrows. Catapults shoot over them. |
| Mud | 45% speed, so no cavalry charges |
| Rough ground | 70% speed |
| Jungle | Hides soldiers until an enemy is close. The first strike from hiding deals +40%. Arrows do 35% less. 80% speed. |
| Hill | +15% damage against enemies below, +20% range |

In the campaign you cannot see hidden enemies either: "+?" beside the enemy count means somebody is out there.

## Requirements

- macOS 11 or later on Intel, macOS 13 or later on Apple Silicon
- [Godot 4.7](https://godotengine.org/download) or later to run from source or export. There is no C# in the project, so either edition works.

## Run

**The app:** download the zip from [Releases](https://github.com/AbhishekChauhan67/shape-army/releases/latest), unzip it and move Shape Legion to Applications. The app is not notarized by Apple, so macOS blocks the first launch: try to open it once, then go to System Settings > Privacy & Security and click Open Anyway.

**From source:** import `project.godot` in Godot and press F5, or run `tools/godot.sh 3600` (the number is a time limit in seconds; set `GODOT` if Godot is not at `/Applications/Godot_mono.app`).

## Controls

| Input | Action |
|---|---|
| Left-drag | Draw with the current tool, or box-select |
| Click / double-click / Alt-click (Select) | Formation / whole class / one soldier. Shift adds. |
| Drag a selection | Move it (before the battle) |
| Right-click | Before battle: move the selection there. In battle: retreat to that point. |
| WASD, middle-drag, two-finger scroll | Move the camera |
| Wheel, pinch | Zoom |
| F | Focus on your army |
| Space | Pause or resume |
| 1 to 9 | Choose one of the first nine classes |
| Q T B L X O P E | Select, Single, Brush, Line, Rectangle, Circle, Freehand, Eraser |
| [ and ] | Fewer or more ranks |
| H M C R G | Hold, March, Charge, Retreat, Follow commander |
| Cmd+Z, Cmd+C, Cmd+V, Cmd+S, Cmd+A | Undo, copy, paste, save formation, select all |
| Delete | Remove the selection |
| Tab | Switch sides (sandbox) |
| Enter | Start the battle |
| Esc | Deselect, or open the menu |

## Campaign rules

- There is no limit on the army as a whole. Every class has its own troop cap, which rises as you beat levels. The Larger Camp upgrade adds 3% to every cap, at least one soldier.
- Drawing uses soldiers from your barracks first, then recruits more with gold.
- After a win 80% of the fallen recover, after a loss 75%. If you are left with almost nothing, an emergency levy tops up your gold.
- Leaving or restarting an unfinished battle costs nothing.

## Export the macOS app

1. Install the export templates once: Godot > Editor > Manage Export Templates.
2. Run `tools/godot.sh 120 --headless --export-release macOS "builds/Shape Legion.app"`, or use Project > Export > macOS.

The build is universal (x86_64 and arm64).

## Save files

`~/Library/Application Support/Godot/app_userdata/Shape Legion/save.json`, plus an automatic `.bak`. Damaged saves are recovered from the backup.

## Tests

```sh
tools/test.sh                    # unit tests, four processes
tools/playtest.sh /tmp/shots     # plays the real game in windows and saves screenshots
tools/playtest.sh /tmp/shots stress                          # frame rates; run it alone
tools/campaign.sh 1              # bots play the campaign in 13 stretches; the number is a seed
tools/matchups.sh ranger titan   # class balance table
tools/godot.sh 40 --headless res://tests/benchmark.tscn -- perf       # simulation cost; run it alone
```

## Changing the game

- **Classes**: `resources/units/*.tres`. A new file is a new class. `cap` and `cap_every` set its troop cap.
- **Levels**: `data/campaign_levels/*.json`. `terrain` holds the ground, `ambush` extra hidden troops, `veteran` the enemy's bonus to health and damage, `max_units` the largest enemy army (200 if left out). **Upgrades**: `data/balance/upgrades.json`.
- **Sound and icon**: generated by `tools/generate_audio.py` and `tools/generate_icon.py`.

`legacy_prototype/` is the earlier Shape Army prototype. The game does not use it.
