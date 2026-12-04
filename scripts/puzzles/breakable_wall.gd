class_name BreakableWall
extends StaticBody2D
## Asymmetric cracked stone barrier on Layer 1 (World).
## Only shatters when struck by Muscle's Heavy Smash via try_heavy_smash().
## Light attacks or Healer contact display a clear readability hint instead.

signal wall_shattered

const LAYER_WORLD := 1
const LAYER_PLAYER := 4
const LAYER_HITBOX := 16
const LAYER_HURTBOX := 32

@export var wall_size: Vector2 = Vector2(34.0, 128.0)
@export var hint_text: String = "CRACKED STONE — NEEDS MUSCLE HEAVY SMASH (Y)"
@export var accent_color: Color = Color(0.98, 0.66, 0.24, 1.0)
@export var debris_lifetime: float = 0.85
@export var hint_duration: float = 2.4

var _is_shattered: bool = false
var _collision_shape: CollisionShape2D = null
var _touch_sensor: Area2D = null
var _hint_timer: float = 0.0
var _hit_shake_timer: float = 0.0
var _debris_elapsed: float = 0.0
var _time: float = 0.0
var _debris_pieces: Array[Dictionary] = []
var _dust_puffs: Array[Dictionary] = []
var _crack_segments: Array[PackedVector2Array] = []


func _ready() -> void:
	add_to_group("breakable_walls")
	collision_layer = LAYER_WORLD
	collision_mask = 0

	_setup_collision_shape()
	_setup_touch_sensor()
	_build_crack_geometry()
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta

	if _hint_timer > 0.0:
		_hint_timer = maxf(0.0, _hint_timer - delta)

	if _hit_shake_timer > 0.0:
		_hit_shake_timer = maxf(0.0, _hit_shake_timer - delta)

	if not _dust_puffs.is_empty():
		var remaining_dust: Array[Dictionary] = []
		for puff: Dictionary in _dust_puffs:
			var life: float = puff["life"] - delta
			if life > 0.0:
				puff["life"] = life
				var pos: Vector2 = puff["pos"]
				var vel: Vector2 = puff["vel"]
				puff["pos"] = pos + vel * delta
				puff["vel"] = vel * maxf(0.0, 1.0 - delta * 4.5)
				remaining_dust.append(puff)
		_dust_puffs = remaining_dust

	if _is_shattered:
		_debris_elapsed += delta
		for piece: Dictionary in _debris_pieces:
			var vel: Vector2 = piece["vel"]
			vel.y += 780.0 * delta
			piece["vel"] = vel
			var pos: Vector2 = piece["pos"]
			piece["pos"] = pos + vel * delta
			var rot: float = piece["rot"]
			var spin: float = piece["spin"]
			piece["rot"] = rot + spin * delta
		queue_redraw()
		if _debris_elapsed >= debris_lifetime:
			queue_free()
		return

	queue_redraw()


func is_shattered() -> bool:
	return _is_shattered


func try_heavy_smash(attacker: Node2D = null) -> bool:
	if _is_shattered:
		return false
	if not _is_muscle_attacker(attacker):
		notify_light_hit(attacker)
		return false

	_shatter(attacker)
	return true


func notify_light_hit(attacker: Node2D = null) -> void:
	if _is_shattered:
		return
	show_hint()
	_hit_shake_timer = 0.22
	var push_dir := 1.0
	if attacker != null:
		push_dir = signf(global_position.x - attacker.global_position.x)
		if is_zero_approx(push_dir):
			push_dir = 1.0
	_spawn_dust_puff(push_dir)
	var vfx := _get_vfx_manager()
	if vfx != null:
		vfx.call("spawn_hit_sparks", global_position, Vector2(-push_dir, -0.2), 0.85)
	queue_redraw()


func show_hint(duration: float = -1.0) -> void:
	if _is_shattered:
		return
	_hint_timer = hint_duration if duration <= 0.0 else duration
	queue_redraw()


func _shatter(attacker: Node2D) -> void:
	_is_shattered = true
	_hint_timer = 0.0
	_debris_elapsed = 0.0

	set_deferred("collision_layer", 0)
	if _collision_shape != null:
		_collision_shape.set_deferred("disabled", true)
	if _touch_sensor != null:
		_touch_sensor.set_deferred("monitoring", false)
		_touch_sensor.set_deferred("monitorable", false)

	var impact_dir := 1.0
	if attacker != null:
		impact_dir = signf(global_position.x - attacker.global_position.x)
		if is_zero_approx(impact_dir):
			impact_dir = 1.0

	_spawn_debris_burst(impact_dir)
	var vfx := _get_vfx_manager()
	if vfx != null:
		vfx.call("spawn_heavy_explosion", global_position, 1.25)
	wall_shattered.emit()
	queue_redraw()


func _get_vfx_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/VfxManager")


func _is_muscle_attacker(attacker: Node2D) -> bool:
	if attacker == null:
		return true
	if attacker is CharacterController:
		return (attacker as CharacterController).role_id == &"muscle"
	if "role_id" in attacker:
		return attacker.get("role_id") == &"muscle"
	var parent_node := attacker.get_parent()
	if parent_node is CharacterController:
		return (parent_node as CharacterController).role_id == &"muscle"
	if parent_node != null and "role_id" in parent_node:
		return parent_node.get("role_id") == &"muscle"
	return true


func _setup_collision_shape() -> void:
	_collision_shape = get_node_or_null("CollisionShape2D") as CollisionShape2D
	if _collision_shape != null and _collision_shape.shape is RectangleShape2D:
		wall_size = (_collision_shape.shape as RectangleShape2D).size
		return

	if _collision_shape == null:
		_collision_shape = CollisionShape2D.new()
		_collision_shape.name = "CollisionShape2D"
		add_child(_collision_shape)

	var rect := RectangleShape2D.new()
	rect.size = wall_size
	_collision_shape.shape = rect


func _setup_touch_sensor() -> void:
	_touch_sensor = get_node_or_null("TouchSensor") as Area2D
	if _touch_sensor == null:
		_touch_sensor = Area2D.new()
		_touch_sensor.name = "TouchSensor"
		add_child(_touch_sensor)

		var sensor_shape := CollisionShape2D.new()
		sensor_shape.name = "CollisionShape2D"
		var rect := RectangleShape2D.new()
		rect.size = wall_size + Vector2(18.0, 4.0)
		sensor_shape.shape = rect
		_touch_sensor.add_child(sensor_shape)

	_touch_sensor.collision_layer = LAYER_HURTBOX
	_touch_sensor.collision_mask = LAYER_PLAYER | LAYER_HITBOX
	_touch_sensor.monitoring = true
	_touch_sensor.monitorable = true
	_touch_sensor.body_entered.connect(_on_sensor_body_entered)
	_touch_sensor.area_entered.connect(_on_sensor_area_entered)


func _on_sensor_body_entered(body: Node) -> void:
	if _is_shattered:
		return
	var ch := body as CharacterController
	if ch == null:
		return
	if ch.role_id == &"healer":
		show_hint()


func _on_sensor_area_entered(area: Area2D) -> void:
	if _is_shattered or area == null:
		return
	if (area.collision_layer & LAYER_HITBOX) == 0:
		return

	var is_heavy := false
	if "is_heavy_smash" in area and bool(area.get("is_heavy_smash")):
		is_heavy = true
	elif "is_heavy" in area and bool(area.get("is_heavy")):
		is_heavy = true
	elif "attack_type" in area and area.get("attack_type") == &"heavy":
		is_heavy = true

	if is_heavy:
		try_heavy_smash(area)
	else:
		notify_light_hit(area)


func _build_crack_geometry() -> void:
	_crack_segments.clear()
	var hw := wall_size.x * 0.5
	var hh := wall_size.y * 0.5

	_crack_segments.append(PackedVector2Array([
		Vector2(-hw * 0.78, -hh * 0.62),
		Vector2(-hw * 0.10, -hh * 0.34),
		Vector2(hw * 0.25, -hh * 0.08),
		Vector2(-hw * 0.18, hh * 0.22),
		Vector2(hw * 0.65, hh * 0.52),
	]))
	_crack_segments.append(PackedVector2Array([
		Vector2(hw * 0.25, -hh * 0.08),
		Vector2(hw * 0.80, -hh * 0.28),
	]))
	_crack_segments.append(PackedVector2Array([
		Vector2(-hw * 0.18, hh * 0.22),
		Vector2(-hw * 0.76, hh * 0.44),
	]))
	_crack_segments.append(PackedVector2Array([
		Vector2(-hw * 0.10, -hh * 0.34),
		Vector2(hw * 0.18, -hh * 0.78),
	]))


func _spawn_dust_puff(push_dir: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in range(6):
		var start_y := rng.randf_range(-wall_size.y * 0.35, wall_size.y * 0.35)
		_dust_puffs.append({
			"pos": Vector2(-push_dir * wall_size.x * 0.45, start_y),
			"vel": Vector2(-push_dir * rng.randf_range(35.0, 95.0), rng.randf_range(-45.0, 25.0)),
			"radius": rng.randf_range(3.0, 6.5),
			"life": rng.randf_range(0.22, 0.42),
			"max_life": 0.42,
		})


func _spawn_debris_burst(impact_dir: float) -> void:
	_debris_pieces.clear()
	var rng := RandomNumberGenerator.new()
	rng.randomize()

	var hw := wall_size.x * 0.5
	var hh := wall_size.y * 0.5

	for i in range(22):
		var is_ember := i >= 16
		var start_pos := Vector2(
			rng.randf_range(-hw * 0.85, hw * 0.85),
			rng.randf_range(-hh * 0.85, hh * 0.85)
		)
		var launch_vel := Vector2(
			impact_dir * rng.randf_range(95.0, 310.0) + rng.randf_range(-70.0, 70.0),
			rng.randf_range(-340.0, -40.0)
		)
		var size := rng.randf_range(3.0, 5.5) if is_ember else rng.randf_range(6.0, 14.0)
		var poly := PackedVector2Array()
		var sides := 4 if is_ember else rng.randi_range(4, 6)
		for s in range(sides):
			var angle := (TAU * float(s) / float(sides)) + rng.randf_range(-0.22, 0.22)
			var r := size * rng.randf_range(0.65, 1.15)
			poly.append(Vector2(cos(angle) * r, sin(angle) * r))

		var col := accent_color.lightened(0.2) if is_ember else Color(
			rng.randf_range(0.20, 0.34),
			rng.randf_range(0.22, 0.36),
			rng.randf_range(0.28, 0.42),
			1.0
		)
		_debris_pieces.append({
			"pos": start_pos,
			"vel": launch_vel,
			"rot": rng.randf_range(0.0, TAU),
			"spin": rng.randf_range(-11.0, 11.0),
			"poly": poly,
			"color": col,
		})


func _draw() -> void:
	if _is_shattered:
		_draw_debris()
		return

	var shake_x := 0.0
	if _hit_shake_timer > 0.0:
		shake_x = sin(_time * 68.0) * 3.5 * (_hit_shake_timer / 0.22)
	var offset := Vector2(shake_x, 0.0)
	var rect := Rect2(-wall_size * 0.5 + offset, wall_size)

	# Heavy weathered stone slab
	draw_rect(rect, Color(0.21, 0.23, 0.29, 1.0))

	# Stone course mortar lines for masonry readability
	var courses := maxi(3, int(wall_size.y / 28.0))
	var course_h := wall_size.y / float(courses)
	for c in range(1, courses):
		var y := rect.position.y + course_h * float(c)
		draw_line(
			Vector2(rect.position.x + 2.0, y),
			Vector2(rect.end.x - 2.0, y),
			Color(0.11, 0.13, 0.18, 0.85),
			1.5
		)

	# Subtle beveled highlight and outline
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, 4.0)), Color(0.36, 0.40, 0.49, 0.7))
	draw_rect(rect, Color(0.38, 0.42, 0.52, 0.9), false, 2.0)

	# Glowing amber fracture veins signaling Muscle Heavy Smash weakness
	var pulse := 0.65 + 0.35 * sin(_time * 3.6)
	var flash_boost := 0.35 if _hit_shake_timer > 0.0 else 0.0
	var glow_col := Color(accent_color.r, accent_color.g, accent_color.b, minf(1.0, 0.32 * pulse + flash_boost))
	var crack_col := Color(accent_color.r, accent_color.g, accent_color.b, minf(1.0, 0.82 * pulse + flash_boost))

	for seg: PackedVector2Array in _crack_segments:
		var shifted := PackedVector2Array()
		for pt in seg:
			shifted.append(pt + offset)
		draw_polyline(shifted, glow_col, 6.0, true)
		draw_polyline(shifted, Color(0.08, 0.09, 0.13, 0.95), 3.2, true)
		draw_polyline(shifted, crack_col, 1.5, true)

	# Impact dust puffs on light hits
	for puff: Dictionary in _dust_puffs:
		var life: float = puff["life"]
		var max_life: float = puff["max_life"]
		var alpha := clampf(life / maxf(0.01, max_life), 0.0, 1.0)
		var pos: Vector2 = puff["pos"]
		var rad: float = puff["radius"]
		draw_circle(pos, rad * (1.2 - alpha * 0.35), Color(0.75, 0.77, 0.84, alpha * 0.55))

	# Readability hint when touched by Healer or struck by a light attack
	if _hint_timer > 0.0:
		var font := ThemeDB.fallback_font
		if font != null:
			var fade := clampf(_hint_timer / 0.35, 0.0, 1.0)
			var font_size := 12
			var text_sz := font.get_string_size(hint_text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
			var text_pos := Vector2(-text_sz.x * 0.5, -wall_size.y * 0.5 - 16.0)
			var bg_rect := Rect2(
				Vector2(text_pos.x - 8.0, text_pos.y - text_sz.y - 2.0),
				Vector2(text_sz.x + 16.0, text_sz.y + 8.0)
			)
			draw_rect(bg_rect, Color(0.06, 0.08, 0.12, 0.82 * fade))
			draw_rect(bg_rect, Color(accent_color.r, accent_color.g, accent_color.b, 0.65 * fade), false, 1.2)
			draw_string(
				font,
				text_pos,
				hint_text,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				font_size,
				Color(1.0, 0.78, 0.40, 0.98 * fade)
			)


func _draw_debris() -> void:
	var fade := clampf(1.0 - (_debris_elapsed / maxf(0.01, debris_lifetime)), 0.0, 1.0)
	for piece: Dictionary in _debris_pieces:
		var pos: Vector2 = piece["pos"]
		var rot: float = piece["rot"]
		var poly: PackedVector2Array = piece["poly"]
		var base_col: Color = piece["color"]
		var col := Color(base_col.r, base_col.g, base_col.b, base_col.a * fade)

		var transformed := PackedVector2Array()
		var c := cos(rot)
		var s := sin(rot)
		for pt in poly:
			transformed.append(pos + Vector2(pt.x * c - pt.y * s, pt.x * s + pt.y * c))
		draw_colored_polygon(transformed, col)
