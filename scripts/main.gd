extends Node2D
## Battlefield: creates both armies and handles the player's controls.
##
## Both armies march in formation toward the nearest enemy automatically.
##
## Controls:
##   Left-drag        select units (click = select one)
##   Right-click      detach the selected units and move them there
##   F                selected units rejoin the formation
##   Space            halt / resume your army's march
##   1 / 2 / 3 / 4    select all infantry / archers / cavalry / pikemen
##   A                select your whole army
##   R                restart

const UnitScript = preload("res://scripts/unit.gd")
const ArmyScript = preload("res://scripts/army.gd")
const SPACING := 22.0

const COMPOSITION = {"pikeman": 20, "infantry": 20, "archer": 20, "cavalry": 10}

var player_army
var enemy_army
var dragging := false
var drag_start := Vector2.ZERO
var drag_end := Vector2.ZERO

@onready var units_node: Node2D = $Units
@onready var label: Label = $UI/Label


func _ready() -> void:
	randomize()
	player_army = _make_army(0, Vector2(250, 360), 0.0)
	enemy_army = _make_army(1, Vector2(1030, 360), PI)


func _make_army(team: int, pos: Vector2, facing: float):
	var army = ArmyScript.new()
	army.setup(team, pos, facing, UnitScript.TEAM_COLORS[team])
	add_child(army)
	army.spawn(units_node, COMPOSITION)
	return army


func _alive(team: int) -> Array:
	return get_tree().get_nodes_in_group("team_%d" % team).filter(
		func(u): return u.hp > 0)


func _process(_delta: float) -> void:
	# Main runs before its children, so units see a fresh list every frame.
	UnitScript.all_units = get_tree().get_nodes_in_group("units")

	var mine := _alive(0).size()
	var theirs := _alive(1).size()
	var status := "Blue (you): %d   vs   Red: %d" % [mine, theirs]
	if not player_army.marching:
		status += "   [HALTED]"
	if theirs == 0:
		status += "      VICTORY!  Press R to play again"
	elif mine == 0:
		status += "      DEFEAT.  Press R to try again"
	label.text = status + "\nDrag = select | Right-click = move | F = rejoin | Space = halt/march" \
		+ " | 1/2/3/4 = infantry/archers/cavalry/pikemen | A = all | R = restart"


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				dragging = true
				drag_start = event.position
				drag_end = event.position
			else:
				dragging = false
				_select_in_rect(Rect2(drag_start, drag_end - drag_start).abs().grow(10.0))
			queue_redraw()
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_order_move(event.position)
	elif event is InputEventMouseMotion and dragging:
		drag_end = event.position
		queue_redraw()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: _select_where(func(u): return u.kind == "infantry")
			KEY_2: _select_where(func(u): return u.kind == "archer")
			KEY_3: _select_where(func(u): return u.kind == "cavalry")
			KEY_4: _select_where(func(u): return u.kind == "pikeman")
			KEY_A: _select_where(func(_u): return true)
			KEY_F:
				for u in _selected():
					u.rejoin_formation()
			KEY_SPACE: player_army.marching = not player_army.marching
			KEY_R: get_tree().reload_current_scene()


func _selected() -> Array:
	return _alive(0).filter(func(u): return u.selected)


func _select_in_rect(rect: Rect2) -> void:
	_select_where(func(u): return rect.has_point(u.position))


func _select_where(predicate: Callable) -> void:
	for u in _alive(0):
		u.selected = predicate.call(u)


func _order_move(point: Vector2) -> void:
	var sel := _selected()
	if sel.is_empty():
		return
	# Group by kind so each troop type stays together.
	sel.sort_custom(func(a, b): return a.kind < b.kind)
	var cols := int(ceil(sqrt(sel.size())))
	var rows := int(ceil(float(sel.size()) / cols))
	for i in sel.size():
		var c: int = i % cols
		var r: int = floori(float(i) / cols)
		sel[i].order_move(point + Vector2(
			(c - (cols - 1) / 2.0) * SPACING,
			(r - (rows - 1) / 2.0) * SPACING))


func _draw() -> void:
	if dragging:
		var r := Rect2(drag_start, drag_end - drag_start).abs()
		draw_rect(r, Color(0.4, 1.0, 0.4, 0.15))
		draw_rect(r, Color(0.4, 1.0, 0.4), false, 1.0)
