class_name ArticulatedVisualDriver
extends CharacterVisualDriver
## Expressive multi-limb articulated 2D animation driver for Soul Tether (Godot 4.7).
## 100% API-compatible drop-in upgrade over PlaceholderVisualDriver for CharacterController
## and SoulTether (TetherAnchor), featuring two strictly separated visual rigs:
## - HEAVY_KNIGHT (Muscle): Dark Gothic armored sentinel with 2-bone legs, heavy stomp
##   weight transfer, breathing cuirass & pauldrons, Verlet trailing cloak, greatsword &
##   tower shield combat poses, 360-degree tucked armored roll, wall climb, downed kneel,
##   luminous i-frame rim aura, dust puffs, and heavy landing shockwaves.
## - AIRY_HEALER (Healer): Luminous fantasy spirit-mender with buoyant hover motion,
##   Verlet/spring ribbon scarf, breathing cowl, orbiting spirit censer lantern, horizontal
##   ghost-streak air-dash with translucent afterimages, tucked wall-slide, web-swing leaned
##   arc, and glowing uplifted arms during casting & resurrection channeling.

enum VisualArchetype {
	HEAVY_KNIGHT,
	AIRY_HEALER,
}

@export var archetype: VisualArchetype = VisualArchetype.HEAVY_KNIGHT
@export var primary_color: Color = Color(0.54, 0.58, 0.66, 1.0)
@export var secondary_color: Color = Color(0.24, 0.27, 0.34, 1.0)
@export var accent_color: Color = Color(0.95, 0.62, 0.28, 1.0)
@export var iframe_glow_color: Color = Color(0.55, 0.94, 1.0, 0.92)
@export var animate_tether_anchor: bool = true
@export_range(0.2, 2.0, 0.05) var cloth_damping: float = 0.86
@export_range(0.0, 2.0, 0.05) var scarf_wave_amplitude: float = 1.0

# Core motion state fed by CharacterController
var _state: StringName = &"idle"
var _speed_ratio: float = 0.0
var _dodge_progress: float = 0.0
var _velocity: Vector2 = Vector2.ZERO
var _dodge_style: MovementProfile.DodgeStyle = MovementProfile.DodgeStyle.HEAVY_ROLL

# Procedural timing & spring state
var _time: float = 0.0
var _stride_phase: float = 0.0
var _climb_phase: float = 0.0
var _squash: Vector2 = Vector2.ONE
var _roll_angle: float = 0.0
var _footstep_pulse: float = 0.0
var _land_recoil: float = 0.0
var _pauldron_recoil: float = 0.0
var _sword_sway: float = 0.0
var _sword_sway_vel: float = 0.0
var _censer_orbit_angle: float = 0.0
var _censer_world_pos: Vector2 = Vector2.ZERO
var _censer_initialized: bool = false
var _afterimage_timer: float = 0.0
var _climb_dust_timer: float = 0.0
var _mote_timer: float = 0.0

# Sibling combat integration (auto-discovered, null-safe)
var _combat: CombatComponent = null
var _muscle_combat: MuscleCombat = null
var _healer_combat: HealerCombat = null
var _combat_bound: bool = false

# Active combat/cast action pose overlay
var _action_pose: StringName = &""
var _action_timer: float = 0.0
var _action_duration: float = 0.01
var _action_heavy: bool = false
var _action_step: int = 0

# Animated TetherAnchor chest coordinate in local space
var _animated_tether_local: Vector2 = Vector2(0.0, -56.0)
var _base_tether_local: Vector2 = Vector2(0.0, -56.0)

# Multi-segment Verlet cloth chains in world space (cloak for Muscle, scarf for Healer)
var _cloth_points: Array[Vector2] = []
var _cloth_prev: Array[Vector2] = []
var _cloth_initialized: bool = false

# World-space procedural FX pools
var _dust_puffs: Array[Dictionary] = []
var _shockwaves: Array[Dictionary] = []
var _afterimages: Array[Dictionary] = []
var _spirit_motes: Array[Dictionary] = []


func _ready() -> void:
	_base_tether_local = Vector2(0.0, -56.0) if archetype == VisualArchetype.HEAVY_KNIGHT else Vector2(0.0, -37.0)
	var anchor := get_node_or_null(tether_anchor_path) as Node2D
	if anchor != null:
		_base_tether_local = anchor.position
	_animated_tether_local = _base_tether_local
	_bind_sibling_combat()
	_init_cloth_chain()


func _process(delta: float) -> void:
	if not _combat_bound:
		_bind_sibling_combat()

	var dt := minf(delta, 0.05)
	_time += dt

	# Decay action pose timer
	if _action_timer > 0.0:
		_action_timer = maxf(0.0, _action_timer - dt)
		if _action_timer <= 0.0:
			_action_pose = &""

	# Relax squash-and-stretch and impact recoil springs
	var relax_rate := 10.0 if archetype == VisualArchetype.HEAVY_KNIGHT else 14.5
	_squash = _squash.lerp(Vector2.ONE, minf(1.0, dt * relax_rate))
	_footstep_pulse = maxf(0.0, _footstep_pulse - dt * 5.8)
	_land_recoil = maxf(0.0, _land_recoil - dt * 4.8)
	_pauldron_recoil = maxf(0.0, _pauldron_recoil - dt * 6.5)

	# Advance locomotion stride / climb phases
	if _state == &"run":
		var cycle_speed := 7.6 if archetype == VisualArchetype.HEAVY_KNIGHT else 13.0
		_stride_phase += dt * cycle_speed * clampf(_speed_ratio, 0.4, 1.45)
	else:
		_stride_phase = lerpf(_stride_phase, 0.0, minf(1.0, dt * 7.5))

	if _state == &"wall_climb":
		var climb_vel := clampf(absf(_velocity.y) / 155.0, 0.15, 1.3)
		var climb_dir := -1.0 if _velocity.y > 8.0 else 1.0
		if absf(_velocity.y) > 8.0:
			_climb_phase += dt * 9.5 * climb_vel * climb_dir
			_climb_dust_timer -= dt
			if _climb_dust_timer <= 0.0:
				_climb_dust_timer = 0.16
				_spawn_dust_burst(2, 0.5, Vector2(float(_facing) * 14.0, -34.0))
	else:
		_climb_dust_timer = 0.0

	# Secondary weapon pendulum sway (Heavy Knight)
	if archetype == VisualArchetype.HEAVY_KNIGHT:
		var target_sway := clampf(-_velocity.x * 0.0012, -0.35, 0.35) + sin(_stride_phase) * (0.09 if _state == &"run" else 0.0)
		var spring_acc := (target_sway - _sword_sway) * 42.0 - _sword_sway_vel * 7.5
		_sword_sway_vel += spring_acc * dt
		_sword_sway += _sword_sway_vel * dt

		if _state == &"dodge_active" and _dodge_style == MovementProfile.DodgeStyle.HEAVY_ROLL:
			_roll_angle = float(_facing) * _dodge_progress * TAU
		elif _state == &"dodge_startup" and _dodge_style == MovementProfile.DodgeStyle.HEAVY_ROLL:
			_roll_angle = lerpf(_roll_angle, float(_facing) * 0.42, minf(1.0, dt * 26.0))
		else:
			_roll_angle = lerpf(_roll_angle, 0.0, minf(1.0, dt * 16.0))
	else:
		_roll_angle = 0.0
		_update_healer_censer(dt)

	# Airy dash translucent ghost afterimages
	if _state == &"dodge_active" and _dodge_style == MovementProfile.DodgeStyle.AIRY_DASH:
		_afterimage_timer -= dt
		if _afterimage_timer <= 0.0:
			_afterimage_timer = 0.028
			_spawn_afterimage()
	else:
		_afterimage_timer = 0.0

	# Subtle spirit motes for Healer (amplified during casting & resurrection channeling)
	if archetype == VisualArchetype.AIRY_HEALER:
		var is_channel := _is_channeling_resurrect()
		var is_casting := _action_timer > 0.0
		var mote_interval := 0.055 if is_channel else (0.09 if is_casting else 0.24)
		_mote_timer -= dt
		if _mote_timer <= 0.0:
			_mote_timer = mote_interval
			_spawn_spirit_mote(is_channel)

	# Simulate Verlet cloth physics & animate TetherAnchor chest position
	_update_tether_anchor(dt)
	_update_cloth_chain(dt)
	_update_fx(dt)
	queue_redraw()


func set_facing(dir: int) -> void:
	super.set_facing(dir)


func set_motion_state(
	state_name: StringName,
	speed_ratio: float,
	dodge_progress: float,
	velocity: Vector2
) -> void:
	_state = state_name
	_speed_ratio = speed_ratio
	_dodge_progress = dodge_progress
	_velocity = velocity


func set_invulnerable(active: bool) -> void:
	super.set_invulnerable(active)


func on_jump() -> void:
	if archetype == VisualArchetype.HEAVY_KNIGHT:
		_squash = Vector2(0.84, 1.18)
		_pauldron_recoil = 0.65
		_spawn_dust_burst(5, 1.05, Vector2.ZERO)
	else:
		_squash = Vector2(0.76, 1.28)
		_spawn_dust_burst(3, 0.65, Vector2.ZERO)
		_spawn_spirit_mote(false)


func on_land(impact_speed: float, is_heavy: bool) -> void:
	var intensity := clampf(impact_speed / 650.0, 0.22, 1.0)
	if archetype == VisualArchetype.HEAVY_KNIGHT:
		_squash = Vector2(1.0 + 0.34 * intensity, 1.0 - 0.30 * intensity)
		_land_recoil = 0.65 + 0.35 * intensity
		_pauldron_recoil = 1.0
		_spawn_dust_burst(9 if is_heavy else 4, 1.35 if is_heavy else 0.85, Vector2.ZERO)
		if is_heavy:
			_spawn_shockwave(global_position + Vector2(0.0, -2.0), 54.0 + 26.0 * intensity, accent_color)
	else:
		_squash = Vector2(1.0 + 0.16 * intensity, 1.0 - 0.14 * intensity)
		_spawn_dust_burst(3, 0.5, Vector2.ZERO)


func on_footstep(is_heavy: bool) -> void:
	if is_heavy:
		_footstep_pulse = 1.0
		_pauldron_recoil = 0.45
		_squash = Vector2(1.07, 0.93)
		_spawn_dust_burst(3, 0.72, Vector2(float(_facing) * 6.0, 0.0))
	else:
		_spawn_dust_burst(1, 0.35, Vector2.ZERO)


func on_dodge_start(style: MovementProfile.DodgeStyle, _dir: int) -> void:
	_dodge_style = style
	if style == MovementProfile.DodgeStyle.HEAVY_ROLL:
		_squash = Vector2(1.22, 0.78)
		_pauldron_recoil = 0.8
		_spawn_dust_burst(6, 1.15, Vector2.ZERO)
	else:
		_squash = Vector2(1.40, 0.68)
		_spawn_afterimage()
		_spawn_dust_burst(4, 0.65, Vector2(0.0, -14.0))


func play_action_pose(action_name: StringName, duration: float, is_heavy: bool = false, step: int = 0) -> void:
	_action_pose = action_name
	_action_duration = maxf(0.08, duration)
	_action_timer = _action_duration
	_action_heavy = is_heavy
	_action_step = step


func get_tether_anchor_global_position() -> Vector2:
	var anchor := get_node_or_null(tether_anchor_path) as Node2D
	if anchor != null:
		return anchor.global_position
	return to_global(_animated_tether_local)


# ---------------------------------------------------------------------------
# Sibling Combat Integration
# ---------------------------------------------------------------------------

func _bind_sibling_combat() -> void:
	var parent := get_parent()
	if parent == null:
		return
	_combat_bound = true
	_combat = parent.get_node_or_null("CombatComponent") as CombatComponent
	_muscle_combat = parent.get_node_or_null("MuscleCombat") as MuscleCombat
	_healer_combat = parent.get_node_or_null("HealerCombat") as HealerCombat

	if _muscle_combat != null:
		if not _muscle_combat.attack_started.is_connected(_on_muscle_attack_started):
			_muscle_combat.attack_started.connect(_on_muscle_attack_started)
		if not _muscle_combat.taunt_triggered.is_connected(_on_muscle_taunt_triggered):
			_muscle_combat.taunt_triggered.connect(_on_muscle_taunt_triggered)

	if _healer_combat != null:
		if not _healer_combat.skill_cast.is_connected(_on_healer_skill_cast):
			_healer_combat.skill_cast.connect(_on_healer_skill_cast)


func _on_muscle_attack_started(attack_name: StringName, is_heavy: bool) -> void:
	if is_heavy:
		play_action_pose(&"attack_heavy", 0.71, true, 2)
		_squash = Vector2(0.90, 1.12)
	else:
		var step := 0
		if attack_name == &"light_2":
			step = 1
		elif attack_name == &"light_3":
			step = 2
		play_action_pose(&"attack_light", 0.39 if step < 2 else 0.48, false, step)
		_squash = Vector2(1.08, 0.94)


func _on_muscle_taunt_triggered(_origin: Vector2, _radius: float) -> void:
	play_action_pose(&"taunt", 0.62, false, 0)
	_squash = Vector2(1.14, 0.90)
	_spawn_shockwave(global_position + Vector2(0.0, -2.0), 76.0, Color(0.98, 0.34, 0.28, 0.9))


func _on_healer_skill_cast(skill_name: StringName) -> void:
	match skill_name:
		&"direct_heal", &"self_heal":
			play_action_pose(&"cast_heal", 0.40)
		&"empower":
			play_action_pose(&"cast_buff", 0.54)
		&"spirit_shield":
			play_action_pose(&"cast_shield", 0.48)
		&"stasis_push":
			play_action_pose(&"cast_stasis", 0.44)
			_squash = Vector2(1.20, 0.88)
		_:
			play_action_pose(&"cast_heal", 0.40)


func _is_downed() -> bool:
	return _combat != null and _combat.is_downed


func _is_guarding() -> bool:
	return _combat != null and _combat.is_guarding


func _is_parrying() -> bool:
	return _combat != null and _combat.parry_window_timer > 0.0


func _is_channeling_resurrect() -> bool:
	return _healer_combat != null and _healer_combat.is_channeling_resurrect


# ---------------------------------------------------------------------------
# Animated TetherAnchor (Soul Tether Chest Synchronization)
# ---------------------------------------------------------------------------

func _update_tether_anchor(dt: float) -> void:
	var target_local := _base_tether_local
	var f := float(_facing)

	if archetype == VisualArchetype.HEAVY_KNIGHT:
		var breath := sin(_time * 2.2) * 1.1
		var stomp_bob := -absf(sin(_stride_phase)) * 3.2 if _state == &"run" else 0.0
		var recoil_drop := _land_recoil * 6.5 + _footstep_pulse * 2.4
		var x_shift := f * 2.0
		var y_shift := breath + stomp_bob + recoil_drop

		if _state == &"dodge_active" and _dodge_style == MovementProfile.DodgeStyle.HEAVY_ROLL:
			var roll_center := Vector2(0.0, -30.0)
			var offset := Vector2(0.0, -10.0).rotated(_roll_angle)
			target_local = roll_center + offset
		else:
			if _is_downed():
				y_shift = 22.0 + sin(_time * 2.6) * 0.8
				x_shift = f * 4.5
			elif _state == &"dodge_startup" or _state == &"dodge_recovery":
				y_shift += 10.5
				x_shift += f * 4.5
			elif _is_guarding():
				y_shift += 5.0
				x_shift -= f * 1.5
			elif _state == &"wall_climb":
				y_shift = sin(_climb_phase * 2.0) * 2.6
				x_shift = f * 3.5
			target_local = _base_tether_local + Vector2(x_shift, y_shift)
	else:
		var hover_bob := sin(_time * 4.2) * 3.4
		if _state == &"run":
			hover_bob = sin(_stride_phase * 2.0) * 2.2 - 1.5
		var tilt_x := clampf(_velocity.x * 0.012, -5.0, 5.0)
		var y_shift := hover_bob

		if _is_channeling_resurrect():
			y_shift = -9.5 + sin(_time * 6.0) * 2.2
			tilt_x = 0.0
		elif _state == &"dodge_active":
			tilt_x = f * 6.0
			y_shift = -1.0
		elif _state == &"web_swing":
			tilt_x = clampf(_velocity.x * 0.018, -7.0, 7.0)
			y_shift = -2.0
		elif _state == &"wall_slide":
			tilt_x = -f * 2.0
			y_shift = 0.0

		target_local = _base_tether_local + Vector2(tilt_x, y_shift)

	_animated_tether_local = _animated_tether_local.lerp(target_local, minf(1.0, dt * 22.0))

	if animate_tether_anchor:
		var anchor := get_node_or_null(tether_anchor_path) as Node2D
		if anchor != null:
			anchor.position = _animated_tether_local


# ---------------------------------------------------------------------------
# Multi-Segment Verlet Cloth Simulation (Knight Cloak / Healer Scarf)
# ---------------------------------------------------------------------------

func _init_cloth_chain() -> void:
	_cloth_points.clear()
	_cloth_prev.clear()
	var count := 5 if archetype == VisualArchetype.HEAVY_KNIGHT else 5
	var seg_len := 13.0 if archetype == VisualArchetype.HEAVY_KNIGHT else 9.8
	var anchor := _get_cloth_anchor_global()
	for i in range(count):
		var pt := anchor + Vector2(-float(_facing) * float(i) * seg_len * 0.42, float(i) * seg_len * 0.88)
		_cloth_points.append(pt)
		_cloth_prev.append(pt)
	_cloth_initialized = true


func _get_cloth_anchor_global() -> Vector2:
	var f := float(_facing)
	if archetype == VisualArchetype.HEAVY_KNIGHT:
		var shoulder_local := _animated_tether_local + Vector2(-f * 6.0, -9.5)
		return to_global(shoulder_local)
	var neck_local := _animated_tether_local + Vector2(-f * 2.0, -8.5)
	return to_global(neck_local)


func _update_cloth_chain(dt: float) -> void:
	if not _cloth_initialized or _cloth_points.is_empty():
		_init_cloth_chain()
		return

	var anchor := _get_cloth_anchor_global()
	# Snap chain cleanly on teleports / respawns
	if _cloth_points[0].distance_to(anchor) > 140.0:
		_init_cloth_chain()
		return

	var seg_len := 13.0 if archetype == VisualArchetype.HEAVY_KNIGHT else 9.8
	var gravity_y := 520.0 if archetype == VisualArchetype.HEAVY_KNIGHT else 85.0
	var wind_x := -float(_facing) * (65.0 if archetype == VisualArchetype.HEAVY_KNIGHT else 110.0)
	if _state == &"run" or _state == &"dodge_active":
		wind_x -= _velocity.x * (0.45 if archetype == VisualArchetype.HEAVY_KNIGHT else 0.72)
	if _is_channeling_resurrect():
		gravity_y = -180.0
		wind_x = -float(_facing) * 60.0

	_cloth_points[0] = anchor
	_cloth_prev[0] = anchor

	for i in range(1, _cloth_points.size()):
		var cur: Vector2 = _cloth_points[i]
		var prev: Vector2 = _cloth_prev[i]
		var vel: Vector2 = (cur - prev) * cloth_damping
		_cloth_prev[i] = cur

		var wave := 0.0
		if archetype == VisualArchetype.AIRY_HEALER:
			wave = sin(_time * 8.2 - float(i) * 1.15) * 140.0 * scarf_wave_amplitude
		else:
			wave = sin(_time * 3.8 - float(i) * 0.9) * 32.0

		var accel := Vector2(wind_x, gravity_y + wave)
		if _state == &"fall":
			accel.y -= 360.0 if archetype == VisualArchetype.HEAVY_KNIGHT else 240.0
		_cloth_points[i] = cur + vel + accel * dt * dt

	# Distance constraints (4 iterations for crisp, stretch-free silhouette)
	for _iter in range(4):
		_cloth_points[0] = anchor
		for i in range(1, _cloth_points.size()):
			var a: Vector2 = _cloth_points[i - 1]
			var b: Vector2 = _cloth_points[i]
			var diff: Vector2 = b - a
			var dist := diff.length()
			if dist > 0.001:
				var corr := (dist - seg_len) / dist
				if i == 1:
					_cloth_points[i] = b - diff * corr
				else:
					_cloth_points[i - 1] = a + diff * corr * 0.35
					_cloth_points[i] = b - diff * corr * 0.65


func _update_healer_censer(dt: float) -> void:
	var orbit_speed := 5.6 if _is_channeling_resurrect() else (4.2 if _action_timer > 0.0 else 2.2)
	_censer_orbit_angle += dt * orbit_speed
	var f := float(_facing)

	var target_local := _animated_tether_local + Vector2(
		f * 13.0 + cos(_censer_orbit_angle) * 5.0,
		2.0 + sin(_censer_orbit_angle * 1.4) * 3.5
	)
	if _is_channeling_resurrect():
		target_local = _animated_tether_local + Vector2(
			cos(_censer_orbit_angle) * 16.0,
			-22.0 + sin(_censer_orbit_angle) * 4.5
		)
	elif _action_pose == &"cast_buff":
		target_local = _animated_tether_local + Vector2(
			f * 4.0 + cos(_censer_orbit_angle) * 7.0,
			-21.0
		)
	elif _action_pose == &"cast_heal" or _action_pose == &"cast_shield":
		target_local = _animated_tether_local + Vector2(f * 18.0, -5.0)
	elif _state == &"dodge_active":
		target_local = _animated_tether_local + Vector2(-f * 14.0, 2.0)

	var target_world := to_global(target_local)
	if not _censer_initialized or _censer_world_pos.distance_to(target_world) > 150.0:
		_censer_world_pos = target_world
		_censer_initialized = true
	else:
		_censer_world_pos = _censer_world_pos.lerp(target_world, minf(1.0, dt * 14.0))


# ---------------------------------------------------------------------------
# FX Pools (Dust Puffs, Landing Shockwaves, Ghost Afterimages, Spirit Motes)
# ---------------------------------------------------------------------------

func _spawn_dust_burst(count: int, scale_factor: float, local_offset: Vector2) -> void:
	var origin := to_global(local_offset)
	for _i in range(count):
		var spread_x := randf_range(-58.0, 58.0) * scale_factor
		var lift_y := randf_range(-42.0, -10.0) * scale_factor
		_dust_puffs.append({
			"pos": origin + Vector2(randf_range(-10.0, 10.0), -2.0),
			"vel": Vector2(spread_x, lift_y),
			"radius": randf_range(3.2, 7.2) * scale_factor,
			"life": 0.0,
			"max_life": randf_range(0.24, 0.44),
		})


func _spawn_shockwave(world_pos: Vector2, max_radius: float, col: Color) -> void:
	_shockwaves.append({
		"pos": world_pos,
		"max_radius": max_radius,
		"color": col,
		"life": 0.0,
		"max_life": 0.34,
	})


func _spawn_afterimage() -> void:
	_afterimages.append({
		"pos": global_position,
		"facing": _facing,
		"lean": clampf(_velocity.x / 1200.0, -0.42, 0.42),
		"tether": _animated_tether_local,
		"life": 0.0,
		"max_life": 0.24,
	})


func _spawn_spirit_mote(rising_ritual: bool) -> void:
	var origin := _censer_world_pos if _censer_initialized else to_global(_animated_tether_local)
	var spread := Vector2(randf_range(-14.0, 14.0), randf_range(-6.0, 6.0))
	var vel := Vector2(randf_range(-18.0, 18.0), randf_range(-58.0, -24.0) if rising_ritual else randf_range(-28.0, -10.0))
	_spirit_motes.append({
		"pos": origin + spread,
		"vel": vel,
		"radius": randf_range(1.8, 3.6) if rising_ritual else randf_range(1.4, 2.6),
		"color": Color(1.0, 0.90, 0.48, 0.95) if rising_ritual else Color(accent_color.r, accent_color.g, accent_color.b, 0.9),
		"life": 0.0,
		"max_life": randf_range(0.35, 0.65),
	})


func _update_fx(dt: float) -> void:
	for i in range(_dust_puffs.size() - 1, -1, -1):
		var p: Dictionary = _dust_puffs[i]
		p["life"] = float(p["life"]) + dt
		if float(p["life"]) >= float(p["max_life"]):
			_dust_puffs.remove_at(i)
		else:
			p["pos"] = Vector2(p["pos"]) + Vector2(p["vel"]) * dt
			p["vel"] = Vector2(p["vel"]) * pow(0.16, dt)

	for i in range(_shockwaves.size() - 1, -1, -1):
		var sw: Dictionary = _shockwaves[i]
		sw["life"] = float(sw["life"]) + dt
		if float(sw["life"]) >= float(sw["max_life"]):
			_shockwaves.remove_at(i)

	for i in range(_afterimages.size() - 1, -1, -1):
		var a: Dictionary = _afterimages[i]
		a["life"] = float(a["life"]) + dt
		if float(a["life"]) >= float(a["max_life"]):
			_afterimages.remove_at(i)

	for i in range(_spirit_motes.size() - 1, -1, -1):
		var m: Dictionary = _spirit_motes[i]
		m["life"] = float(m["life"]) + dt
		if float(m["life"]) >= float(m["max_life"]):
			_spirit_motes.remove_at(i)
		else:
			m["pos"] = Vector2(m["pos"]) + Vector2(m["vel"]) * dt


# ---------------------------------------------------------------------------
# Drawing Entry Point
# ---------------------------------------------------------------------------

func _draw() -> void:
	_draw_shockwaves()
	_draw_afterimages()
	_draw_dust_puffs()
	_draw_spirit_motes()

	if archetype == VisualArchetype.HEAVY_KNIGHT:
		_draw_heavy_knight()
	else:
		_draw_airy_healer()


func _draw_shockwaves() -> void:
	for sw in _shockwaves:
		var t := clampf(float(sw["life"]) / float(sw["max_life"]), 0.0, 1.0)
		var ease_t := 1.0 - pow(1.0 - t, 2.2)
		var local_pos := to_local(Vector2(sw["pos"]))
		var rx := lerpf(10.0, float(sw["max_radius"]), ease_t)
		var ry := rx * 0.24
		var base_col: Color = sw["color"]
		var alpha := (1.0 - t) * 0.78
		var pts := PackedVector2Array()
		for seg in range(25):
			var ang := float(seg) / 24.0 * TAU
			pts.append(local_pos + Vector2(cos(ang) * rx, sin(ang) * ry))
		draw_polyline(pts, Color(base_col.r, base_col.g, base_col.b, alpha), 3.2 * (1.0 - t * 0.55), true)
		draw_polyline(pts, Color(1.0, 0.94, 0.80, alpha * 0.55), 1.4, true)


func _draw_dust_puffs() -> void:
	for p in _dust_puffs:
		var t := clampf(float(p["life"]) / float(p["max_life"]), 0.0, 1.0)
		var local_pos := to_local(Vector2(p["pos"]))
		var col := Color(0.66, 0.68, 0.74, (1.0 - t) * 0.44)
		if archetype == VisualArchetype.AIRY_HEALER:
			col = Color(0.58, 0.92, 1.0, (1.0 - t) * 0.40)
		draw_circle(local_pos, float(p["radius"]) * (1.0 + t * 0.55), col)


func _draw_spirit_motes() -> void:
	for m in _spirit_motes:
		var t := clampf(float(m["life"]) / float(m["max_life"]), 0.0, 1.0)
		var local_pos := to_local(Vector2(m["pos"]))
		var c: Color = m["color"]
		var alpha := sin(t * PI) * c.a
		draw_circle(local_pos, float(m["radius"]) * 1.9, Color(c.r, c.g, c.b, alpha * 0.28))
		draw_circle(local_pos, float(m["radius"]), Color(1.0, 1.0, 1.0, alpha * 0.92))


func _draw_afterimages() -> void:
	for a in _afterimages:
		var t := clampf(float(a["life"]) / float(a["max_life"]), 0.0, 1.0)
		var local_pos := to_local(Vector2(a["pos"]))
		var alpha := (1.0 - t) * 0.48
		var ghost_col := Color(accent_color.r, accent_color.g, accent_color.b, alpha)
		var rim_col := Color(iframe_glow_color.r, iframe_glow_color.g, iframe_glow_color.b, alpha * 0.8)
		var f := float(int(a["facing"]))

		# Ghost-streak motion lines
		draw_line(
			local_pos + Vector2(-f * 26.0, -36.0),
			local_pos + Vector2(f * 8.0, -36.0),
			Color(accent_color.r, accent_color.g, accent_color.b, alpha * 0.65),
			2.0,
			true
		)
		draw_line(
			local_pos + Vector2(-f * 20.0, -22.0),
			local_pos + Vector2(f * 4.0, -22.0),
			Color(iframe_glow_color.r, iframe_glow_color.g, iframe_glow_color.b, alpha * 0.45),
			1.4,
			true
		)

		# Tall sleek elongated phantom cloak & cowl silhouette
		var pts := PackedVector2Array([
			local_pos + Vector2(-8.0 * f, -6.0),
			local_pos + Vector2(7.0 * f, -12.0),
			local_pos + Vector2(4.0 * f, -50.0),
			local_pos + Vector2(-9.0 * f, -42.0),
		])
		draw_colored_polygon(pts, ghost_col)
		draw_circle(local_pos + Vector2(3.0 * f, -54.0), 6.2, ghost_col)
		draw_arc(local_pos + Vector2(3.0 * f, -54.0), 6.5, 0.0, TAU, 16, rim_col, 1.1, true)


# ---------------------------------------------------------------------------
# HEAVY DARK SOULS KNIGHT RIG (Muscle — Tall, Slim Gothic Sentinel)
# ---------------------------------------------------------------------------

func _draw_heavy_knight() -> void:
	var f := float(_facing)
	var body_alpha := 0.70 if _invulnerable else 1.0

	# Gothic weathered iron & ember palette
	var iron_light := Color(primary_color.r, primary_color.g, primary_color.b, body_alpha)
	var iron_mid := iron_light.darkened(0.22)
	var iron_dark := Color(secondary_color.r, secondary_color.g, secondary_color.b, body_alpha)
	var iron_rim := Color(0.84, 0.88, 0.94, body_alpha * 0.72)
	var cloak_col := Color(0.30, 0.12, 0.16, body_alpha)
	var cloak_edge := Color(0.46, 0.19, 0.22, body_alpha * 0.85)
	var visor_col := Color(accent_color.r, accent_color.g, accent_color.b, 1.0)

	var downed := _is_downed()
	var guarding := _is_guarding()
	var parrying := _is_parrying()
	var rolling := _state == &"dodge_active" and _dodge_style == MovementProfile.DodgeStyle.HEAVY_ROLL

	# 1. Draw Verlet trailing tattered cloak in local space (behind armor)
	_draw_knight_cloak(cloak_col, cloak_edge)

	# 2. Compute articulated tall slender pose offsets (~86px towering silhouette)
	var breath := sin(_time * 2.2) * 1.1
	var step_bob := -absf(sin(_stride_phase)) * 3.8 if _state == &"run" else 0.0
	var recoil_y := _land_recoil * 7.5 + _footstep_pulse * 2.4
	var hip_pos := Vector2(0.0, -40.0 + breath * 0.4 + step_bob + recoil_y)
	var torso_lean := 0.03 * f

	if _state == &"run":
		torso_lean = 0.14 * f + sin(_stride_phase * 2.0) * 0.03 * f
	elif _state == &"dodge_startup":
		hip_pos.y += 10.5
		torso_lean = 0.44 * f
	elif _state == &"dodge_recovery":
		hip_pos.y += 8.5
		torso_lean = 0.30 * f
	elif _state == &"wall_climb":
		hip_pos = Vector2(f * 2.5, -40.0 + sin(_climb_phase * 2.0) * 2.8)
		torso_lean = 0.12 * f
	elif guarding:
		hip_pos.y += 5.0
		torso_lean = 0.14 * f
	elif downed:
		hip_pos = Vector2(f * 2.0, -18.0 + sin(_time * 2.6) * 0.7)
		torso_lean = 0.40 * f

	# Apply combat action lean & lunge
	var action_t := 0.0
	if _action_timer > 0.0:
		action_t = 1.0 - clampf(_action_timer / _action_duration, 0.0, 1.0)
		if _action_pose == &"attack_light":
			if action_t < 0.25:
				torso_lean -= 0.20 * f * (action_t / 0.25)
			elif action_t < 0.58:
				var sw := (action_t - 0.25) / 0.33
				torso_lean += lerpf(-0.20, 0.30, sw) * f
				hip_pos.x += f * 5.0 * sw
			else:
				var rec := (action_t - 0.58) / 0.42
				torso_lean += lerpf(0.30, 0.0, rec) * f
		elif _action_pose == &"attack_heavy":
			if action_t < 0.38:
				var w := action_t / 0.38
				torso_lean -= 0.34 * f * w
				hip_pos.y += 4.5 * w
			elif action_t < 0.58:
				var slam := (action_t - 0.38) / 0.20
				torso_lean += lerpf(-0.34, 0.50, slam) * f
				hip_pos.x += f * 7.5 * slam
				hip_pos.y += 7.0 * slam
			else:
				var rec := (action_t - 0.58) / 0.42
				torso_lean += lerpf(0.50, 0.0, rec) * f
				hip_pos.y += 7.0 * (1.0 - rec)
		elif _action_pose == &"taunt":
			var roar := sin(action_t * PI)
			torso_lean -= 0.22 * f * roar
			hip_pos.y -= 3.0 * roar

	# Apply roll or body transform around hip pivot
	if rolling:
		draw_set_transform(Vector2(0.0, -30.0), _roll_angle, _squash * Vector2(0.88, 0.78))
		hip_pos = Vector2(0.0, 4.0)
		torso_lean = 0.40 * f
	else:
		draw_set_transform(Vector2.ZERO, 0.0, _squash)

	# Luminous i-frame rim aura behind & around knight
	if _invulnerable:
		var aura_center := Vector2(0.0, -4.0) if rolling else hip_pos + Vector2(0.0, -10.0)
		draw_circle(aura_center, 34.0, Color(iframe_glow_color.r, iframe_glow_color.g, iframe_glow_color.b, 0.13))
		draw_arc(aura_center, 36.0, 0.0, TAU, 32, iframe_glow_color, 2.8, true)
		draw_arc(aura_center, 30.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.44), 1.3, true)

	# 3. Long Slender Articulated 2-Bone Legs (Back leg then Front leg)
	var back_foot := _compute_knight_foot_target(false, hip_pos, f, downed, rolling)
	var front_foot := _compute_knight_foot_target(true, hip_pos, f, downed, rolling)
	_draw_knight_leg(hip_pos + Vector2(-f * 3.0, 2.0), back_foot, f, iron_dark, iron_dark.darkened(0.18), iron_mid)
	_draw_knight_leg(hip_pos + Vector2(f * 3.0, 2.0), front_foot, f, iron_mid, iron_dark, iron_rim)

	# 4. Tall, Slim Torso Spine, Sculpted Shoulders & Elongated Helm Anchors
	var torso_up := Vector2(sin(torso_lean), -cos(torso_lean))
	var torso_right := Vector2(cos(torso_lean), sin(torso_lean)) * f
	var chest_pos := hip_pos + torso_up * 18.0
	var shoulder_center := hip_pos + torso_up * 29.0 + Vector2(0.0, _pauldron_recoil * 2.2)
	var back_shoulder := shoulder_center - torso_right * 8.2
	var front_shoulder := shoulder_center + torso_right * 8.2
	var head_pos := shoulder_center + torso_up * 11.5 + torso_right * (2.0 if downed else 0.8)

	# 5. Back Arm + Tall Sleek Tower Shield
	var back_hand := back_shoulder + torso_right * 5.5 - torso_up * 16.0
	if guarding:
		back_hand = chest_pos + torso_right * 13.5 + torso_up * 4.0
	elif _state == &"wall_climb":
		var climb_l := sin(_climb_phase + PI)
		back_hand = shoulder_center + torso_right * 9.0 + torso_up * (8.0 + climb_l * 15.0)
	elif _state == &"run":
		back_hand = back_shoulder + torso_right * (sin(_stride_phase + PI) * 8.5) - torso_up * 15.0
	elif _action_pose == &"attack_heavy" and _action_timer > 0.0:
		back_hand = shoulder_center + torso_up * 14.0 + torso_right * 4.0
	elif _action_pose == &"taunt" and _action_timer > 0.0:
		back_hand = back_shoulder - torso_right * 8.0 + torso_up * 12.0
	elif rolling:
		back_hand = chest_pos + torso_right * 5.0 - torso_up * 5.0

	_draw_knight_arm(back_shoulder, back_hand, f, iron_dark, iron_mid)
	_draw_knight_shield(back_hand, torso_lean, f, guarding, parrying, iron_dark, iron_light, iron_rim, visor_col)

	# Back Pauldron (slim sculpted shoulder guard)
	_draw_pauldron(back_shoulder, 5.8, iron_dark, iron_mid, body_alpha)

	# 6. Slim Aristocratic Gothic Cuirass, Narrow Waist Belt & Tassets
	_draw_knight_torso(hip_pos, torso_up, torso_right, iron_light, iron_mid, iron_dark, iron_rim, body_alpha)

	# Subtle Soul Tether Ember Core on Chest
	var core_pos := chest_pos + torso_right * 2.0
	draw_circle(core_pos, 4.0, Color(iframe_glow_color.r, iframe_glow_color.g, iframe_glow_color.b, 0.24))
	draw_circle(core_pos, 2.0, Color(0.84, 0.98, 1.0, 0.85))

	# 7. Elongated Gothic Greathelm + Glowing Visor Slit
	_draw_knight_helm(head_pos, torso_lean + (0.34 * f if downed else 0.0), f, iron_light, iron_dark, iron_rim, visor_col, downed)

	# 8. Front Arm + Long Slender Greatsword + Front Pauldron
	var front_hand := front_shoulder + torso_right * 3.5 - torso_up * 17.5
	var sword_angle := -0.42 * f + _sword_sway
	var sword_grounded := false

	if downed:
		front_hand = chest_pos + torso_right * 9.5 - torso_up * 7.0
		sword_angle = PI * 0.5
		sword_grounded = true
	elif rolling:
		front_hand = chest_pos + torso_right * 3.5 - torso_up * 6.0
		sword_angle = torso_lean + 0.65 * f
	elif _state == &"wall_climb":
		var climb_r := sin(_climb_phase)
		front_hand = shoulder_center + torso_right * 10.0 + torso_up * (8.0 + climb_r * 15.0)
		sword_angle = -2.25 * f
	elif guarding:
		front_hand = front_shoulder - torso_right * 2.5 - torso_up * 12.0
		sword_angle = -1.10 * f
	elif _action_pose == &"attack_light" and _action_timer > 0.0:
		var swing_sign := -1.0 if (_action_step % 2 == 1) else 1.0
		if action_t < 0.25:
			var w := action_t / 0.25
			front_hand = front_shoulder - torso_right * (9.0 * w) + torso_up * (12.0 * w * swing_sign)
			sword_angle = (-1.95 * swing_sign) * f
		elif action_t < 0.58:
			var sw := (action_t - 0.25) / 0.33
			front_hand = chest_pos + torso_right * 17.0 + torso_up * (lerpf(14.0, -12.0, sw) * swing_sign)
			sword_angle = lerpf(-1.7, 0.85, sw) * swing_sign * f
		else:
			var rec := (action_t - 0.58) / 0.42
			front_hand = chest_pos + torso_right * lerpf(15.0, 4.5, rec) - torso_up * lerpf(12.0, 14.0, rec)
			sword_angle = lerpf(0.85 * swing_sign, -0.42, rec) * f
	elif _action_pose == &"attack_heavy" and _action_timer > 0.0:
		if action_t < 0.38:
			var w := action_t / 0.38
			front_hand = shoulder_center - torso_right * (5.5 * w) + torso_up * (18.0 * w)
			sword_angle = (-2.35 * f) * w
		elif action_t < 0.58:
			var slam := (action_t - 0.38) / 0.20
			front_hand = chest_pos + torso_right * 18.0 + torso_up * lerpf(20.0, -16.0, slam)
			sword_angle = lerpf(-2.2, 1.15, slam) * f
		else:
			var rec := (action_t - 0.58) / 0.42
			front_hand = chest_pos + torso_right * lerpf(17.0, 4.5, rec) - torso_up * lerpf(16.0, 14.0, rec)
			sword_angle = lerpf(1.15, -0.42, rec) * f
	elif _action_pose == &"taunt" and _action_timer > 0.0:
		var roar := sin(action_t * PI)
		front_hand = front_shoulder + torso_right * 8.0 + torso_up * (16.0 * roar)
		sword_angle = -1.65 * f
	elif _state == &"run":
		front_hand = front_shoulder + torso_right * (sin(_stride_phase) * 9.0) - torso_up * 15.0
		sword_angle = (-0.55 + sin(_stride_phase) * 0.14) * f + _sword_sway

	_draw_knight_arm(front_shoulder, front_hand, f, iron_light, iron_dark)
	_draw_greatsword(front_hand, sword_angle, f, sword_grounded, iron_light, iron_dark, iron_rim, visor_col)
	_draw_pauldron(front_shoulder, 6.6, iron_light, iron_rim, body_alpha)

	# Heavy dodge recovery stance spark cue
	if _state == &"dodge_recovery":
		draw_rect(Rect2(Vector2(-12.0, -3.0), Vector2(24.0, 2.5)), Color(accent_color.r, accent_color.g, accent_color.b, 0.55))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _compute_knight_foot_target(is_front: bool, hip_pos: Vector2, f: float, downed: bool, rolling: bool) -> Vector2:
	var side := 1.0 if is_front else -1.0
	if rolling:
		return hip_pos + Vector2(f * (5.0 * side), 14.0)
	if downed:
		if is_front:
			return Vector2(f * 13.0, -1.0)
		return Vector2(-f * 15.0, -1.5)
	if _state == &"wall_climb":
		var ph := _climb_phase + (0.0 if is_front else PI)
		return hip_pos + Vector2(f * 7.0, 28.0 - sin(ph) * 10.0)
	if _state == &"jump":
		return hip_pos + Vector2(f * (6.0 if is_front else -7.5), 30.0 if is_front else 36.0)
	if _state == &"fall":
		return hip_pos + Vector2(f * (7.0 if is_front else -8.5), 35.0)
	if _state == &"run":
		var ph := _stride_phase + (0.0 if is_front else PI)
		var stride_x := sin(ph) * 17.5
		var lift_y := maxf(0.0, -cos(ph)) * 11.5
		return Vector2(stride_x, -lift_y)
	# Sleek tall stance (narrower than before)
	var stance_w := 8.5 if _is_guarding() else 6.0
	return Vector2(f * side * stance_w, 0.0)


func _draw_knight_leg(hip_joint: Vector2, foot_pos: Vector2, f: float, armor_col: Color, dark_col: Color, rim_col: Color) -> void:
	var knee := _solve_two_bone_ik(hip_joint, foot_pos, 20.5, 21.0, f)
	# Long slim armored thigh cuisse
	draw_line(hip_joint, knee, dark_col, 6.2, true)
	draw_line(hip_joint, knee, armor_col, 4.4, true)
	# Sculpted slim knee poleyn cap
	draw_circle(knee, 3.4, armor_col)
	draw_arc(knee, 3.4, 0.0, TAU, 12, rim_col, 1.0, true)
	# Long slim greave / shin
	draw_line(knee, foot_pos + Vector2(0.0, -2.5), dark_col, 5.6, true)
	draw_line(knee, foot_pos + Vector2(0.0, -2.5), armor_col, 3.8, true)
	# Pointed gothic sabaton boot
	var boot := PackedVector2Array([
		foot_pos + Vector2(-3.2 * f, -4.0),
		foot_pos + Vector2(7.0 * f, -2.5),
		foot_pos + Vector2(8.0 * f, 0.0),
		foot_pos + Vector2(-4.0 * f, 0.0),
	])
	draw_colored_polygon(boot, dark_col)
	draw_line(foot_pos + Vector2(-2.8 * f, -3.2), foot_pos + Vector2(6.5 * f, -2.0), rim_col, 1.1, true)


func _draw_knight_arm(shoulder: Vector2, hand: Vector2, f: float, armor_col: Color, dark_col: Color) -> void:
	var elbow := _solve_two_bone_ik(shoulder, hand, 13.5, 13.5, -f)
	draw_line(shoulder, elbow, dark_col, 5.2, true)
	draw_line(shoulder, elbow, armor_col, 3.6, true)
	draw_circle(elbow, 2.6, dark_col)
	draw_line(elbow, hand, dark_col, 4.8, true)
	draw_line(elbow, hand, armor_col, 3.4, true)
	# Slim iron gauntlet
	draw_circle(hand, 3.0, armor_col)


func _draw_knight_torso(
	hip_pos: Vector2,
	up: Vector2,
	right: Vector2,
	iron_light: Color,
	iron_mid: Color,
	iron_dark: Color,
	iron_rim: Color,
	alpha: float
) -> void:
	# Tall, slim V-tapered Gothic breastplate (narrow waist, sculpted chest)
	var cuirass := PackedVector2Array([
		hip_pos - right * 6.5 - up * 2.0,
		hip_pos + right * 6.5 - up * 2.0,
		hip_pos + right * 9.6 + up * 29.5,
		hip_pos - right * 9.6 + up * 29.5,
	])
	draw_colored_polygon(cuirass, iron_light)

	# Shaded back-half bevel
	var shade_half := PackedVector2Array([
		hip_pos - right * 6.5 - up * 2.0,
		hip_pos + right * 1.0 - up * 2.0,
		hip_pos + right * 1.8 + up * 29.5,
		hip_pos - right * 9.6 + up * 29.5,
	])
	draw_colored_polygon(shade_half, iron_mid)

	# Center gothic ridge highlight
	draw_line(hip_pos + right * 1.4 + up * 1.0, hip_pos + right * 2.0 + up * 28.5, iron_rim, 1.4, true)

	# Sleek iron belt & tapered waist tassets
	var belt := PackedVector2Array([
		hip_pos - right * 7.4 - up * 3.0,
		hip_pos + right * 7.4 - up * 3.0,
		hip_pos + right * 7.0 + up * 3.2,
		hip_pos - right * 7.0 + up * 3.2,
	])
	draw_colored_polygon(belt, iron_dark)
	var tasset := PackedVector2Array([
		hip_pos - right * 6.2 - up * 3.0,
		hip_pos + right * 6.2 - up * 3.0,
		hip_pos + right * 4.2 - up * 11.5,
		hip_pos - right * 4.2 - up * 11.5,
	])
	draw_colored_polygon(tasset, Color(0.28, 0.12, 0.16, alpha * 0.92))
	draw_rect(Rect2(hip_pos + right * 1.5 - Vector2(2.0, 2.0), Vector2(4.0, 4.0)), Color(accent_color.r, accent_color.g, accent_color.b, alpha * 0.85))


func _draw_pauldron(center: Vector2, radius: float, fill_col: Color, rim_col: Color, alpha: float) -> void:
	draw_circle(center, radius, fill_col)
	draw_circle(center + Vector2(0.0, 1.6), radius * 0.70, fill_col.darkened(0.24))
	draw_arc(center, radius, PI * 0.95, TAU + 0.15, 16, Color(rim_col.r, rim_col.g, rim_col.b, alpha * 0.85), 1.5, true)


func _draw_knight_helm(
	head_pos: Vector2,
	angle: float,
	f: float,
	iron_light: Color,
	iron_dark: Color,
	iron_rim: Color,
	visor_col: Color,
	downed: bool
) -> void:
	var up := Vector2(sin(angle), -cos(angle))
	var right := Vector2(cos(angle), sin(angle)) * f

	# Sleek tall gothic knight sallet/greathelm silhouette
	var helm := PackedVector2Array([
		head_pos - right * 5.8 - up * 6.8,
		head_pos + right * 6.4 - up * 6.5,
		head_pos + right * 6.0 + up * 6.2,
		head_pos + right * 1.6 + up * 10.5,
		head_pos - right * 5.8 + up * 6.5,
	])
	draw_colored_polygon(helm, iron_light)

	# Crown dark iron crest band
	var crown := PackedVector2Array([
		head_pos - right * 5.8 + up * 3.5,
		head_pos + right * 6.2 + up * 3.5,
		head_pos + right * 6.0 + up * 6.2,
		head_pos + right * 1.6 + up * 10.5,
		head_pos - right * 5.8 + up * 6.5,
	])
	draw_colored_polygon(crown, iron_dark)
	draw_line(head_pos - right * 5.4 + up * 6.2, head_pos + right * 5.8 + up * 6.2, iron_rim, 1.2, true)

	# Glowing ember visor slit (flickers slowly when downed)
	var flicker := 0.45 + 0.35 * sin(_time * 7.5) if downed else 1.0
	var v_start := head_pos + right * 1.0 + up * 0.8
	var v_end := head_pos + right * 6.2 + up * 0.8
	draw_line(v_start, v_end, Color(visor_col.r, visor_col.g, visor_col.b, flicker * 0.45), 4.2, true)
	draw_line(v_start, v_end, Color(visor_col.r, visor_col.g, visor_col.b, flicker), 2.0, true)


func _draw_knight_shield(
	hand_pos: Vector2,
	lean: float,
	f: float,
	guarding: bool,
	parrying: bool,
	iron_dark: Color,
	iron_light: Color,
	iron_rim: Color,
	visor_col: Color
) -> void:
	var shield_ang := lean + (0.04 * f if guarding else -0.22 * f)
	var up := Vector2(sin(shield_ang), -cos(shield_ang))
	var right := Vector2(cos(shield_ang), sin(shield_ang)) * f
	var s_width := 6.0 if guarding else 4.2
	var s_height := 20.5

	var pts := PackedVector2Array([
		hand_pos - right * s_width + up * s_height,
		hand_pos + right * s_width + up * s_height,
		hand_pos + right * s_width - up * (s_height * 0.55),
		hand_pos - up * (s_height * 1.15),
		hand_pos - right * s_width - up * (s_height * 0.55),
	])
	draw_colored_polygon(pts, iron_dark)
	var rim := Color(1.0, 0.90, 0.36, 0.96) if parrying else (visor_col if guarding else iron_rim)
	var outline := PackedVector2Array(pts)
	outline.append(pts[0])
	draw_polyline(outline, rim, 2.0 if parrying else 1.4, true)
	draw_circle(hand_pos + up * 2.5, 2.4, iron_light)


func _draw_greatsword(
	hand_pos: Vector2,
	angle: float,
	f: float,
	grounded: bool,
	iron_light: Color,
	iron_dark: Color,
	iron_rim: Color,
	visor_col: Color
) -> void:
	var dir := Vector2(0.0, 1.0) if grounded else Vector2(cos(angle) * f, sin(angle))
	var perp := Vector2(-dir.y, dir.x)

	# Longer, leaner Gothic greatsword
	var pommel := hand_pos - dir * 12.0
	var guard_pt := hand_pos + dir * 5.0
	var tip := hand_pos + dir * 52.0

	draw_line(pommel, guard_pt, iron_dark, 2.8, true)
	draw_circle(pommel, 2.4, visor_col)

	# Sleek Gothic crossguard
	draw_line(guard_pt - perp * 7.2, guard_pt + perp * 7.2, iron_dark, 3.6, true)
	draw_line(guard_pt - perp * 6.2, guard_pt + perp * 6.2, iron_rim, 1.2, true)

	# Long slender beveled greatsword blade
	var blade := PackedVector2Array([
		guard_pt - perp * 3.1,
		guard_pt + perp * 3.1,
		hand_pos + dir * 43.0 + perp * 2.1,
		tip,
		hand_pos + dir * 43.0 - perp * 2.1,
	])
	draw_colored_polygon(blade, iron_light)
	draw_line(guard_pt + dir * 2.0, hand_pos + dir * 39.0, iron_dark, 1.5, true)
	draw_line(guard_pt + perp * 2.8, tip, iron_rim, 1.1, true)
	if _action_heavy and _action_timer > 0.0:
		var ember_alpha := clampf(_action_timer / _action_duration, 0.25, 1.0)
		draw_line(guard_pt + perp * 3.0, tip, Color(visor_col.r, visor_col.g, visor_col.b, ember_alpha * 0.9), 2.4, true)


func _draw_knight_cloak(cloak_col: Color, edge_col: Color) -> void:
	if _cloth_points.size() < 2:
		return
	var left_edge := PackedVector2Array()
	var right_edge := PackedVector2Array()
	var count := _cloth_points.size()
	for i in range(count):
		var pt := to_local(_cloth_points[i])
		var t := float(i) / float(count - 1)
		var raw_dir: Vector2
		if i < count - 1:
			raw_dir = to_local(_cloth_points[i + 1]) - pt
		else:
			raw_dir = pt - to_local(_cloth_points[i - 1])
		var dir := raw_dir.normalized() if raw_dir.length() > 0.001 else Vector2.DOWN
		var perp := Vector2(-dir.y, dir.x)
		var half_w := lerpf(4.8, 9.2, t)
		left_edge.append(pt + perp * half_w)
		right_edge.append(pt - perp * half_w)

	var poly := PackedVector2Array()
	for p in left_edge:
		poly.append(p)
	for i in range(right_edge.size() - 1, -1, -1):
		poly.append(right_edge[i])

	draw_colored_polygon(poly, cloak_col)
	draw_polyline(left_edge, edge_col, 1.3, true)


# ---------------------------------------------------------------------------
# LIGHT AIRY HEALER RIG (Healer — Tall, Willowy, Slender Spirit-Mender)
# ---------------------------------------------------------------------------

func _draw_airy_healer() -> void:
	var f := float(_facing)
	var body_alpha := 0.58 if _invulnerable else 1.0
	var is_channel := _is_channeling_resurrect()
	var is_casting := _action_timer > 0.0
	var is_dash := _state == &"dodge_active" and _dodge_style == MovementProfile.DodgeStyle.AIRY_DASH

	# Luminous Fantasy palette (ethereal alabaster, celeste sky, glowing cyan-violet spirit light)
	var robe_main := Color(primary_color.r, primary_color.g, primary_color.b, body_alpha)
	var robe_shade := Color(secondary_color.r, secondary_color.g, secondary_color.b, body_alpha)
	var spirit_cyan := Color(accent_color.r, accent_color.g, accent_color.b, 0.96)
	var spirit_violet := Color(iframe_glow_color.r, iframe_glow_color.g, iframe_glow_color.b, 0.92)
	var ritual_gold := Color(1.0, 0.90, 0.48, 0.96)
	var active_glow := ritual_gold if (is_channel or _action_pose == &"cast_buff") else (spirit_violet if _action_pose == &"cast_stasis" else spirit_cyan)

	# 1. Draw multi-segment Verlet luminous scarf ribbon behind figure
	_draw_healer_scarf(spirit_cyan, spirit_violet, body_alpha)

	# 2. Compute buoyant hover, tilt, and dash elongation (~62px willowy slender silhouette)
	var hover_y := sin(_time * 4.2) * 3.2
	if _state == &"run":
		hover_y = sin(_stride_phase * 2.0) * 2.0 - 1.5
	elif is_channel:
		hover_y = -9.5 + sin(_time * 6.0) * 2.2

	var lean := clampf(_velocity.x / 1450.0, -0.26, 0.26)
	var scale_vec := _squash
	if is_dash:
		lean = 0.40 * f
		scale_vec = Vector2(1.30, 0.76)
	elif _state == &"wall_slide":
		lean = -0.18 * f
	elif _state == &"web_swing":
		lean = clampf(_velocity.x / 900.0, -0.42, 0.42) + 0.14 * f
	elif is_channel:
		lean = 0.0

	var pivot := Vector2(0.0, -31.0 + hover_y)
	draw_set_transform(pivot, lean, scale_vec)

	# 3. I-frame luminous halo & dash streak
	if _invulnerable:
		draw_circle(Vector2.ZERO, 24.0, Color(spirit_violet.r, spirit_violet.g, spirit_violet.b, 0.16))
		draw_arc(Vector2.ZERO, 27.0, 0.0, TAU, 28, spirit_violet, 2.3, true)
		draw_arc(Vector2.ZERO, 21.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.50), 1.1, true)

	if is_dash:
		draw_line(Vector2(-f * 32.0, -6.0), Vector2(f * 14.0, -6.0), Color(spirit_cyan.r, spirit_cyan.g, spirit_cyan.b, 0.78), 2.6, true)
		draw_line(Vector2(-f * 26.0, 5.0), Vector2(f * 10.0, 5.0), Color(spirit_violet.r, spirit_violet.g, spirit_violet.b, 0.60), 1.8, true)

	# 4. Slender Back Sleeve / Arm
	var back_shoulder := Vector2(-f * 3.4, -13.0)
	var front_shoulder := Vector2(f * 3.4, -13.0)
	var back_hand := back_shoulder + Vector2(-f * 5.2, 15.0 + sin(_time * 4.2 + 1.0) * 1.6)
	var front_hand := front_shoulder + Vector2(f * 6.0, 13.5 + sin(_time * 4.2) * 1.6)

	if is_channel:
		var lift := 18.0 + sin(_time * 6.0) * 2.0
		back_hand = back_shoulder + Vector2(-f * 9.5, -lift)
		front_hand = front_shoulder + Vector2(f * 9.5, -lift)
	elif is_casting:
		var ct := 1.0 - clampf(_action_timer / _action_duration, 0.0, 1.0)
		var flourish := sin(ct * PI)
		if _action_pose == &"cast_buff":
			back_hand = back_shoulder + Vector2(-f * 8.0, -16.0 * flourish)
			front_hand = front_shoulder + Vector2(f * 8.0, -17.0 * flourish)
		elif _action_pose == &"cast_stasis":
			back_hand = back_shoulder + Vector2(-f * (13.0 * flourish), -3.0)
			front_hand = front_shoulder + Vector2(f * (13.0 * flourish), -3.0)
		elif _action_pose == &"cast_shield":
			back_hand = back_shoulder + Vector2(f * (5.5 * flourish), -10.0 * flourish)
			front_hand = front_shoulder + Vector2(f * (12.5 * flourish), -11.0 * flourish)
		else:
			back_hand = back_shoulder + Vector2(-f * 4.5, -7.0 * flourish)
			front_hand = front_shoulder + Vector2(f * (14.0 * flourish), -9.0 * flourish)
	elif _state == &"web_swing":
		front_hand = front_shoulder + Vector2(f * 3.5, -20.0)
		back_hand = back_shoulder + Vector2(-f * 8.5, 9.0)
	elif _state == &"wall_slide":
		front_hand = front_shoulder + Vector2(f * 8.0, -8.0)
		back_hand = back_shoulder + Vector2(-f * 4.5, 11.0)
	elif is_dash:
		back_hand = back_shoulder + Vector2(-f * 11.0, 6.0)
		front_hand = front_shoulder + Vector2(-f * 9.0, 8.0)
	elif _state == &"fall":
		back_hand = back_shoulder + Vector2(-f * 9.0, 3.0)
		front_hand = front_shoulder + Vector2(f * 9.0, 3.0)

	_draw_healer_sleeve(back_shoulder, back_hand, robe_shade, active_glow, is_channel or is_casting)

	# 5. Tall Slender Flowing Spirit Robe + Subtle Floating Legs Silhouette
	var hem_flutter := sin(_time * 7.0) * 2.0
	var hem_spread := 9.2 if _state == &"fall" else (8.4 if is_channel else 7.4)
	var hem_shift := -f * (4.2 if (_state == &"run" or is_dash) else 0.0)
	# Subtle slender floating feet peeking below robe hem
	draw_line(Vector2(-2.2 + hem_shift * 0.4, 18.0), Vector2(-3.0 + hem_shift * 0.7, 27.5), robe_shade, 2.2, true)
	draw_line(Vector2(2.2 + hem_shift * 0.4, 18.0), Vector2(1.4 + hem_shift * 0.6, 26.5), robe_shade, 2.2, true)

	var robe := PackedVector2Array([
		Vector2(-3.6, -15.5),
		Vector2(3.6, -15.5),
		Vector2(4.4, -2.0),
		Vector2(hem_spread + hem_shift, 23.5 + hem_flutter * 0.4),
		Vector2(2.8 + hem_shift * 0.5, 19.0 - hem_flutter * 0.3),
		Vector2(-2.2 + hem_shift * 0.5, 22.0 + hem_flutter * 0.4),
		Vector2(-hem_spread + hem_shift, 23.5 - hem_flutter * 0.4),
		Vector2(-4.4, -2.0),
	])
	draw_colored_polygon(robe, robe_main)

	# Luminous celestial trim along robe hem
	var hem_line := PackedVector2Array([
		Vector2(-hem_spread + hem_shift, 23.5 - hem_flutter * 0.4),
		Vector2(-2.2 + hem_shift * 0.5, 22.0 + hem_flutter * 0.4),
		Vector2(2.8 + hem_shift * 0.5, 19.0 - hem_flutter * 0.3),
		Vector2(hem_spread + hem_shift, 23.5 + hem_flutter * 0.4),
	])
	draw_polyline(hem_line, Color(robe_shade.r, robe_shade.g, robe_shade.b, body_alpha * 0.92), 1.8, true)
	draw_polyline(hem_line, Color(active_glow.r, active_glow.g, active_glow.b, body_alpha * 0.45), 1.0, true)

	# 6. Luminous Chest Soul Core (Tether Anchor heart)
	var core_pos := Vector2(f * 1.4, -6.5)
	var core_pulse := 1.0 + sin(_time * 6.2) * 0.14
	draw_circle(core_pos, 5.2 * core_pulse, Color(active_glow.r, active_glow.g, active_glow.b, 0.25))
	draw_circle(core_pos, 3.0 * core_pulse, active_glow)
	draw_circle(core_pos, 1.5, Color(1.0, 1.0, 1.0, 0.95))

	# 7. Graceful Slender Pointed Spirit Hood & Cowl
	var cowl_breath := sin(_time * 4.2) * 0.6
	var head_center := Vector2(0.0, -22.5 + cowl_breath * 0.4)
	var hood_tail := PackedVector2Array([
		head_center + Vector2(-f * 3.0, -5.8),
		head_center + Vector2(-f * 11.5, -2.0 + sin(_time * 6.5) * 1.3),
		head_center + Vector2(-f * 6.0, 4.8),
		head_center + Vector2(-f * 1.0, 3.5),
	])
	draw_colored_polygon(hood_tail, robe_shade)
	draw_circle(head_center, 6.8, robe_main)
	draw_arc(head_center, 6.8, -PI * 0.85, PI * 0.15, 16, Color(1.0, 1.0, 1.0, body_alpha * 0.55), 1.2, true)
	draw_circle(head_center + Vector2(f * 2.4, 0.4), 4.2, Color(0.14, 0.20, 0.34, body_alpha * 0.88))
	draw_circle(head_center + Vector2(f * 4.0, -0.4), 1.7, active_glow)
	draw_circle(head_center + Vector2(f * 4.0, -0.4), 0.85, Color(1.0, 1.0, 1.0, 0.96))

	# 8. Slender Front Sleeve / Arm
	_draw_healer_sleeve(front_shoulder, front_hand, robe_main, active_glow, is_channel or is_casting)

	# Ritual radiant halo behind Healer's head during Resurrection Channel
	if is_channel:
		var h_pulse := 1.0 + sin(_time * 9.0) * 0.08
		draw_arc(head_center + Vector2(0.0, -2.5), 13.5 * h_pulse, 0.0, TAU, 24, Color(ritual_gold.r, ritual_gold.g, ritual_gold.b, 0.78), 1.8, true)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 9. Orbiting Spirit Censer Lantern
	_draw_spirit_censer(active_glow, is_channel or is_casting)


func _draw_healer_sleeve(shoulder: Vector2, hand: Vector2, sleeve_col: Color, glow_col: Color, glowing_cast: bool) -> void:
	var delta_v := hand - shoulder
	var dir := delta_v.normalized() if delta_v.length() > 0.001 else Vector2.DOWN
	var perp := Vector2(-dir.y, dir.x)
	var sleeve := PackedVector2Array([
		shoulder - perp * 2.0,
		shoulder + perp * 2.0,
		hand + perp * 3.2,
		hand - perp * 1.8,
	])
	draw_colored_polygon(sleeve, sleeve_col)
	if glowing_cast:
		draw_circle(hand, 5.4, Color(glow_col.r, glow_col.g, glow_col.b, 0.30))
		draw_circle(hand, 2.8, glow_col)
		draw_circle(hand, 1.3, Color(1.0, 1.0, 1.0, 0.95))
	else:
		draw_circle(hand, 1.9, Color(glow_col.r, glow_col.g, glow_col.b, 0.72))


func _draw_healer_scarf(cyan_col: Color, violet_col: Color, alpha: float) -> void:
	if _cloth_points.size() < 2:
		return
	var local_pts: Array[Vector2] = []
	for p in _cloth_points:
		local_pts.append(to_local(p))

	var count := local_pts.size()
	for i in range(count - 1):
		var t0 := float(i) / float(count - 1)
		var t1 := float(i + 1) / float(count - 1)
		var seg_col := cyan_col.lerp(violet_col, (t0 + t1) * 0.5)
		seg_col.a = alpha * lerpf(0.84, 0.38, t1)
		var width := lerpf(4.8, 1.8, t1)
		draw_line(local_pts[i], local_pts[i + 1], seg_col, width, true)
		draw_line(local_pts[i], local_pts[i + 1], Color(1.0, 1.0, 1.0, seg_col.a * 0.55), width * 0.32, true)


func _draw_spirit_censer(glow_col: Color, intensified: bool) -> void:
	if not _censer_initialized:
		return
	var censer_local := to_local(_censer_world_pos)
	var pulse := 1.0 + sin(_time * 8.5) * 0.14
	var outer_r := (11.5 if intensified else 7.8) * pulse

	# Soft luminous lantern halo
	draw_circle(censer_local, outer_r, Color(glow_col.r, glow_col.g, glow_col.b, 0.22 if intensified else 0.16))
	draw_arc(censer_local, outer_r * 0.78, 0.0, TAU, 16, Color(glow_col.r, glow_col.g, glow_col.b, 0.65), 1.3, true)

	# Delicate diamond lantern cage
	var cage := PackedVector2Array([
		censer_local + Vector2(0.0, -5.8),
		censer_local + Vector2(4.2, 0.0),
		censer_local + Vector2(0.0, 5.8),
		censer_local + Vector2(-4.2, 0.0),
	])
	draw_colored_polygon(cage, Color(0.86, 0.94, 1.0, 0.85))
	var cage_outline := PackedVector2Array(cage)
	cage_outline.append(cage[0])
	draw_polyline(cage_outline, glow_col, 1.4, true)
	draw_circle(censer_local, 2.5, Color(1.0, 1.0, 1.0, 0.96))


# ---------------------------------------------------------------------------
# Analytic 2-Bone IK Helper (for crisp articulated knees & elbows)
# ---------------------------------------------------------------------------

func _solve_two_bone_ik(root_pos: Vector2, target_pos: Vector2, len_a: float, len_b: float, bend_sign: float) -> Vector2:
	var to_target := target_pos - root_pos
	var max_reach := (len_a + len_b) * 0.995
	var min_reach := absf(len_a - len_b) + 0.5
	var dist := clampf(to_target.length(), min_reach, max_reach)
	var dir := to_target.normalized() if to_target.length() > 0.001 else Vector2.DOWN

	var cos_angle := clampf((len_a * len_a + dist * dist - len_b * len_b) / (2.0 * len_a * dist), -1.0, 1.0)
	var angle := acos(cos_angle)
	var base_angle := dir.angle()
	# Rotate by +/- angle so knee bends naturally forward in facing direction
	var joint_angle := base_angle - angle * bend_sign
	return root_pos + Vector2(cos(joint_angle), sin(joint_angle)) * len_a
