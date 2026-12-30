extends Node
## Moves between screens and remembers which battle is being set up.

enum Mode { CAMPAIGN, SANDBOX, SIMULATOR }

const SCENES := {
	"menu": "res://scenes/main_menu/main_menu.tscn",
	"campaign": "res://scenes/campaign/campaign.tscn",
	"simulator": "res://scenes/sandbox/simulator_setup.tscn",
	"battle": "res://scenes/battlefield/battlefield.tscn",
}
## Bit, name, how to earn it. Each pays a fifth of the level reward, once.
const MEDALS := [[1, "crown", "Victory"], [2, "hammer", "Win in under 75 seconds"], [4, "laurel", "Keep 60% of your army alive"]]
const REGIONS: Array[String] = ["The Plains", "The Wilds", "The Iron Realm", "The Drowned Coast", "The Ashlands"]
const LEVEL_DIR := "res://data/campaign_levels"

var mode := Mode.SANDBOX
var level: Dictionary = {}            # campaign level being played
## Simulator setup: {"armies": [{id: n}, {id: n}], "orders": [o, o], "theme": t}
var simulator_setup: Dictionary = {}
var levels: Array[Dictionary] = []
var sandbox_map := "Open field"
var campaign_view := "levels"         # which campaign page to open next
var _fader: ColorRect


func _ready() -> void:
	_load_levels()
	apply_display_settings()
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_fader = ColorRect.new()
	_fader.color = Color("16161a")
	_fader.modulate.a = 0.0
	_fader.visible = false
	_fader.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fader)


func _load_levels() -> void:
	var files := Array(DirAccess.get_files_at(LEVEL_DIR)).filter(func(f): return f.ends_with(".json"))
	files.sort()
	for f in files:
		var d = JSON.parse_string(FileAccess.get_file_as_string(LEVEL_DIR + "/" + f))
		if d is Dictionary:
			levels.append(d)


func go(screen: String) -> void:
	get_tree().paused = false
	if _fader.visible:
		return                 # already on the way somewhere
	_fader.visible = true
	var t := create_tween()
	t.tween_property(_fader, "modulate:a", 1.0, 0.16)
	t.tween_callback(func(): get_tree().change_scene_to_file(SCENES[screen]))
	t.tween_interval(0.05)
	t.tween_property(_fader, "modulate:a", 0.0, 0.25)
	t.tween_callback(func(): _fader.visible = false)


func play_level(number: int) -> void:
	mode = Mode.CAMPAIGN
	level = levels[number - 1]
	go("battle")


func play_sandbox() -> void:
	mode = Mode.SANDBOX
	level = {}
	go("battle")


func play_simulator(setup: Dictionary) -> void:
	mode = Mode.SIMULATOR
	level = {}
	simulator_setup = setup
	go("battle")


func is_level_open(number: int) -> bool:
	return number <= SaveManager.data.campaign_level + 1


## Classes that become available by beating `number`.
func unlocks_at(number: int) -> Array[String]:
	return UnitFactory.ids().filter(func(id): return UnitFactory.get_data(id).unlock_level == number)


## Applies a finished campaign battle to the save. Pure bookkeeping, no UI.
func finish_campaign_battle(victory: bool, kill_value: int, fallen: Dictionary, medals := 0) -> Dictionary:
	var number := int(level.number)
	var first: bool = SaveManager.data.campaign_level < number
	var reward: Dictionary = EconomyManager.compute_reward(kill_value, victory, level, first)
	reward.medals = 0
	reward.medal_gold = 0
	if victory:
		var had := int(SaveManager.data.medals.get(str(number), 0))
		reward.medals = (medals | 1) & ~had
		for m in MEDALS:
			if m[0] > 1 and reward.medals & m[0]:
				reward.medal_gold += int(round(level.reward * 0.2))
		SaveManager.data.medals[str(number)] = had | medals | 1
		reward.total += reward.medal_gold
	EconomyManager.add_gold(reward.total)
	reward.recovered = EconomyManager.settle_losses(fallen, victory)
	reward.unlocked = []
	reward.caps = {}               # class -> its new, higher troop cap
	if victory and first:
		for id in UnitFactory.ids():
			var cap := EconomyManager.troop_cap(id, number)
			if EconomyManager.is_unlocked(id) and cap > EconomyManager.troop_cap(id):
				reward.caps[id] = cap
		SaveManager.data.campaign_level = number
		reward.unlocked = unlocks_at(number)
	reward.levy = EconomyManager.emergency_levy()
	SaveManager.save_game()
	return reward


func apply_display_settings() -> void:
	# While recording a video the window must keep the size it was started with.
	if DisplayServer.get_name() == "headless" or OS.has_feature("movie"):
		return
	var s: Dictionary = SaveManager.data.settings
	if s.fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var parts: PackedStringArray = s.resolution.split("x")
	# Sizes in the menu are in points; on Retina one point is two pixels.
	var size := Vector2i(Vector2(int(parts[0]), int(parts[1])) * DisplayServer.screen_get_scale())
	var area := DisplayServer.screen_get_usable_rect()
	size = size.min(area.size - Vector2i(0, 60))
	DisplayServer.window_set_min_size(Vector2i(Vector2(960, 600) * DisplayServer.screen_get_scale()))
	DisplayServer.window_set_size(size)
	DisplayServer.window_set_position(area.position + (area.size - size) / 2)
