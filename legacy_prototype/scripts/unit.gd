extends Node2D
## One soldier. Its shape shows its kind:
## circle = infantry, triangle = archer, diamond = cavalry, square = pikeman.
##
## Behaviour, in priority order:
##   1. Player gave a move order  -> walk there, then hold that spot.
##   2. Enemy within engage range -> break ranks and fight it.
##   3. Otherwise                 -> keep its slot in the army's formation.

const ArrowScript = preload("res://scripts/arrow.gd")

## Every unit alive this frame (refreshed by main.gd once per frame).
static var all_units: Array = []

# Tweak these numbers to balance the game.
#   range  = attack reach,  engage = how close an enemy must be before
#   the unit leaves the formation to fight it.
const STATS = {
	"infantry": {"hp": 100.0, "speed": 60.0, "range": 22.0, "engage": 90.0, "dmg": 10.0, "cooldown": 0.8},
	"pikeman": {"hp": 90.0, "speed": 45.0, "range": 38.0, "engage": 70.0, "dmg": 9.0, "cooldown": 1.0},
	"archer": {"hp": 50.0, "speed": 50.0, "range": 200.0, "engage": 210.0, "dmg": 8.0, "cooldown": 1.2},
	"cavalry": {"hp": 80.0, "speed": 120.0, "range": 24.0, "engage": 140.0, "dmg": 15.0, "cooldown": 1.0},
}

# Damage multiplier: COUNTER[attacker][defender]. Missing = 1.0
const COUNTER = {
	"infantry": {"cavalry": 1.5, "archer": 0.75, "pikeman": 1.3},
	"pikeman": {"cavalry": 2.5, "infantry": 0.8},
	"archer": {"infantry": 1.5, "cavalry": 0.5, "pikeman": 1.4},
	"cavalry": {"archer": 2.0, "infantry": 0.6, "pikeman": 0.4},
}

const CHARGE_BONUS := 1.5  # cavalry's first hit on a new target
const TEAM_COLORS = [Color(0.35, 0.6, 1.0), Color(1.0, 0.4, 0.35)]
const RADIUS := 9.0

var kind := "infantry"
var team := 0
var stats: Dictionary
var hp := 100.0
var max_hp := 100.0
var facing := 0.0
var selected := false

var army = null                   # the army this unit belongs to
var slot_offset := Vector2.ZERO   # its place in the formation
var detached := false             # true = player ordered it away from the formation
var hold_pos := Vector2.ZERO      # where a detached unit stands
var move_target = null            # Vector2 the player ordered it to walk to
var target = null                 # enemy unit it is fighting

var _retarget_timer := 0.0
var _attack_timer := 0.0
var _flash := 0.0
var _charge_ready := true


func setup(p_kind: String, p_team: int, p_army, p_slot: Vector2) -> void:
	kind = p_kind
	team = p_team
	army = p_army
	slot_offset = p_slot
	stats = STATS[kind]
	max_hp = stats.hp
	hp = max_hp
	add_to_group("units")
	add_to_group("team_%d" % team)


func order_move(point: Vector2) -> void:
	detached = true
	move_target = point
	target = null


func rejoin_formation() -> void:
	detached = false
	move_target = null


func _process(delta: float) -> void:
	_attack_timer -= delta
	_retarget_timer -= delta
	_flash = maxf(0.0, _flash - delta)

	if target != null and (not is_instance_valid(target) or target.hp <= 0
			or position.distance_to(target.position) > stats.engage * 1.6):
		target = null

	if _retarget_timer <= 0.0:
		_retarget_timer = 0.25 + randf() * 0.1
		if move_target == null:
			_find_target()

	var velocity := Vector2.ZERO
	if move_target != null:
		var to_point: Vector2 = move_target - position
		if to_point.length() < 6.0:
			hold_pos = move_target
			move_target = null
		else:
			velocity = to_point.normalized() * stats.speed
	elif target != null:
		var to_enemy: Vector2 = target.position - position
		facing = to_enemy.angle()
		if to_enemy.length() <= stats.range + RADIUS * 2.0:
			if _attack_timer <= 0.0:
				_attack()
		else:
			velocity = to_enemy.normalized() * stats.speed
	else:
		_charge_ready = true
		var home: Vector2 = hold_pos if detached else army.slot_world(slot_offset)
		var to_home := home - position
		var d := to_home.length()
		if d > 2.0:
			# Ease into the slot instead of overshooting it.
			velocity = to_home / d * minf(stats.speed, d * 4.0)
		elif not detached:
			facing = lerp_angle(facing, army.facing, 5.0 * delta)

	if velocity.length() > 5.0 and target == null:
		facing = lerp_angle(facing, velocity.angle(), 8.0 * delta)

	velocity += _separation()
	position += velocity * delta
	queue_redraw()


func _find_target() -> void:
	var best = target
	var best_dist: float = stats.engage
	if target != null:
		best_dist = position.distance_to(target.position) * 0.8  # prefer to stick with it
	for other in all_units:
		if other.team == team or other.hp <= 0:
			continue
		var d := position.distance_to(other.position)
		if d < best_dist:
			best_dist = d
			best = other
	if best != target:
		target = best
		_charge_ready = true


func _attack() -> void:
	_attack_timer = stats.cooldown
	var dmg: float = stats.dmg * COUNTER[kind].get(target.kind, 1.0)
	if kind == "cavalry" and _charge_ready:
		dmg *= CHARGE_BONUS
		_charge_ready = false
	if kind == "archer":
		var arrow = ArrowScript.new()
		arrow.position = position
		arrow.target = target
		arrow.damage = dmg
		get_parent().add_child(arrow)
	else:
		target.take_damage(dmg)


func take_damage(amount: float) -> void:
	hp -= amount
	_flash = 0.1
	if hp <= 0:
		queue_free()


func _separation() -> Vector2:
	# Push away from overlapping units so they don't stack on one spot.
	var push := Vector2.ZERO
	var min_dist := RADIUS * 2.2
	for other in all_units:
		if other == self:
			continue
		var d: Vector2 = position - other.position
		var l := d.length()
		if l < min_dist and l > 0.01:
			push += d / l * (min_dist - l) * 8.0
	return push


func _draw() -> void:
	var c: Color = Color.WHITE if _flash > 0.0 else TEAM_COLORS[team]

	# Shapes are drawn rotated so they point where the soldier faces.
	draw_set_transform(Vector2.ZERO, facing)
	match kind:
		"infantry":
			draw_circle(Vector2.ZERO, RADIUS, c)
		"pikeman":
			draw_rect(Rect2(-8, -8, 16, 16), c)
			draw_line(Vector2(6, 0), Vector2(26, 0), Color(0.85, 0.75, 0.55), 1.5)  # the pike
		"archer":
			draw_colored_polygon(PackedVector2Array([
				Vector2(10, 0), Vector2(-8, 9), Vector2(-8, -9)]), c)
		"cavalry":
			draw_colored_polygon(PackedVector2Array([
				Vector2(12, 0), Vector2(0, 8), Vector2(-12, 0), Vector2(0, -8)]), c)
	draw_set_transform(Vector2.ZERO, 0.0)

	if selected:
		draw_arc(Vector2.ZERO, RADIUS + 4.0, 0.0, TAU, 24, Color(0.4, 1.0, 0.4), 1.5)
	if hp < max_hp:
		draw_rect(Rect2(-10, -18, 20, 3), Color(0.25, 0.0, 0.0))
		draw_rect(Rect2(-10, -18, 20.0 * hp / max_hp, 3), Color(0.3, 1.0, 0.3))
