extends Control
## Between battles. Two pages: the level map, and the upgrade tree with the
## recruiting office beside it.

var _gold: Label
var _gold_shown := -1.0
var _page: Control
var _tree: UpgradeTree
var _map: LevelMap
var _rows := {}
var _total: Label
var _fight: Button
var _level := 1
var _region := 0
var _holding := ""              # class whose + button is held down
var _hold_time := 0.0


func _ready() -> void:
	theme = UITheme.build()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = UITheme.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_page = Control.new()
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_page)
	_gold = UITheme.label("", 34, UITheme.TEXT, 700)
	var purse := UITheme.row([Glyph.new("coin", 32, UITheme.GOLD), _gold], 10)
	purse.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	purse.grow_horizontal = Control.GROW_DIRECTION_BOTH
	purse.offset_top = 22
	add_child(purse)
	var back := UITheme.button("Back", GameManager.go.bind("menu"), "", 84)
	back.position = Vector2(24, 22)
	add_child(back)

	_level = mini(SaveManager.data.campaign_level + 1, GameManager.levels.size())
	_region = (_level - 1) / 10
	_gold_shown = EconomyManager.gold
	open_page(GameManager.campaign_view)
	AudioManager.music("menu")
	EventManager.gold_changed.connect(func(_g): refresh.call_deferred())
	EventManager.army_changed.connect(func(): refresh.call_deferred())
	EventManager.upgrades_changed.connect(func(): refresh.call_deferred())


func open_page(which: String) -> void:
	GameManager.campaign_view = which
	_tree = null
	_map = null
	_rows.clear()
	_holding = ""
	UITheme.clear(_page)
	if which == "upgrades":
		_build_upgrades()
	else:
		_build_levels()
	_page.modulate.a = 0.0
	create_tween().tween_property(_page, "modulate:a", 1.0, 0.2)
	refresh()


func _process(delta: float) -> void:
	# The purse counts up and down instead of jumping.
	_gold_shown = lerpf(_gold_shown, EconomyManager.gold, 1.0 - exp(-10.0 * delta))
	if absf(_gold_shown - EconomyManager.gold) < 1.0:
		_gold_shown = EconomyManager.gold
	_gold.text = str(int(round(_gold_shown)))
	if _holding != "":
		_hold_time += delta
		if _hold_time > 0.35:
			_hold_time -= 0.06
			if not EconomyManager.recruit(_holding):
				_holding = ""
			else:
				AudioManager.play("coin", -10)


func refresh() -> void:
	if _tree:
		_tree.refresh()
	var total := 0
	for id in _rows:
		var r: Dictionary = _rows[id]
		var n := EconomyManager.reserve(id)
		total += n
		var cap := EconomyManager.troop_cap(id)
		var text := "%d / %d" % [n, cap]
		if r.count.text != "" and r.count.text != text:
			UITheme.pop(r.count, 0.0, 0.8)
		r.count.text = text
		r.bar.max_value = maxi(cap, n)
		r.bar.value = n
		r.price.text = str(EconomyManager.unit_cost(id))
		r.button.disabled = EconomyManager.recruitable(id) < 1
		r.button.tooltip_text = "Recruit one. Hold to keep buying." if n < cap else PlacementSystem.cap_reached(id)
	if _total:
		_total.text = "%d soldiers. Winning levels raises the caps." % total


func _bottom(buttons: Array) -> void:
	var row := UITheme.row(buttons, 14)
	row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	row.offset_bottom = -26
	_page.add_child(row)


# --- Upgrades and recruiting ------------------------------------------------

func _build_upgrades() -> void:
	_tree = UpgradeTree.new()
	_tree.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tree.offset_left = 20
	_tree.offset_top = 80
	_tree.offset_right = -424
	_tree.offset_bottom = -92
	_page.add_child(_tree)
	var list := UITheme.column([UITheme.row([UITheme.label("RECRUIT", 26, UITheme.TEXT, 800), UITheme.spacer(), UITheme.label("HOLD TO BUY", 13, UITheme.DIM, 700)])], 5)
	for id in UnitFactory.ids():
		list.add_child(_recruit_row(id))
	_total = UITheme.label("", 15, UITheme.DIM, 600)
	list.add_child(_total)
	var panel := UITheme.panel(list)
	panel.custom_minimum_size.x = 384
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.offset_right = -24
	_page.add_child(panel)
	_bottom([_tab("Levels", "levels"), _fight_button()])


func _recruit_row(id: String) -> Control:
	var d := UnitFactory.get_data(id)
	var open := EconomyManager.is_unlocked(id)
	var icon := ShapeIcon.new(id, 30, UITheme.CREAM if open else UITheme.LINE)
	var name_ := UITheme.label(d.display_name.to_upper(), 16, UITheme.TEXT if open else UITheme.DIM, 700)
	var head := UITheme.row([name_, UITheme.spacer()], 5)
	var col := UITheme.column([head], 1)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := UITheme.row([icon, col], 9)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.tooltip_text = "%s: %s\n%s" % [d.role, d.ability, d.description]
	row.custom_minimum_size.y = 37
	if not open:
		head.add_child(UITheme.label("Level %d" % d.unlock_level, 14, UITheme.DIM, 600))
		return row
	var count := UITheme.label("", 18, UITheme.TEXT, 700)
	var price := UITheme.label("", 15, UITheme.TEXT, 700)
	price.custom_minimum_size.x = 26
	head.add_child(count)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size.y = 4
	bar.add_theme_stylebox_override("background", UITheme.box(Color("48494e"), Color.TRANSPARENT, 0, 2))
	bar.add_theme_stylebox_override("fill", UITheme.box(UITheme.CREAM.darkened(0.15), Color.TRANSPARENT, 0, 2))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(bar)
	var plus := UITheme.button("+", func(): pass, "Recruit one. Hold to keep buying.", 46)
	plus.button_down.connect(func():
		if EconomyManager.recruit(id):
			AudioManager.play("coin", -8)
			_holding = id
			_hold_time = 0.0)
	plus.button_up.connect(func(): _holding = "")
	row.add_child(Glyph.new("coin", 15, UITheme.GOLD))
	row.add_child(price)
	row.add_child(plus)
	_rows[id] = {"count": count, "bar": bar, "price": price, "button": plus}
	return row


# --- Levels -----------------------------------------------------------------

func _build_levels() -> void:
	var regions := GameManager.levels.size() / 10
	var won := 0
	var hammers := 0
	var laurels := 0
	for i in 10:
		var have := int(SaveManager.data.medals.get(str(_region * 10 + i + 1), 0))
		won += 1 if SaveManager.data.campaign_level > _region * 10 + i else 0
		hammers += 1 if have & 2 else 0
		laurels += 1 if have & 4 else 0
	var prev := UITheme.button("<", _turn.bind(-1), "Previous region", 44)
	var next := UITheme.button(">", _turn.bind(1), "Next region", 44)
	prev.disabled = _region == 0
	next.disabled = _region >= regions - 1
	var left := UITheme.column([
		UITheme.label("REGION %d OF %d" % [_region + 1, regions], 15, UITheme.DIM, 700),
		UITheme.label(GameManager.REGIONS[_region].to_upper(), 40, UITheme.TEXT, 800),
		UITheme.row([UITheme.label("%d / 10" % won, 22, UITheme.TEXT, 700), Glyph.new("hammer", 22, UITheme.CREAM), UITheme.label(str(hammers), 22, UITheme.TEXT, 700),
			Glyph.new("laurel", 22, UITheme.GOLD), UITheme.label(str(laurels), 22, UITheme.TEXT, 700)], 10),
		UITheme.row([prev, next], 8)], 10)
	left.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	left.grow_vertical = Control.GROW_DIRECTION_BOTH
	left.offset_left = 70
	_page.add_child(left)
	_map = LevelMap.new()
	_map.chosen = _level
	_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map.offset_left = 330
	_map.offset_right = -510
	_map.offset_top = 90
	_map.offset_bottom = -110
	_map.picked.connect(func(n: int):
		_level = n
		open_details()
		_map.choose(n))
	_page.add_child(_map)
	_map.show_region(_region)
	_details = Control.new()
	_details.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_details.offset_left = -490
	_page.add_child(_details)
	open_details()
	_bottom([_tab("Upgrades", "upgrades"), _tab("Recruit", "upgrades")])


var _details: Control

func open_details() -> void:
	UITheme.clear(_details)
	var lv := GameManager.levels[_level - 1]
	var open := GameManager.is_level_open(_level)
	var beaten: bool = SaveManager.data.campaign_level >= _level
	var have := int(SaveManager.data.medals.get(str(_level), 0))
	var diff_col: Color = {"easy": UITheme.GOOD, "normal": UITheme.GOLD, "hard": UITheme.DANGER}[lv.difficulty]
	var medals := UITheme.row([], 26)
	for m in GameManager.MEDALS:
		var pay := int(lv.reward) if m[0] == 1 else int(round(lv.reward * 0.2))
		if m[0] == 1 and beaten:
			pay = int(lv.reward * 0.4)
		var got := have & int(m[0]) != 0
		var icon := Glyph.new(m[1], 34, UITheme.GOLD if got else Color("6b6c70"))
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var cell := UITheme.column([icon, UITheme.row([Glyph.new("coin", 14, UITheme.GOLD if not got or m[0] == 1 else UITheme.DIM), UITheme.label(str(pay) if not got or m[0] == 1 else "Earned", 16, UITheme.TEXT, 700)], 4)], 4)
		cell.tooltip_text = m[2]
		cell.mouse_filter = Control.MOUSE_FILTER_PASS
		medals.add_child(cell)
	var foes := GridContainer.new()
	foes.columns = 4
	foes.add_theme_constant_override("h_separation", 22)
	foes.add_theme_constant_override("v_separation", 3)
	var army := EnemyController.level_army(lv, SaveManager.data.reserves)
	var sum := 0
	for id in UnitFactory.ids():
		if army.get(id, 0) > 0:
			sum += army[id]
			var cell := UITheme.row([UITheme.label(str(army[id]), 27, UITheme.TEXT, 700), ShapeIcon.new(id, 27, UnitRenderer.TEAM_COLORS[1])], 6)
			cell.tooltip_text = UnitFactory.get_data(id).display_name
			cell.mouse_filter = Control.MOUSE_FILTER_PASS
			foes.add_child(cell)
	var kinds := {}
	for f in lv.get("terrain", []):
		kinds[Terrain.LABELS[f.type]] = true
	var picture := MapPreview.new(344)
	picture.show_map(lv.theme, lv.get("terrain", []), lv.obstacles)
	var brief := UITheme.label(lv.briefing, 17, UITheme.DIM, 500)
	brief.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	brief.custom_minimum_size.x = 400
	var line := func() -> ColorRect:
		var r := ColorRect.new()
		r.color = UITheme.LINE
		r.custom_minimum_size.y = 2
		return r
	var known := "%d enemies%s" % [sum, "  +  ambush" if not lv.get("ambush", []).is_empty() else ""]
	if lv.get("veteran", 0.0) > 0.0:
		known += "     Veterans: +%d%% health and damage" % int(round(lv.veteran * 100))
	var col := UITheme.column([
		UITheme.label("LEVEL %d" % _level, 62, UITheme.TEXT if open else UITheme.DIM, 800),
		UITheme.row([UITheme.label(lv.name, 22, UITheme.TEXT, 700), UITheme.label(lv.difficulty.capitalize(), 17, diff_col, 700)], 12),
		line.call(), medals, line.call(), foes, UITheme.label(known, 16, UITheme.DIM, 700), picture,
		UITheme.label(", ".join(kinds.keys()) if not kinds.is_empty() else "Open ground", 16, UITheme.TEXT, 600), brief, _fight_button()], 9)
	col.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	col.grow_vertical = Control.GROW_DIRECTION_BOTH
	_details.add_child(col)
	_details.modulate.a = 0.0
	create_tween().tween_property(_details, "modulate:a", 1.0, 0.2)


func _turn(by: int) -> void:
	_region += by
	_level = clampi(SaveManager.data.campaign_level + 1, _region * 10 + 1, _region * 10 + 10)
	open_page("levels")


func _tab(text: String, page: String) -> Button:
	var b := UITheme.button(text, open_page.bind(page), "", 150)
	b.custom_minimum_size.y = 52
	b.add_theme_font_size_override("font_size", 20)
	return b


func _fight_button() -> Button:
	var open := GameManager.is_level_open(_level)
	var text := "Deploy" if _map else "Deploy to level %d" % _level
	_fight = UITheme.button(text if open else "Win level %d first" % (_level - 1), GameManager.play_level.bind(_level), "", 230)
	_fight.custom_minimum_size.y = 52
	_fight.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_fight.disabled = not open
	return UITheme.primary(_fight, 22)
