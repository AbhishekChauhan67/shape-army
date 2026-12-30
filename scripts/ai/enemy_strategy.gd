class_name EnemyStrategy
extends RefCounted
## Decides WHAT the enemy brings: spends a fixed gold budget on classes,
## with weights set by difficulty and by what the player is known to field.

const WEIGHTS := {
	"easy": {"infantry": 6.0, "spearman": 1.5, "archer": 0.8},
	"normal": {"infantry": 3.0, "spearman": 2.0, "archer": 2.0, "cavalry": 1.5, "shield_guard": 0.8, "knight": 0.6,
		"medic": 0.5, "ranger": 0.8, "berserker": 0.9, "frost_mage": 0.5, "assassin": 0.4, "catapult": 0.4, "splitter": 0.8, "titan": 0.5},
	"hard": {"infantry": 2.0, "spearman": 2.2, "archer": 2.4, "cavalry": 2.0, "shield_guard": 1.3, "knight": 1.4,
		"medic": 0.7, "ranger": 1.0, "berserker": 1.4, "frost_mage": 0.8, "assassin": 0.8, "catapult": 0.8, "splitter": 1.2, "titan": 0.9},
}
## What to bring more of when the player relies on a class.
const ANSWERS := {
	"infantry": {"knight": 1.2, "archer": 0.6},
	"spearman": {"infantry": 0.8, "archer": 1.2},
	"cavalry": {"spearman": 2.5},
	"archer": {"cavalry": 2.0, "shield_guard": 0.6},
	"shield_guard": {"archer": 1.5},
	"knight": {"archer": 2.0},
	"ranger": {"cavalry": 1.0, "berserker": 1.0},
	"berserker": {"frost_mage": 1.0, "archer": 1.0},
	"frost_mage": {"assassin": 1.0},
	"catapult": {"cavalry": 1.0, "assassin": 1.0},
	"splitter": {"catapult": 0.8, "knight": 1.0},
	"titan": {"frost_mage": 1.0, "archer": 1.5},
}


## Returns {class id: count} costing at most `budget`.
static func compose(budget: int, difficulty: String, allowed: Array, player_mix: Dictionary, max_units: int, rng: RandomNumberGenerator) -> Dictionary:
	var weights := {}
	for id in WEIGHTS[difficulty]:
		if allowed.has(id):
			weights[id] = WEIGHTS[difficulty][id]
	if weights.is_empty():
		weights["infantry"] = 1.0
	if difficulty != "easy":
		var total := 0.0
		for id in player_mix:
			total += player_mix[id]
		var focus := 1.0 if difficulty == "normal" else 2.0
		for id in player_mix:
			for answer in ANSWERS.get(id, {}):
				if weights.has(answer):
					weights[answer] += ANSWERS[id][answer] * focus * player_mix[id] / maxf(total, 1.0)
	# A little variety, so the same difficulty does not always look the same.
	var weight_sum := 0.0
	for id in weights:
		weights[id] *= rng.randf_range(0.7, 1.3)
		weight_sum += weights[id]
	var out := {}
	var left := budget
	var count := 0
	if difficulty != "easy" and allowed.has("commander") and budget >= 400:
		out["commander"] = 1
		left -= UnitFactory.get_data("commander").cost
		count = 1
	var pot := left
	# A rich army that would not fit on the field brings better soldiers instead.
	for k in 120:
		var heads := 0.0
		weight_sum = 0.0
		for id in weights:
			weight_sum += weights[id]
		for id in weights:
			heads += pot * weights[id] / weight_sum / UnitFactory.get_data(id).cost
		if heads <= max_units - count - weights.size():
			break
		for id in weights:
			weights[id] *= pow(UnitFactory.get_data(id).cost / 20.0, 0.25)
	weight_sum = 0.0
	for id in weights:
		weight_sum += weights[id]
	for id in weights:
		var cost := UnitFactory.get_data(id).cost
		var n := mini(int(pot * weights[id] / weight_sum / cost), max_units - count)
		if n > 0:
			out[id] = out.get(id, 0) + n
			left -= n * cost
			count += n
	# Spend the change on the cheapest class available.
	var cheap: String = weights.keys()[0]
	for id in weights:
		if UnitFactory.get_data(id).cost < UnitFactory.get_data(cheap).cost:
			cheap = id
	var extra := mini(int(left / float(UnitFactory.get_data(cheap).cost)), max_units - count)
	if extra > 0:
		out[cheap] = out.get(cheap, 0) + extra
	return out


## Turns a head count into a typical mix, for sandbox and simulator armies.
static func compose_count(n: int, difficulty: String, rng: RandomNumberGenerator) -> Dictionary:
	var weights: Dictionary = WEIGHTS[difficulty]
	var sum := 0.0
	for id in weights:
		sum += weights[id]
	var out := {}
	var used := 0
	for id in weights:
		var k := int(n * weights[id] / sum * rng.randf_range(0.85, 1.15))
		k = mini(k, n - used)
		if k > 0:
			out[id] = k
			used += k
	if n - used > 0:
		out["infantry"] = out.get("infantry", 0) + n - used
	return out
