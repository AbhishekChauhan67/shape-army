extends Control
## Build two armies by numbers, then watch them fight.

var _counts: Array[Dictionary] = [{}, {}]
var _labels: Array[Dictionary] = [{}, {}]
var _totals: Array[Label] = []
var _stances: Array[OptionButton] = []
var _theme_pick: OptionButton
var _map_pick: OptionButton


func _ready() -> void:
	theme = UITheme.build()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = UITheme.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var last: Array = GameManager.simulator_setup.get("armies", [{"infantry": 20, "archer": 10}, {"infantry": 20, "cavalry": 8}])
	_counts = [last[0].duplicate(), last[1].duplicate()]
	var columns := UITheme.row([_army_panel(0), _army_panel(1)], 24)
	_theme_pick = OptionButton.new()
	_theme_pick.focus_mode = Control.FOCUS_NONE
	for t in Ground.THEMES:
		_theme_pick.add_item(t.capitalize())
	_map_pick = OptionButton.new()
	_map_pick.focus_mode = Control.FOCUS_NONE
	for m in Terrain.PRESETS:
		_map_pick.add_item(m)
	var stress := UITheme.row([UITheme.label("Stress test", 15, UITheme.DIM)], 6)
	for n in [100, 300, 500]:
		stress.add_child(UITheme.button(str(n), _stress.bind(n), "%d soldiers in total" % n, 60))
	var page := UITheme.column([
		UITheme.row([UITheme.button("Back", GameManager.go.bind("menu"), "", 80), UITheme.label("Battle Simulator", 30, UITheme.TEXT, 800)], 18),
		columns,
		UITheme.row([UITheme.label("Battlefield", 15, UITheme.DIM), _map_pick, _theme_pick, stress, UITheme.spacer(),
			UITheme.primary(UITheme.button("FIGHT", _fight, "", 180), 24)], 16)], 20)
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.add_child(page)
	add_child(c)
	_refresh()
	AudioManager.music("menu")


func _army_panel(t: int) -> Control:
	var total := UITheme.label("", 15, UITheme.DIM)
	_totals.append(total)
	var col := UITheme.column([UITheme.row([UITheme.label(["Blue army", "Red army"][t], 20, UnitRenderer.TEAM_COLORS[t], 700), UITheme.spacer(), total])], 3)
	for id in UnitFactory.ids():
		var n := UITheme.label("", 17, UITheme.TEXT, 700)
		n.custom_minimum_size.x = 44
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_labels[t][id] = n
		var name_ := UITheme.label(UnitFactory.get_data(id).display_name, 15)
		name_.custom_minimum_size.x = 130
		col.add_child(UITheme.row([ShapeIcon.new(id, 28, UnitRenderer.TEAM_COLORS[t]), name_,
			UITheme.button("-10", _change.bind(t, id, -10), "", 44), UITheme.button("-", _change.bind(t, id, -1), "", 34), n,
			UITheme.button("+", _change.bind(t, id, 1), "", 34), UITheme.button("+10", _change.bind(t, id, 10), "", 44)], 6))
	var stance := OptionButton.new()
	stance.focus_mode = Control.FOCUS_NONE
	for s in ["March", "Hold", "Mixed"]:
		stance.add_item(s)
	_stances.append(stance)
	col.add_child(UITheme.row([UITheme.label("Orders", 15, UITheme.DIM), stance, UITheme.spacer(),
		UITheme.button("Random", _random.bind(t)), UITheme.button("Clear", func():
			_counts[t] = {}
			_refresh())]))
	return UITheme.panel(col)


func _sum(t: int) -> int:
	return _counts[t].values().reduce(func(a, b): return a + b, 0)


func _change(t: int, id: String, by: int) -> void:
	var limit := int(SaveManager.data.settings.max_units) / 2
	by = mini(by, limit - _sum(t))
	_counts[t][id] = maxi(0, _counts[t].get(id, 0) + by)
	_refresh()


func _random(t: int, n := 0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_counts[t] = EnemyStrategy.compose_count(n if n > 0 else rng.randi_range(20, 100), ["easy", "normal", "hard"].pick_random() if n == 0 else "hard", rng)
	_refresh()


func _refresh() -> void:
	for t in 2:
		var cost := 0
		for id in _labels[t]:
			var n: int = _counts[t].get(id, 0)
			_labels[t][id].text = str(n)
			cost += n * UnitFactory.get_data(id).cost
		_totals[t].text = "%d soldiers, worth %d gold" % [_sum(t), cost]


func _stress(n: int) -> void:
	_random(0, n / 2)
	_random(1, n / 2)
	_fight()


func _fight() -> void:
	if _sum(0) == 0 or _sum(1) == 0:
		AudioManager.play("deny")
		return
	GameManager.play_simulator({
		"armies": [_counts[0].duplicate(), _counts[1].duplicate()],
		"stances": _stances.map(func(s): return ["march", "hold", "mixed"][s.selected]),
		"map": Terrain.PRESETS.keys()[_map_pick.selected],
		"theme": Ground.THEMES.keys()[_theme_pick.selected]})
