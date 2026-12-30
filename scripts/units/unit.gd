class_name Unit
extends RefCounted
## One soldier. Plain data, not a Node: hundreds of these are cheap to
## simulate, and the renderer draws them in batches.

enum State { IDLE, SEARCHING, MOVING, ATTACKING, DEAD }

var index := 0              # position in BattleSim.units
var team := 0
var data: UnitData
var formation: Formation

var pos := Vector2.ZERO
var prev_pos := Vector2.ZERO   # position one tick ago, for smooth drawing
var vel := Vector2.ZERO
var facing := 0.0
var slot := Vector2.ZERO       # offset from the formation's anchor

var state := State.IDLE
var hp := 100.0
var max_hp := 100.0
var damage := 10.0
var speed := 60.0
var cooldown := 1.0
var attack_range := 12.0
var charge_bonus := 0.0
var radius := 9.0

var target: Unit = null
var attackers := 0             # enemies currently targeting this unit
var attack_timer := 0.0
var think_timer := 0.0
var momentum := 0.0            # 0..1, builds while a charger gallops
var damage_aura := 0.0         # bonus from a nearby commander
var protect_aura := 0.0        # protection from a nearby shield guard
var kills := 0

# Ground and abilities.
var ground := 0                # Terrain flags underfoot
var hidden := false            # enemies cannot target it
var reveal_time := 0.0         # attacking gives a hidden soldier away
var slow_time := 0.0
var slow_factor := 1.0
var stamina := 1.0             # share of ground penalties ignored is 1 - this
var spawned := false           # appeared during the battle, belongs to nobody's barracks
var route := PackedVector2Array()
var route_step := 0
var route_goal := Vector2.ZERO
var can_see := true            # nothing solid between an archer and its target
var patient: Unit = null       # whom a medic is treating

# Purely visual, read by the renderer.
var selected := false
var flash := 0.0
var lunge := 0.0
var death_time := 0.0
var age := 1.0                 # 0..1 while popping into view
var glow := 0.0                # healed just now


func is_alive() -> bool:
	return hp > 0.0


func set_target(t: Unit) -> void:
	if t == target:
		return
	if target:
		target.attackers -= 1
	target = t
	if t:
		t.attackers += 1
