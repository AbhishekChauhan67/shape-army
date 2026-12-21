extends Node2D
## An army keeps its units in a battle formation and marches the whole
## formation toward the nearest enemy, wheeling to face them as it goes.
##
## Formation (front to back):  pikemen -> infantry -> archers,
## with cavalry split onto both flanks.
##
## The node's position is the formation's anchor (front-center), and
## `facing` is the direction the formation points.

const UnitScript = preload("res://scripts/unit.gd")

const SPACING := 22.0      # distance between soldiers in a rank
const FILES := 10          # soldiers per rank (formation width)
const MARCH_SPEED := 38.0  # slower than the slowest unit so ranks keep up
const TURN_SPEED := 0.7    # how fast the formation wheels (radians/second)
const MAX_LAG := 28.0      # if ranks fall behind more than this, slow down

var team := 0
var facing := 0.0
var marching := true
var color := Color.WHITE
var units: Array = []


func setup(p_team: int, start_pos: Vector2, p_facing: float, p_color: Color) -> void:
	team = p_team
	position = start_pos
	facing = p_facing
	color = p_color


func spawn(parent: Node, composition: Dictionary) -> void:
	var x := 2.0 * SPACING  # front rank, then each block goes further back
	x = _place_block(parent, "pikeman", composition.get("pikeman", 0), FILES, x, 0.0)
	x = _place_block(parent, "infantry", composition.get("infantry", 0), FILES, x - 8.0, 0.0)
	_place_block(parent, "archer", composition.get("archer", 0), FILES, x - 16.0, 0.0)

	var cav: int = composition.get("cavalry", 0)
	var flank := (FILES - 1) / 2.0 * SPACING + 50.0
	var left := ceili(cav / 2.0)
	_place_block(parent, "cavalry", left, 2, SPACING, -flank)
	_place_block(parent, "cavalry", cav - left, 2, SPACING, flank)


## Places `count` units in a block whose front rank sits at front_x.
## Returns the x where the next block (behind this one) should start.
func _place_block(parent: Node, kind: String, count: int, files: int,
		front_x: float, center_y: float) -> float:
	if count <= 0:
		return front_x
	for i in count:
		var f: int = i % files
		var r: int = floori(float(i) / files)
		var offset := Vector2(front_x - r * SPACING,
			center_y + (f - (files - 1) / 2.0) * SPACING)
		var u = UnitScript.new()
		u.setup(kind, team, self, offset)
		u.position = slot_world(offset)
		u.facing = facing
		parent.add_child(u)
		units.append(u)
	return front_x - ceili(float(count) / files) * SPACING


## Where a formation slot is in the world right now.
func slot_world(offset: Vector2) -> Vector2:
	return position + offset.rotated(facing)


func _process(delta: float) -> void:
	units = units.filter(func(u): return is_instance_valid(u) and u.hp > 0)
	queue_redraw()
	if units.is_empty() or not marching:
		return

	var goal = _nearest_enemy()
	if goal == null:
		return

	var to_goal: Vector2 = goal.position - position
	facing = rotate_toward(facing, to_goal.angle(), TURN_SPEED * delta)

	# Slow down while wheeling, and wait for ranks that fell behind.
	var turn_factor := clampf(cos(angle_difference(facing, to_goal.angle())), 0.0, 1.0)
	var lag_factor := 1.0 if _average_lag() < MAX_LAG else 0.25
	if to_goal.length() > 30.0:
		position += Vector2.from_angle(facing) * MARCH_SPEED * turn_factor * lag_factor * delta


func _nearest_enemy():
	var best = null
	var best_dist := INF
	for u in UnitScript.all_units:
		if u.team == team or u.hp <= 0:
			continue
		var d := position.distance_to(u.position)
		if d < best_dist:
			best_dist = d
			best = u
	return best


## How far, on average, marching soldiers are from their formation slots.
func _average_lag() -> float:
	var total := 0.0
	var n := 0
	for u in units:
		if u.target != null or u.detached:
			continue
		total += u.position.distance_to(slot_world(u.slot_offset))
		n += 1
	return total / n if n > 0 else 0.0


func _draw() -> void:
	if units.is_empty():
		return
	# A banner at the formation's anchor.
	draw_line(Vector2.ZERO, Vector2(0, -34), Color(0.85, 0.8, 0.7), 2.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(0, -34), Vector2(18, -29), Vector2(0, -24)]), color)
