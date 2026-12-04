class_name VirtualThumbstick
extends Node2D
## Independent multi-touch analog thumbstick (supports simultaneous 10-point Android touch).
## Works accurately at any custom Edit UI scale, position, or rotation:
## - Hit testing uses local coordinates
## - Output vector stays smoothly screen-aligned while the knob visually tracks your finger

signal vector_changed(value: Vector2)

@export var stick_label: String = "L"
@export var outer_radius: float = 64.0
@export var knob_radius: float = 26.0
@export var max_travel: float = 44.0
@export var deadzone: float = 0.14
@export var accent_color: Color = Color(0.44, 0.88, 1.0, 1.0)

var active_finger: int = -1
var value: Vector2 = Vector2.ZERO

var _knob_local_pos: Vector2 = Vector2.ZERO
var _press_alpha: float = 0.0


func _process(delta: float) -> void:
	var target_alpha := 1.0 if active_finger != -1 else 0.0
	_press_alpha = lerpf(_press_alpha, target_alpha, minf(1.0, delta * 16.0))
	if active_finger == -1:
		_knob_local_pos = _knob_local_pos.lerp(Vector2.ZERO, minf(1.0, delta * 18.0))
	queue_redraw()


func hit_test(screen_pos: Vector2) -> bool:
	var local_pt := to_local(screen_pos)
	return local_pt.length() <= outer_radius * 1.18


func begin_touch(finger_index: int, screen_pos: Vector2) -> void:
	active_finger = finger_index
	_update_from_screen_pos(screen_pos)


func update_drag(finger_index: int, screen_pos: Vector2) -> void:
	if finger_index != active_finger:
		return
	_update_from_screen_pos(screen_pos)


func end_touch(finger_index: int) -> void:
	if finger_index != active_finger:
		return
	release()


func release() -> void:
	active_finger = -1
	if value != Vector2.ZERO:
		value = Vector2.ZERO
		vector_changed.emit(value)
	queue_redraw()


func _update_from_screen_pos(screen_pos: Vector2) -> void:
	# Keep screen-space analog direction intuitive even if the player rotated the HUD widget
	var world_scale := maxf(0.25, global_scale.x)
	var max_world_travel := max_travel * world_scale
	var delta_screen := screen_pos - global_position
	var clamped_screen := delta_screen.limit_length(max_world_travel)

	# Visual knob sits directly under the player's finger in local coordinates
	_knob_local_pos = to_local(global_position + clamped_screen)

	var raw_vec := clamped_screen / max_world_travel
	var mag := raw_vec.length()
	if mag < deadzone:
		value = Vector2.ZERO
	else:
		var scaled_mag := clampf((mag - deadzone) / (1.0 - deadzone), 0.0, 1.0)
		value = raw_vec.normalized() * scaled_mag

	vector_changed.emit(value)
	queue_redraw()


func _draw() -> void:
	var ring_alpha := lerpf(0.46, 0.92, _press_alpha)
	var base_fill := Color(0.06, 0.08, 0.14, lerpf(0.44, 0.62, _press_alpha))
	var ring_col := Color(accent_color.r, accent_color.g, accent_color.b, ring_alpha)

	# Outer dish & crisp rim
	draw_circle(Vector2.ZERO, outer_radius, base_fill)
	draw_arc(Vector2.ZERO, outer_radius, 0.0, TAU, 48, ring_col, 2.5, true)
	draw_arc(Vector2.ZERO, outer_radius - 8.0, 0.0, TAU, 40, Color(0.55, 0.68, 0.85, 0.18), 1.2, true)

	# Subtle cardinal directional tick marks
	var tick_col := Color(0.72, 0.82, 0.94, 0.34)
	for dir in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		draw_line(dir * (outer_radius - 11.0), dir * (outer_radius - 4.0), tick_col, 2.0, true)

	# Directional glow arc when tilted
	if _knob_local_pos.length() > 6.0:
		var local_angle := _knob_local_pos.angle()
		draw_arc(Vector2.ZERO, outer_radius - 2.0, local_angle - 0.55, local_angle + 0.55, 16, accent_color, 4.0, true)

	# Tactile thumb knob
	var knob_fill := Color(0.14, 0.18, 0.28, lerpf(0.82, 0.95, _press_alpha))
	draw_circle(_knob_local_pos + Vector2(0.0, 2.0), knob_radius, Color(0.0, 0.0, 0.0, 0.32))
	draw_circle(_knob_local_pos, knob_radius, knob_fill)
	draw_arc(_knob_local_pos, knob_radius, 0.0, TAU, 32, ring_col, 2.5, true)
	draw_circle(_knob_local_pos, knob_radius * 0.45, Color(accent_color.r, accent_color.g, accent_color.b, lerpf(0.20, 0.42, _press_alpha)))

	# Subtle center letter ("L" / "R")
	var font := ThemeDB.fallback_font
	if font != null and not stick_label.is_empty():
		var font_size := 15
		var text_size := font.get_string_size(stick_label, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
		var text_pos := _knob_local_pos + Vector2(-text_size.x * 0.5, text_size.y * 0.32)
		draw_string(font, text_pos, stick_label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.92, 0.96, 1.0, 0.9))
