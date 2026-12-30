class_name Glyph
extends Control
## Small flat symbols drawn in code: upgrades, medals and tools.

var kind := "heart"
var color := UITheme.TEXT


func _init(k := "heart", px := 26.0, c := UITheme.TEXT) -> void:
	kind = k
	color = c
	custom_minimum_size = Vector2(px, px)
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	paint(self, kind, size / 2, minf(size.x, size.y) / 2.0, color)


static func _poly(on: CanvasItem, at: Vector2, r: float, c: Color, pts: Array) -> void:
	var out := PackedVector2Array()
	for p in pts:
		out.append(at + Vector2(p[0], p[1]) * r)
	on.draw_colored_polygon(out, c)


static func paint(on: CanvasItem, kind: String, at: Vector2, r: float, c: Color) -> void:
	var w := maxf(1.5, r * 0.2)
	match kind:
		"heart":
			on.draw_circle(at + Vector2(-.36, -.25) * r, r * .42, c, true, -1, true)
			on.draw_circle(at + Vector2(.36, -.25) * r, r * .42, c, true, -1, true)
			_poly(on, at, r, c, [[-.74, -.06], [.74, -.06], [0, .85]])
		"sword":
			_poly(on, at, r, c, [[.8, -.85], [.72, -.45], [-.2, .42], [-.42, .2], [.45, -.75]])
			on.draw_line(at + Vector2(-.62, .02) * r, at + Vector2(-.02, .62) * r, c, w, true)
			on.draw_line(at + Vector2(-.35, .35) * r, at + Vector2(-.8, .8) * r, c, w * 1.1, true)
		"clock":
			on.draw_arc(at, r * .75, 0, TAU, 28, c, w, true)
			on.draw_polyline([at + Vector2(0, -.42) * r, at, at + Vector2(.32, .18) * r], c, w, true)
		"wing":
			for i in 3:
				_poly(on, at, r, c, [[-.85, -.6 + i * .45], [.85 - i * .3, -.6 + i * .45], [.35 - i * .3, -.28 + i * .45], [-.6, -.28 + i * .45]])
		"burst":
			on.draw_colored_polygon(_star(at, 8, r * .9, r * .45), c)
		"star":
			on.draw_colored_polygon(_star(at, 5, r * .9, r * .4), c)
		"target":
			on.draw_arc(at, r * .75, 0, TAU, 28, c, w, true)
			on.draw_circle(at, r * .3, c, true, -1, true)
		"arrow":
			on.draw_line(at + Vector2(-.75, .75) * r, at + Vector2(.4, -.4) * r, c, w, true)
			_poly(on, at, r, c, [[.85, -.85], [.65, -.05], [.05, -.65]])
		"boot":
			_poly(on, at, r, c, [[-.55, -.85], [.05, -.85], [.05, .1], [.8, .35], [.8, .75], [-.55, .75]])
		"tent":
			_poly(on, at, r, c, [[0, -.8], [.9, .7], [.25, .7], [0, .1], [-.25, .7], [-.9, .7]])
		"tag":
			_poly(on, at, r, c, [[-.8, -.1], [-.1, -.8], [.8, -.7], [.7, .1], [0, .8]])
			on.draw_circle(at + Vector2(.42, -.38) * r, r * .14, UITheme.INK, true, -1, true)
		"coin":
			on.draw_circle(at + Vector2(0, .1) * r, r * .8, c.darkened(.35), true, -1, true)
			on.draw_circle(at, r * .8, c, true, -1, true)
			on.draw_arc(at, r * .52, 0, TAU, 24, c.darkened(.2), w * .6, true)
		"leaf":
			_poly(on, at, r, c, [[.8, -.8], [.7, .1], [.2, .6], [-.45, .5], [-.55, -.1], [0, -.65]])
			on.draw_line(at + Vector2(-.85, .85) * r, at + Vector2(-.3, .3) * r, c, w, true)
		"cross":
			_poly(on, at, r, c, [[-.28, -.8], [.28, -.8], [.28, -.28], [.8, -.28], [.8, .28], [.28, .28], [.28, .8], [-.28, .8], [-.28, .28], [-.8, .28], [-.8, -.28], [-.28, -.28]])
		"crown":
			_poly(on, at, r, c, [[-.85, -.5], [-.4, -.05], [0, -.75], [.4, -.05], [.85, -.5], [.65, .45], [-.65, .45]])
			_poly(on, at, r, c, [[-.65, .55], [.65, .55], [.65, .75], [-.65, .75]])
		"hammer":
			on.draw_line(at + Vector2(-.7, .75) * r, at + Vector2(.2, -.2) * r, c, w * 1.3, true)
			_poly(on, at, r, c, [[-.2, -.5], [.25, -.9], [.95, -.2], [.5, .25]])
		"laurel":
			for side in [-1.0, 1.0]:
				on.draw_arc(at, r * .72, PI / 2 - side * .3, PI / 2 - side * 2.5, 16, c, w * .7, true)
				for i in 5:
					var a: float = PI / 2 - side * (.5 + i * .45)
					on.draw_circle(at + Vector2.from_angle(a) * r * .74, r * .2, c, true, -1, true)
		"tick":
			on.draw_polyline([at + Vector2(-.5, .05) * r, at + Vector2(-.12, .42) * r, at + Vector2(.55, -.4) * r], c, w * 1.4, true)
		"lock":
			on.draw_arc(at + Vector2(0, -.2) * r, r * .38, PI, TAU, 14, c, w, true)
			_poly(on, at, r, c, [[-.6, -.2], [.6, -.2], [.6, .7], [-.6, .7]])


static func _star(at: Vector2, n: int, outer: float, inner: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n * 2:
		out.append(at + Vector2.from_angle(-PI / 2 + PI * i / n) * (outer if i % 2 == 0 else inner))
	return out
