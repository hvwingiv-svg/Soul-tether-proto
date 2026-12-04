class_name ShieldBruiser
extends EnemyBase
## Frontline armored dark knight with a directional iron tower shield.
## Frontal light hits deal 35% damage ("GUARDED"); Heavy attacks shatter its
## guard ("GUARD BREAK!") and stagger it for 1.6s, rewarding Muscle's Y attack.

@export_group("Shield Guard")
@export var guard_damage_multiplier: float = 0.35
@export var guard_break_stagger_duration: float = 1.6
@export var guard_recover_time: float = 3.2

var is_shield_raised: bool = true

var _shield_broken_timer: float = 0.0
var _shield_block_flash: float = 0.0
var _shield_shatter_flash: float = 0.0


func _init() -> void:
	enemy_name = "Iron Shield Bruiser"
	max_hp = 95.0
	move_speed = 84.0
	attack_damage = 22.0
	attack_range = 62.0
	aggro_range = 440.0
	soul_reward = 45
	prefers_healer = false
	poise_max = 62.0
	attack_windup_time = 0.68
	attack_recovery_time = 0.78
	attack_cooldown = 0.90
	attack_knockback = 250.0
	body_height = 66.0


func _tick_common_timers(delta: float) -> void:
	super._tick_common_timers(delta)
	_shield_block_flash = maxf(0.0, _shield_block_flash - delta)
	_shield_shatter_flash = maxf(0.0, _shield_shatter_flash - delta)

	if _shield_broken_timer > 0.0:
		_shield_broken_timer = maxf(0.0, _shield_broken_timer - delta)
		if _shield_broken_timer <= 0.0 and not is_dead:
			is_shield_raised = true


func is_shield_up() -> bool:
	if is_dead or not is_shield_raised or _shield_broken_timer > 0.0:
		return false
	return ai_state != AIState.STAGGERED and ai_state != AIState.ATTACK_RECOVERY


func _get_knockback_resistance() -> float:
	return 0.55 if is_shield_up() else 0.85


func _modify_incoming_damage(amount: float, attacker: Node2D, is_heavy: bool) -> Dictionary:
	if not is_shield_up():
		return super._modify_incoming_damage(amount, attacker, is_heavy)

	var is_frontal: bool = true
	if attacker != null and is_instance_valid(attacker):
		var dx: float = attacker.global_position.x - global_position.x
		if absf(dx) > 4.0:
			is_frontal = (1 if dx > 0.0 else -1) == facing

	if not is_frontal:
		return super._modify_incoming_damage(amount, attacker, is_heavy)

	if is_heavy:
		is_shield_raised = false
		_shield_broken_timer = guard_recover_time
		_shield_shatter_flash = 0.38
		spawn_floating_text(
			"GUARD BREAK!",
			Color(1.0, 0.80, 0.22),
			Vector2(0.0, -body_height - 32.0),
			1.25
		)
		apply_stagger(guard_break_stagger_duration)
		return {
			"damage": amount,
			"blocked": false,
			"guard_broken": true,
			"poise_mult": 0.0,
		}

	_shield_block_flash = 0.24
	spawn_floating_text(
		"GUARDED",
		Color(0.68, 0.82, 0.98),
		Vector2(float(facing) * 14.0, -body_height - 20.0),
		0.95
	)
	return {
		"damage": amount * guard_damage_multiplier,
		"blocked": true,
		"guard_broken": false,
		"poise_mult": 0.2,
	}


func _draw_body() -> void:
	var f: float = float(facing)
	var bob: float = absf(sin(_stride_phase)) * 3.2 if absf(velocity.x) > 10.0 else sin(_anim_time * 2.0) * 0.9
	var armor_main: Color = _get_active_tint(Color(0.30, 0.32, 0.39))
	var armor_dark: Color = _get_active_tint(Color(0.15, 0.16, 0.22))
	var trim_col: Color = _get_active_tint(Color(0.62, 0.54, 0.42))
	var visor_col: Color = Color(1.0, 0.28, 0.24) if ai_state == AIState.WINDUP else Color(0.92, 0.38, 0.24)

	if is_dead:
		draw_rect(Rect2(Vector2(-26.0, -16.0), Vector2(52.0, 16.0)), armor_dark)
		draw_rect(Rect2(Vector2(-18.0, -22.0), Vector2(36.0, 10.0)), armor_main)
		return

	# Heavy tattered mantle
	var cloak := PackedVector2Array([
		Vector2(-14.0 * f, -46.0 - bob),
		Vector2(-24.0 * f, -4.0),
		Vector2(4.0 * f, -2.0),
		Vector2(10.0 * f, -40.0 - bob),
	])
	draw_colored_polygon(cloak, Color(0.22, 0.11, 0.14, 0.95))

	# Chunky armored greaves
	var leg_swing: float = sin(_stride_phase) * 7.5 if absf(velocity.x) > 10.0 else 0.0
	draw_rect(Rect2(Vector2(-13.0 - leg_swing * 0.5, -20.0), Vector2(11.0, 20.0)), armor_dark)
	draw_rect(Rect2(Vector2(2.0 + leg_swing * 0.5, -20.0), Vector2(11.0, 20.0)), armor_main)

	# Broad heavy cuirass
	draw_rect(Rect2(Vector2(-19.0, -50.0 - bob), Vector2(38.0, 32.0)), armor_main)
	draw_rect(Rect2(Vector2(-19.0, -28.0 - bob), Vector2(38.0, 7.0)), armor_dark)
	draw_line(Vector2(-19.0, -49.0 - bob), Vector2(19.0, -49.0 - bob), trim_col, 2.0, true)

	# Oversized iron pauldrons
	draw_circle(Vector2(-18.0, -45.0 - bob), 10.5, armor_dark)
	draw_circle(Vector2(18.0, -45.0 - bob), 11.5, armor_main)
	draw_arc(Vector2(18.0, -45.0 - bob), 11.5, 0.0, TAU, 16, trim_col, 1.5, true)

	# Horned dark greathelm + crimson visor
	draw_rect(Rect2(Vector2(-12.0, -68.0 - bob), Vector2(24.0, 20.0)), armor_main)
	draw_rect(Rect2(Vector2(-12.0, -68.0 - bob), Vector2(24.0, 5.0)), armor_dark)
	var horn_l := PackedVector2Array([Vector2(-11.0, -65.0 - bob), Vector2(-18.0, -76.0 - bob), Vector2(-6.0, -68.0 - bob)])
	var horn_r := PackedVector2Array([Vector2(11.0, -65.0 - bob), Vector2(18.0, -76.0 - bob), Vector2(6.0, -68.0 - bob)])
	draw_colored_polygon(horn_l, trim_col)
	draw_colored_polygon(horn_r, trim_col)
	var visor_x: float = 1.0 if facing > 0 else -11.0
	draw_rect(Rect2(Vector2(visor_x, -59.0 - bob), Vector2(10.0, 3.8)), visor_col)

	# Heavy war-mace (raised overhead during windup)
	var mace_base := Vector2(-12.0 * f, -38.0 - bob)
	var mace_tip := Vector2(-24.0 * f, -58.0 - bob)
	if ai_state == AIState.WINDUP:
		mace_tip = Vector2(-6.0 * f, -82.0 - bob)
	elif _attack_strike_flash > 0.0:
		mace_tip = Vector2(36.0 * f, -26.0 - bob)
	draw_line(mace_base, mace_tip, Color(0.46, 0.42, 0.38), 4.0, true)
	draw_circle(mace_tip, 7.5, armor_dark)
	draw_arc(mace_tip, 7.5, 0.0, TAU, 12, trim_col, 1.8, true)

	# Heavy directional tower shield
	if is_shield_up():
		var shield_x: float = 14.0 if facing > 0 else -28.0
		var shield_rect := Rect2(Vector2(shield_x, -52.0 - bob), Vector2(14.0, 44.0))
		var shield_col: Color = Color(0.22, 0.25, 0.33)
		if _shield_block_flash > 0.0:
			shield_col = shield_col.lerp(Color(0.62, 0.88, 1.0), 0.78)
		draw_rect(shield_rect, shield_col)
		draw_rect(shield_rect, trim_col, false, 2.2)
		# Shield crest line & glow when blocking
		var mid_x: float = shield_x + 7.0
		draw_line(Vector2(mid_x, -46.0 - bob), Vector2(mid_x, -14.0 - bob), trim_col, 1.8, true)
		if _shield_block_flash > 0.0:
			draw_arc(Vector2(mid_x + 4.0 * f, -32.0 - bob), 20.0, -1.1 if facing > 0 else PI - 1.1, 1.1 if facing > 0 else PI + 1.1, 16, Color(0.72, 0.92, 1.0, 0.9), 3.0, true)
	elif _shield_shatter_flash > 0.0:
		var t: float = 1.0 - (_shield_shatter_flash / 0.38)
		for i in range(5):
			var ang: float = float(i) * 1.15 - 1.4
			var shard_pos := Vector2(18.0 * f, -34.0) + Vector2(cos(ang) * f, sin(ang)) * (16.0 + t * 34.0)
			draw_rect(Rect2(shard_pos - Vector2(3.5, 3.5), Vector2(7.0, 7.0)), Color(1.0, 0.80, 0.32, 1.0 - t))
