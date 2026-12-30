class_name MapPreview
extends Control
## A small picture of a battlefield: theme, terrain and rocks.

const COLORS := {"jungle": Color("4a7a56"), "mud": Color("5f4a31"), "rough": Color("77735f"), "hill": Color("a39d85")}
var theme_name := "meadow"
var features: Array = []
var rocks: Array = []


func _init(width := 330.0) -> void:
	custom_minimum_size = Vector2(width, width * BattleSim.SIZE.y / BattleSim.SIZE.x)
	clip_contents = true
	mouse_filter = MOUSE_FILTER_IGNORE


func show_map(theme_: String, list: Array, stones: Array) -> void:
	theme_name = theme_
	features = list
	rocks = stones
	queue_redraw()


func _draw() -> void:
	var k := size.x / BattleSim.SIZE.x
	var t: Dictionary = Ground.THEMES.get(theme_name, Ground.THEMES.meadow)
	draw_rect(Rect2(Vector2.ZERO, size), t.b)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * k)
	for f in features:
		if COLORS.has(f.type):
			var pts := PackedVector2Array()
			for i in 28:
				pts.append(Vector2(f.x, f.y) + Vector2.from_angle(TAU * i / 28) * Vector2(f.rx, f.ry))
			draw_colored_polygon(pts, COLORS[f.type])
	for f in features:
		match f.type:
			"river":
				var path := Terrain.smooth(f.points)
				draw_polyline(path, Ground.WATER_COLOR.lightened(0.1), f.width, true)
				for key in [["bridges", Color("b08d64")], ["fords", Color("8fb0c4")]]:
					for b in f.get(key[0], []):
						var s := Terrain._on_path(path, Vector2(b[0], b[1]))
						draw_line(s.pos - s.across * (f.width / 2 + 16), s.pos + s.across * (f.width / 2 + 16), key[1], 76.0)
			"mountain":
				var path := Terrain.smooth(f.points)
				draw_polyline(path, Color("5b5c61"), f.width, true)
				draw_polyline(path, Color("c9cac8"), f.width * 0.35, true)
			"house":
				draw_rect(Rect2(f.x - f.w / 2.0, f.y - f.h / 2.0, f.w, f.h), Color("9b9a92"))
	for o in rocks:
		draw_circle(Vector2(o.x, o.y), o.radius, {"water": Ground.WATER_COLOR, "trees": t.tree}.get(o.kind, Color("85868a")))
	# Where the two armies start.
	for team in 2:
		draw_rect(Rect2(700 if team == 0 else 1620, 480, 80, 440), Color(UnitRenderer.TEAM_COLORS[team], 0.8))
	draw_set_transform(Vector2.ZERO)
	draw_rect(Rect2(Vector2.ZERO, size), UITheme.LINE, false, 2.0)
