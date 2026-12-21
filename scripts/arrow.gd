extends Node2D
## An archer's arrow: flies to its target and deals damage on hit.

const SPEED := 400.0

var target = null
var damage := 0.0


func _process(delta: float) -> void:
	if not is_instance_valid(target) or target.hp <= 0:
		queue_free()
		return
	var to_target = target.position - position
	if to_target.length() < 8.0:
		target.take_damage(damage)
		queue_free()
		return
	rotation = to_target.angle()
	position += to_target.normalized() * SPEED * delta


func _draw() -> void:
	draw_line(Vector2(-6, 0), Vector2(6, 0), Color(1.0, 0.9, 0.5), 2.0)
