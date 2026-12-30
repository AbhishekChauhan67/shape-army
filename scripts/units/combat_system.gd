class_name CombatSystem
extends RefCounted
## Damage rules, attacks, auras and the pooled projectiles.

const MAX_PROJECTILES := 600
const HIT_RADIUS := 6.0

var sim: BattleSim
# Projectile pool: parallel arrays, slots [0, count) are in flight.
var count := 0
var p_pos := PackedVector2Array()
var p_vel := PackedVector2Array()
var p_life := PackedFloat32Array()
var p_owner: Array[Unit] = []
var p_span := PackedFloat32Array()     # flight time, to draw the arc of a lobbed shot


func _init(s: BattleSim) -> void:
	sim = s
	p_pos.resize(MAX_PROJECTILES)
	p_vel.resize(MAX_PROJECTILES)
	p_life.resize(MAX_PROJECTILES)
	p_owner.resize(MAX_PROJECTILES)
	p_span.resize(MAX_PROJECTILES)


## Damage `a` deals to `d` before random spread. `from` is the direction the
## blow comes from (defender towards attacker).
static func compute_damage(a: Unit, d: Unit, projectile := false, momentum := 0.0, from := Vector2.ZERO) -> float:
	var dmg: float = a.damage * (1.0 + a.damage_aura) * a.data.bonus_vs.get(d.data.id, 1.0)
	if momentum > 0.0 and not d.data.braced:
		dmg *= 1.0 + a.charge_bonus * momentum
	if a.data.rage > 0.0:
		dmg *= 1.0 + a.data.rage * (1.0 - a.hp / a.max_hp)
	if a.ground & Terrain.HILL and not d.ground & Terrain.HILL:
		dmg *= 1.15
	if projectile and d.ground & Terrain.HIDE:
		dmg *= 0.65
	var block := d.data.block_projectile if projectile else d.data.block_melee
	if block > 0.0:
		# A shield only covers the front.
		if from == Vector2.ZERO or Vector2.from_angle(d.facing).dot(from.normalized()) > 0.1:
			dmg *= 1.0 - block
	return dmg * (1.0 - d.protect_aura)


func apply_damage(d: Unit, amount: float, a: Unit) -> void:
	if d.hp <= 0.0:
		return
	var dealt := minf(amount, d.hp)
	d.hp -= amount
	d.flash = 1.0
	sim.last_damage_time = sim.time
	sim.damage_done[1 - d.team] += dealt
	if sim.record_events:
		sim.events.append([&"hit", d.pos, amount, d.team])
	if d.hp <= 0.0:
		d.hp = 0.0
		sim.on_death(d, a)


func attack(u: Unit, t: Unit) -> void:
	u.attack_timer = u.cooldown * sim.rng.randf_range(0.92, 1.08)
	u.lunge = 1.0
	var surprise := 1.0
	# Being noticed at the last moment does not spoil an ambush.
	if u.reveal_time <= 0.0 and (u.data.stealth or u.ground & Terrain.HIDE):
		surprise = 1.4 + u.data.ambush + sim.mods[u.team].get("ambush", 0.0)
	# Pathfinders keep their cover while shooting.
	if not u.data.pathfinder or u.ground & Terrain.HIDE == 0:
		u.hidden = false
		u.reveal_time = BattleSim.REVEAL_TIME
	if u.data.rage > 0.0:
		u.attack_timer /= 1.0 + u.data.rage * 0.6 * (1.0 - u.hp / u.max_hp)
	if u.data.ranged:
		_shoot(u, t)
		return
	var from := u.pos - t.pos
	var m := u.momentum if u.charge_bonus > 0.0 else 0.0
	var dmg := compute_damage(u, t, false, m, from) * surprise * sim.rng.randf_range(0.88, 1.12)
	if surprise > 1.0 and sim.record_events:
		sim.events.append([&"ambush", t.pos, 0.0, u.team])
	if m > 0.35:
		if t.data.braced:
			apply_damage(u, t.damage * 1.5, t)
		else:
			t.pos -= from.normalized() * 9.0 * m
		if sim.record_events:
			sim.events.append([&"charge", t.pos, m, u.team])
	elif sim.record_events:
		sim.events.append([&"melee", (u.pos + t.pos) * 0.5, 0.0, u.team])
	u.momentum = 0.0
	if u.data.knockback > 0.0:
		_shove(t, -from, u.data.knockback)
	var at := t.pos
	apply_damage(t, dmg, u)
	if u.data.splash > 0.0:
		_splash(u, at, 0.5, false, t)


func _shove(d: Unit, dir: Vector2, by: float) -> void:
	var to := d.pos + dir.normalized() * by * 10.0 / maxf(d.radius, 10.0)
	if sim.is_free(to, d.radius):
		d.pos = to


## Hurts every enemy of `a` near `p` except `skip`.
func _splash(a: Unit, p: Vector2, share: float, projectile: bool, skip: Unit = null) -> void:
	if sim.record_events:
		sim.events.append([&"blast", p, a.data.splash, a.team])
	for i in sim.grid.query(p, a.data.splash + 8.0, 1 - a.team):
		var d := sim.units[i]
		if d.hp > 0.0 and d != skip:
			if a.data.knockback > 0.0:
				_shove(d, d.pos - p, a.data.knockback * 0.6)
			apply_damage(d, compute_damage(a, d, projectile, 0.0, p - d.pos) * share * sim.rng.randf_range(0.88, 1.12), a)


func heal(u: Unit, ally: Unit) -> void:
	u.attack_timer = u.cooldown
	u.lunge = 0.6
	ally.hp = minf(ally.max_hp, ally.hp + u.data.heal * u.damage / u.data.damage)
	ally.glow = 1.0
	if sim.record_events:
		sim.events.append([&"heal", ally.pos, 0.0, u.team])


func _shoot(u: Unit, t: Unit) -> void:
	if count >= MAX_PROJECTILES:
		return
	var spd := u.data.projectile_speed
	# Lead the target a little, with slight inaccuracy.
	var aim := t.pos + t.vel * (u.pos.distance_to(t.pos) / spd)
	var dir := (aim - u.pos).normalized().rotated(sim.rng.randf_range(-0.035, 0.035))
	p_pos[count] = u.pos + dir * u.radius
	p_vel[count] = dir * spd
	p_life[count] = aim.distance_to(p_pos[count]) / spd if u.data.lobbed else (u.attack_range * 1.2 + 60.0) / spd
	p_span[count] = p_life[count]
	p_owner[count] = u
	count += 1
	if sim.record_events:
		sim.events.append([&"shoot", u.pos, 0.0, u.team])


func update_projectiles(dt: float) -> void:
	var grid := sim.grid
	var i := 0
	while i < count:
		var p := p_pos[i] + p_vel[i] * dt
		p_pos[i] = p
		p_life[i] -= dt
		var done := p_life[i] <= 0.0
		var a := p_owner[i]
		if a.data.lobbed:
			if done:
				_splash(a, p, 1.0, true)
		elif not done and sim.terrain.has_walls and sim.terrain.at(p) & Terrain.SHOT:
			done = true
			if sim.record_events:
				sim.events.append([&"arrow_hit", p, 0.0, a.team])
		elif not done:
			var h := grid.heads[1 - a.team]
			# A soldier can straddle a cell border, so test the overlapped cells.
			var y0 := clampi(int((p.y - 28.0) / SpatialGrid.CELL), 0, grid.rows - 1)
			var y1 := clampi(int((p.y + 28.0) / SpatialGrid.CELL), 0, grid.rows - 1)
			var x0 := clampi(int((p.x - 28.0) / SpatialGrid.CELL), 0, grid.cols - 1)
			var x1 := clampi(int((p.x + 28.0) / SpatialGrid.CELL), 0, grid.cols - 1)
			for y in range(y0, y1 + 1):
				for x in range(x0, x1 + 1):
					var j := h[y * grid.cols + x]
					while j != -1 and not done:
						var r := grid.radii[j] + HIT_RADIUS
						if grid.positions[j].distance_squared_to(p) < r * r:
							var d := sim.units[j]
							if d.hp > 0.0:
								var dmg := compute_damage(a, d, true, 0.0, -p_vel[i])
								if a.data.slow_time > 0.0:
									d.slow_time = a.data.slow_time
									d.slow_factor = a.data.slow_factor
								apply_damage(d, dmg * sim.rng.randf_range(0.88, 1.12), a)
								if sim.record_events:
									sim.events.append([&"arrow_hit", p, 0.0, a.team])
								done = true
						j = grid.next[j]
		if done:
			# Swap with the last live projectile: no allocation, no gaps.
			count -= 1
			p_pos[i] = p_pos[count]
			p_vel[i] = p_vel[count]
			p_life[i] = p_life[count]
			p_owner[i] = p_owner[count]
			p_span[i] = p_span[count]
			p_owner[count] = null
		else:
			i += 1


## Recomputes commander and shield-guard auras (called twice a second).
func update_auras() -> void:
	var sources: Array[Unit] = []
	for u in sim.units:
		u.damage_aura = 0.0
		u.protect_aura = 0.0
		if u.hp > 0.0 and u.data.aura_radius > 0.0:
			sources.append(u)
	for s in sources:
		for i in sim.grid.query(s.pos, s.data.aura_radius, s.team):
			var ally := sim.units[i]
			if ally != s:
				ally.damage_aura = maxf(ally.damage_aura, s.data.aura_damage)
				ally.protect_aura = maxf(ally.protect_aura, s.data.aura_protection)
