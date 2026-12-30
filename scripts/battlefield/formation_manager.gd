class_name FormationManager
extends RefCounted
## Selecting soldiers, and everything you can do with a selection:
## orders, moving, copying and saving formations.

var sim: BattleSim
var selected: Array[Unit] = []
var clipboard: Dictionary = {}      # {units: [[id, dx, dy]], order}


func select(list: Array[Unit], add := false) -> void:
	if not add:
		for u in selected:
			u.selected = false
		selected.clear()
	for u in list:
		if not u.selected and u.hp > 0.0:
			u.selected = true
			selected.append(u)
	EventManager.selection_changed.emit(selected)


func clear() -> void:
	select([] as Array[Unit])


## Drops the dead from the selection.
func prune() -> void:
	var n := selected.size()
	selected = selected.filter(func(u): return u.hp > 0.0 and u.formation != null)
	if selected.size() != n:
		EventManager.selection_changed.emit(selected)


func unit_at(p: Vector2, team := -1) -> Unit:
	var best: Unit = null
	var best_d := INF
	for u in sim.units:
		if u.hp > 0.0 and (team == -1 or u.team == team):
			var d := u.pos.distance_to(p)
			if d < u.radius + 7.0 and d < best_d:
				best_d = d
				best = u
	return best


func units_in(box: Rect2, team: int) -> Array[Unit]:
	return sim.units.filter(func(u): return u.team == team and u.hp > 0.0 and box.has_point(u.pos))


## The selection as whole formations. A partly selected formation is split,
## so an order reaches exactly the soldiers that are highlighted.
func _as_formations() -> Array[Formation]:
	var groups := {}
	for u in selected:
		if u.hp > 0.0:
			if not groups.has(u.formation):
				groups[u.formation] = [] as Array[Unit]
			groups[u.formation].append(u)
	var out: Array[Formation] = []
	for f in groups:
		var living: int = f.members.filter(func(m): return m.hp > 0.0).size()
		out.append(f if groups[f].size() == living else sim.split(groups[f]))
	return out


func order(o: Formation.Order, point := Vector2.INF) -> void:
	for f in _as_formations():
		var to := point
		if o == Formation.Order.RETREAT and point == Vector2.INF:
			f.refresh()
			to = Vector2(120.0 if f.team == 0 else BattleSim.SIZE.x - 120.0, f.centroid.y)
		f.set_order(o, sim.terrain.open_pos(to))
	EventManager.selection_changed.emit(selected)


## Moves the selection while deploying. Refuses if anybody would end up
## outside the zone, in an obstacle or on top of somebody else.
func move_by(delta: Vector2, zone: Rect2) -> bool:
	if not can_move(delta, zone):
		return false
	var fs := _as_formations()
	for u in selected:
		u.pos += delta
		u.prev_pos = u.pos
	for f in fs:
		f.capture_slots()
	return true


func can_move(delta: Vector2, zone: Rect2) -> bool:
	for u in selected:
		var p := u.pos + delta
		if not zone.has_point(p) or not sim.is_free(p, u.radius):
			return false
		for i in sim.grid.query(p, u.radius + 14.0, u.team):
			var other := sim.units[i]
			if not other.selected and other.pos.distance_to(p) < u.radius + other.radius:
				return false
	return true


func centre() -> Vector2:
	var sum := Vector2.ZERO
	for u in selected:
		sum += u.pos
	return sum / maxi(selected.size(), 1)


## The selection as a reusable pattern, stored relative to its centre and
## facing right, so it can be stamped down for either team.
func to_pattern() -> Dictionary:
	if selected.is_empty():
		return {}
	var c := centre()
	var flip := 1.0 if selected[0].team == 0 else -1.0
	var list := []
	for u in selected:
		list.append([u.data.id, snappedf((u.pos.x - c.x) * flip, 0.1), snappedf(u.pos.y - c.y, 0.1)])
	return {"units": list, "order": int(selected[0].formation.order)}


func copy() -> bool:
	clipboard = to_pattern()
	return not clipboard.is_empty()


func save_selection() -> String:
	var p := to_pattern()
	var saved: Array = SaveManager.data.formations
	if p.is_empty() or saved.size() >= SaveManager.MAX_FORMATIONS:
		return ""
	var counts := {}
	for e in p.units:
		counts[e[0]] = counts.get(e[0], 0) + 1
	var top: String = counts.keys()[0]
	for id in counts:
		if counts[id] > counts[top]:
			top = id
	var label := UnitFactory.get_data(top).display_name if counts.size() == 1 else "Mixed"
	p.name = "%s x%d (%d)" % [label, p.units.size(), saved.size() + 1]
	saved.append(p)
	SaveManager.save_game()
	return p.name
