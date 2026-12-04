class_name VirtualButton
extends Node2D
## Independent multi-touch virtual action button (A, B, X, Y, L1, R1, or quick utility buttons).
## Tracks its own finger_index so up to 10 touches can press multiple buttons & sticks simultaneously.

signal button_down(action_name: StringName)
signal button_up(action_name: StringName)

@export var button_label: String = "A"
@export var sub_label: String = ""
@export var action_name: StringName = &""
@export var radius: float = 34.0
@export var is_pill: bool = false
@export var pill_half_size: Vector2 = Vector2(44.0, 22.0)
@export var accent_color: Color = Color(0.45, 0.92, 0.74, 1.0)
@export var trigger_input_action: bool = true

var active_finger: int = -1
var is_pressed: bool = false

var _press_blend: float = 0.0


func _process(delta: float) -> void:
	var target := 1.0 if is_pressed else 0.0
	_press_blend = lerpf(_press_blend, target, minf(1.0, delta * 22.0))
	queue_redraw()


func hit_test(screen_pos: Vector2) -> bool:
	var local_pt := to_local(screen_pos)
	if is_pill:
		var padded := pill_half_size + Vector2(8.0, 8.0)
		return Rect2(-padded, padded * 2.0).has_point(local_pt)
	return local_pt.length() <= radius * 1.15


func begin_touch(finger_index: int) -> void:
	if active_finger != -1:
		return
	active_finger = finger_index
	is_pressed = true
	if trigger_input_action and not action_name.is_empty():
		InputManager.set_touch_button_state(action_name, true)
	button_down.emit(action_name)
	queue_redraw()


func end_touch(finger_index: int) -> void:
	if finger_index != active_finger:
		return
	release()


func release() -> void:
	var was_pressed := is_pressed
	active_finger = -1
	is_pressed = false
	if was_pressed:
		if trigger_input_action and not action_name.is_empty():
			InputManager.set_touch_button_state(action_name, false)
		button_up.emit(action_name)
	queue_redraw()


func _draw() -> void:
	# Tactile spring press scale compression (feels responsive immediately)
	var visual_scale := lerpf(1.0, 0.90, _press_blend)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(visual_scale, visual_scale))

	var fill_col := Color(0.08, 0.11, 0.18, lerpf(0.56, 0.82, _press_blend))
	var glow_col := Color(accent_color.r, accent_color.g, accent_color.b, lerpf(0.14, 0.38, _press_blend))
	var border_col := Color(accent_color.r, accent_color.g, accent_color.b, lerpf(0.68, 1.0, _press_blend))

	if is_pill:
		var rect := Rect2(-pill_half_size, pill_half_size * 2.0)
		draw_rect(rect, fill_col, true)
		draw_rect(rect, glow_col, true)
		draw_rect(rect, border_col, false, 2.2)
	else:
		draw_circle(Vector2(0.0, 2.0), radius, Color(0.0, 0.0, 0.0, 0.30))
		draw_circle(Vector2.ZERO, radius, fill_col)
		draw_circle(Vector2.ZERO, radius * 0.86, glow_col)
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 36, border_col, 2.6, true)

	var font := ThemeDB.fallback_font
	if font != null:
		var main_size := 15 if is_pill else 20
		var main_sz := font.get_string_size(button_label, HORIZONTAL_ALIGNMENT_CENTER, -1, main_size)
		var y_offset := -2.0 if not sub_label.is_empty() else 6.0
		if is_pill:
			y_offset = 5.0 if sub_label.is_empty() else -1.0
		draw_string(
			font,
			Vector2(-main_sz.x * 0.5, y_offset),
			button_label,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			main_size,
			Color(0.95, 0.98, 1.0, 0.96)
		)

		if not sub_label.is_empty():
			var sub_size := 10
			var sub_sz := font.get_string_size(sub_label, HORIZONTAL_ALIGNMENT_CENTER, -1, sub_size)
			draw_string(
				font,
				Vector2(-sub_sz.x * 0.5, 13.0 if is_pill else 17.0),
				sub_label,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				sub_size,
				Color(accent_color.r, accent_color.g, accent_color.b, 0.92)
			)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
