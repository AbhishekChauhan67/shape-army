class_name ShapeIcon
extends Control
## A class's shape as a UI icon.

var id := "infantry"
var color := UnitRenderer.TEAM_COLORS[0]


func _init(p_id := "infantry", px := 36.0, p_color := UnitRenderer.TEAM_COLORS[0]) -> void:
	id = p_id
	color = p_color
	custom_minimum_size = Vector2(px, px)
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	var d := UnitFactory.get_data(id)
	var r := minf(size.x, size.y) * 0.36
	draw_set_transform(size / 2, -PI / 2 if d.shape in ["triangle", "star", "pentagon", "kite", "chevron", "leaf", "trapezoid"] else 0.0)
	draw_colored_polygon(ShapeLib.points(d.shape, r), color.darkened(0.35))
	draw_colored_polygon(ShapeLib.inset(ShapeLib.points(d.shape, r), r * 0.13), color)
