extends Control
## Title screen, with a small demo battle running behind it.

var _sim: BattleSim
var _view: UnitRenderer
var _acc := 0.0
var _land := Terrain.new()


func _ready() -> void:
	theme = UITheme.build()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var world := Node2D.new()
	add_child(world)
	_land.setup([{"type": "jungle", "x": 1330, "y": 330, "rx": 230, "ry": 130}, {"type": "mountain", "points": [[1000, 1010], [1230, 1060], [1420, 1030]], "width": 120}, {"type": "mud", "x": 1430, "y": 820, "rx": 130, "ry": 80}], [] as Array[Dictionary])
	var ground := Ground.new()
	world.add_child(ground)
	ground.setup("dusk", [] as Array[Dictionary], _land)
	_view = UnitRenderer.new()
	world.add_child(_view)
	var canopy := Canopy.new()
	world.add_child(canopy)
	canopy.setup("dusk", _land)
	_new_demo()
	var fit := func():
		var k := maxf(size.x, 1440.0) / 1500.0
		world.scale = Vector2.ONE * k
		world.position = size / 2 - BattleSim.SIZE / 2 * k + Vector2(140, 0)
	resized.connect(fit)
	fit.call()

	var fade := TextureRect.new()
	var g := Gradient.new()
	g.colors = [Color(UITheme.BG, 0.97), Color(UITheme.BG, 0.85), Color(UITheme.BG, 0.0)]
	g.offsets = [0.0, 0.32, 0.62]
	var tex := GradientTexture2D.new()
	tex.gradient = g
	fade.texture = tex
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)

	var logo := UITheme.row([], 2)
	for id in UnitFactory.ids():
		logo.add_child(ShapeIcon.new(id, 34, UITheme.CREAM))
	var played: bool = SaveManager.data.campaign_level > 0 or SaveManager.data.stats.battles > 0
	var col := UITheme.column([
		logo, UITheme.title("SHAPE LEGION", 104),
		UITheme.label("Draw your army. Give the order. Hold the line.", 18, UITheme.DIM), _gap(18),
		UITheme.primary(UITheme.button("Continue Campaign" if played else "Play Campaign", GameManager.go.bind("campaign"), "", 300), 24),
		_big("Sandbox", GameManager.play_sandbox), _big("Battle Simulator", GameManager.go.bind("simulator")),
		_big("Settings", func(): add_child(SettingsMenu.create())),
		_big("Exit Game", func():
			SaveManager.save_game()
			get_tree().quit())], 10)
	col.get_child(1).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	for c in col.get_children():
		if c is Button:
			c.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	col.grow_vertical = Control.GROW_DIRECTION_BOTH
	col.position.x = 90
	add_child(col)
	AudioManager.music("menu")
	UITheme.slide_in.call_deferred(col, Vector2(-60, 0))


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	return c


func _big(text: String, cb: Callable) -> Button:
	var b := UITheme.button(text, cb, "", 300)
	b.custom_minimum_size.y = 46
	b.add_theme_font_size_override("font_size", 18)
	return b


func _new_demo() -> void:
	if _sim:
		_sim.dispose()
	_sim = BattleSim.new(randi())
	_sim.terrain = _land
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for t in 2:
		EnemyController.deploy(_sim, t, EnemyStrategy.compose_count(60, "hard", rng), "normal", "march")
	_sim.start()


func _process(delta: float) -> void:
	_acc = minf(_acc + delta, 0.1)
	while _acc >= BattleSim.TICK:
		_acc -= BattleSim.TICK
		_sim.step()
	if _sim.winner != -1 and _sim.time > _sim.last_damage_time + 4.0:
		_new_demo()
	_view.draw_sim(_sim, _acc / BattleSim.TICK)


func _exit_tree() -> void:
	_sim.dispose()
