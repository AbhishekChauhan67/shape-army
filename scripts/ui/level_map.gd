class_name LevelMap
extends Control
## Ten numbered keys joined by a road, bottom to top, one region at a time.

signal picked(number: int)
const KEY := 62.0
## Where each level of a region sits, in units of one key step.
const SPOTS: Array[Vector2] = [Vector2(0, 0), Vector2(-.6, -1), Vector2(.6, -1), Vector2(1.2, -2), Vector2(0, -2), Vector2(-1.2, -2), Vector2(-1.2, -3), Vector2(0, -3), Vector2(1.2, -3), Vector2(0, -4)]

var region := 0
var chosen := 1
var _keys: Array[Button] = []


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(420, 560)
	resized.connect(_place)


func show_region(r: int) -> void:
	region = r
	UITheme.clear(self)
	_keys.clear()
	for i in 10:
		var n := r * 10 + i + 1
		if n > GameManager.levels.size():
			break
		var b := UITheme.button(str(n), func(): picked.emit(n), GameManager.levels[n - 1].name)
		b.custom_minimum_size = Vector2(KEY, KEY)
		b.size = b.custom_minimum_size
		b.add_theme_font_size_override("font_size", 26)
		b.draw.connect(_paint_medals.bind(b, n))
		add_child(b)
		_keys.append(b)
		UITheme.pop(b, 0.03 * i)
	_place()
	choose(chosen)


func choose(n: int) -> void:
	chosen = n
	for i in _keys.size():
		var number := region * 10 + i + 1
		var open := GameManager.is_level_open(number)
		var beaten: bool = SaveManager.data.campaign_level >= number
		var face := UITheme.CREAM if open and not beaten else (Color("6b6c70") if beaten else Color("2a2a2d"))
		for state in ["normal", "hover", "pressed"]:
			var s := UITheme.keycap(face.lightened(0.1) if state == "hover" else face, state == "pressed")
			if number == chosen:
				s.shadow_color = Color(UITheme.CREAM, 0.35)
				s.shadow_size = 12
				s.shadow_offset = Vector2.ZERO
			_keys[i].add_theme_stylebox_override(state, s)
		for key in ["font_color", "font_hover_color", "font_pressed_color"]:
			_keys[i].add_theme_color_override(key, UITheme.INK if open and not beaten else (UITheme.TEXT if beaten else Color("5c5c60")))
	queue_redraw()


func _spot(i: int) -> Vector2:
	var step := minf((size.y - KEY - 30) / 4.0, 118.0)
	return Vector2(size.x / 2, size.y / 2 + step * 2.0) + SPOTS[i] * Vector2(minf(size.x / 3.2, 118.0), step)


func _place() -> void:
	for i in _keys.size():
		_keys[i].position = _spot(i) - Vector2(KEY, KEY) / 2
	queue_redraw()


func _draw() -> void:
	for i in _keys.size() - 1:
		var a := _spot(i)
		var b := _spot(i + 1)
		if SaveManager.data.campaign_level >= region * 10 + i + 1:
			draw_line(a, b, UITheme.ACCENT, 4.0, true)
		else:
			draw_dashed_line(a, b, Color("55565b"), 3.0, 7.0)


func _paint_medals(b: Button, n: int) -> void:
	var have := int(SaveManager.data.medals.get(str(n), 0))
	if have == 0:
		return
	for i in 3:
		Glyph.paint(b, GameManager.MEDALS[i][1], Vector2(KEY / 2 + (i - 1) * 16, KEY - 12), 6.5, UITheme.GOLD if have & GameManager.MEDALS[i][0] else Color(0, 0, 0, 0.3))
