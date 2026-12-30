class_name UnitRenderer
extends Node2D
## Draws every soldier, arrow, health bar and selection ring from the
## simulation's data. One draw call per class, whatever the army size.

const TEAM_COLORS: Array[Color] = [Color(0.22, 0.55, 1.0), Color(0.96, 0.32, 0.2)]

var _bodies := {}
var _shadows: Array[MultiMeshInstance2D] = []
var _rings: Batch
var _bars: Batch
var _arrows: Batch
var _rocks: Batch
## In a real battle, hidden enemies are really hidden from the player.
var fog := false


func _ready() -> void:
	_rings = _batch(ShapeLib.ring_mesh())
	for id in UnitFactory.ids():
		var shadow := MultiMeshInstance2D.new()
		shadow.position = Vector2(5, 9)
		shadow.modulate = Color(0, 0, 0, 0.32)
		add_child(shadow)
		_shadows.append(shadow)
		var b := Batch.new().setup(ShapeLib.soldier_mesh(UnitFactory.get_data(id)))
		shadow.multimesh = b.multimesh       # shares the data, costs nothing
		_bodies[id] = b
	# The side of each shape: the same soldiers again, darker and lower.
	for id in _bodies:
		for depth in [4.5, 2.5]:
			var side := MultiMeshInstance2D.new()
			side.multimesh = _bodies[id].multimesh
			side.position = Vector2(0, depth)
			side.modulate = Color(0.5, 0.5, 0.56)
			add_child(side)
	for id in _bodies:
		add_child(_bodies[id])
	_arrows = _batch(ShapeLib.arrow_mesh())
	_rocks = _batch(ShapeLib.disc_mesh())
	_bars = _batch(ShapeLib.quad())
	apply_quality()
	EventManager.settings_changed.connect(apply_quality)


func _batch(m: Mesh) -> Batch:
	var b := Batch.new().setup(m)
	add_child(b)
	return b


func apply_quality() -> void:
	for s in _shadows:
		s.visible = SaveManager.data.settings.quality >= 1


## `alpha` is how far we are between the last two simulation ticks (0..1).
func draw_sim(sim: BattleSim, alpha: float) -> void:
	for id in _bodies:
		_bodies[id].begin()
	_rings.begin()
	_bars.begin()
	_arrows.begin()
	_rocks.begin()
	var now := Time.get_ticks_msec() / 1000.0
	for u in sim.units:
		var p := u.prev_pos.lerp(u.pos, alpha)
		var col := TEAM_COLORS[u.team]
		var size := u.radius / u.data.radius
		if u.hp <= 0.0:
			# Death: shrink, spin and fade.
			var k := u.death_time / BattleSim.CORPSE_TIME
			if k >= 1.0:
				continue
			size *= 1.0 - k * 0.7
			col = col.darkened(0.35)
			col.a = 1.0 - k
			_bodies[u.data.id].add(p, u.facing + k * 2.5, size, size, col)
			continue
		if u.hidden:
			if fog and u.team == 1:
				continue
			col = col.darkened(0.25)
			col.a = 0.5
		if u.slow_time > 0.0:
			col = col.lerp(Color(0.72, 0.95, 1.0), 0.5)
		if u.glow > 0.0:
			col = col.lerp(Color(0.5, 1.0, 0.55), u.glow * 0.6)
		if u.data.rage > 0.0:
			col = col.lightened((1.0 - u.hp / u.max_hp) * 0.25)
		if u.flash > 0.0:
			col = col.lerp(Color(1.25, 1.25, 1.25), u.flash * 0.4)
		if u.lunge > 0.0:
			p += Vector2.from_angle(u.facing) * u.lunge * (-2.5 if u.data.ranged else 5.0)
		var sx := size
		var sy := size
		if u.age < 1.0:
			# Pop in with a little overshoot.
			var k := 1.0 - u.age
			sx *= 1.0 - k * k * (1.0 - 2.2 * u.age)
			sy = sx
		elif sim.running and u.state == Unit.State.MOVING:
			var step := sin(now * u.speed * 0.17 + u.index * 1.7) * 0.055
			sx *= 1.0 + step
			sy *= 1.0 - step
			p.y -= absf(step) * 22.0
		if u.lunge > 0.0:
			sx *= 1.0 + u.lunge * 0.14
			sy *= 1.0 - u.lunge * 0.09
		_bodies[u.data.id].add(p, u.facing, sx, sy, col)
		if u.selected:
			_rings.add(p, 0.0, u.radius + 6.0, u.radius + 6.0, Color(1.0, 0.95, 0.55, 0.95))
		if u.hp < u.max_hp or (u.selected and sim.running):
			var w := u.radius * 2.0
			var f := u.hp / u.max_hp
			var y := p.y - u.radius - 8.0
			_bars.add(Vector2(p.x, y), 0.0, w + 2.0, 4.5, Color(0.05, 0.06, 0.08, 0.8))
			_bars.add(Vector2(p.x - w * (1.0 - f) * 0.5, y), 0.0, w * f, 2.6, Color(0.95, 0.3, 0.2).lerp(Color(0.45, 0.9, 0.4), f))
	var c := sim.combat
	for i in c.count:
		var v := c.p_vel[i]
		var by := c.p_owner[i]
		if by.data.lobbed:
			var q := c.p_pos[i] - v * BattleSim.TICK * (1.0 - alpha)
			var h := sin(PI * clampf(c.p_life[i] / maxf(c.p_span[i], 0.01), 0.0, 1.0))
			_rocks.add(q + Vector2(6, 9) * h, 0, 6, 6, Color(0, 0, 0, 0.3))
			_rocks.add(q - Vector2(0, 70.0 * h), 0, 6.0 + h * 3.0, 6.0 + h * 3.0, Color("8d8c84").lerp(TEAM_COLORS[by.team], 0.3))
			continue
		_arrows.add(c.p_pos[i] - v * BattleSim.TICK * (1.0 - alpha), v.angle(), 1.0, 1.0, Color(0.75, 0.97, 1.0) if by.data.slow_time > 0.0 else TEAM_COLORS[by.team].lightened(0.55))
	for id in _bodies:
		_bodies[id].commit()
	_rings.commit()
	_bars.commit()
	_arrows.commit()
	_rocks.commit()
