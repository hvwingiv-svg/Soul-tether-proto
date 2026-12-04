extends Node
## Programmatically registers local 2-player co-op (keyboard + dual gamepad)
## and solo-testing dev actions at startup so InputMap stays version-safe across Godot 4.x.

const DEADZONE := 0.25


func _enter_tree() -> void:
	_register_all_actions()


func _register_all_actions() -> void:
	# --- Player 1 (WASD + Space + Left Shift/K, or Gamepad 0) ---
	_register_action("p1_move_left", [
		_key(KEY_A),
		_joy_axis(0, JOY_AXIS_LEFT_X, -1.0),
		_joy_btn(0, JOY_BUTTON_DPAD_LEFT),
	])
	_register_action("p1_move_right", [
		_key(KEY_D),
		_joy_axis(0, JOY_AXIS_LEFT_X, 1.0),
		_joy_btn(0, JOY_BUTTON_DPAD_RIGHT),
	])
	_register_action("p1_move_up", [
		_key(KEY_W),
		_joy_axis(0, JOY_AXIS_LEFT_Y, -1.0),
		_joy_btn(0, JOY_BUTTON_DPAD_UP),
	])
	_register_action("p1_move_down", [
		_key(KEY_S),
		_joy_axis(0, JOY_AXIS_LEFT_Y, 1.0),
		_joy_btn(0, JOY_BUTTON_DPAD_DOWN),
	])
	_register_action("p1_jump", [
		_key(KEY_SPACE),
		_key(KEY_W),
		_joy_btn(0, JOY_BUTTON_A),
	])
	_register_action("p1_dodge", [
		_key(KEY_SHIFT, KEY_LOCATION_LEFT),
		_key(KEY_K),
		_joy_btn(0, JOY_BUTTON_B),
		_joy_btn(0, JOY_BUTTON_RIGHT_SHOULDER),
	])

	# --- Player 2 (Arrows + Right Shift/Enter + Right Ctrl/Slash, or Gamepad 1) ---
	_register_action("p2_move_left", [
		_key(KEY_LEFT),
		_joy_axis(1, JOY_AXIS_LEFT_X, -1.0),
		_joy_btn(1, JOY_BUTTON_DPAD_LEFT),
	])
	_register_action("p2_move_right", [
		_key(KEY_RIGHT),
		_joy_axis(1, JOY_AXIS_LEFT_X, 1.0),
		_joy_btn(1, JOY_BUTTON_DPAD_RIGHT),
	])
	_register_action("p2_move_up", [
		_key(KEY_UP),
		_joy_axis(1, JOY_AXIS_LEFT_Y, -1.0),
		_joy_btn(1, JOY_BUTTON_DPAD_UP),
	])
	_register_action("p2_move_down", [
		_key(KEY_DOWN),
		_joy_axis(1, JOY_AXIS_LEFT_Y, 1.0),
		_joy_btn(1, JOY_BUTTON_DPAD_DOWN),
	])
	_register_action("p2_jump", [
		_key(KEY_SHIFT, KEY_LOCATION_RIGHT),
		_key(KEY_UP),
		_key(KEY_ENTER),
		_joy_btn(1, JOY_BUTTON_A),
	])
	_register_action("p2_dodge", [
		_key(KEY_CTRL, KEY_LOCATION_RIGHT),
		_key(KEY_SLASH),
		_key(KEY_PERIOD),
		_joy_btn(1, JOY_BUTTON_B),
		_joy_btn(1, JOY_BUTTON_RIGHT_SHOULDER),
	])

	# --- Solo Testing & Prototype Debug Shortcuts ---
	_register_action("dev_toggle_ai", [
		_key(KEY_TAB),
		_joy_btn(0, JOY_BUTTON_BACK),
	])
	_register_action("dev_swap_character", [
		_key(KEY_Q),
		_joy_btn(0, JOY_BUTTON_LEFT_SHOULDER),
	])
	_register_action("dev_reset_positions", [
		_key(KEY_R),
	])
	_register_action("dev_toggle_debug", [
		_key(KEY_F1),
	])


func _register_action(action_name: StringName, events: Array[InputEvent]) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name, DEADZONE)
	if InputMap.action_get_events(action_name).is_empty():
		for ev in events:
			InputMap.action_add_event(action_name, ev)


func _key(keycode: Key, location: KeyLocation = KEY_LOCATION_UNSPECIFIED) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	ev.location = location
	return ev


func _joy_btn(device: int, button_index: JoyButton) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.device = device
	ev.button_index = button_index
	return ev


func _joy_axis(device: int, axis: JoyAxis, axis_value: float) -> InputEventJoypadMotion:
	var ev := InputEventJoypadMotion.new()
	ev.device = device
	ev.axis = axis
	ev.axis_value = axis_value
	return ev
