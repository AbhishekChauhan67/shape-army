class_name CameraController
extends Camera2D
## WASD to move, wheel or pinch to zoom, middle-drag or two-finger scroll to pan.

const MIN_ZOOM := 0.45
const MAX_ZOOM := 2.6
const KEY_SPEED := 760.0
var _intro := 0.0

var _goal := BattleSim.SIZE / 2
var _goal_zoom := 0.62
var _panning := false
var effects: EffectsLayer


func _ready() -> void:
	reset()


func reset() -> void:
	_goal = BattleSim.SIZE / 2 + Vector2(0, 60)
	_goal_zoom = 0.6
	position = _goal
	zoom = Vector2.ONE * _goal_zoom


func _process(delta: float) -> void:
	var dir := Vector2.ZERO
	if not Input.is_key_pressed(KEY_META) and not Input.is_key_pressed(KEY_CTRL) and get_viewport().gui_get_focus_owner() == null:
		dir.x = float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		dir.y = float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	if dir != Vector2.ZERO:
		_goal += dir.normalized() * KEY_SPEED * delta / _goal_zoom
	_goal = _goal.clamp(Vector2(-100, -100), BattleSim.SIZE + Vector2(100, 200))
	# Frame-rate independent easing.
	var k := 1.0 - exp(-14.0 * delta)
	position = position.lerp(_goal, k)
	zoom = zoom.lerp(Vector2.ONE * _goal_zoom, k if _intro <= 0.0 else 1.0 - exp(-6.0 * delta))
	_intro -= delta
	if effects:
		effects.shake = maxf(effects.shake - delta * 1.6, 0.0)
		offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * effects.shake * 7.0 / zoom.x


## Starts close to `at` and glides out to the whole field.
func intro(at: Vector2) -> void:
	_intro = 0.9
	position = at
	zoom = Vector2.ONE * _goal_zoom * 1.25


func _unhandled_input(event: InputEvent) -> void:
	if _intro > 0.0 and event is InputEventMouseButton:
		_intro = 0.0           # never move the field under a player who is already drawing
		position = _goal
		zoom = Vector2.ONE * _goal_zoom
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_at(event.position, 1.0 + 0.12 * maxf(event.factor, 0.3))
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_at(event.position, 1.0 / (1.0 + 0.12 * maxf(event.factor, 0.3)))
	elif event is InputEventMouseMotion and _panning:
		_goal -= event.relative / zoom.x
		position = _goal
	elif event is InputEventMagnifyGesture:
		zoom_at(event.position, event.factor)
	elif event is InputEventPanGesture:
		_goal += event.delta * 14.0 / zoom.x


## Zooms while keeping the point under the mouse in place.
func zoom_at(screen: Vector2, factor: float) -> void:
	var before := _goal_zoom
	_goal_zoom = clampf(_goal_zoom * factor, MIN_ZOOM, MAX_ZOOM)
	var from_centre := screen - get_viewport_rect().size / 2
	_goal += from_centre / before - from_centre / _goal_zoom


func focus_on(units: Array[Unit]) -> void:
	if units.is_empty():
		return
	var box := Rect2(units[0].pos, Vector2.ZERO)
	for u in units:
		box = box.expand(u.pos)
	box = box.grow(140)
	var view := get_viewport_rect().size - Vector2(300, 260)
	_goal_zoom = clampf(minf(view.x / box.size.x, view.y / box.size.y), 0.6, 1.5)
	# The toolbar covers the bottom of the screen, so aim slightly lower.
	_goal = box.get_center() + Vector2(0, 50) / _goal_zoom
