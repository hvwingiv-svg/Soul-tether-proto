class_name CoopCamera2D
extends Camera2D
## Camera supporting both:
## - Single-Active Focus Mode (Solo Switch & Online Co-op): smoothly tracks whichever character
##   you are controlling, allowing Muscle & Healer to split up across huge distances/puzzles freely.
## - Dual-Framing Mode (Optional 2P Local Co-op): smoothly frames both characters with dynamic zoom.

@export var target_a_path: NodePath
@export var target_b_path: NodePath

@export_group("Framing & Zoom")
@export var follow_speed: float = 8.0
@export var zoom_speed: float = 4.5
@export var solo_zoom: float = 1.0
@export var min_zoom: float = 0.62
@export var max_zoom: float = 1.05
@export var padding_x: float = 340.0
@export var padding_y: float = 240.0
@export var vertical_offset: float = -48.0

@export_group("Heavy Impact Shake")
@export var max_shake_offset: float = 10.0
@export var trauma_decay: float = 2.8

var target_a: CharacterController = null
var target_b: CharacterController = null
var focus_target: CharacterController = null
var frame_both: bool = false

var _trauma: float = 0.0


func _ready() -> void:
	if not target_a_path.is_empty():
		target_a = get_node_or_null(target_a_path) as CharacterController
	if not target_b_path.is_empty():
		target_b = get_node_or_null(target_b_path) as CharacterController


func bind_targets(a: CharacterController, b: CharacterController) -> void:
	target_a = a
	target_b = b
	focus_target = a
	if focus_target != null:
		global_position = focus_target.global_position + Vector2(0.0, vertical_offset)


func set_solo_focus(active_character: CharacterController) -> void:
	frame_both = false
	focus_target = active_character


func set_dual_framing() -> void:
	frame_both = true


func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


func _process(delta: float) -> void:
	var right_stick_peek := InputManager.touch_aim_vector * 96.0
	var desired_pos := global_position
	var target_zoom_scalar := solo_zoom

	if frame_both and target_a != null and target_b != null:
		var midpoint := (target_a.global_position + target_b.global_position) * 0.5
		var avg_vel := (target_a.velocity + target_b.velocity) * 0.5
		var lookahead := Vector2(clampf(avg_vel.x * 0.14, -64.0, 64.0), clampf(avg_vel.y * 0.06, -32.0, 32.0))
		desired_pos = midpoint + Vector2(0.0, vertical_offset) + lookahead + right_stick_peek

		var viewport_size := get_viewport_rect().size
		var span_x := absf(target_a.global_position.x - target_b.global_position.x) + padding_x * 2.0
		var span_y := absf(target_a.global_position.y - target_b.global_position.y) + padding_y * 2.0
		var zoom_x := viewport_size.x / maxf(1.0, span_x)
		var zoom_y := viewport_size.y / maxf(1.0, span_y)
		target_zoom_scalar = clampf(minf(zoom_x, zoom_y), min_zoom, max_zoom)
	elif focus_target != null:
		var lookahead := Vector2(
			clampf(focus_target.velocity.x * 0.16, -72.0, 72.0),
			clampf(focus_target.velocity.y * 0.05, -28.0, 28.0)
		)
		desired_pos = focus_target.global_position + Vector2(0.0, vertical_offset) + lookahead + right_stick_peek
		target_zoom_scalar = solo_zoom

	var pos_alpha := 1.0 - exp(-follow_speed * delta)
	global_position = global_position.lerp(desired_pos, pos_alpha)

	var zoom_alpha := 1.0 - exp(-zoom_speed * delta)
	zoom = zoom.lerp(Vector2(target_zoom_scalar, target_zoom_scalar), zoom_alpha)

	# Decay heavy-landing micro-shake
	if _trauma > 0.0:
		_trauma = maxf(0.0, _trauma - trauma_decay * delta)
		var shake := _trauma * _trauma * max_shake_offset
		offset = Vector2(randf_range(-shake, shake), randf_range(-shake, shake))
	else:
		offset = Vector2.ZERO
