extends Node
## Automated tests. Run:  tools/test.sh   (four processes at once), or one part:
##   tools/godot.sh 60 --headless res://tests/test_runner.tscn -- 1/4
## Uses its own save file, so your real progress is never touched.

var passed := 0
var failed := 0


func _ready() -> void:
	var part := OS.get_cmdline_user_args()[0].split("/") if OS.get_cmdline_user_args().size() > 0 else PackedStringArray(["1", "1"])
	SaveManager.save_path = "user://test_save_%s.json" % part[0]
	var n := 0
	for m in get_method_list():
		if m.name.begins_with("test_"):
			n += 1
			if n % int(part[1]) != int(part[0]) - 1:
				continue
			SaveManager.data = SaveManager.defaults()
			var before := failed
			call(m.name)
			print("%s %s" % ["ok  " if failed == before else "FAIL", m.name])
	for ext in ["", ".bak", ".corrupt", ".tmp"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveManager.save_path + ext))
	SaveManager._dirty = false
	print("\n%d checks passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed else 0)


func check(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		printerr("   FAILED: " + what)


func near(a: float, b: float, what: String) -> void:
	check(absf(a - b) < 0.01, "%s (got %s, want %s)" % [what, a, b])


func make(id: String, team := 0, pos := Vector2(500, 500)) -> Unit:
	return UnitFactory.create(id, team, pos)


func duel(a: Dictionary, b: Dictionary, s := 1, limit := 180.0, stance := "march") -> BattleSim:
	var sim := BattleSim.new(s)
	EnemyController.deploy(sim, 0, a, "normal", stance)
	EnemyController.deploy(sim, 1, b, "normal", stance)
	sim.start()
	while sim.winner == -1 and sim.time < limit:
		sim.step()
	return sim


func test_unit_creation() -> void:
	check(UnitFactory.ids().size() == 15, "fifteen classes load")
	var shapes := {}
	for id in UnitFactory.ids():
		var u := make(id)
		check(u != null and u.data.id == id, id + " is created")
		check(u.hp == u.max_hp and u.hp > 0, id + " starts at full health")
		check(u.speed > 0 and u.damage > 0 and u.data.cost > 0, id + " has valid stats")
		shapes[u.data.shape] = true
	check(shapes.size() == 15, "every class has its own shape")


func test_upgrade_modifiers_change_stats() -> void:
	var u := UnitFactory.create("infantry", 0, Vector2.ZERO, {"infantry_hp": 1.5, "cavalry_speed": 2.0})
	near(u.hp, 150, "health upgrade")
	near(u.speed, 62, "cavalry upgrade leaves infantry alone")


func test_damage_rules() -> void:
	var inf := make("infantry")
	var spear := make("spearman")
	var cav := make("cavalry", 1)
	near(CombatSystem.compute_damage(inf, make("infantry", 1)), inf.damage, "plain hit")
	near(CombatSystem.compute_damage(spear, cav), spear.damage * spear.data.bonus_vs.cavalry, "spears beat cavalry")
	near(CombatSystem.compute_damage(cav, inf, false, 1.0), cav.damage * (1 + cav.data.charge_bonus), "full charge")
	near(CombatSystem.compute_damage(cav, spear, false, 1.0), cav.damage, "braced spears cancel the charge")
	var guard := make("shield_guard", 1)      # faces left
	near(CombatSystem.compute_damage(inf, guard, false, 0.0, Vector2.LEFT), inf.damage * (1 - guard.data.block_melee), "shield blocks the front")
	near(CombatSystem.compute_damage(inf, guard, false, 0.0, Vector2.RIGHT), inf.damage, "shield does not cover the back")
	inf.damage_aura = 0.2
	near(CombatSystem.compute_damage(inf, make("infantry", 1)), inf.damage * 1.2, "commander aura")


func test_health_and_death() -> void:
	var sim := BattleSim.new()
	var f0 := sim.new_formation(0)
	var f1 := sim.new_formation(1)
	var a := sim.add_unit("infantry", 0, Vector2(500, 500), f0)
	var b := sim.add_unit("infantry", 1, Vector2(520, 500), f1)
	sim.start()
	sim.combat.apply_damage(b, 40, a)
	near(b.hp, 60, "damage reduces health")
	check(b.is_alive() and sim.alive[1] == 1, "still alive")
	sim.combat.apply_damage(b, 100, a)
	check(not b.is_alive() and b.hp == 0 and b.state == Unit.State.DEAD, "dies at zero health")
	sim.combat.apply_damage(b, 100, a)
	check(sim.alive[1] == 0 and sim.kills[0] == 1 and a.kills == 1, "a death counts once")
	sim.step()
	check(sim.winner == 0, "last army standing wins")


func test_target_selection() -> void:
	var sim := BattleSim.new()
	var f0 := sim.new_formation(0)
	var f1 := sim.new_formation(1)
	var a := sim.add_unit("infantry", 0, Vector2(500, 500), f0)
	var far := sim.add_unit("infantry", 1, Vector2(650, 500), f1)
	var close := sim.add_unit("infantry", 1, Vector2(560, 500), f1)
	sim.grid.rebuild(sim.units)
	check(sim.grid.find_target(a, 180, sim.units) == close, "picks the nearest enemy")
	check(sim.grid.find_target(a, 30, sim.units) == null, "ignores enemies out of reach")
	close.hp = 0
	sim.grid.rebuild(sim.units)
	check(sim.grid.find_target(a, 180, sim.units) == far, "skips the dead")
	var spear := sim.add_unit("spearman", 0, Vector2(500, 700), f0)
	sim.add_unit("infantry", 1, Vector2(560, 700), f1)
	var cav := sim.add_unit("cavalry", 1, Vector2(590, 700), f1)
	sim.grid.rebuild(sim.units)
	check(sim.grid.find_target(spear, 180, sim.units) == cav, "prefers the class it counters")


func test_grid_matches_brute_force() -> void:
	var sim := BattleSim.new()
	var f := [sim.new_formation(0), sim.new_formation(1)]
	for i in 300:
		sim.add_unit("infantry", i % 2, Vector2(sim.rng.randf() * 2400, sim.rng.randf() * 1400), f[i % 2])
	sim.grid.rebuild(sim.units)
	var ok := true
	for u in sim.units:
		var best := INF
		for e in sim.units:
			if e.team != u.team and e.pos.distance_to(u.pos) <= 200:
				best = minf(best, e.pos.distance_to(u.pos))
		var t := sim.grid.find_target(u, 200, sim.units)
		var got := t.pos.distance_to(u.pos) if t else INF
		if not is_equal_approx(got, best) and got != best:
			ok = false
	check(ok, "ring search finds the true nearest enemy for 300 units")


func test_projectiles_hit_and_are_recycled() -> void:
	var sim := duel({"archer": 6}, {"infantry": 3})
	check(sim.kills[0] > 0, "arrows kill")
	for i in 120:
		sim.combat.update_projectiles(BattleSim.TICK)
	check(sim.combat.count == 0, "every arrow returns to the pool")


func test_hold_does_not_chase() -> void:
	var sim := BattleSim.new()
	var hold := sim.new_formation(0, Formation.Order.HOLD)
	var u := sim.add_unit("infantry", 0, Vector2(500, 500), hold)
	var idle := sim.new_formation(1, Formation.Order.HOLD)
	sim.add_unit("infantry", 1, Vector2(700, 500), idle)
	sim.start()
	for i in 300:
		sim.step()
	check(u.pos.distance_to(Vector2(500, 500)) < 5, "a holding soldier ignores a distant enemy")


func test_march_retreat_follow() -> void:
	var sim := BattleSim.new()
	var f := sim.new_formation(0)
	var u := sim.add_unit("infantry", 0, Vector2(300, 700), f)
	sim.add_unit("infantry", 1, Vector2(2200, 700), sim.new_formation(1, Formation.Order.HOLD))
	sim.start()
	for i in 90:
		sim.step()
	check(u.pos.x > 420, "marching advances")
	f.set_order(Formation.Order.RETREAT, Vector2(200, 700))
	for i in 450:
		sim.step()
	check(u.pos.distance_to(Vector2(200, 700)) < 40, "retreat reaches its point")
	check(f.order == Formation.Order.HOLD, "and then holds")
	var cf := sim.new_formation(0)
	sim.add_unit("commander", 0, Vector2(260, 700), cf)
	cf.capture_slots()
	f.set_order(Formation.Order.FOLLOW)
	for i in 240:
		sim.step()
	check(u.pos.x > 420, "following keeps up with the commander")


func test_battles_always_finish() -> void:
	for s in 6:
		var mix := {"infantry": 10, "spearman": 6, "archer": 8, "cavalry": 5, "shield_guard": 3, "knight": 3, "commander": 1}
		var sim := duel(mix, mix, s, 300.0, ["march", "hold", "mixed"][s % 3])
		check(sim.winner != -1, "battle %d ends (%.0fs)" % [s, sim.time])
		var ok := true
		for u in sim.units:
			ok = ok and u.pos.is_finite() and Rect2(Vector2.ZERO, BattleSim.SIZE).has_point(u.pos)
		check(ok, "nobody leaves the battlefield")
		sim.dispose()


func test_same_seed_same_battle() -> void:
	var mix := {"infantry": 12, "archer": 6}
	var a := duel(mix, mix, 5)
	var b := duel(mix, mix, 5)
	check(a.time == b.time and a.alive == b.alive, "simulation is deterministic")


func test_obstacles_are_avoided() -> void:
	var sim := BattleSim.new()
	sim.obstacles.append({"pos": Vector2(900, 700), "radius": 80.0, "kind": "rock"})
	var f := sim.new_formation(0)
	for i in 5:
		sim.add_unit("infantry", 0, Vector2(700, 650 + i * 25), f)
	sim.add_unit("knight", 1, Vector2(1300, 700), sim.new_formation(1, Formation.Order.HOLD))
	sim.start()
	var inside := false
	for i in 420:
		sim.step()
		for u in sim.units:
			inside = inside or (u.hp > 0 and u.pos.distance_to(Vector2(900, 700)) < 80)
	check(not inside, "nobody walks through a rock")
	check(sim.damage_done[0] > 0, "they get round it and fight")


func test_snapshot_round_trip() -> void:
	var sim := BattleSim.new()
	EnemyController.deploy(sim, 1, {"infantry": 9, "cavalry": 6}, "hard", "march")
	var snap := sim.snapshot()
	var copy := BattleSim.new()
	copy.restore(snap)
	check(copy.snapshot() == snap, "restoring a snapshot reproduces it")
	sim.clear(1)
	check(sim.units.is_empty() and sim.alive[1] == 0 and sim.formations.is_empty(), "clear removes everything")


func test_recruitment() -> void:
	SaveManager.data.gold = 25
	check(EconomyManager.recruit("infantry", 2), "can afford two infantry")
	check(EconomyManager.gold == 5 and EconomyManager.reserve("infantry") == 20, "gold spent, soldiers added")
	check(not EconomyManager.recruit("infantry"), "refused without gold")
	check(EconomyManager.gold == 5, "and nothing is charged")
	SaveManager.data.gold = 9999
	check(not EconomyManager.recruit("knight"), "locked classes cannot be recruited")
	check(EconomyManager.unit_cost("infantry") == 10, "base price")
	check(not EconomyManager.recruit("infantry", 11) and EconomyManager.gold == 9999, "nor more than the troop cap")
	check(EconomyManager.recruit("infantry", 10) and EconomyManager.recruitable("infantry") == 0, "but right up to it")
	SaveManager.data.upgrades = {"army_cost": 5}
	check(EconomyManager.unit_cost("infantry") == 8, "discount upgrade")


func test_rewards() -> void:
	var lv := {"number": 1, "difficulty": "normal", "reward": 100}
	var win := EconomyManager.compute_reward(200, true, lv, true)
	check(win.kills == 72 and win.victory == 100 and win.total == 172, "win pays for kills and victory")
	check(EconomyManager.compute_reward(200, true, lv, false).victory == 40, "replays pay less")
	check(EconomyManager.compute_reward(200, false, lv, true).total == 72, "a loss still pays for kills")


func test_upgrades() -> void:
	SaveManager.data.gold = 1000
	check(not UpgradeManager.buy("inf_damage"), "needs its parent upgrade first")
	var price := UpgradeManager.price("inf_hp")
	check(UpgradeManager.buy("inf_hp") and EconomyManager.gold == 1000 - price, "purchase charges the price")
	check(UpgradeManager.price("inf_hp") > price, "the next level costs more")
	check(UpgradeManager.buy("inf_damage"), "parent owned, child available")
	near(UpgradeManager.modifiers().infantry_hp, 1.08, "modifier")
	SaveManager.data.gold = 0
	check(not UpgradeManager.buy("inf_hp"), "refused without gold")
	SaveManager.data.gold = 99999
	while UpgradeManager.buy("army_cap"):
		pass
	check(UpgradeManager.level("army_cap") == 14, "stops at max level")
	check(EconomyManager.troop_cap("infantry") == 43, "a full camp raises every troop cap by 42%")


func test_troop_caps() -> void:
	check(EconomyManager.troop_cap("infantry") == 30 and EconomyManager.troop_cap("spearman") == 0, "only infantry at the start")
	SaveManager.data.campaign_level = 1
	check(EconomyManager.troop_cap("spearman") == 20, "squares open after level 1 with a cap of 20")
	check(EconomyManager.next_cap_level("spearman") == 3, "and the next one comes with level 3")
	var last := {}
	for n in GameManager.levels.size() + 1:
		var grew := false
		for id in UnitFactory.ids():
			var c := EconomyManager.troop_cap(id, n)
			check(c >= last.get(id, 0), "caps never shrink")
			grew = grew or c > last.get(id, 0)
			last[id] = c
		check(grew or n % 2 == 1, "at least every second level raises a cap")
	SaveManager.data.upgrades = {"army_cap": 1}
	check(EconomyManager.troop_cap("spearman") == 21, "the first Larger Camp adds one to a small cap")
	# An older save may hold more than the cap: nobody is lost, the cap still counts.
	SaveManager.data.reserves = {"infantry": 90, "spearman": 5}
	SaveManager.data.gold = 0
	var ledger := ArmyLedger.new()
	ledger.campaign = true
	ledger.sim = BattleSim.new()
	check(ledger.affordable("infantry", 0) == 31 and ledger.affordable("spearman", 0) == 5, "each class has its own limit")
	EnemyController.deploy(ledger.sim, 0, {"infantry": 31}, "normal", "march")
	check(ledger.affordable("infantry", 0) == 0 and ledger.affordable("spearman", 0) == 5, "a full class leaves room for the others")
	check(EconomyManager.recruitable("infantry") == 0 and EconomyManager.reserve("infantry") == 90, "spare soldiers stay in the barracks")


func test_save_and_load() -> void:
	SaveManager.data.gold = 777
	SaveManager.data.campaign_level = 4
	SaveManager.data.upgrades = {"inf_hp": 2}
	SaveManager.data.formations = [{"name": "Wedge", "order": 1, "units": [["archer", 1.5, -2.0]]}]
	var want := JSON.stringify(SaveManager.data)
	check(SaveManager.save_game(), "file written")
	SaveManager.data = {}
	SaveManager.load_game()
	check(JSON.stringify(SaveManager.data) == want, "everything comes back unchanged")
	check(SaveManager.data.gold is int, "numbers keep their type")


func test_damaged_save_recovers() -> void:
	SaveManager.data.gold = 500
	SaveManager.save_game()
	SaveManager.save_game()     # second save creates the backup
	var f := FileAccess.open(SaveManager.save_path, FileAccess.WRITE)
	f.store_string("{ \"gold\": 5")
	f.close()
	SaveManager.load_game()
	check(SaveManager.data.gold == 500, "falls back to the backup")
	var v: Dictionary = SaveManager.validate({"gold": "lots", "reserves": {"dragon": 5, "archer": -3}, "settings": {"master": 9}, "formations": [1, {"units": "x"}]})
	check(v.gold == 60 and not v.reserves.has("dragon") and v.reserves.archer == 0, "bad values are replaced")
	near(v.settings.master, 1.0, "volumes are clamped")
	check(v.formations.is_empty(), "broken formations are dropped")


func test_campaign_progression() -> void:
	check(GameManager.levels.size() == 50 and GameManager.REGIONS.size() == 5, "fifty levels in five regions")
	for i in GameManager.levels.size():
		check(int(GameManager.levels[i].number) == i + 1, "level %d is in order" % (i + 1))
	check(GameManager.is_level_open(1) and not GameManager.is_level_open(2), "only the first level is open")
	GameManager.level = GameManager.levels[0]
	var r := GameManager.finish_campaign_battle(false, 50, {"infantry": 12})
	check(SaveManager.data.campaign_level == 0 and r.victory == 0, "losing does not advance")
	r = GameManager.finish_campaign_battle(true, 100, {"infantry": 10})
	check(SaveManager.data.campaign_level == 1 and GameManager.is_level_open(2), "winning opens the next level")
	check(r.unlocked == ["spearman"] and r.caps.is_empty(), "level 1 unlocks squares")
	check(r.recovered == 8, "eight of ten fallen recover")
	GameManager.level = GameManager.levels[1]
	r = GameManager.finish_campaign_battle(true, 100, {})
	check(r.unlocked == ["cavalry"] and EconomyManager.is_unlocked("cavalry"), "level 2 unlocks cavalry")


func test_loser_can_always_continue() -> void:
	SaveManager.data.reserves = {}
	SaveManager.data.gold = 0
	EconomyManager.emergency_levy()
	check(EconomyManager.gold == EconomyManager.MIN_ARMY_VALUE, "levy refills an empty barracks")
	check(EconomyManager.emergency_levy() == 0, "but only once")


func test_enemy_respects_budget() -> void:
	for lv in GameManager.levels:
		var rng := RandomNumberGenerator.new()
		rng.seed = lv.number
		var army := EnemyStrategy.compose(int(lv.budget), lv.difficulty, lv.classes, {"cavalry": 10}, int(lv.get("max_units", 200)), rng)
		var cost := 0
		for id in army:
			cost += army[id] * UnitFactory.get_data(id).cost
			check(lv.classes.has(id), "only allowed classes")
		check(cost <= lv.budget and cost > lv.budget * 0.85, "level %d spends %d of %d" % [lv.number, cost, lv.budget])


func test_enemy_adapts() -> void:
	var count := func(mix: Dictionary) -> int:
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		return EnemyStrategy.compose(1000, "hard", UnitFactory.ids(), mix, 200, rng).get("spearman", 0)
	check(count.call({"cavalry": 30}) > count.call({"infantry": 30}), "more spears against a cavalry player")


# --- Terrain ----------------------------------------------------------------

## One soldier walks from left to right; returns where it is after `seconds`.
func walk(features: Array, id := "infantry", seconds := 6.0, start := Vector2(600, 700)) -> Unit:
	var sim := BattleSim.new()
	sim.set_ground(features, [])
	var u := sim.add_unit(id, 0, start, sim.new_formation(0))
	sim.add_unit("knight", 1, Vector2(2200, start.y), sim.new_formation(1, Formation.Order.HOLD))
	sim.start()
	while sim.time < seconds:
		sim.step()
	return u


func test_mud_slows_but_not_rangers() -> void:
	var mud := [{"type": "mud", "x": 1000, "y": 700, "rx": 600, "ry": 300}]
	var dry := walk([]).pos.x - 600.0
	var wet := walk(mud).pos.x - 600.0
	check(wet < dry * 0.6 and wet > dry * 0.3, "mud halves the pace (%.0f against %.0f)" % [wet, dry])
	check(absf(walk(mud, "ranger").pos.x - walk([], "ranger").pos.x) < 5.0, "rangers do not notice mud")


func test_river_is_crossed_at_the_bridge() -> void:
	var sim := BattleSim.new()
	sim.set_ground([{"type": "river", "points": [[1200, -40], [1200, 700], [1200, 1440]], "width": 100, "bridges": [[1200, 300]]}], [])
	var f := sim.new_formation(0)
	for i in 24:
		sim.add_unit("infantry", 0, Vector2(1000 - (i / 12) * 25, 560 + (i % 12) * 25), f)
	sim.add_unit("knight", 1, Vector2(1700, 700), sim.new_formation(1, Formation.Order.HOLD))
	sim.start()
	var wet := 0
	var bridge := 0
	while sim.time < 60.0 and sim.winner == -1:
		sim.step()
		for u in sim.units:
			if u.hp > 0.0 and sim.terrain.at(u.pos) & Terrain.WALL:
				wet += 1
			if u.team == 0 and absf(u.pos.x - 1200.0) < 20.0 and absf(u.pos.y - 300.0) < 50.0:
				bridge += 1
	check(wet == 0, "nobody walks on water")
	check(bridge > 0 and sim.winner == 0, "they cross at the bridge and win (%.0fs, winner %d)" % [sim.time, sim.winner])


func test_mountains_stop_arrows_but_not_rocks() -> void:
	var shots := func(id: String) -> float:
		var sim := BattleSim.new()
		sim.set_ground([{"type": "mountain", "points": [[1000, 300], [1000, 1100]], "width": 80}], [])
		sim.add_unit(id, 0, Vector2(910, 700), sim.new_formation(0, Formation.Order.HOLD))
		sim.add_unit("knight", 1, Vector2(1080, 700), sim.new_formation(1, Formation.Order.HOLD))
		sim.start()
		for i in 300:
			sim.step()
		return sim.damage_done[0]
	check(shots.call("archer") == 0.0, "archers cannot shoot through a mountain")
	check(shots.call("catapult") > 0.0, "catapults shoot over it")


func test_jungle_hides_soldiers() -> void:
	var sim := BattleSim.new()
	sim.set_ground([{"type": "jungle", "x": 1000, "y": 700, "rx": 120, "ry": 120}], [])
	var a := sim.add_unit("archer", 0, Vector2(820, 700), sim.new_formation(0, Formation.Order.HOLD))
	var b := sim.add_unit("infantry", 1, Vector2(1000, 700), sim.new_formation(1, Formation.Order.HOLD))
	sim.start()
	for i in 90:
		sim.step()
	check(b.hidden and b.hp == b.max_hp and a.target == null, "an archer in range cannot see into the jungle")
	a.pos = b.pos - Vector2(45, 0)
	for i in 6:
		sim.step()
	check(not b.hidden, "up close it is noticed")


func test_enemy_armies_are_mixed() -> void:
	for lv in GameManager.levels:
		if lv.number < 8:
			continue
		var army := EnemyController.level_army(lv, {"infantry": 40, "spearman": 25, "archer": 15, "cavalry": 12})
		var top := ""
		var sum := 0
		for id in army:
			sum += army[id]
			if top == "" or army[id] > army[top]:
				top = id
		check(army[top] <= sum * 0.45, "level %d: %d of %d are %s" % [lv.number, army[top], sum, top])


func test_every_level_can_be_crossed() -> void:
	for lv in GameManager.levels:
		var sim := BattleSim.new()
		sim.set_ground(lv.get("terrain", []), lv.obstacles)
		var t := sim.terrain
		if t.has_walls:
			for y in [300, 700, 1100]:
				t.begin_tick()
				var goal := t.open_pos(Vector2(1900, y))
				var path: PackedVector2Array = t.find_path(Vector2(400, y), goal)
				check(not path.is_empty() and path[-1].distance_to(goal) < 30.0, "level %d has a way across at %d" % [lv.number, y])
		EnemyController.deploy_level(sim, lv, {"infantry": 20})
		var ok := true
		for u in sim.units:
			ok = ok and t.at(u.pos) & Terrain.WALL == 0
		check(ok, "level %d puts nobody inside a wall" % lv.number)
		var want: int = EnemyController.level_army(lv, {"infantry": 20}).values().reduce(func(a, b): return a + b, 0)
		for a in lv.get("ambush", []):
			want += int(a.count)
		check(sim.units.size() == want, "level %d fields its whole roster (%d of %d)" % [lv.number, sim.units.size(), want])
		check(want <= int(lv.get("max_units", 200)) + 30, "level %d is not overcrowded" % lv.number)


func test_battles_finish_on_every_preset() -> void:
	var mix := {}
	for id in UnitFactory.ids():
		mix[id] = 3
	var s := 0
	for name_ in Terrain.PRESETS:
		s += 1
		var sim := BattleSim.new(s)
		sim.set_ground(Terrain.PRESETS[name_], [])
		EnemyController.deploy(sim, 0, mix, "normal", "march")
		EnemyController.deploy(sim, 1, mix, "hard", "mixed")
		sim.start()
		while sim.winner == -1 and sim.time < 300.0:
			sim.step()
		check(sim.winner != -1, "a battle with every class ends on %s (%.0fs)" % [name_, sim.time])


# --- Abilities --------------------------------------------------------------

func pair(a: String, b: String, gap: float, order := Formation.Order.HOLD) -> BattleSim:
	var sim := BattleSim.new(3)
	sim.add_unit(a, 0, Vector2(900, 700), sim.new_formation(0, order))
	sim.add_unit(b, 1, Vector2(900 + gap, 700), sim.new_formation(1, Formation.Order.HOLD))
	sim.start()
	return sim


func test_medic_heals() -> void:
	var sim := BattleSim.new()
	var f := sim.new_formation(0, Formation.Order.HOLD)
	var hurt := sim.add_unit("infantry", 0, Vector2(900, 700), f)
	sim.add_unit("medic", 0, Vector2(860, 700), f)
	sim.add_unit("infantry", 1, Vector2(2200, 700), sim.new_formation(1, Formation.Order.HOLD))
	sim.start()
	hurt.hp = 20.0
	for i in 120:
		sim.step()
	check(hurt.hp > 60.0 and hurt.hp <= hurt.max_hp, "a medic heals (%.0f)" % hurt.hp)


func test_berserker_rages() -> void:
	var u := make("berserker")
	var full := CombatSystem.compute_damage(u, make("infantry", 1))
	u.hp = u.max_hp * 0.2
	check(CombatSystem.compute_damage(u, make("infantry", 1)) > full * 1.6, "a wounded berserker hits harder")


func test_frost_slows() -> void:
	var sim := pair("frost_mage", "knight", 150)
	var slowed := false
	for i in 150:
		sim.step()
		slowed = slowed or sim.units[1].slow_time > 0.0
	check(slowed and sim.units[1].slow_factor == 0.5, "frost slows its victim")


func test_assassin_strikes_from_hiding() -> void:
	var sim := pair("assassin", "archer", 220, Formation.Order.MARCH)
	var early := false
	while sim.units[0].reveal_time <= 0.0 and sim.time < 10.0:
		sim.step()
		early = early or (sim.units[1].target != null and sim.units[0].pos.distance_to(sim.units[1].pos) > 80.0)
	check(not early, "nobody targets a hidden assassin")
	check(sim.units[1].hp < sim.units[1].max_hp * 0.3, "the first strike is deadly (%.0f left)" % sim.units[1].hp)


func test_splitter_splits() -> void:
	var sim := pair("splitter", "knight", 300)
	sim.combat.apply_damage(sim.units[0], 9999, sim.units[1])
	sim.step()
	check(sim.alive[0] == 2 and sim.units.size() == 4 and sim.units[2].spawned, "two small soldiers appear")
	check(sim.winner == -1, "so the battle goes on")
	check(sim.kill_value[1] == UnitFactory.get_data("splitter").cost, "only the original is worth gold")


func test_splash_hits_a_group() -> void:
	for id in ["titan", "catapult"]:
		var sim := BattleSim.new()
		sim.add_unit(id, 0, Vector2(900, 700), sim.new_formation(0, Formation.Order.HOLD))
		var f := sim.new_formation(1, Formation.Order.HOLD)
		var at := 34.0 if id == "titan" else 200.0
		for i in 5:
			sim.add_unit("knight", 1, Vector2(900 + at, 660 + i * 20), f)
		sim.start()
		for i in 130:
			sim.step()
		var hurt := sim.units.filter(func(u): return u.team == 1 and u.hp < u.max_hp).size()
		check(hurt >= 3, "%s hurts a group (%d)" % [id, hurt])


func test_shapes_can_be_drawn() -> void:
	for id in UnitFactory.ids():
		var d := UnitFactory.get_data(id)
		var pts := ShapeLib.points(d.shape, d.radius)
		check(not Geometry2D.triangulate_polygon(pts).is_empty(), id + " has a valid outline")
		check(not Geometry2D.triangulate_polygon(ShapeLib.inset(pts, d.radius * 0.13)).is_empty(), id + " has a valid face")
		check(d.ability != "", id + " explains its ability")


func test_medals() -> void:
	GameManager.level = GameManager.levels[0]
	var r := GameManager.finish_campaign_battle(true, 0, {}, 4)
	check(SaveManager.data.medals["1"] == 5 and r.medal_gold == 14, "laurel pays a fifth of the reward")
	r = GameManager.finish_campaign_battle(true, 0, {}, 6)
	check(SaveManager.data.medals["1"] == 7 and r.medal_gold == 14, "a medal only pays once")
	check(SaveManager.validate({"medals": {"1": 99, "2": "x"}}).medals == {"1": 7, "2": 0}, "medals are validated")


func test_music_exists() -> void:
	for t in AudioManager.TRACKS:
		check(AudioManager._music.has(t), "track " + t)
	for f in AudioManager.FILES:
		check(AudioManager._sounds[f] != null, "sound " + f)
