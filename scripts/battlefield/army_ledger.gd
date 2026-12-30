class_name ArmyLedger
extends RefCounted
## Answers "may I place this soldier?" In the campaign soldiers come from the
## barracks first and are then recruited with gold, up to the troop cap of their
## class. Elsewhere they are free and only the army size is limited.

var sim: BattleSim
var campaign := false
var caps: Array[int] = [250, 250]


func room(team: int, id: String) -> int:
	if campaign:
		return maxi(0, EconomyManager.troop_cap(id) - sim.count_by_type(team).get(id, 0))
	return maxi(0, caps[team] - sim.alive[team])


## Soldiers of a class in the barracks who are not on the field yet.
func in_reserve(id: String) -> int:
	return maxi(0, EconomyManager.reserve(id) - sim.count_by_type(0).get(id, 0))


func affordable(id: String, team: int) -> int:
	if not campaign:
		return room(team, id)
	if not EconomyManager.is_unlocked(id):
		return 0
	return mini(room(team, id), in_reserve(id) + EconomyManager.recruitable(id))


## Pays for `n` soldiers. Returns how many were newly recruited.
func pay(id: String, n: int) -> int:
	if not campaign:
		return 0
	var fresh := maxi(0, n - in_reserve(id))
	if fresh > 0:
		EconomyManager.recruit(id, fresh)
	return fresh


func refund(id: String, fresh: int) -> void:
	EconomyManager.change_reserve(id, -fresh)
	EconomyManager.add_gold(fresh * EconomyManager.unit_cost(id))
