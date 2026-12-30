extends Node
## The upgrade tree: what exists, what is owned, and what it does.

const FILE := "res://data/balance/upgrades.json"
var defs: Dictionary = {}


func _ready() -> void:
	defs = JSON.parse_string(FileAccess.get_file_as_string(FILE))


func level(id: String) -> int:
	return mini(int(SaveManager.data.upgrades.get(id, 0)), int(defs[id].max))


func is_maxed(id: String) -> bool:
	return level(id) >= int(defs[id].max)


func price(id: String) -> int:
	return int(round(defs[id].cost * pow(defs[id].growth, level(id)) / 5.0)) * 5


func requirement_met(id: String) -> bool:
	return defs[id].requires == "" or level(defs[id].requires) > 0


func can_buy(id: String) -> bool:
	return not is_maxed(id) and requirement_met(id) and EconomyManager.gold >= price(id)


func buy(id: String) -> bool:
	if not can_buy(id) or not EconomyManager.spend(price(id)):
		return false
	SaveManager.data.upgrades[id] = level(id) + 1
	SaveManager.mark_dirty()
	EventManager.upgrades_changed.emit()
	return true


## Total effect of an upgrade key, e.g. "capacity" or "discount".
func total(key: String) -> float:
	for id in defs:
		if defs[id].key == key:
			return defs[id].per_level * level(id)
	return 0.0


## Stat multipliers for UnitFactory.create().
func modifiers() -> Dictionary:
	var out := {}
	for id in defs:
		if defs[id].branch != "Army" and level(id) > 0:
			out[defs[id].key] = 1.0 + defs[id].per_level * level(id)
	# Read directly by the simulation, as plain shares.
	for key in ["pathfinding", "ambush"]:
		if total(key) > 0.0:
			out[key] = total(key)
	return out
