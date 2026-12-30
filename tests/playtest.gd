extends Node
## Plays the real game in a real window with synthetic mouse and keyboard
## input, checks what happens, and saves screenshots.
##   tools/godot.sh 100 res://tests/playtest.tscn -- <screenshot dir> [part]
## Parts: campaign, result, sandbox, levels, levels2, screens, stress. Each uses its own
## save file, so all but stress (which measures frame rates) can run together:
##   tools/playtest.sh <screenshot dir>

var shots := ""
var part := "campaign"
var failed := 0
var checks := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	shots = args[0] if args.size() > 0 else OS.get_user_data_dir()
	part = args[1] if args.size() > 1 else "campaign"
	SaveManager.save_path = "user://playtest_%s.json" % part
	SaveManager.data = SaveManager.defaults()
	SaveManager.data.settings.master = 0.0
	SaveManager.data.settings.resolution = "1280x800"
	EventManager.settings_changed.emit()
	GameManager.apply_display_settings()
	# Stay alive when the game changes scenes.
	get_tree().current_scene = null
	get_tree().create_timer(70.0, true, false, true).timeout.connect(func():
		print("STALLED: gave up after 70 s")
		get_tree().quit(2))
	await wait(0.2)
	GameManager.go("menu")
	await wait(1.0)
	await call("play_" + part)
	print("%s: %d checks, %d failed" % [part, checks, failed])
	for ext in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveManager.save_path + ext))
	SaveManager._dirty = false
	get_tree().quit(1 if failed else 0)


# --- Tools ------------------------------------------------------------------

func wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func check(ok: bool, what: String) -> void:
	checks += 1
	failed += 0 if ok else 1
	print("  %s %s" % ["ok  " if ok else "FAIL", what])


## Waits for a fresh picture. macOS stops drawing a covered window; then draw here.
func drawn() -> void:
	var before := Engine.get_frames_drawn()
	while Engine.get_frames_drawn() == before:
		await get_tree().process_frame
		if not DisplayServer.window_can_draw():
			RenderingServer.force_draw(false)
			return


func shot(name_: String) -> void:
	await drawn()
	var img := get_viewport().get_texture().get_image()
	img.resize(1280, int(1280.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_LANCZOS)
	img.save_png("%s/%s.png" % [shots, name_])


## Looks at the actual pixels: is the team colour there?
func check_visible(u: Unit, what: String) -> void:
	await drawn()
	var img := get_viewport().get_texture().get_image()
	var p := world(u.pos + Vector2(-3, 0).rotated(u.facing)) / get_viewport().get_visible_rect().size * Vector2(img.get_size())
	var c := img.get_pixelv(Vector2i(p))
	check(c.b > c.r + 0.2 if u.team == 0 else c.r > c.b + 0.2, "%s is visible on screen (%s)" % [what, c.to_html(false)])


func field() -> Battlefield:
	var f := get_tree().current_scene as Battlefield
	if f == null:
		print("STOPPED: not on the battlefield")
		get_tree().quit(2)
	return f


func to_window(p: Vector2) -> Vector2:
	return get_tree().root.get_final_transform() * p


func world(p: Vector2) -> Vector2:
	return field().get_viewport().get_canvas_transform() * p


func mouse(p: Vector2, pressed: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	e.position = to_window(p)
	e.global_position = e.position
	Input.parse_input_event(e)
	await get_tree().process_frame
	await get_tree().process_frame


func move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = to_window(p)
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(e)
	await get_tree().process_frame


func click(p: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	await move(p)
	await mouse(p, true, button)
	await mouse(p, false, button)


## Drags through world positions, like a player drawing on the field.
func drag(points: Array, photo := "") -> void:
	await move(world(points[0]))
	await mouse(world(points[0]), true)
	for i in points.size() - 1:
		for k in range(1, 9):
			await move(world(points[i].lerp(points[i + 1], k / 8.0)))
	if photo != "":
		await wait(0.1)
		await shot(photo)
	await mouse(world(points[-1]), false)


func key(k: Key, meta := false) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = pressed
		e.meta_pressed = meta
		Input.parse_input_event(e)
		await get_tree().process_frame


func press(text: String) -> void:
	while GameManager._fader.visible:      # clicks do not count while the screen fades
		await get_tree().process_frame
	var b := find_button(get_tree().current_scene, text)
	check(b != null, "button \"%s\" is on screen" % text)
	if b:
		await click(b.get_global_rect().get_center())


func find_button(n: Node, text: String) -> Button:
	# Later siblings are drawn on top, so look at them first.
	var kids := n.get_children()
	kids.reverse()
	for c in kids:
		var b := find_button(c, text)
		if b:
			return b
	if n is Button and n.is_visible_in_tree() and not n.disabled and n.text == text:
		return n
	return null


func finish_battle(limit := 60.0) -> void:
	var began := Time.get_ticks_msec()
	while field().hud._result == null and Time.get_ticks_msec() - began < limit * 1000:
		await wait(0.2)
	check(field().hud._result != null, "the battle ends and shows a result")


# --- Parts ------------------------------------------------------------------

func play_campaign() -> void:
	await shot("1_menu")
	await press("Play Campaign")
	await wait(1.0)
	await shot("2_campaign")
	await press("Deploy")
	await wait(1.0)
	check(field() != null and field().sim.alive[1] > 0, "level 1 opens with an enemy army")
	await key(KEY_1)
	await drag([Vector2(850, 540), Vector2(850, 740)], "3_line_preview")
	check(field().sim.alive[0] > 8, "dragging a line deploys infantry (%d)" % field().sim.alive[0])
	var before := field().sim.alive[0]
	var gold := EconomyManager.gold
	await key(KEY_Z, true)
	check(field().sim.alive[0] == 0, "Cmd+Z undoes the line")
	await drag([Vector2(850, 540), Vector2(850, 740)])
	check(field().sim.alive[0] == before and EconomyManager.gold == gold, "drawing it again costs the same (%d then %d soldiers, %d then %d gold)" % [before, field().sim.alive[0], gold, EconomyManager.gold])
	await key(KEY_2)
	check(field().placement.unit_id == "infantry", "squares are locked until level 1 is beaten")
	await key(KEY_B)
	await drag([Vector2(700, 600), Vector2(700, 640)])
	check(field().sim.alive[0] > before, "the brush paints more infantry")
	await key(KEY_X)
	await drag([Vector2(300, 200), Vector2(900, 460)])
	check(EconomyManager.gold < 10 and field().sim.alive[0] <= EconomyManager.troop_cap("infantry"), "placing stops when the gold runs out (%d gold left)" % EconomyManager.gold)
	SaveManager.data.gold = 900
	await drag([Vector2(300, 900), Vector2(600, 1200)])
	check(field().sim.alive[0] == 30 and EconomyManager.gold > 800, "with gold to spare it stops at the troop cap (%d)" % field().sim.alive[0])
	await shot("3_cap_reached")
	await key(KEY_Z, true)
	await check_visible(field().sim.units.filter(func(u): return u.team == 0)[0], "a deployed soldier")
	await check_visible(field().sim.units.filter(func(u): return u.team == 1)[0], "an enemy soldier")
	await shot("4_deployed")
	check(AudioManager.current_track() == "deploy", "calm music while deploying")
	await press("FIGHT")
	check(field().phase == Battlefield.Phase.BATTLE, "the battle starts")
	check(AudioManager.current_track() == "battle", "the music changes to battle")
	await wait(0.5)
	await shot("5_banner")
	await wait(1.0)
	await key(KEY_SPACE)
	var t := field().sim.time
	await wait(0.4)
	check(field().paused and field().sim.time == t, "Space pauses")
	await key(KEY_SPACE)
	await press("3x")
	await wait(4.0)
	await shot("6_battle")
	await press("Restart")
	await wait(0.3)
	check(field().phase == Battlefield.Phase.DEPLOY and field().sim.alive[0] > 8, "restart returns to deployment with the army intact")
	check(AudioManager.current_track() == "deploy", "and to the calm music")


func play_result() -> void:
	await press("Play Campaign")
	await wait(0.8)
	await press("Deploy")
	await wait(1.0)
	await key(KEY_1)
	await drag([Vector2(960, 560), Vector2(960, 860)])
	await key(KEY_ENTER)
	await press("3x")
	await finish_battle(35.0)
	check(AudioManager.current_track() == "victory", "victory has its own music")
	await wait(2.6)
	await shot("r1_victory")
	check(SaveManager.data.campaign_level == 1, "winning level 1 is recorded")
	check(int(SaveManager.data.medals["1"]) & 1 == 1, "and earns the crown")
	var army: Dictionary = SaveManager.data.reserves.duplicate()
	var g := EconomyManager.gold
	SaveManager.load_game()
	check(SaveManager.data.campaign_level == 1 and EconomyManager.gold == g and SaveManager.data.reserves == army, "progress survives reloading the save")
	await press("Upgrades")
	await wait(1.2)
	var tree: UpgradeTree = get_tree().current_scene._tree
	await click(tree._tiles["army_cap"].get_global_rect().get_center())
	await wait(0.5)
	check(UpgradeManager.level("army_cap") == 1 and EconomyManager.troop_cap("spearman") == 21, "an upgrade can be bought in the tree")
	await shot("r2_upgrades")
	# Lose on purpose.
	await press("Deploy to level 2")
	await wait(1.0)
	await key(KEY_1)
	await key(KEY_T)
	await click(world(Vector2(1000, 800)))
	check(field().sim.alive[0] == 1, "a click places a single soldier")
	await key(KEY_ENTER)
	await press("3x")
	await finish_battle(25.0)
	check(field().sim.winner == 1 and SaveManager.data.campaign_level == 1, "one soldier loses and nothing unlocks")
	check(AudioManager.current_track() == "defeat", "defeat has its own music")
	await wait(2.0)
	await shot("r3_defeat")


## A picture of the interesting battlefields with an army marching.
func play_levels() -> void:
	await _tour([4, 8, 13])


func play_levels2() -> void:
	await _tour([30, 37, 50])


func _tour(list: Array) -> void:
	SaveManager.data.campaign_level = 50
	SaveManager.data.reserves = {}
	for id in UnitFactory.ids():
		SaveManager.data.reserves[id] = 10
	SaveManager.data.upgrades = {"army_cap": 8}
	for n in list:
		GameManager.play_level(n)
		await wait(1.0)
		var f := field()
		check(int(GameManager.level.number) == n and f.sim.alive[1] > 0, "level %d opens" % n)
		var mine := {}
		for id in UnitFactory.ids():
			mine[id] = 6 if id != "titan" else 2
		EnemyController.deploy(f.sim, 0, mine, "normal", "march")
		f.sim.grid.rebuild(f.sim.units)
		await wait(0.4)
		await shot("l%02d_deploy" % n)
		f.start_battle()
		f.set_speed(3.0)
		await wait(5.0)
		await shot("l%02d_battle" % n)


func play_sandbox() -> void:
	await press("Sandbox")
	await wait(1.4)
	var f := field()
	await key(KEY_4)
	await key(KEY_O)
	await drag([Vector2(560, 380), Vector2(560, 480)])
	check(f.sim.count_by_type(0).get("archer", 0) > 10, "a circle of archers")
	await key(KEY_6)
	await key(KEY_P)
	await drag([Vector2(800, 300), Vector2(900, 500), Vector2(840, 700), Vector2(900, 900)], "s1_freehand")
	check(f.sim.count_by_type(0).get("knight", 0) > 10, "a freehand line of knights")
	await key(KEY_Q)
	var knight: Unit = f.sim.units.filter(func(u): return u.data.id == "knight")[0]
	await click(world(knight.pos))
	check(f.formations.selected.size() == f.sim.count_by_type(0).knight, "clicking a soldier selects the formation")
	await key(KEY_H)
	check(knight.formation.order == Formation.Order.HOLD, "H gives the HOLD order")
	var x := knight.pos.x
	var from := knight.pos
	await wait(0.6)            # not a double-click
	await drag([from, from + Vector2(-90, 20)])
	check(absf(knight.pos.x - (x - 90)) < 3.0, "dragging moves the formation")
	await press("Save")
	check(SaveManager.data.formations.size() == 1, "the formation is saved")
	await shot("s2_selected")
	var n := f.sim.alive[0]
	await key(KEY_C, true)
	await click(world(Vector2(620, 640)))
	check(f.sim.alive[0] > n, "copy and place adds a second formation")
	await key(KEY_E)
	n = f.sim.alive[0]
	await drag([Vector2(560, 280), Vector2(660, 380)])
	check(f.sim.alive[0] < n, "the eraser removes soldiers")
	await key(KEY_TAB)
	check(f.placement.team == 1, "Tab switches to the red side")
	await key(KEY_3)
	await key(KEY_X)
	await drag([Vector2(1500, 500), Vector2(1700, 800)])
	check(f.sim.count_by_type(1).get("cavalry", 0) > 10, "red cavalry placed by hand")
	await press("300")
	check(f.sim.alive[0] + f.sim.alive[1] == 300, "stress fill makes 300 soldiers")
	await key(KEY_ENTER)
	await press("3x")
	var z := f.camera.zoom.x
	await mouse(Vector2(700, 400), true, MOUSE_BUTTON_WHEEL_UP)
	await mouse(Vector2(700, 400), true, MOUSE_BUTTON_WHEEL_UP)
	await wait(0.5)
	check(f.camera.zoom.x > z, "the wheel zooms in")
	await key(KEY_F)
	await wait(3.0)
	await shot("s3_battle300")


func play_screens() -> void:
	await press("Settings")
	await wait(0.2)
	await shot("u1_settings")
	await press("Done")
	await press("Battle Simulator")
	await wait(0.5)
	await shot("u2_simulator")
	await press("Back")
	await wait(0.6)
	SaveManager.data.campaign_level = 14
	SaveManager.data.gold = 2000
	for i in 14:
		SaveManager.data.medals[str(i + 1)] = 1 + (i * 3) % 7
	GameManager.campaign_view = "levels"
	GameManager.go("campaign")
	await wait(1.2)
	await shot("u3_levels")
	await press("Upgrades")
	await wait(1.2)
	await shot("u4_upgrades")
	# Window sizes and fullscreen.
	SaveManager.data.settings.resolution = "1024x640"
	GameManager.apply_display_settings()
	GameManager.go("campaign")
	await wait(0.8)
	await shot("u5_small")
	SaveManager.data.settings.fullscreen = true
	GameManager.apply_display_settings()
	await wait(2.0)
	check(DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN, "fullscreen turns on")
	await shot("u6_fullscreen")
	SaveManager.data.settings.fullscreen = false
	GameManager.apply_display_settings()
	await wait(2.0)
	check(DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED, "and off again")


func play_stress() -> void:
	await press("Battle Simulator")
	await wait(0.8)
	for n in [100, 300, 500]:
		await press(str(n))
		await wait(1.5)
		var f := field()
		f.set_speed(1.0)
		# Vsync caps the rate, so also report how long the frame's work takes.
		var frames := 0
		var worst := 0.0
		var steady := Time.get_ticks_usec()
		var last := steady
		var seconds := 6.0
		await wait(6.0)      # until the lines meet
		steady = Time.get_ticks_usec()
		last = steady
		while Time.get_ticks_usec() - steady < seconds * 1e6:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			worst = maxf(worst, (now - last) / 1000.0)
			last = now
			frames += 1
		print("  %d units: %.1f fps average, slowest frame %.1f ms, %d draw calls, window %s, %s" % [n, frames / seconds, worst, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), DisplayServer.window_get_size(), RenderingServer.get_video_adapter_name()])
		await shot("t_stress%d" % n)
		await key(KEY_ESCAPE)
		await press("Leave battle")
		await wait(0.9)
