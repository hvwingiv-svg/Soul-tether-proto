class_name MovementHUD
extends CanvasLayer
## Compact on-screen HUD for Milestone 1 movement prototyping.
## Shows active control mode (Solo + AI vs 2P Local Co-op), quick keybinds,
## and a toggleable (F1) live movement/i-frame tuning overlay.

var _mode_label: Label
var _controls_label: Label
var _debug_panel: PanelContainer
var _debug_label: Label
var _debug_visible: bool = true

var _muscle: CharacterController = null
var _healer: CharacterController = null
var _tether: SoulTether = null


func _ready() -> void:
	_build_ui()


func bind_context(muscle: CharacterController, healer: CharacterController, tether: SoulTether) -> void:
	_muscle = muscle
	_healer = healer
	_tether = tether


func update_mode_banner(ai_enabled: bool, p1_controls_muscle: bool) -> void:
	if _mode_label == null:
		return
	if ai_enabled:
		var active_name := "MUSCLE (Heavy Knight)" if p1_controls_muscle else "HEALER (Airy Support)"
		var ai_name := "Healer" if p1_controls_muscle else "Muscle"
		_mode_label.text = "MODE: SOLO + AI   |   P1: %s   |   AI: %s" % [active_name, ai_name]
	else:
		var p1_name := "Muscle" if p1_controls_muscle else "Healer"
		var p2_name := "Healer" if p1_controls_muscle else "Muscle"
		_mode_label.text = "MODE: 2P LOCAL CO-OP   |   P1: %s   |   P2: %s" % [p1_name, p2_name]


func toggle_debug_overlay() -> void:
	_debug_visible = not _debug_visible
	if _debug_panel != null:
		_debug_panel.visible = _debug_visible


func _process(_delta: float) -> void:
	if not _debug_visible or _debug_label == null or _muscle == null or _healer == null:
		return

	var m_iframes := "[I-FRAMES ACTIVE]" if _muscle.is_invulnerable else "-"
	var h_iframes := "[I-FRAMES ACTIVE]" if _healer.is_invulnerable else "-"
	var dist := _tether.current_distance if _tether != null else 0.0
	var alpha := _tether.current_alpha if _tether != null else 0.0

	_debug_label.text = (
		"MOVEMENT & I-FRAME TUNING (F1 to hide)\n"
		+ "MUSCLE  | State: %-14s | Vel: (%4d, %4d) | Floor: %-5s | %s\n"
		+ "HEALER  | State: %-14s | Vel: (%4d, %4d) | Floor: %-5s | %s\n"
		+ "TETHER  | Distance: %4.0f px      | Visual Opacity: %3.0f%%       | FPS: %d"
	) % [
		String(_muscle.get_state_name()).to_upper(),
		int(_muscle.velocity.x),
		int(_muscle.velocity.y),
		str(_muscle.is_on_floor()),
		m_iframes,
		String(_healer.get_state_name()).to_upper(),
		int(_healer.velocity.x),
		int(_healer.velocity.y),
		str(_healer.is_on_floor()),
		h_iframes,
		dist,
		alpha * 100.0,
		Engine.get_frames_per_second(),
	]


func _build_ui() -> void:
	var root := MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_constant_override("margin_left", 16)
	root.add_theme_constant_override("margin_top", 12)
	root.add_theme_constant_override("margin_right", 16)
	root.add_theme_constant_override("margin_bottom", 12)
	add_child(root)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 8)
	root.add_child(vbox)

	# Top status & controls bar
	var top_panel := _make_panel()
	vbox.add_child(top_panel)

	var top_box := VBoxContainer.new()
	top_box.add_theme_constant_override("separation", 4)
	top_panel.add_child(top_box)

	_mode_label = Label.new()
	_mode_label.add_theme_font_size_override("font_size", 15)
	_mode_label.add_theme_color_override("font_color", Color(0.84, 0.94, 1.0, 1.0))
	top_box.add_child(_mode_label)

	_controls_label = Label.new()
	_controls_label.text = (
		"P1: WASD + Space (Jump) + S+Space (Drop) + L-Shift/K (Dodge/Roll)   |   "
		+ "P2: Arrows + R-Shift/Enter + R-Ctrl/Slash   |   "
		+ "Tab: Toggle AI   Q: Swap Character   R: Reset   F1: Tuning HUD"
	)
	_controls_label.add_theme_font_size_override("font_size", 12)
	_controls_label.add_theme_color_override("font_color", Color(0.68, 0.74, 0.84, 0.95))
	top_box.add_child(_controls_label)

	# Live movement tuning panel
	_debug_panel = _make_panel()
	_debug_panel.visible = _debug_visible
	vbox.add_child(_debug_panel)

	_debug_label = Label.new()
	_debug_label.add_theme_font_size_override("font_size", 13)
	_debug_label.add_theme_color_override("font_color", Color(0.78, 0.96, 0.86, 1.0))
	_debug_panel.add_child(_debug_label)


func _make_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.13, 0.78)
	style.border_color = Color(0.32, 0.44, 0.62, 0.55)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", style)
	return panel
