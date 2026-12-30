class_name UnitPanel
extends PanelContainer
## Side panel: the selected soldiers, their stats, their order, and what can
## be done with them.

var field: Battlefield
var _title: Label
var _icon_slot: HBoxContainer
var _stats: Label
var _special: Label
var _orders: Array[Button] = []
var _deploy_row: Control
var _shown_for := ""


func setup(b: Battlefield) -> void:
	field = b
	custom_minimum_size.x = 236
	_title = UITheme.label("", 18, UITheme.TEXT, 700)
	_icon_slot = UITheme.row([], 0)
	_stats = UITheme.label("", 14, UITheme.DIM)
	_special = UITheme.label("", 13, UITheme.GOLD)
	_special.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_special.custom_minimum_size.x = 210
	var orders := UITheme.column([], 4)
	var tips := ["Defend this position (H)", "Advance in formation (M)", "Rush the enemy (C)", "Fall back to your edge, or right-click a point (R)", "Follow the nearest commander (G)"]
	for o in 5:
		var btn := UITheme.button("      " + Formation.ORDER_NAMES[o].capitalize(), field.give_order.bind(o), tips[o])
		btn.toggle_mode = true
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var icon := OrderIcon.new(o)
		icon.position = Vector2(5, 5)
		btn.add_child(icon)
		_orders.append(btn)
		orders.add_child(btn)
	_deploy_row = UITheme.column([
		UITheme.row([
			UITheme.button("Copy", field.copy_selection, "Copy this formation (Cmd+C)", 66),
			UITheme.button("Save", field.save_selection, "Keep this formation for later battles (Cmd+S)", 66),
			UITheme.button("Remove", field.placement.delete_selected, "Take these soldiers off the field (Delete)", 66)], 6),
	])
	add_child(UITheme.column([UITheme.row([_icon_slot, _title]), _stats, _special, UITheme.label("ORDERS", 12, UITheme.DIM, 700), orders, _deploy_row]))
	EventManager.selection_changed.connect(func(_u): refresh())
	refresh()


func refresh() -> void:
	var list := field.formations.selected
	visible = not list.is_empty()
	if not visible:
		return
	var counts := {}
	var hp := 0.0
	var top := 0.0
	var orders := {}
	for u in list:
		counts[u.data.id] = counts.get(u.data.id, 0) + 1
		hp += u.hp
		top += u.max_hp
		orders[u.formation.order] = true
	var ids := counts.keys()
	if str(ids) != _shown_for:
		_shown_for = str(ids)
		UITheme.clear(_icon_slot)
		for id in ids:
			_icon_slot.add_child(ShapeIcon.new(id, 34.0 if ids.size() < 3 else 22.0, UnitRenderer.TEAM_COLORS[list[0].team]))
	if ids.size() == 1:
		var u := list[0]
		_title.text = "%s x%d" % [u.data.display_name, list.size()]
		_stats.text = "%s\nHealth  %d / %d avg\nDamage  %.0f every %.1fs\nRange  %.0f     Speed  %.0f" % [
			u.data.role, hp / list.size(), u.max_hp, u.damage, u.cooldown, u.attack_range, u.speed]
		_special.text = u.data.description
	else:
		_title.text = "%d soldiers" % list.size()
		_stats.text = "\n".join(ids.map(func(id): return "%d  %s" % [counts[id], UnitFactory.get_data(id).display_name])) + "\nHealth  %d%%" % int(hp / maxf(top, 1.0) * 100)
		_special.text = ""
	for o in 5:
		_orders[o].set_pressed_no_signal(orders.has(o))
	_deploy_row.visible = field.phase == Battlefield.Phase.DEPLOY
	reset_size()
