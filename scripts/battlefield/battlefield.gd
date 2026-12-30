class_name Battlefield
extends Node2D
## Runs one battle from deployment to result, for every game mode.
## It owns the pieces and passes data between them; the rules live elsewhere.

enum Phase { DEPLOY, BATTLE, OVER }
const MAX_STEPS := 7            # simulation ticks per frame before slowing down
const SPEEDS: Array[float] = [0.5, 1.0, 2.0, 3.0]
const FAST_WIN := 75.0          # seconds, for the hammer medal
const HEROIC_SHARE := 0.6       # survivors, for the laurel medal

var phase := Phase.DEPLOY
var paused := false
var speed := 1.0
var sim: BattleSim
var ledger := ArmyLedger.new()
var formations := FormationManager.new()
var difficulty := "normal"

var ground: Ground
var renderer: UnitRenderer
var effects: EffectsLayer
var placement: PlacementSystem
var camera: CameraController
var hud: HUD

var _acc := 0.0
var _before_battle: Array = []
var _ui_timer := 0.0
var _end_timer := 0.0
var _fielded := 1               # soldiers the player started the battle with
var sim_ms := 0.0               # smoothed cost of one frame's simulation


func _ready() -> void:
	var mode := GameManager.mode
	sim = BattleSim.new(randi())
	sim.record_events = true
	var theme := "meadow"
	if mode == GameManager.Mode.CAMPAIGN:
		theme = GameManager.level.theme
		sim.set_ground(GameManager.level.get("terrain", []), GameManager.level.obstacles)
	elif mode == GameManager.Mode.SIMULATOR:
		theme = GameManager.simulator_setup.get("theme", "meadow")
		sim.set_ground(Terrain.PRESETS[GameManager.simulator_setup.get("map", "Open field")], [])
	else:
		theme = {"Jungle": "jungle", "Swamp": "jungle", "Mountain pass": "highland"}.get(GameManager.sandbox_map, "meadow")
		sim.set_ground(Terrain.PRESETS[GameManager.sandbox_map], [])
	ledger.sim = sim
	formations.sim = sim

	ground = Ground.new()
	add_child(ground)
	ground.setup(theme, sim.obstacles, sim.terrain)
	renderer = UnitRenderer.new()
	renderer.fog = mode == GameManager.Mode.CAMPAIGN
	var canopy := Canopy.new()
	placement = PlacementSystem.new()
	placement.sim = sim
	placement.ledger = ledger
	placement.formations = formations
	add_child(renderer)
	add_child(canopy)
	canopy.setup(theme, sim.terrain)
	effects = EffectsLayer.new()
	add_child(effects)
	add_child(placement)
	camera = CameraController.new()
	add_child(camera)
	camera.effects = effects
	camera.intro(BattleSim.SIZE / 2)

	var half := int(SaveManager.data.settings.max_units) / 2
	ledger.caps = [half, half]
	match mode:
		GameManager.Mode.CAMPAIGN:
			ledger.campaign = true
			sim.mods[0] = UpgradeManager.modifiers()
			EnemyController.deploy_level(sim, GameManager.level, SaveManager.data.reserves)
		GameManager.Mode.SANDBOX:
			placement.editable_teams = [0, 1]
		GameManager.Mode.SIMULATOR:
			placement.editable_teams = [0, 1]
			var s := GameManager.simulator_setup
			for t in 2:
				ledger.caps[t] = maxi(half, 400)
				EnemyController.deploy(sim, t, s.armies[t], s.get("difficulty", "normal"), s.stances[t])
	sim.grid.rebuild(sim.units)

	hud = HUD.new()
	add_child(hud)
	hud.setup(self)
	placement.set_tool(PlacementSystem.Tool.LINE)
	placement.set_unit("infantry")
	if mode == GameManager.Mode.SIMULATOR:
		start_battle()
	else:
		AudioManager.music("deploy")


func _exit_tree() -> void:
	sim.dispose()


func _process(delta: float) -> void:
	if phase != Phase.DEPLOY and not paused:
		var t := Time.get_ticks_usec()
		var pace := speed
		if phase == Phase.OVER and _end_timer > 0.0:
			pace = 0.35               # the last blow, in slow motion
		_acc += delta * pace
		var steps := 0
		while _acc >= BattleSim.TICK and steps < MAX_STEPS:
			sim.step()
			_acc -= BattleSim.TICK
			steps += 1
		if steps == MAX_STEPS:
			_acc = 0.0            # too slow to keep up: slow the battle, not the frame rate
		sim_ms = lerpf(sim_ms, (Time.get_ticks_usec() - t) / 1000.0, 0.05)
		effects.consume(sim.events)
		effects.advance(delta * pace)
		formations.prune()
		placement.queue_redraw()
	else:
		for u in sim.units:
			u.age = minf(u.age + delta * 4.5, 1.0)
	sim.events.clear()
	renderer.draw_sim(sim, _acc / BattleSim.TICK if phase != Phase.DEPLOY else 1.0)

	_ui_timer -= delta
	if _ui_timer <= 0.0:
		_ui_timer = 0.2           # labels do not need 60 updates a second
		hud.refresh()

	if phase == Phase.BATTLE and sim.winner != -1:
		phase = Phase.OVER
		_end_timer = 1.7
		AudioManager.music("", 1.4)
		EventManager.battle_decided.emit(sim.winner)
		if sim.winner < 2:
			var spots: Array[Vector2] = []
			for u in sim.units:
				if u.hp > 0.0 and spots.size() < 40:
					spots.append(u.pos)
			effects.celebrate(spots, sim.winner)
	elif phase == Phase.OVER and _end_timer > 0.0:
		_end_timer -= delta
		if _end_timer <= 0.0:
			_finish()


# --- Battle flow ------------------------------------------------------------

func start_battle() -> void:
	if phase != Phase.DEPLOY:
		return
	if sim.alive[0] == 0 or sim.alive[1] == 0:
		EventManager.notice.emit("Deploy some soldiers first" if sim.alive[0] == 0 else "The enemy side is empty")
		AudioManager.play("deny")
		return
	_before_battle = sim.snapshot()
	_fielded = sim.alive[0]
	if ledger.campaign:
		var mine := sim.snapshot(0)
		for g in mine:
			g.erase("waypoints")
		SaveManager.data.last_deployment = mine
		SaveManager.save_game()
	placement.cancel()
	placement.deploying = false
	formations.clear()
	phase = Phase.BATTLE
	paused = false
	_acc = 0.0
	sim.start()
	AudioManager.play("war_start", -2, 0.0)
	AudioManager.music("battle", 0.9, 1.1)
	effects.shake = 0.8
	EventManager.battle_started.emit()


## Back to deployment with everyone where they stood before the battle.
func restart_battle() -> void:
	if phase == Phase.DEPLOY:
		return
	# Once a campaign result has counted, only survivors can be fielded again.
	var counted := phase == Phase.OVER and _end_timer <= 0.0 and ledger.campaign
	_reset_sim()
	if not counted:
		sim.restore(_before_battle)
	else:
		EnemyController.deploy_level(sim, GameManager.level, SaveManager.data.reserves)
		_restore_owned(SaveManager.data.last_deployment)
	sim.grid.rebuild(sim.units)
	phase = Phase.DEPLOY
	placement.deploying = true
	placement.forget_undo()
	placement.queue_redraw()
	hud.hide_result()
	AudioManager.music("deploy")
	EventManager.battle_reset.emit()
	EventManager.army_changed.emit()


func _reset_sim() -> void:
	var fresh := BattleSim.new(randi())
	fresh.record_events = true
	fresh.obstacles = sim.obstacles
	fresh.terrain = sim.terrain
	fresh.mods = sim.mods
	formations.clear()
	effects.clear()
	sim.dispose()
	sim = fresh
	ledger.sim = sim
	formations.sim = sim
	placement.sim = sim
	placement._stroke = null
	paused = false
	_acc = 0.0


## Places a saved army, leaving out soldiers the player no longer has.
func _restore_owned(snap: Array) -> int:
	var placed := 0
	for g in snap:
		var f: Formation = null
		for e in g.units:
			var p := Vector2(e[1], e[2])
			if ledger.in_reserve(e[0]) > 0 and ledger.room(0, e[0]) > 0 and sim.is_free(p, 8.0):
				if f == null:
					f = sim.new_formation(0, int(g.order))
				sim.add_unit(e[0], 0, p, f)
				placed += 1
		if f:
			f.capture_slots()
	return placed


func redeploy_last() -> void:
	if phase != Phase.DEPLOY or not ledger.campaign:
		return
	placement.remember()
	formations.clear()
	sim.clear(0)
	if _restore_owned(SaveManager.data.last_deployment) == 0:
		EventManager.notice.emit("No earlier deployment to repeat")
	placement._after_change()


func toggle_pause() -> void:
	if phase == Phase.BATTLE:
		paused = not paused
		hud.refresh()


func set_speed(s: float) -> void:
	speed = s
	hud.refresh()


func _finish() -> void:
	var victory := sim.winner == 0
	var result := {"victory": victory, "draw": sim.winner == 2, "time": sim.time, "kills": sim.kills.duplicate(), "alive": sim.alive.duplicate()}
	var kept := 0
	for u in sim.units:
		kept += 1 if u.team == 0 and u.hp > 0.0 and not u.spawned else 0
	result.survivors = float(kept) / maxi(_fielded, 1)
	var medals := (2 if sim.time < FAST_WIN else 0) | (4 if result.survivors >= HEROIC_SHARE else 0)
	AudioManager.play("victory" if victory else "defeat", -3, 0.0)
	AudioManager.music("victory" if victory else "defeat", 1.2, 1.4)
	var st: Dictionary = SaveManager.data.stats
	st.battles += 1
	st.wins += 1 if victory else 0
	st.kills += sim.kills[0]
	if ledger.campaign:
		var fallen := {}
		for u in sim.units:
			if u.team == 0 and u.hp <= 0.0 and not u.spawned:
				fallen[u.data.id] = fallen.get(u.data.id, 0) + 1
		result.reward = GameManager.finish_campaign_battle(victory, sim.kill_value[0], fallen, medals)
	else:
		SaveManager.mark_dirty()
	EventManager.battle_ended.emit(result)


# --- Player commands --------------------------------------------------------

func give_order(o: int) -> void:
	if phase == Phase.OVER or formations.selected.is_empty():
		return
	formations.order(o)
	placement.queue_redraw()


func copy_selection() -> void:
	if formations.copy():
		placement.stamp(formations.clipboard)
		EventManager.notice.emit("Click to place the copy, right-click when done")


func save_selection() -> void:
	var name_ := formations.save_selection()
	EventManager.notice.emit("Saved \"%s\"" % name_ if name_ != "" else "Nothing to save, or all %d slots are used" % SaveManager.MAX_FORMATIONS)


func fill_side(team: int, count: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	placement.remember()
	formations.clear()
	sim.clear(team)
	EnemyController.deploy(sim, team, EnemyStrategy.compose_count(mini(count, ledger.caps[team]), difficulty, rng), difficulty, "march")
	placement._after_change()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	var key: int = event.physical_keycode if event.physical_keycode else event.keycode
	var handled := true
	if event.meta_pressed or event.ctrl_pressed:
		match key:
			KEY_Z: placement.undo()
			KEY_C: if phase == Phase.DEPLOY: copy_selection()
			KEY_V: if phase == Phase.DEPLOY: placement.stamp(formations.clipboard)
			KEY_S: if phase == Phase.DEPLOY: save_selection()
			KEY_A: formations.select(sim.units.filter(func(u): return u.team == placement.team))
			_: handled = false
	else:
		match key:
			KEY_SPACE: toggle_pause()
			KEY_F: camera.focus_on(sim.units.filter(func(u): return u.team == 0 and u.hp > 0.0))
			KEY_H: give_order(Formation.Order.HOLD)
			KEY_M: give_order(Formation.Order.MARCH)
			KEY_C: give_order(Formation.Order.CHARGE)
			KEY_R: give_order(Formation.Order.RETREAT)
			KEY_G: give_order(Formation.Order.FOLLOW)
			KEY_ENTER: start_battle()
			KEY_ESCAPE:
				if not formations.selected.is_empty() or placement._dragging:
					placement.cancel()
					formations.clear()
				else:
					hud.toggle_menu()
			KEY_DELETE, KEY_BACKSPACE: placement.delete_selected()
			_: handled = phase == Phase.DEPLOY and _deploy_key(key)
	if handled:
		get_viewport().set_input_as_handled()


func _deploy_key(key: int) -> bool:
	const TOOLS := {KEY_Q: 0, KEY_T: 1, KEY_B: 2, KEY_L: 3, KEY_X: 4, KEY_O: 5, KEY_P: 6, KEY_E: 7}
	if TOOLS.has(key):
		placement.set_tool(TOOLS[key])
	elif key >= KEY_1 and key < KEY_1 + mini(9, UnitFactory.ids().size()):
		hud.pick_unit(UnitFactory.ids()[key - KEY_1])
	elif key == KEY_BRACKETLEFT:
		hud.set_ranks(placement.ranks - 1)
	elif key == KEY_BRACKETRIGHT:
		hud.set_ranks(placement.ranks + 1)
	elif key == KEY_TAB and placement.editable_teams.size() > 1:
		hud.set_team(1 - placement.team)
	else:
		return false
	return true
