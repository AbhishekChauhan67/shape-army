class_name OrderIcon
extends Control
## The five order symbols, used on the map and on the buttons.

var order := 0


func _init(o := 0) -> void:
	order = o
	custom_minimum_size = Vector2(24, 24)
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	draw_set_transform(size / 2)
	paint(self, order, Color(0.94, 0.92, 0.87), 8.0)


## Draws at the canvas item's current origin; `r` is half the icon's size.
static func paint(on: CanvasItem, o: int, c: Color, r: float) -> void:
	match o:
		Formation.Order.HOLD:      # shield
			on.draw_colored_polygon([Vector2(-r * .8, -r * .8), Vector2(r * .8, -r * .8), Vector2(r * .7, r * .2), Vector2(0, r), Vector2(-r * .7, r * .2)], c)
		Formation.Order.MARCH:     # arrow
			on.draw_colored_polygon([Vector2(r, 0), Vector2(0, r * .8), Vector2(0, r * .3), Vector2(-r, r * .3), Vector2(-r, -r * .3), Vector2(0, -r * .3), Vector2(0, -r * .8)], c)
		Formation.Order.CHARGE:    # double chevron
			for x in [-r * .9, 0.0]:
				on.draw_colored_polygon([Vector2(x, -r * .8), Vector2(x + r * .9, 0), Vector2(x, r * .8), Vector2(x + r * .25, 0)], c)
		Formation.Order.RETREAT:   # arrow back
			on.draw_colored_polygon([Vector2(-r, 0), Vector2(0, r * .8), Vector2(0, r * .3), Vector2(r, r * .3), Vector2(r, -r * .3), Vector2(0, -r * .3), Vector2(0, -r * .8)], c)
		Formation.Order.FOLLOW:    # star
			on.draw_colored_polygon(ShapeLib.points("star", r * .85), c)
