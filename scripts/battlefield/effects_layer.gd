class_name EffectsLayer
extends Node2D
## Short-lived visuals: sparks, dust, shards and damage numbers. Fixed-size
## pools; when they are full, new effects are skipped rather than slowing down.

const MAX_PARTICLES := 700
const MAX_NUMBERS := 40

var _batch: Batch
var _n := 0
var _pos := PackedVector2Array()
var _vel := PackedVector2Array()
var _life := PackedFloat32Array()
var _span := PackedFloat32Array()
var _size := PackedFloat32Array()
var _col := PackedColorArray()
var _numbers: Array = []        # [pos, text, age, colour]
var _rings: Array = []          # [pos, radius, age]
var _font: Font
var shake := 0.0                # the camera reads and drains this


func _ready() -> void:
	_batch = Batch.new().setup(ShapeLib.quad())
	add_child(_batch)
	_pos.resize(MAX_PARTICLES); _vel.resize(MAX_PARTICLES); _life.resize(MAX_PARTICLES)
	_span.resize(MAX_PARTICLES); _size.resize(MAX_PARTICLES); _col.resize(MAX_PARTICLES)
	_font = UITheme.font(700)


func _emit(p: Vector2, n: int, speed: float, life: float, size: float, col: Color) -> void:
	var quality: int = SaveManager.data.settings.quality
	if quality == 0:
		n = int(ceil(n / 3.0))
	for k in n:
		if _n >= MAX_PARTICLES:
			return
		_pos[_n] = p
		_vel[_n] = Vector2.from_angle(randf() * TAU) * speed * randf_range(0.3, 1.0)
		_span[_n] = life * randf_range(0.6, 1.0)
		_life[_n] = _span[_n]
		_size[_n] = size * randf_range(0.6, 1.2)
		_col[_n] = col
		_n += 1


## Turns simulation events into effects and sounds.
func consume(events: Array) -> void:
	for e in events:
		var p: Vector2 = e[1]
		var team_col: Color = UnitRenderer.TEAM_COLORS[e[3]]
		match e[0]:
			&"hit":
				_add_number(p, e[2], e[3])
			&"melee":
				_emit(p, 2, 90, 0.22, 3.0, Color(1, 0.95, 0.7))
				AudioManager.play("melee", -9)
			&"charge":
				_emit(p, 8, 150, 0.45, 5.0, Color(0.85, 0.78, 0.6, 0.8))
				AudioManager.play("charge", -5)
			&"shoot":
				AudioManager.play("arrow", -11)
			&"arrow_hit":
				_emit(p, 2, 60, 0.2, 2.5, Color(1, 1, 0.85))
				AudioManager.play("impact", -10)
			&"ambush":
				_emit(p, 9, 170, 0.4, 5.0, Color(0.95, 0.9, 1.0))
				shake = maxf(shake, 0.15)
			&"blast":
				_emit(p, int(e[2] * 0.4), e[2] * 5.0, 0.5, 6.5, Color(0.8, 0.72, 0.58, 0.9))
				_rings.append([p, e[2], 0.0])
				shake = maxf(shake, 0.4)
				AudioManager.play("blast", -5)
			&"heal":
				_emit(p, 2, 40, 0.5, 3.5, Color(0.5, 1.0, 0.55))
				AudioManager.play("heal", -15)
			&"death":
				_emit(p, 7, 110, 0.55, 5.0, team_col)
				AudioManager.play("death", -10)


func _add_number(p: Vector2, amount: float, team: int) -> void:
	var quality: int = SaveManager.data.settings.quality
	# Small hits only show a number when the screen is not busy.
	if quality == 0 or _numbers.size() >= MAX_NUMBERS or (amount < 18.0 and _numbers.size() > 14):
		return
	_numbers.append([p + Vector2(randf_range(-6, 6), -14), str(int(round(amount))), 0.0, UnitRenderer.TEAM_COLORS[team].lightened(0.6)])


func advance(dt: float) -> void:
	var i := 0
	_batch.begin()
	while i < _n:
		_life[i] -= dt
		if _life[i] <= 0.0:
			_n -= 1
			_pos[i] = _pos[_n]; _vel[i] = _vel[_n]; _life[i] = _life[_n]
			_span[i] = _span[_n]; _size[i] = _size[_n]; _col[i] = _col[_n]
			continue
		_vel[i] *= maxf(1.0 - dt * 4.0, 0.0)
		_pos[i] += _vel[i] * dt
		var k := _life[i] / _span[i]
		var c := _col[i]
		c.a *= k
		_batch.add(_pos[i], k * 3.0, _size[i] * k, _size[i] * k, c)
		i += 1
	_batch.commit()
	if not _rings.is_empty():
		for r in _rings:
			r[2] += dt * 3.0
		_rings = _rings.filter(func(r): return r[2] < 1.0)
		queue_redraw()
	if not _numbers.is_empty():
		for e in _numbers:
			e[2] += dt
			e[0].y -= 26.0 * dt
		_numbers = _numbers.filter(func(e): return e[2] < 0.7)
		queue_redraw()


func clear() -> void:
	_n = 0
	_numbers.clear()
	_rings.clear()
	queue_redraw()


## Paper confetti for the winner.
func celebrate(at: Array[Vector2], team: int) -> void:
	for p in at:
		_emit(p, 5, 190, 1.6, 6.0, [UITheme.GOLD, UITheme.CREAM, UnitRenderer.TEAM_COLORS[team]].pick_random())


func _draw() -> void:
	for r in _rings:
		draw_arc(r[0], r[1] * (0.35 + r[2] * 0.75), 0, TAU, 32, Color(1, 0.92, 0.75, (1.0 - r[2]) * 0.6), 5.0 * (1.0 - r[2]) + 1.0, true)
	for e in _numbers:
		var c: Color = e[3]
		c.a = clampf((0.7 - e[2]) * 3.0, 0.0, 1.0)
		draw_string_outline(_font, e[0], e[1], HORIZONTAL_ALIGNMENT_CENTER, -1, 13, 4, Color(0, 0, 0, c.a * 0.7))
		draw_string(_font, e[0], e[1], HORIZONTAL_ALIGNMENT_CENTER, -1, 13, c)
