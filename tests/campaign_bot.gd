extends Node
## A simple bot plays the whole campaign by the real rules (gold, losses,
## unlocks, troop caps) to check that it can be won and how hard it is.
##   tools/campaign.sh                    three regions at once, two seeds
##   tools/godot.sh 200 --headless res://tests/campaign_bot.tscn -- <seed> [from] [to]
## Starting later than level 1 grants what the earlier levels would have paid.
## The bot does not flank, hold or counter, so a thinking player does better.

func _ready() -> void:
	var s := int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 1
	SaveManager.save_path = "user://bot_%d_%d.json" % [s, Time.get_ticks_usec() + OS.get_process_id()]
	SaveManager.data = SaveManager.defaults()
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	var args := OS.get_cmdline_user_args()
	var from := int(args[1]) if args.size() > 1 else 1
	var to := int(args[2]) if args.size() > 2 else GameManager.levels.size()
	for i in from - 1:
		var lv := GameManager.levels[i]
		SaveManager.data.gold += int(0.85 * EconomyManager.compute_reward(int(lv.budget), true, lv, true).total)
	SaveManager.data.campaign_level = from - 1
	var line := "seed %d  tries from level %d:" % [s, from]
	var battles := 0
	while SaveManager.data.campaign_level < to and battles < 40:
		var number: int = SaveManager.data.campaign_level + 1
		var tries := 0
		var note := ""
		while SaveManager.data.campaign_level < number and tries < 6:
			tries += 1
			battles += 1
			# After two defeats in a row, earn gold on the previous level.
			var replay := tries % 3 == 0 and number > 1
			note += " " + _fight(number - 1 if replay else number, rng.randi(), rng)
		print("  seed %d level %d:%s" % [s, number, note])
		line += " %d" % tries
		if SaveManager.data.campaign_level < number:
			line += " STUCK"
			break
	print("%s | %d battles, %d gold, army %s, upgrades %s" % [line, battles, EconomyManager.gold, SaveManager.data.reserves, SaveManager.data.upgrades])
	for ext in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveManager.save_path + ext))
	SaveManager._dirty = false
	get_tree().quit()


func _shop(rng: RandomNumberGenerator) -> void:
	var ids := UnitFactory.ids().filter(func(i): return EconomyManager.is_unlocked(i))
	var ups := UpgradeManager.defs.keys()
	for k in 1500:
		# One purchase in eight is an upgrade; with every class full, all are.
		if rng.randf() < 0.12:
			UpgradeManager.buy(ups[rng.randi() % ups.size()])
		else:
			EconomyManager.recruit(ids[rng.randi() % ids.size()])


func _fight(number: int, s: int, rng: RandomNumberGenerator) -> String:
	_shop(rng)
	GameManager.level = GameManager.levels[number - 1]
	var sim := BattleSim.new(s)
	sim.mods[0] = UpgradeManager.modifiers()
	sim.set_ground(GameManager.level.get("terrain", []), GameManager.level.obstacles)
	EnemyController.deploy_level(sim, GameManager.level, SaveManager.data.reserves)
	var army := {}
	for id in UnitFactory.ids():
		var n := mini(EconomyManager.reserve(id), EconomyManager.troop_cap(id))
		if n > 0:
			army[id] = n
	EnemyController.deploy(sim, 0, army, "normal", "march")
	sim.start()
	while sim.winner == -1 and sim.time < 300.0:
		sim.step()
	var fallen := {}
	for u in sim.units:
		if u.team == 0 and u.hp <= 0.0 and not u.spawned:
			fallen[u.data.id] = fallen.get(u.data.id, 0) + 1
	GameManager.finish_campaign_battle(sim.winner == 0, sim.kill_value[0], fallen)
	var note := "%s %ds, %d of %d left, %d enemies left;" % ["WON" if sim.winner == 0 else "lost", sim.time, sim.alive[0], army.values().reduce(func(a, b): return a + b, 0), sim.alive[1]]
	if sim.time > 130.0:             # who is dragging it out?
		var who := [{}, {}]
		var where := [Vector2.ZERO, Vector2.ZERO]
		for u in sim.units:
			if u.hp > 0.0:
				who[u.team][u.data.id] = who[u.team].get(u.data.id, 0) + 1
				where[u.team] = u.pos
		note += " <long: %s at %s, %s at %s>" % [who[0], where[0].round(), who[1], where[1].round()]
	sim.dispose()
	return note
