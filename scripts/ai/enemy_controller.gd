class_name EnemyController
extends RefCounted
## Decides WHERE an army stands and HOW it fights: lays the classes out as
## formations and gives each one an order. Works for either side.

const SPACING := 25.0


## `stance` is "march", "hold" or "mixed". Hard armies add flanking cavalry.
static func deploy(sim: BattleSim, team: int, army: Dictionary, difficulty: String, stance: String) -> void:
	var dir := 1.0 if team == 0 else -1.0          # towards the enemy
	var front := 800.0 if team == 0 else BattleSim.SIZE.x - 800.0
	var mid := BattleSim.SIZE.y / 2.0
	var march := Formation.Order.MARCH
	var hold := Formation.Order.HOLD
	var main_order := hold if stance == "hold" else march
	var total := 0
	for id in army:
		total += army[id]
	var wide := clampi(int(sqrt(total) * 2.0), 6, 34)   # soldiers per rank
	var x := front

	# Hard armies protect the front with spears and shields, others lead with infantry.
	var line_up := ["infantry", "berserker", "splitter", "shield_guard", "spearman", "knight", "titan"]
	if difficulty == "hard":
		line_up = ["shield_guard", "titan", "spearman", "berserker", "infantry", "splitter", "knight"]
	for id in line_up:
		var n: int = army.get(id, 0)
		if n > 0:
			var order := main_order
			if stance == "mixed" and id in ["spearman", "shield_guard"]:
				order = hold
			x = _block(sim, team, id, n, wide, Vector2(x, mid), dir, order)
	x -= dir * 20.0
	for id in ["medic", "archer", "ranger", "frost_mage", "catapult"]:
		if army.get(id, 0) > 0:
			var order := hold if stance == "mixed" and id != "medic" else main_order
			x = _block(sim, team, id, army[id], wide, Vector2(x, mid), dir, order)
	var commanders: int = army.get("commander", 0)
	if commanders > 0:
		_block(sim, team, "commander", commanders, wide, Vector2(front - dir * SPACING * 2.5, mid), dir, main_order)

	for id in ["cavalry", "assassin"]:
		var cav: int = army.get(id, 0)
		if cav == 0:
			continue
		var flank := minf(wide * SPACING / 2.0 + (110.0 if id == "cavalry" else 200.0), mid - 90.0)
		var groups := [[int(ceil(cav / 2.0)), -1.0], [int(cav / 2.0), 1.0]]
		for g in groups:
			if g[0] == 0:
				continue
			var f := _place(sim, team, id, g[0], clampi(int(sqrt(g[0]) * 1.4), 2, 7), Vector2(front, mid + g[1] * flank), dir, march)
			if difficulty == "hard":
				# Ride wide round the line, then turn in behind the archers.
				var y := clampf(mid + g[1] * (flank + 170.0), 90.0, BattleSim.SIZE.y - 90.0)
				f.waypoints.assign([Vector2(BattleSim.SIZE.x / 2.0, y), Vector2(BattleSim.SIZE.x / 2.0 + dir * 480.0, y)])


## Places one class centred on `at` and returns the x where the next rank starts.
static func _block(sim: BattleSim, team: int, id: String, n: int, wide: int, at: Vector2, dir: float, order: int) -> float:
	_place(sim, team, id, n, wide, at, dir, order)
	return at.x - dir * _gap(id) * (ceilf(n / float(wide)) + 0.6)


static func _gap(id: String) -> float:
	return maxf(SPACING + (4.0 if UnitFactory.get_data(id).radius > 10.0 else 0.0), UnitFactory.get_data(id).radius * 2.0 + 6.0)


static func _place(sim: BattleSim, team: int, id: String, n: int, wide: int, at: Vector2, dir: float, order: int) -> Formation:
	var f := sim.new_formation(team, order)
	var gap := _gap(id)
	wide = mini(wide, int((BattleSim.SIZE.y - 80.0) / gap))
	for i in n:
		var rank := int(i / float(wide))
		var in_rank := mini(wide, n - rank * wide)
		var p := at + Vector2(-dir * rank * gap, (i % wide - (in_rank - 1) / 2.0) * gap)
		# Step out of rocks and trees.
		var tries := 0
		while not sim.is_free(p, 12.0) and tries < 30:
			p.x -= dir * 14.0
			tries += 1
		sim.add_unit(id, team, p, f)
	f.capture_slots()
	return f


## What the enemy fields in a level. The same roster is shown on the map.
static func level_army(level: Dictionary, player_mix: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + int(level.number)
	return EnemyStrategy.compose(int(level.budget), level.difficulty, level.classes, player_mix, int(level.get("max_units", 200)), rng)


## Builds and deploys the enemy army of a campaign level.
static func deploy_level(sim: BattleSim, level: Dictionary, player_mix: Dictionary) -> void:
	# Late armies are veterans: the player has upgrades by then, so they do too.
	var v: float = level.get("veteran", 0.0)
	for branch in ["infantry", "cavalry", "ranged", "elite", "arcane"] if v > 0.0 else []:
		sim.mods[1][branch + "_hp"] = 1.0 + v
		sim.mods[1][branch + "_damage"] = 1.0 + v
	deploy(sim, 1, level_army(level, player_mix), level.difficulty, level.stance)
	# Extra troops lying in wait, usually in a jungle.
	for a in level.get("ambush", []):
		_place(sim, 1, a.id, int(a.count), maxi(2, int(sqrt(a.count))), Vector2(a.x, a.y), -1.0, Formation.Order.HOLD)
