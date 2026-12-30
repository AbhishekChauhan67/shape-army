class_name Terrain
extends RefCounted
## What the ground does: rivers and mountains block, mud and rough ground slow,
## jungle hides, hills help. Everything is baked into a grid of flags, so a
## soldier's question about the ground costs one array lookup.

const CELL := 20.0
const WALL := 1        # nobody can stand here
const NAV := 2         # path finding goes round this (walls and rocks)
const SHOT := 4        # stops arrows
const HIDE := 8        # jungle
const MUD := 16
const ROUGH := 32
const HILL := 64
const FORD := 128
const MUD_SPEED := 0.45
const ROUGH_SPEED := 0.7
const FORD_SPEED := 0.4
const JUNGLE_SPEED := 0.8
const PATHS_PER_TICK := 6
const LABELS := {"river": "River", "mountain": "Mountains", "jungle": "Jungle", "mud": "Mud", "rough": "Rough ground", "hill": "Hill", "house": "Village"}

## Ready-made maps for the sandbox and the simulator.
const PRESETS := {
	"Open field": [],
	"River": [{"type": "river", "points": [[1230, -40], [1160, 350], [1250, 720], [1170, 1080], [1220, 1440]], "width": 90, "bridges": [[1175, 400], [1190, 1000]], "fords": [[1250, 700]]}],
	"Jungle": [{"type": "jungle", "x": 1200, "y": 300, "rx": 300, "ry": 190}, {"type": "jungle", "x": 1200, "y": 1120, "rx": 300, "ry": 180}, {"type": "jungle", "x": 720, "y": 700, "rx": 130, "ry": 170}, {"type": "jungle", "x": 1680, "y": 700, "rx": 130, "ry": 170}],
	"Mountain pass": [{"type": "mountain", "points": [[1200, -20], [1160, 200], [1210, 430]], "width": 150}, {"type": "mountain", "points": [[1210, 960], [1240, 1180], [1190, 1420]], "width": 150}, {"type": "rough", "x": 1200, "y": 700, "rx": 200, "ry": 190}],
	"Swamp": [{"type": "mud", "x": 1200, "y": 420, "rx": 260, "ry": 190}, {"type": "mud", "x": 1160, "y": 1000, "rx": 280, "ry": 180}, {"type": "jungle", "x": 1210, "y": 710, "rx": 150, "ry": 90}],
}

var features: Array[Dictionary] = []
var cols := int(ceil(BattleSim.SIZE.x / CELL))
var rows := int(ceil(BattleSim.SIZE.y / CELL))
var flags := PackedByteArray()
var active := false          # false on an open field: every check can be skipped
var has_walls := false
var has_cover := false
var _open := PackedInt32Array()       # nearest free cell for every cell
var _astar: AStarGrid2D
var _cache := {}
var _budget := PATHS_PER_TICK


func _init() -> void:
	flags.resize(cols * rows)


## Reads features as written in the level files. `rocks` are BattleSim.obstacles.
func setup(list: Array, rocks: Array[Dictionary]) -> void:
	features.clear()
	flags.fill(0)
	_cache.clear()
	has_walls = false
	has_cover = false
	for raw in list:
		var f: Dictionary = raw.duplicate(true)
		match f.type:
			"river", "mountain":
				f.path = smooth(f.points)
				for key in ["bridges", "fords"]:
					var spots := []
					for b in f.get(key, []):
						spots.append(_on_path(f.path, Vector2(b[0], b[1])))
					f[key] = spots
				_bake_path(f)
				has_walls = true
			"house":
				_bake_box(f)
				has_walls = true
			_:
				_bake_zone(f)
		features.append(f)
	active = not features.is_empty()
	if has_walls:
		_build_navigation(rocks)


## A Catmull-Rom curve through the points, so rivers bend instead of kinking.
static func smooth(points: Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	for q in points:
		p.append(Vector2(q[0], q[1]))
	var out := PackedVector2Array()
	for i in p.size() - 1:
		var steps := maxi(2, int(p[i].distance_to(p[i + 1]) / 30.0))
		for k in steps:
			out.append(p[i].cubic_interpolate(p[i + 1], p[maxi(i - 1, 0)], p[mini(i + 2, p.size() - 1)], k / float(steps)))
	out.append(p[-1])
	return out


## The nearest point of the path and the direction across it.
static func _on_path(path: PackedVector2Array, at: Vector2) -> Dictionary:
	var out := {}
	var best := INF
	for i in path.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(at, path[i], path[i + 1])
		if q.distance_squared_to(at) < best:
			best = q.distance_squared_to(at)
			out = {"pos": q, "across": (path[i + 1] - path[i]).normalized().orthogonal()}
	return out


# --- Baking -----------------------------------------------------------------

func _cells(box: Rect2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(clampi(int(box.position.y / CELL), 0, rows), clampi(int(box.end.y / CELL) + 1, 0, rows)):
		for x in range(clampi(int(box.position.x / CELL), 0, cols), clampi(int(box.end.x / CELL) + 1, 0, cols)):
			out.append(Vector2i(x, y))
	return out


func _bake_path(f: Dictionary) -> void:
	var half: float = f.width / 2.0
	var bits := WALL | NAV | (SHOT if f.type == "mountain" else 0)
	var path: PackedVector2Array = f.path
	for i in path.size() - 1:
		for c in _cells(Rect2(path[i], Vector2.ZERO).expand(path[i + 1]).grow(half)):
			var p := (Vector2(c) + Vector2(.5, .5)) * CELL
			if Geometry2D.get_closest_point_to_segment(p, path[i], path[i + 1]).distance_to(p) < half:
				flags[c.y * cols + c.x] |= bits
	for key in ["bridges", "fords"]:
		var wide := 36.0 if key == "bridges" else 65.0
		for b in f[key]:
			for c in _cells(Rect2(b.pos, Vector2.ZERO).grow(half + 60.0)):
				var d: Vector2 = (Vector2(c) + Vector2(.5, .5)) * CELL - b.pos
				var i := c.y * cols + c.x
				if absf(d.dot(b.across)) < half + 30.0 and absf(d.cross(b.across)) < wide and flags[i] & WALL:
					flags[i] = (flags[i] & ~(WALL | NAV | SHOT)) | (FORD if key == "fords" else 0)


func _bake_box(f: Dictionary) -> void:
	var box := Rect2(f.x - f.w / 2.0, f.y - f.h / 2.0, f.w, f.h)
	for c in _cells(box):
		if box.has_point((Vector2(c) + Vector2(.5, .5)) * CELL):
			flags[c.y * cols + c.x] |= WALL | NAV | SHOT


func _bake_zone(f: Dictionary) -> void:
	var bit: int = {"jungle": HIDE, "mud": MUD, "rough": ROUGH, "hill": HILL}[f.type]
	var mid := Vector2(f.x, f.y)
	var r := Vector2(f.rx, f.ry)
	has_cover = has_cover or bit == HIDE or bit == HILL
	for c in _cells(Rect2(mid - r, r * 2.0)):
		if (((Vector2(c) + Vector2(.5, .5)) * CELL - mid) / r).length_squared() < 1.0:
			flags[c.y * cols + c.x] |= bit


# --- Questions about the ground ---------------------------------------------

func index_of(p: Vector2) -> int:
	return clampi(int(p.y / CELL), 0, rows - 1) * cols + clampi(int(p.x / CELL), 0, cols - 1)


func at(p: Vector2) -> int:
	return flags[index_of(p)]


## Speed multiplier. `skill` (0..1) is how much of the penalty is ignored.
static func pace(bits: int, skill: float) -> float:
	var k := 1.0
	if bits & MUD:
		k = MUD_SPEED
	elif bits & FORD:
		k = FORD_SPEED
	elif bits & ROUGH:
		k = ROUGH_SPEED
	elif bits & HIDE:
		k = JUNGLE_SPEED
	return lerpf(k, 1.0, skill)


## The point itself, or the nearest place to stand if it is inside a wall.
func open_pos(p: Vector2) -> Vector2:
	if not has_walls:
		return p
	var i := index_of(p)
	return p if _open[i] == i else _centre(_open[i])


func line_clear(a: Vector2, b: Vector2, mask: int) -> bool:
	var n := int(a.distance_to(b) / 14.0) + 1
	var step := (b - a) / n
	var p := a
	for i in n:
		p += step
		if flags[clampi(int(p.y / CELL), 0, rows - 1) * cols + clampi(int(p.x / CELL), 0, cols - 1)] & mask:
			return false
	return true


func _centre(i: int) -> Vector2:
	return Vector2(i % cols + 0.5, i / cols + 0.5) * CELL


# --- Path finding -----------------------------------------------------------

func _build_navigation(rocks: Array[Dictionary]) -> void:
	for o in rocks:
		var r: float = o.radius + 6.0
		for c in _cells(Rect2(o.pos, Vector2.ZERO).grow(r)):
			if ((Vector2(c) + Vector2(.5, .5)) * CELL).distance_to(o.pos) < r:
				flags[c.y * cols + c.x] |= NAV
	_astar = AStarGrid2D.new()
	_astar.region = Rect2i(0, 0, cols, rows)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.update()
	# Spread outwards from the free cells to learn the nearest one everywhere.
	_open.resize(cols * rows)
	_open.fill(-1)
	var queue := PackedInt32Array()
	for i in flags.size():
		var b := flags[i]
		var c := Vector2i(i % cols, i / cols)
		if b & NAV:
			_astar.set_point_solid(c)
		else:
			_open[i] = i
			queue.append(i)
			if b & (MUD | FORD | ROUGH):
				_astar.set_point_weight_scale(c, 1.0 / pace(b, 0.0))
	var k := 0
	while k < queue.size():
		var i := queue[k]
		k += 1
		var x := i % cols
		for j in [i - 1 if x > 0 else -1, i + 1 if x < cols - 1 else -1, i - cols, i + cols]:
			if j >= 0 and j < _open.size() and _open[j] == -1:
				_open[j] = _open[i]
				queue.append(j)


func begin_tick() -> void:
	_budget = PATHS_PER_TICK


## Corners to walk past from `a` to `b`. Null means "ask again next tick":
## only a few searches run per tick, so a crowd cannot cause a long frame.
func find_path(a: Vector2, b: Vector2) -> Variant:
	var from := _open[index_of(a)]
	var to := _open[index_of(b)]
	var key := from * flags.size() + to
	if _cache.has(key):
		return _cache[key]
	if _budget <= 0:
		return null
	_budget -= 1
	var cells := _astar.get_id_path(Vector2i(from % cols, from / cols), Vector2i(to % cols, to / cols), true)
	var out := PackedVector2Array()
	for i in range(1, cells.size()):
		# Straight stretches only need their end.
		if i == cells.size() - 1 or cells[i + 1] - cells[i] != cells[i] - cells[i - 1]:
			out.append((Vector2(cells[i]) + Vector2(.5, .5)) * CELL)
	if _cache.size() > 4000:
		_cache.clear()
	_cache[key] = out
	return out
