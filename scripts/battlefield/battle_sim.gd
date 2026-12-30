class_name BattleSim
extends RefCounted
## The whole battle as pure data. It knows nothing about nodes, drawing, audio
## or input, so tests can run it headless at any speed.

const TICK := 1.0 / 30.0
const SIZE := Vector2(2400, 1400)
const CORPSE_TIME := 0.7
## With no damage for this long, holding armies are told to march.
const STALEMATE_TIME := 20.0
## A hidden soldier is noticed by enemies this close.
const SPOT_DISTANCE := 62.0
const REVEAL_TIME := 2.5

var units: Array[Unit] = []
var formations: Array[Formation] = []
var obstacles: Array[Dictionary] = []     # {pos, radius, kind}
var terrain := Terrain.new()
var mods: Array[Dictionary] = [{}, {}]    # upgrade modifiers per team
var grid := SpatialGrid.new(SIZE)
var combat: CombatSystem
var ai: UnitAI
var rng := RandomNumberGenerator.new()

var running := false
var time := 0.0
var tick := 0
var winner := -1                          # -1 undecided, 0 or 1 team, 2 draw
var alive: Array[int] = [0, 0]
var kills: Array[int] = [0, 0]
var kill_value: Array[int] = [0, 0]       # gold cost of the enemies killed
var damage_done: Array[float] = [0.0, 0.0]
var last_damage_time := 0.0

## Things that happened since the view last looked: [kind, pos, amount, team].
var events: Array = []
var record_events := false

var inner_min := Vector2(14, 14)
var inner_max := SIZE - Vector2(14, 14)
var _next_formation_id := 1
var _splits: Array[Unit] = []
var _stealthy := false                    # anyone who can hide without jungle


func _init(sim_seed := 1) -> void:
	rng.seed = sim_seed
	combat = CombatSystem.new(self)
	ai = UnitAI.new(self)


## Breaks the reference cycles so the whole battle can be freed.
func dispose() -> void:
	for u in units:
		u.target = null
		u.formation = null
		u.patient = null
	_splits.clear()
	for f in formations:
		f.members.clear()
		f._leader = null
	combat.p_owner.clear()
	combat.sim = null
	ai.sim = null
	units.clear()
	formations.clear()
	running = false


# --- Setting up -------------------------------------------------------------

func new_formation(team: int, order := Formation.Order.MARCH) -> Formation:
	var f := Formation.new()
	f.id = _next_formation_id
	_next_formation_id += 1
	f.team = team
	f.order = order
	formations.append(f)
	return f


func add_unit(id: String, team: int, pos: Vector2, f: Formation) -> Unit:
	var u := UnitFactory.create(id, team, pos.clamp(inner_min, inner_max), mods[team])
	if u == null:
		return null
	u.index = units.size()
	u.formation = f
	u.think_timer = rng.randf_range(0.0, 0.4)
	f.members.append(u)
	units.append(u)
	alive[team] += 1
	_stealthy = _stealthy or u.data.stealth
	u.ground = terrain.at(u.pos)
	u.hidden = u.data.stealth or u.ground & Terrain.HIDE != 0
	return u


## Loads the ground and the rocks of a level or preset.
func set_ground(features: Array, rocks: Array) -> void:
	obstacles.clear()
	for o in rocks:
		obstacles.append({"pos": Vector2(o.x, o.y), "radius": float(o.radius), "kind": o.kind})
	terrain.setup(features, obstacles)


## Removes soldiers while deploying (never during a battle).
func remove_units(list: Array[Unit]) -> void:
	for u in list:
		if u.formation:
			u.formation.members.erase(u)
			u.formation = null
			alive[u.team] -= 1
	units = units.filter(func(u): return u.formation != null)
	for i in units.size():
		units[i].index = i
	formations = formations.filter(func(f): return not f.members.is_empty())
	for f in formations:
		f.capture_slots()


func clear(team := -1) -> void:
	var gone: Array[Unit] = units.filter(func(u): return team == -1 or u.team == team)
	remove_units(gone)


## Moves some soldiers into a formation of their own, so they can take
## a different order from the rest of their old group.
func split(list: Array[Unit]) -> Formation:
	if list.is_empty():
		return null
	var old := list[0].formation
	var f := new_formation(list[0].team, old.order)
	f.retreat_point = old.retreat_point
	for u in list:
		u.formation.members.erase(u)
		u.formation = f
		f.members.append(u)
	formations = formations.filter(func(x): return not x.members.is_empty())
	f.capture_slots()
	return f


func is_free(p: Vector2, r: float) -> bool:
	if not Rect2(inner_min, inner_max - inner_min).has_point(p):
		return false
	for o in obstacles:
		if o.pos.distance_to(p) < o.radius + r:
			return false
	return terrain.at(p) & Terrain.WALL == 0


func snapshot(team := -1) -> Array:
	var out := []
	for f in formations:
		if team == -1 or f.team == team:
			var list := []
			for u in f.members:
				list.append([u.data.id, u.pos.x, u.pos.y])
			out.append({"team": f.team, "order": f.order, "units": list, "waypoints": f.waypoints.duplicate()})
	return out


func restore(snap: Array) -> void:
	for g in snap:
		var f := new_formation(int(g.team), int(g.order))
		for e in g.units:
			add_unit(e[0], f.team, Vector2(e[1], e[2]), f)
		f.waypoints.assign(g.get("waypoints", []))
		f.capture_slots()


# --- Running ----------------------------------------------------------------

func start() -> void:
	for f in formations:
		f.capture_slots()
		f.goal = f.centroid
	grid.rebuild(units)
	combat.update_auras()
	_update_cover(true)
	running = true
	_check_winner()


func step() -> void:
	if not running:
		return
	tick += 1
	time += TICK
	grid.rebuild(units)
	terrain.begin_tick()
	if tick % 15 == 0:
		combat.update_auras()
	_update_cover()
	for f in formations:
		f.update(self, TICK)
	# Alternate the order so neither team always strikes first.
	var n := units.size()
	for k in n:
		var u := units[k if tick % 2 == 0 else n - 1 - k]
		if u.hp > 0.0:
			ai.update(u, TICK)
		elif u.death_time < CORPSE_TIME:
			u.prev_pos = u.pos
			u.death_time += TICK
	combat.update_projectiles(TICK)
	if not _splits.is_empty():
		_spawn_splits()
	if time - last_damage_time > STALEMATE_TIME:
		_break_stalemate()
	_check_winner()


## Who stands where, and who can be seen. A few soldiers per tick are enough.
func _update_cover(everyone := false) -> void:
	if not terrain.active and not _stealthy:
		return
	var i := 0 if everyone else tick % 5
	while i < units.size():
		var u := units[i]
		i += 1 if everyone else 5
		if u.hp <= 0.0:
			continue
		u.ground = terrain.at(u.pos)
		var hide := u.reveal_time <= 0.0 and (u.data.stealth or u.ground & Terrain.HIDE != 0)
		u.hidden = hide and grid.query(u.pos, SPOT_DISTANCE, 1 - u.team).is_empty()


## Soldiers that break into smaller ones when they fall.
func _spawn_splits() -> void:
	for u in _splits:
		for k in u.data.split_count:
			var side := Vector2.from_angle(u.facing).orthogonal() * (k - (u.data.split_count - 1) / 2.0) * 14.0
			var s := add_unit(u.data.split_into, u.team, terrain.open_pos(u.pos + side), u.formation)
			s.spawned = true
			s.radius *= 0.72
			s.max_hp *= 0.5
			s.hp = s.max_hp
			s.speed *= 1.2
			s.slot = u.slot + side
			s.age = 0.0
			s.facing = u.facing
	_splits.clear()


func _break_stalemate() -> void:
	last_damage_time = time
	# The enemy loses patience first; only if it is already advancing
	# (or there is nobody else to move) does everyone march.
	var moved := false
	for f in formations:
		if f.team == 1 and f.order == Formation.Order.HOLD and f.alive > 0:
			f.set_order(Formation.Order.MARCH)
			moved = true
	if not moved:
		for f in formations:
			if f.order != Formation.Order.CHARGE:
				f.set_order(Formation.Order.CHARGE)


func _check_winner() -> void:
	if winner != -1 or (alive[0] > 0 and alive[1] > 0):
		return
	winner = 2 if alive[0] == 0 and alive[1] == 0 else (0 if alive[1] == 0 else 1)


func on_death(d: Unit, killer: Unit) -> void:
	alive[d.team] -= 1
	kills[1 - d.team] += 1
	if not d.spawned:
		kill_value[1 - d.team] += d.data.cost
	if d.data.split_count > 0:
		_splits.append(d)
	d.state = Unit.State.DEAD
	d.set_target(null)
	if killer:
		killer.kills += 1
	if record_events:
		events.append([&"death", d.pos, 0.0, d.team])


func nearest_enemy(p: Vector2, team: int) -> Unit:
	# Nearest group first, then its nearest member: far cheaper than
	# comparing against every enemy soldier.
	var best_f: Formation = null
	var best := INF
	# Go for what can be seen; search the jungle only when nothing else is left.
	for f in formations:
		if f.team != team and f.alive > 0 and f.visible > 0:
			var d := f.centroid.distance_squared_to(p)
			if d < best:
				best = d
				best_f = f
	var search := best_f == null
	if search:
		for f in formations:
			if f.team != team and f.alive > 0:
				var d := f.centroid.distance_squared_to(p)
				if d < best:
					best = d
					best_f = f
	if best_f == null:
		return null
	var out: Unit = null
	best = INF
	for u in best_f.members:
		if u.hp > 0.0 and (search or not u.hidden):
			var d := u.pos.distance_squared_to(p)
			if d < best:
				best = d
				out = u
	return out


func nearest_commander(p: Vector2, team: int, exclude: Formation) -> Unit:
	var out: Unit = null
	var best := INF
	for u in units:
		if u.team == team and u.hp > 0.0 and u.data.aura_damage > 0.0 and u.formation != exclude:
			var d := u.pos.distance_squared_to(p)
			if d < best:
				best = d
				out = u
	return out


func count_by_type(team: int, only_alive := true) -> Dictionary:
	var out := {}
	for u in units:
		if u.team == team and (u.hp > 0.0 or not only_alive):
			out[u.data.id] = out.get(u.data.id, 0) + 1
	return out
