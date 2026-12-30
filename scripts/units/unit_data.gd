class_name UnitData
extends Resource
## Balance sheet for one military class. Every class is a .tres file in
## res://resources/units, so a new class needs a new file and no new code.

@export var id: String = ""
@export var display_name: String = ""
@export var role: String = ""
@export_multiline var description: String = ""
@export var sort_order: int = 0

@export_group("Look")
## Any name known to ShapeLib.points()
@export var shape: String = "circle"
@export var radius: float = 9.0
@export var outline: float = 0.22

@export_group("Stats")
@export var max_hp: float = 100.0
@export var speed: float = 60.0
@export var damage: float = 10.0
@export var attack_range: float = 12.0
@export var cooldown: float = 0.9
@export var detection: float = 170.0
@export var cost: int = 10
## Campaign level that must be beaten to unlock this class (0 = from the start).
@export var unlock_level: int = 0
## Troop cap in the campaign: how many of them the player may have on the day
## the class unlocks. It grows by one every `cap_every` levels after that.
@export var cap: int = 10
@export var cap_every: int = 3
## Which upgrade branch improves it: infantry, cavalry or ranged.
@export var branch: String = "infantry"

@export_group("Ranged")
@export var ranged: bool = false
@export var projectile_speed: float = 420.0
## Ranged units step back when a melee enemy is closer than this.
@export var keep_distance: float = 0.0

@export_group("Specials")
## Damage multiplier against a class id, e.g. {"cavalry": 2.0}
@export var bonus_vs: Dictionary = {}
## Extra damage at full gallop (1.5 = +150%).
@export var charge_bonus: float = 0.0
## Braced units cancel charge damage and hurt whoever charged them.
@export var braced: bool = false
## Share of frontal damage blocked (0..1).
@export var block_melee: float = 0.0
@export var block_projectile: float = 0.0
@export var aura_radius: float = 0.0
## Aura: extra damage dealt by nearby allies.
@export var aura_damage: float = 0.0
## Aura: share of damage nearby allies ignore.
@export var aura_protection: float = 0.0

@export_group("Abilities")
## Short name of the special ability, shown on cards.
@export var ability: String = ""
## Health given to the most wounded ally in `heal_range` at every "attack".
@export var heal: float = 0.0
@export var heal_range: float = 0.0
## Extra damage, attack speed and pace as health runs out (1.0 = +100%).
@export var rage: float = 0.0
## Cannot be targeted until it strikes or an enemy comes very close.
@export var stealth: bool = false
## Extra damage when striking from hiding (1.0 = +100%).
@export var ambush: float = 0.0
## Goes far out of its way for the classes in bonus_vs.
@export var hunter: bool = false
## Hits also hurt everybody this close to the target.
@export var splash: float = 0.0
## Shots fly over allies and walls and land where they were aimed.
@export var lobbed: bool = false
## Hits slow the victim to this share of its speed for `slow_time` seconds.
@export var slow_factor: float = 1.0
@export var slow_time: float = 0.0
@export var knockback: float = 0.0
## Mud, water and jungle do not slow it down.
@export var pathfinder: bool = false
## On death, leaves this many smaller soldiers of class `split_into`.
@export var split_count: int = 0
@export var split_into: String = ""
