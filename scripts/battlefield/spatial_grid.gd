class_name SpatialGrid
extends RefCounted
## Buckets soldiers into square cells so neighbour searches only look nearby.
## Each cell is a linked list stored in packed arrays, so rebuilding it every
## tick allocates nothing.

const CELL := 48.0

var cols := 0
var rows := 0
var heads: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
var next := PackedInt32Array()
var positions := PackedVector2Array()
var radii := PackedFloat32Array()


func _init(size: Vector2) -> void:
	cols = int(ceil(size.x / CELL)) + 1
	rows = int(ceil(size.y / CELL)) + 1
	heads[0].resize(cols * rows)
	heads[1].resize(cols * rows)


func rebuild(units: Array[Unit]) -> void:
	var h0 := heads[0]
	var h1 := heads[1]
	h0.fill(-1)
	h1.fill(-1)
	var n := units.size()
	if next.size() != n:
		next.resize(n)
		positions.resize(n)
		radii.resize(n)
	for i in n:
		var u := units[i]
		if u.hp <= 0.0:
			continue
		var p := u.pos
		positions[i] = p
		radii[i] = u.radius
		var c := clampi(int(p.y / CELL), 0, rows - 1) * cols + clampi(int(p.x / CELL), 0, cols - 1)
		if u.team == 0:
			next[i] = h0[c]
			h0[c] = i
		else:
			next[i] = h1[c]
			h1[c] = i
	heads[0] = h0
	heads[1] = h1


## Indices of living soldiers of `team` within `r` of `p`.
func query(p: Vector2, r: float, team: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var h := heads[team]
	var r2 := r * r
	var x0 := clampi(int((p.x - r) / CELL), 0, cols - 1)
	var x1 := clampi(int((p.x + r) / CELL), 0, cols - 1)
	var y0 := clampi(int((p.y - r) / CELL), 0, rows - 1)
	var y1 := clampi(int((p.y + r) / CELL), 0, rows - 1)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var i := h[y * cols + x]
			while i != -1:
				if positions[i].distance_squared_to(p) <= r2:
					out.append(i)
				i = next[i]
	return out


## Best enemy of `u` within `reach`. Searches outward ring by ring and stops as
## soon as a farther ring cannot contain anything better.
func find_target(u: Unit, reach: float, units: Array[Unit]) -> Unit:
	var h := heads[1 - u.team]
	var p := u.pos
	var cx := clampi(int(p.x / CELL), 0, cols - 1)
	var cy := clampi(int(p.y / CELL), 0, rows - 1)
	var best: Unit = null
	var best_score := INF
	var bonus: Dictionary = u.data.bonus_vs
	var favour := 220.0 if u.data.hunter else 70.0
	var most := 150.0 if u.data.hunter else 50.0      # largest discount for a favoured target
	var crowd_cost := 3.0 if u.data.ranged else 11.0
	for ring in range(0, int(reach / CELL) + 2):
		if best and (ring - 1) * CELL - most > best_score:
			break
		for y in range(maxi(cy - ring, 0), mini(cy + ring, rows - 1) + 1):
			var edge := absi(y - cy) == ring
			var x := cx - ring
			while x <= cx + ring:
				if x >= 0 and x < cols:
					var i := h[y * cols + x]
					while i != -1:
						var d := positions[i].distance_to(p)
						if d <= reach:
							var e := units[i]
							if e.hp > 0.0 and not e.hidden:
								var score := d + e.attackers * crowd_cost
								if bonus.has(e.data.id):
									score -= minf((bonus[e.data.id] - 1.0) * favour, most)
								if score < best_score:
									best_score = score
									best = e
						i = next[i]
				# Inner columns were covered by earlier rings.
				x += 1 if edge or ring == 0 else 2 * ring
	return best
