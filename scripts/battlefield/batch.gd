class_name Batch
extends MultiMeshInstance2D
## Draws many copies of one mesh in a single draw call.
## Call begin(), add() for each copy, then commit().

const STRIDE := 12      # 8 floats of transform, 4 of colour

var _buf := PackedFloat32Array()
var _n := 0
var _cap := 0


func setup(m: Mesh) -> Batch:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.use_colors = true
	multimesh.mesh = m
	# Godot caches the bounds the first time this is drawn, when it is still
	# empty, and would then cull it forever. Fixed bounds avoid that.
	multimesh.custom_aabb = AABB(Vector3(-2000, -2000, -1), Vector3(6400, 5400, 2))
	_grow(64)
	# Until the first commit the buffer holds whatever was in graphics memory.
	multimesh.visible_instance_count = 0
	return self


func _grow(cap: int) -> void:
	_cap = cap
	_buf.resize(cap * STRIDE)
	multimesh.instance_count = cap


func begin() -> void:
	_n = 0


func add(p: Vector2, angle: float, sx: float, sy: float, c: Color) -> void:
	if _n == _cap:
		_grow(_cap * 2)
	var o := _n * STRIDE
	var ca := cos(angle)
	var sa := sin(angle)
	_buf[o] = ca * sx
	_buf[o + 1] = -sa * sy
	_buf[o + 3] = p.x
	_buf[o + 4] = sa * sx
	_buf[o + 5] = ca * sy
	_buf[o + 7] = p.y
	_buf[o + 8] = c.r
	_buf[o + 9] = c.g
	_buf[o + 10] = c.b
	_buf[o + 11] = c.a
	_n += 1


func commit() -> void:
	if _n > 0:
		multimesh.buffer = _buf
	multimesh.visible_instance_count = _n
