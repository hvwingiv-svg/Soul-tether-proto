extends Node
## Programmatically registers local 2-player co-op (keyboard + dual gamepad),
## Android 10-point multi-touch virtual inputs, and solo-testing dev actions at startup.

const DEADZONE := 0.25

## Live analog thumbstick vectors updated by the Android multi-touch overlay.
var touch_move_vector: Vector2 = Vector2.ZERO
var touch_aim_vector: Vector2 = Vector2.ZERO

## True while Edit UI Mode is active so gameplay ignores stray touches.
var is_edit_ui_mode: bool = false

## Live debug readout of currently pressed virtual face/aux buttons.
var active_touch_buttons: Dictionary = {}


func _enter_tree() -> void:
	_register_all_actions()


func set_touch_button_state(action_name: StringName, pressed: bool) -> void:
	if action_name.is_empty():
		return
	if pressed:
		active_touch_buttons[action_name] = true
		Input.action_press(action_name)
	else:
		active_touch_buttons.erase(action_name)
		Input.action_release(action_name)


func clear_all_touch_inputs() -> void:
	touch_move_vector = Vector2.ZERO
	touch_aim_vector = Vector2.ZERO
	for action_name in active_touch_buttons.keys():
		Input.action_release(action_name)
	active_touch_buttons.clear()


func _register_all_actions() -> void:
	# --- Player 1 (WASD + Space + Left Shift/K, Gamepad 0, or Android Touch Controls) ---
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
	# Face & extra action buttons (X, Y, Aux 1 / L1, Aux 2 / R1) — ready for combat/healing/items
	_register_action("p1_action_x", [
		_key(KEY_J),
		_joy_btn(0, JOY_BUTTON_X),
	])
	_register_action("p1_action_y", [
		_key(KEY_I),
		_joy_btn(0, JOY_BUTTON_Y),
	])
	_register_action("p1_aux_1", [
		_key(KEY_U),
		_joy_btn(0, JOY_BUTTON_LEFT_SHOULDER),
	])
	_register_action("p1_aux_2", [
		_key(KEY_L),
		_joy_btn(0, JOY_BUTTON_RIGHT_STICK),
	])
	_register_action("p1_interact", [
		_key(KEY_E),
		_key(KEY_F),
		_joy_btn(0, JOY_BUTTON_START),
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
	_register_action("p2_action_x", [
		_key(KEY_KP_1),
		_key(KEY_COMMA),
		_joy_btn(1, JOY_BUTTON_X),
	])
	_register_action("p2_action_y", [
		_key(KEY_KP_2),
		_key(KEY_M),
		_joy_btn(1, JOY_BUTTON_Y),
	])
	_register_action("p2_aux_1", [
		_key(KEY_KP_4),
		_key(KEY_N),
		_joy_btn(1, JOY_BUTTON_LEFT_SHOULDER),
	])
	_register_action("p2_aux_2", [
		_key(KEY_KP_5),
		_key(KEY_B),
		_joy_btn(1, JOY_BUTTON_RIGHT_STICK),
	])

	# --- Solo Testing & Prototype Debug Shortcuts ---
	_register_action("dev_toggle_ai", [
		_key(KEY_TAB),
		_joy_btn(0, JOY_BUTTON_BACK),
	])
	_register_action("dev_swap_character", [
		_key(KEY_Q),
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
