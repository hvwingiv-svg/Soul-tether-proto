class_name MovementHUD
extends CanvasLayer
## Unified Android 10-point multi-touch gamepad & fully editable HUD layer.
##
## Features:
## - True 10-point multi-touch: independent finger tracking across Left Stick, Right Stick,
##   A / B / X / Y buttons, L1 / R1 extra buttons, and top-right quick utility buttons.
## - Top-left EDIT UI button: unlocks EVERY GUI element to move/relocate (1-finger drag),
##   resize (cyan corner handle, 2-finger pinch, or slider), spin/rotate (amber top handle,
##   2-finger twist, or slider), reset, and LOCK back in place with JSON persistence.

signal ai_toggle_requested
signal swap_character_requested
signal reset_requested

const LAYOUT_SAVE_PATH := "user://ui_layout.json"
const MAX_TOUCH_POINTS := 10

var _muscle: CharacterController = null
var _healer: CharacterController = null
var _tether: SoulTether = null

# Core top-level pinned edit controls (never hidden so user can always unlock/lock UI)
var _edit_toggle_btn: Button
var _edit_toolbar: PanelContainer
var _selected_name_label: Label
var _scale_slider: HSlider
var _scale_value_label: Label
var _rot_slider: HSlider
var _rot_value_label: Label
var _syncing_toolbar: bool = false

# All editable HUD wrappers (every single element of the GUI)
var _editable_elements: Array[EditableHudElement] = []
var _selected_element: EditableHudElement = null
var _is_edit_mode: bool = false

# Interactive touch widgets for 10-point multi-touch gameplay routing
var _thumbsticks: Array[VirtualThumbstick] = []
var _virtual_buttons: Array[VirtualButton] = []
var _active_touch_map: Dictionary = {} # int finger_index -> Node (VirtualThumbstick or VirtualButton)
var _edit_finger_map: Dictionary = {}  # int finger_index -> EditableHudElement

# Dynamic HUD text widgets
var _mode_label: Label
var _mode_panel: PanelContainer
var _mode_wrapper: EditableHudElement
var _debug_label: Label
var _debug_panel: PanelContainer
var _debug_wrapper: EditableHudElement
var _debug_visible: bool = true

var _left_stick: VirtualThumbstick
var _right_stick: VirtualThumbstick
var _last_viewport_size: Vector2 = Vector2.ZERO


func _ready() -> void:
	layer = 10
	_last_viewport_size = get_viewport().get_visible_rect().size
	_build_all_gui(_last_viewport_size)
	_capture_all_defaults()
	_load_saved_layout(_last_viewport_size)
	get_viewport().size_changed.connect(_on_viewport_resized)


func bind_context(muscle: CharacterController, healer: CharacterController, tether: SoulTether) -> void:
	_muscle = muscle
	_healer = healer
	_tether = tether


func update_mode_banner(solo_switch_mode: bool, p1_controls_muscle: bool) -> void:
	if _mode_label == null:
		return
	if solo_switch_mode:
		var active_name := "MUSCLE (Heavy Knight)" if p1_controls_muscle else "HEALER (Airy Support)"
		var standby_name := "Healer" if p1_controls_muscle else "Muscle"
		_mode_label.text = "SOLO SWITCH  |  ACTIVE: %s  |  STANDBY: %s" % [active_name, standby_name]
	else:
		var p1_name := "Muscle" if p1_controls_muscle else "Healer"
		var p2_name := "Healer" if p1_controls_muscle else "Muscle"
		_mode_label.text = "2P LOCAL CO-OP  |  P1: %s  |  P2: %s" % [p1_name, p2_name]
	call_deferred("_sync_panel_wrapper_bounds", _mode_panel, _mode_wrapper)


func toggle_debug_overlay() -> void:
	_debug_visible = not _debug_visible
	if _debug_wrapper != null:
		_debug_wrapper.visible = _debug_visible or _is_edit_mode


func _process(_delta: float) -> void:
	if _debug_wrapper == null or _debug_label == null or _muscle == null or _healer == null:
		return
	if not _debug_wrapper.visible:
		return

	var m_iframes := "[I-FRAMES]" if _muscle.is_invulnerable else "-"
	var h_iframes := "[I-FRAMES]" if _healer.is_invulnerable else "-"
	var dist := _tether.current_distance if _tether != null else 0.0
	var alpha := _tether.current_alpha if _tether != null else 0.0
	var ls := InputManager.touch_move_vector
	var rs := InputManager.touch_aim_vector
	var pressed_list := PackedStringArray()
	for act in InputManager.active_touch_buttons.keys():
		pressed_list.append(String(act).replace("p1_", "").to_upper())
	var btns_str := ", ".join(pressed_list) if not pressed_list.is_empty() else "-"

	_debug_label.text = (
		"MUSCLE | %-13s | Vel (%4d,%4d) | %s\n"
		+ "HEALER | %-13s | Vel (%4d,%4d) | %s\n"
		+ "TETHER | Dist %4.0fpx | Alpha %3.0f%% | FPS %d\n"
		+ "TOUCH  | Fingers %d/10 | L(%.2f,%.2f) R(%.2f,%.2f) | Btn: %s"
	) % [
		String(_muscle.get_state_name()).to_upper(),
		int(_muscle.velocity.x),
		int(_muscle.velocity.y),
		m_iframes,
		String(_healer.get_state_name()).to_upper(),
		int(_healer.velocity.x),
		int(_healer.velocity.y),
		h_iframes,
		dist,
		alpha * 100.0,
		Engine.get_frames_per_second(),
		_active_touch_map.size(),
		ls.x, ls.y,
		rs.x, rs.y,
		btns_str,
	]
	var cur_min_sz := _debug_panel.get_combined_minimum_size()
	if cur_min_sz.distance_to(_debug_wrapper.base_half_size * 2.0) > 4.0:
		_sync_panel_wrapper_bounds(_debug_panel, _debug_wrapper)


# ------------------------------------------------------------------------------
# 10-Point Multi-Touch Input Router (Gameplay Mode + Edit UI Mode)
# ------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.index >= MAX_TOUCH_POINTS:
			return
		if _is_edit_mode:
			_handle_edit_touch(touch)
		else:
			_handle_gameplay_touch(touch)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index >= MAX_TOUCH_POINTS:
			return
		if _is_edit_mode:
			_handle_edit_drag(drag)
		else:
			_handle_gameplay_drag(drag)


func _is_over_pinned_chrome(screen_pos: Vector2) -> bool:
	if _edit_toggle_btn != null and _edit_toggle_btn.visible:
		if _edit_toggle_btn.get_global_rect().grow(4.0).has_point(screen_pos):
			return true
	if _is_edit_mode and _edit_toolbar != null and _edit_toolbar.visible:
		if _edit_toolbar.get_global_rect().grow(4.0).has_point(screen_pos):
			return true
	return false


func _handle_gameplay_touch(touch: InputEventScreenTouch) -> void:
	if touch.pressed:
		if _is_over_pinned_chrome(touch.position):
			return
		if _active_touch_map.has(touch.index):
			return

		# Check virtual buttons first (higher touch precision over nearby sticks)
		for i in range(_virtual_buttons.size() - 1, -1, -1):
			var btn := _virtual_buttons[i]
			if btn.is_visible_in_tree() and btn.active_finger == -1 and btn.hit_test(touch.position):
				btn.begin_touch(touch.index)
				_active_touch_map[touch.index] = btn
				get_viewport().set_input_as_handled()
				return

		# Check thumbsticks
		for i in range(_thumbsticks.size() - 1, -1, -1):
			var stick := _thumbsticks[i]
			if stick.is_visible_in_tree() and stick.active_finger == -1 and stick.hit_test(touch.position):
				stick.begin_touch(touch.index, touch.position)
				_active_touch_map[touch.index] = stick
				get_viewport().set_input_as_handled()
				return
	else:
		if not _active_touch_map.has(touch.index):
			return
		var owner_node: Node = _active_touch_map[touch.index]
		_active_touch_map.erase(touch.index)
		if owner_node is VirtualButton:
			(owner_node as VirtualButton).end_touch(touch.index)
		elif owner_node is VirtualThumbstick:
			(owner_node as VirtualThumbstick).end_touch(touch.index)
		get_viewport().set_input_as_handled()


func _handle_gameplay_drag(drag: InputEventScreenDrag) -> void:
	if not _active_touch_map.has(drag.index):
		return
	var owner_node: Node = _active_touch_map[drag.index]
	if owner_node is VirtualThumbstick:
		(owner_node as VirtualThumbstick).update_drag(drag.index, drag.position)
		get_viewport().set_input_as_handled()


func _handle_edit_touch(touch: InputEventScreenTouch) -> void:
	if touch.pressed:
		if _is_over_pinned_chrome(touch.position):
			return

		# 1. Check currently selected element's handles & body first (allows 2-finger pinch/twist!)
		if _selected_element != null and _selected_element.visible:
			var sel_mode := _selected_element.hit_test_edit(touch.position)
			if sel_mode != EditableHudElement.DragMode.NONE:
				_selected_element.begin_edit_touch(touch.index, touch.position, sel_mode)
				_edit_finger_map[touch.index] = _selected_element
				get_viewport().set_input_as_handled()
				return

		# 2. Otherwise search topmost editable HUD element under the touch
		for i in range(_editable_elements.size() - 1, -1, -1):
			var elem := _editable_elements[i]
			var mode := elem.hit_test_edit(touch.position)
			if mode != EditableHudElement.DragMode.NONE:
				_select_element(elem)
				elem.begin_edit_touch(touch.index, touch.position, mode)
				_edit_finger_map[touch.index] = elem
				get_viewport().set_input_as_handled()
				return
	else:
		if not _edit_finger_map.has(touch.index):
			return
		var elem: EditableHudElement = _edit_finger_map[touch.index]
		_edit_finger_map.erase(touch.index)
		elem.end_edit_touch(touch.index)
		get_viewport().set_input_as_handled()


func _handle_edit_drag(drag: InputEventScreenDrag) -> void:
	if not _edit_finger_map.has(drag.index):
		return
	var elem: EditableHudElement = _edit_finger_map[drag.index]
	elem.update_edit_drag(drag.index, drag.position, get_viewport().get_visible_rect().size)
	get_viewport().set_input_as_handled()


# ------------------------------------------------------------------------------
# Edit UI Mode Toggle, Selection, Toolbar & Layout Persistence
# ------------------------------------------------------------------------------

func _set_edit_mode(enabled: bool) -> void:
	if _is_edit_mode == enabled:
		return
	_is_edit_mode = enabled
	InputManager.is_edit_ui_mode = enabled

	# Release all active gameplay touches cleanly when switching modes
	_release_all_gameplay_touches()
	_edit_finger_map.clear()

	for elem in _editable_elements:
		elem.edit_mode = enabled

	if _debug_wrapper != null:
		_debug_wrapper.visible = _debug_visible or enabled

	if enabled:
		_edit_toggle_btn.text = "LOCK UI"
		_style_edit_button(_edit_toggle_btn, true)
		_edit_toolbar.visible = true
		if _selected_element == null and not _editable_elements.is_empty():
			_select_element(_editable_elements[0])
		else:
			_sync_toolbar_from_selected()
	else:
		_edit_toggle_btn.text = "EDIT UI"
		_style_edit_button(_edit_toggle_btn, false)
		_edit_toolbar.visible = false
		_selected_element = null
		_save_layout()


func _release_all_gameplay_touches() -> void:
	for stick in _thumbsticks:
		stick.release()
	for btn in _virtual_buttons:
		btn.release()
	_active_touch_map.clear()
	InputManager.clear_all_touch_inputs()


func _select_element(elem: EditableHudElement) -> void:
	if _selected_element != null and _selected_element != elem:
		_selected_element.is_selected = false
	_selected_element = elem
	if _selected_element != null:
		_selected_element.is_selected = true
		# Raise selected element to top of its parent for clean handle visibility
		_selected_element.z_index = 5
	for other in _editable_elements:
		if other != _selected_element:
			other.z_index = 1
	_sync_toolbar_from_selected()


func _sync_toolbar_from_selected() -> void:
	if _selected_element == null or _scale_slider == null or _rot_slider == null:
		return
	_syncing_toolbar = true
	_selected_name_label.text = "EDITING: %s" % _selected_element.display_name.to_upper()
	_scale_slider.value = _selected_element.scale.x
	_scale_value_label.text = "%.2fx" % _selected_element.scale.x
	_rot_slider.value = _selected_element.rotation_degrees
	_rot_value_label.text = "%d°" % int(round(_selected_element.rotation_degrees))
	_syncing_toolbar = false


func _on_element_transform_changed(elem: EditableHudElement) -> void:
	if elem == _selected_element:
		_sync_toolbar_from_selected()


func _on_scale_slider_changed(val: float) -> void:
	if _syncing_toolbar or _selected_element == null:
		return
	_selected_element.set_uniform_scale(val)


func _on_rot_slider_changed(val: float) -> void:
	if _syncing_toolbar or _selected_element == null:
		return
	_selected_element.set_rotation_deg(val)


func _nudge_selected_rotation(delta_deg: float) -> void:
	if _selected_element == null:
		return
	_selected_element.set_rotation_deg(_selected_element.rotation_degrees + delta_deg)


func _reset_selected_element() -> void:
	if _selected_element == null:
		return
	_selected_element.reset_to_default()
	_sync_toolbar_from_selected()


func _reset_all_elements() -> void:
	for elem in _editable_elements:
		elem.reset_to_default()
	_sync_toolbar_from_selected()
	_save_layout()


func _save_layout() -> void:
	var payload := {}
	for elem in _editable_elements:
		payload[elem.element_id] = elem.to_layout_dict()
	var file := FileAccess.open(LAYOUT_SAVE_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(payload, "\t"))
		file.close()


func _load_saved_layout(viewport_size: Vector2) -> void:
	if not FileAccess.file_exists(LAYOUT_SAVE_PATH):
		return
	var file := FileAccess.open(LAYOUT_SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		return
	var data: Dictionary = parsed
	for elem in _editable_elements:
		if data.has(elem.element_id) and data[elem.element_id] is Dictionary:
			elem.apply_layout_dict(data[elem.element_id], viewport_size)


func _on_viewport_resized() -> void:
	var new_size := get_viewport().get_visible_rect().size
	if new_size.x <= 0.0 or new_size.y <= 0.0:
		return
	_last_viewport_size = new_size
	for elem in _editable_elements:
		elem.clamp_inside_viewport(new_size)
	_layout_pinned_chrome(new_size)


# ------------------------------------------------------------------------------
# GUI Construction (All Editable Controls + Top-Left Edit Button + Toolbar)
# ------------------------------------------------------------------------------

func _build_all_gui(vp: Vector2) -> void:
	# 1. Left Thumbstick (Movement)
	_left_stick = VirtualThumbstick.new()
	_left_stick.stick_label = "L"
	_left_stick.outer_radius = 66.0
	_left_stick.knob_radius = 27.0
	_left_stick.max_travel = 46.0
	_left_stick.accent_color = Color(0.42, 0.88, 1.0, 1.0)
	_left_stick.vector_changed.connect(func(v: Vector2): InputManager.touch_move_vector = v)
	_thumbsticks.append(_left_stick)
	_wrap_editable("left_stick", "Left Stick", Vector2(138.0, vp.y - 134.0), Vector2(68.0, 68.0), _left_stick)

	# 2. Right Thumbstick (Aim / Camera Look)
	_right_stick = VirtualThumbstick.new()
	_right_stick.stick_label = "R"
	_right_stick.outer_radius = 56.0
	_right_stick.knob_radius = 23.0
	_right_stick.max_travel = 38.0
	_right_stick.accent_color = Color(0.76, 0.66, 1.0, 1.0)
	_right_stick.vector_changed.connect(func(v: Vector2): InputManager.touch_aim_vector = v)
	_thumbsticks.append(_right_stick)
	_wrap_editable("right_stick", "Right Stick", Vector2(vp.x - 310.0, vp.y - 118.0), Vector2(58.0, 58.0), _right_stick)

	# 3. Face Buttons Diamond (A, B, X, Y)
	var diamond_center := Vector2(vp.x - 136.0, vp.y - 144.0)
	var spread := 62.0

	_add_touch_button("btn_a", "Button A (Jump)", "A", "JUMP", &"p1_jump",
		diamond_center + Vector2(0.0, spread), 34.0, false, Color(0.36, 0.92, 0.68, 1.0))
	_add_touch_button("btn_b", "Button B (Dodge)", "B", "DODGE", &"p1_dodge",
		diamond_center + Vector2(spread, 0.0), 34.0, false, Color(0.98, 0.56, 0.34, 1.0))
	_add_touch_button("btn_x", "Button X", "X", "ACT X", &"p1_action_x",
		diamond_center + Vector2(-spread, 0.0), 34.0, false, Color(0.42, 0.78, 1.0, 1.0))
	_add_touch_button("btn_y", "Button Y", "Y", "ACT Y", &"p1_action_y",
		diamond_center + Vector2(0.0, -spread), 34.0, false, Color(0.84, 0.62, 1.0, 1.0))

	# 4. Two Extra Buttons (L1 / Aux 1 & R1 / Aux 2)
	_add_touch_button("btn_aux_1", "Extra Button 1 (L1)", "L1", "AUX 1", &"p1_aux_1",
		Vector2(138.0, vp.y - 252.0), 30.0, true, Color(0.56, 0.84, 0.98, 1.0))
	_add_touch_button("btn_aux_2", "Extra Button 2 (R1)", "R1", "AUX 2", &"p1_aux_2",
		Vector2(vp.x - 136.0, vp.y - 278.0), 30.0, true, Color(0.96, 0.76, 0.42, 1.0))

	# 5. Editable Top-Right Quick Utility Touch Buttons (2P, SWAP, RST, HUD)
	_add_utility_button("quick_ai", "Quick 2P/Solo Toggle", "2P", Vector2(vp.x - 262.0, 32.0),
		Color(0.52, 0.88, 0.98, 1.0), func(): ai_toggle_requested.emit())
	_add_utility_button("quick_swap", "Quick Swap Char", "SWAP", Vector2(vp.x - 184.0, 32.0),
		Color(0.98, 0.72, 0.38, 1.0), func(): swap_character_requested.emit())
	_add_utility_button("quick_reset", "Quick Reset", "RST", Vector2(vp.x - 106.0, 32.0),
		Color(0.88, 0.56, 0.64, 1.0), func(): reset_requested.emit())
	_add_utility_button("quick_debug", "Quick Tuning HUD", "HUD", Vector2(vp.x - 38.0, 32.0),
		Color(0.68, 0.92, 0.76, 1.0), func(): toggle_debug_overlay())

	# 6. Editable Mode Status Banner (positioned safely to the right of top-left EDIT UI button)
	_mode_panel = _make_hud_panel()
	_mode_label = Label.new()
	_mode_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mode_label.add_theme_font_size_override("font_size", 14)
	_mode_label.add_theme_color_override("font_color", Color(0.86, 0.95, 1.0, 1.0))
	_mode_label.text = "SOLO SWITCH  |  ACTIVE: MUSCLE (Heavy Knight)  |  STANDBY: Healer"
	_mode_panel.add_child(_mode_label)
	_mode_wrapper = _wrap_editable("mode_banner", "Status Banner", Vector2(360.0, 30.0), Vector2(220.0, 18.0), _mode_panel)
	call_deferred("_sync_panel_wrapper_bounds", _mode_panel, _mode_wrapper)

	# 7. Editable Live Movement & Touch Tuning Panel
	_debug_panel = _make_hud_panel()
	_debug_label = Label.new()
	_debug_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_debug_label.add_theme_font_size_override("font_size", 12)
	_debug_label.add_theme_color_override("font_color", Color(0.78, 0.96, 0.86, 1.0))
	_debug_label.text = "MUSCLE | IDLE | Vel (0,0)\nHEALER | IDLE | Vel (0,0)\nTETHER | Dist 0px\nTOUCH  | Fingers 0/10"
	_debug_panel.add_child(_debug_label)
	_debug_wrapper = _wrap_editable("tuning_panel", "Tuning Overlay", Vector2(265.0, 108.0), Vector2(248.0, 44.0), _debug_panel)
	call_deferred("_sync_panel_wrapper_bounds", _debug_panel, _debug_wrapper)

	# 8. Pinned Top-Left EDIT UI / LOCK UI Button + Top-Center Edit Inspector Toolbar
	_build_pinned_edit_chrome(vp)


func _add_touch_button(
	id: String,
	elem_name: String,
	label_txt: String,
	sub_txt: String,
	action_name: StringName,
	default_pos: Vector2,
	radius_px: float,
	is_pill: bool,
	color: Color
) -> void:
	var btn := VirtualButton.new()
	btn.button_label = label_txt
	btn.sub_label = sub_txt
	btn.action_name = action_name
	btn.radius = radius_px
	btn.is_pill = is_pill
	btn.pill_half_size = Vector2(46.0, 22.0)
	btn.accent_color = color
	btn.trigger_input_action = true
	_virtual_buttons.append(btn)

	var half_sz := btn.pill_half_size + Vector2(4.0, 4.0) if is_pill else Vector2(radius_px + 4.0, radius_px + 4.0)
	_wrap_editable(id, elem_name, default_pos, half_sz, btn)


func _add_utility_button(
	id: String,
	elem_name: String,
	label_txt: String,
	default_pos: Vector2,
	color: Color,
	callback: Callable
) -> void:
	var btn := VirtualButton.new()
	btn.button_label = label_txt
	btn.sub_label = ""
	btn.is_pill = true
	btn.pill_half_size = Vector2(32.0, 17.0)
	btn.accent_color = color
	btn.trigger_input_action = false
	btn.button_down.connect(func(_act: StringName): callback.call())
	_virtual_buttons.append(btn)

	_wrap_editable(id, elem_name, default_pos, btn.pill_half_size + Vector2(3.0, 3.0), btn)


func _wrap_editable(
	id: String,
	elem_name: String,
	pos: Vector2,
	half_size: Vector2,
	child_node: Node
) -> EditableHudElement:
	var wrapper := EditableHudElement.new()
	wrapper.name = id
	wrapper.element_id = id
	wrapper.display_name = elem_name
	wrapper.position = pos
	wrapper.base_half_size = half_size
	wrapper.z_index = 1
	wrapper.transform_changed.connect(_on_element_transform_changed)
	wrapper.add_child(child_node)
	add_child(wrapper)
	_editable_elements.append(wrapper)
	return wrapper


func _sync_panel_wrapper_bounds(panel: PanelContainer, wrapper: EditableHudElement) -> void:
	if panel == null or wrapper == null:
		return
	var sz := panel.get_combined_minimum_size()
	panel.size = sz
	panel.position = -sz * 0.5
	wrapper.base_half_size = sz * 0.5
	wrapper.queue_redraw()


func _capture_all_defaults() -> void:
	for elem in _editable_elements:
		elem.capture_defaults()


func _build_pinned_edit_chrome(vp: Vector2) -> void:
	# Small EDIT UI button pinned at the VERY TOP-LEFT CORNER (8, 8)
	_edit_toggle_btn = Button.new()
	_edit_toggle_btn.name = "EditUiButton"
	_edit_toggle_btn.text = "EDIT UI"
	_edit_toggle_btn.focus_mode = Control.FOCUS_NONE
	_edit_toggle_btn.position = Vector2(8.0, 8.0)
	_edit_toggle_btn.custom_minimum_size = Vector2(86.0, 32.0)
	_edit_toggle_btn.z_index = 50
	_style_edit_button(_edit_toggle_btn, false)
	_edit_toggle_btn.pressed.connect(func(): _set_edit_mode(not _is_edit_mode))
	add_child(_edit_toggle_btn)

	# Sleek Edit Mode Inspector Toolbar (appears at top-center while Edit UI Mode is active)
	_edit_toolbar = _make_hud_panel()
	_edit_toolbar.name = "EditUiToolbar"
	_edit_toolbar.mouse_filter = Control.MOUSE_FILTER_STOP
	_edit_toolbar.z_index = 50
	_edit_toolbar.visible = false
	add_child(_edit_toolbar)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_edit_toolbar.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	vbox.add_child(top_row)

	_selected_name_label = Label.new()
	_selected_name_label.text = "EDITING: LEFT STICK"
	_selected_name_label.add_theme_font_size_override("font_size", 13)
	_selected_name_label.add_theme_color_override("font_color", Color(0.48, 0.94, 1.0, 1.0))
	top_row.add_child(_selected_name_label)

	var hint_lbl := Label.new()
	hint_lbl.text = "(Drag: Move  |  Cyan Corner / Pinch: Resize  |  Amber Top / Twist: Spin)"
	hint_lbl.add_theme_font_size_override("font_size", 11)
	hint_lbl.add_theme_color_override("font_color", Color(0.74, 0.80, 0.90, 0.9))
	top_row.add_child(hint_lbl)

	var controls_row := HBoxContainer.new()
	controls_row.add_theme_constant_override("separation", 8)
	vbox.add_child(controls_row)

	# Scale Slider
	var scale_lbl := Label.new()
	scale_lbl.text = "Size:"
	scale_lbl.add_theme_font_size_override("font_size", 12)
	controls_row.add_child(scale_lbl)

	_scale_slider = HSlider.new()
	_scale_slider.min_value = EditableHudElement.MIN_SCALE
	_scale_slider.max_value = EditableHudElement.MAX_SCALE
	_scale_slider.step = 0.05
	_scale_slider.value = 1.0
	_scale_slider.custom_minimum_size = Vector2(105.0, 22.0)
	_scale_slider.focus_mode = Control.FOCUS_NONE
	_scale_slider.value_changed.connect(_on_scale_slider_changed)
	controls_row.add_child(_scale_slider)

	_scale_value_label = Label.new()
	_scale_value_label.text = "1.00x"
	_scale_value_label.custom_minimum_size = Vector2(44.0, 0.0)
	_scale_value_label.add_theme_font_size_override("font_size", 12)
	controls_row.add_child(_scale_value_label)

	# Spin / Rotation Slider + Quick Angle Buttons
	var rot_lbl := Label.new()
	rot_lbl.text = "Spin:"
	rot_lbl.add_theme_font_size_override("font_size", 12)
	controls_row.add_child(rot_lbl)

	var rot_minus := _make_toolbar_btn("-15°", func(): _nudge_selected_rotation(-15.0))
	controls_row.add_child(rot_minus)

	_rot_slider = HSlider.new()
	_rot_slider.min_value = -180.0
	_rot_slider.max_value = 180.0
	_rot_slider.step = 1.0
	_rot_slider.value = 0.0
	_rot_slider.custom_minimum_size = Vector2(115.0, 22.0)
	_rot_slider.focus_mode = Control.FOCUS_NONE
	_rot_slider.value_changed.connect(_on_rot_slider_changed)
	controls_row.add_child(_rot_slider)

	var rot_plus := _make_toolbar_btn("+15°", func(): _nudge_selected_rotation(15.0))
	controls_row.add_child(rot_plus)

	var rot_zero := _make_toolbar_btn("0°", func():
		if _selected_element != null:
			_selected_element.set_rotation_deg(0.0)
	)
	controls_row.add_child(rot_zero)

	_rot_value_label = Label.new()
	_rot_value_label.text = "0°"
	_rot_value_label.custom_minimum_size = Vector2(40.0, 0.0)
	_rot_value_label.add_theme_font_size_override("font_size", 12)
	controls_row.add_child(_rot_value_label)

	# Reset Selected, Reset All, and Lock UI buttons
	controls_row.add_child(_make_toolbar_btn("Reset", _reset_selected_element))
	controls_row.add_child(_make_toolbar_btn("Reset All", _reset_all_elements))

	var lock_btn := _make_toolbar_btn("LOCK UI", func(): _set_edit_mode(false))
	_style_edit_button(lock_btn, true)
	controls_row.add_child(lock_btn)

	call_deferred("_layout_pinned_chrome", vp)


func _layout_pinned_chrome(vp: Vector2) -> void:
	if _edit_toggle_btn != null:
		_edit_toggle_btn.position = Vector2(8.0, 8.0)
	if _edit_toolbar != null:
		var tb_size := _edit_toolbar.get_combined_minimum_size()
		_edit_toolbar.size = tb_size
		_edit_toolbar.position = Vector2(maxf(104.0, (vp.x - tb_size.x) * 0.5), 8.0)


func _make_toolbar_btn(label_txt: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = label_txt
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 12)
	btn.pressed.connect(callback)
	return btn


func _style_edit_button(btn: Button, locked_highlight: bool) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.14, 0.44, 0.56, 0.94) if locked_highlight else Color(0.08, 0.11, 0.18, 0.84)
	normal.border_color = Color(0.46, 0.95, 1.0, 1.0) if locked_highlight else Color(0.44, 0.58, 0.78, 0.72)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(6)
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = normal.bg_color.lightened(0.12)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = normal.bg_color.darkened(0.12)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_font_size_override("font_size", 12)
	btn.add_theme_color_override("font_color", Color(0.95, 0.99, 1.0, 1.0))


func _make_hud_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.13, 0.78)
	style.border_color = Color(0.32, 0.44, 0.62, 0.58)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", style)
	return panel
