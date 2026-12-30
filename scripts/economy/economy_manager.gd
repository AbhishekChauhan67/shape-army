extends Node
## Gold, recruitment and the soldiers waiting in the barracks (reserves).

## Share of the fallen who recover after a battle.
const RECOVERY_WIN := 0.8
const RECOVERY_LOSS := 0.75
## After a loss the player can always field at least this much army value.
const MIN_ARMY_VALUE := 180
const DIFFICULTY_BONUS := {"easy": 1.0, "normal": 1.2, "hard": 1.45}

var gold: int:
	get:
		return SaveManager.data.gold


func add_gold(n: int) -> void:
	SaveManager.data.gold += n
	SaveManager.mark_dirty()
	EventManager.gold_changed.emit(gold)


func spend(n: int) -> bool:
	if n < 0 or gold < n:
		return false
	add_gold(-n)
	return true


## How many soldiers of a class the player may own and field. There is no limit
## on the army as a whole. `beaten` is the campaign level, by default the current one.
func troop_cap(id: String, beaten := -1) -> int:
	var d := UnitFactory.get_data(id)
	if beaten < 0:
		beaten = SaveManager.data.campaign_level
	if beaten < d.unlock_level:
		return 0
	beaten = mini(beaten, GameManager.levels.size())
	var base := d.cap + (beaten - d.unlock_level) / d.cap_every
	return int(ceil(base * (1.0 + UpgradeManager.total("troop_cap")) - 0.001))


## The first level whose victory raises the cap again, or 0 if none does.
func next_cap_level(id: String) -> int:
	for n in range(SaveManager.data.campaign_level + 1, GameManager.levels.size() + 1):
		if troop_cap(id, n) > troop_cap(id):
			return n
	return 0


## How many more could be recruited right now, by cap and by gold. Soldiers above
## the cap (from an older save) are kept, they just have to wait their turn.
func recruitable(id: String) -> int:
	return clampi(troop_cap(id) - reserve(id), 0, gold / unit_cost(id))


func unit_cost(id: String) -> int:
	return maxi(1, int(round(UnitFactory.get_data(id).cost * (1.0 - UpgradeManager.total("discount")))))


func is_unlocked(id: String) -> bool:
	return SaveManager.data.campaign_level >= UnitFactory.get_data(id).unlock_level


func reserve(id: String) -> int:
	return int(SaveManager.data.reserves.get(id, 0))


func change_reserve(id: String, by: int) -> void:
	SaveManager.data.reserves[id] = maxi(0, reserve(id) + by)
	SaveManager.mark_dirty()


func recruit(id: String, n := 1) -> bool:
	if reserve(id) + n > troop_cap(id) or not spend(unit_cost(id) * n):
		return false
	change_reserve(id, n)
	EventManager.army_changed.emit()
	return true


func army_value() -> int:
	var sum := 0
	for id in SaveManager.data.reserves:
		sum += reserve(id) * UnitFactory.get_data(id).cost
	return sum


## Gold earned from a battle, itemised for the results screen.
func compute_reward(kill_value: int, victory: bool, level: Dictionary, first_time: bool) -> Dictionary:
	var bonus: float = DIFFICULTY_BONUS.get(level.get("difficulty", "easy"), 1.0)
	var out := {"kills": int(round(kill_value * 0.3 * bonus)), "victory": 0, "war_chest": 0}
	if victory:
		out.victory = int(round(level.get("reward", 50) * (1.0 if first_time else 0.4)))
		out.war_chest = int(UpgradeManager.total("war_chest"))
	out.total = out.kills + out.victory + out.war_chest
	return out


## Deployed soldiers stay on the barracks roll, so only losses change it.
## `fallen` maps id -> count. Gives back how many of them recovered.
func settle_losses(fallen: Dictionary, victory: bool) -> int:
	var recovered := 0
	var share := minf((RECOVERY_WIN if victory else RECOVERY_LOSS) + UpgradeManager.total("recovery"), 0.95)
	for id in fallen:
		var n := int(ceil(fallen[id] * share))
		change_reserve(id, n - fallen[id])
		recovered += n
	EventManager.army_changed.emit()
	return recovered


## Keeps a losing player in the game: tops gold up until they can field a
## basic army again. Returns the gold granted.
func emergency_levy() -> int:
	var missing := MIN_ARMY_VALUE - army_value() - gold
	if missing <= 0:
		return 0
	add_gold(missing)
	return missing
