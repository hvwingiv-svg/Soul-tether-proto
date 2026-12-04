@tool
class_name GymPlatform
extends StaticBody2D
## Auto-rendered prototype platform driven directly by its child CollisionShape2D's RectangleShape2D.
## Resizing the collision rectangle in the Godot editor immediately updates the visual stone/beam.

@export var is_one_way: bool = false:
	set(value):
		is_one_way = value
		queue_redraw()


func _ready() -> void:
	queue_redraw()


func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		queue_redraw()


func _draw() -> void:
	var shape_node := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape_node == null or not (shape_node.shape is RectangleShape2D):
		return

	var rect_shape := shape_node.shape as RectangleShape2D
	var sz := rect_shape.size
	var top_left := shape_node.position - sz * 0.5
	var rect := Rect2(top_left, sz)

	if is_one_way:
		# Sleek luminous cyan-slate one-way beam
		draw_rect(rect, Color(0.16, 0.28, 0.38, 0.92))
		draw_rect(Rect2(top_left, Vector2(sz.x, 3.5)), Color(0.48, 0.88, 1.0, 0.95))
		draw_rect(Rect2(top_left + Vector2(0.0, sz.y - 2.0), Vector2(sz.x, 2.0)), Color(0.10, 0.16, 0.24, 0.8))
	else:
		# Dark carved stone block with readable top trim
		draw_rect(rect, Color(0.13, 0.15, 0.21, 1.0))
		draw_rect(Rect2(top_left, Vector2(sz.x, 5.0)), Color(0.32, 0.37, 0.48, 1.0))
		draw_rect(rect, Color(0.22, 0.26, 0.36, 0.7), false, 1.5)
