class_name MovementHUD
extends CanvasLayer
## Unified Android 10-point multi-touch gamepad & fully editable RPG HUD layer.
##
## Features:
## - True 10-point multi-touch: independent finger tracking across Left Stick, Right Stick,
##   A / B / X / Y buttons, L1 / R1 extra buttons, and top-right quick utility buttons.
## - Top-left EDIT UI button: unlocks EVERY GUI element — including Muscle HP/Stamina,
##   Healer HP/Mana/Shield, Shared Soul counter, Partner Compass, and Downed/Resurrect bar —
##   to move/relocate (1-finger drag), resize (cyan handle / pinch / slider), spin/rotate
##   (amber handle / twist / slider), reset, and LOCK back in place with JSON persistence.
## - Context-aware X / Y / L1 / R1 sublabels switching cleanly between Muscle and Healer kits.
## - Built-in Online Host/Join Co-op Lobby panel wired to CoopNetwork.

signal ai_toggle_requested
signal swap_character_requested
signal reset_requested
signal shrine_requested
signal coop_lobby_requested

const LAYOUT_SAVE_PATH := "user://ui_layout.json"
const MAX_TOUCH_POINTS := 10

var _muscle: CharacterController = null
var _healer: CharacterController = null
var _tether: SoulTether = null
var _muscle_combat: CombatComponent = null
var _healer_combat: CombatComponent = null
var _healer_kit: HealerCombat = null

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
var _external_modal_open: bool = false

# Interactive touch widgets for 10-point multi-touch gameplay routing
var _thumbsticks: Array[VirtualThumbstick] = []
var _virtual_buttons: Array[VirtualButton] = []
var _active_touch_map: Dictionary = {} # int finger_index -> Node
var _edit_finger_map: Dictionary = {}  # int finger_index -> EditableHudElement

# Action button refs for context-aware Muscle / Healer sublabels
var _btn_x: VirtualButton = null
var _btn_y: VirtualButton = null
var _btn_l1: VirtualButton = null
var _btn_r1: VirtualButton = null
var _p1_is_muscle: bool = true

# Dynamic HUD text & RPG bar widgets (all EditableHudElement-wrapped)
var _mode_label: Label
var _mode_panel: PanelContainer
var _mode_wrapper: EditableHudElement
var _debug_label: Label
var _debug_panel: PanelContainer
var _debug_wrapper: EditableHudElement
var _debug_visible: bool = false

var _muscle_vitals_widget: Node2D
var _muscle_vitals_wrapper: EditableHudElement
var _healer_vitals_widget: Node2D
var _healer_vitals_wrapper: EditableHudElement

var _soul_panel: PanelContainer
var _soul_label: Label
var _soul_wrapper: EditableHudElement
var _soul_count: int = 150

var _compass_widget: Node2D
var _compass_wrapper: EditableHudElement

var _resurrect_widget: Node2D
var _resurrect_wrapper: EditableHudElement

# Celebratory Toast Banner (Relics, Boss 3 Resurrection Unlock, Shared Death)
var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_timer: float = 0.0
var _toast_duration: float = 3.2

# Online Co-op Host / Join Lobby Modal
var _coop_backdrop: ColorRect
var _coop_status_label: Label
var _coop_room_label: Label
var _coop_ip_input: LineEdit
var _coop_lobby_visible: bool = false

# Live Engine Tuning Sliders Modal (Muscle, Healer, Climbing/Stamina, Fall Damage)
var _session: Node = null
var _tuning_backdrop: ColorRect
var _tuning_visible: bool = false
var _tuning_sync_callbacks: Array[Callable] = []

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

	if CoopNetwork != null:
		if not CoopNetwork.connection_state_changed.is_connected(_on_coop_status_changed):
			CoopNetwork.connection_state_changed.connect(_on_coop_status_changed)


func bind_context(muscle: CharacterController, healer: CharacterController, tether: SoulTether) -> void:
	_muscle = muscle
	_healer = healer
	_tether = tether
	if _muscle != null:
		_muscle_combat = _muscle.get_node_or_null("CombatComponent") as CombatComponent
	if _healer != null:
		_healer_combat = _healer.get_node_or_null("CombatComponent") as CombatComponent
		_healer_kit = _healer.get_node_or_null("HealerCombat") as HealerCombat
	_update_action_button_labels(_p1_is_muscle)


func bind_session(session_node: Node) -> void:
	_session = session_node
	_sync_tuning_sliders_from_session()


func toggle_tuning_panel() -> void:
	set_tuning_panel_visible(not _tuning_visible)


func set_tuning_panel_visible(show_modal: bool) -> void:
	_tuning_visible = show_modal
	if _tuning_backdrop != null:
		_tuning_backdrop.visible = show_modal
	if show_modal:
		_release_all_gameplay_touches()
		_sync_tuning_sliders_from_session()


func set_external_modal_open(is_open: bool) -> void:
	_external_modal_open = is_open
	if is_open:
		_release_all_gameplay_touches()


func is_any_modal_open() -> bool:
	return _coop_lobby_visible or _tuning_visible or _external_modal_open


func set_soul_essence(amount: int) -> void:
	_soul_count = maxi(0, amount)
	if _soul_label != null:
		_soul_label.text = "SOUL ESSENCE: %d" % _soul_count
		call_deferred("_sync_panel_wrapper_bounds", _soul_panel, _soul_wrapper)


func show_toast(message: String, accent: Color = Color(0.54, 0.96, 1.0, 1.0), duration: float = 3.4) -> void:
	if _toast_panel == null or _toast_label == null:
		return
	_toast_label.text = message
	_toast_label.add_theme_color_override("font_color", accent)
	var style := _toast_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if style != null:
		style.border_color = Color(accent.r, accent.g, accent.b, 0.92)
	_toast_duration = maxf(0.8, duration)
	_toast_timer = _toast_duration
	_toast_panel.visible = true
	_toast_panel.modulate.a = 1.0
	call_deferred("_layout_toast", _last_viewport_size)


func toggle_coop_lobby() -> void:
	set_coop_lobby_visible(not _coop_lobby_visible)


func set_coop_lobby_visible(show_modal: bool) -> void:
	_coop_lobby_visible = show_modal
	if _coop_backdrop != null:
		_coop_backdrop.visible = show_modal
	if show_modal:
		_release_all_gameplay_touches()
		_refresh_coop_lobby_labels()


func update_mode_banner(solo_switch_mode: bool, p1_controls_muscle: bool) -> void:
	_p1_is_muscle = p1_controls_muscle
	_update_action_button_labels(p1_controls_muscle)
	if _mode_label == null:
		return
	if CoopNetwork != null and CoopNetwork.is_online():
		var role_txt := "MUSCLE (Host)" if CoopNetwork.get_local_role() == &"muscle" else "HEALER (Client)"
		_mode_label.text = "ONLINE CO-OP  |  YOU: %s  |  CODE: %s" % [role_txt, CoopNetwork.get_room_code()]
	elif solo_switch_mode:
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


func _process(delta: float) -> void:
	# Toast fade-out
	if _toast_timer > 0.0 and _toast_panel != null:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0:
			_toast_panel.visible = false
		elif _toast_timer < 0.65:
			_toast_panel.modulate.a = clampf(_toast_timer / 0.65, 0.0, 1.0)

	# Redraw custom procedural HUD widgets (HP/Stamina/Mana/Compass/Resurrect)
	if _muscle_vitals_widget != null:
		_muscle_vitals_widget.queue_redraw()
	if _healer_vitals_widget != null:
		_healer_vitals_widget.queue_redraw()
	if _compass_widget != null:
		_compass_widget.queue_redraw()
	if _resurrect_widget != null:
		var show_res := _is_edit_mode or _is_resurrection_banner_active()
		_resurrect_wrapper.visible = show_res
		if show_res:
			_resurrect_widget.queue_redraw()

	# Highlight Healer's X button as REVIVE! when Muscle is downed post-Boss 3
	if _btn_x != null and not _p1_is_muscle:
		var can_revive := (
			_healer_kit != null
			and _healer_kit.resurrection_unlocked
			and _muscle_combat != null
			and _muscle_combat.is_downed
		)
		var desired_sub := "REVIVE!" if can_revive else "HEAL"
		if _btn_x.sub_label != desired_sub:
			_btn_x.sub_label = desired_sub
			_btn_x.accent_color = Color(1.0, 0.88, 0.34, 1.0) if can_revive else Color(0.36, 0.96, 0.78, 1.0)

	# Debug Tuning Panel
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


func _update_action_button_labels(for_muscle: bool) -> void:
	if _btn_x == null or _btn_y == null or _btn_l1 == null or _btn_r1 == null:
		return
	if for_muscle:
		_btn_x.sub_label = "LIGHT"
		_btn_x.accent_color = Color(0.98, 0.72, 0.34, 1.0)
		_btn_y.sub_label = "HEAVY"
		_btn_y.accent_color = Color(1.0, 0.44, 0.28, 1.0)
		_btn_l1.sub_label = "PARRY"
		_btn_l1.accent_color = Color(0.82, 0.88, 0.98, 1.0)
		_btn_r1.sub_label = "TAUNT"
		_btn_r1.accent_color = Color(1.0, 0.36, 0.34, 1.0)
	else:
		_btn_x.sub_label = "HEAL"
		_btn_x.accent_color = Color(0.36, 0.96, 0.78, 1.0)
		_btn_y.sub_label = "BUFF"
		_btn_y.accent_color = Color(1.0, 0.84, 0.34, 1.0)
		_btn_l1.sub_label = "SHIELD"
		_btn_l1.accent_color = Color(0.42, 0.92, 1.0, 1.0)
		_btn_r1.sub_label = "PUSH"
		_btn_r1.accent_color = Color(0.76, 0.56, 1.0, 1.0)


func _is_resurrection_banner_active() -> bool:
	if _muscle_combat != null and _muscle_combat.is_downed:
		return true
	if _healer_kit != null and _healer_kit.is_channeling_resurrect:
		return true
	return false


# ------------------------------------------------------------------------------
# 10-Point Multi-Touch Input Router (Gameplay Mode + Edit UI Mode)
# ------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if is_any_modal_open():
		return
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

		for i in range(_virtual_buttons.size() - 1, -1, -1):
			var btn := _virtual_buttons[i]
			if btn.is_visible_in_tree() and btn.active_finger == -1 and btn.hit_test(touch.position):
				btn.begin_touch(touch.index)
				_active_touch_map[touch.index] = btn
				get_viewport().set_input_as_handled()
				return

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

		if _selected_element != null and _selected_element.visible:
			var sel_mode := _selected_element.hit_test_edit(touch.position)
			if sel_mode != EditableHudElement.DragMode.NONE:
				_selected_element.begin_edit_touch(touch.index, touch.position, sel_mode)
				_edit_finger_map[touch.index] = _selected_element
				get_viewport().set_input_as_handled()
				return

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

	_release_all_gameplay_touches()
	_edit_finger_map.clear()

	for elem in _editable_elements:
		elem.edit_mode = enabled

	if _debug_wrapper != null:
		_debug_wrapper.visible = _debug_visible or enabled
	if _resurrect_wrapper != null:
		_resurrect_wrapper.visible = enabled or _is_resurrection_banner_active()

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
	_layout_toast(new_size)


# ------------------------------------------------------------------------------
# GUI Construction (All Editable Controls + RPG Bars + Top-Left Edit Chrome)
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

	# 3. Face Buttons Diamond (A, B, X, Y — X/Y sublabels switch dynamically with character role)
	var diamond_center := Vector2(vp.x - 136.0, vp.y - 144.0)
	var spread := 62.0

	_add_touch_button("btn_a", "Button A (Jump)", "A", "JUMP", &"p1_jump",
		diamond_center + Vector2(0.0, spread), 34.0, false, Color(0.36, 0.92, 0.68, 1.0))
	_add_touch_button("btn_b", "Button B (Dodge)", "B", "DODGE", &"p1_dodge",
		diamond_center + Vector2(spread, 0.0), 34.0, false, Color(0.98, 0.56, 0.34, 1.0))
	_btn_x = _add_touch_button("btn_x", "Button X (Light / Heal)", "X", "LIGHT", &"p1_action_x",
		diamond_center + Vector2(-spread, 0.0), 34.0, false, Color(0.98, 0.72, 0.34, 1.0))
	_btn_y = _add_touch_button("btn_y", "Button Y (Heavy / Buff)", "Y", "HEAVY", &"p1_action_y",
		diamond_center + Vector2(0.0, -spread), 34.0, false, Color(1.0, 0.44, 0.28, 1.0))

	# 4. Two Extra Buttons (L1 / Parry or Shield & R1 / Taunt or Push)
	_btn_l1 = _add_touch_button("btn_aux_1", "Extra Button 1 (L1)", "L1", "PARRY", &"p1_aux_1",
		Vector2(138.0, vp.y - 252.0), 30.0, true, Color(0.82, 0.88, 0.98, 1.0))
	_btn_r1 = _add_touch_button("btn_aux_2", "Extra Button 2 (R1)", "R1", "TAUNT", &"p1_aux_2",
		Vector2(vp.x - 136.0, vp.y - 278.0), 30.0, true, Color(1.0, 0.36, 0.34, 1.0))

	# 5. Editable Top-Right Quick Utility Touch Buttons (TUNE, SHRINE, CO-OP, 2P, Switch Char, RST, HUD)
	_add_utility_button("quick_tuning", "Engine Tuning Sliders", "TUNE", Vector2(vp.x - 538.0, 32.0),
		Color(0.36, 0.96, 0.72, 1.0), func(): toggle_tuning_panel(), Vector2(34.0, 17.0))
	_add_utility_button("quick_shrine", "Quick Shrine Menu", "SHRINE", Vector2(vp.x - 462.0, 32.0),
		Color(1.0, 0.68, 0.26, 1.0), func(): shrine_requested.emit(), Vector2(34.0, 17.0))
	_add_utility_button("quick_coop", "Quick Online Co-op", "CO-OP", Vector2(vp.x - 386.0, 32.0),
		Color(0.68, 0.56, 1.0, 1.0), func(): coop_lobby_requested.emit(), Vector2(34.0, 17.0))
	_add_utility_button("quick_ai", "Quick 2P/Solo Toggle", "2P", Vector2(vp.x - 314.0, 32.0),
		Color(0.52, 0.88, 0.98, 1.0), func(): ai_toggle_requested.emit(), Vector2(30.0, 17.0))
	_add_utility_button("quick_swap", "Switch Char Button", "Switch Char", Vector2(vp.x - 216.0, 32.0),
		Color(0.98, 0.72, 0.34, 1.0), func(): swap_character_requested.emit(), Vector2(56.0, 18.0))
	_add_utility_button("quick_reset", "Quick Reset", "RST", Vector2(vp.x - 114.0, 32.0),
		Color(0.88, 0.56, 0.64, 1.0), func(): reset_requested.emit(), Vector2(32.0, 17.0))
	_add_utility_button("quick_debug", "Quick Debug HUD", "HUD", Vector2(vp.x - 42.0, 32.0),
		Color(0.68, 0.92, 0.76, 1.0), func(): toggle_debug_overlay(), Vector2(32.0, 17.0))

	# 6. Editable Mode Status Banner (safely right of top-left EDIT UI button)
	_mode_panel = _make_hud_panel()
	_mode_label = Label.new()
	_mode_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mode_label.add_theme_font_size_override("font_size", 13)
	_mode_label.add_theme_color_override("font_color", Color(0.86, 0.95, 1.0, 1.0))
	_mode_label.text = "SOLO SWITCH  |  ACTIVE: MUSCLE (Heavy Knight)  |  STANDBY: Healer"
	_mode_panel.add_child(_mode_label)
	_mode_wrapper = _wrap_editable("mode_banner", "Status Banner", Vector2(360.0, 26.0), Vector2(220.0, 16.0), _mode_panel)
	call_deferred("_sync_panel_wrapper_bounds", _mode_panel, _mode_wrapper)

	# 7. Editable Muscle HP / Stamina / Shield / Empower HUD Bar
	_muscle_vitals_widget = _VitalsBarDrawer.new()
	_muscle_vitals_widget.set("hud_owner", self)
	_muscle_vitals_widget.set("is_muscle", true)
	_muscle_vitals_wrapper = _wrap_editable("muscle_vitals", "Muscle HP & Stamina", Vector2(138.0, 82.0), Vector2(124.0, 30.0), _muscle_vitals_widget)

	# 8. Editable Healer HP / Mana / Shield / Resurrect HUD Bar
	_healer_vitals_widget = _VitalsBarDrawer.new()
	_healer_vitals_widget.set("hud_owner", self)
	_healer_vitals_widget.set("is_muscle", false)
	_healer_vitals_wrapper = _wrap_editable("healer_vitals", "Healer HP & Mana", Vector2(398.0, 82.0), Vector2(124.0, 30.0), _healer_vitals_widget)

	# 9. Editable Shared Soul Essence Counter
	_soul_panel = _make_hud_panel()
	var soul_style := _soul_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if soul_style != null:
		soul_style.border_color = Color(0.45, 0.92, 1.0, 0.78)
	_soul_label = Label.new()
	_soul_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_soul_label.add_theme_font_size_override("font_size", 14)
	_soul_label.add_theme_color_override("font_color", Color(0.58, 0.96, 1.0, 1.0))
	_soul_label.text = "SOUL ESSENCE: %d" % _soul_count
	_soul_panel.add_child(_soul_label)
	_soul_wrapper = _wrap_editable("soul_counter", "Shared Soul Counter", Vector2(624.0, 82.0), Vector2(86.0, 18.0), _soul_panel)
	call_deferred("_sync_panel_wrapper_bounds", _soul_panel, _soul_wrapper)

	# 10. Editable Off-Screen Partner Compass Indicator
	_compass_widget = _PartnerCompassDrawer.new()
	_compass_widget.set("hud_owner", self)
	_compass_wrapper = _wrap_editable("partner_compass", "Partner Compass", Vector2(vp.x * 0.5, 134.0), Vector2(118.0, 20.0), _compass_widget)

	# 11. Editable Downed Bleed-Out / Resurrection Channel Progress Bar
	_resurrect_widget = _ResurrectBarDrawer.new()
	_resurrect_widget.set("hud_owner", self)
	_resurrect_wrapper = _wrap_editable("resurrect_banner", "Downed / Resurrect Bar", Vector2(vp.x * 0.5, vp.y * 0.28), Vector2(210.0, 28.0), _resurrect_widget)
	_resurrect_wrapper.visible = false

	# 12. Editable Live Movement & Touch Tuning Panel (hidden by default; toggle via HUD or F1)
	_debug_panel = _make_hud_panel()
	_debug_label = Label.new()
	_debug_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_debug_label.add_theme_font_size_override("font_size", 12)
	_debug_label.add_theme_color_override("font_color", Color(0.78, 0.96, 0.86, 1.0))
	_debug_label.text = "MUSCLE | IDLE | Vel (0,0)\nHEALER | IDLE | Vel (0,0)\nTETHER | Dist 0px\nTOUCH  | Fingers 0/10"
	_debug_panel.add_child(_debug_label)
	_debug_wrapper = _wrap_editable("tuning_panel", "Tuning Overlay", Vector2(265.0, 178.0), Vector2(248.0, 44.0), _debug_panel)
	_debug_wrapper.visible = _debug_visible
	call_deferred("_sync_panel_wrapper_bounds", _debug_panel, _debug_wrapper)

	# 13. Non-blocking Toast Banner (Relics / Boss 3 / Shared Death)
	_toast_panel = _make_hud_panel()
	_toast_panel.z_index = 45
	_toast_panel.visible = false
	_toast_label = Label.new()
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 16)
	_toast_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.50, 1.0))
	_toast_panel.add_child(_toast_label)
	add_child(_toast_panel)

	# 14. Online Co-op Host/Join Lobby Modal + Live Engine Tuning Sliders Modal
	_build_coop_lobby_modal()
	_build_tuning_modal()

	# 15. Pinned Top-Left EDIT UI / LOCK UI Button + Top-Center Edit Inspector Toolbar
	_build_pinned_edit_chrome(vp)


func _build_tuning_modal() -> void:
	_tuning_backdrop = ColorRect.new()
	_tuning_backdrop.name = "EngineTuningBackdrop"
	_tuning_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tuning_backdrop.color = Color(0.03, 0.04, 0.08, 0.78)
	_tuning_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_tuning_backdrop.z_index = 58
	_tuning_backdrop.visible = false
	add_child(_tuning_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tuning_backdrop.add_child(center)

	var card := _make_hud_panel()
	card.custom_minimum_size = Vector2(720.0, 500.0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var st := card.get_theme_stylebox("panel") as StyleBoxFlat
	if st != null:
		st.bg_color = Color(0.07, 0.09, 0.14, 0.97)
		st.border_color = Color(0.38, 0.94, 0.76, 0.92)
		st.set_border_width_all(2)
		st.set_corner_radius_all(10)
		st.content_margin_left = 18
		st.content_margin_right = 18
		st.content_margin_top = 14
		st.content_margin_bottom = 14
	center.add_child(card)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 10)
	card.add_child(root_vbox)

	var header := Label.new()
	header.text = "ENGINE TUNING SLIDERS (SYNCED LIVE WITH INSPECTOR)"
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_theme_font_size_override("font_size", 15)
	header.add_theme_color_override("font_color", Color(0.48, 0.98, 0.80, 1.0))
	root_vbox.add_child(header)

	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.custom_minimum_size = Vector2(680.0, 380.0)
	root_vbox.add_child(tabs)

	# Tab 1: Muscle
	var muscle_box := _make_tuning_tab(tabs, "Muscle")
	_add_tuning_slider_row(muscle_box, "Move Speed", "muscle_move_speed", 80.0, 650.0, 5.0, "px/s")
	_add_tuning_slider_row(muscle_box, "Walk Speed Ratio", "muscle_walk_ratio", 0.25, 0.85, 0.05, "x")
	_add_tuning_slider_row(muscle_box, "Ground Acceleration", "muscle_ground_accel", 300.0, 4000.0, 50.0, "")
	_add_tuning_slider_row(muscle_box, "Jump Velocity", "muscle_jump_velocity", -900.0, -250.0, 5.0, "")
	_add_tuning_slider_row(muscle_box, "Gravity (Rise)", "muscle_gravity_rise", 300.0, 3500.0, 20.0, "")
	_add_tuning_slider_row(muscle_box, "Gravity (Fall)", "muscle_gravity_fall", 300.0, 4000.0, 20.0, "")
	_add_tuning_slider_row(muscle_box, "Max Fall Speed", "muscle_max_fall_speed", 300.0, 1500.0, 20.0, "")
	_add_tuning_slider_row(muscle_box, "Dodge Roll Speed", "muscle_dodge_speed", 150.0, 800.0, 10.0, "")
	_add_tuning_slider_row(muscle_box, "Starting Health (HP)", "muscle_starting_hp", 20.0, 500.0, 5.0, "HP")
	_add_tuning_slider_row(muscle_box, "Starting Stamina", "muscle_starting_stamina", 10.0, 400.0, 5.0, "ST")
	_add_tuning_slider_row(muscle_box, "Stamina Regen / s", "muscle_stamina_regen", 5.0, 120.0, 1.0, "/s")
	_add_tuning_slider_row(muscle_box, "Stamina Regen Delay", "muscle_stamina_regen_delay", 0.1, 3.0, 0.05, "s")
	_add_tuning_slider_row(muscle_box, "Starting Mana", "muscle_starting_mana", 0.0, 400.0, 5.0, "MP")
	_add_tuning_slider_row(muscle_box, "Mana Regen / s", "muscle_mana_regen", 0.0, 80.0, 1.0, "/s")

	# Tab 2: Healer
	var healer_box := _make_tuning_tab(tabs, "Healer")
	_add_tuning_slider_row(healer_box, "Move Speed", "healer_move_speed", 80.0, 700.0, 5.0, "px/s")
	_add_tuning_slider_row(healer_box, "Walk Speed Ratio", "healer_walk_ratio", 0.25, 0.85, 0.05, "x")
	_add_tuning_slider_row(healer_box, "Ground Acceleration", "healer_ground_accel", 300.0, 5000.0, 50.0, "")
	_add_tuning_slider_row(healer_box, "Jump Velocity", "healer_jump_velocity", -950.0, -250.0, 5.0, "")
	_add_tuning_slider_row(healer_box, "Gravity (Rise)", "healer_gravity_rise", 250.0, 3500.0, 20.0, "")
	_add_tuning_slider_row(healer_box, "Gravity (Fall)", "healer_gravity_fall", 250.0, 4000.0, 20.0, "")
	_add_tuning_slider_row(healer_box, "Max Fall Speed", "healer_max_fall_speed", 250.0, 1500.0, 20.0, "")
	_add_tuning_slider_row(healer_box, "Airy Dash Speed", "healer_dodge_speed", 200.0, 1000.0, 10.0, "")
	_add_tuning_slider_row(healer_box, "Starting Health (HP)", "healer_starting_hp", 20.0, 500.0, 5.0, "HP")
	_add_tuning_slider_row(healer_box, "Starting Stamina", "healer_starting_stamina", 0.0, 400.0, 5.0, "ST")
	_add_tuning_slider_row(healer_box, "Stamina Regen / s", "healer_stamina_regen", 0.0, 120.0, 1.0, "/s")
	_add_tuning_slider_row(healer_box, "Stamina Regen Delay", "healer_stamina_regen_delay", 0.1, 3.0, 0.05, "s")
	_add_tuning_slider_row(healer_box, "Starting Mana", "healer_starting_mana", 0.0, 400.0, 5.0, "MP")
	_add_tuning_slider_row(healer_box, "Mana Regen / s", "healer_mana_regen", 0.0, 80.0, 1.0, "/s")

	# Tab 3: Climbing & Stamina
	var climb_box := _make_tuning_tab(tabs, "Climbing & Stamina")
	_add_tuning_toggle_row(climb_box, "Muscle Can Climb / Mantle", "muscle_can_climb")
	_add_tuning_slider_row(climb_box, "Climb Speed", "muscle_climb_speed", 40.0, 320.0, 5.0, "px/s")
	_add_tuning_slider_row(climb_box, "Climb-Jump Velocity", "muscle_climb_jump_velocity", -650.0, -140.0, 10.0, "")
	_add_tuning_slider_row(climb_box, "Climb Stamina Drain / s", "muscle_climb_stamina_per_sec", 0.0, 60.0, 1.0, "/s")
	_add_tuning_slider_row(climb_box, "Climb-Jump Stamina Cost", "muscle_climb_jump_stamina_cost", 0.0, 60.0, 1.0, "ST")
	_add_tuning_slider_row(climb_box, "Wall-Idle Stamina Drain / s", "muscle_climb_idle_drain", 0.0, 20.0, 0.5, "/s")
	_add_tuning_slider_row(climb_box, "Mantle Duration", "muscle_mantle_duration", 0.15, 0.70, 0.02, "s")
	_add_tuning_slider_row(climb_box, "Exhausted Regen Delay", "muscle_exhausted_regen_delay", 0.3, 3.0, 0.1, "s")

	# Tab 4: Fall Damage
	var fall_box := _make_tuning_tab(tabs, "Fall Damage")
	_add_tuning_toggle_row(fall_box, "Enable Fall Damage", "fall_damage_enabled")
	_add_tuning_slider_row(fall_box, "Min Damage Fall Height", "fall_damage_min_height", 60.0, 900.0, 10.0, "px")
	_add_tuning_slider_row(fall_box, "Damage At/Above Height", "fall_damage_amount", 0.0, 200.0, 1.0, "HP")
	_add_tuning_slider_row(fall_box, "Extra Damage / 100px", "fall_damage_per_100px", 0.0, 100.0, 1.0, "HP")
	_add_tuning_slider_row(fall_box, "Healer Fall Dmg Mult", "healer_fall_damage_multiplier", 0.0, 2.0, 0.05, "x")

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	root_vbox.add_child(footer)

	var refill_btn := _make_toolbar_btn("APPLY & REFILL VITALS", func():
		if _session != null and _session.has_method("apply_tuning_sliders"):
			_session.call("apply_tuning_sliders", true)
	)
	refill_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	refill_btn.custom_minimum_size = Vector2(0.0, 38.0)
	_style_edit_button(refill_btn, true)
	footer.add_child(refill_btn)

	var close_btn := _make_toolbar_btn("CLOSE", func(): set_tuning_panel_visible(false))
	close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_btn.custom_minimum_size = Vector2(0.0, 38.0)
	_style_edit_button(close_btn, false)
	footer.add_child(close_btn)


func _make_tuning_tab(tabs: TabContainer, tab_title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = tab_title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	scroll.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)
	return vbox


func _add_tuning_slider_row(
	parent: VBoxContainer,
	label_text: String,
	prop_name: String,
	min_v: float,
	max_v: float,
	step_v: float,
	suffix: String
) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(210.0, 0.0)
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(0.88, 0.94, 1.0, 0.96))
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(240.0, 22.0)
	slider.focus_mode = Control.FOCUS_NONE
	row.add_child(slider)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(88.0, 0.0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_font_size_override("font_size", 13)
	val_lbl.add_theme_color_override("font_color", Color(0.46, 0.96, 0.80, 1.0))
	row.add_child(val_lbl)

	var format_val := func(v: float) -> String:
		var num_str := "%.2f" % v if step_v < 0.1 else ("%.1f" % v if step_v < 1.0 else "%d" % int(roundf(v)))
		return "%s %s" % [num_str, suffix] if not suffix.is_empty() else num_str

	slider.value_changed.connect(func(v: float):
		val_lbl.text = format_val.call(v)
		if _session != null:
			_session.set(prop_name, v)
			if _session.has_method("apply_tuning_sliders"):
				_session.call("apply_tuning_sliders", false)
	)

	_tuning_sync_callbacks.append(func():
		if _session == null:
			return
		var cur_v := float(_session.get(prop_name))
		slider.set_value_no_signal(cur_v)
		val_lbl.text = format_val.call(cur_v)
	)


func _add_tuning_toggle_row(parent: VBoxContainer, label_text: String, prop_name: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(0.88, 0.94, 1.0, 0.96))
	row.add_child(lbl)

	var chk := CheckButton.new()
	chk.focus_mode = Control.FOCUS_NONE
	row.add_child(chk)

	chk.toggled.connect(func(on: bool):
		if _session != null:
			_session.set(prop_name, on)
			if _session.has_method("apply_tuning_sliders"):
				_session.call("apply_tuning_sliders", false)
	)

	_tuning_sync_callbacks.append(func():
		if _session == null:
			return
		chk.set_pressed_no_signal(bool(_session.get(prop_name)))
	)


func _sync_tuning_sliders_from_session() -> void:
	if _session == null:
		return
	for cb in _tuning_sync_callbacks:
		cb.call()


func _build_coop_lobby_modal() -> void:
	_coop_backdrop = ColorRect.new()
	_coop_backdrop.name = "CoopLobbyBackdrop"
	_coop_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_coop_backdrop.color = Color(0.03, 0.04, 0.08, 0.78)
	_coop_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_coop_backdrop.z_index = 55
	_coop_backdrop.visible = false
	add_child(_coop_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_coop_backdrop.add_child(center)

	var card := _make_hud_panel()
	card.custom_minimum_size = Vector2(520.0, 310.0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var st := card.get_theme_stylebox("panel") as StyleBoxFlat
	if st != null:
		st.bg_color = Color(0.08, 0.09, 0.15, 0.97)
		st.border_color = Color(0.56, 0.68, 1.0, 0.90)
		st.set_border_width_all(2)
		st.set_corner_radius_all(10)
		st.content_margin_left = 20
		st.content_margin_right = 20
		st.content_margin_top = 16
		st.content_margin_bottom = 16
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	var title := Label.new()
	title.text = "ONLINE 2P CO-OP LOBBY (HOST = MUSCLE · CLIENT = HEALER)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(0.76, 0.86, 1.0, 1.0))
	vbox.add_child(title)

	_coop_status_label = Label.new()
	_coop_status_label.text = "Status: Offline (Solo Switch)"
	_coop_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_coop_status_label.add_theme_font_size_override("font_size", 14)
	_coop_status_label.add_theme_color_override("font_color", Color(0.52, 0.96, 0.84, 1.0))
	vbox.add_child(_coop_status_label)

	_coop_room_label = Label.new()
	_coop_room_label.text = "Room Code: ----  |  Port: 24567"
	_coop_room_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_coop_room_label.add_theme_font_size_override("font_size", 13)
	_coop_room_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.42, 1.0))
	vbox.add_child(_coop_room_label)

	var host_btn := _make_toolbar_btn("HOST ONLINE CO-OP (AS MUSCLE)", func():
		if CoopNetwork != null:
			CoopNetwork.host_game()
			_refresh_coop_lobby_labels()
	)
	host_btn.custom_minimum_size = Vector2(0.0, 42.0)
	_style_edit_button(host_btn, true)
	vbox.add_child(host_btn)

	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 10)
	vbox.add_child(join_row)

	_coop_ip_input = LineEdit.new()
	_coop_ip_input.text = "127.0.0.1"
	_coop_ip_input.placeholder_text = "Host IP (e.g. 192.168.1.20)"
	_coop_ip_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_coop_ip_input.custom_minimum_size = Vector2(220.0, 40.0)
	join_row.add_child(_coop_ip_input)

	var join_btn := _make_toolbar_btn("JOIN AS HEALER", func():
		if CoopNetwork != null:
			CoopNetwork.join_game(_coop_ip_input.text)
			_refresh_coop_lobby_labels()
	)
	join_btn.custom_minimum_size = Vector2(150.0, 40.0)
	_style_edit_button(join_btn, false)
	join_row.add_child(join_btn)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	vbox.add_child(footer)

	var disc_btn := _make_toolbar_btn("DISCONNECT (SOLO)", func():
		if CoopNetwork != null:
			CoopNetwork.disconnect_session()
			_refresh_coop_lobby_labels()
	)
	disc_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	disc_btn.custom_minimum_size = Vector2(0.0, 40.0)
	_style_edit_button(disc_btn, false)
	footer.add_child(disc_btn)

	var close_btn := _make_toolbar_btn("CLOSE", func(): set_coop_lobby_visible(false))
	close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_btn.custom_minimum_size = Vector2(0.0, 40.0)
	_style_edit_button(close_btn, false)
	footer.add_child(close_btn)


func _on_coop_status_changed(status_text: String) -> void:
	if _coop_status_label != null:
		_coop_status_label.text = "Status: %s" % status_text
	_refresh_coop_lobby_labels()
	show_toast("CO-OP: %s" % status_text, Color(0.68, 0.84, 1.0, 1.0), 2.8)


func _refresh_coop_lobby_labels() -> void:
	if CoopNetwork == null or _coop_room_label == null:
		return
	var code := CoopNetwork.get_room_code()
	_coop_room_label.text = "Room Code: %s  |  Port: %d" % [code if not code.is_empty() else "----", CoopNetwork.default_port]


func _layout_toast(vp: Vector2) -> void:
	if _toast_panel == null:
		return
	var sz := _toast_panel.get_combined_minimum_size()
	_toast_panel.size = sz
	_toast_panel.position = Vector2((vp.x - sz.x) * 0.5, 114.0)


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
) -> VirtualButton:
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
	return btn


func _add_utility_button(
	id: String,
	elem_name: String,
	label_txt: String,
	default_pos: Vector2,
	color: Color,
	callback: Callable,
	half_size: Vector2 = Vector2(34.0, 17.0)
) -> void:
	var btn := VirtualButton.new()
	btn.button_label = label_txt
	btn.sub_label = ""
	btn.is_pill = true
	btn.pill_half_size = half_size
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

	var rot_lbl := Label.new()
	rot_lbl.text = "Spin:"
	rot_lbl.add_theme_font_size_override("font_size", 12)
	controls_row.add_child(rot_lbl)

	controls_row.add_child(_make_toolbar_btn("-15°", func(): _nudge_selected_rotation(-15.0)))

	_rot_slider = HSlider.new()
	_rot_slider.min_value = -180.0
	_rot_slider.max_value = 180.0
	_rot_slider.step = 1.0
	_rot_slider.value = 0.0
	_rot_slider.custom_minimum_size = Vector2(115.0, 22.0)
	_rot_slider.focus_mode = Control.FOCUS_NONE
	_rot_slider.value_changed.connect(_on_rot_slider_changed)
	controls_row.add_child(_rot_slider)

	controls_row.add_child(_make_toolbar_btn("+15°", func(): _nudge_selected_rotation(15.0)))
	controls_row.add_child(_make_toolbar_btn("0°", func():
		if _selected_element != null:
			_selected_element.set_rotation_deg(0.0)
	))

	_rot_value_label = Label.new()
	_rot_value_label.text = "0°"
	_rot_value_label.custom_minimum_size = Vector2(40.0, 0.0)
	_rot_value_label.add_theme_font_size_override("font_size", 12)
	controls_row.add_child(_rot_value_label)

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
	style.bg_color = Color(0.06, 0.08, 0.13, 0.80)
	style.border_color = Color(0.32, 0.44, 0.62, 0.58)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", style)
	return panel


# ------------------------------------------------------------------------------
# Procedural Editable RPG HUD Sub-Widgets (Inner Classes)
# ------------------------------------------------------------------------------

class _VitalsBarDrawer extends Node2D:
	var hud_owner: MovementHUD = null
	var is_muscle: bool = true

	func _draw() -> void:
		if hud_owner == null:
			return
		var comp: CombatComponent = hud_owner._muscle_combat if is_muscle else hud_owner._healer_combat
		var rect := Rect2(Vector2(-120.0, -28.0), Vector2(240.0, 56.0))
		var accent := Color(0.98, 0.64, 0.26, 1.0) if is_muscle else Color(0.42, 0.92, 1.0, 1.0)

		draw_rect(rect, Color(0.06, 0.08, 0.13, 0.84))
		draw_rect(rect, Color(accent.r, accent.g, accent.b, 0.65), false, 1.5)

		var hp := 100.0
		var max_hp := 100.0
		var res := 100.0
		var max_res := 100.0
		var shield := 0.0
		var empowered := false
		var downed := false
		var exhausted := false
		if comp != null and comp.stats != null:
			hp = comp.current_hp
			max_hp = comp.stats.get_effective_max_hp()
			shield = comp.shield_hp
			empowered = comp.empower_timer > 0.0
			downed = comp.is_downed
			exhausted = comp.is_exhausted
			if is_muscle:
				res = comp.current_stamina
				max_res = comp.stats.get_effective_max_stamina()
			else:
				res = comp.current_mana
				max_res = comp.stats.get_effective_max_mana()

		var font := ThemeDB.fallback_font
		var header_txt := "MUSCLE" if is_muscle else "HEALER"
		if downed:
			header_txt += " [DOWNED!]"
		elif is_muscle and exhausted:
			header_txt += " [EXHAUSTED!]"
		elif empowered:
			header_txt += " [EMPOWERED]"
		elif not is_muscle and hud_owner._healer_kit != null and hud_owner._healer_kit.resurrection_unlocked:
			header_txt += " [RESURRECT]"

		if font != null:
			draw_string(font, Vector2(-112.0, -14.0), header_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, accent)
			var hp_txt := "%d/%d" % [int(roundf(hp)), int(roundf(max_hp))]
			if shield > 0.5:
				hp_txt += " (+%d)" % int(roundf(shield))
			var sz := font.get_string_size(hp_txt, HORIZONTAL_ALIGNMENT_RIGHT, -1, 11)
			draw_string(font, Vector2(112.0 - sz.x, -14.0), hp_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.94, 0.96, 1.0, 0.95))

		# HP Bar + Spirit Ward Overlay
		var hp_rect := Rect2(Vector2(-112.0, -8.0), Vector2(224.0, 13.0))
		draw_rect(hp_rect, Color(0.14, 0.08, 0.11, 0.95))
		var hp_ratio := clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
		var hp_col := Color(0.88, 0.24, 0.26, 1.0) if is_muscle else Color(0.28, 0.86, 0.62, 1.0)
		draw_rect(Rect2(hp_rect.position, Vector2(hp_rect.size.x * hp_ratio, hp_rect.size.y)), hp_col)
		if shield > 0.5:
			var shield_ratio := clampf(shield / maxf(1.0, max_hp), 0.0, 1.0)
			draw_rect(Rect2(hp_rect.position, Vector2(hp_rect.size.x * shield_ratio, 4.0)), Color(0.45, 0.96, 1.0, 0.95))

		# Stamina (Muscle) or Mana (Healer) Bar
		var res_rect := Rect2(Vector2(-112.0, 10.0), Vector2(224.0, 10.0))
		draw_rect(res_rect, Color(0.10, 0.11, 0.16, 0.95))
		var res_ratio := clampf(res / maxf(1.0, max_res), 0.0, 1.0)
		var res_col := Color(0.95, 0.76, 0.24, 1.0) if is_muscle else Color(0.32, 0.72, 1.0, 1.0)
		if is_muscle:
			if exhausted:
				res_col = Color(1.0, 0.24, 0.22, 1.0)
			elif res_ratio < 0.30:
				res_col = Color(1.0, 0.50, 0.20, 1.0)
		draw_rect(Rect2(res_rect.position, Vector2(res_rect.size.x * res_ratio, res_rect.size.y)), res_col)


class _PartnerCompassDrawer extends Node2D:
	var hud_owner: MovementHUD = null

	func _draw() -> void:
		if hud_owner == null or hud_owner._muscle == null or hud_owner._healer == null:
			return

		var active := hud_owner._muscle if hud_owner._p1_is_muscle else hud_owner._healer
		var partner := hud_owner._healer if hud_owner._p1_is_muscle else hud_owner._muscle
		var partner_combat := hud_owner._healer_combat if hud_owner._p1_is_muscle else hud_owner._muscle_combat
		var delta_vec := partner.global_position - active.global_position
		var dist := delta_vec.length()

		if dist < 440.0 and not hud_owner._is_edit_mode and (partner_combat == null or not partner_combat.is_downed):
			return

		var rect := Rect2(Vector2(-114.0, -18.0), Vector2(228.0, 36.0))
		var is_downed := partner_combat != null and partner_combat.is_downed
		var accent := Color(1.0, 0.34, 0.28, 1.0) if is_downed else (Color(0.42, 0.92, 1.0, 1.0) if hud_owner._p1_is_muscle else Color(0.98, 0.68, 0.28, 1.0))

		draw_rect(rect, Color(0.06, 0.08, 0.13, 0.84))
		draw_rect(rect, Color(accent.r, accent.g, accent.b, 0.82), false, 1.6)

		var dir := delta_vec.normalized() if dist > 1.0 else Vector2.RIGHT
		var arrow_origin := Vector2(-92.0, 0.0)
		var tip := arrow_origin + dir * 11.0
		var perp := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([
			tip,
			arrow_origin - dir * 6.0 + perp * 6.0,
			arrow_origin - dir * 6.0 - perp * 6.0,
		]), accent)

		var font := ThemeDB.fallback_font
		if font != null:
			var p_name := "HEALER" if hud_owner._p1_is_muscle else "MUSCLE"
			var status := "DOWNED!" if is_downed else ("%dpx" % int(roundf(dist)))
			var msg := "PARTNER %s · %s" % [p_name, status]
			draw_string(font, Vector2(-72.0, 5.0), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.95, 0.98, 1.0, 0.96))


class _ResurrectBarDrawer extends Node2D:
	var hud_owner: MovementHUD = null

	func _draw() -> void:
		if hud_owner == null:
			return
		var rect := Rect2(Vector2(-206.0, -26.0), Vector2(412.0, 52.0))
		var channeling := hud_owner._healer_kit != null and hud_owner._healer_kit.is_channeling_resurrect
		var downed := hud_owner._muscle_combat != null and hud_owner._muscle_combat.is_downed

		var border_col := Color(1.0, 0.88, 0.34, 0.95) if channeling else Color(1.0, 0.36, 0.28, 0.95)
		draw_rect(rect, Color(0.06, 0.05, 0.10, 0.90))
		draw_rect(rect, border_col, false, 2.0)

		var font := ThemeDB.fallback_font
		var title := "DOWNED / RESURRECT BAR (PREVIEW)"
		var ratio := 0.65
		var fill_col := Color(1.0, 0.84, 0.32, 1.0)

		if channeling:
			ratio = hud_owner._healer_kit.channel_progress
			var bleed := hud_owner._muscle_combat.downed_timer if downed else 0.0
			title = "CHANNELING RESURRECTION (%.0f%%) · MOVE TO CANCEL · %.1fs LEFT" % [ratio * 100.0, bleed]
			fill_col = Color(1.0, 0.88, 0.34, 1.0)
		elif downed:
			ratio = clampf(hud_owner._muscle_combat.downed_timer / maxf(0.1, hud_owner._muscle_combat.downed_max_time), 0.0, 1.0)
			title = "MUSCLE DOWNED! %.1fs · SWAP TO HEALER & HOLD X TO RESURRECT" % hud_owner._muscle_combat.downed_timer
			fill_col = Color(1.0, 0.32, 0.28, 1.0)

		if font != null:
			var sz := font.get_string_size(title, HORIZONTAL_ALIGNMENT_CENTER, -1, 12)
			draw_string(font, Vector2(-sz.x * 0.5, -8.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.96, 0.86, 1.0))

		var bar_rect := Rect2(Vector2(-190.0, 2.0), Vector2(380.0, 14.0))
		draw_rect(bar_rect, Color(0.16, 0.12, 0.20, 0.95))
		draw_rect(Rect2(bar_rect.position, Vector2(bar_rect.size.x * clampf(ratio, 0.0, 1.0), bar_rect.size.y)), fill_col)
