class_name SoulTether
extends Node2D
## Ethereal visual soul-link connecting Muscle and Healer.
## - Imposes ZERO movement restriction / no maximum length.
## - Smoothly fades fainter the farther apart the two characters move.
## - Deals very minor periodic chip damage when enemies walk across the tether.

@export var character_a_path: NodePath
@export var character_b_path: NodePath

@export_group("Visual Attenuation")
@export var fade_start_distance: float = 180.0
@export var fade_end_distance: float = 1150.0
@export_range(0.0, 1.0, 0.01) var max_alpha: float = 0.92
@export_range(0.0, 1.0, 0.01) var min_alpha: float = 0.05
@export var sample_points: int = 26
@export var outer_color: Color = Color(0.42, 0.85, 1.0, 1.0)
@export var inner_color: Color = Color(0.86, 0.78, 1.0, 1.0)

@export_group("Minor Enemy Chip Damage")
@export var chip_damage_enabled: bool = true
@export var chip_damage_amount: float = 1.5
@export var chip_damage_tick_interval: float = 0.75
@export var chip_damage_hit_radius: float = 24.0

var character_a: CharacterController = null
var character_b: CharacterController = null
var current_distance: float = 0.0
var current_alpha: float = 1.0

var _outer_line: Line2D = null
var _inner_line: Line2D = null
var _time: float = 0.0
var _curve_points: PackedVector2Array = PackedVector2Array()
var _enemy_chip_timers: Dictionary = {} # int instance_id -> float remaining cooldown
var _contact_sparks: Array[Dictionary] = []


func _ready() -> void:
	_outer_line = get_node_or_null("OuterGlowLine") as Line2D
	_inner_line = get_node_or_null("InnerCoreLine") as Line2D

	if _outer_line == null:
		_outer_line = _create_line("OuterGlowLine", 10.0)
	if _inner_line == null:
		_inner_line = _create_line("InnerCoreLine", 3.0)

	if not character_a_path.is_empty():
		character_a = get_node_or_null(character_a_path) as CharacterController
	if not character_b_path.is_empty():
		character_b = get_node_or_null(character_b_path) as CharacterController


func bind_characters(a: CharacterController, b: CharacterController) -> void:
	character_a = a
	character_b = b


func _process(delta: float) -> void:
	_time += delta
	if character_a == null or character_b == null:
		return

	var start_global := character_a.get_tether_anchor_global_position()
	var end_global := character_b.get_tether_anchor_global_position()
	current_distance = start_global.distance_to(end_global)

	var fade_t := clampf(
		(current_distance - fade_start_distance) / maxf(1.0, fade_end_distance - fade_start_distance),
		0.0,
		1.0
	)
	var eased := 1.0 - pow(1.0 - fade_t, 1.65)
	current_alpha = lerpf(max_alpha, min_alpha, eased)

	_rebuild_tether_geometry(to_local(start_global), to_local(end_global), fade_t)
	_tick_contact_sparks(delta)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if not chip_damage_enabled or character_a == null or character_b == null:
		return

	# Tick cooldowns
	for eid in _enemy_chip_timers.keys():
		var remaining: float = float(_enemy_chip_timers[eid]) - delta
		if remaining <= 0.0:
			_enemy_chip_timers.erase(eid)
		else:
			_enemy_chip_timers[eid] = remaining

	var a := character_a.get_tether_anchor_global_position()
	var b := character_b.get_tether_anchor_global_position()
	if a.distance_squared_to(b) < 4.0:
		return

	# Minor chip damage if an enemy walks across the tether strand
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Node2D
		if enemy == null or not is_instance_valid(enemy):
			continue
		if enemy.get("is_dead") == true:
			continue
		var eid := enemy.get_instance_id()
		if _enemy_chip_timers.has(eid):
			continue

		var enemy_center := enemy.global_position + Vector2(0.0, -28.0)
		var closest := Geometry2D.get_closest_point_to_segment(enemy_center, a, b)
		if enemy_center.distance_to(closest) <= chip_damage_hit_radius:
			_enemy_chip_timers[eid] = chip_damage_tick_interval
			if enemy.has_method("take_tether_chip_damage"):
				enemy.call("take_tether_chip_damage", chip_damage_amount)
			elif enemy.has_method("take_damage"):
				enemy.call("take_damage", chip_damage_amount, self, Vector2.ZERO, false)
			_contact_sparks.append({
				"pos": closest,
				"life": 0.0,
				"max_life": 0.25,
			})


func _tick_contact_sparks(delta: float) -> void:
	for i in range(_contact_sparks.size() - 1, -1, -1):
		var s: Dictionary = _contact_sparks[i]
		s["life"] = float(s["life"]) + delta
		if float(s["life"]) >= float(s["max_life"]):
			_contact_sparks.remove_at(i)


func _rebuild_tether_geometry(start_local: Vector2, end_local: Vector2, stretch_t: float) -> void:
	var seg := end_local - start_local
	var length := maxf(1.0, seg.length())
	var normal := Vector2(-seg.y, seg.x) / length

	var sag := lerpf(22.0, 4.0, stretch_t) * clampf(length / 260.0, 0.25, 1.0)
	var wave_amp := lerpf(5.5, 1.8, stretch_t)

	_curve_points.resize(sample_points)
	for i in range(sample_points):
		var t := float(i) / float(sample_points - 1)
		var base_pt := start_local.lerp(end_local, t)
		var envelope := sin(t * PI)
		var droop := Vector2(0.0, sag * envelope)
		var ripple := normal * (sin(t * 9.0 - _time * 4.2) * wave_amp * envelope)
		_curve_points[i] = base_pt + droop + ripple

	_outer_line.points = _curve_points
	_inner_line.points = _curve_points

	_outer_line.width = lerpf(11.0, 4.5, stretch_t)
	_inner_line.width = lerpf(3.2, 1.3, stretch_t)

	_outer_line.default_color = Color(outer_color.r, outer_color.g, outer_color.b, current_alpha * 0.34)
	_inner_line.default_color = Color(inner_color.r, inner_color.g, inner_color.b, current_alpha)


func _draw() -> void:
	if _curve_points.size() < 2 or current_alpha <= 0.02:
		return

	var mote_count := 4
	for i in range(mote_count):
		var phase := fmod(_time * 0.32 + float(i) / float(mote_count), 1.0)
		var idx := clampi(int(phase * float(_curve_points.size() - 1)), 0, _curve_points.size() - 1)
		var pt := _curve_points[idx]
		var edge_fade := sin(phase * PI)
		var mote_alpha := current_alpha * edge_fade * 0.85
		draw_circle(pt, 3.0, Color(inner_color.r, inner_color.g, inner_color.b, mote_alpha))
		draw_circle(pt, 6.5, Color(outer_color.r, outer_color.g, outer_color.b, mote_alpha * 0.28))

	var a_pt := _curve_points[0]
	var b_pt := _curve_points[_curve_points.size() - 1]
	var glow := Color(outer_color.r, outer_color.g, outer_color.b, current_alpha * 0.45)
	draw_circle(a_pt, 5.0, glow)
	draw_circle(b_pt, 5.0, glow)

	for s in _contact_sparks:
		var t := float(s["life"]) / float(s["max_life"])
		var local_p := to_local(Vector2(s["pos"]))
		draw_arc(local_p, lerpf(6.0, 22.0, t), 0.0, TAU, 16, Color(0.55, 0.95, 1.0, (1.0 - t) * 0.9), 2.0, true)


func _create_line(node_name: String, width_px: float) -> Line2D:
	var line := Line2D.new()
	line.name = node_name
	line.width = width_px
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.antialiased = true
	add_child(line)
	return line
