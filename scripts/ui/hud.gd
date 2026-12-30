class_name HUD
extends CanvasLayer
## Everything on screen during a battle. It only reads the battlefield and
## calls its public functions.

var field: Battlefield
var _root: Control
var _gold: Label
var _mine: Label
var _theirs: Label
var _status: Label
var _strength: StrengthBar
var _battle_bar: Control
var _top: Control
var _kills: Label
var _fps: Label
var _pause: Button
var _speeds: Array[Button] = []
var _restart: Button
var _cards := {}               # class id -> {button, count}
var _info: Label
var _recruit: HBoxContainer
var _tools: Array[Button] = []
var _ranks: Label
var _density: OptionButton
var _start: Button
var _bottom: Control
var _sandbox: Control
var _teams: Array[Button] = []
var _notice: Label
var _notice_time := 0.0
var _result: Control
var _menu: Control
var _saved: Control


func setup(b: Battlefield) -> void:
	field = b
	_root = Control.new()
	_root.theme = UITheme.build()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build_top()
	_build_bottom()
	var side := UnitPanel.new()
	_root.add_child(side)
	side.setup(field)
	side.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	side.offset_top = 70
	side.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	if GameManager.mode == GameManager.Mode.SANDBOX:
		_build_sandbox()
	_notice = UITheme.label("", 22, UITheme.CREAM, 700)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_notice.offset_top = 96
	_notice.add_theme_constant_override("outline_size", 7)
	_notice.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_root.add_child(_notice)

	EventManager.notice.connect(show_notice)
	EventManager.tool_changed.connect(func(_t): _sync_tools())
	EventManager.unit_type_changed.connect(func(_i): _sync_cards())
	EventManager.battle_started.connect(func():
		_notice_time = minf(_notice_time, 0.3)
		show_banner("FIGHT!"))
	EventManager.battle_decided.connect(func(w: int): show_banner(["ENEMY BROKEN", "ARMY LOST", "ALL FALLEN"][w] if GameManager.mode == GameManager.Mode.CAMPAIGN else "IT IS OVER"))
	EventManager.army_changed.connect(_sync_cards)
	EventManager.gold_changed.connect(func(_g): _sync_cards())
	EventManager.battle_started.connect(_on_phase)
	EventManager.battle_reset.connect(_on_phase)
	EventManager.battle_ended.connect(_show_result)
	if GameManager.mode == GameManager.Mode.CAMPAIGN:
		show_notice(GameManager.level.briefing, 7.0)
	_sync_cards()
	_on_phase()


func _process(delta: float) -> void:
	if _notice_time > 0.0:
		_notice_time -= delta
		_notice.modulate.a = clampf(_notice_time * 2.0, 0.0, 1.0)


## Large words that slam in and fade out.
func show_banner(text: String) -> void:
	var l := UITheme.title(text, 130)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.offset_bottom = -140
	_root.add_child(l)
	l.pivot_offset = _root.size / 2 - Vector2(0, 70)
	l.scale = Vector2.ONE * 2.2
	l.modulate.a = 0.0
	var t := l.create_tween()
	t.tween_property(l, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(l, "modulate:a", 1.0, 0.2)
	t.tween_interval(0.6)
	t.tween_property(l, "modulate:a", 0.0, 0.35)
	t.parallel().tween_property(l, "scale", Vector2.ONE * 1.08, 0.35)
	t.tween_callback(l.queue_free)


func show_notice(text: String, seconds := 2.4) -> void:
	_notice.text = text
	_notice_time = seconds


# --- Top bar ----------------------------------------------------------------

func _build_top() -> void:
	var title := "SANDBOX"
	var under := GameManager.sandbox_map
	if GameManager.mode == GameManager.Mode.CAMPAIGN:
		title = "LEVEL %d" % GameManager.level.number
		under = GameManager.level.name
	elif GameManager.mode == GameManager.Mode.SIMULATOR:
		title = "SIMULATOR"
		under = GameManager.simulator_setup.get("map", "Open field")
	_gold = UITheme.label("", 22, UITheme.TEXT, 700)
	var purse := UITheme.row([Glyph.new("coin", 22, UITheme.GOLD), _gold], 6)
	purse.visible = GameManager.mode == GameManager.Mode.CAMPAIGN
	_mine = UITheme.label("", 26, UnitRenderer.TEAM_COLORS[0].lightened(0.2), 700)
	_theirs = UITheme.label("", 26, UnitRenderer.TEAM_COLORS[1].lightened(0.15), 700)
	_status = UITheme.label("", 16, UITheme.TEXT, 700)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_kills = UITheme.label("", 16, UITheme.TEXT, 600)
	_fps = UITheme.label("", 13, UITheme.DIM)
	_strength = StrengthBar.new()
	_strength.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var left := UITheme.panel(UITheme.row([UITheme.column([UITheme.label(title, 26, UITheme.TEXT, 800), UITheme.label(under, 15, UITheme.DIM, 600)], 0), purse], 24))
	left.position = Vector2(14, 12)
	_root.add_child(left)
	_top = UITheme.panel(UITheme.column([UITheme.row([_mine, _strength, _theirs], 14), _status], 0))
	_top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_top.offset_top = 12
	_root.add_child(_top)
	var right := UITheme.row([_fps, UITheme.button("Menu", toggle_menu, "Settings and exit (Esc)", 76)], 14)
	right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right.offset_right = -16
	right.offset_top = 14
	_root.add_child(right)

	# Bottom centre while fighting: speed, pause, restart.
	_pause = UITheme.button("Pause", field.toggle_pause, "Pause or resume (Space)", 92)
	_restart = UITheme.button("Restart", field.restart_battle, "Back to deployment", 92)
	var speeds := UITheme.row([UITheme.label("GAME SPEED", 14, UITheme.DIM, 700)], 6)
	for v in Battlefield.SPEEDS:
		var b := UITheme.button(str(v).trim_suffix(".0") + "x", field.set_speed.bind(v), "Battle speed", 48)
		b.toggle_mode = true
		_speeds.append(b)
		speeds.add_child(b)
	_battle_bar = UITheme.panel(UITheme.column([UITheme.row([_pause, speeds, _restart], 18), _kills], 6))
	_kills.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_battle_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_battle_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_battle_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_battle_bar.offset_bottom = -16
	_root.add_child(_battle_bar)


func refresh() -> void:
	var sim := field.sim
	var campaign := field.ledger.campaign
	_gold.text = str(EconomyManager.gold)
	var deploying := field.phase == Battlefield.Phase.DEPLOY
	var unseen := 0
	var hp: Array[float] = [0.0, 0.0]
	for u in sim.units:
		hp[u.team] += u.hp
		if campaign and u.team == 1 and u.hidden and u.hp > 0.0:
			unseen += 1
	_strength.share = hp[0] / (hp[0] + hp[1]) if hp[0] + hp[1] > 0.0 else 0.5
	_mine.text = "%d / %d" % [sim.alive[0], field.ledger.caps[0]] if deploying and not campaign else str(sim.alive[0])
	_theirs.text = str(sim.alive[1] - unseen) + (" +?" if unseen > 0 else "")
	_kills.text = "Kills %d   Lost %d" % [sim.kills[0], sim.kills[1]]
	if deploying:
		_status.text = "Deploy your army" if unseen == 0 else "Something is hiding out there"
	elif field.phase == Battlefield.Phase.OVER:
		_status.text = "Battle over"
	else:
		_status.text = "Paused" if field.paused else "Fighting  %d:%02d" % [int(sim.time) / 60, int(sim.time) % 60]
	_pause.text = "Resume" if field.paused else "Pause"
	_pause.disabled = field.phase != Battlefield.Phase.BATTLE
	_restart.disabled = deploying
	for i in _speeds.size():
		_speeds[i].set_pressed_no_signal(field.speed == Battlefield.SPEEDS[i])
	_fps.visible = SaveManager.data.settings.show_fps
	_fps.text = "%d fps" % Engine.get_frames_per_second()
	var panel := _root.get_children().filter(func(c): return c is UnitPanel)[0] as UnitPanel
	if panel.visible and not deploying:
		panel.refresh()


# --- Bottom bar -------------------------------------------------------------

func _build_bottom() -> void:
	var cards := GridContainer.new()
	cards.columns = 8
	cards.add_theme_constant_override("h_separation", 4)
	cards.add_theme_constant_override("v_separation", 4)
	var ids := UnitFactory.ids()
	for i in ids.size():
		var id := ids[i]
		var d := UnitFactory.get_data(id)
		var key := " [%d]" % (i + 1) if i < 9 else ""
		var b := UITheme.button("", pick_unit.bind(id), "%s%s  (%s)\n%s\n%s" % [d.display_name, key, d.role, d.ability, d.description])
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(56, 60)
		var count := UITheme.label("", 14, UITheme.TEXT, 700)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var icon := ShapeIcon.new(id, 30)
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var col := UITheme.column([icon, count], 0)
		col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		b.add_child(col)
		cards.add_child(b)
		_cards[id] = {"button": b, "count": count, "icon": icon}

	_info = UITheme.label("", 15, UITheme.TEXT, 600)
	_info.custom_minimum_size.x = 188
	_recruit = UITheme.row([
		UITheme.button("Recruit 1", _buy.bind(1), "Add one soldier to your barracks"),
		UITheme.button("+5", _buy.bind(5), "Add five soldiers to your barracks")], 5)
	var info := UITheme.column([_info, _recruit], 6)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	var tips := ["Select and move soldiers (Q)\nDouble-click: whole class. Alt-click: one soldier.", "Place one at a time (T)", "Paint soldiers (B)", "Drag a line (L)", "Drag a filled rectangle (X)", "Drag a circle from its centre (O)", "Draw any curve (P)", "Remove soldiers (E)"]
	for t in 8:
		var b := UITheme.button(PlacementSystem.TOOL_NAMES[t], field.placement.set_tool.bind(t), tips[t], 76)
		b.toggle_mode = true
		b.add_theme_font_size_override("font_size", 15)
		_tools.append(b)
		grid.add_child(b)
	_ranks = UITheme.label("", 15, UITheme.TEXT, 600)
	_ranks.custom_minimum_size.x = 54
	_ranks.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_density = OptionButton.new()
	_density.focus_mode = Control.FOCUS_NONE
	_density.tooltip_text = "Spacing between soldiers"
	for d in ["Tight", "Normal", "Loose"]:
		_density.add_item(d)
	_density.select(1)
	_density.item_selected.connect(func(i): field.placement.density = i)
	var options := UITheme.row([
		UITheme.button("-", func(): set_ranks(field.placement.ranks - 1), "Fewer ranks ([)", 34), _ranks,
		UITheme.button("+", func(): set_ranks(field.placement.ranks + 1), "More ranks (])", 34), _density], 4)
	var edit := GridContainer.new()
	edit.columns = 2
	edit.add_theme_constant_override("h_separation", 4)
	edit.add_theme_constant_override("v_separation", 4)
	edit.add_child(UITheme.button("Undo", field.placement.undo, "Undo (Cmd+Z)", 80))
	edit.add_child(UITheme.button("Clear", func(): field.placement.clear_team(field.placement.team), "Remove all your soldiers", 80))
	edit.add_child(UITheme.button("Saved", _toggle_saved, "Load a saved formation", 80))
	if GameManager.mode == GameManager.Mode.CAMPAIGN:
		edit.add_child(UITheme.button("Last army", field.redeploy_last, "Deploy as in your previous battle", 80))
	_start = UITheme.primary(UITheme.button("FIGHT", field.start_battle, "Begin the battle (Enter)", 112), 28)
	_start.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var bar := UITheme.panel(UITheme.row([UITheme.column([grid, options], 4), cards, info, edit, _start], 18))
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.offset_bottom = -14
	_bottom = bar
	_root.add_child(bar)
	set_ranks(field.placement.ranks)


func pick_unit(id: String) -> void:
	if field.ledger.campaign and not EconomyManager.is_unlocked(id):
		show_notice("%s unlocks after level %d" % [UnitFactory.get_data(id).display_name, UnitFactory.get_data(id).unlock_level])
		AudioManager.play("deny", -8)
		_sync_cards()
		return
	field.placement.set_unit(id)


func set_ranks(n: int) -> void:
	field.placement.ranks = clampi(n, 1, 6)
	_ranks.text = "%d rank%s" % [field.placement.ranks, "" if field.placement.ranks == 1 else "s"]


func _buy(n: int) -> void:
	var id := field.placement.unit_id
	# "+5" near the cap buys what still fits.
	n = mini(n, maxi(1, EconomyManager.troop_cap(id) - EconomyManager.reserve(id)))
	if not EconomyManager.recruit(id, n):
		var full := EconomyManager.reserve(id) >= EconomyManager.troop_cap(id)
		show_notice(PlacementSystem.cap_reached(id) if full else "Not enough gold (%d needed)" % (EconomyManager.unit_cost(id) * n))
		AudioManager.play("deny", -8)


func _sync_tools() -> void:
	for i in _tools.size():
		_tools[i].set_pressed_no_signal(i == field.placement.tool)
	_sync_cards()


func _sync_cards() -> void:
	var campaign := field.ledger.campaign
	var placing := field.placement.tool not in [PlacementSystem.Tool.SELECT, PlacementSystem.Tool.ERASE, PlacementSystem.Tool.STAMP]
	var fielded := field.sim.count_by_type(field.placement.team)
	for id in _cards:
		var c: Dictionary = _cards[id]
		c.button.set_pressed_no_signal(placing and id == field.placement.unit_id)
		var locked := campaign and not EconomyManager.is_unlocked(id)
		c.icon.modulate.a = 0.25 if locked else 1.0
		c.count.modulate.a = 0.5 if locked else 1.0
		var col := UnitRenderer.TEAM_COLORS[field.placement.team]
		if c.icon.color != col:
			c.icon.color = col
			c.icon.queue_redraw()
		if locked:
			c.count.text = "Lv %d" % UnitFactory.get_data(id).unlock_level
		elif campaign:
			c.count.text = "%d/%d" % [fielded.get(id, 0), EconomyManager.troop_cap(id)]
		else:
			c.count.text = str(fielded.get(id, 0))
	var u := UnitFactory.create(field.placement.unit_id, 0, Vector2.ZERO, field.sim.mods[field.placement.team])
	_info.text = "%s%s\n%s\nHealth %d   Damage %d\nRange %d   Speed %d" % [u.data.display_name.to_upper(), "   %d gold" % EconomyManager.unit_cost(u.data.id) if campaign else "", u.data.ability, u.max_hp, u.damage, u.attack_range, u.speed]
	if campaign:
		_info.text += "\nIn barracks %d   Cap %d" % [field.ledger.in_reserve(u.data.id), EconomyManager.troop_cap(u.data.id)]
	_recruit.visible = campaign
	refresh()


# --- Sandbox tools ----------------------------------------------------------

func _build_sandbox() -> void:
	var sides := UITheme.row([], 4)
	for t in 2:
		var b := UITheme.button(["Blue", "Red"][t], set_team.bind(t), "Which army you are placing (Tab)", 98)
		b.toggle_mode = true
		_teams.append(b)
		sides.add_child(b)
	var col := UITheme.column([UITheme.label("PLACING", 12, UITheme.DIM, 700), sides])
	var sizes: Array[HSlider] = []
	for t in 2:
		var text := UITheme.label("", 13, UnitRenderer.TEAM_COLORS[t], 600)
		var s := HSlider.new()
		s.focus_mode = Control.FOCUS_NONE
		s.min_value = 10
		s.max_value = field.ledger.caps[t]
		s.step = 5
		var update := func(v: float):
			text.text = "%s army: %d" % [["Blue", "Red"][t], v]
		s.value_changed.connect(update)
		s.value = 50
		update.call(50)
		sizes.append(s)
		col.add_child(text)
		col.add_child(s)
	var diff := OptionButton.new()
	diff.focus_mode = Control.FOCUS_NONE
	for d in ["Easy mix", "Normal mix", "Hard mix"]:
		diff.add_item(d)
	diff.select(1)
	diff.item_selected.connect(func(i): field.difficulty = ["easy", "normal", "hard"][i])
	col.add_child(diff)
	col.add_child(UITheme.row([
		UITheme.button("Fill blue", func(): field.fill_side(0, int(sizes[0].value)), "Deploy a random blue army", 98),
		UITheme.button("Fill red", func(): field.fill_side(1, int(sizes[1].value)), "Deploy a random red army", 98)], 4))
	col.add_child(UITheme.button("Clear both", func():
		field.placement.clear_team(0)
		field.placement.clear_team(1)))
	var maps := OptionButton.new()
	maps.focus_mode = Control.FOCUS_NONE
	maps.tooltip_text = "Changing the battlefield clears it"
	for m in Terrain.PRESETS:
		maps.add_item(m)
	maps.select(Terrain.PRESETS.keys().find(GameManager.sandbox_map))
	maps.item_selected.connect(func(i):
		GameManager.sandbox_map = Terrain.PRESETS.keys()[i]
		GameManager.go("battle"))
	col.add_child(maps)
	col.add_child(UITheme.label("STRESS TEST", 12, UITheme.DIM, 700))
	var stress := UITheme.row([], 4)
	for n in [100, 300, 500]:
		stress.add_child(UITheme.button(str(n), func():
			field.fill_side(0, n / 2)
			field.fill_side(1, n / 2), "Fill both sides, %d soldiers in total" % n, 63))
	col.add_child(stress)
	_sandbox = UITheme.panel(col)
	_sandbox.position = Vector2(14, 92)
	_root.add_child(_sandbox)
	set_team(0)


func set_team(t: int) -> void:
	field.placement.team = t
	field.placement._stroke = null
	field.placement.queue_redraw()
	for i in _teams.size():
		_teams[i].set_pressed_no_signal(i == t)
	_sync_cards()


# --- Saved formations -------------------------------------------------------

func _toggle_saved() -> void:
	if _saved:
		_saved.queue_free()
		_saved = null
		return
	var list := UITheme.column([UITheme.label("SAVED FORMATIONS", 12, UITheme.DIM, 700)], 4)
	var saved: Array = SaveManager.data.formations
	if saved.is_empty():
		list.add_child(UITheme.label("Select soldiers on the field,\nthen press Save.", 14, UITheme.DIM))
	for f in saved:
		list.add_child(UITheme.row([
			UITheme.button(f.name, func():
				_toggle_saved()
				field.placement.stamp(f), "Place this formation", 180),
			UITheme.button("x", func():
				saved.erase(f)
				SaveManager.mark_dirty()
				_toggle_saved()
				_toggle_saved(), "Delete")], 4))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(236, minf(48 + saved.size() * 40, 420) if not saved.is_empty() else 76)
	scroll.add_child(list)
	_saved = UITheme.panel(scroll)
	_root.add_child(_saved)
	_saved.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	_saved.position.y -= _bottom.size.y


# --- Menus and results ------------------------------------------------------

func _on_phase() -> void:
	var deploying := field.phase == Battlefield.Phase.DEPLOY
	_bottom.visible = deploying
	_battle_bar.visible = not deploying
	var bar := _bottom if deploying else _battle_bar
	bar.modulate.a = 0.0
	bar.create_tween().tween_property(bar, "modulate:a", 1.0, 0.3)
	if _sandbox:
		_sandbox.visible = deploying
	if _saved:
		_toggle_saved()
	refresh()


func toggle_menu() -> void:
	if _menu:
		_menu.queue_free()
		_menu = null
		return
	if field.phase == Battlefield.Phase.BATTLE and not field.paused:
		field.toggle_pause()
	var col := UITheme.column([
		UITheme.title("PAUSED", 52),
		UITheme.primary(UITheme.button("Resume", func():
			toggle_menu()
			if field.paused:
				field.toggle_pause(), "", 260)),
		UITheme.button("Settings", func(): _root.add_child(SettingsMenu.create())),
		UITheme.button("Leave battle", _leave, "Your army is kept. An unfinished battle does not count."),
		UITheme.button("Main menu", GameManager.go.bind("menu"))], 10)
	_menu = UITheme.modal(UITheme.panel(col))
	_root.add_child(_menu)


func _leave() -> void:
	GameManager.go(["campaign", "menu", "simulator"][GameManager.mode])


func hide_result() -> void:
	if _result:
		_result.queue_free()
		_result = null


func _show_result(r: Dictionary) -> void:
	hide_result()
	var campaign := GameManager.mode == GameManager.Mode.CAMPAIGN
	var title := "VICTORY" if r.victory else ("DRAW" if r.draw else "DEFEAT")
	if campaign and r.victory:
		title = "LEVEL %d COMPLETE" % GameManager.level.number
	elif not campaign and not r.draw:
		title = "BLUE WINS" if r.victory else "RED WINS"
	var head := UITheme.title(title, 124, UITheme.CREAM if r.victory else (UITheme.DIM if r.draw else UITheme.DANGER))
	var col := UITheme.column([head], 12)
	var middle := func(c: Control) -> Control:
		c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(c)
		return c
	var share: float = r.survivors
	middle.call(UITheme.label("SURVIVORS", 15, UITheme.DIM, 700))
	var pct := middle.call(UITheme.label("0%", 44, UITheme.TEXT, 700)) as Label
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.step = 0.001
	bar.custom_minimum_size = Vector2(260, 6)
	bar.add_theme_stylebox_override("background", UITheme.box(Color("48494e"), Color.TRANSPARENT, 0, 2))
	bar.add_theme_stylebox_override("fill", UITheme.box(UITheme.CREAM, Color.TRANSPARENT, 0, 2))
	middle.call(bar)
	var late: Array[Control] = []
	var stats := "Time %d:%02d     Kills %d     Lost %d" % [int(r.time) / 60, int(r.time) % 60, r.kills[0], r.kills[1]]
	if r.has("reward"):
		stats += "     Recovered %d" % r.reward.recovered
	late.append(middle.call(UITheme.label(stats, 19, UITheme.TEXT, 600)))
	var buttons := UITheme.row([], 12)
	var gold: Label = null
	if r.has("reward"):
		var w: Dictionary = r.reward
		if r.victory:
			var have := int(SaveManager.data.medals.get(str(int(GameManager.level.number)), 0))
			var medals := UITheme.row([], 34)
			for m in GameManager.MEDALS:
				var icon := Glyph.new(m[1], 44, UITheme.GOLD if have & int(m[0]) else Color("5a5b60"))
				icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				medals.add_child(UITheme.column([icon, UITheme.label(m[2], 14, UITheme.TEXT if have & int(m[0]) else UITheme.DIM, 600)], 4))
			late.append(middle.call(medals))
		gold = UITheme.label("+0", 40, UITheme.TEXT, 700)
		late.append(middle.call(UITheme.row([Glyph.new("coin", 38, UITheme.GOLD), gold], 10)))
		var parts := ["Kills %d" % w.kills]
		for e in [["victory", "Victory"], ["medal_gold", "Medals"], ["war_chest", "War chest"], ["levy", "Emergency levy"]]:
			if w[e[0]] > 0:
				parts.append("%s %d" % [e[1], w[e[0]]])
		late.append(middle.call(UITheme.label("   ".join(parts), 16, UITheme.DIM, 600)))
		for id in w.unlocked:
			var d := UnitFactory.get_data(id)
			late.append(middle.call(UITheme.row([ShapeIcon.new(id, 42), UITheme.label("%s unlocked, up to %d: %s" % [d.display_name, EconomyManager.troop_cap(id), d.ability], 22, UITheme.TEXT, 700)])))
		if not w.caps.is_empty():
			var raised := UITheme.row([UITheme.label("TROOP CAPS UP", 15, UITheme.DIM, 700)], 14)
			for id in w.caps:
				raised.add_child(UITheme.row([ShapeIcon.new(id, 24), UITheme.label(str(w.caps[id]), 20, UITheme.TEXT, 700)], 4))
			late.append(middle.call(raised))
		if r.victory and int(GameManager.level.number) == GameManager.levels.size():
			late.append(middle.call(UITheme.label("The campaign is won. The legion is yours.", 22, UITheme.GOLD, 700)))
		var to := func(page: String):
			GameManager.campaign_view = page
			_leave()
		if r.victory and int(GameManager.level.number) < GameManager.levels.size():
			buttons.add_child(UITheme.primary(UITheme.button("Continue", to.bind("levels"), "", 170), 22))
			buttons.add_child(UITheme.button("Upgrades", to.bind("upgrades"), "", 130))
			buttons.add_child(UITheme.button("Fight again", field.restart_battle, "", 130))
		else:
			buttons.add_child(UITheme.primary(UITheme.button("Fight again", field.restart_battle, "", 170), 22))
			buttons.add_child(UITheme.button("Upgrades", to.bind("upgrades"), "", 130))
			buttons.add_child(UITheme.button("Levels", to.bind("levels"), "", 130))
	else:
		buttons.add_child(UITheme.primary(UITheme.button("Again", func():
			field.restart_battle()
			if GameManager.mode == GameManager.Mode.SIMULATOR:
				field.start_battle(), "", 150), 22))
		if GameManager.mode == GameManager.Mode.SIMULATOR:
			buttons.add_child(UITheme.button("Change armies", _leave, "", 130))
		buttons.add_child(UITheme.button("Main menu", GameManager.go.bind("menu"), "", 130))
	middle.call(buttons)
	_result = UITheme.modal(col)
	_root.add_child(_result)
	# Numbers roll up one after another. Buttons work from the start.
	var t := _result.create_tween()
	t.tween_interval(0.3)
	t.tween_method(func(v: float):
		pct.text = "%d%%" % int(round(v * 100))
		bar.value = v, 0.0, share, 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	if gold:
		t.tween_method(func(v: float):
			gold.text = "+%d" % int(round(v))
			AudioManager.play("coin", -12), 0.0, float(r.reward.total + r.reward.levy), 0.8)
	for i in late.size():
		late[i].modulate.a = 0.0
		_result.create_tween().tween_property(late[i], "modulate:a", 1.0, 0.3).set_delay(0.5 + i * 0.18)
