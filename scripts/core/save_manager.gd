extends Node
## Owns the save file. Everything persistent lives in `data`, which is written
## as JSON. Loading validates every field, so a damaged or hand-edited file can
## never crash the game: bad fields fall back to their defaults.

const VERSION := 1
const MAX_FORMATIONS := 24

var save_path := "user://save.json"
var data: Dictionary = {}
var _dirty := false
var _timer := 0.0


func _ready() -> void:
	load_game()


func _process(delta: float) -> void:
	# Autosave shortly after a change, so bursts of changes write once.
	if _dirty:
		_timer -= delta
		if _timer <= 0.0:
			save_game()


func _notification(what: int) -> void:
	if (what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE) and _dirty:
		save_game()


static func defaults() -> Dictionary:
	return {
		"version": VERSION,
		"gold": 60,
		"campaign_level": 0,          # highest level beaten
		"medals": {},                 # level -> bit mask, see GameManager.MEDALS
		"upgrades": {},               # upgrade id -> level
		"reserves": {"infantry": 18},
		"formations": [],             # [{name, units: [[id, dx, dy]], order}]
		"last_deployment": [],        # BattleSim snapshot of the player's side
		"stats": {"battles": 0, "wins": 0, "kills": 0},
		"settings": {
			"fullscreen": false,
			"resolution": "1440x900",
			"master": 0.8,
			"music": 0.5,
			"sfx": 0.8,
			"quality": 2,             # 0 low, 1 medium, 2 high
			"max_units": 500,
			"show_fps": true,
		},
	}


func mark_dirty() -> void:
	if not _dirty:
		_dirty = true
		_timer = 0.8


func save_game() -> bool:
	_dirty = false
	# Write to a temporary file first: a crash mid-write cannot destroy the save.
	var tmp := save_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("Could not write save file: %s" % error_string(FileAccess.get_open_error()))
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	var dir := DirAccess.open("user://")
	if dir.file_exists(save_path):
		dir.copy(save_path, save_path + ".bak")
	return dir.rename(tmp, save_path) == OK


func load_game() -> void:
	var raw: Variant = _read(save_path)
	if raw == null and FileAccess.file_exists(save_path):
		push_warning("Save file is damaged, trying the backup.")
		DirAccess.copy_absolute(ProjectSettings.globalize_path(save_path),
			ProjectSettings.globalize_path(save_path + ".corrupt"))
		raw = _read(save_path + ".bak")
	data = validate(raw if raw != null else {})
	_dirty = false


func reset_progress() -> void:
	var fresh := defaults()
	fresh.settings = data.settings
	data = fresh
	save_game()


func _read(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return null
	return json.data


static func _num(v: Variant, lo: float, hi: float, fallback: float) -> float:
	if (v is float or v is int) and is_finite(v):
		return clampf(v, lo, hi)
	return fallback


static func _dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}


## Returns a complete, well-typed save built from untrusted `raw`.
static func validate(raw: Dictionary) -> Dictionary:
	var out := defaults()
	out.gold = int(_num(raw.get("gold"), 0, 9999999, out.gold))
	out.campaign_level = int(_num(raw.get("campaign_level"), 0, 999, 0))
	var med := _dict(raw.get("medals"))
	for k in med:
		out.medals[str(k)] = int(_num(med[k], 0, 7, 0))
	var ups := _dict(raw.get("upgrades"))
	for k in ups:
		out.upgrades[str(k)] = int(_num(ups[k], 0, 99, 0))
	if raw.get("reserves") is Dictionary:
		out.reserves = {}
		for k in raw.reserves:
			if UnitFactory.get_data(str(k)):
				out.reserves[str(k)] = int(_num(raw.reserves[k], 0, 9999, 0))
	if raw.get("formations") is Array:
		for f in raw.formations:
			if f is Dictionary and out.formations.size() < MAX_FORMATIONS:
				var list := _unit_list(f.get("units"))
				if not list.is_empty():
					out.formations.append({
						"name": str(f.get("name", "Formation")).left(24),
						"order": int(_num(f.get("order"), 0, 4, 1)),
						"units": list,
					})
	if raw.get("last_deployment") is Array:
		for g in raw.last_deployment:
			if g is Dictionary:
				var list := _unit_list(g.get("units"))
				if not list.is_empty():
					out.last_deployment.append({"team": 0, "order": int(_num(g.get("order"), 0, 4, 1)), "units": list})
	var st := _dict(raw.get("stats"))
	for k in out.stats:
		out.stats[k] = int(_num(st.get(k), 0, 1e12, 0))
	var se := _dict(raw.get("settings"))
	for k in ["fullscreen", "show_fps"]:
		if se.get(k) is bool:
			out.settings[k] = se[k]
	for k in ["master", "music", "sfx"]:
		out.settings[k] = _num(se.get(k), 0.0, 1.0, out.settings[k])
	out.settings.quality = int(_num(se.get("quality"), 0, 2, 2))
	out.settings.max_units = int(_num(se.get("max_units"), 100, 800, 500))
	var res := str(se.get("resolution", ""))
	if res.split("x").size() == 2 and res.split("x")[0].is_valid_int() and res.split("x")[1].is_valid_int():
		out.settings.resolution = res
	return out


static func _unit_list(v: Variant) -> Array:
	var list := []
	if v is Array:
		for e in v:
			if e is Array and e.size() == 3 and UnitFactory.get_data(str(e[0])) and list.size() < 500:
				list.append([str(e[0]), _num(e[1], -5000, 5000, 0), _num(e[2], -5000, 5000, 0)])
	return list
