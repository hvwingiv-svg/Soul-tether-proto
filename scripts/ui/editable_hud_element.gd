class_name EditableHudElement
extends Node2D
## Wrapper making ANY GUI widget (thumbstick, button, HUD banner, debug panel, quick bar)
## fully movable, resizable, spinnable/rotatable, and lockable inside Edit UI Mode.
## Supports:
## - 1-finger drag on body: move / relocate anywhere on screen
## - 1-finger drag on bottom-right cyan handle: resize (scale 0.5x .. 2.2x)
## - 1-finger drag on top amber handle: spin / rotate freely (-180..+180 deg)
## - 2-finger multi-touch pinch + twist directly on the element: simultaneous resize + spin + move

signal selected_changed(element: EditableHudElement)
signal transform_changed(element: EditableHudElement)

enum DragMode {
	NONE,
	MOVE,
	RESIZE,
	ROTATE,
	PINCH_TWIST,
}

const MIN_SCALE := 0.5
const MAX_SCALE := 2.2
const HANDLE_HIT_RADIUS := 28.0
const SPIN_HANDLE_OFFSET := 32.0

@export var element_id: String = "hud_element"
@export var display_name: String = "HUD Element"
@export var base_half_size: Vector2 = Vector2(56.0, 56.0)

var default_position: Vector2 = Vector2.ZERO
var default_scale_value: float = 1.0
var default_rotation_degrees: float = 0.0

var edit_mode: bool = false:
	set(value):
		edit_mode = value
		if not edit_mode:
			cancel_edit_interaction()
			is_selected = false
		queue_redraw()

var is_selected: bool = false:
	set(value):
		is_selected = value
		queue_redraw()

var _drag_mode: DragMode = DragMode.NONE
var _active_fingers: Dictionary = {} # int finger_index -> Vector2 screen_pos
var _move_offset: Vector2 = Vector2.ZERO
var _resize_start_dist: float = 1.0
var _resize_start_scale: float = 1.0
var _rotate_start_angle: float = 0.0
var _rotate_start_rot: float = 0.0

# 2-finger pinch + twist baseline
var _pinch_start_dist: float = 1.0
var _pinch_start_angle: float = 0.0
var _pinch_start_mid: Vector2 = Vector2.ZERO
var _pinch_start_pos: Vector2 = Vector2.ZERO
var _pinch_start_scale: float = 1.0
var _pinch_start_rot: float = 0.0


func capture_defaults() -> void:
	default_position = position
	default_scale_value = scale.x
	default_rotation_degrees = rotation_degrees


func reset_to_default() -> void:
	position = default_position
	scale = Vector2(default_scale_value, default_scale_value)
	rotation_degrees = default_rotation_degrees
	queue_redraw()
	transform_changed.emit(self)


func set_uniform_scale(new_scale: float) -> void:
	var s := clampf(new_scale, MIN_SCALE, MAX_SCALE)
	scale = Vector2(s, s)
	queue_redraw()
	transform_changed.emit(self)


func set_rotation_deg(deg: float) -> void:
	rotation_degrees = wrapf(deg + 180.0, 0.0, 360.0) - 180.0
	queue_redraw()
	transform_changed.emit(self)


func clamp_inside_viewport(viewport_size: Vector2) -> void:
	var margin := 28.0
	position.x = clampf(position.x, margin, maxf(margin, viewport_size.x - margin))
	position.y = clampf(position.y, margin, maxf(margin, viewport_size.y - margin))


func to_layout_dict() -> Dictionary:
	return {
		"x": snappedf(position.x, 0.5),
		"y": snappedf(position.y, 0.5),
		"scale": snappedf(scale.x, 0.01),
		"rot": snappedf(rotation_degrees, 0.5),
	}


func apply_layout_dict(data: Dictionary, viewport_size: Vector2) -> void:
	if data.has("x") and data.has("y"):
		position = Vector2(float(data["x"]), float(data["y"]))
	if data.has("scale"):
		var s := clampf(float(data["scale"]), MIN_SCALE, MAX_SCALE)
		scale = Vector2(s, s)
	if data.has("rot"):
		rotation_degrees = wrapf(float(data["rot"]) + 180.0, 0.0, 360.0) - 180.0
	clamp_inside_viewport(viewport_size)
	queue_redraw()


func get_resize_handle_screen_pos() -> Vector2:
	return to_global(Vector2(base_half_size.x + 8.0, base_half_size.y + 8.0))


func get_spin_handle_screen_pos() -> Vector2:
	return to_global(Vector2(0.0, -base_half_size.y - SPIN_HANDLE_OFFSET))


func hit_test_edit(screen_pos: Vector2) -> DragMode:
	if not visible:
		return DragMode.NONE
	if is_selected:
		if screen_pos.distance_to(get_resize_handle_screen_pos()) <= HANDLE_HIT_RADIUS:
			return DragMode.RESIZE
		if screen_pos.distance_to(get_spin_handle_screen_pos()) <= HANDLE_HIT_RADIUS:
			return DragMode.ROTATE

	var local_pt := to_local(screen_pos)
	var pad := Vector2(10.0, 10.0)
	var hit_rect := Rect2(-(base_half_size + pad), (base_half_size + pad) * 2.0)
	if hit_rect.has_point(local_pt):
		return DragMode.MOVE
	return DragMode.NONE


func owns_edit_finger(finger_index: int) -> bool:
	return _active_fingers.has(finger_index)


func begin_edit_touch(finger_index: int, screen_pos: Vector2, requested_mode: DragMode) -> void:
	_active_fingers[finger_index] = screen_pos
	is_selected = true
	selected_changed.emit(self)

	if _active_fingers.size() >= 2:
		_start_pinch_twist()
		return

	_drag_mode = requested_mode
	match _drag_mode:
		DragMode.MOVE:
			_move_offset = position - screen_pos
		DragMode.RESIZE:
			_resize_start_dist = maxf(16.0, global_position.distance_to(screen_pos))
			_resize_start_scale = scale.x
		DragMode.ROTATE:
			_rotate_start_angle = global_position.angle_to_point(screen_pos)
			_rotate_start_rot = rotation_degrees
	queue_redraw()


func update_edit_drag(finger_index: int, screen_pos: Vector2, viewport_size: Vector2) -> void:
	if not _active_fingers.has(finger_index):
		return
	_active_fingers[finger_index] = screen_pos

	if _active_fingers.size() >= 2 and _drag_mode == DragMode.PINCH_TWIST:
		var pts := _active_fingers.values()
		var p0: Vector2 = pts[0]
		var p1: Vector2 = pts[1]
		var cur_mid := (p0 + p1) * 0.5
		var cur_dist := maxf(16.0, p0.distance_to(p1))
		var cur_angle := p0.angle_to_point(p1)

		position = _pinch_start_pos + (cur_mid - _pinch_start_mid)
		clamp_inside_viewport(viewport_size)
		var new_scale := clampf(_pinch_start_scale * (cur_dist / maxf(16.0, _pinch_start_dist)), MIN_SCALE, MAX_SCALE)
		scale = Vector2(new_scale, new_scale)
		var angle_delta_deg := rad_to_deg(wrapf(cur_angle - _pinch_start_angle + PI, 0.0, TAU) - PI)
		rotation_degrees = wrapf(_pinch_start_rot + angle_delta_deg + 180.0, 0.0, 360.0) - 180.0
		queue_redraw()
		transform_changed.emit(self)
		return

	match _drag_mode:
		DragMode.MOVE:
			position = screen_pos + _move_offset
			clamp_inside_viewport(viewport_size)
			queue_redraw()
			transform_changed.emit(self)
		DragMode.RESIZE:
			var cur_dist := maxf(16.0, global_position.distance_to(screen_pos))
			var new_scale := clampf(_resize_start_scale * (cur_dist / maxf(16.0, _resize_start_dist)), MIN_SCALE, MAX_SCALE)
			scale = Vector2(new_scale, new_scale)
			queue_redraw()
			transform_changed.emit(self)
		DragMode.ROTATE:
			var cur_angle := global_position.angle_to_point(screen_pos)
			var delta_deg := rad_to_deg(wrapf(cur_angle - _rotate_start_angle + PI, 0.0, TAU) - PI)
			rotation_degrees = wrapf(_rotate_start_rot + delta_deg + 180.0, 0.0, 360.0) - 180.0
			queue_redraw()
			transform_changed.emit(self)


func end_edit_touch(finger_index: int) -> void:
	_active_fingers.erase(finger_index)
	if _active_fingers.is_empty():
		_drag_mode = DragMode.NONE
	elif _active_fingers.size() == 1:
		# Gracefully step down from 2-finger pinch/twist back into 1-finger move
		var remaining_pos: Vector2 = _active_fingers.values()[0]
		_drag_mode = DragMode.MOVE
		_move_offset = position - remaining_pos
	queue_redraw()


func cancel_edit_interaction() -> void:
	_active_fingers.clear()
	_drag_mode = DragMode.NONE
	queue_redraw()


func _start_pinch_twist() -> void:
	var pts := _active_fingers.values()
	var p0: Vector2 = pts[0]
	var p1: Vector2 = pts[1]
	_drag_mode = DragMode.PINCH_TWIST
	_pinch_start_dist = maxf(16.0, p0.distance_to(p1))
	_pinch_start_angle = p0.angle_to_point(p1)
	_pinch_start_mid = (p0 + p1) * 0.5
	_pinch_start_pos = position
	_pinch_start_scale = scale.x
	_pinch_start_rot = rotation_degrees


func _draw() -> void:
	if not edit_mode:
		return

	var inv_s := 1.0 / maxf(0.25, scale.x)
	var pad := Vector2(6.0, 6.0)
	var rect := Rect2(-(base_half_size + pad), (base_half_size + pad) * 2.0)

	var border_col := Color(0.42, 0.92, 1.0, 0.95) if is_selected else Color(0.75, 0.82, 0.95, 0.42)
	var fill_col := Color(0.24, 0.65, 0.85, 0.14) if is_selected else Color(0.18, 0.24, 0.36, 0.08)
	draw_rect(rect, fill_col, true)
	draw_rect(rect, border_col, false, (2.4 if is_selected else 1.4) * inv_s)

	if not is_selected:
		return

	# Bottom-right Resize Handle (cyan)
	var resize_local := Vector2(base_half_size.x + 8.0, base_half_size.y + 8.0)
	var handle_r := 13.0 * inv_s
	draw_circle(resize_local, handle_r, Color(0.08, 0.14, 0.22, 0.94))
	draw_arc(resize_local, handle_r, 0.0, TAU, 24, Color(0.38, 0.94, 1.0, 1.0), 2.5 * inv_s, true)
	# Diagonal double-arrow glyph inside resize handle
	var d := 5.0 * inv_s
	draw_line(resize_local + Vector2(-d, -d), resize_local + Vector2(d, d), Color(0.85, 0.98, 1.0, 1.0), 2.0 * inv_s, true)

	# Top Spin Handle (amber) with stem to top edge
	var stem_start := Vector2(0.0, -(base_half_size.y + 6.0))
	var spin_local := Vector2(0.0, -base_half_size.y - SPIN_HANDLE_OFFSET)
	draw_line(stem_start, spin_local, Color(1.0, 0.76, 0.32, 0.9), 2.0 * inv_s, true)
	draw_circle(spin_local, handle_r, Color(0.18, 0.12, 0.06, 0.94))
	draw_arc(spin_local, handle_r, 0.0, TAU, 24, Color(1.0, 0.76, 0.32, 1.0), 2.5 * inv_s, true)
	draw_arc(spin_local, 5.5 * inv_s, 0.4, TAU - 0.9, 14, Color(1.0, 0.92, 0.72, 1.0), 1.8 * inv_s, true)
