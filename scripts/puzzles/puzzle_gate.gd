class_name PuzzleGate
extends StaticBody2D
## Sliding stone/iron barrier gate opened by a linked PuzzlePlate.
## Slides smoothly upward along open_offset when activated.

@export var gate_size: Vector2 = Vector2(22.0, 56.0)
@export var open_offset: Vector2 = Vector2(0.0, -56.0)
@export var slide_speed: float = 5.5
@export var accent_color: Color = Color(0.98, 0.66, 0.24, 1.0)

var is_open: bool = false
var _closed_pos: Vector2 = Vector2.ZERO
var _open_blend: float = 0.0


func _ready() -> void:
	_closed_pos = position
	collision_layer = 1 # World solid barrier
	collision_mask = 0
	var shape_node := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape_node != null and shape_node.shape is RectangleShape2D:
		gate_size = (shape_node.shape as RectangleShape2D).size


func set_open(open_state: bool) -> void:
	is_open = open_state


func _physics_process(delta: float) -> void:
	var target := 1.0 if is_open else 0.0
	if not is_equal_approx(_open_blend, target):
		_open_blend = move_toward(_open_blend, target, slide_speed * delta)
		position = _closed_pos + open_offset * _open_blend
		queue_redraw()


func _draw() -> void:
	var rect := Rect2(-gate_size * 0.5, gate_size)
	draw_rect(rect, Color(0.16, 0.18, 0.25, 1.0))
	draw_rect(rect, accent_color if is_open else Color(0.45, 0.50, 0.62, 0.9), false, 2.0)

	# Runic vertical energy strip matching linked plate color
	var rune_alpha := 0.95 if is_open else 0.42
	var rune_col := Color(accent_color.r, accent_color.g, accent_color.b, rune_alpha)
	draw_line(Vector2(0.0, -gate_size.y * 0.36), Vector2(0.0, gate_size.y * 0.36), rune_col, 3.0, true)
	draw_circle(Vector2.ZERO, 4.0, rune_col)
