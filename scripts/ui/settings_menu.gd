class_name SettingsMenu
extends RefCounted
## Settings dialog, opened from the main menu and during battles.

const RESOLUTIONS := ["1024x640", "1280x800", "1440x900", "1680x1050", "1920x1200"]


static func create() -> Control:
	var s: Dictionary = SaveManager.data.settings
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 12)
	var changed := func(key: String, value: Variant):
		s[key] = value
		SaveManager.mark_dirty()
		EventManager.settings_changed.emit()

	var add := func(text: String, c: Control):
		grid.add_child(UITheme.label(text, 15, UITheme.DIM))
		c.custom_minimum_size.x = 230
		c.focus_mode = Control.FOCUS_NONE
		grid.add_child(c)

	var pick := func(options: Array, values: Array, key: String, then: Callable) -> OptionButton:
		var o := OptionButton.new()
		for t in options:
			o.add_item(t)
		o.select(maxi(values.find(s[key]), 0))
		o.item_selected.connect(func(i):
			changed.call(key, values[i])
			then.call())
		return o
	var nothing := func(): pass

	add.call("Window size", pick.call(RESOLUTIONS, RESOLUTIONS, "resolution", GameManager.apply_display_settings))
	add.call("Display", pick.call(["Windowed", "Fullscreen"], [false, true], "fullscreen", GameManager.apply_display_settings))
	for v in [["Master volume", "master"], ["Music volume", "music"], ["Effects volume", "sfx"]]:
		var h := HSlider.new()
		h.max_value = 1.0
		h.step = 0.05
		h.value = s[v[1]]
		h.value_changed.connect(func(x): changed.call(v[1], x))
		h.drag_ended.connect(func(_c): AudioManager.play("melee"))
		add.call(v[0], h)
	add.call("Graphics", pick.call(["Low", "Medium", "High"], [0, 1, 2], "quality", nothing))
	add.call("Maximum soldiers", pick.call(["200", "300", "500", "800"], [200, 300, 500, 800], "max_units", nothing))
	add.call("FPS counter", pick.call(["Off", "On"], [false, true], "show_fps", nothing))

	var col := UITheme.column([UITheme.label("Settings", 26, UITheme.TEXT, 700), grid], 18)
	var modal := UITheme.modal(UITheme.panel(col))
	var reset := UITheme.button("Reset progress", func(): pass, "Erases gold, army, upgrades and campaign progress")
	reset.add_theme_color_override("font_color", UITheme.DANGER)
	var armed := [false]
	reset.pressed.connect(func():
		if not armed[0]:
			armed[0] = true
			reset.text = "Press again to erase everything"
			return
		SaveManager.reset_progress()
		modal.queue_free()
		GameManager.go("menu"))
	var save := UITheme.button("Save now", func(): pass, "The game also saves by itself")
	save.pressed.connect(func(): save.text = "Saved" if SaveManager.save_game() else "Could not save")
	col.add_child(UITheme.row([reset, save, UITheme.spacer(), UITheme.primary(UITheme.button("Done", func():
		SaveManager.save_game()
		modal.queue_free(), "", 110))]))
	return modal
