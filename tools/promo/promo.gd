extends Node
## The 30 second trailer, staged in the real game.   tools/promo/make.sh
## Every battle is a live simulation; only the camera and captions are scripted.

const LENGTH := 30.0

var t := 0.0
var _shot := -1
var _shots: Array = []          # [start time, function]
var _world: Node2D
var _sim: BattleSim
var _view: UnitRenderer
var _fx: EffectsLayer
var _cam: Camera2D
var _ui: CanvasLayer
var _screen: Control
var _flash: ColorRect
var _acc := 0.0
var _speed := 1.0
var _cam_from := Vector3.ZERO   # x, y, zoom
var _cam_to := Vector3.ZERO
var _cam_time := 3.0
var _shot_time := 0.0
var _strokes: Array = []        # soldiers waiting to be drawn: [time, id, position, formation]
var _pen := Vector2.INF
var _forced := 0               # frames drawn while the window was covered


func _ready() -> void:
	if "minimized" in OS.get_cmdline_user_args():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
	get_tree().root.content_scale_size = Vector2i(1600, 900)      # same proportions as in the game
	SaveManager.save_path = "user://promo_save.json"      # never the player's own save
	SaveManager.data = SaveManager.defaults()
	SaveManager.data.settings.merge({"master": 0.9, "music": 0.85, "sfx": 0.6, "quality": 2}, true)
	AudioManager.apply_volumes()
	_ui = CanvasLayer.new()
	add_child(_ui)
	_flash = ColorRect.new()
	_flash.color = UITheme.CREAM
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.modulate.a = 0.0
	var top := CanvasLayer.new()
	top.layer = 50
	add_child(top)
	top.add_child(_flash)
	_shots = [[0.0, _draw_army], [4.6, _charge], [8.6, _river], [11.6, _jungle], [14.6, _siege],
		[17.6, _titans], [20.4, _roster], [23.0, _levels], [24.3, _upgrades], [25.6, _title]]
	AudioManager.music("deploy", 0.2)


func _process(delta: float) -> void:
	# macOS stops drawing a covered window and the film would freeze, so draw it here.
	# Deferred twice: after every node has queued its own redraw for this frame.
	if not DisplayServer.window_can_draw():
		_forced += 1
		(func(): _draw_covered.call_deferred(delta)).call_deferred()
	if _shot + 1 < _shots.size() and t >= _shots[_shot + 1][0]:
		_shot += 1
		_shot_time = 0.0
		_shots[_shot][1].call()
	t += delta
	_shot_time += delta
	_play(delta)
	if t > LENGTH - 0.7:
		AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.9 * (LENGTH - t) / 0.7, 0.0001)))


func _draw_covered(delta: float) -> void:
	RenderingServer.force_draw(false, delta)


func _exit_tree() -> void:
	print("covered frames: ", _forced)


func _play(delta: float) -> void:
	if _sim == null:
		return
	while not _strokes.is_empty() and _strokes[0][0] <= t:
		var s: Array = _strokes.pop_front()
		_sim.add_unit(s[1], 0, s[2], s[3]).age = 0.0
		_pen = s[2]
		AudioManager.play("place", -9)
	if _sim.running:
		_acc += delta * _speed
		while _acc >= BattleSim.TICK:
			_acc -= BattleSim.TICK
			_sim.step()
	else:
		for u in _sim.units:
			u.age = minf(u.age + delta * 4.5, 1.0)
	_fx.consume(_sim.events)
	_sim.events.clear()
	_fx.advance(delta * _speed)
	_view.draw_sim(_sim, _acc / BattleSim.TICK if _sim.running else 1.0)
	var k := smoothstep(0.0, 1.0, clampf(_shot_time / _cam_time, 0.0, 1.0))
	var c := _cam_from.lerp(_cam_to, k)
	_cam.position = Vector2(c.x, c.y)
	_cam.zoom = Vector2.ONE * c.z
	_fx.shake = maxf(_fx.shake - delta * 1.6, 0.0)
	_cam.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _fx.shake * 6.0


# --- Building blocks --------------------------------------------------------

func _stage(theme: String, features: Array, rocks: Array = []) -> void:
	if _sim:
		_sim.dispose()
	if _world:
		_world.queue_free()
	if _screen:
		_screen.queue_free()
		_screen = null
	_world = Node2D.new()
	add_child(_world)
	_sim = BattleSim.new(7)
	_sim.record_events = true
	_sim.set_ground(features, rocks)
	var ground := Ground.new()
	_world.add_child(ground)
	ground.setup(theme, _sim.obstacles, _sim.terrain)
	_view = UnitRenderer.new()
	_world.add_child(_view)
	var canopy := Canopy.new()
	_world.add_child(canopy)
	canopy.setup(theme, _sim.terrain)
	_fx = EffectsLayer.new()
	_world.add_child(_fx)
	_cam = Camera2D.new()
	_world.add_child(_cam)
	_cam.make_current()
	_acc = 0.0
	_speed = 1.0


func _camera(from: Vector3, to: Vector3, seconds: float) -> void:
	_cam_from = from
	_cam_to = to
	_cam_time = seconds


## A block of soldiers `wide` abreast, facing the enemy.
func _block(team: int, id: String, n: int, wide: int, at: Vector2, order := Formation.Order.MARCH) -> Formation:
	return EnemyController._place(_sim, team, id, n, wide, at, 1.0 if team == 0 else -1.0, order)


## Runs the battle up to `lead` seconds after the first blood (before, if negative).
func _begin(lead: float) -> void:
	var snap := _sim.snapshot()
	var probe := BattleSim.new(7)
	probe.terrain = _sim.terrain
	probe.obstacles = _sim.obstacles
	probe.restore(snap)
	probe.start()
	while probe.last_damage_time == 0.0 and probe.time < 60.0:
		probe.step()
	var at := probe.last_damage_time + lead
	probe.dispose()
	_sim.start()
	while _sim.time < at:
		_sim.step()
	_sim.events.clear()


func _cut() -> void:
	_flash.modulate.a = 0.75
	create_tween().tween_property(_flash, "modulate:a", 0.0, 0.22)


func _caption(text: String, seconds: float, size := 104, y := 0.80) -> void:
	var band := TextureRect.new()
	var g := Gradient.new()
	g.colors = [Color(0.08, 0.08, 0.09, 0.0), Color(0.08, 0.08, 0.09, 0.82)]
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_to = Vector2(0, 1)
	band.texture = tex
	band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	band.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	band.anchor_top = 0.58
	_ui.add_child(band)
	var l := UITheme.title(text, size)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.anchor_top = y - 0.1
	l.anchor_bottom = y + 0.1
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_ui.add_child(l)
	l.pivot_offset = Vector2(l.get_viewport_rect().size.x / 2, size * 0.8)
	l.scale = Vector2.ONE * 1.7
	l.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(l, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(l, "modulate:a", 1.0, 0.14)
	tw.tween_property(l, "scale", Vector2.ONE * 1.03, seconds - 0.36)
	tw.tween_property(l, "modulate:a", 0.0, 0.14)
	tw.parallel().tween_property(band, "modulate:a", 0.0, 0.14)
	tw.tween_callback(func():
		l.queue_free()
		band.queue_free())


# --- The shots --------------------------------------------------------------

func _draw_army() -> void:
	_stage("meadow", [{"type": "jungle", "x": 1180, "y": 270, "rx": 260, "ry": 90}, {"type": "rough", "x": 1230, "y": 1090, "rx": 260, "ry": 90}])
	for e in [["infantry", 24, 12, 1390], ["spearman", 12, 12, 1450], ["archer", 12, 12, 1510], ["knight", 5, 5, 1550]]:
		_block(1, e[0], e[1], e[2], Vector2(e[3], 700), Formation.Order.HOLD)
	_block(1, "cavalry", 6, 3, Vector2(1400, 440), Formation.Order.HOLD)
	# Strokes of the pen: a shield wall, a curve of archers, two wedges of riders.
	var at := 0.5
	for s in [
			["shield_guard", 28.0, 1, [Vector2(1060, 530), Vector2(1060, 870)]],
			["infantry", 25.0, 2, [Vector2(1005, 520), Vector2(1005, 880)]],
			["archer", 26.0, 1, [Vector2(930, 540), Vector2(900, 610), Vector2(890, 700), Vector2(900, 790), Vector2(930, 860)]],
			["cavalry", 28.0, 1, [Vector2(960, 470), Vector2(1050, 420), Vector2(960, 370)]],
			["berserker", 27.0, 1, [Vector2(960, 1010), Vector2(1050, 970), Vector2(960, 930)]]]:
		var f := _sim.new_formation(0, Formation.Order.MARCH)
		var pts := PlacementSystem.path_points(PackedVector2Array(s[3]), s[1], s[2])
		for i in pts.size():
			_strokes.append([at + 0.68 * i / pts.size(), s[0], pts[i], f])
		at += 0.76
	_camera(Vector3(1040, 750, 1.4), Vector3(1190, 785, 1.02), 4.4)
	_caption("DRAW YOUR ARMY", 4.4)


func _charge() -> void:
	_cut()
	for f in _sim.formations:
		f.order = Formation.Order.CHARGE
	_sim.grid.rebuild(_sim.units)
	_sim.start()
	_speed = 1.45
	_fx.shake = 0.9
	AudioManager.play("war_start", -2, 0.0)
	AudioManager.music("battle", 0.35, 1.0)
	_camera(Vector3(1190, 785, 1.02), Vector3(1220, 770, 1.55), 3.4)
	_caption("GIVE THE ORDER", 3.8)


func _river() -> void:
	_cut()
	_stage("meadow", [{"type": "river", "points": [[1240, -40], [1180, 350], [1230, 700], [1170, 1080], [1220, 1440]], "width": 110, "bridges": [[1225, 690]]}])
	_block(0, "shield_guard", 7, 7, Vector2(1130, 690), Formation.Order.HOLD)
	_block(0, "spearman", 14, 7, Vector2(1095, 690), Formation.Order.HOLD)
	_block(0, "archer", 20, 10, Vector2(1010, 690), Formation.Order.HOLD)
	_block(1, "infantry", 40, 8, Vector2(1420, 690), Formation.Order.CHARGE)
	_block(1, "knight", 10, 5, Vector2(1640, 690), Formation.Order.CHARGE)
	_begin(1.6)
	_speed = 1.3
	_camera(Vector3(1240, 750, 1.45), Vector3(1190, 750, 1.8), 3.0)
	_caption("HOLD THE BRIDGE", 3.0)


func _jungle() -> void:
	_cut()
	_stage("jungle", [{"type": "jungle", "x": 1180, "y": 520, "rx": 330, "ry": 130}, {"type": "jungle", "x": 1180, "y": 960, "rx": 330, "ry": 130}])
	_block(1, "infantry", 30, 5, Vector2(1240, 730), Formation.Order.MARCH)
	_block(0, "infantry", 5, 5, Vector2(860, 730), Formation.Order.HOLD)
	for y in [560, 900]:
		for x in [1080, 1170, 1260]:
			_block(0, "berserker" if x == 1170 else "infantry", 6, 3, Vector2(x, y), Formation.Order.HOLD)
	_sim.start()
	for i in 20:
		_sim.step()
	_speed = 1.0
	get_tree().create_timer(0.75).timeout.connect(func():
		for f in _sim.formations:
			if f.team == 0:
				f.set_order(Formation.Order.CHARGE)
		_speed = 1.4)
	_camera(Vector3(1150, 770, 1.35), Vector3(1130, 790, 1.7), 3.0)
	_caption("STRIKE FROM THE JUNGLE", 3.0)


func _siege() -> void:
	_cut()
	_stage("highland", [{"type": "mountain", "points": [[1180, 250], [1220, 560], [1170, 900], [1210, 1200]], "width": 130}])
	_block(0, "catapult", 10, 5, Vector2(1010, 690), Formation.Order.HOLD)
	_block(0, "shield_guard", 8, 8, Vector2(1070, 690), Formation.Order.HOLD)
	_block(1, "infantry", 48, 8, Vector2(1330, 690), Formation.Order.HOLD)
	_block(1, "archer", 16, 8, Vector2(1510, 690), Formation.Order.HOLD)
	_begin(-0.55)
	_speed = 1.5
	_camera(Vector3(1130, 740, 1.4), Vector3(1270, 750, 1.65), 3.0)
	_caption("SIEGE OVER MOUNTAINS", 3.0)


func _titans() -> void:
	_cut()
	_stage("dust", [{"type": "mud", "x": 1230, "y": 1010, "rx": 220, "ry": 90}])
	_block(0, "titan", 5, 5, Vector2(1130, 700), Formation.Order.CHARGE)
	_block(0, "medic", 5, 5, Vector2(1060, 700), Formation.Order.MARCH)
	_block(1, "infantry", 66, 11, Vector2(1300, 700), Formation.Order.CHARGE)
	_begin(0.15)
	_speed = 1.15
	_camera(Vector3(1210, 750, 1.5), Vector3(1230, 745, 1.95), 2.8)
	_caption("UNLEASH THE TITANS", 2.8)


func _roster() -> void:
	_cut()
	_blank()
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 66)
	grid.add_theme_constant_override("v_separation", 14)
	var i := 0
	for id in UnitFactory.ids():
		var icon := ShapeIcon.new(id, 118, UnitRenderer.TEAM_COLORS[0] if i % 2 == 0 else UnitRenderer.TEAM_COLORS[1])
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var name_ := UITheme.label(UnitFactory.get_data(id).display_name.to_upper(), 25, UITheme.CREAM, 700)
		name_.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var cell := UITheme.column([icon, name_], 0)
		cell.custom_minimum_size.x = 170
		grid.add_child(cell)
		UITheme.pop(cell, 0.05 * i)
		get_tree().create_timer(0.05 * i + 0.03).timeout.connect(func(): AudioManager.play("place", -4))
		i += 1
	grid.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	grid.grow_horizontal = Control.GROW_DIRECTION_BOTH
	grid.offset_top = 62
	_screen.add_child(grid)
	_caption("15 SHAPES. 15 ABILITIES.", 2.6, 100, 0.86)


func _blank() -> void:
	if _screen:
		_screen.queue_free()
	_screen = ColorRect.new()
	_screen.color = UITheme.BG
	_screen.theme = UITheme.build()
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(_screen)
	_ui.move_child(_screen, 0)


## The real campaign screen, with a campaign in progress.
func _campaign(page: String) -> void:
	_cut()
	_blank()
	var d := SaveManager.data
	d.campaign_level = 14
	d.gold = 1240
	d.reserves = {"infantry": 42, "spearman": 24, "cavalry": 16, "archer": 22, "shield_guard": 14, "knight": 12, "commander": 1, "medic": 6, "ranger": 11, "berserker": 8}
	d.upgrades = {"inf_hp": 3, "inf_damage": 2, "cav_speed": 2, "cav_charge": 1, "rng_range": 4, "rng_damage": 2, "army_cap": 8, "army_path": 2, "elite_hp": 2, "arc_power": 1}
	for i in 14:
		d.medals[str(i + 1)] = [7, 5, 7, 3][i % 4]
	GameManager.campaign_view = page
	# The screen asks for menu music; let the battle track play on.
	var track := AudioManager._track
	AudioManager._track = "menu"
	var page_ := load(GameManager.SCENES.campaign).instantiate() as Control
	_screen.add_child(page_)
	page_.scale = Vector2.ONE * 0.84            # leaves room for the caption
	page_.position = Vector2(1600 * 0.08, 0)
	AudioManager._track = track


func _levels() -> void:
	_campaign("levels")
	_caption("50 LEVELS", 1.3, 120, 0.915)


func _upgrades() -> void:
	_campaign("upgrades")
	_caption("24 UPGRADES", 1.3, 120, 0.915)


func _title() -> void:
	_cut()
	_stage("dusk", [])
	var mix := {"infantry": 30, "spearman": 14, "archer": 18, "knight": 10, "berserker": 10, "titan": 2, "cavalry": 10}
	EnemyController.deploy(_sim, 0, mix, "normal", "march")
	EnemyController.deploy(_sim, 1, mix, "normal", "march")
	_begin(2.0)
	_speed = 0.6
	_camera(Vector3(1200, 700, 1.15), Vector3(1200, 700, 1.4), 4.4)
	AudioManager.music("victory", 0.6, 1.5)
	AudioManager.play("victory", 0, 0.0)
	_screen = ColorRect.new()
	_screen.color = Color(0.08, 0.08, 0.09, 0.74)
	_screen.theme = UITheme.build()
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(_screen)
	var row := UITheme.row([], 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var i := 0
	for id in UnitFactory.ids():
		var icon := ShapeIcon.new(id, 58, UITheme.CREAM)
		row.add_child(icon)
		UITheme.pop(icon, 0.35 + 0.03 * i)
		i += 1
	var name_ := UITheme.title("SHAPE LEGION", 230)
	var line := UITheme.label("Draw your army. Give the order. Hold the line.", 38, UITheme.TEXT, 600)
	var mac := UITheme.label("A strategy auto-battler for macOS", 27, UITheme.GOLD, 700)
	for l in [line, mac]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var col := UITheme.column([row, name_, line, mac], 14)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	_screen.add_child(col)
	UITheme.pop(name_, 0.05, 1.6)
	UITheme.pop(line, 0.9, 0.9)
	UITheme.pop(mac, 1.3, 0.9)
