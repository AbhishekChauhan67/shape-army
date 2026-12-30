class_name PlacementSystem
extends Node2D
## Turns mouse strokes into soldiers. Also draws the deployment zones, the
## formation preview, the selection box and the order icons.

enum Tool { SELECT, SINGLE, BRUSH, LINE, RECT, CIRCLE, FREEHAND, ERASE, STAMP }
const TOOL_NAMES: Array[String] = ["Select", "Single", "Brush", "Line", "Rectangle", "Circle", "Freehand", "Eraser", "Stamp"]
const DENSITY: Array[float] = [22.0, 27.0, 36.0]
const MAX_POINTS := 400
const UNDO_LIMIT := 40

var sim: BattleSim
var ledger: ArmyLedger
var formations: FormationManager
var editable_teams: Array[int] = [0]
var deploying := true

var tool := Tool.LINE
var unit_id := "infantry"
var team := 0
var density := 1
var ranks := 2
var pattern: Dictionary = {}         # what the stamp tool places

var _dragging := false
var _moving := false
var _from := Vector2.ZERO
var _mouse := Vector2.ZERO
var _path := PackedVector2Array()
var _preview: Array = []             # [[id, pos]]
var _stroke: Formation = null        # receives soldiers during a brush stroke
var _undo: Array[Dictionary] = []
var _font: Font


func _ready() -> void:
	_font = UITheme.font(700)


static func zone(t: int) -> Rect2:
	return Rect2(40, 40, 980, 1320) if t == 0 else Rect2(1380, 40, 980, 1320)


# --- Shapes of strokes ------------------------------------------------------

static func line_points(a: Vector2, b: Vector2, gap: float, rows: int) -> PackedVector2Array:
	return path_points(PackedVector2Array([a, b]), gap, rows)


## Even spacing along any path, repeated in parallel ranks.
static func path_points(path: PackedVector2Array, gap: float, rows: int) -> PackedVector2Array:
	var spine := PackedVector2Array()
	var normals := PackedVector2Array()
	if path.is_empty():
		return spine
	if path.size() == 1 or path[0].distance_to(path[-1]) < 1.0 and path.size() == 2:
		spine.append(path[0])
		normals.append(Vector2.LEFT)
	else:
		var carry := 0.0
		for i in path.size() - 1:
			var seg := path[i + 1] - path[i]
			var length := seg.length()
			if length < 0.01:
				continue
			var dir := seg / length
			while carry <= length:
				spine.append(path[i] + dir * carry)
				normals.append(dir.orthogonal())
				carry += gap
			carry -= length
	var out := PackedVector2Array()
	for r in rows:
		for i in spine.size():
			if out.size() < MAX_POINTS:
				out.append(spine[i] + normals[i] * gap * (r - (rows - 1) / 2.0))
	return out


static func rect_points(a: Vector2, b: Vector2, gap: float) -> PackedVector2Array:
	var box := Rect2(a, Vector2.ZERO).expand(b)
	var nx := int(box.size.x / gap) + 1
	var ny := int(box.size.y / gap) + 1
	var start := box.get_center() - Vector2(nx - 1, ny - 1) * gap / 2
	var out := PackedVector2Array()
	for x in nx:
		for y in ny:
			if out.size() < MAX_POINTS:
				out.append(start + Vector2(x, y) * gap)
	return out


static func circle_points(c: Vector2, r: float, gap: float, rows: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in rows:
		var rr := r - k * gap
		if rr < gap * 0.6:
			out.append(c)
			break
		var n := maxi(3, int(TAU * rr / gap))
		for i in n:
			if out.size() < MAX_POINTS:
				out.append(c + Vector2.from_angle(TAU * i / n) * rr)
	return out


# --- Placing ----------------------------------------------------------------

func gap() -> float:
	return maxf(DENSITY[density], UnitFactory.get_data(unit_id).radius * 2.0 + 2.0)


## Drops the spots that are outside the zone, in an obstacle or occupied.
func _usable(list: Array) -> Array:
	var out := []
	var taken := {}
	var z := zone(team)
	for e in list:
		var p: Vector2 = e[1]
		var r := UnitFactory.get_data(e[0]).radius
		if not z.has_point(p) or not sim.is_free(p, r):
			continue
		var ok := true
		for i in sim.grid.query(p, r + 14.0, team):
			if sim.grid.positions[i].distance_to(p) < r + sim.grid.radii[i]:
				ok = false
				break
		if ok:
			# Strokes can cross themselves, so also check this batch.
			var cell := Vector2i(p / 32.0)
			for dx in [-1, 0, 1]:
				for dy in [-1, 0, 1]:
					for q in taken.get(cell + Vector2i(dx, dy), []):
						if p.distance_to(q) < r * 2.0:
							ok = false
			if ok:
				taken.get_or_add(cell, []).append(p)
				out.append(e)
	return out


func _spots(points: PackedVector2Array) -> Array:
	var out := []
	for p in points:
		out.append([unit_id, p])
	return _usable(out)


## Places soldiers, paying for each class. Returns how many were placed.
func place(list: Array, order := Formation.Order.MARCH, into: Formation = null) -> int:
	if list.is_empty():
		return 0
	var by_id := {}
	for e in list:
		by_id.get_or_add(e[0], []).append(e[1])
	var f := into
	var placed := 0
	var short := false
	for id in by_id:
		var n := mini(by_id[id].size(), ledger.affordable(id, team))
		short = short or n < by_id[id].size()
		if n <= 0:
			continue
		var fresh := ledger.pay(id, n)
		if fresh > 0 and not _undo.is_empty():
			var bought: Dictionary = _undo[-1].bought
			bought[id] = bought.get(id, 0) + fresh
		if f == null:
			f = sim.new_formation(team, order)
		for i in n:
			sim.add_unit(id, team, by_id[id][i], f).age = -0.04 * minf(i, 12)      # ranks pop in one by one
		placed += n
	if placed > 0:
		f.capture_slots()
		_after_change()
		AudioManager.play("place", -6)
	if short:
		_explain_shortage(list[0][0])
	return placed


func _explain_shortage(id: String) -> void:
	AudioManager.play("deny", -8)
	var name_ := UnitFactory.get_data(id).display_name
	if ledger.campaign and not EconomyManager.is_unlocked(id):
		EventManager.notice.emit("%s is still locked" % name_)
	elif ledger.room(team, id) <= 0:
		EventManager.notice.emit(cap_reached(id) if ledger.campaign else "Army is full (%d soldiers)" % ledger.caps[team])
	else:
		EventManager.notice.emit("Not enough gold to recruit more")


static func cap_reached(id: String) -> String:
	var next := EconomyManager.next_cap_level(id)
	return "%s cap reached (%d)%s" % [UnitFactory.get_data(id).display_name, EconomyManager.troop_cap(id), ". Beat level %d for more" % next if next > 0 else ""]


func _after_change() -> void:
	sim.grid.rebuild(sim.units)
	EventManager.army_changed.emit()
	queue_redraw()


func remember() -> void:
	_undo.append({"snaps": editable_teams.map(func(t): return sim.snapshot(t)), "bought": {}})
	if _undo.size() > UNDO_LIMIT:
		_undo.pop_front()


## Forgets the last undo step if the action turned out to do nothing.
func _forget_if(nothing: bool) -> void:
	if nothing and not _undo.is_empty():
		_undo.pop_back()


func undo() -> void:
	if _undo.is_empty() or not deploying:
		return
	var step: Dictionary = _undo.pop_back()
	formations.clear()
	for t in editable_teams:
		sim.clear(t)
	for snap in step.snaps:
		sim.restore(snap)
	for id in step.bought:
		ledger.refund(id, step.bought[id])
	_stroke = null
	_after_change()
	AudioManager.play("click")


func forget_undo() -> void:
	_undo.clear()


func clear_team(t: int) -> void:
	if sim.alive[t] == 0:
		return
	remember()
	formations.clear()
	sim.clear(t)
	_stroke = null
	_after_change()


func delete_selected() -> void:
	if formations.selected.is_empty() or not deploying:
		return
	remember()
	var gone := formations.selected.duplicate()
	formations.clear()
	sim.remove_units(gone)
	_after_change()


func set_tool(t: Tool) -> void:
	cancel()
	tool = t
	_stroke = null
	EventManager.tool_changed.emit(t)
	queue_redraw()


func set_unit(id: String) -> void:
	unit_id = id
	_stroke = null
	if tool in [Tool.SELECT, Tool.ERASE, Tool.STAMP]:
		set_tool(Tool.LINE)
	EventManager.unit_type_changed.emit(id)
	queue_redraw()


func stamp(p: Dictionary) -> void:
	if p.is_empty():
		return
	set_tool(Tool.STAMP)
	pattern = p
	formations.clear()


func cancel() -> void:
	_dragging = false
	_moving = false
	_preview.clear()
	_path.clear()
	queue_redraw()


# --- Mouse ------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = _world(event.position)
		if _dragging:
			_drag()
		if _dragging or tool != Tool.SELECT:
			queue_redraw()
	elif event is InputEventMouseButton:
		_mouse = _world(event.position)
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_press(event)
			elif _dragging:
				_release(event)
			queue_redraw()
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_right_click()


func _world(screen: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * screen


func _press(event: InputEventMouseButton) -> void:
	_from = _mouse
	_dragging = true
	_path = PackedVector2Array([_mouse])
	if not deploying or tool == Tool.SELECT:
		_press_select(event)
		return
	match tool:
		Tool.SINGLE:
			remember()
			if _stroke and _stroke.members.is_empty():
				_stroke = null
			var n := place(_usable([[unit_id, _mouse]]), Formation.Order.MARCH, _stroke)
			_forget_if(n == 0)
			if n > 0:
				_stroke = sim.units[-1].formation
			_dragging = false
		Tool.BRUSH:
			remember()
			_stroke = null
			_brush()
		Tool.ERASE:
			remember()
			_erase()
		Tool.STAMP:
			remember()
			_forget_if(place(_usable(_stamp_spots()), pattern.get("order", 1)) == 0)
			_dragging = false
		_:
			_update_preview()


func _press_select(event: InputEventMouseButton) -> void:
	var u := formations.unit_at(_mouse, -1 if editable_teams.size() > 1 else 0)
	if u == null:
		return
	if event.double_click:
		var same: Array[Unit] = sim.units.filter(func(o): return o.team == u.team and o.data == u.data and o.hp > 0.0)
		formations.select(same)
		_dragging = false
	elif event.alt_pressed:
		formations.select([u] as Array[Unit], event.shift_pressed)
	elif not u.selected:
		formations.select(u.formation.members, event.shift_pressed)
	team = u.team
	_moving = deploying and _dragging


func _drag() -> void:
	if _moving or not deploying or tool == Tool.SELECT:
		return
	if _path[-1].distance_to(_mouse) > 4.0:
		_path.append(_mouse)
	match tool:
		Tool.BRUSH:
			_brush()
		Tool.ERASE:
			_erase()
		_:
			_update_preview()


func _release(event: InputEventMouseButton) -> void:
	_dragging = false
	if _moving:
		_moving = false
		var delta := _mouse - _from
		if delta.length() > 4.0:
			remember()
			if formations.move_by(delta, zone(formations.selected[0].team)):
				_after_change()
				AudioManager.play("place", -6)
			else:
				_forget_if(true)
				EventManager.notice.emit("No room there")
				AudioManager.play("deny", -8)
		return
	if not deploying or tool == Tool.SELECT:
		var box := Rect2(_from, Vector2.ZERO).expand(_mouse)
		if box.size.length() > 6.0:
			formations.select(formations.units_in(box, team), event.shift_pressed)
		elif formations.unit_at(_mouse) == null and not event.shift_pressed:
			formations.clear()
		return
	if tool in [Tool.LINE, Tool.RECT, Tool.CIRCLE, Tool.FREEHAND]:
		remember()
		_forget_if(place(_preview) == 0)
		_preview = []
	elif tool in [Tool.BRUSH, Tool.ERASE]:
		_forget_if(_undo[-1].snaps == editable_teams.map(func(t): return sim.snapshot(t)))
	_path.clear()


func _right_click() -> void:
	if _dragging:
		cancel()
		return
	if formations.selected.is_empty():
		if deploying and tool != Tool.SELECT:
			set_tool(Tool.SELECT)
		return
	if deploying:
		remember()
		if formations.move_by(_mouse - formations.centre(), zone(formations.selected[0].team)):
			_after_change()
		else:
			_forget_if(true)
			EventManager.notice.emit("No room there")
	else:
		formations.order(Formation.Order.RETREAT, _mouse)


func _brush() -> void:
	# Soldiers snap to a lattice, so slow and fast strokes look the same.
	var g := gap()
	var reach := ranks * g / 2.0
	var last := _path[-2] if _path.size() > 1 else _mouse
	var seen := {}
	var pts := PackedVector2Array()
	var steps := int(last.distance_to(_mouse) / (g * 0.5)) + 1
	for s in range(1, steps + 1):
		var c := last.lerp(_mouse, s / float(steps))
		var k := int(ceil(reach / g))
		var base := Vector2i((c / g).round())
		for x in range(-k, k + 1):
			for y in range(-k, k + 1):
				var cell := base + Vector2i(x, y)
				var p := Vector2(cell) * g
				if not seen.has(cell) and p.distance_to(c) <= maxf(reach, g * 0.71):
					seen[cell] = true
					pts.append(p)
	var spots := _spots(pts)
	if not spots.is_empty() and place(spots, Formation.Order.MARCH, _stroke) > 0:
		_stroke = sim.units[-1].formation


func _erase() -> void:
	var gone: Array[Unit] = []
	for t in editable_teams:
		for i in sim.grid.query(_mouse, 14.0 + ranks * 8.0, t):
			gone.append(sim.units[i])
	if not gone.is_empty():
		formations.clear()
		sim.remove_units(gone)
		_after_change()


func _update_preview() -> void:
	var pts := PackedVector2Array()
	match tool:
		Tool.LINE:
			pts = line_points(_from, _mouse, gap(), ranks)
		Tool.RECT:
			pts = rect_points(_from, _mouse, gap())
		Tool.CIRCLE:
			pts = circle_points(_from, _from.distance_to(_mouse), gap(), ranks)
		Tool.FREEHAND:
			pts = path_points(_path, gap(), ranks)
	_preview = _spots(pts)


func _stamp_spots() -> Array:
	var flip := 1.0 if team == 0 else -1.0
	var out := []
	for e in pattern.get("units", []):
		out.append([e[0], _mouse + Vector2(e[1] * flip, e[2])])
	return out


# --- Drawing ----------------------------------------------------------------

func _draw() -> void:
	if deploying:
		for t in editable_teams:
			var c := UnitRenderer.TEAM_COLORS[t]
			draw_rect(zone(t), Color(c, 0.07 if t == team else 0.03))
			draw_rect(zone(t), Color(c, 0.6 if t == team else 0.25), false, 2.0)
	_draw_orders()
	if deploying and _moving:
		var delta := _mouse - _from
		var ok := formations.can_move(delta, zone(team))
		for u in formations.selected:
			_ghost(u.data, u.pos + delta, Color(0.6, 1, 0.7, 0.6) if ok else Color(1, 0.3, 0.3, 0.6))
	elif deploying and tool == Tool.STAMP:
		_draw_ghosts(_usable(_stamp_spots()))
	elif deploying and _dragging and not _preview.is_empty():
		_draw_ghosts(_preview)
	elif _dragging and (tool == Tool.SELECT or not deploying):
		var box := Rect2(_from, Vector2.ZERO).expand(_mouse)
		draw_rect(box, Color(1, 0.95, 0.55, 0.12))
		draw_rect(box, Color(1, 0.95, 0.55, 0.9), false, 1.5)
	elif deploying and tool == Tool.ERASE:
		draw_arc(_mouse, 14.0 + ranks * 8.0, 0, TAU, 32, Color(1, 0.4, 0.3, 0.9), 2.0, true)
	elif deploying and tool == Tool.BRUSH:
		draw_arc(_mouse, maxf(ranks * gap() / 2.0, 10.0), 0, TAU, 32, Color(1, 1, 1, 0.6), 1.5, true)


func _draw_ghosts(list: Array) -> void:
	var left := {}
	var cost := 0
	var spare := {}
	for e in list:
		var id: String = e[0]
		if not left.has(id):
			left[id] = ledger.affordable(id, team)
			spare[id] = ledger.in_reserve(id) if ledger.campaign else 0
		left[id] -= 1
		spare[id] -= 1
		if ledger.campaign and spare[id] < 0 and left[id] >= 0:
			cost += EconomyManager.unit_cost(id)
		_ghost(UnitFactory.get_data(id), e[1], Color(UnitRenderer.TEAM_COLORS[team].lightened(0.4), 0.6) if left[id] >= 0 else Color(1, 0.25, 0.25, 0.45))
	if not list.is_empty():
		var text := str(list.size()) + ("   -%d gold" % cost if cost > 0 else "")
		var z := get_viewport().get_canvas_transform().get_scale().x
		draw_set_transform(_mouse + Vector2(18, -16) / z, 0, Vector2.ONE / z)
		draw_string_outline(_font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 6, Color(0, 0, 0, 0.8))
		draw_string(_font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 0.9, 0.5))
		draw_set_transform(Vector2.ZERO)


func _ghost(d: UnitData, p: Vector2, c: Color) -> void:
	draw_set_transform(p, 0.0 if team == 0 else PI)
	draw_colored_polygon(ShapeLib.points(d.shape, d.radius), c)
	draw_set_transform(Vector2.ZERO)


## An order badge above every formation you control.
func _draw_orders() -> void:
	var z := get_viewport().get_canvas_transform().get_scale().x
	for f in sim.formations:
		if f.alive == 0 or not editable_teams.has(f.team):
			continue
		var chosen := false
		var top := INF
		var x := 0.0
		for u in f.members:
			if u.hp > 0.0:
				chosen = chosen or u.selected
				top = minf(top, u.pos.y)
				x += u.pos.x
		if not chosen and (not deploying or f.members.size() < 3):
			continue
		draw_set_transform(Vector2(x / f.alive, top - 30.0 / z - 8.0), 0, Vector2.ONE / z)
		draw_circle(Vector2.ZERO, 12, Color(0.07, 0.09, 0.12, 0.9 if chosen else 0.55), true, -1, true)
		OrderIcon.paint(self, f.order, Color(1, 0.93, 0.55) if chosen else Color(1, 1, 1, 0.7), 7.0)
	draw_set_transform(Vector2.ZERO)
