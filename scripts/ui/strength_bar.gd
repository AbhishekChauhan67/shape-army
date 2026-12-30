class_name StrengthBar
extends Control
## Tug of war between the two armies, by health left.

var share := 0.5
var _shown := 0.5


func _init() -> void:
	custom_minimum_size = Vector2(380, 12)
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if absf(_shown - share) > 0.0005:
		_shown = lerpf(_shown, share, 1.0 - exp(-6.0 * delta))
		queue_redraw()


func _draw() -> void:
	var x := size.x * _shown
	draw_style_box(UITheme.box(UnitRenderer.TEAM_COLORS[1], Color.TRANSPARENT, 0, 5), Rect2(Vector2.ZERO, size))
	draw_style_box(UITheme.box(UnitRenderer.TEAM_COLORS[0], Color.TRANSPARENT, 0, 5), Rect2(0, 0, x, size.y))
	draw_rect(Rect2(x - 2, -4, 4, size.y + 8), UITheme.CREAM)
