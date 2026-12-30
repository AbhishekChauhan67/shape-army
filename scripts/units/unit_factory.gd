class_name UnitFactory
extends RefCounted
## Loads the class definitions and builds soldiers from them.

const DIR := "res://resources/units"
static var _defs: Dictionary = {}
static var _ids: Array[String] = []


static func _load_all() -> void:
	var list: Array[UnitData] = []
	# ResourceLoader.list_directory also works inside an exported .pck.
	for file in ResourceLoader.list_directory(DIR):
		if file.ends_with(".tres"):
			var d := load(DIR + "/" + file) as UnitData
			if d and d.id != "":
				list.append(d)
	list.sort_custom(func(a, b): return a.sort_order < b.sort_order)
	for d in list:
		_defs[d.id] = d
		_ids.append(d.id)


static func ids() -> Array[String]:
	if _ids.is_empty():
		_load_all()
	return _ids


static func get_data(id: String) -> UnitData:
	if _ids.is_empty():
		_load_all()
	return _defs.get(id)


## `mods` maps "<branch>_<stat>" to a multiplier (see UpgradeManager.modifiers).
static func create(id: String, team: int, pos: Vector2, mods: Dictionary = {}) -> Unit:
	var d := get_data(id)
	if d == null:
		push_error("Unknown unit class: " + id)
		return null
	var u := Unit.new()
	var b := d.branch
	u.data = d
	u.team = team
	u.pos = pos
	u.prev_pos = pos
	u.facing = 0.0 if team == 0 else PI
	u.radius = d.radius
	u.max_hp = d.max_hp * mods.get(b + "_hp", 1.0)
	u.hp = u.max_hp
	u.damage = d.damage * mods.get(b + "_damage", 1.0)
	u.speed = d.speed * mods.get(b + "_speed", 1.0)
	u.cooldown = d.cooldown / mods.get(b + "_rate", 1.0)
	u.attack_range = d.attack_range * mods.get(b + "_range", 1.0)
	u.stamina = 0.0 if d.pathfinder else 1.0 - mods.get("pathfinding", 0.0)
	u.charge_bonus = d.charge_bonus * mods.get(b + "_charge", 1.0)
	return u
