class_name BossUndyingPrelate
extends EnemyBase
## Boss 3: The Undying Prelate!
## High-HP gothic high-priest with Sweeping Dark Wave + Overhead Slam attacks
## and a linked Prelate Acolyte minion. When the Acolyte falls, the Prelate
## locks himself in place for a 3.2s RESURRECT_CHANNEL — telegraphing and
## demonstrating the exact Resurrection spell players unlock by defeating him!

signal boss_defeated(boss_id: StringName)
signal resurrection_channel_started(duration: float)
signal resurrection_channel_interrupted()
signal acolyte_revived(acolyte: EnemyBase)

enum BossAttackType {
	OVERHEAD_SLAM,
	DARK_WAVE,
}

@export_group("Boss 3: Undying Prelate")
@export var boss_id: StringName = &"boss_3_prelate"
@export var resurrect_channel_duration: float = 3.2
@export var resurrect_cooldown: float = 14.0
@export var acolyte_revive_hp_ratio: float = 0.75
@export var acolyte_spawn_offset: Vector2 = Vector2(-115.0, 0.0)
@export var acolyte_scene: PackedScene
@export var dark_wave_damage: float = 22.0
@export var dark_wave_speed: float = 310.0
@export var overhead_slam_damage: float = 30.0
@export var overhead_slam_radius: float = 118.0

var is_channeling_resurrection: bool = false
var current_attack_type: BossAttackType = BossAttackType.OVERHEAD_SLAM

var _acolyte: EnemyBase = null
var _resurrect_timer: float = 0.0
var _resurrect_cooldown_timer: float = 0.0
var _slam_shockwave_flash: float = 0.0
var _dark_waves: Array[Dictionary] = []
var _attack_cycle_index: int = 0


func _init() -> void:
	enemy_name = "The Undying Prelate"
	max_hp = 360.0
	move_speed = 92.0
	attack_damage = 26.0
	attack_range = 86.0
	aggro_range = 680.0
	soul_reward = 250
	prefers_healer = false
	poise_max = 85.0
	attack_windup_time = 0.72
	attack_recovery_time = 0.82
	attack_cooldown = 1.05
	attack_knockback = 290.0
	patrol_leash_distance = 0.0
	body_height = 88.0


func _on_enemy_ready() -> void:
	add_to_group("bosses")
	call_deferred("_ensure_acolyte_spawned")


func get_linked_acolyte() -> EnemyBase:
	return _acolyte if is_instance_valid(_acolyte) else null


func _ensure_acolyte_spawned() -> void:
	if is_dead or is_instance_valid(_acolyte):
		return

	var parent_node: Node = get_parent()
	if parent_node == null:
		return

	var existing: EnemyBase = parent_node.get_node_or_null("PrelateAcolyte") as EnemyBase
	if existing != null:
		_acolyte = existing
		_acolyte.keep_corpse_on_death = true
		return

	var minion: EnemyBase = null
	if acolyte_scene != null:
		minion = acolyte_scene.instantiate() as EnemyBase
	if minion == null:
		minion = EnemyBase.new()
		minion.name = "PrelateAcolyte"
		var shape_node := CollisionShape2D.new()
		var capsule := CapsuleShape2D.new()
		capsule.radius = 15.0
		capsule.height = 52.0
		shape_node.shape = capsule
		shape_node.position = Vector2(0.0, -26.0)
		minion.add_child(shape_node)

	minion.enemy_name = "Prelate Acolyte"
	minion.max_hp = 55.0
	minion.move_speed = 132.0
	minion.attack_damage = 14.0
	minion.attack_range = 50.0
	minion.aggro_range = 620.0
	minion.soul_reward = 20
	minion.prefers_healer = true
	minion.poise_max = 28.0
	minion.body_height = 54.0
	minion.keep_corpse_on_death = true
	parent_node.add_child(minion)
	minion.global_position = global_position + acolyte_spawn_offset
	minion._spawn_origin = minion.global_position
	_acolyte = minion


func reset_to_spawn() -> void:
	if is_dead:
		return
	super.reset_to_spawn()
	is_channeling_resurrection = false
	_resurrect_timer = 0.0
	_resurrect_cooldown_timer = 0.0
	_slam_shockwave_flash = 0.0
	_dark_waves.clear()
	_attack_cycle_index = 0
	if is_instance_valid(_acolyte):
		_acolyte.keep_corpse_on_death = true
		_acolyte.reset_to_spawn()
	else:
		_ensure_acolyte_spawned()


func _get_knockback_resistance() -> float:
	return 0.15 if is_channeling_resurrection else 0.35


func _tick_common_timers(delta: float) -> void:
	super._tick_common_timers(delta)
	_resurrect_cooldown_timer = maxf(0.0, _resurrect_cooldown_timer - delta)
	_slam_shockwave_flash = maxf(0.0, _slam_shockwave_flash - delta)
	_tick_dark_waves(delta)


func _process_custom_state(delta: float) -> bool:
	if is_channeling_resurrection:
		velocity.x = move_toward(velocity.x, 0.0, 960.0 * delta)
		if not is_instance_valid(_acolyte) or not _acolyte.is_dead:
			is_channeling_resurrection = false
			ai_state = AIState.CHASE
			return false

		# Stasis slightly slows channeling (co-op synergy!) without canceling it
		var channel_rate: float = 0.65 if _stasis_timer > 0.0 else 1.0
		_resurrect_timer -= delta * channel_rate
		if _resurrect_timer <= 0.0:
			_complete_resurrection_channel()
		return true

	# Trigger RESURRECT_CHANNEL whenever the linked Acolyte is dead & cooldown is ready
	if (
		is_instance_valid(_acolyte)
		and _acolyte.is_dead
		and _resurrect_cooldown_timer <= 0.0
		and ai_state != AIState.STAGGERED
		and ai_state != AIState.WINDUP
		and ai_state != AIState.ATTACK_RECOVERY
	):
		_start_resurrection_channel()
		return true

	return false


func _start_resurrection_channel() -> void:
	is_channeling_resurrection = true
	_resurrect_timer = resurrect_channel_duration
	velocity.x = 0.0
	if is_instance_valid(_acolyte):
		var dx: float = _acolyte.global_position.x - global_position.x
		if absf(dx) > 4.0:
			facing = 1 if dx > 0.0 else -1
	spawn_floating_text(
		"CASTING RESURRECTION...",
		Color(1.0, 0.84, 0.42),
		Vector2(0.0, -body_height - 38.0),
		1.25
	)
	var vfx := _get_vfx_manager()
	if vfx != null:
		vfx.call("spawn_resurrect_pillar", global_position, 0.95)
	resurrection_channel_started.emit(resurrect_channel_duration)


func _complete_resurrection_channel() -> void:
	is_channeling_resurrection = false
	_resurrect_cooldown_timer = resurrect_cooldown
	ai_state = AIState.CHASE
	if is_instance_valid(_acolyte):
		_acolyte.revive_from_boss(acolyte_revive_hp_ratio)
		var vfx := _get_vfx_manager()
		if vfx != null:
			vfx.call("spawn_resurrect_pillar", _acolyte.global_position, 1.1)
		spawn_floating_text(
			"ACOLYTE REVIVED!",
			Color(0.96, 0.72, 1.0),
			Vector2(0.0, -body_height - 40.0),
			1.3
		)
		acolyte_revived.emit(_acolyte)


func _modify_incoming_damage(amount: float, attacker: Node2D, is_heavy: bool) -> Dictionary:
	var result: Dictionary = super._modify_incoming_damage(amount, attacker, is_heavy)
	# Heavy attacks during RESURRECT_CHANNEL deal high poise break to allow clean interrupts
	if is_channeling_resurrection and is_heavy:
		result["poise_mult"] = 2.4
	return result


func _on_staggered(_duration: float) -> void:
	if is_channeling_resurrection:
		is_channeling_resurrection = false
		_resurrect_cooldown_timer = resurrect_cooldown * 0.65
		var vfx := _get_vfx_manager()
		if vfx != null:
			vfx.call("spawn_parry_flash", global_position + Vector2(0.0, -48.0), 1.2)
		spawn_floating_text(
			"RESURRECTION INTERRUPTED!",
			Color(0.45, 0.96, 1.0),
			Vector2(0.0, -body_height - 44.0),
			1.25
		)
		resurrection_channel_interrupted.emit()


func _can_begin_attack(_to_target: Vector2, abs_dx: float, abs_dy: float) -> bool:
	if _attack_cooldown_timer > 0.0 or abs_dy > 110.0:
		return false
	if abs_dx <= attack_range:
		current_attack_type = BossAttackType.OVERHEAD_SLAM
		return true
	if abs_dx <= 340.0 and (_attack_cycle_index % 2 == 1 or abs_dx > 135.0):
		current_attack_type = BossAttackType.DARK_WAVE
		return true
	return false


func _begin_attack_windup() -> void:
	ai_state = AIState.WINDUP
	_attack_state_timer = 0.78 if current_attack_type == BossAttackType.OVERHEAD_SLAM else 0.62
	velocity.x *= 0.2


func _perform_attack_strike() -> void:
	_attack_strike_flash = 0.24
	_attack_cycle_index += 1

	if current_attack_type == BossAttackType.OVERHEAD_SLAM:
		_slam_shockwave_flash = 0.34
		var vfx := _get_vfx_manager()
		if vfx != null:
			vfx.call("spawn_heavy_explosion", global_position + Vector2(float(facing) * 28.0, -8.0), 1.35)
		for player in _find_players():
			if not _is_player_targetable(player):
				continue
			var delta_pos: Vector2 = player.global_position - global_position
			if absf(delta_pos.y) <= 84.0 and absf(delta_pos.x) <= overhead_slam_radius:
				var push_dir: float = signf(delta_pos.x)
				if push_dir == 0.0:
					push_dir = float(facing)
				_deal_damage_to_player(player, overhead_slam_damage, Vector2(push_dir * 310.0, -170.0))
	else:
		# Launch a ground-hugging Sweeping Dark Wave
		_dark_waves.append({
			"pos": global_position + Vector2(float(facing) * 34.0, -18.0),
			"dir": facing,
			"life": 0.0,
			"max_life": 1.35,
			"hit_ids": [],
		})


func _tick_dark_waves(delta: float) -> void:
	for i in range(_dark_waves.size() - 1, -1, -1):
		var w: Dictionary = _dark_waves[i]
		w["life"] = float(w["life"]) + delta
		if float(w["life"]) >= float(w["max_life"]):
			_dark_waves.remove_at(i)
			continue

		var pos: Vector2 = Vector2(w["pos"]) + Vector2(float(w["dir"]) * dark_wave_speed * delta, 0.0)
		w["pos"] = pos
		var hit_ids: Array = w["hit_ids"] as Array
		for player in _find_players():
			if not _is_player_targetable(player):
				continue
			var pid: int = player.get_instance_id()
			if hit_ids.has(pid):
				continue
			var d: Vector2 = player.global_position - pos
			if absf(d.x) <= 28.0 and absf(d.y) <= 56.0:
				hit_ids.append(pid)
				_deal_damage_to_player(player, dark_wave_damage, Vector2(float(w["dir"]) * 230.0, -120.0))


func _on_died() -> void:
	is_channeling_resurrection = false
	_dark_waves.clear()
	spawn_floating_text(
		"RESURRECTION UNLOCKED!",
		Color(1.0, 0.88, 0.40),
		Vector2(0.0, -body_height - 46.0),
		1.35
	)
	var vfx := _get_vfx_manager()
	if vfx != null:
		vfx.call("spawn_relic_celebration", global_position + Vector2(0.0, -44.0), 1.35)
	boss_defeated.emit(boss_id)

	if is_instance_valid(_acolyte):
		_acolyte.keep_corpse_on_death = false
		if not _acolyte.is_dead:
			_acolyte.take_damage(9999.0)


func _get_vfx_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/VfxManager")


func _draw() -> void:
	_draw_dark_waves()
	if is_channeling_resurrection and not is_dead:
		_draw_resurrection_channel_fx()
	super._draw()
	if _slam_shockwave_flash > 0.0:
		var t: float = 1.0 - (_slam_shockwave_flash / 0.34)
		var r: float = lerpf(28.0, overhead_slam_radius, t)
		draw_arc(Vector2(0.0, -6.0), r, PI, TAU, 28, Color(0.95, 0.25, 0.48, (1.0 - t) * 0.9), 5.0, true)
		draw_line(Vector2(-r, -2.0), Vector2(r, -2.0), Color(1.0, 0.42, 0.62, (1.0 - t) * 0.85), 4.0, true)


func _draw_dark_waves() -> void:
	for w in _dark_waves:
		var local_pos: Vector2 = to_local(Vector2(w["pos"]))
		var dir: float = float(w["dir"])
		var t: float = float(w["life"]) / float(w["max_life"])
		var alpha: float = clampf(1.0 - t * 0.7, 0.2, 0.95)
		var outer := PackedVector2Array([
			local_pos + Vector2(-18.0 * dir, 18.0),
			local_pos + Vector2(18.0 * dir, 18.0),
			local_pos + Vector2(24.0 * dir, -26.0),
			local_pos + Vector2(4.0 * dir, -44.0),
			local_pos + Vector2(-12.0 * dir, -16.0),
		])
		draw_colored_polygon(outer, Color(0.56, 0.14, 0.68, alpha * 0.85))
		draw_polyline(outer, Color(1.0, 0.42, 0.78, alpha), 2.5, true)


func _draw_resurrection_channel_fx() -> void:
	var progress: float = 1.0 - clampf(_resurrect_timer / maxf(0.01, resurrect_channel_duration), 0.0, 1.0)
	var pulse: float = 0.65 + 0.35 * sin(_anim_time * 14.0)
	var center := Vector2(0.0, -44.0)
	var gold := Color(1.0, 0.84, 0.36, 0.88)
	var violet := Color(0.76, 0.38, 1.0, 0.85)

	# Glowing golden-violet runic circle around the Prelate
	draw_circle(center, 58.0, Color(0.76, 0.42, 1.0, 0.14 * pulse))
	draw_arc(center, 58.0, 0.0, TAU, 36, violet, 3.0, true)
	draw_arc(center, 46.0, -PI * 0.5, -PI * 0.5 + TAU * progress, 36, gold, 4.5, true)

	# Rotating inscribed runic hexagram
	for tri in range(2):
		var pts := PackedVector2Array()
		var base_rot: float = _anim_time * (1.2 if tri == 0 else -1.2) + float(tri) * (PI / 3.0)
		for k in range(4):
			var a: float = base_rot + float(k) * (TAU / 3.0)
			pts.append(center + Vector2(cos(a), sin(a)) * 42.0)
		draw_polyline(pts, Color(1.0, 0.86, 0.45, 0.65), 1.8, true)

	# Glowing tether beam to the fallen Acolyte
	if is_instance_valid(_acolyte):
		var beam_start := Vector2(float(facing) * 18.0, -76.0)
		var beam_end: Vector2 = to_local(_acolyte.global_position + Vector2(0.0, -18.0))
		draw_line(beam_start, beam_end, Color(0.78, 0.38, 1.0, 0.35 + 0.25 * pulse), 10.0, true)
		draw_line(beam_start, beam_end, Color(1.0, 0.88, 0.48, 0.92), 3.2, true)
		# Soul motes streaming along beam toward fallen Acolyte
		for m in range(4):
			var frac: float = fmod(_anim_time * 1.15 + float(m) * 0.25, 1.0)
			var mote_pos: Vector2 = beam_start.lerp(beam_end, frac)
			draw_circle(mote_pos, 4.5, Color(1.0, 0.92, 0.62, 0.95))
		draw_arc(beam_end, 22.0 + 6.0 * pulse, 0.0, TAU, 24, gold, 2.5, true)

	# Overhead casting label + progress bar
	var font: Font = ThemeDB.fallback_font
	if font != null:
		var banner := "CASTING RESURRECTION..."
		var fsize: int = 14
		var sz: Vector2 = font.get_string_size(banner, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
		var text_pos := Vector2(-sz.x * 0.5, -body_height - 34.0)
		draw_string(font, text_pos + Vector2(1.0, 1.0), banner, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.04, 0.02, 0.08, 0.95))
		draw_string(font, text_pos, banner, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(1.0, 0.88, 0.46, 1.0))

	var bar_w: float = 110.0
	var bar_pos := Vector2(-bar_w * 0.5, -body_height - 28.0)
	draw_rect(Rect2(bar_pos, Vector2(bar_w, 6.0)), Color(0.12, 0.06, 0.18, 0.92))
	draw_rect(Rect2(bar_pos, Vector2(bar_w * progress, 6.0)), Color(1.0, 0.84, 0.36, 0.98))


func _draw_body() -> void:
	var f: float = float(facing)
	var hover: float = sin(_anim_time * 2.8) * 3.0 if not is_channeling_resurrection else sin(_anim_time * 8.0) * 1.5
	var robe_dark: Color = _get_active_tint(Color(0.15, 0.09, 0.22))
	var robe_royal: Color = _get_active_tint(Color(0.36, 0.14, 0.42))
	var gold_trim: Color = _get_active_tint(Color(0.92, 0.74, 0.32))

	if is_dead:
		draw_rect(Rect2(Vector2(-34.0, -16.0), Vector2(68.0, 16.0)), robe_dark)
		draw_rect(Rect2(Vector2(-20.0, -22.0), Vector2(40.0, 8.0)), gold_trim)
		return

	# Towering ceremonial robes
	var robe := PackedVector2Array([
		Vector2(-28.0, 0.0),
		Vector2(-20.0, -64.0 - hover),
		Vector2(20.0, -64.0 - hover),
		Vector2(28.0, 0.0),
	])
	draw_colored_polygon(robe, robe_dark)
	var stole := PackedVector2Array([
		Vector2(-10.0, -62.0 - hover),
		Vector2(10.0, -62.0 - hover),
		Vector2(14.0, -6.0),
		Vector2(-14.0, -6.0),
	])
	draw_colored_polygon(stole, robe_royal)
	draw_line(Vector2(0.0, -62.0 - hover), Vector2(0.0, -6.0), gold_trim, 2.5, true)

	# Mantle & gilded pauldrons
	draw_circle(Vector2(-21.0, -58.0 - hover), 11.0, robe_royal)
	draw_circle(Vector2(21.0, -58.0 - hover), 11.0, robe_royal)
	draw_arc(Vector2(-21.0, -58.0 - hover), 11.0, 0.0, TAU, 16, gold_trim, 2.0, true)
	draw_arc(Vector2(21.0, -58.0 - hover), 11.0, 0.0, TAU, 16, gold_trim, 2.0, true)

	# Tall gothic Prelate mitre / crown + glowing soul eyes
	var mitre := PackedVector2Array([
		Vector2(-13.0, -68.0 - hover),
		Vector2(-11.0, -88.0 - hover),
		Vector2(0.0, -98.0 - hover),
		Vector2(11.0, -88.0 - hover),
		Vector2(13.0, -68.0 - hover),
	])
	draw_colored_polygon(mitre, robe_royal)
	draw_polyline(mitre, gold_trim, 2.2, true)
	draw_circle(Vector2(4.5 * f, -74.0 - hover), 3.0, Color(1.0, 0.86, 0.36))
	draw_circle(Vector2(-2.5 * f, -74.0 - hover), 2.4, Color(1.0, 0.86, 0.36))

	# Ornate Resurrection Censer-Staff
	var staff_base := Vector2(18.0 * f, -10.0 - hover)
	var staff_top := Vector2(22.0 * f, -82.0 - hover)
	if is_channeling_resurrection:
		staff_top = Vector2(18.0 * f, -94.0 - hover)
	elif ai_state == AIState.WINDUP and current_attack_type == BossAttackType.OVERHEAD_SLAM:
		staff_top = Vector2(-4.0 * f, -106.0 - hover)
	elif _attack_strike_flash > 0.0 and current_attack_type == BossAttackType.OVERHEAD_SLAM:
		staff_top = Vector2(44.0 * f, -12.0)

	draw_line(staff_base, staff_top, gold_trim, 3.8, true)
	var orb_col: Color = Color(1.0, 0.88, 0.42) if is_channeling_resurrection else Color(0.84, 0.36, 1.0)
	draw_circle(staff_top, 10.0, Color(orb_col.r, orb_col.g, orb_col.b, 0.35))
	draw_circle(staff_top, 5.5, orb_col)
