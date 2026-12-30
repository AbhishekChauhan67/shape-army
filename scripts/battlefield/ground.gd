class_name Ground
extends Node2D
## The battlefield surface: tinted noise, subtle grid, border and obstacles.

const THEMES := {
	"meadow": {"a": Color("2e3027"), "b": Color("393b2f"), "tree": Color("52685a"), "drift": Color(0.85, 0.95, 0.6, 0.3)},
	"autumn": {"a": Color("393229"), "b": Color("453c30"), "tree": Color("a0693a"), "drift": Color(0.9, 0.55, 0.25, 0.6)},
	"dust": {"a": Color("a59c7d"), "b": Color("b6ad8c"), "tree": Color("6d7348"), "drift": Color(1.0, 0.95, 0.8, 0.4)},
	"snow": {"a": Color("87929a"), "b": Color("9ba5ab"), "tree": Color("4d6b68"), "drift": Color(1, 1, 1, 0.8)},
	"dusk": {"a": Color("26262c"), "b": Color("313038"), "tree": Color("40555a"), "drift": Color(1.0, 0.7, 0.35, 0.6)},
	"jungle": {"a": Color("222d26"), "b": Color("2c3a2f"), "tree": Color("4a7a56"), "drift": Color(0.7, 1.0, 0.6, 0.5)},
	"coast": {"a": Color("3a4a49"), "b": Color("4a5a55"), "tree": Color("4f7f6c"), "drift": Color(0.8, 0.95, 1.0, 0.45)},
	"ash": {"a": Color("2b2322"), "b": Color("3b2f2b"), "tree": Color("6b5146"), "drift": Color(1.0, 0.5, 0.2, 0.75)},
	"highland": {"a": Color("37383c"), "b": Color("45464a"), "tree": Color("56685e"), "drift": Color(0.9, 0.9, 1.0, 0.3)},
}
const WATER := "
shader_type canvas_item;
uniform sampler2D noise : repeat_enable, filter_linear;
varying vec2 w;
void vertex() { w = VERTEX; }
void fragment() {
	float n = texture(noise, w / 260.0 + vec2(0.01, -0.05) * TIME).r;
	float m = texture(noise, w / 150.0 + vec2(-0.015, -0.09) * TIME).r;
	vec3 c = mix(COLOR.rgb * 0.82, COLOR.rgb * 1.1, n);
	c += vec3(0.75, 0.88, 1.0) * smoothstep(0.045, 0.0, abs(n - m)) * 0.13;
	COLOR = vec4(c, COLOR.a);
}"
const WATER_COLOR := Color("4a7291")
const LIGHT := Vector2(0.75, 0.62)      # direction shadows fall
const SHADER := "
shader_type canvas_item;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec4 col_a : source_color;
uniform vec4 col_b : source_color;
uniform vec2 field;
varying vec2 w;
void vertex() { w = VERTEX; }
void fragment() {
	float n = texture(noise, w / 900.0).r * 0.65 + texture(noise, w / 190.0).r * 0.35;
	vec3 c = mix(col_a.rgb, col_b.rgb, smoothstep(0.1, 0.95, n));
	vec2 fw = fwidth(w);
	vec2 g = abs(fract(w / 100.0 + 0.5) - 0.5) * 100.0;
	float line = 1.0 - min(smoothstep(0.0, fw.x * 1.5, g.x), smoothstep(0.0, fw.y * 1.5, g.y));
	c = mix(c, vec3(0.0), line * 0.05);
	vec2 outside = max(-w, w - field);
	float o = max(outside.x, outside.y);
	c = mix(c, c * 1.22 + 0.012, smoothstep(-2.0, 2.0, o));
	c = mix(c, vec3(0.0), (1.0 - smoothstep(0.0, 26.0, o)) * step(0.0, o) * 0.38);
	COLOR = vec4(c, 1.0);
}"
static var _noise: ImageTexture

var theme_name := "meadow"
var obstacles: Array[Dictionary] = []
var terrain: Terrain
var _drift: CPUParticles2D


func setup(theme: String, obs: Array[Dictionary], land: Terrain = null) -> void:
	terrain = land
	theme_name = theme if THEMES.has(theme) else "meadow"
	obstacles = obs
	var t: Dictionary = THEMES[theme_name]
	if _noise == null:
		var n := FastNoiseLite.new()
		n.seed = 11
		n.frequency = 0.016
		n.fractal_octaves = 4
		var img := n.get_seamless_image(256, 256)
		img.generate_mipmaps()
		_noise = ImageTexture.create_from_image(img)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = SHADER
	mat.set_shader_parameter("noise", _noise)
	mat.set_shader_parameter("col_a", t.a)
	mat.set_shader_parameter("col_b", t.b)
	mat.set_shader_parameter("field", BattleSim.SIZE)
	var plane := Polygon2D.new()
	var m := 1500.0
	var s := BattleSim.SIZE
	plane.polygon = [Vector2(-m, -m), Vector2(s.x + m, -m), Vector2(s.x + m, s.y + m), Vector2(-m, s.y + m)]
	plane.material = mat
	plane.show_behind_parent = true
	add_child(plane)
	if terrain:
		_add_water()
	# A few drifting leaves, snowflakes or fireflies.
	_drift = CPUParticles2D.new()
	_drift.amount = 70
	_drift.lifetime = 9.0
	_drift.preprocess = 9.0
	_drift.position = s / 2
	_drift.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_drift.emission_rect_extents = s / 2
	_drift.gravity = Vector2.ZERO
	_drift.direction = Vector2(1, 0.5)
	_drift.spread = 25.0
	_drift.initial_velocity_min = 10.0
	_drift.initial_velocity_max = 32.0
	_drift.scale_amount_min = 1.5
	_drift.scale_amount_max = 3.5
	_drift.color = t.drift
	add_child(_drift)
	_apply_quality()
	EventManager.settings_changed.connect(_apply_quality)
	queue_redraw()


func _apply_quality() -> void:
	_drift.emitting = SaveManager.data.settings.quality == 2
	_drift.visible = _drift.emitting


## Rivers are their own nodes, because the water shader animates them.
func _add_water() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = WATER
	mat.set_shader_parameter("noise", _noise)
	for f in terrain.features:
		if f.type != "river":
			continue
		for layer in [[f.width + 26.0, Color(0, 0, 0, 0.16), null], [f.width + 10.0, Color("6f684f"), null], [f.width - 4.0, WATER_COLOR, mat]]:
			var line := Line2D.new()
			line.points = f.path
			line.width = layer[0]
			line.default_color = layer[1]
			line.joint_mode = Line2D.LINE_JOINT_ROUND
			line.begin_cap_mode = Line2D.LINE_CAP_ROUND
			line.end_cap_mode = Line2D.LINE_CAP_ROUND
			line.material = layer[2]
			line.show_behind_parent = true
			add_child(line)


func _draw() -> void:
	var rng := RandomNumberGenerator.new()
	var t: Dictionary = THEMES[theme_name]
	if terrain:
		# Flat ground first, then everything that casts a shadow over it.
		for f in terrain.features:
			rng.seed = int(f.get("x", 0) * 7 + f.get("y", 0))
			match f.type:
				"mud": _mud(f, rng)
				"rough": _rough(f, rng, t)
				"hill": _hill(f, t)
				"jungle": _ellipse(Vector2(f.x, f.y), Vector2(f.rx, f.ry) * 1.04, Color(t.tree.darkened(0.6), 0.45), rng, 0.05)
		for f in terrain.features:
			rng.seed = int(f.get("x", 0) * 3 + f.get("y", 0) + f.get("width", 0))
			match f.type:
				"river": _crossings(f, rng)
				"mountain": _mountain(f, rng)
				"house": _house(f)
	for o in obstacles:
		rng.seed = int(o.pos.x * 7 + o.pos.y)
		var r: float = o.radius
		match o.kind:
			"water":
				_ellipse(o.pos, Vector2(r, r) + Vector2(5, 5), Color("6f684f"), rng, 0.03)
				_ellipse(o.pos, Vector2(r, r), WATER_COLOR, rng, 0.03)
			"trees":
				for i in int(r / 5.0):
					var tr := rng.randf_range(13, 20)
					var p: Vector2 = o.pos + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * (r - tr * 0.7)
					draw_circle(p + Vector2(7, 11), tr, Color(0, 0, 0, 0.3), true, -1, true)
					draw_circle(p + Vector2(0, 5), tr, t.tree.darkened(0.45), true, -1, true)
					draw_circle(p, tr, t.tree, true, -1, true)
			_:
				_peak(o.pos, r, r * 0.34, rng)


func _ellipse(p: Vector2, r: Vector2, c: Color, rng: RandomNumberGenerator, rough: float) -> void:
	var pts := PackedVector2Array()
	for i in 36:
		pts.append(p + Vector2.from_angle(TAU * i / 36) * r * (1.0 - rng.randf() * rough))
	draw_colored_polygon(pts, c)
	pts.append(pts[0])
	draw_polyline(pts, c, 2.0, true)


func _mud(f: Dictionary, rng: RandomNumberGenerator) -> void:
	var mid := Vector2(f.x, f.y)
	var r := Vector2(f.rx, f.ry)
	_ellipse(mid, r * 1.03, Color("5b4630"), rng, 0.05)
	_ellipse(mid, r * 0.95, Color("49371f"), rng, 0.06)
	for i in int(r.x * r.y / 2600.0):
		var p := mid + Vector2.from_angle(rng.randf() * TAU) * r * sqrt(rng.randf()) * 0.85
		var k := rng.randf_range(8, 24)
		_ellipse(p, Vector2(k, k * 0.5), Color("382a18") if i % 3 else Color("6d5539"), rng, 0.15)
		if i % 4 == 0:
			draw_line(p - Vector2(k * 0.5, 0), p + Vector2(k * 0.3, -1), Color(0.85, 0.78, 0.6, 0.25), 2.0, true)


func _rough(f: Dictionary, rng: RandomNumberGenerator, t: Dictionary) -> void:
	var mid := Vector2(f.x, f.y)
	var r := Vector2(f.rx, f.ry)
	_ellipse(mid, r, Color(t.a.darkened(0.25), 0.55), rng, 0.08)
	for i in int(r.x * r.y / 620.0):
		var p := mid + Vector2.from_angle(rng.randf() * TAU) * r * sqrt(rng.randf()) * 0.95
		var k := rng.randf_range(2.5, 7.0)
		draw_circle(p + Vector2(1.5, 2.5), k, Color(0, 0, 0, 0.28))
		draw_circle(p, k, t.b.lightened(rng.randf_range(0.08, 0.25)))


func _hill(f: Dictionary, t: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	var mid := Vector2(f.x, f.y)
	var r := Vector2(f.rx, f.ry)
	_ellipse(mid + LIGHT * 26.0, r, Color(0, 0, 0, 0.2), rng, 0.0)
	for k in 5:
		_ellipse(mid - LIGHT * k * 5.0, r * (1.0 - k * 0.17), t.b.lightened(0.05 + k * 0.045), rng, 0.0)


func _crossings(f: Dictionary, rng: RandomNumberGenerator) -> void:
	var half: float = f.width / 2.0 + 16.0
	for b in f.fords:
		for i in 46:
			var along: Vector2 = b.across.orthogonal() * rng.randf_range(-62, 62)
			var p: Vector2 = b.pos + b.across * rng.randf_range(-half, half) + along
			var k := rng.randf_range(4, 9)
			draw_circle(p, k + 1.5, Color(0.1, 0.16, 0.2, 0.35))
			draw_circle(p, k, Color("a39c86").darkened(rng.randf() * 0.25))
	for b in f.bridges:
		var x: Vector2 = b.across
		var y := x.orthogonal()
		var quad := func(from: float, to: float, wide: float, shift: Vector2) -> PackedVector2Array:
			return PackedVector2Array([b.pos + x * from - y * wide + shift, b.pos + x * to - y * wide + shift, b.pos + x * to + y * wide + shift, b.pos + x * from + y * wide + shift])
		draw_colored_polygon(quad.call(-half, half, 40.0, LIGHT * 13.0), Color(0, 0, 0, 0.35))
		draw_colored_polygon(quad.call(-half, half, 40.0, Vector2.ZERO), Color("5f4c36"))
		var at := -half
		while at < half - 3.0:
			draw_colored_polygon(quad.call(at + 1.0, minf(at + 11.0, half), 36.0, Vector2.ZERO), Color("93785a").darkened(rng.randf() * 0.16))
			at += 12.0
		for s in [-1.0, 1.0]:
			draw_line(b.pos - x * half + y * s * 38.0, b.pos + x * half + y * s * 38.0, Color("453623"), 5.0, true)


## A mountain range: a jagged ridge with lit and shaded flanks and snow on top.
func _mountain(f: Dictionary, rng: RandomNumberGenerator) -> void:
	var half: float = f.width / 2.0
	var curve := Curve2D.new()
	for p in f.path:
		curve.add_point(p)
	var length := curve.get_baked_length()
	var n := maxi(3, int(length / 34.0))
	var first := (curve.sample_baked(12.0) - curve.sample_baked(0.0)).normalized()
	var last := (curve.sample_baked(length) - curve.sample_baked(length - 12.0)).normalized()
	# Rows across the range: [edge, foothill, ridge, foothill, edge].
	var rows: Array[PackedVector2Array] = []
	for i in range(-1, n + 2):
		var tip := i == -1 or i == n + 1
		var c := curve.sample_baked(length * clampf(i / float(n), 0.0, 1.0))
		var dir := first if i <= 0 else (last if i >= n else (curve.sample_baked(length * (i + 0.5) / n) - curve.sample_baked(length * (i - 0.5) / n)).normalized())
		if tip:
			c += dir * half * (0.9 if i > 0 else -0.9)
		var across := dir.orthogonal()
		var wide := half * (0.25 if tip else rng.randf_range(0.9, 1.08))
		var up := Vector2(0, -half * (0.0 if tip else (rng.randf_range(0.75, 1.0) if i % 2 == 0 else rng.randf_range(0.35, 0.55))))
		var top := c + up + across * half * rng.randf_range(-0.16, 0.16)
		var row := PackedVector2Array([c + across * wide])
		row.append(row[0].lerp(top, rng.randf_range(0.42, 0.62)) + dir * rng.randf_range(-7, 7))
		row.append(top)
		var edge := c - across * wide
		row.append(edge.lerp(top, rng.randf_range(0.42, 0.62)) + dir * rng.randf_range(-7, 7))
		row.append(edge)
		rows.append(row)
	for i in rows.size() - 1:
		var a := rows[i]
		var b := rows[i + 1]
		draw_colored_polygon(Geometry2D.convex_hull([a[0], a[4], b[0], b[4], a[2] + LIGHT * half * 1.5, b[2] + LIGHT * half * 1.5]), Color(0, 0, 0, 0.26))
	for i in rows.size() - 1:
		var a := rows[i]
		var b := rows[i + 1]
		for k in 4:
			var out := ((a[0] - a[4]) if k < 2 else (a[4] - a[0])).normalized()
			var light := clampf(0.5 - out.dot(LIGHT.normalized()) * 0.42, 0.0, 1.0)
			for tri in [[a[k], a[k + 1], b[k]], [a[k + 1], b[k + 1], b[k]]]:
				if absf((tri[1] - tri[0]).cross(tri[2] - tri[0])) > 1.0:
					var stone := Color("414348").lerp(Color("a09f97"), clampf(light + rng.randf_range(-0.09, 0.09), 0.0, 1.0))
					draw_colored_polygon(tri, stone)
	# Snow hangs from the ridge in uneven tongues.
	for i in range(1, rows.size() - 2):
		var a := rows[i]
		var b := rows[i + 1]
		for side in [1, 3]:
			var out := ((a[0] - a[4]) if side == 1 else (a[4] - a[0])).normalized()
			var c := Color("eceeec") if out.dot(LIGHT) < 0.0 else Color("a9b0b8")
			var mid := (a[2] + b[2]) / 2.0
			var dip := mid.lerp((a[side] + b[side]) / 2.0, 0.28)
			for tri in [[a[2], a[2].lerp(a[side], 0.62), dip], [a[2], dip, b[2]], [b[2], dip, b[2].lerp(b[side], 0.62)]]:
				if absf((tri[1] - tri[0]).cross(tri[2] - tri[0])) > 1.0:
					draw_colored_polygon(tri, c)


func _shadow(p: Vector2, r: float) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(p + Vector2.from_angle(TAU * i / 10) * r)
		pts.append(p + Vector2.from_angle(TAU * i / 10) * r * 0.55 + LIGHT * r * 1.05)
	draw_colored_polygon(Geometry2D.convex_hull(pts), Color(0, 0, 0, 0.3))


## A faceted rock seen from above: every face is shaded by where it points.
func _peak(p: Vector2, r: float, height: float, rng: RandomNumberGenerator) -> void:
	_shadow(p, r)
	var n := 9
	var base := PackedVector2Array()
	for i in n:
		base.append(p + Vector2.from_angle(TAU * (i + rng.randf_range(-.25, .25)) / n) * r * rng.randf_range(0.92, 1.04))
	var top := p - Vector2(r * 0.08, height * 0.42)
	for ring in [[1.0, 0.0], [0.62, 0.3]]:
		for i in n:
			var a := top.lerp(base[i], ring[0])
			var b := top.lerp(base[(i + 1) % n], ring[0])
			var light := clampf((-LIGHT.normalized()).dot(((a + b) / 2.0 - top).normalized()) * 0.5 + 0.5, 0.0, 1.0)
			var stone := Color("4b4d52").lerp(Color("a3a39c"), light)
			if ring[1] > 0.0:
				stone = stone.lerp(Color("eef0ee"), ring[1] * (0.45 + light * 0.55))
			draw_colored_polygon([top, a, b], stone)
			draw_line(a, b, stone.darkened(0.12), 1.5, true)


func _house(f: Dictionary) -> void:
	var box := Rect2(f.x - f.w / 2.0, f.y - f.h / 2.0, f.w, f.h)
	var lift := 26.0
	var a := box.position
	var b := box.end
	var far := LIGHT * 58.0
	draw_colored_polygon(Geometry2D.convex_hull([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y), a + far, Vector2(b.x, a.y) + far, b + far, Vector2(a.x, b.y) + far]), Color(0, 0, 0, 0.42))
	draw_rect(Rect2(a.x, b.y - lift, f.w, lift), Color("55575a"))
	draw_rect(Rect2(a.x, a.y - lift * 0.3, f.w, f.h - lift * 0.7), Color("8d8c84"))
	draw_line(Vector2(a.x, a.y + (f.h - lift) * 0.4), Vector2(b.x, a.y + (f.h - lift) * 0.4), Color("a3a29a"), 3.0)
	draw_rect(Rect2(f.x - 7, b.y - 16, 14, 16), Color("35363a"))
