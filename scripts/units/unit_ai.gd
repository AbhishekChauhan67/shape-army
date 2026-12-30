class_name UnitAI
extends RefCounted
## Per-soldier state machine: IDLE -> SEARCHING -> MOVING -> ATTACKING -> DEAD.

const HOLD_LEASH := 60.0
const CHARGE_REACH := 420.0

var sim: BattleSim


func _init(s: BattleSim) -> void:
	sim = s


func update(u: Unit, dt: float) -> void:
	var f := u.formation
	var order := f.order
	u.prev_pos = u.pos
	u.attack_timer -= dt
	u.think_timer -= dt
	u.flash = maxf(u.flash - dt * 5.0, 0.0)
	u.lunge = maxf(u.lunge - dt * 5.0, 0.0)
	u.glow = maxf(u.glow - dt * 2.0, 0.0)
	u.age = minf(u.age + dt * 4.0, 1.0)
	u.reveal_time -= dt
	u.slow_time -= dt

	# Legs: ground, frost and rage all change the pace.
	var terrain := sim.terrain
	var pace := u.speed
	if u.ground:
		pace *= Terrain.pace(u.ground, 1.0 - u.stamina)
	if u.slow_time > 0.0:
		pace *= u.slow_factor
	if u.data.rage > 0.0:
		pace *= 1.0 + u.data.rage * 0.4 * (1.0 - u.hp / u.max_hp)

	var t := u.target
	if t and (t.hp <= 0.0 or t.hidden):
		u.set_target(null)
		t = null
		u.think_timer = 0.0
	if u.think_timer <= 0.0:
		u.think_timer = sim.rng.randf_range(0.35, 0.6)
		_choose_target(u, order)
		t = u.target
		if terrain.has_walls:
			_plan(u, t.pos if t else terrain.open_pos(f.anchor + u.slot))
			u.can_see = t == null or not u.data.ranged or u.data.lobbed or terrain.line_clear(u.pos, t.pos, Terrain.SHOT)

	var home := f.anchor + u.slot
	if terrain.has_walls:
		home = terrain.open_pos(home)
	var desired := Vector2.ZERO
	var look := u.vel
	if t:
		var to_t := t.pos - u.pos
		var dist := to_t.length()
		var reach := u.attack_range + u.radius + t.radius
		if u.data.ranged and u.ground & Terrain.HILL:
			reach += u.attack_range * 0.2
		look = to_t
		if order == Formation.Order.HOLD and home.distance_to(t.pos) > HOLD_LEASH + reach:
			u.set_target(null)       # it left our post, do not chase
		elif dist <= reach and u.can_see:
			u.state = Unit.State.ATTACKING
			if u.attack_timer <= 0.0:
				sim.combat.attack(u, t)
			if u.data.keep_distance > 0.0 and dist < u.data.keep_distance and not t.data.ranged:
				desired = -to_t / maxf(dist, 1.0) * pace * 0.75
		else:
			u.state = Unit.State.MOVING
			desired = to_t / maxf(dist, 1.0) * pace
			if order == Formation.Order.CHARGE:
				desired *= 1.15
	else:
		var to_home := home - u.pos
		var d := to_home.length()
		# In a crowd at a river bank, near enough is good enough.
		if d > (26.0 if terrain.has_walls and home != f.anchor + u.slot else 3.0):
			u.state = Unit.State.MOVING
			# Ease in, and allow a little extra pace to catch up with the slot.
			desired = to_home / d * minf(pace * 1.1, d * 4.0)
		else:
			u.state = Unit.State.IDLE if order == Formation.Order.HOLD else Unit.State.SEARCHING

	if u.data.heal > 0.0 and order != Formation.Order.CHARGE:
		desired = _tend(u, desired, pace)
		if u.patient:
			look = u.patient.pos - u.pos
	if not u.route.is_empty() and desired != Vector2.ZERO:
		desired = _follow_route(u, desired)

	# Horses build momentum while galloping freely.
	if u.charge_bonus > 0.0:
		if u.vel.length_squared() > u.speed * u.speed * 0.55:      # not in mud
			u.momentum = minf(u.momentum + dt * 0.9, 1.0)
		else:
			u.momentum = maxf(u.momentum - dt * 1.5, 0.0)

	var push := _separation(u, desired)
	if sim.obstacles.size() > 0 and desired != Vector2.ZERO:
		desired = _steer_around_obstacles(u, desired)
	if t and push.z != 0.0:
		# An ally blocks the way: slide around it instead of queueing up.
		desired += desired.orthogonal() * push.z
		desired = desired.limit_length(pace)
	u.vel = u.vel.lerp(desired, minf(dt * 9.0, 1.0))
	var before := u.pos
	u.pos += u.vel * dt + Vector2(push.x, push.y)
	for o in sim.obstacles:
		var away: Vector2 = u.pos - o.pos
		var min_d: float = o.radius + u.radius
		if away.length_squared() < min_d * min_d:
			u.pos = o.pos + (away.normalized() if away != Vector2.ZERO else Vector2.UP) * min_d
	u.pos = u.pos.clamp(sim.inner_min, sim.inner_max)
	if terrain.has_walls and terrain.at(u.pos) & Terrain.WALL:
		# Slide along the bank or the cliff.
		if terrain.at(Vector2(u.pos.x, before.y)) & Terrain.WALL == 0:
			u.pos.y = before.y
		elif terrain.at(Vector2(before.x, u.pos.y)) & Terrain.WALL == 0:
			u.pos.x = before.x
		else:
			u.pos = before if terrain.at(before) & Terrain.WALL == 0 else before.move_toward(terrain.open_pos(before), 6.0)

	if t == null and u.vel.length_squared() < 60.0:
		look = Vector2.RIGHT if u.team == 0 else Vector2.LEFT
	if look != Vector2.ZERO:
		u.facing = lerp_angle(u.facing, look.angle(), minf(dt * 8.0, 1.0))


## Finds a way round rivers and mountains when the straight line is blocked.
func _plan(u: Unit, to: Vector2) -> void:
	var terrain := sim.terrain
	if u.pos.distance_squared_to(to) < 400.0 or terrain.line_clear(u.pos, to, Terrain.NAV):
		u.route = PackedVector2Array()
		return
	if u.route.is_empty() or u.route_goal.distance_squared_to(to) > 6400.0:
		var path: Variant = terrain.find_path(u.pos, to)
		if path == null:
			u.think_timer = 0.07
			return
		u.route = path
		u.route_goal = to
		u.route_step = 0
	# Cut the corner whenever a later point is already in sight.
	while u.route_step < u.route.size() - 1 and terrain.line_clear(u.pos, u.route[u.route_step + 1], Terrain.NAV):
		u.route_step += 1


func _follow_route(u: Unit, desired: Vector2) -> Vector2:
	var to := u.route[u.route_step] - u.pos
	if to.length_squared() < 500.0:
		if u.route_step < u.route.size() - 1:
			u.route_step += 1
		else:
			u.route = PackedVector2Array()
			u.think_timer = 0.0
	return to.normalized() * desired.length()


## A medic treats the most wounded ally in reach, walks to those farther away
## and keeps clear of the enemy.
func _tend(u: Unit, desired: Vector2, pace: float) -> Vector2:
	var p := u.patient
	if p and (p.hp <= 0.0 or p.hp >= p.max_hp or p.pos.distance_to(u.pos) > u.data.heal_range * 1.8):
		p = null
	if u.attack_timer <= 0.0:
		p = null
		var worst := 0.97
		for i in sim.grid.query(u.pos, u.data.heal_range * 1.6, u.team):
			var a := sim.units[i]
			if a != u and a.hp > 0.0 and a.hp / a.max_hp < worst:
				worst = a.hp / a.max_hp
				p = a
		if p and p.pos.distance_to(u.pos) <= u.data.heal_range:
			sim.combat.heal(u, p)
		else:
			u.attack_timer = 0.3
	u.patient = p
	if u.target and u.target.pos.distance_to(u.pos) < 85.0:
		return (u.pos - u.target.pos).normalized() * pace
	if p:
		return Vector2.ZERO if p.pos.distance_to(u.pos) < u.data.heal_range * 0.7 else (p.pos - u.pos).normalized() * pace
	return Vector2.ZERO if u.target else desired


func _choose_target(u: Unit, order: Formation.Order) -> void:
	var reach := u.data.detection + maxf(u.attack_range - u.data.attack_range, 0.0)
	match order:
		Formation.Order.RETREAT:
			u.set_target(null)
			return
		Formation.Order.HOLD:
			reach = minf(reach, u.attack_range + 2.0 * u.radius + HOLD_LEASH)
		Formation.Order.CHARGE:
			reach = CHARGE_REACH
		Formation.Order.FOLLOW:
			reach *= 0.7
	# While riding round a flank, ignore anything that is not in the way.
	if not u.formation.waypoints.is_empty():
		reach *= 0.45
	var t := sim.grid.find_target(u, reach, sim.units)
	if t and order == Formation.Order.HOLD:
		var home := u.formation.anchor + u.slot
		if home.distance_to(t.pos) > HOLD_LEASH + u.attack_range + u.radius + t.radius:
			t = null
	u.set_target(t)


## Returns the push away from overlapping neighbours in x and y, and in z which
## way to sidestep when an ally stands directly ahead (0 = path is clear).
func _separation(u: Unit, desired: Vector2) -> Vector3:
	var grid := sim.grid
	var positions := grid.positions
	var radii := grid.radii
	var nxt := grid.next
	var cols := grid.cols
	var p := u.pos
	var me := u.index
	var r := u.radius
	var out := Vector2.ZERO
	var side := 0.0
	var span := r + 14.0 if r > 12.0 else 23.0 + r * 0.8
	var x0 := clampi(int((p.x - span) / SpatialGrid.CELL), 0, cols - 1)
	var x1 := clampi(int((p.x + span) / SpatialGrid.CELL), 0, cols - 1)
	var y0 := clampi(int((p.y - span) / SpatialGrid.CELL), 0, grid.rows - 1)
	var y1 := clampi(int((p.y + span) / SpatialGrid.CELL), 0, grid.rows - 1)
	for team in 2:
		var h := grid.heads[team]
		var ally := team == u.team
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				var i := h[y * cols + x]
				while i != -1:
					if i != me:
						var diff := p - positions[i]
						var min_d := r + radii[i] + 1.0
						var d2 := diff.length_squared()
						if d2 < min_d * min_d:
							var d := sqrt(d2)
							if d < 0.01:
								diff = Vector2.from_angle(me * 2.4)
								d = 1.0
							out += diff / d * (min_d - d) * 0.45
							if ally and side == 0.0 and desired.dot(diff) < 0.0:
								side = 0.8 if desired.cross(diff) < 0.0 else -0.8
					i = nxt[i]
	out = out.limit_length(5.0)
	return Vector3(out.x, out.y, side)


func _steer_around_obstacles(u: Unit, desired: Vector2) -> Vector2:
	var dir := desired.normalized()
	for o in sim.obstacles:
		var to_o: Vector2 = o.pos - u.pos
		var clear: float = o.radius + u.radius + 8.0
		var ahead := to_o.dot(dir)
		if ahead > 0.0 and ahead < clear + 70.0:
			var off := dir.cross(to_o)
			if absf(off) < clear:
				# Turn onto the tangent on whichever side is closer.
				var tangent := to_o.orthogonal().normalized() * (1.0 if off > 0.0 else -1.0)
				if tangent.dot(dir) < -0.2:
					tangent = -tangent
				var w := clampf(1.0 - (to_o.length() - clear) / 80.0, 0.0, 1.0)
				dir = dir.lerp(tangent, w).normalized()
	return dir * desired.length()
