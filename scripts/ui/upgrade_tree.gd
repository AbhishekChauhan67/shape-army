class_name UpgradeTree
extends Control
## The upgrades as a web around the army. Blue is owned, cream can be bought.

const TILE := 56.0
const ROOT := 78.0
var _tiles := {}
var _shown := {}                # how much of each link is lit, for animation


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	for id in UpgradeManager.defs:
		var b := UITheme.button("", _buy.bind(id))
		b.size = Vector2(TILE, TILE)
		b.custom_minimum_size = b.size
		b.draw.connect(_paint_tile.bind(b, id))
		add_child(b)
		_tiles[id] = b
		_shown[id] = 1.0 if UpgradeManager.level(id) > 0 else 0.0
	resized.connect(_place)
	_place()
	refresh()
	var n := 0
	for id in _tiles:
		UITheme.pop(_tiles[id], 0.012 * n)
		n += 1


func spot(id: String) -> Vector2:
	if id == "":
		return size / 2
	var p: Array = UpgradeManager.defs[id].pos
	return size / 2 + Vector2(p[0], p[1]) * minf(size.x / 960.0, size.y / 700.0)


func _place() -> void:
	for id in _tiles:
		_tiles[id].position = spot(id) - Vector2(TILE, TILE) / 2
	queue_redraw()


func refresh() -> void:
	for id in _tiles:
		var b: Button = _tiles[id]
		var d: Dictionary = UpgradeManager.defs[id]
		var foot := "Complete" if UpgradeManager.is_maxed(id) else "%d gold" % UpgradeManager.price(id)
		if not UpgradeManager.requirement_met(id):
			foot = "Needs %s first" % UpgradeManager.defs[d.requires].name
		b.tooltip_text = "%s   (%s)\n%s\nLevel %d of %d.  %s" % [d.name, d.branch, d.desc, UpgradeManager.level(id), d.max, foot]
		b.disabled = not UpgradeManager.can_buy(id)
		var owned := UpgradeManager.level(id) > 0
		var buyable := not b.disabled
		var face := UITheme.CREAM if buyable else (Color("35363b") if owned else Color("48494d"))
		for state in ["normal", "hover", "pressed", "disabled"]:
			var s := UITheme.keycap(face.lightened(0.1) if state == "hover" else face, state == "pressed")
			if owned:
				s.set_border_width_all(3)
				s.border_color = UITheme.ACCENT
			b.add_theme_stylebox_override(state, s)
		b.queue_redraw()
	queue_redraw()


func _buy(id: String) -> void:
	if UpgradeManager.buy(id):
		AudioManager.play("buy", -4)
		UITheme.pop(_tiles[id], 0.0, 0.75)
		if _shown[id] < 1.0:
			create_tween().tween_method(func(v: float):
				_shown[id] = v
				queue_redraw(), 0.0, 1.0, 0.35)


func _draw() -> void:
	for id in _tiles:
		var a := spot(UpgradeManager.defs[id].requires)
		var b := spot(id)
		draw_line(a, b, Color("55565b"), 2.0, true)
		if _shown[id] > 0.0:
			draw_line(a, a.lerp(b, _shown[id]), UITheme.ACCENT, 3.5, true)
	var c := size / 2
	var box := UITheme.keycap(Color("35363b"))
	box.set_border_width_all(4)
	box.border_color = UITheme.ACCENT
	draw_style_box(box, Rect2(c - Vector2(ROOT, ROOT) / 2, Vector2(ROOT, ROOT)))
	draw_circle(c, 20, UITheme.CREAM, true, -1, true)
	draw_arc(c, 14, 0, TAU, 30, Color("b5b1a4"), 2.0, true)


func _paint_tile(b: Button, id: String) -> void:
	var d: Dictionary = UpgradeManager.defs[id]
	var lv := UpgradeManager.level(id)
	var col := UITheme.INK if not b.disabled else (UITheme.CREAM if lv > 0 else Color("85868a"))
	Glyph.paint(b, d.icon, Vector2(TILE / 2, TILE / 2 - 4), 14, col)
	# One pip per level.
	var n := int(d.max)
	var w := minf(6.0, 44.0 / n)
	for i in n:
		b.draw_rect(Rect2(TILE / 2 - n * w / 2 + i * w + 0.5, TILE - 13, w - 1.5, 3.5), UITheme.ACCENT if i < lv else Color(col, 0.3))
	if UpgradeManager.is_maxed(id):
		b.draw_circle(Vector2(TILE - 3, 3), 8, UITheme.ACCENT, true, -1, true)
		Glyph.paint(b, "tick", Vector2(TILE - 3, 3), 7, Color.WHITE)
		return
	var font := UITheme.font(700)
	var text := str(UpgradeManager.price(id))
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 24
	b.draw_style_box(UITheme.box(Color("18181b"), Color.TRANSPARENT, 0, 4), Rect2(TILE / 2 - wide / 2, TILE - 1, wide, 17))
	b.draw_circle(Vector2(TILE / 2 - wide / 2 + 9, TILE + 7.5), 4.5, UITheme.GOLD if UpgradeManager.requirement_met(id) else UITheme.DIM, true, -1, true)
	b.draw_string(font, Vector2(TILE / 2 - wide / 2 + 17, TILE + 12), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UITheme.TEXT if UpgradeManager.requirement_met(id) else UITheme.DIM)
