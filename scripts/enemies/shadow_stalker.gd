class_name ShadowStalker
extends EnemyBase
## Fast agile dark flanker that prioritizes Healer (prefers_healer = true)
## unless Muscle pulls aggro with Taunt or intercepts it.

@export_group("Flanker Agility")
@export var dart_speed_multiplier: float = 2.05
@export var dart_cooldown: float = 2.4
@export var dart_min_distance: float = 95.0
@export var dart_max_distance: float = 270.0

var _dart_cooldown_timer: float = 0.0
var _dart_active_timer: float = 0.0
var _afterimages: Array[Dictionary] = []
var _afterimage_spawn_timer: float = 0.0


func _init() -> void:
	enemy_name = "Shadow Stalker"
	max_hp = 45.0
	move_speed = 188.0
	attack_damage = 14.0
	attack_range = 48.0
	aggro_range = 580.0
	soul_reward = 35
	prefers_healer = true
	poise_max = 22.0
	attack_windup_time = 0.36
	attack_recovery_time = 0.46
	attack_cooldown = 0.56
	attack_knockback = 165.0
	body_height = 50.0


func _tick_common_timers(delta: float) -> void:
	super._tick_common_timers(delta)
	_dart_cooldown_timer = maxf(0.0, _dart_cooldown_timer - delta)
	_dart_active_timer = maxf(0.0, _dart_active_timer - delta)

	for i in range(_afterimages.size() - 1, -1, -1):
		var a: Dictionary = _afterimages[i]
		a["life"] = float(a["life"]) + delta
		if float(a["life"]) >= float(a["max_life"]):
			_afterimages.remove_at(i)

	if (_dart_active_timer > 0.0 or absf(velocity.x) > move_speed * 0.92) and not is_dead:
		_afterimage_spawn_timer -= delta
		if _afterimage_spawn_timer <= 0.0:
			_afterimage_spawn_timer = 0.045
			_afterimages.append({
				"pos": global_position,
				"facing": facing,
				"life": 0.0,
				"max_life": 0.22,
			})


func _process_locomotion_and_aggro(delta: float, speed_mult: float) -> void:
	current_target = _select_target()
	if current_target == null:
		_process_patrol(delta, speed_mult)
		return

	var to_target: Vector2 = current_target.global_position - global_position
	var abs_dx: float = absf(to_target.x)
	var abs_dy: float = absf(to_target.y)
	if abs_dx > 5.0:
		facing = 1 if to_target.x > 0.0 else -1

	if _can_begin_attack(to_target, abs_dx, abs_dy):
		_dart_active_timer = 0.0
		_begin_attack_windup()
		return

	# Agile shadow dart toward Healer (or current taunted target)
	if _dart_cooldown_timer <= 0.0 and _stasis_timer <= 0.0 and abs_dx >= dart_min_distance and abs_dx <= dart_max_distance and abs_dy <= 95.0:
		_dart_cooldown_timer = dart_cooldown
		_dart_active_timer = 0.26
		velocity.x = float(facing) * move_speed * dart_speed_multiplier
		if is_on_floor():
			velocity.y = -155.0

	ai_state = AIState.CHASE
	if _dart_active_timer > 0.0:
		velocity.x = move_toward(velocity.x, float(facing) * move_speed * dart_speed_multiplier * speed_mult, 460.0 * delta)
	elif abs_dx > maxf(16.0, attack_range * 0.68):
		var target_vx: float = float(facing) * move_speed * speed_mult
		velocity.x = move_toward(velocity.x, target_vx, 1080.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)


func _draw_body() -> void:
	# Shadowy dart afterimages
	for a in _afterimages:
		var t: float = float(a["life"]) / float(a["max_life"])
		var local_pos: Vector2 = to_local(Vector2(a["pos"]))
		var af: float = float(a["facing"])
		var ghost_col := Color(0.28, 0.10, 0.34, (1.0 - t) * 0.45)
		var ghost_pts := PackedVector2Array([
			local_pos + Vector2(-14.0 * af, -6.0),
			local_pos + Vector2(10.0 * af, -14.0),
			local_pos + Vector2(6.0 * af, -44.0),
			local_pos + Vector2(-18.0 * af, -32.0),
		])
		draw_colored_polygon(ghost_pts, ghost_col)

	var f: float = float(facing)
	var lean: float = 6.0 * f if absf(velocity.x) > 20.0 else 2.0 * f
	var hover: float = sin(_anim_time * 7.2) * 3.0 + (absf(sin(_stride_phase)) * 2.5 if absf(velocity.x) > 15.0 else 0.0)
	var cloak_dark: Color = _get_active_tint(Color(0.11, 0.08, 0.16))
	var cloak_mid: Color = _get_active_tint(Color(0.24, 0.15, 0.30))
	var wing_col: Color = _get_active_tint(Color(0.18, 0.10, 0.24))

	if is_dead:
		draw_colored_polygon(
			PackedVector2Array([
				Vector2(-22.0, -2.0),
				Vector2(-8.0, -12.0),
				Vector2(14.0, -10.0),
				Vector2(22.0, -2.0),
			]),
			cloak_dark
		)
		return

	# Jagged shadowy bat-like wings / fluttering mantle
	var wing_flap: float = sin(_anim_time * 12.0) * 6.0
	var back_wing := PackedVector2Array([
		Vector2(-2.0 * f, -32.0 - hover),
		Vector2(-28.0 * f, -48.0 - hover + wing_flap),
		Vector2(-20.0 * f, -28.0 - hover + wing_flap * 0.5),
		Vector2(-26.0 * f, -14.0 - hover),
		Vector2(-6.0 * f, -16.0 - hover),
	])
	draw_colored_polygon(back_wing, wing_col)

	# Sleek crouched shadowy cloak body
	var body_poly := PackedVector2Array([
		Vector2(-12.0 * f, -2.0),
		Vector2(-8.0 * f + lean * 0.4, -36.0 - hover),
		Vector2(10.0 * f + lean, -34.0 - hover),
		Vector2(12.0 * f, -4.0),
		Vector2(2.0 * f, -10.0),
	])
	draw_colored_polygon(body_poly, cloak_dark)
	draw_polyline(body_poly, cloak_mid, 1.8, true)

	# Pointed shadowy hood + piercing glowing crimson eyes
	var hood := PackedVector2Array([
		Vector2(-10.0 * f + lean, -36.0 - hover),
		Vector2(-4.0 * f + lean, -54.0 - hover),
		Vector2(12.0 * f + lean, -44.0 - hover),
		Vector2(10.0 * f + lean, -34.0 - hover),
	])
	draw_colored_polygon(hood, cloak_mid)
	var eye_pos := Vector2(6.5 * f + lean, -42.5 - hover)
	draw_circle(eye_pos, 3.6, Color(1.0, 0.14, 0.24, 0.35))
	draw_circle(eye_pos, 2.1, Color(1.0, 0.22, 0.30, 1.0))
	draw_circle(eye_pos + Vector2(-4.0 * f, -1.0), 1.6, Color(1.0, 0.22, 0.30, 0.92))

	# Twin curved shadow daggers
	var blade_col := Color(0.86, 0.32, 0.48) if ai_state == AIState.WINDUP else Color(0.68, 0.62, 0.82)
	var dagger_origin := Vector2(8.0 * f + lean, -24.0 - hover)
	var dagger_tip := Vector2(26.0 * f + lean, -18.0 - hover)
	if ai_state == AIState.WINDUP:
		dagger_tip = Vector2(-6.0 * f + lean, -44.0 - hover)
	draw_line(dagger_origin, dagger_tip, blade_col, 2.4, true)
	draw_line(dagger_origin + Vector2(-4.0 * f, 4.0), dagger_tip + Vector2(-5.0 * f, 6.0), blade_col.darkened(0.18), 2.0, true)
