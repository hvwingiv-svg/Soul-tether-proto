class_name FragileBridge
extends StaticBody2D
## Asymmetric weight-sensitive crystal/timber bridge on Layer 1 (World).
## - Healer (lightweight) walks/runs across safely while the bridge gently shimmers.
## - Muscle (heavy armor) overloads the span: violent 0.35s shake + "TOO HEAVY!" warning,
##   then collapse with disabled collision until it reforms after respawn_delay seconds.

signal bridge_collapsed
signal bridge_reformed

enum BridgeState {
	INTACT,
	SHAKING,
	COLLAPSED,
}

const LAYER_WORLD := 1
const LAYER_PLAYER := 4

@export var bridge_size: Vector2 = Vector2(180.0, 18.0)
@export var respawn_delay: float = 4.0
@export var collapse_warning_time: float = 0.35
@export var warning_text: String = "TOO HEAVY!"
@export var healer_shimmer_color: Color = Color(0.45, 0.92, 1.0, 1.0)
@export var danger_color: Color = Color(1.0, 0.42, 0.30, 1.0)

var state: BridgeState = BridgeState.INTACT

var _collision_shape: CollisionShape2D = null
var _weight_sensor: Area2D = null
var _bodies_on_bridge: Array[CharacterController] = []
var _state_timer: float = 0.0
var _shimmer_strength: float = 0.0
var _reform_flash: float = 0.0
var _time: float = 0.0
var _shards: Array[Dictionary] = []


func _ready() -> void:
	add_to_group("fragile_bridges")
	collision_layer = LAYER_WORLD
	collision_mask = 0

	_setup_collision_shape()
	_setup_weight_sensor()
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta

	if _reform_flash > 0.0:
		_reform_flash = maxf(0.0, _reform_flash - delta * 2.5)

	var target_shimmer := 1.0 if (state == BridgeState.INTACT and _has_healer_on_bridge()) else 0.0
	_shimmer_strength = lerpf(_shimmer_strength, target_shimmer, minf(1.0, delta * 9.0))

	match state:
		BridgeState.SHAKING:
			_state_timer -= delta
			if _state_timer <= 0.0:
				_collapse()
		BridgeState.COLLAPSED:
			_state_timer -= delta
			_update_shards(delta)
			if _state_timer <= 0.0:
				_reform()

	queue_redraw()


func is_collapsed() -> bool:
	return state == BridgeState.COLLAPSED


func is_shaking() -> bool:
	return state == BridgeState.SHAKING


func force_reform() -> void:
	_shards.clear()
	_reform()


func _setup_collision_shape() -> void:
	_collision_shape = get_node_or_null("CollisionShape2D") as CollisionShape2D
	if _collision_shape != null and _collision_shape.shape is RectangleShape2D:
		bridge_size = (_collision_shape.shape as RectangleShape2D).size
		return

	if _collision_shape == null:
		_collision_shape = CollisionShape2D.new()
		_collision_shape.name = "CollisionShape2D"
		add_child(_collision_shape)

	var rect := RectangleShape2D.new()
	rect.size = bridge_size
	_collision_shape.shape = rect


func _setup_weight_sensor() -> void:
	_weight_sensor = get_node_or_null("WeightSensor") as Area2D
	if _weight_sensor == null:
		_weight_sensor = Area2D.new()
		_weight_sensor.name = "WeightSensor"
		add_child(_weight_sensor)

		var sensor_shape := CollisionShape2D.new()
		sensor_shape.name = "CollisionShape2D"
		var rect := RectangleShape2D.new()
		rect.size = Vector2(maxf(20.0, bridge_size.x - 6.0), 16.0)
		sensor_shape.shape = rect
		sensor_shape.position = Vector2(0.0, -bridge_size.y * 0.5 - 7.0)
		_weight_sensor.add_child(sensor_shape)

	_weight_sensor.collision_layer = 0
	_weight_sensor.collision_mask = LAYER_PLAYER
	_weight_sensor.monitoring = true
	_weight_sensor.monitorable = false
	_weight_sensor.body_entered.connect(_on_weight_body_entered)
	_weight_sensor.body_exited.connect(_on_weight_body_exited)


func _on_weight_body_entered(body: Node) -> void:
	var ch := body as CharacterController
	if ch == null:
		return
	if ch not in _bodies_on_bridge:
		_bodies_on_bridge.append(ch)
	_evaluate_weight()


func _on_weight_body_exited(body: Node) -> void:
	var ch := body as CharacterController
	if ch == null:
		return
	_bodies_on_bridge.erase(ch)


func _evaluate_weight() -> void:
	if state != BridgeState.INTACT:
		return
	for ch in _bodies_on_bridge:
		if is_instance_valid(ch) and ch.role_id == &"muscle":
			state = BridgeState.SHAKING
			_state_timer = collapse_warning_time
			queue_redraw()
			return


func _has_healer_on_bridge() -> bool:
	for ch in _bodies_on_bridge:
		if is_instance_valid(ch) and ch.role_id == &"healer":
			return true
	return false


func _collapse() -> void:
	state = BridgeState.COLLAPSED
	_state_timer = respawn_delay
	set_deferred("collision_layer", 0)
	if _collision_shape != null:
		_collision_shape.set_deferred("disabled", true)
	_spawn_collapse_shards()
	var vfx := _get_vfx_manager()
	if vfx != null:
		vfx.call("spawn_crystal_shatter", global_position, 1.15)
	bridge_collapsed.emit()
	queue_redraw()


func _reform() -> void:
	state = BridgeState.INTACT
	_state_timer = 0.0
	_reform_flash = 1.0
	set_deferred("collision_layer", LAYER_WORLD)
	if _collision_shape != null:
		_collision_shape.set_deferred("disabled", false)
	var vfx := _get_vfx_manager()
	if vfx != null:
		vfx.call("spawn_shield_snap", global_position, 0.72)
	bridge_reformed.emit()
	_evaluate_weight()
	queue_redraw()


func _get_vfx_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/VfxManager")


func _spawn_collapse_shards() -> void:
	_shards.clear()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var hw := bridge_size.x * 0.5
	var hh := bridge_size.y * 0.5

	for i in range(14):
		var px := lerpf(-hw + 10.0, hw - 10.0, float(i) / 13.0) + rng.randf_range(-5.0, 5.0)
		_shards.append({
			"pos": Vector2(px, rng.randf_range(-hh * 0.4, hh * 0.4)),
			"vel": Vector2(rng.randf_range(-42.0, 42.0), rng.randf_range(15.0, 95.0)),
			"rot": rng.randf_range(-0.4, 0.4),
			"spin": rng.randf_range(-7.5, 7.5),
			"size": Vector2(rng.randf_range(10.0, 18.0), rng.randf_range(5.0, 9.0)),
			"life": rng.randf_range(0.55, 0.90),
			"max_life": 0.90,
		})


func _update_shards(delta: float) -> void:
	if _shards.is_empty():
		return
	var alive: Array[Dictionary] = []
	for shard: Dictionary in _shards:
		var life: float = shard["life"] - delta
		if life > 0.0:
			shard["life"] = life
			var vel: Vector2 = shard["vel"]
			vel.y += 620.0 * delta
			shard["vel"] = vel
			var pos: Vector2 = shard["pos"]
			shard["pos"] = pos + vel * delta
			var rot: float = shard["rot"]
			var spin: float = shard["spin"]
			shard["rot"] = rot + spin * delta
			alive.append(shard)
	_shards = alive


func _draw() -> void:
	if state == BridgeState.COLLAPSED:
		_draw_collapsed()
		return

	var shake_offset := Vector2.ZERO
	var shake_intensity := 0.0
	if state == BridgeState.SHAKING:
		shake_intensity = 1.0 - clampf(_state_timer / maxf(0.01, collapse_warning_time), 0.0, 1.0)
		var amp := lerpf(3.0, 6.5, shake_intensity)
		shake_offset = Vector2(sin(_time * 88.0) * amp, cos(_time * 72.0) * (amp * 0.45))

	var rect := Rect2(-bridge_size * 0.5 + shake_offset, bridge_size)

	# Brittle crystal-timber planks
	var base_fill := Color(0.24, 0.30, 0.39, 0.94)
	if state == BridgeState.SHAKING:
		base_fill = base_fill.lerp(Color(0.45, 0.20, 0.22, 0.96), 0.45 + shake_intensity * 0.35)
	elif _shimmer_strength > 0.01:
		base_fill = base_fill.lerp(Color(0.28, 0.48, 0.58, 0.96), _shimmer_strength * 0.45)

	draw_rect(rect, base_fill)

	# Individual brittle slat seams
	var slat_count := maxi(4, int(bridge_size.x / 24.0))
	var slat_w := bridge_size.x / float(slat_count)
	for i in range(1, slat_count):
		var sx := rect.position.x + slat_w * float(i)
		draw_line(
			Vector2(sx, rect.position.y + 2.0),
			Vector2(sx, rect.end.y - 2.0),
			Color(0.11, 0.14, 0.20, 0.75),
			1.5
		)

	# Crystalline top veneer strip
	var top_col := Color(0.56, 0.84, 0.96, 0.65)
	if state == BridgeState.SHAKING:
		top_col = danger_color
	elif _shimmer_strength > 0.01:
		var shimmer_wave := 0.72 + 0.28 * sin(_time * 7.5)
		top_col = healer_shimmer_color.lerp(Color.WHITE, 0.35 * shimmer_wave * _shimmer_strength)
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, 3.5)), top_col)

	# Delicate underside crystal struts
	draw_line(
		Vector2(rect.position.x + 8.0, rect.end.y),
		Vector2(rect.position.x + 22.0, rect.end.y + 6.0),
		Color(0.42, 0.58, 0.72, 0.55),
		1.5
	)
	draw_line(
		Vector2(rect.end.x - 8.0, rect.end.y),
		Vector2(rect.end.x - 22.0, rect.end.y + 6.0),
		Color(0.42, 0.58, 0.72, 0.55),
		1.5
	)

	# Outer rim & reform flash
	var rim_col := danger_color if state == BridgeState.SHAKING else Color(0.62, 0.86, 0.98, 0.72)
	draw_rect(rect, rim_col, false, 1.8)
	if _reform_flash > 0.01:
		draw_rect(rect, Color(healer_shimmer_color.r, healer_shimmer_color.g, healer_shimmer_color.b, _reform_flash * 0.55))

	# Gentle gliding crystal shimmer band when Healer crosses safely
	if state == BridgeState.INTACT and _shimmer_strength > 0.02:
		var sweep := fmod(_time * 1.4, 1.0)
		var glint_x := lerpf(rect.position.x + 12.0, rect.end.x - 12.0, sweep)
		draw_rect(
			Rect2(Vector2(glint_x - 18.0, rect.position.y + 1.0), Vector2(36.0, rect.size.y - 2.0)),
			Color(healer_shimmer_color.r, healer_shimmer_color.g, healer_shimmer_color.b, 0.28 * _shimmer_strength)
		)

	# Sharp fracture lines & "TOO HEAVY!" warning during collapse shake
	if state == BridgeState.SHAKING:
		var crack_col := Color(1.0, 0.85, 0.65, 0.95)
		var crack_xs: Array[float] = [-0.32, -0.05, 0.24]
		for frac in crack_xs:
			var cx := shake_offset.x + bridge_size.x * frac
			var pts := PackedVector2Array([
				Vector2(cx - 4.0, rect.position.y),
				Vector2(cx + 3.0, rect.position.y + bridge_size.y * 0.45),
				Vector2(cx - 5.0, rect.end.y),
			])
			draw_polyline(pts, Color(0.08, 0.05, 0.07, 0.95), 3.0, true)
			draw_polyline(pts, crack_col, 1.4, true)

		var font := ThemeDB.fallback_font
		if font != null:
			var font_size := 13
			var text_sz := font.get_string_size(warning_text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
			var text_pos := Vector2(-text_sz.x * 0.5 + shake_offset.x * 0.5, rect.position.y - 12.0)
			draw_string(font, text_pos + Vector2(1.0, 1.0), warning_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.05, 0.05, 0.08, 0.9))
			draw_string(font, text_pos, warning_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1.0, 0.50, 0.36, 1.0))


func _draw_collapsed() -> void:
	var rect := Rect2(-bridge_size * 0.5, bridge_size)
	var progress := clampf(1.0 - (_state_timer / maxf(0.01, respawn_delay)), 0.0, 1.0)
	var pulse := 0.55 + 0.45 * sin(_time * 5.0)

	# Ghostly regenerating blueprint fill
	var ghost_fill := Color(healer_shimmer_color.r, healer_shimmer_color.g, healer_shimmer_color.b, 0.06 + 0.14 * progress)
	draw_rect(rect, ghost_fill)

	# Progress bar coalescing from center outward
	var prog_w := bridge_size.x * progress
	draw_rect(
		Rect2(Vector2(-prog_w * 0.5, -2.0), Vector2(prog_w, 4.0)),
		Color(healer_shimmer_color.r, healer_shimmer_color.g, healer_shimmer_color.b, 0.25 + 0.45 * progress)
	)

	# Dashed ghostly outline
	var outline_col := Color(healer_shimmer_color.r, healer_shimmer_color.g, healer_shimmer_color.b, (0.28 + 0.38 * progress) * pulse)
	draw_dashed_line(rect.position, Vector2(rect.end.x, rect.position.y), outline_col, 1.5, 8.0)
	draw_dashed_line(Vector2(rect.position.x, rect.end.y), rect.end, outline_col, 1.5, 8.0)
	draw_dashed_line(rect.position, Vector2(rect.position.x, rect.end.y), outline_col, 1.5, 5.0)
	draw_dashed_line(Vector2(rect.end.x, rect.position.y), rect.end, outline_col, 1.5, 5.0)

	# Falling splinter/crystal shards
	for shard: Dictionary in _shards:
		var life: float = shard["life"]
		var max_life: float = shard["max_life"]
		var alpha := clampf(life / maxf(0.01, max_life), 0.0, 1.0)
		var pos: Vector2 = shard["pos"]
		var rot: float = shard["rot"]
		var sz: Vector2 = shard["size"]
		var hw := sz.x * 0.5
		var hh := sz.y * 0.5
		var c := cos(rot)
		var s := sin(rot)
		var corners := PackedVector2Array([
			Vector2(-hw, -hh),
			Vector2(hw, -hh),
			Vector2(hw, hh),
			Vector2(-hw, hh),
		])
		var poly := PackedVector2Array()
		for pt in corners:
			poly.append(pos + Vector2(pt.x * c - pt.y * s, pt.x * s + pt.y * c))
		draw_colored_polygon(poly, Color(0.45, 0.65, 0.78, alpha * 0.85))
