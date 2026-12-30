class_name ShapeLib
extends RefCounted
## Geometry for the soldiers' shapes. All of them face +X at rotation 0.


static func points(shape: String, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	match shape:
		"square":
			return _ring(4, r * 1.2, PI / 4)
		"diamond":
			return PackedVector2Array([Vector2(r * 1.35, 0), Vector2(0, r * 0.8), Vector2(-r * 1.0, 0), Vector2(0, -r * 0.8)])
		"triangle":
			return _ring(3, r * 1.3, 0)
		"pentagon":
			return _ring(5, r * 1.1, 0)
		"hexagon":
			return _ring(6, r * 1.1, PI / 6)
		"star":
			for i in 10:
				out.append(Vector2.from_angle(i * PI / 5) * r * (1.3 if i % 2 == 0 else 0.62))
			return out
		"octagon":
			return _ring(8, r * 1.05, PI / 8)
		"kite":
			return PackedVector2Array([Vector2(r * 1.45, 0), Vector2(r * 0.3, r * 0.75), Vector2(-r * 1.15, 0), Vector2(r * 0.3, -r * 0.75)])
		"cross":
			var a := r * 0.42
			var b := r * 1.12
			return PackedVector2Array([Vector2(b, -a), Vector2(b, a), Vector2(a, a), Vector2(a, b), Vector2(-a, b), Vector2(-a, a), Vector2(-b, a), Vector2(-b, -a), Vector2(-a, -a), Vector2(-a, -b), Vector2(a, -b), Vector2(a, -a)])
		"chevron":
			return PackedVector2Array([Vector2(r * 1.25, 0), Vector2(-r * 0.35, r * 1.1), Vector2(-r * 1.05, r * 1.1), Vector2(-r * 0.2, 0), Vector2(-r * 1.05, -r * 1.1), Vector2(-r * 0.35, -r * 1.1)])
		"trapezoid":
			return PackedVector2Array([Vector2(r * 0.95, r * 0.55), Vector2(-r * 0.95, r * 1.1), Vector2(-r * 0.95, -r * 1.1), Vector2(r * 0.95, -r * 0.55)])
		"hourglass":
			return PackedVector2Array([Vector2(r, r * 0.95), Vector2(0, r * 0.36), Vector2(-r, r * 0.95), Vector2(-r, -r * 0.95), Vector2(0, -r * 0.36), Vector2(r, -r * 0.95)])
		"leaf":
			for i in 8:
				var t := i / 8.0
				out.append(Vector2(lerpf(1.45, -1.15, t) * r, sin(t * PI) * r * 0.85))
			for i in 8:
				var t := i / 8.0
				out.append(Vector2(lerpf(-1.15, 1.45, t) * r, -sin(t * PI) * r * 0.85))
			return out
		"crescent":
			# Horns point forwards.
			for i in 13:
				out.append(Vector2.from_angle(lerpf(0.75, TAU - 0.75, i / 12.0)) * r * 1.15)
			for i in 9:
				out.append(Vector2(r * 0.62, 0) + Vector2.from_angle(lerpf(TAU - 1.35, 1.35, i / 8.0)) * r * 0.8)
			return out
	return _ring(20, r, 0)


static func _ring(n: int, r: float, start: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		out.append(Vector2.from_angle(start + TAU * i / n) * r)
	return out


## Shrinks a polygon by `by` pixels; falls back to scaling if it would vanish.
static func inset(outer: PackedVector2Array, by: float) -> PackedVector2Array:
	var best := PackedVector2Array()
	for p in Geometry2D.offset_polygon(outer, -by, Geometry2D.JOIN_MITER):
		if p.size() > best.size():
			best = p
	if best.size() >= 3:
		return best
	for p in outer:
		best.append(p * 0.7)
	return best


## Fill, a darker rim and a soft edge in one mesh. The instance colour tints
## it, so one mesh serves both teams in a single draw call.
static func soldier_mesh(d: UnitData) -> ArrayMesh:
	var outer := points(d.shape, d.radius)
	var v := PackedVector2Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	for layer in [[outer, Color(0.7, 0.7, 0.74)], [inset(outer, maxf(1.3, d.radius * 0.13)), Color(1, 1, 1)]]:
		var start := v.size()
		for i in Geometry2D.triangulate_polygon(layer[0]):
			idx.append(start + i)
		for p in layer[0]:
			v.append(p)
			c.append(layer[1])
	# Soft edge, so shapes stay smooth without multisampling.
	var grown := Geometry2D.offset_polygon(outer, 0.9, Geometry2D.JOIN_MITER)
	if grown.size() == 1 and grown[0].size() == outer.size():
		if Geometry2D.is_polygon_clockwise(grown[0]) != Geometry2D.is_polygon_clockwise(outer):
			grown[0].reverse()
		var n := outer.size()
		var a := v.size()
		var shift := 0
		for i in n:
			if grown[0][i].distance_squared_to(outer[0]) < grown[0][shift].distance_squared_to(outer[0]):
				shift = i
		for i in n:
			v.append_array([outer[i], grown[0][(i + shift) % n]])
			c.append_array([Color(0.7, 0.7, 0.74), Color(0.7, 0.7, 0.74, 0.0)])
			var j := (i + 1) % n
			idx.append_array([a + i * 2, a + i * 2 + 1, a + j * 2 + 1, a + i * 2, a + j * 2 + 1, a + j * 2])
	return mesh(v, c, idx)


## A plain disc: trees and catapult rocks.
static func disc_mesh() -> ArrayMesh:
	var v := PackedVector2Array([Vector2.ZERO])
	var c := PackedColorArray([Color.WHITE])
	var idx := PackedInt32Array()
	for i in 20:
		v.append(Vector2.from_angle(TAU * i / 20))
		c.append(Color.WHITE)
		idx.append_array([0, 1 + i, 1 + (i + 1) % 20])
	return mesh(v, c, idx)


static func mesh(v: PackedVector2Array, c: PackedColorArray, idx: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_COLOR] = c
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	return m


static func quad() -> ArrayMesh:
	var w := Color.WHITE
	return mesh([Vector2(-.5, -.5), Vector2(.5, -.5), Vector2(.5, .5), Vector2(-.5, .5)], [w, w, w, w], [0, 1, 2, 0, 2, 3])


static func ring_mesh() -> ArrayMesh:
	var v := PackedVector2Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	for i in 24:
		var dir := Vector2.from_angle(TAU * i / 24)
		v.append_array([dir * 0.88, dir])
		c.append_array([Color.WHITE, Color.WHITE])
		var a := i * 2
		var b := (i + 1) % 24 * 2
		idx.append_array([a, a + 1, b + 1, a, b + 1, b])
	return mesh(v, c, idx)


## Arrow with a fading trail behind it.
static func arrow_mesh() -> ArrayMesh:
	return mesh([Vector2(7, 0), Vector2(-2, 2), Vector2(-2, -2), Vector2(-26, 0)],
		[Color.WHITE, Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)], [0, 1, 2, 1, 3, 2])
