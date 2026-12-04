class_name RelicPickup
extends Area2D
## Collectible Metroidvania traversal relic pedestal.
## Unlocks the corresponding TraversalAbilities flag on the target role (Muscle or Healer)
## and emits relic_collected so PrototypeSession can show a celebratory toast banner.

signal relic_collected(relic_id: StringName, target_role: StringName, display_name: String)

const LAYER_PLAYER := 4
const BURST_DURATION := 0.95

@export var relic_id: StringName = &"double_jump"
@export var target_role: StringName = &"healer"
@export var display_name: String = "Aether Plume (Double Jump)"
@export var accent_color: Color = Color(0.45, 0.92, 1.0, 1.0)

var is_collected: bool = false

var _time: float = 0.0
var _burst_elapsed: float = 0.0
var _burst_active: bool = false
var _motes: Array[Dictionary] = []
var _icon_texture: Texture2D = null


func _ready() -> void:
	add_to_group("relic_pickups")
	collision_layer = 0
	collision_mask = LAYER_PLAYER
	monitoring = true
	monitorable = false

	_icon_texture = ItemIconLibrary.get_icon(relic_id)
	_setup_pickup_shape()
	body_entered.connect(_on_body_entered)
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta

	if _burst_active:
		_burst_elapsed += delta
		for mote: Dictionary in _motes:
			var vel: Vector2 = mote["vel"]
			vel.y -= 60.0 * delta
			mote["vel"] = vel
			var pos: Vector2 = mote["pos"]
			mote["pos"] = pos + vel * delta
		if _burst_elapsed >= BURST_DURATION:
			_burst_active = false
			_motes.clear()
			set_process(false)

	queue_redraw()


func apply_to_abilities(target_abilities: TraversalAbilities) -> bool:
	if target_abilities == null:
		return false
	match relic_id:
		&"double_jump":
			target_abilities.has_double_jump = true
			return true
		&"wall_slide_jump":
			target_abilities.has_wall_slide_jump = true
			return true
		&"wall_climb":
			target_abilities.has_wall_climb = true
			return true
		&"web_swing":
			target_abilities.has_web_swing = true
			return true
	return false


func unlock_on_character(character: CharacterController) -> bool:
	if character == null:
		return false
	if character.abilities == null:
		character.abilities = TraversalAbilities.new()
	return apply_to_abilities(character.abilities)


func _setup_pickup_shape() -> void:
	var shape_node := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape_node != null and shape_node.shape != null:
		return

	if shape_node == null:
		shape_node = CollisionShape2D.new()
		shape_node.name = "CollisionShape2D"
		shape_node.position = Vector2(0.0, -26.0)
		add_child(shape_node)

	var circle := CircleShape2D.new()
	circle.radius = 28.0
	shape_node.shape = circle


func _on_body_entered(body: Node) -> void:
	if is_collected:
		return
	var ch := body as CharacterController
	if ch == null:
		return

	_collect(ch)


func _collect(collector: CharacterController) -> void:
	is_collected = true
	_burst_active = true
	_burst_elapsed = 0.0
	set_deferred("monitoring", false)

	var recipient := _resolve_recipient(collector)
	if recipient != null:
		unlock_on_character(recipient)

	_spawn_vanish_burst()
	var vfx := _get_vfx_manager()
	if vfx != null:
		vfx.call("spawn_relic_celebration", global_position + Vector2(0.0, -34.0), 1.15)
	relic_collected.emit(relic_id, target_role, display_name)
	queue_redraw()


func _get_vfx_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/VfxManager")


func _resolve_recipient(collector: CharacterController) -> CharacterController:
	if target_role.is_empty() or collector.role_id == target_role:
		return collector

	var root: Node = get_tree().current_scene
	if root == null:
		root = get_parent()
	if root != null:
		var found := _find_character_by_role(root, target_role)
		if found != null:
			return found

	return collector


func _find_character_by_role(node: Node, role: StringName) -> CharacterController:
	if node is CharacterController:
		var ch := node as CharacterController
		if ch.role_id == role:
			return ch
	for child in node.get_children():
		var found := _find_character_by_role(child, role)
		if found != null:
			return found
	return null


func _spawn_vanish_burst() -> void:
	_motes.clear()
	var rng := RandomNumberGenerator.new()
	rng.randomize()

	var origin := Vector2(0.0, -34.0)
	for i in range(18):
		var angle := (TAU * float(i) / 18.0) + rng.randf_range(-0.18, 0.18)
		var speed := rng.randf_range(55.0, 155.0)
		_motes.append({
			"pos": origin,
			"vel": Vector2(cos(angle) * speed, sin(angle) * speed - 35.0),
			"radius": rng.randf_range(2.2, 4.8),
		})


func _draw() -> void:
	_draw_pedestal()

	if not is_collected:
		_draw_hovering_relic()
		_draw_floating_label()
	elif _burst_active:
		_draw_vanish_burst()


func _draw_pedestal() -> void:
	# Stepped stone altar flush with floor (y = 0)
	draw_rect(Rect2(Vector2(-24.0, -6.0), Vector2(48.0, 6.0)), Color(0.16, 0.19, 0.26, 1.0))
	draw_rect(Rect2(Vector2(-17.0, -14.0), Vector2(34.0, 8.0)), Color(0.22, 0.25, 0.34, 1.0))
	draw_rect(Rect2(Vector2(-20.0, -16.0), Vector2(40.0, 3.0)), Color(0.32, 0.36, 0.46, 1.0))

	var rune_alpha := 0.22 if is_collected else (0.72 + 0.28 * sin(_time * 3.0))
	var rune_col := Color(accent_color.r, accent_color.g, accent_color.b, rune_alpha)
	draw_line(Vector2(-11.0, -10.0), Vector2(11.0, -10.0), rune_col, 2.0, true)
	if not is_collected:
		draw_rect(
			Rect2(Vector2(-14.0, -19.0), Vector2(28.0, 3.0)),
			Color(accent_color.r, accent_color.g, accent_color.b, 0.35)
		)


func _draw_hovering_relic() -> void:
	var bob_y := -36.0 + sin(_time * 3.1) * 5.0
	var center := Vector2(0.0, bob_y)
	var pulse := 0.80 + 0.20 * sin(_time * 4.4)

	# Layered atmospheric aura glow
	draw_circle(center, 24.0 * pulse, Color(accent_color.r, accent_color.g, accent_color.b, 0.12))
	draw_circle(center, 15.0 * pulse, Color(accent_color.r, accent_color.g, accent_color.b, 0.22))

	# Orbiting energy motes
	for i in range(3):
		var a := _time * 2.2 + (TAU * float(i) / 3.0)
		var orbit_pos := center + Vector2(cos(a) * 18.0, sin(a) * 8.0)
		draw_circle(orbit_pos, 2.2, Color(accent_color.r, accent_color.g, accent_color.b, 0.85))

	# Render crafted 64x64 SVG relic artwork inside the crystal aura (with procedural fallback)
	if _icon_texture != null:
		var icon_sz := Vector2(36.0, 36.0)
		draw_texture_rect(_icon_texture, Rect2(center - icon_sz * 0.5, icon_sz), false, Color(1.0, 1.0, 1.0, 0.98))
	else:
		# Faceted outer crystal shell
		var outer_crystal := PackedVector2Array([
			center + Vector2(0.0, -15.0),
			center + Vector2(11.0, -2.0),
			center + Vector2(7.0, 12.0),
			center + Vector2(0.0, 16.0),
			center + Vector2(-7.0, 12.0),
			center + Vector2(-11.0, -2.0),
		])
		draw_colored_polygon(outer_crystal, Color(accent_color.r, accent_color.g, accent_color.b, 0.34))
		var outline := PackedVector2Array(outer_crystal)
		outline.append(outer_crystal[0])
		draw_polyline(outline, accent_color.lightened(0.25), 1.8, true)

		# Distinctive inner emblem per traversal relic
		_draw_relic_emblem(center)


func _draw_relic_emblem(center: Vector2) -> void:
	var bright := Color(1.0, 1.0, 1.0, 0.95)
	match relic_id:
		&"double_jump":
			# Twin upward aether wings / plume chevrons
			draw_polyline(PackedVector2Array([
				center + Vector2(-7.0, 2.0),
				center + Vector2(0.0, -6.0),
				center + Vector2(7.0, 2.0),
			]), bright, 2.2, true)
			draw_polyline(PackedVector2Array([
				center + Vector2(-5.5, 7.0),
				center + Vector2(0.0, 0.5),
				center + Vector2(5.5, 7.0),
			]), accent_color.lightened(0.45), 1.8, true)
		&"wall_slide_jump":
			# Vertical wall bar + spring kick arrow
			draw_line(center + Vector2(-6.0, -8.0), center + Vector2(-6.0, 8.0), accent_color.lightened(0.4), 2.4, true)
			draw_polyline(PackedVector2Array([
				center + Vector2(-4.0, 4.0),
				center + Vector2(6.0, -5.0),
				center + Vector2(1.0, -5.0),
			]), bright, 2.0, true)
			draw_line(center + Vector2(6.0, -5.0), center + Vector2(6.0, 0.0), bright, 2.0, true)
		&"wall_climb":
			# Heavy climbing gauntlet claw prongs
			draw_line(center + Vector2(-6.0, 6.0), center + Vector2(6.0, 6.0), bright, 2.5, true)
			draw_line(center + Vector2(-5.0, 5.0), center + Vector2(-6.5, -5.0), bright, 2.0, true)
			draw_line(center + Vector2(0.0, 5.0), center + Vector2(0.0, -7.5), bright, 2.2, true)
			draw_line(center + Vector2(5.0, 5.0), center + Vector2(6.5, -5.0), bright, 2.0, true)
		&"web_swing":
			# Spider-silk starburst + grapple cord
			draw_line(center + Vector2(0.0, -9.0), center + Vector2(0.0, 9.0), bright, 1.5, true)
			draw_line(center + Vector2(-8.0, 0.0), center + Vector2(8.0, 0.0), bright, 1.5, true)
			draw_line(center + Vector2(-6.0, -6.0), center + Vector2(6.0, 6.0), accent_color.lightened(0.4), 1.3, true)
			draw_line(center + Vector2(6.0, -6.0), center + Vector2(-6.0, 6.0), accent_color.lightened(0.4), 1.3, true)
			draw_circle(center, 3.0, bright)
		_:
			draw_circle(center, 4.5, bright)


func _draw_floating_label() -> void:
	var font := ThemeDB.fallback_font
	if font == null:
		return

	var role_tag := "[MUSCLE]" if target_role == &"muscle" else ("[HEALER]" if target_role == &"healer" else "")
	var full_label := "%s %s" % [role_tag, display_name] if not role_tag.is_empty() else display_name
	var font_size := 11
	var sz := font.get_string_size(full_label, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
	var bob_y := sin(_time * 3.1) * 3.0
	var pos := Vector2(-sz.x * 0.5, -62.0 + bob_y)

	var bg := Rect2(Vector2(pos.x - 6.0, pos.y - sz.y - 1.0), Vector2(sz.x + 12.0, sz.y + 6.0))
	draw_rect(bg, Color(0.06, 0.08, 0.13, 0.78))
	draw_rect(bg, Color(accent_color.r, accent_color.g, accent_color.b, 0.55), false, 1.0)
	draw_string(font, pos, full_label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, accent_color.lightened(0.32))


func _draw_vanish_burst() -> void:
	var progress := clampf(_burst_elapsed / BURST_DURATION, 0.0, 1.0)
	var fade := 1.0 - progress
	var origin := Vector2(0.0, -34.0)

	# Expanding luminous shockwave ring
	var ring_r := lerpf(10.0, 68.0, 1.0 - pow(1.0 - progress, 2.0))
	draw_arc(origin, ring_r, 0.0, TAU, 32, Color(accent_color.r, accent_color.g, accent_color.b, fade * 0.85), 3.0 * fade + 0.5, true)
	draw_circle(origin, lerpf(16.0, 4.0, progress), Color(1.0, 1.0, 1.0, fade * 0.55))

	# Rising sparkle motes
	for mote: Dictionary in _motes:
		var pos: Vector2 = mote["pos"]
		var rad: float = mote["radius"]
		draw_circle(pos, rad * fade, Color(accent_color.r, accent_color.g, accent_color.b, fade * 0.95))

	# Floating unlock confirmation text
	var font := ThemeDB.fallback_font
	if font != null:
		var msg := "UNLOCKED: %s" % display_name
		var font_size := 12
		var sz := font.get_string_size(msg, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
		var pos := Vector2(-sz.x * 0.5, -56.0 - progress * 28.0)
		draw_string(font, pos + Vector2(1.0, 1.0), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.04, 0.06, 0.10, fade * 0.9))
		draw_string(font, pos, msg, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1.0, 1.0, 1.0, fade))
