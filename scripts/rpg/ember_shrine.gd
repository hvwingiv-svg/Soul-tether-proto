class_name EmberShrine
extends Area2D
## Warm gothic Ember Shrine checkpoint & RPG progression hub.
## Entering activates this shrine as the respawn checkpoint and reveals the interaction prompt.
## Pressing E or tapping the shrine opens the ShrineMenu via `shrine_interacted`.

signal shrine_interacted(shrine: EmberShrine)
signal checkpoint_activated(shrine: EmberShrine)

const PROMPT_TEXT := "SHRINE: PRESS E / TAP SHRINE TO REST & LEVEL UP"

@export var shrine_id: StringName = &"shrine_01"
@export var shrine_name: String = "Sanctuary Ember Shrine"
@export var interaction_radius: float = 82.0

var is_active_checkpoint: bool = false
var players_in_range: Array[CharacterController] = []

var _time: float = 0.0
var _activate_flash: float = 0.0


func _ready() -> void:
	add_to_group("ember_shrines")
	collision_layer = 0
	collision_mask = 4 # Layer 3: Player
	monitoring = true
	monitorable = false
	z_index = -4

	if get_node_or_null("CollisionShape2D") == null:
		var col := CollisionShape2D.new()
		col.name = "CollisionShape2D"
		col.position = Vector2(0.0, -38.0)
		var shape := CircleShape2D.new()
		shape.radius = interaction_radius
		col.shape = shape
		add_child(col)

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _process(delta: float) -> void:
	_time += delta
	_activate_flash = maxf(0.0, _activate_flash - delta)
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if InputManager.is_edit_ui_mode:
		return
	if players_in_range.is_empty():
		return

	if InputMap.has_action(&"p1_interact"):
		if event.is_action_pressed(&"p1_interact"):
			interact()
			get_viewport().set_input_as_handled()
			return
	elif event is InputEventKey:
		var key_ev := event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.physical_keycode == KEY_E:
			interact()
			get_viewport().set_input_as_handled()
			return

	if event is InputEventScreenTouch:
		var touch_ev := event as InputEventScreenTouch
		if touch_ev.pressed and _is_screen_point_on_shrine(touch_ev.position):
			interact()
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseButton:
		var mouse_ev := event as InputEventMouseButton
		if mouse_ev.pressed and mouse_ev.button_index == MOUSE_BUTTON_LEFT and _is_screen_point_on_shrine(mouse_ev.position):
			interact()
			get_viewport().set_input_as_handled()
			return


func interact() -> void:
	activate_checkpoint()
	shrine_interacted.emit(self)


func activate_checkpoint() -> void:
	if not is_active_checkpoint:
		for node in get_tree().get_nodes_in_group("ember_shrines"):
			var other := node as EmberShrine
			if other != null and other != self:
				other.is_active_checkpoint = false
		is_active_checkpoint = true
		_activate_flash = 0.85
		var host := get_tree().current_scene if get_tree() != null else get_parent()
		if host != null:
			FloatingText.spawn(host, global_position + Vector2(0.0, -108.0), "EMBER SHRINE LIT", Color(1.0, 0.72, 0.28, 1.0), 17)
		checkpoint_activated.emit(self)


func get_respawn_position(role_id: StringName = &"muscle") -> Vector2:
	var x_offset := -36.0 if role_id == &"muscle" else 36.0
	return global_position + Vector2(x_offset, 0.0)


func _on_body_entered(body: Node) -> void:
	var ch := body as CharacterController
	if ch == null:
		return
	if ch not in players_in_range:
		players_in_range.append(ch)
	if not is_active_checkpoint:
		activate_checkpoint()
	queue_redraw()


func _on_body_exited(body: Node) -> void:
	var ch := body as CharacterController
	if ch == null:
		return
	players_in_range.erase(ch)
	queue_redraw()


func _is_screen_point_on_shrine(screen_pos: Vector2) -> bool:
	var world_pos := get_canvas_transform().affine_inverse() * screen_pos
	var local_pos := to_local(world_pos)
	var hit_rect := Rect2(Vector2(-56.0, -116.0), Vector2(112.0, 124.0))
	return hit_rect.has_point(local_pos)


func _draw() -> void:
	var glow_boost := 1.0 if is_active_checkpoint else 0.55
	var flicker := sin(_time * 7.5) * 0.12 + cos(_time * 13.0) * 0.06

	# 1. Warm radial shrine ambiance
	var flame_origin := Vector2(0.0, -68.0)
	draw_circle(flame_origin, 64.0 + flicker * 14.0, Color(1.0, 0.46, 0.14, 0.11 * glow_boost))
	draw_circle(flame_origin, 36.0 + flicker * 8.0, Color(1.0, 0.62, 0.20, 0.18 * glow_boost))

	if _activate_flash > 0.0:
		var t := 1.0 - clampf(_activate_flash / 0.85, 0.0, 1.0)
		draw_arc(flame_origin, lerpf(18.0, 110.0, t), 0.0, TAU, 36, Color(1.0, 0.72, 0.26, (1.0 - t) * 0.85), 4.0, true)

	# 2. Stepped Gothic Stone Base (floor at y = 0)
	draw_rect(Rect2(Vector2(-38.0, -10.0), Vector2(76.0, 10.0)), Color(0.18, 0.20, 0.26, 1.0))
	draw_rect(Rect2(Vector2(-30.0, -18.0), Vector2(60.0, 8.0)), Color(0.24, 0.26, 0.34, 1.0))
	draw_rect(Rect2(Vector2(-38.0, -10.0), Vector2(76.0, 2.0)), Color(0.38, 0.41, 0.50, 0.75))

	# 3. Carved Monolith Pillar
	var pillar := PackedVector2Array([
		Vector2(-18.0, -18.0),
		Vector2(18.0, -18.0),
		Vector2(14.0, -62.0),
		Vector2(-14.0, -62.0),
	])
	var pillar_outline := PackedVector2Array([
		Vector2(-18.0, -18.0),
		Vector2(18.0, -18.0),
		Vector2(14.0, -62.0),
		Vector2(-14.0, -62.0),
		Vector2(-18.0, -18.0),
	])
	draw_colored_polygon(pillar, Color(0.21, 0.23, 0.30, 1.0))
	draw_polyline(pillar_outline, Color(0.36, 0.39, 0.48, 0.80), 1.6, true)

	# Engraved glowing ember rune along pillar center
	var rune_col := Color(1.0, 0.60, 0.22, (0.75 + flicker) * glow_boost)
	draw_line(Vector2(0.0, -25.0), Vector2(0.0, -52.0), rune_col, 2.5, true)
	draw_line(Vector2(-6.0, -40.0), Vector2(6.0, -40.0), rune_col, 2.0, true)
	draw_circle(Vector2(0.0, -40.0), 3.2, Color(1.0, 0.86, 0.45, glow_boost))

	# 4. Iron Brazier Crown
	var bowl := PackedVector2Array([
		Vector2(-22.0, -62.0),
		Vector2(22.0, -62.0),
		Vector2(16.0, -54.0),
		Vector2(-16.0, -54.0),
	])
	draw_colored_polygon(bowl, Color(0.14, 0.15, 0.20, 1.0))
	draw_line(Vector2(-22.0, -62.0), Vector2(22.0, -62.0), Color(0.95, 0.58, 0.24, 0.75 * glow_boost), 2.2, true)

	# 5. Animated Layered Ember Flame
	var flame_h := (28.0 if is_active_checkpoint else 18.0) + flicker * 10.0
	var sway := sin(_time * 6.2) * 3.5
	var outer_flame := PackedVector2Array([
		Vector2(-11.0, -62.0),
		Vector2(sway * 0.4, -62.0 - flame_h),
		Vector2(11.0, -62.0),
	])
	draw_colored_polygon(outer_flame, Color(0.98, 0.38, 0.14, 0.90 * glow_boost))

	var mid_flame := PackedVector2Array([
		Vector2(-7.0, -62.0),
		Vector2(sway * 0.7, -62.0 - flame_h * 0.76),
		Vector2(7.0, -62.0),
	])
	draw_colored_polygon(mid_flame, Color(1.0, 0.68, 0.20, 0.95 * glow_boost))

	var core_flame := PackedVector2Array([
		Vector2(-3.5, -62.0),
		Vector2(sway * 0.3, -62.0 - flame_h * 0.45),
		Vector2(3.5, -62.0),
	])
	draw_colored_polygon(core_flame, Color(1.0, 0.96, 0.78, 0.98))

	# 6. Rising ember sparks
	for i in range(5):
		var phase := fposmod(_time * (0.65 + float(i) * 0.11) + float(i) * 0.27, 1.0)
		var spark_x := sin(_time * 3.0 + float(i) * 1.9) * (6.0 + phase * 10.0)
		var spark_y := -66.0 - phase * 46.0
		var spark_alpha := (1.0 - phase) * 0.90 * glow_boost
		draw_circle(Vector2(spark_x, spark_y), 1.8 + (1.0 - phase) * 1.4, Color(1.0, 0.78, 0.34, spark_alpha))

	# 7. Interaction Prompt Banner when either player is within range
	var font := ThemeDB.fallback_font
	if font != null and not players_in_range.is_empty():
		var font_size := 13
		var text_size := font.get_string_size(PROMPT_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var pad := Vector2(12.0, 7.0)
		var box_pos := Vector2(-text_size.x * 0.5 - pad.x, -124.0 - text_size.y - pad.y * 0.5)
		var box_size := Vector2(text_size.x + pad.x * 2.0, text_size.y + pad.y * 2.0)
		draw_rect(Rect2(box_pos, box_size), Color(0.05, 0.06, 0.10, 0.88))
		draw_rect(Rect2(box_pos, box_size), Color(1.0, 0.68, 0.28, 0.92), false, 1.5)
		draw_string(
			font,
			Vector2(-text_size.x * 0.5, -121.0),
			PROMPT_TEXT,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			font_size,
			Color(1.0, 0.90, 0.68, 1.0)
		)
