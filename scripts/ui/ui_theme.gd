class_name UITheme
extends RefCounted
## One dark military look for every screen, plus small widget helpers.

const BG := Color("212123")
const PANEL := Color("2f2f33f2")
const LINE := Color("45464b")
const KEY := Color("55575d")          # keycap buttons
const TEXT := Color("efeade")
const CREAM := Color("e8e4d6")
const INK := Color("26262a")
const DIM := Color("9c9a92")
const ACCENT := Color("2f86f5")
const GOLD := Color("e9b440")
const DANGER := Color("f2553a")
const GOOD := Color("7cc87f")
static var _fonts := {}
static var _theme: Theme


static func font(weight := 500) -> Font:
	if not _fonts.has(weight):
		var f := SystemFont.new()
		f.font_names = ["DIN Condensed", "Avenir Next Condensed", "Arial Narrow"] if weight >= 800 else ["Avenir Next Condensed", "Arial Narrow", "Helvetica Neue"]
		f.font_weight = weight
		_fonts[weight] = f
	return _fonts[weight]


static func box(bg: Color, border := Color.TRANSPARENT, pad := 10, radius := 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1 if border.a > 0 else 0)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	return s


## A raised key: flat colour with a darker lip that disappears when pressed.
static func keycap(col: Color, pressed := false, pad := 8, rim := Color.TRANSPARENT) -> StyleBoxFlat:
	var s := box(col, Color.TRANSPARENT, pad, 5)
	s.content_margin_left = pad + 4
	s.content_margin_right = pad + 4
	s.border_color = col.darkened(0.38)
	s.border_width_bottom = 1 if pressed else 4
	s.content_margin_top = pad + (2 if pressed else -1)
	s.content_margin_bottom = pad + (-1 if pressed else 2)
	if rim.a > 0.0:
		s.border_color = rim
		s.set_border_width_all(2)
	s.shadow_color = Color(0, 0, 0, 0.28)
	s.shadow_size = 1 if pressed else 3
	s.shadow_offset = Vector2(0, 1 if pressed else 2)
	return s


static func build() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 16
	t.set_stylebox("panel", "PanelContainer", box(PANEL, Color.TRANSPARENT, 14, 9))
	t.set_stylebox("panel", "TooltipPanel", box(Color("18181b"), LINE, 9, 5))
	for type in ["Button", "OptionButton", "CheckBox", "CheckButton"]:
		t.set_color("font_color", type, TEXT)
		t.set_color("font_hover_color", type, Color.WHITE)
		t.set_color("font_pressed_color", type, Color.WHITE)
		t.set_color("font_hover_pressed_color", type, Color.WHITE)
		t.set_color("font_disabled_color", type, Color(DIM, 0.45))
	for type in ["Button", "OptionButton"]:
		t.set_stylebox("normal", type, keycap(KEY))
		t.set_stylebox("hover", type, keycap(KEY.lightened(0.12)))
		t.set_stylebox("pressed", type, keycap(Color("3b3c41"), true, 8, CREAM))
		t.set_stylebox("hover_pressed", type, keycap(Color("46474d"), true, 8, CREAM))
		t.set_stylebox("disabled", type, keycap(Color("37383c")))
		t.set_stylebox("focus", type, StyleBoxEmpty.new())
	t.set_stylebox("panel", "PopupMenu", box(Color("2b2b2f"), LINE, 8))
	t.set_color("font_color", "Label", TEXT)
	var track := box(Color("1a1a1d"), Color.TRANSPARENT, 3, 3)
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", box(CREAM.darkened(0.25), Color.TRANSPARENT, 3, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(CREAM, Color.TRANSPARENT, 3, 3))
	t.set_constant("separation", "HBoxContainer", 8)
	t.set_constant("separation", "VBoxContainer", 8)
	_theme = t
	return t


static func label(text: String, size := 15, color := TEXT, weight := 500) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", font(weight))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Buttons never take keyboard focus, so Space always pauses the battle.
static func button(text: String, on_press: Callable, tip := "", min_width := 0) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.x = min_width
	b.add_theme_font_override("font", font(700))
	b.mouse_entered.connect(func(): grow(b, 1.035))
	b.mouse_exited.connect(func(): grow(b, 1.0))
	b.pressed.connect(func():
		AudioManager.play("click")
		on_press.call())
	return b


## Scales a control about its centre, softly.
static func grow(c: Control, to: float, seconds := 0.1) -> void:
	if not c.is_inside_tree() or (c is Button and c.disabled and to > 1.0):
		return
	c.pivot_offset = c.size / 2
	c.create_tween().tween_property(c, "scale", Vector2.ONE * to, seconds).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## A quick bounce, for things that were just bought or earned.
static func pop(c: Control, delay := 0.0, from := 0.4) -> void:
	c.scale = Vector2.ONE * from
	c.modulate.a = 0.0
	var start := func(): c.pivot_offset = c.size / 2
	var t := c.create_tween()
	t.tween_interval(delay + 0.02)
	t.tween_callback(start)
	t.tween_property(c, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(c, "modulate:a", 1.0, 0.15)


## Slides a control in from an offset. Not for children of containers.
static func slide_in(c: Control, from: Vector2, delay := 0.0) -> void:
	var home := c.position
	c.position = home + from
	c.modulate.a = 0.0
	var t := c.create_tween().set_parallel()
	t.tween_property(c, "position", home, 0.45).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "modulate:a", 1.0, 0.25).set_delay(delay)


## The one button on a screen that matters most: cream with dark text.
static func primary(b: Button, size := 20) -> Button:
	b.add_theme_stylebox_override("normal", keycap(CREAM, false, 10))
	b.add_theme_stylebox_override("hover", keycap(Color("fffbee"), false, 10))
	b.add_theme_stylebox_override("pressed", keycap(CREAM.darkened(0.1), true, 10))
	for key in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(key, INK)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_font_override("font", font(700))
	return b


## A huge title with a solid lower edge, like stamped metal.
static func title(text: String, size := 84, color := CREAM) -> Label:
	var l := label(text, size, color, 800)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_shadow_color", color.darkened(0.45))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", maxi(2, size / 15))
	return l


static func row(children: Array, gap := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in children:
		h.add_child(c)
	return h


static func column(children: Array, gap := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in children:
		v.add_child(c)
	return v


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func panel(child: Control) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_child(child)
	return p


## Dims the screen and centres `child` on it.
static func modal(child: Control) -> ColorRect:
	var shade := ColorRect.new()
	shade.color = Color(0.07, 0.07, 0.08, 0.78)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.add_child(child)
	shade.add_child(c)
	shade.modulate.a = 0.0
	shade.ready.connect(func():
		shade.create_tween().tween_property(shade, "modulate:a", 1.0, 0.18)
		pop(child, 0.0, 0.9))
	return shade


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()
