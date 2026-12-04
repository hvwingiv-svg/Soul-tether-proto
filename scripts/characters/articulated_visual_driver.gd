class_name ArticulatedVisualDriver
extends CharacterVisualDriver
## Stylized, fluid, tall & slim multi-limb articulated 2D rig for Soul Tether.
## - Zero blocky rectangles: sculpted curved/tapered Gothic Sentinel & Luminous Spirit silhouettes.
## - Exaggerated extreme keyframes with spring-smoothed transitions (anticipation, overshoot,
##   squash/stretch, follow-through, and grounded forward-stride physics — zero moonwalking).
## - Safe ribbon/strip rendering for Verlet cloth so cloak & scarf NEVER trigger polygon
##   triangulation errors even on tight turns, jumps, or 360-degree rolls.
## - 100% drop-in compatible with CharacterVisualDriver & SpineVisualDriver.

enum VisualArchetype {
	HEAVY_KNIGHT,
	AIRY_HEALER,
}

@export var archetype: VisualArchetype = VisualArchetype.HEAVY_KNIGHT
@export var primary_color: Color = Color(0.55, 0.59, 0.68, 1.0)
@export var secondary_color: Color = Color(0.24, 0.27, 0.35, 1.0)
@export var accent_color: Color = Color(0.96, 0.61, 0.26, 1.0)
@export var iframe_glow_color: Color = Color(0.55, 0.94, 1.0, 0.92)

@export_group("Articulation & Secondary Motion")
@export var animate_tether_anchor: bool = true
@export_range(0.5, 1.5, 0.05) var scarf_wave_amplitude: float = 1.0
@export_range(0.80, 0.98, 0.01) var cloth_damping: float = 0.90

var _state: StringName = &"idle"
var _prev_state: StringName = &"idle"
var _speed_ratio: float = 0.0
var _dodge_progress: float = 0.0
var _velocity: Vector2 = Vector2.ZERO

var _time: float = 0.0
var _stride_phase: float = 0.0
var _climb_phase: float = 0.0
var _squash: Vector2 = Vector2.ONE
var _roll_angle: float = 0.0

# Spring-smoothed continuous pose channels (eliminates choppy frame snapping)
var _smooth_hip_y: float = -42.0
var _smooth_hip_x: float = 0.0
var _smooth_lean: float = 0.0
var _smooth_run_blend: float = 0.0
var _smooth_air_blend: float = 0.0
var _smooth_healer_y: float = -32.0
var _smooth_healer_lean: float = 0.0

# Secondary motion recoil & momentum channels
var _footstep_pulse: float = 0.0
var _land_recoil: float = 0.0
var _pauldron_recoil: float = 0.0
var _sword_sway: float = 0.0
var _afterimage_timer: float = 0.0
var _mote_timer: float = 0.0
var _dodge_style: MovementProfile.DodgeStyle = MovementProfile.DodgeStyle.HEAVY_ROLL

# Orbiting spirit censer lantern state (Healer)
var _censer_orbit_angle: float = 0.0
var _censer_world_pos: Vector2 = Vector2.ZERO
var _censer_initialized: bool = false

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

# Sibling combat node references
var _combat_bound: bool = false
var _combat: CombatComponent = null
var _muscle_combat: MuscleCombat = null
var _healer_combat: HealerCombat = null


func _ready() -> void:
	_base_tether_local = Vector2(0.0, -56.0) if archetype == VisualArchetype.HEAVY_KNIGHT else Vector2(0.0, -37.0)
	var anchor := get_node_or_null(tether_anchor_path) as Node2D
	if anchor != null:
		_base_tether_local = anchor.position
	_animated_tether_local = _base_tether_local
	_smooth_hip_y = -42.0
	_smooth_healer_y = -32.0
	_bind_sibling_combat()
	_init_cloth_chain()


func _process(delta: float) -> void:
	if not _combat_bound:
		_bind_sibling_combat()

	var dt := minf(delta, 0.05)
	_time += dt

	if _action_timer > 0.0:
		_action_timer = maxf(0.0, _action_timer - dt)
		if _action_timer <= 0.0:
			_action_pose = &""

	# Spring-relax squash & secondary recoil
	var relax_rate := 10.5 if archetype == VisualArchetype.HEAVY_KNIGHT else 14.5
	_squash = _squash.lerp(Vector2.ONE, minf(1.0, dt * relax_rate))
	_footstep_pulse = maxf(0.0, _footstep_pulse - dt * 5.2)
	_land_recoil = maxf(0.0, _land_recoil - dt * 4.4)
	_pauldron_recoil = lerpf(_pauldron_recoil, 0.0, minf(1.0, dt * 8.5))

	# Smooth blend weights so idle <-> run <-> air never pop choppily
	var want_run := 1.0 if _state == &"run" else 0.0
	var want_air := 1.0 if (_state == &"jump" or _state == &"fall") else 0.0
	_smooth_run_blend = lerpf(_smooth_run_blend, want_run, minf(1.0, dt * 14.0))
	_smooth_air_blend = lerpf(_smooth_air_blend, want_air, minf(1.0, dt * 12.0))

	# Advance stride cycle smoothly proportional to actual ground speed
	if _state == &"run":
		var cycle_speed := 7.6 if archetype == VisualArchetype.HEAVY_KNIGHT else 13.0
		_stride_phase = wrapf(_stride_phase + dt * cycle_speed * clampf(_speed_ratio, 0.45, 1.35), 0.0, TAU)
	elif _smooth_run_blend < 0.05:
		_stride_phase = 0.0

	if _state == &"wall_climb":
		var climb_dir := signf(_velocity.y)
		if absf(_velocity.y) > 8.0:
			_climb_phase += dt * 7.2 * (-climb_dir)
		else:
			_climb_phase += dt * 0.6

	# Trailing greatsword inertia sway
	var target_sway := clampf(-_velocity.x * 0.0014, -0.36, 0.36) + sin(_time * 2.1) * 0.04
	_sword_sway = lerpf(_sword_sway, target_sway, minf(1.0, dt * 8.5))

	# Smooth eased 360-degree tucked roll angle for Heavy Knight
	if _state == &"dodge_active" and _dodge_style == MovementProfile.DodgeStyle.HEAVY_ROLL:
		var eased_roll := _ease_in_out_cubic(_dodge_progress)
		_roll_angle = float(_facing) * eased_roll * TAU
	else:
		_roll_angle = lerpf(_roll_angle, 0.0, minf(1.0, dt * 18.0))

	# Ghost afterimages during Airy Dash (and briefly during Heavy Roll core)
	if _state == &"dodge_active" and _dodge_style == MovementProfile.DodgeStyle.AIRY_DASH:
		_afterimage_timer -= dt
		if _afterimage_timer <= 0.0:
			_afterimage_timer = 0.024
			_spawn_afterimage()
	else:
		_afterimage_timer = 0.0

	# Ambient spirit motes for Healer
	if archetype == VisualArchetype.AIRY_HEALER:
		var is_ritual := _is_channeling_resurrect() or _action_timer > 0.0
		_mote_timer -= dt
		if _mote_timer <= 0.0:
			_mote_timer = 0.05 if is_ritual else 0.24
			_spawn_spirit_mote(is_ritual)

	_update_tether_anchor(dt)
	_update_cloth_chain(dt)
	if archetype == VisualArchetype.AIRY_HEALER:
		_update_healer_censer(dt)
	_update_fx(dt)
	queue_redraw()


func set_motion_state(
	state_name: StringName,
	speed_ratio: float,
	dodge_progress: float,
	velocity: Vector2
) -> void:
	_prev_state = _state
	_state = state_name
	_speed_ratio = speed_ratio
	_dodge_progress = dodge_progress
	_velocity = velocity


func on_jump() -> void:
	if archetype == VisualArchetype.HEAVY_KNIGHT:
		_squash = Vector2(0.78, 1.26)
		_pauldron_recoil = -0.65
		_spawn_dust_burst(6, 1.05, Vector2.ZERO)
	else:
		_squash = Vector2(0.70, 1.36)
		_spawn_dust_burst(4, 0.65, Vector2.ZERO)
		_spawn_spirit_mote(false)


func on_land(impact_speed: float, is_heavy: bool) -> void:
	var intensity := clampf(impact_speed / 620.0, 0.25, 1.0)
	if archetype == VisualArchetype.HEAVY_KNIGHT:
		_squash = Vector2(1.0 + 0.32 * intensity, 1.0 - 0.28 * intensity)
		_land_recoil = 0.72 + 0.35 * intensity
		_pauldron_recoil = 1.0
		_spawn_dust_burst(10 if is_heavy else 5, 1.35 if is_heavy else 0.85, Vector2.ZERO)
		if is_heavy:
			_spawn_shockwave(global_position + Vector2(0.0, -2.0), 58.0 + 28.0 * intensity, accent_color)
	else:
		_squash = Vector2(1.0 + 0.20 * intensity, 1.0 - 0.18 * intensity)
		_spawn_dust_burst(3, 0.5, Vector2.ZERO)


func on_footstep(is_heavy: bool) -> void:
	if is_heavy:
		_footstep_pulse = 1.0
		_pauldron_recoil = 0.55
		_squash = Vector2(1.09, 0.91)
		_spawn_dust_burst(3, 0.75, Vector2(float(_facing) * 8.0, 0.0))
	else:
		_spawn_dust_burst(1, 0.35, Vector2.ZERO)


func on_dodge_start(style: MovementProfile.DodgeStyle, _dir: int) -> void:
	_dodge_style = style
	if style == MovementProfile.DodgeStyle.HEAVY_ROLL:
		_squash = Vector2(1.26, 0.74)
		_pauldron_recoil = 0.85
		_spawn_dust_burst(7, 1.15, Vector2.ZERO)
	else:
		_squash = Vector2(1.48, 0.62)
		_spawn_afterimage()
		_spawn_dust_burst(5, 0.65, Vector2(0.0, -24.0))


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
		play_action_pose(&"attack_heavy", 0.72, true, 2)
		_squash = Vector2(0.84, 1.18)
	else:
		var step := 0
		if attack_name == &"light_2":
			step = 1
		elif attack_name == &"light_3":
			step = 2
		play_action_pose(&"attack_light", 0.40 if step < 2 else 0.50, false, step)
		_squash = Vector2(1.14, 0.88)


func _on_muscle_taunt_triggered(_origin: Vector2, _radius: float) -> void:
	play_action_pose(&"taunt", 0.64, false, 0)
	_squash = Vector2(1.18, 0.86)
	_spawn_shockwave(global_position + Vector2(0.0, -2.0), 82.0, Color(0.98, 0.34, 0.28, 0.9))


func _on_healer_skill_cast(skill_name: StringName) -> void:
	match skill_name:
		&"direct_heal", &"self_heal":
			play_action_pose(&"cast_heal", 0.42)
			_squash = Vector2(0.88, 1.16)
		&"empower":
			play_action_pose(&"cast_buff", 0.56)
			_squash = Vector2(0.84, 1.22)
		&"spirit_shield":
			play_action_pose(&"cast_shield", 0.48)
		&"stasis_push":
			play_action_pose(&"cast_stasis", 0.46)
			_squash = Vector2(1.26, 0.82)
		_:
			play_action_pose(&"cast_heal", 0.42)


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
		var breath := sin(_time * 2.2) * 1.4
		var stride_bob := -absf(cos(_stride_phase)) * 4.5 * _smooth_run_blend
		var recoil_drop := _land_recoil * 9.0 + _footstep_pulse * 3.0
		var x_shift := f * 2.5
		var y_shift := breath + stride_bob + recoil_drop

		if _state == &"dodge_active" and _dodge_style == MovementProfile.DodgeStyle.HEAVY_ROLL:
			var roll_center := Vector2(0.0, -28.0)
			var offset := Vector2(0.0, -10.0).rotated(_roll_angle)
			target_local = roll_center + offset
		else:
			if _is_downed():
				y_shift = 24.0 + sin(_time * 2.6) * 0.8
				x_shift = f * 5.0
			elif _state == &"dodge_startup" or _state == &"dodge_recovery":
				y_shift += 12.0
				x_shift += f * 5.0
			elif _is_guarding():
				y_shift += 6.0
				x_shift -= f * 2.0
			elif _state == &"wall_climb":
				y_shift = sin(_climb_phase * 2.0) * 3.0
				x_shift = f * 4.0
			target_local = _base_tether_local + Vector2(x_shift, y_shift)
	else:
		var hover_bob := sin(_time * 4.2) * 3.8
		if _state == &"run":
			hover_bob = sin(_stride_phase * 2.0) * 2.6 - 2.0
		var tilt_x := clampf(_velocity.x * 0.014, -6.0, 6.0)
		var y_shift := hover_bob

		if _is_channeling_resurrect():
			y_shift = -11.0 + sin(_time * 6.0) * 2.5
			tilt_x = 0.0
		elif _state == &"dodge_active":
			tilt_x = f * 7.0
			y_shift = -1.5
		elif _state == &"web_swing":
			tilt_x = clampf(_velocity.x * 0.020, -8.0, 8.0)
			y_shift = -2.5
		elif _state == &"wall_slide":
			tilt_x = -f * 2.5
			y_shift = 0.0

		target_local = _base_tether_local + Vector2(tilt_x, y_shift)

	_animated_tether_local = _animated_tether_local.lerp(target_local, minf(1.0, dt * 20.0))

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
	var count := 6 if archetype == VisualArchetype.HEAVY_KNIGHT else 6
	var seg_len := 11.5 if archetype == VisualArchetype.HEAVY_KNIGHT else 9.0
	var anchor := _get_cloth_anchor_global()
	for i in range(count):
		var pt := anchor + Vector2(-float(_facing) * float(i) * seg_len * 0.45, float(i) * seg_len * 0.85)
		_cloth_points.append(pt)
		_cloth_prev.append(pt)
	_cloth_initialized = true


func _get_cloth_anchor_global() -> Vector2:
	var f := float(_facing)
	if archetype == VisualArchetype.HEAVY_KNIGHT:
		var shoulder_local := _animated_tether_local + Vector2(-f * 5.5, -10.5)
		return to_global(shoulder_local)
	var neck_local := _animated_tether_local + Vector2(-f * 1.8, -9.0)
	return to_global(neck_local)


func _update_cloth_chain(dt: float) -> void:
	if not _cloth_initialized or _cloth_points.is_empty():
		_init_cloth_chain()
		return

	var anchor := _get_cloth_anchor_global()
	if _cloth_points[0].distance_to(anchor) > 150.0:
		_init_cloth_chain()
		return

	var seg_len := 11.5 if archetype == VisualArchetype.HEAVY_KNIGHT else 9.0
	var gravity_y := 480.0 if archetype == VisualArchetype.HEAVY_KNIGHT else 75.0
	var wind_x := -float(_facing) * (85.0 if archetype == VisualArchetype.HEAVY_KNIGHT else 135.0)
	if _state == &"run" or _state == &"dodge_active":
		wind_x -= _velocity.x * (0.60 if archetype == VisualArchetype.HEAVY_KNIGHT else 0.82)
	if _is_channeling_resurrect():
		gravity_y = -210.0
		wind_x = -float(_facing) * 75.0

	_cloth_points[0] = anchor
	_cloth_prev[0] = anchor

	for i in range(1, _cloth_points.size()):
		var cur: Vector2 = _cloth_points[i]
		var prev: Vector2 = _cloth_prev[i]
		var vel: Vector2 = (cur - prev) * cloth_damping
		_cloth_prev[i] = cur

		var wave := 0.0
		if archetype == VisualArchetype.AIRY_HEALER:
			wave = sin(_time * 8.6 - float(i) * 1.15) * 165.0 * scarf_wave_amplitude
		else:
			wave = sin(_time * 4.4 - float(i) * 0.95) * 44.0

		var accel := Vector2(wind_x, gravity_y + wave)
		if _state == &"fall":
			accel.y -= 520.0 if archetype == VisualArchetype.HEAVY_KNIGHT else 320.0
		_cloth_points[i] = cur + vel + accel * dt * dt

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
	var orbit_speed := 6.2 if _is_channeling_resurrect() else (4.5 if _action_timer > 0.0 else 2.4)
	_censer_orbit_angle += dt * orbit_speed
	var f := float(_facing)

	var target_local := _animated_tether_local + Vector2(
		f * 13.5 + cos(_censer_orbit_angle) * 5.5,
		2.0 + sin(_censer_orbit_angle * 1.4) * 4.0
	)
	if _is_channeling_resurrect():
		target_local = _animated_tether_local + Vector2(
			cos(_censer_orbit_angle) * 18.0,
			-24.0 + sin(_censer_orbit_angle) * 5.0
		)
	elif _action_pose == &"cast_buff":
		target_local = _animated_tether_local + Vector2(f * 5.0 + cos(_censer_orbit_angle) * 8.0, -24.0)
	elif _action_pose == &"cast_heal" or _action_pose == &"cast_shield":
		target_local = _animated_tether_local + Vector2(f * 20.0, -6.0)
	elif _state == &"dodge_active":
		target_local = _animated_tether_local + Vector2(-f * 16.0, 2.0)

	var target_world := to_global(target_local)
	if not _censer_initialized or _censer_world_pos.distance_to(target_world) > 150.0:
		_censer_world_pos = target_world
		_censer_initialized = true
	else:
		_censer_world_pos = _censer_world_pos.lerp(target_world, minf(1.0, dt * 15.0))


# ---------------------------------------------------------------------------
# FX Pools
# ---------------------------------------------------------------------------

func _spawn_dust_burst(count: int, scale_factor: float, local_offset: Vector2) -> void:
	var origin := to_global(local_offset)
	for _i in range(count):
		var spread_x := randf_range(-62.0, 62.0) * scale_factor
		var lift_y := randf_range(-44.0, -10.0) * scale_factor
		_dust_puffs.append({
			"pos": origin + Vector2(randf_range(-8.0, 8.0), -2.0),
			"vel": Vector2(spread_x, lift_y),
			"radius": randf_range(3.0, 6.8) * scale_factor,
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
		"life": 0.0,
		"max_life": 0.24,
	})


func _spawn_spirit_mote(rising_ritual: bool) -> void:
	var origin := _censer_world_pos if _censer_initialized else to_global(_animated_tether_local)
	var spread := Vector2(randf_range(-14.0, 14.0), randf_range(-6.0, 6.0))
	var vel := Vector2(randf_range(-18.0, 18.0), randf_range(-64.0, -26.0) if rising_ritual else randf_range(-30.0, -12.0))
	_spirit_motes.append({
		"pos": origin + spread,
		"vel": vel,
		"radius": randf_range(1.8, 3.6) if rising_ritual else randf_range(1.3, 2.5),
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
		var alpha := (1.0 - t) * 0.80
		var pts := PackedVector2Array()
		for seg in range(25):
			var ang := float(seg) / 24.0 * TAU
			pts.append(local_pos + Vector2(cos(ang) * rx, sin(ang) * ry))
		draw_polyline(pts, Color(base_col.r, base_col.g, base_col.b, alpha), 3.0 * (1.0 - t * 0.55), true)
		draw_polyline(pts, Color(1.0, 0.94, 0.80, alpha * 0.55), 1.3, true)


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
		var alpha := (1.0 - t) * 0.50
		var ghost_col := Color(accent_color.r, accent_color.g, accent_color.b, alpha)
		var rim_col := Color(iframe_glow_color.r, iframe_glow_color.g, iframe_glow_color.b, alpha * 0.85)
		var f := float(int(a["facing"]))

		# Razor-sleek stylized horizontal speed streaks
		draw_line(local_pos + Vector2(-f * 34.0, -40.0), local_pos + Vector2(f * 10.0, -40.0), Color(accent_color.r, accent_color.g, accent_color.b, alpha * 0.72), 2.2, true)
		draw_line(local_pos + Vector2(-f * 26.0, -24.0), local_pos + Vector2(f * 6.0, -24.0), Color(iframe_glow_color.r, iframe_glow_color.g, iframe_glow_color.b, alpha * 0.52), 1.5, true)

		# Sleek tapered ghost silhouette
		var pts := PackedVector2Array([
			local_pos + Vector2(-6.0 * f, -8.0),
			local_pos + Vector2(6.0 * f, -14.0),
			local_pos + Vector2(4.0 * f, -50.0),
			local_pos + Vector2(-7.0 * f, -42.0),
		])
		_draw_safe_polygon(pts, ghost_col)
		draw_circle(local_pos + Vector2(3.5 * f, -54.0), 5.6, ghost_col)
		draw_arc(local_pos + Vector2(3.5 * f, -54.0), 6.0, 0.0, TAU, 14, rim_col, 1.1, true)


# ---------------------------------------------------------------------------
# STYLIZED TALL & SLIM GOTHIC KNIGHT RIG (Muscle — Extreme Keyframes)
# ---------------------------------------------------------------------------

func _draw_heavy_knight() -> void:
	var f := float(_facing)
	var body_alpha := 0.70 if _invulnerable else 1.0

	var iron_light := Color(primary_color.r, primary_color.g, primary_color.b, body_alpha)
	var iron_mid := iron_light.darkened(0.22)
	var iron_dark := Color(secondary_color.r, secondary_color.g, secondary_color.b, body_alpha)
	var iron_rim := Color(0.88, 0.92, 0.98, body_alpha * 0.78)
	var cloak_col := Color(0.34, 0.11, 0.15, body_alpha)
	var cloak_hi := Color(0.54, 0.19, 0.23, body_alpha * 0.90)
	var visor_col := Color(accent_color.r, accent_color.g, accent_color.b, 1.0)

	var downed := _is_downed()
	var guarding := _is_guarding()
	var parrying := _is_parrying()
	var rolling := _state == &"dodge_active" and _dodge_style == MovementProfile.DodgeStyle.HEAVY_ROLL

	# 1. Safe ribbon-strip Verlet trailing tattered cloak (NEVER fails triangulation!)
	_draw_knight_cloak_safe(cloak_col, cloak_hi)

	# 2. Compute exaggerated, spring-smoothed keyframe target pose (~86px towering slim sentinel)
	var breath := sin(_time * 2.3) * 1.4
	# High passing lift when leg swings through, deep heavy drop on stomp contact
	var stride_bob := (-absf(cos(_stride_phase)) * 5.2 + 2.4) * _smooth_run_blend
	var recoil_y := _land_recoil * 11.5 + _footstep_pulse * 3.2
	var target_hip_y := -42.0 + breath * 0.45 + stride_bob + recoil_y
	var target_hip_x := 0.0
	var target_lean := 0.04 * f

	if _state == &"run":
		target_lean = (0.24 + sin(_stride_phase * 2.0) * 0.06) * f
		target_hip_x = f * 2.5
	elif _state == &"jump":
		# Dramatic upward launch arch
		target_hip_y = -45.0
		target_lean = -0.10 * f if _velocity.y < -140.0 else 0.06 * f
	elif _state == &"fall":
		# Aggressive Dark Souls plunge silhouette
		target_hip_y = -39.0
		target_lean = 0.24 * f
	elif _state == &"dodge_startup":
		# Extreme low coiled roll anticipation
		target_hip_y = -24.0
		target_lean = 0.62 * f
		target_hip_x = -f * 4.0
	elif _state == &"dodge_recovery":
		# Heroic grounded knee-catch recovery lunge
		target_hip_y = -29.0
		target_lean = 0.42 * f
		target_hip_x = f * 5.0
	elif _state == &"wall_climb":
		target_hip_x = f * 3.0
		target_hip_y = -42.0 + sin(_climb_phase * 2.0) * 3.5
		target_lean = 0.16 * f
	elif guarding:
		# Planted fortress brace
		target_hip_y = -35.0
		target_lean = 0.20 * f
		target_hip_x = -f * 3.0
	elif downed:
		target_hip_x = f * 3.0
		target_hip_y = -17.0 + sin(_time * 2.6) * 0.8
		target_lean = 0.50 * f

	# Exaggerated combat action extremes (big anticipation -> explosive snap -> overshoot settle)
	var action_t := 0.0
	if _action_timer > 0.0:
		action_t = 1.0 - clampf(_action_timer / _action_duration, 0.0, 1.0)
		if _action_pose == &"attack_light":
			if action_t < 0.24:
				var w := _ease_out_quad(action_t / 0.24)
				target_lean = -0.34 * f * w
				target_hip_x = -f * 5.5 * w
				target_hip_y += 3.5 * w
			elif action_t < 0.56:
				var sw := _ease_out_cubic((action_t - 0.24) / 0.32)
				target_lean = lerpf(-0.34, 0.48, sw) * f
				target_hip_x = f * lerpf(-5.5, 11.5, sw)
				target_hip_y += 5.0 * sw
			else:
				var rec := _ease_in_out_cubic((action_t - 0.56) / 0.44)
				target_lean = lerpf(0.48, 0.04, rec) * f
				target_hip_x = f * lerpf(11.5, 0.0, rec)
		elif _action_pose == &"attack_heavy":
			if action_t < 0.38:
				var w := _ease_out_quad(action_t / 0.38)
				target_lean = -0.46 * f * w
				target_hip_x = -f * 7.0 * w
				target_hip_y -= 4.0 * w
			elif action_t < 0.56:
				var slam := _ease_out_cubic((action_t - 0.38) / 0.18)
				target_lean = lerpf(-0.46, 0.68, slam) * f
				target_hip_x = f * lerpf(-7.0, 14.0, slam)
				target_hip_y += lerpf(-4.0, 12.0, slam)
			else:
				var rec := _ease_in_out_cubic((action_t - 0.56) / 0.44)
				target_lean = lerpf(0.68, 0.04, rec) * f
				target_hip_x = f * lerpf(14.0, 0.0, rec)
				target_hip_y += lerpf(12.0, 0.0, rec)
		elif _action_pose == &"taunt":
			var roar := sin(action_t * PI)
			target_lean = -0.34 * f * roar
			target_hip_y -= 5.0 * roar

	# Smoothly track target pose for buttery 60fps fluidity (faster during snaps)
	var pose_rate := 24.0 if _action_timer > 0.0 else 16.0
	var dt_step := 1.0 - exp(-pose_rate * maxf(0.008, get_process_delta_time()))
	_smooth_hip_y = lerpf(_smooth_hip_y, target_hip_y, dt_step)
	_smooth_hip_x = lerpf(_smooth_hip_x, target_hip_x, dt_step)
	_smooth_lean = lerpf(_smooth_lean, target_lean, dt_step)

	var hip_pos := Vector2(_smooth_hip_x, _smooth_hip_y)
	var torso_lean := _smooth_lean

	# Apply roll transform around tucked center or body squash
	if rolling:
		draw_set_transform(Vector2(0.0, -28.0), _roll_angle, _squash * Vector2(0.86, 0.74))
		hip_pos = Vector2(0.0, 4.0)
		torso_lean = 0.52 * f
	else:
		draw_set_transform(Vector2.ZERO, 0.0, _squash)

	# Luminous i-frame rim aura
	if _invulnerable:
		var aura_center := Vector2(0.0, -4.0) if rolling else hip_pos + Vector2(0.0, -10.0)
		draw_circle(aura_center, 34.0, Color(iframe_glow_color.r, iframe_glow_color.g, iframe_glow_color.b, 0.13))
		draw_arc(aura_center, 36.0, 0.0, TAU, 32, iframe_glow_color, 2.8, true)
		draw_arc(aura_center, 30.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.44), 1.2, true)

	# 3. Long Slender Articulated 2-Bone Legs (FIXED FORWARD WALK CYCLE!)
	var back_foot := _compute_knight_foot_target(false, hip_pos, f, downed, rolling)
	var front_foot := _compute_knight_foot_target(true, hip_pos, f, downed, rolling)
	_draw_knight_leg(hip_pos + Vector2(-f * 2.8, 2.0), back_foot, f, iron_dark, iron_dark.darkened(0.20), iron_mid)
	_draw_knight_leg(hip_pos + Vector2(f * 2.8, 2.0), front_foot, f, iron_mid, iron_dark, iron_rim)

	# 4. Tall, Sculpted Torso Spine, Sleek Shoulders & Aristocratic Sallet Helm
	var torso_up := Vector2(sin(torso_lean), -cos(torso_lean))
	var torso_right := Vector2(cos(torso_lean), sin(torso_lean)) * f
	var chest_pos := hip_pos + torso_up * 18.5
	var shoulder_center := hip_pos + torso_up * 30.0 + Vector2(0.0, _pauldron_recoil * 2.8)
	var back_shoulder := shoulder_center - torso_right * 7.8
	var front_shoulder := shoulder_center + torso_right * 7.8
	var head_pos := shoulder_center + torso_up * 11.5 + torso_right * (2.4 if downed else 1.2)

	# 5. Back Arm + Tall Curved Gothic Tower Shield
	var back_hand := back_shoulder + torso_right * 5.0 - torso_up * 16.5
	if guarding:
		back_hand = chest_pos + torso_right * 15.0 + torso_up * 4.5
	elif _state == &"wall_climb":
		var climb_l := sin(_climb_phase + PI)
		back_hand = shoulder_center + torso_right * 9.5 + torso_up * (8.0 + climb_l * 16.0)
	elif _state == &"jump":
		back_hand = back_shoulder - torso_right * 7.0 + torso_up * 7.0
	elif _state == &"fall":
		back_hand = back_shoulder - torso_right * 9.0 + torso_up * 12.0
	elif _state == &"run":
		# Opposite arm swing matches forward leg drive!
		back_hand = back_shoulder + torso_right * (sin(_stride_phase + PI) * 12.0) - torso_up * (14.5 - maxf(0.0, sin(_stride_phase + PI)) * 5.0)
	elif _action_pose == &"attack_heavy" and _action_timer > 0.0:
		back_hand = shoulder_center + torso_up * 16.0 + torso_right * 3.0
	elif _action_pose == &"taunt" and _action_timer > 0.0:
		var roar := sin(action_t * PI)
		back_hand = back_shoulder - torso_right * (12.0 * roar) + torso_up * (15.0 * roar)
	elif rolling:
		back_hand = chest_pos + torso_right * 5.0 - torso_up * 5.0

	_draw_knight_arm(back_shoulder, back_hand, f, iron_dark, iron_mid)
	_draw_knight_shield(back_hand, torso_lean, f, guarding, parrying, iron_dark, iron_light, iron_rim, visor_col)
	_draw_pauldron(back_shoulder, torso_lean, f, 5.5, iron_dark, iron_mid, body_alpha)

	# 6. Sculpted Hourglass Gothic Cuirass & Flowing Tasset
	_draw_knight_torso(hip_pos, torso_up, torso_right, iron_light, iron_mid, iron_dark, iron_rim, body_alpha)

	# Glowing Soul Tether Core
	var core_pos := chest_pos + torso_right * 2.0
	draw_circle(core_pos, 4.2, Color(iframe_glow_color.r, iframe_glow_color.g, iframe_glow_color.b, 0.25))
	draw_circle(core_pos, 2.0, Color(0.86, 0.98, 1.0, 0.88))

	# 7. Stylized Curved Gothic Sallet/Knight Helm + Flowing Plume
	_draw_knight_helm(head_pos, torso_lean + (0.36 * f if downed else 0.0), f, iron_light, iron_dark, iron_rim, visor_col, cloak_hi, downed)

	# 8. Front Arm + Exaggerated Greatsword Arc + Front Pauldron
	var front_hand := front_shoulder + torso_right * 3.5 - torso_up * 17.5
	var sword_angle := -0.44 * f + _sword_sway
	var sword_grounded := false

	if downed:
		front_hand = chest_pos + torso_right * 10.5 - torso_up * 8.0
		sword_angle = PI * 0.5
		sword_grounded = true
	elif rolling:
		front_hand = chest_pos + torso_right * 3.5 - torso_up * 6.0
		sword_angle = torso_lean + 0.70 * f
	elif _state == &"wall_climb":
		var climb_r := sin(_climb_phase)
		front_hand = shoulder_center + torso_right * 10.5 + torso_up * (8.0 + climb_r * 16.0)
		sword_angle = -2.25 * f
	elif guarding:
		front_hand = front_shoulder - torso_right * 3.0 - torso_up * 12.0
		sword_angle = -1.18 * f
	elif _action_pose == &"attack_light" and _action_timer > 0.0:
		var swing_sign := -1.0 if (_action_step % 2 == 1) else 1.0
		if action_t < 0.24:
			var w := _ease_out_quad(action_t / 0.24)
			front_hand = front_shoulder - torso_right * (12.0 * w) + torso_up * (15.0 * w * swing_sign)
			sword_angle = (-2.35 * swing_sign) * f
		elif action_t < 0.56:
			var sw := _ease_out_cubic((action_t - 0.24) / 0.32)
			front_hand = chest_pos + torso_right * 21.0 + torso_up * (lerpf(18.0, -16.0, sw) * swing_sign)
			sword_angle = lerpf(-2.15, 1.05, sw) * swing_sign * f
		else:
			var rec := _ease_in_out_cubic((action_t - 0.56) / 0.44)
			front_hand = chest_pos + torso_right * lerpf(20.0, 4.5, rec) - torso_up * lerpf(15.0, 14.0, rec)
			sword_angle = lerpf(1.05 * swing_sign, -0.44, rec) * f
	elif _action_pose == &"attack_heavy" and _action_timer > 0.0:
		if action_t < 0.38:
			var w := _ease_out_quad(action_t / 0.38)
			front_hand = shoulder_center - torso_right * (9.0 * w) + torso_up * (22.0 * w)
			sword_angle = (-2.65 * f) * w
		elif action_t < 0.56:
			var slam := _ease_out_cubic((action_t - 0.38) / 0.18)
			front_hand = chest_pos + torso_right * 23.0 + torso_up * lerpf(24.0, -20.0, slam)
			sword_angle = lerpf(-2.55, 1.28, slam) * f
		else:
			var rec := _ease_in_out_cubic((action_t - 0.56) / 0.44)
			front_hand = chest_pos + torso_right * lerpf(22.0, 4.5, rec) - torso_up * lerpf(19.0, 14.0, rec)
			sword_angle = lerpf(1.28, -0.44, rec) * f
	elif _action_pose == &"taunt" and _action_timer > 0.0:
		var roar := sin(action_t * PI)
		front_hand = front_shoulder + torso_right * (11.0 * roar) + torso_up * (20.0 * roar)
		sword_angle = -1.72 * f
	elif _state == &"jump":
		front_hand = front_shoulder + torso_right * 7.0 - torso_up * 12.0
		sword_angle = -0.95 * f
	elif _state == &"fall":
		front_hand = front_shoulder + torso_right * 6.0 + torso_up * 4.0
		sword_angle = -1.60 * f
	elif _state == &"run":
		front_hand = front_shoulder + torso_right * (sin(_stride_phase) * 12.0) - torso_up * (14.5 - maxf(0.0, sin(_stride_phase)) * 5.0)
		sword_angle = (-0.65 + sin(_stride_phase) * 0.24) * f + _sword_sway

	_draw_knight_arm(front_shoulder, front_hand, f, iron_light, iron_dark)
	_draw_greatsword(front_hand, sword_angle, f, sword_grounded, iron_light, iron_dark, iron_rim, visor_col)
	_draw_pauldron(front_shoulder, torso_lean, f, 6.4, iron_light, iron_rim, body_alpha)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _compute_knight_foot_target(is_front: bool, hip_pos: Vector2, f: float, downed: bool, rolling: bool) -> Vector2:
	var side := 1.0 if is_front else -1.0
	if rolling:
		return hip_pos + Vector2(f * (5.5 * side), 15.0)
	if downed:
		return Vector2(f * 15.0, -1.0) if is_front else Vector2(-f * 16.0, -1.5)
	if _state == &"wall_climb":
		var ph := _climb_phase + (0.0 if is_front else PI)
		return hip_pos + Vector2(f * 7.0, 29.0 - sin(ph) * 12.0)
	if _state == &"jump":
		# Exaggerated dynamic aerial silhouette: high front knee tuck, trailing back leg
		if is_front:
			return hip_pos + Vector2(f * 11.0, 24.0)
		return hip_pos + Vector2(-f * 12.0, 39.0)
	if _state == &"fall":
		if is_front:
			return hip_pos + Vector2(f * 10.0, 32.0)
		return hip_pos + Vector2(-f * 12.0, 38.0)

	# Idle grounded stance
	var stance_w := 10.5 if _is_guarding() else 6.8
	var idle_foot := Vector2(hip_pos.x + f * side * stance_w, 0.0)

	if _smooth_run_blend <= 0.01:
		return idle_foot

	# TRUE FORWARD WALK CYCLE (FIXED MOONWALK BUG!):
	# x(ph) = f * sin(ph) * stride_reach
	# dx/dt = f * cos(ph)
	# -> When cos(ph) > 0, foot is swinging FORWARD in facing direction -> LIFTED high in air!
	# -> When cos(ph) <= 0, foot is pushing BACKWARD against floor -> PLANTED flat on ground!
	var ph := _stride_phase + (0.0 if is_front else PI)
	var stride_x := hip_pos.x + f * sin(ph) * 22.0
	var swing_forward := maxf(0.0, cos(ph))
	var lift_y := pow(swing_forward, 0.85) * 16.5
	var run_foot := Vector2(stride_x, -lift_y)

	return idle_foot.lerp(run_foot, _smooth_run_blend)


func _draw_knight_leg(hip_joint: Vector2, foot_pos: Vector2, f: float, armor_col: Color, dark_col: Color, rim_col: Color) -> void:
	var knee := _solve_two_bone_ik(hip_joint, foot_pos, 21.5, 22.0, f)
	# Tapered sculpted thigh cuisse (sleeker near knee, zero boxy rects)
	_draw_tapered_limb(hip_joint, knee, 3.6, 2.5, dark_col, armor_col)
	# Pointed gothic knee poleyn
	var k_dir := (knee - hip_joint).normalized()
	var k_tip := knee + Vector2(f * 3.8, -1.0)
	_draw_safe_polygon(PackedVector2Array([
		knee - k_dir * 3.5 + Vector2(-f * 1.5, 0.0),
		k_tip,
		knee + k_dir * 3.5 + Vector2(-f * 1.5, 0.0),
	]), armor_col)
	draw_line(knee - k_dir * 2.5, k_tip, rim_col, 1.1, true)
	# Tapered sculpted greave / shin
	var ankle := foot_pos + Vector2(0.0, -3.0)
	_draw_tapered_limb(knee, ankle, 3.0, 1.9, dark_col, armor_col)
	# Sleek pointed armored sabaton boot
	var boot := PackedVector2Array([
		foot_pos + Vector2(-3.2 * f, -3.8),
		foot_pos + Vector2(3.5 * f, -3.5),
		foot_pos + Vector2(9.2 * f, -0.5),
		foot_pos + Vector2(7.8 * f, 0.0),
		foot_pos + Vector2(-4.0 * f, 0.0),
	])
	_draw_safe_polygon(boot, dark_col)
	draw_line(foot_pos + Vector2(-2.5 * f, -3.2), foot_pos + Vector2(8.5 * f, -0.8), rim_col, 1.1, true)


func _draw_knight_arm(shoulder: Vector2, hand: Vector2, f: float, armor_col: Color, dark_col: Color) -> void:
	var elbow := _solve_two_bone_ik(shoulder, hand, 14.0, 14.0, -f)
	_draw_tapered_limb(shoulder, elbow, 2.8, 2.1, dark_col, armor_col)
	draw_circle(elbow, 2.4, dark_col)
	_draw_tapered_limb(elbow, hand, 2.3, 1.7, dark_col, armor_col)
	draw_circle(hand, 2.8, armor_col)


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
	# Stylized sculpted hourglass Gothic breastplate (narrow pinched waist, dramatic shoulder flare)
	var cuirass := PackedVector2Array([
		hip_pos - right * 5.6 - up * 2.0,
		hip_pos + right * 5.6 - up * 2.0,
		hip_pos + right * 4.8 + up * 9.0,
		hip_pos + right * 10.2 + up * 26.0,
		hip_pos + right * 7.8 + up * 31.0,
		hip_pos - right * 7.8 + up * 31.0,
		hip_pos - right * 10.2 + up * 26.0,
		hip_pos - right * 4.8 + up * 9.0,
	])
	_draw_safe_polygon(cuirass, iron_light)

	# Shaded back-half curve for crisp 3D volume
	var shade_half := PackedVector2Array([
		hip_pos - right * 5.6 - up * 2.0,
		hip_pos + right * 0.8 - up * 2.0,
		hip_pos + right * 1.4 + up * 31.0,
		hip_pos - right * 7.8 + up * 31.0,
		hip_pos - right * 10.2 + up * 26.0,
		hip_pos - right * 4.8 + up * 9.0,
	])
	_draw_safe_polygon(shade_half, iron_mid)

	# Gleaming Gothic center keel & rib lines
	draw_line(hip_pos + right * 1.2 + up * 2.0, hip_pos + right * 1.8 + up * 29.5, iron_rim, 1.4, true)

	# Angled waist sash & sweeping crimson gothic battle-skirt/tasset
	var belt := PackedVector2Array([
		hip_pos - right * 6.4 - up * 2.5,
		hip_pos + right * 6.4 - up * 2.5,
		hip_pos + right * 5.8 + up * 3.0,
		hip_pos - right * 5.8 + up * 3.0,
	])
	_draw_safe_polygon(belt, iron_dark)
	var tasset := PackedVector2Array([
		hip_pos - right * 5.4 - up * 2.5,
		hip_pos + right * 5.4 - up * 2.5,
		hip_pos + right * 2.6 - up * 16.0,
		hip_pos - right * 4.2 - up * 13.5,
	])
	_draw_safe_polygon(tasset, Color(0.32, 0.11, 0.15, alpha * 0.94))
	draw_circle(hip_pos + right * 1.6, 2.2, Color(accent_color.r, accent_color.g, accent_color.b, alpha * 0.9))


func _draw_pauldron(center: Vector2, lean: float, f: float, radius: float, fill_col: Color, rim_col: Color, alpha: float) -> void:
	# Stylized angled gothic layered shoulder plate (not a round ball!)
	var up := Vector2(sin(lean), -cos(lean))
	var right := Vector2(cos(lean), sin(lean)) * f
	var plate := PackedVector2Array([
		center - right * (radius * 1.15) - up * (radius * 0.4),
		center + right * (radius * 0.95) - up * (radius * 0.7),
		center + right * (radius * 1.35) + up * (radius * 0.45),
		center + up * (radius * 1.05),
		center - right * (radius * 0.95) + up * (radius * 0.65),
	])
	_draw_safe_polygon(plate, fill_col)
	draw_polyline(PackedVector2Array([plate[4], plate[3], plate[2]]), Color(rim_col.r, rim_col.g, rim_col.b, alpha * 0.88), 1.5, true)


func _draw_knight_helm(
	head_pos: Vector2,
	angle: float,
	f: float,
	iron_light: Color,
	iron_dark: Color,
	iron_rim: Color,
	visor_col: Color,
	plume_col: Color,
	downed: bool
) -> void:
	var up := Vector2(sin(angle), -cos(angle))
	var right := Vector2(cos(angle), sin(angle)) * f

	# Dynamic trailing helm plume (gives dramatic silhouette motion on every swing & jump!)
	var plume_wave := sin(_time * 7.0) * 2.2
	var plume := PackedVector2Array([
		head_pos - right * 2.5 + up * 9.5,
		head_pos - right * 11.0 + up * (12.0 + plume_wave * 0.5),
		head_pos - right * 17.5 + up * (4.5 + plume_wave),
		head_pos - right * 8.5 + up * (5.5 + plume_wave * 0.3),
	])
	_draw_safe_polygon(plume, plume_col)

	# Stylized sharp-beaked Gothic frog-mouth / sallet knight helm (non-blocky!)
	var helm := PackedVector2Array([
		head_pos - right * 5.2 - up * 6.5,
		head_pos + right * 4.0 - up * 7.2,
		head_pos + right * 7.8 - up * 0.5,
		head_pos + right * 5.2 + up * 6.2,
		head_pos + right * 0.6 + up * 11.2,
		head_pos - right * 5.6 + up * 5.5,
	])
	_draw_safe_polygon(helm, iron_light)

	# Darkened crest ridge & rear cheek shade
	var crest := PackedVector2Array([
		head_pos - right * 5.6 + up * 5.5,
		head_pos + right * 0.6 + up * 11.2,
		head_pos + right * 5.2 + up * 6.2,
		head_pos + right * 1.2 + up * 4.0,
		head_pos - right * 5.2 + up * 2.0,
	])
	_draw_safe_polygon(crest, iron_dark)
	draw_line(head_pos + right * 0.6 + up * 11.2, head_pos + right * 7.8 - up * 0.5, iron_rim, 1.3, true)

	# Piercing ember visor slit
	var flicker := 0.45 + 0.35 * sin(_time * 7.5) if downed else 1.0
	var v_start := head_pos + right * 1.4 + up * 0.4
	var v_end := head_pos + right * 7.4 - up * 0.4
	draw_line(v_start, v_end, Color(visor_col.r, visor_col.g, visor_col.b, flicker * 0.45), 4.0, true)
	draw_line(v_start, v_end, Color(visor_col.r, visor_col.g, visor_col.b, flicker), 1.9, true)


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
	var s_width := 6.2 if guarding else 4.0
	var s_height := 21.5

	var pts := PackedVector2Array([
		hand_pos - right * s_width + up * s_height,
		hand_pos + right * s_width + up * s_height,
		hand_pos + right * (s_width * 0.9) - up * (s_height * 0.45),
		hand_pos - up * (s_height * 1.18),
		hand_pos - right * (s_width * 0.9) - up * (s_height * 0.45),
	])
	_draw_safe_polygon(pts, iron_dark)
	var rim := Color(1.0, 0.90, 0.36, 0.96) if parrying else (visor_col if guarding else iron_rim)
	var outline := PackedVector2Array(pts)
	outline.append(pts[0])
	draw_polyline(outline, rim, 2.0 if parrying else 1.4, true)
	draw_circle(hand_pos + up * 3.0, 2.2, iron_light)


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

	var pommel := hand_pos - dir * 13.0
	var guard_pt := hand_pos + dir * 5.0
	var tip := hand_pos + dir * 56.0

	draw_line(pommel, guard_pt, iron_dark, 2.6, true)
	draw_circle(pommel, 2.4, visor_col)

	# Curved stylized Gothic crossguard
	draw_polyline(PackedVector2Array([
		guard_pt - perp * 8.0 - dir * 1.8,
		guard_pt,
		guard_pt + perp * 8.0 - dir * 1.8,
	]), iron_dark, 3.6, true)
	draw_line(guard_pt - perp * 6.5, guard_pt + perp * 6.5, iron_rim, 1.2, true)

	# Long razor-sleek Gothic greatsword blade
	var blade := PackedVector2Array([
		guard_pt - perp * 3.2,
		guard_pt + perp * 3.2,
		hand_pos + dir * 45.0 + perp * 2.0,
		tip,
		hand_pos + dir * 45.0 - perp * 2.0,
	])
	_draw_safe_polygon(blade, iron_light)
	draw_line(guard_pt + dir * 2.5, hand_pos + dir * 41.0, iron_dark, 1.4, true)
	draw_line(guard_pt + perp * 2.8, tip, iron_rim, 1.1, true)
	if _action_heavy and _action_timer > 0.0:
		var ember_alpha := clampf(_action_timer / _action_duration, 0.25, 1.0)
		draw_line(guard_pt + perp * 3.0, tip, Color(visor_col.r, visor_col.g, visor_col.b, ember_alpha * 0.92), 2.6, true)


func _draw_knight_cloak_safe(cloak_col: Color, edge_col: Color) -> void:
	## Draws Verlet cloak segment-by-segment as tapered overlapping ribbon strokes + hem wisps.
	## Mathematically guaranteed NEVER to fail triangulation on tight turns, jumps, or rolls!
	if _cloth_points.size() < 2:
		return
	var local_pts: Array[Vector2] = []
	for p in _cloth_points:
		local_pts.append(to_local(p))

	var count := local_pts.size()
	for i in range(count - 1):
		var t0 := float(i) / float(count - 1)
		var t1 := float(i + 1) / float(count - 1)
		var p0 := local_pts[i]
		var p1 := local_pts[i + 1]
		var seg_w := lerpf(9.0, 16.5, (t0 + t1) * 0.5)
		draw_line(p0, p1, cloak_col, seg_w, true)
		draw_circle(p1, seg_w * 0.48, cloak_col)

	# Crisp stylized crimson rim highlight along trailing edge
	draw_polyline(PackedVector2Array(local_pts), edge_col, 1.6, true)

	# Tattered gothic hem spikes at tail tip
	var tail := local_pts[count - 1]
	var prev := local_pts[count - 2]
	var tail_dir := (tail - prev).normalized() if tail.distance_to(prev) > 0.5 else Vector2.DOWN
	var perp := Vector2(-tail_dir.y, tail_dir.x)
	draw_line(tail - perp * 5.0, tail - perp * 6.5 + tail_dir * 8.0, cloak_col, 3.2, true)
	draw_line(tail, tail + tail_dir * 11.0, cloak_col, 3.4, true)
	draw_line(tail + perp * 5.0, tail + perp * 6.5 + tail_dir * 7.0, cloak_col, 2.8, true)


# ---------------------------------------------------------------------------
# STYLIZED TALL & WILLOWY AIRY HEALER RIG (Healer — Extreme Keyframes)
# ---------------------------------------------------------------------------

func _draw_airy_healer() -> void:
	var f := float(_facing)
	var body_alpha := 0.58 if _invulnerable else 1.0
	var is_channel := _is_channeling_resurrect()
	var is_casting := _action_timer > 0.0
	var is_dash := _state == &"dodge_active" and _dodge_style == MovementProfile.DodgeStyle.AIRY_DASH

	var robe_main := Color(primary_color.r, primary_color.g, primary_color.b, body_alpha)
	var robe_shade := Color(secondary_color.r, secondary_color.g, secondary_color.b, body_alpha)
	var spirit_cyan := Color(accent_color.r, accent_color.g, accent_color.b, 0.96)
	var spirit_violet := Color(iframe_glow_color.r, iframe_glow_color.g, iframe_glow_color.b, 0.92)
	var ritual_gold := Color(1.0, 0.90, 0.48, 0.96)
	var active_glow := ritual_gold if (is_channel or _action_pose == &"cast_buff") else (spirit_violet if _action_pose == &"cast_stasis" else spirit_cyan)

	# 1. Flowing multi-segment Verlet luminous scarf ribbon
	_draw_healer_scarf(spirit_cyan, spirit_violet, body_alpha)

	# 2. Spring-smoothed buoyant hover & exaggerated directional glide lean
	var target_y := -32.0 + sin(_time * 4.4) * 3.8
	var target_lean := clampf(_velocity.x / 1150.0, -0.34, 0.34)
	if _state == &"run":
		target_y = -34.0 + sin(_stride_phase * 2.0) * 2.8
		target_lean = 0.32 * f
	elif _state == &"jump":
		target_y = -36.0
		target_lean = 0.14 * f
	elif _state == &"fall":
		target_y = -31.0
		target_lean = -0.08 * f
	elif is_channel:
		target_y = -42.0 + sin(_time * 6.0) * 2.6
		target_lean = 0.0
	elif is_dash:
		target_y = -33.0
		target_lean = 0.54 * f
	elif _state == &"wall_slide":
		target_lean = -0.24 * f
	elif _state == &"web_swing":
		target_lean = clampf(_velocity.x / 780.0, -0.52, 0.52) + 0.18 * f

	var dt_step := 1.0 - exp(-18.0 * maxf(0.008, get_process_delta_time()))
	_smooth_healer_y = lerpf(_smooth_healer_y, target_y, dt_step)
	_smooth_healer_lean = lerpf(_smooth_healer_lean, target_lean, dt_step)

	var scale_vec := _squash
	if is_dash:
		scale_vec = Vector2(1.46, 0.64)

	var pivot := Vector2(0.0, _smooth_healer_y)
	draw_set_transform(pivot, _smooth_healer_lean, scale_vec)

	# 3. I-frame luminous halo & dash light ribbons
	if _invulnerable:
		draw_circle(Vector2.ZERO, 24.0, Color(spirit_violet.r, spirit_violet.g, spirit_violet.b, 0.16))
		draw_arc(Vector2.ZERO, 27.0, 0.0, TAU, 28, spirit_violet, 2.3, true)
		draw_arc(Vector2.ZERO, 21.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.52), 1.1, true)

	if is_dash:
		draw_line(Vector2(-f * 38.0, -7.0), Vector2(f * 16.0, -7.0), Color(spirit_cyan.r, spirit_cyan.g, spirit_cyan.b, 0.84), 2.8, true)
		draw_line(Vector2(-f * 30.0, 6.0), Vector2(f * 12.0, 6.0), Color(spirit_violet.r, spirit_violet.g, spirit_violet.b, 0.65), 1.8, true)

	# 4. Expressive Graceful Sleeves / Arms (exaggerated casting & floating sweeps!)
	var back_shoulder := Vector2(-f * 3.2, -13.5)
	var front_shoulder := Vector2(f * 3.2, -13.5)
	var back_hand := back_shoulder + Vector2(-f * 6.5, 16.0 + sin(_time * 4.4 + 1.0) * 2.2)
	var front_hand := front_shoulder + Vector2(f * 7.2, 14.5 + sin(_time * 4.4) * 2.2)

	if is_channel:
		var lift := 22.0 + sin(_time * 6.5) * 2.6
		back_hand = back_shoulder + Vector2(-f * 12.0, -lift)
		front_hand = front_shoulder + Vector2(f * 12.0, -lift)
	elif is_casting:
		var ct := 1.0 - clampf(_action_timer / _action_duration, 0.0, 1.0)
		var flourish := sin(ct * PI)
		if _action_pose == &"cast_buff":
			back_hand = back_shoulder + Vector2(-f * 10.0, -20.0 * flourish)
			front_hand = front_shoulder + Vector2(f * 10.0, -22.0 * flourish)
		elif _action_pose == &"cast_stasis":
			back_hand = back_shoulder + Vector2(-f * (18.0 * flourish), -5.0)
			front_hand = front_shoulder + Vector2(f * (18.0 * flourish), -5.0)
		elif _action_pose == &"cast_shield":
			back_hand = back_shoulder + Vector2(f * (7.0 * flourish), -12.0 * flourish)
			front_hand = front_shoulder + Vector2(f * (16.0 * flourish), -13.0 * flourish)
		else:
			back_hand = back_shoulder + Vector2(-f * 5.5, -8.0 * flourish)
			front_hand = front_shoulder + Vector2(f * (18.0 * flourish), -11.0 * flourish)
	elif _state == &"web_swing":
		front_hand = front_shoulder + Vector2(f * 4.0, -23.0)
		back_hand = back_shoulder + Vector2(-f * 11.0, 10.0)
	elif _state == &"wall_slide":
		front_hand = front_shoulder + Vector2(f * 9.0, -9.0)
		back_hand = back_shoulder + Vector2(-f * 5.5, 13.0)
	elif is_dash:
		back_hand = back_shoulder + Vector2(-f * 15.0, 6.0)
		front_hand = front_shoulder + Vector2(-f * 13.0, 9.0)
	elif _state == &"jump":
		back_hand = back_shoulder + Vector2(-f * 9.0, 11.0)
		front_hand = front_shoulder + Vector2(f * 9.0, 9.0)
	elif _state == &"fall":
		back_hand = back_shoulder + Vector2(-f * 13.5, -4.0)
		front_hand = front_shoulder + Vector2(f * 13.5, -4.0)
	elif _state == &"run":
		back_hand = back_shoulder + Vector2(-f * 11.0, 9.0 + sin(_stride_phase) * 3.0)
		front_hand = front_shoulder + Vector2(-f * 6.0, 11.0 - sin(_stride_phase) * 3.0)

	_draw_healer_sleeve(back_shoulder, back_hand, robe_shade, active_glow, is_channel or is_casting)

	# 5. Tall Willowy Flowing Spirit Robe + Subtle Floating Legs
	var hem_flutter := sin(_time * 7.6) * 2.6
	var hem_spread := 10.0 if _state == &"fall" else (9.0 if is_channel else 7.2)
	var hem_shift := -f * (6.8 if (_state == &"run" or is_dash) else 0.0)
	draw_line(Vector2(-1.8 + hem_shift * 0.45, 18.0), Vector2(-3.2 + hem_shift * 0.85, 29.0), robe_shade, 2.0, true)
	draw_line(Vector2(1.8 + hem_shift * 0.45, 18.0), Vector2(0.8 + hem_shift * 0.70, 27.5), robe_shade, 2.0, true)

	var robe := PackedVector2Array([
		Vector2(-3.4, -16.0),
		Vector2(3.4, -16.0),
		Vector2(3.8, -3.0),
		Vector2(hem_spread + hem_shift, 24.5 + hem_flutter * 0.4),
		Vector2(2.6 + hem_shift * 0.5, 19.5 - hem_flutter * 0.3),
		Vector2(-2.0 + hem_shift * 0.5, 22.8 + hem_flutter * 0.4),
		Vector2(-hem_spread + hem_shift, 24.5 - hem_flutter * 0.4),
		Vector2(-3.8, -3.0),
	])
	_draw_safe_polygon(robe, robe_main)

	var hem_line := PackedVector2Array([
		Vector2(-hem_spread + hem_shift, 24.5 - hem_flutter * 0.4),
		Vector2(-2.0 + hem_shift * 0.5, 22.8 + hem_flutter * 0.4),
		Vector2(2.6 + hem_shift * 0.5, 19.5 - hem_flutter * 0.3),
		Vector2(hem_spread + hem_shift, 24.5 + hem_flutter * 0.4),
	])
	draw_polyline(hem_line, Color(robe_shade.r, robe_shade.g, robe_shade.b, body_alpha * 0.92), 1.7, true)
	draw_polyline(hem_line, Color(active_glow.r, active_glow.g, active_glow.b, body_alpha * 0.50), 1.0, true)

	# 6. Luminous Chest Soul Core
	var core_pos := Vector2(f * 1.4, -7.0)
	var core_pulse := 1.0 + sin(_time * 6.5) * 0.16
	draw_circle(core_pos, 5.4 * core_pulse, Color(active_glow.r, active_glow.g, active_glow.b, 0.26))
	draw_circle(core_pos, 3.0 * core_pulse, active_glow)
	draw_circle(core_pos, 1.5, Color(1.0, 1.0, 1.0, 0.96))

	# 7. Graceful Pointed Spirit Hood & Sweeping Cowl Tail
	var cowl_breath := sin(_time * 4.4) * 0.6
	var head_center := Vector2(0.0, -23.0 + cowl_breath * 0.4)
	var hood_tail := PackedVector2Array([
		head_center + Vector2(-f * 2.5, -6.0),
		head_center + Vector2(-f * 13.5, -2.5 + sin(_time * 7.2) * 1.6),
		head_center + Vector2(-f * 6.5, 5.0),
		head_center + Vector2(-f * 0.8, 3.5),
	])
	_draw_safe_polygon(hood_tail, robe_shade)
	draw_circle(head_center, 6.5, robe_main)
	draw_arc(head_center, 6.5, -PI * 0.85, PI * 0.15, 16, Color(1.0, 1.0, 1.0, body_alpha * 0.58), 1.2, true)
	draw_circle(head_center + Vector2(f * 2.3, 0.4), 4.0, Color(0.14, 0.20, 0.34, body_alpha * 0.90))
	draw_circle(head_center + Vector2(f * 3.9, -0.4), 1.7, active_glow)
	draw_circle(head_center + Vector2(f * 3.9, -0.4), 0.85, Color(1.0, 1.0, 1.0, 0.96))

	# 8. Front Sleeve / Arm
	_draw_healer_sleeve(front_shoulder, front_hand, robe_main, active_glow, is_channel or is_casting)

	if is_channel:
		var h_pulse := 1.0 + sin(_time * 9.5) * 0.10
		draw_arc(head_center + Vector2(0.0, -2.5), 14.5 * h_pulse, 0.0, TAU, 24, Color(ritual_gold.r, ritual_gold.g, ritual_gold.b, 0.82), 1.9, true)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 9. Orbiting Spirit Censer Lantern
	_draw_spirit_censer(active_glow, is_channel or is_casting)


func _draw_healer_sleeve(shoulder: Vector2, hand: Vector2, sleeve_col: Color, glow_col: Color, glowing_cast: bool) -> void:
	var delta_v := hand - shoulder
	var dir := delta_v.normalized() if delta_v.length() > 0.001 else Vector2.DOWN
	var perp := Vector2(-dir.y, dir.x)
	var sleeve := PackedVector2Array([
		shoulder - perp * 1.8,
		shoulder + perp * 1.8,
		hand + perp * 3.4,
		hand - perp * 1.6,
	])
	_draw_safe_polygon(sleeve, sleeve_col)
	if glowing_cast:
		draw_circle(hand, 5.8, Color(glow_col.r, glow_col.g, glow_col.b, 0.32))
		draw_circle(hand, 2.9, glow_col)
		draw_circle(hand, 1.4, Color(1.0, 1.0, 1.0, 0.96))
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
		seg_col.a = alpha * lerpf(0.86, 0.36, t1)
		var width := lerpf(4.6, 1.6, t1)
		draw_line(local_pts[i], local_pts[i + 1], seg_col, width, true)
		draw_line(local_pts[i], local_pts[i + 1], Color(1.0, 1.0, 1.0, seg_col.a * 0.55), width * 0.30, true)


func _draw_spirit_censer(glow_col: Color, intensified: bool) -> void:
	if not _censer_initialized:
		return
	var censer_local := to_local(_censer_world_pos)
	var pulse := 1.0 + sin(_time * 8.5) * 0.14
	var outer_r := (12.0 if intensified else 7.8) * pulse

	draw_circle(censer_local, outer_r, Color(glow_col.r, glow_col.g, glow_col.b, 0.24 if intensified else 0.16))
	draw_arc(censer_local, outer_r * 0.78, 0.0, TAU, 16, Color(glow_col.r, glow_col.g, glow_col.b, 0.65), 1.3, true)

	var cage := PackedVector2Array([
		censer_local + Vector2(0.0, -5.8),
		censer_local + Vector2(4.0, 0.0),
		censer_local + Vector2(0.0, 5.8),
		censer_local + Vector2(-4.0, 0.0),
	])
	_draw_safe_polygon(cage, Color(0.86, 0.94, 1.0, 0.86))
	var cage_outline := PackedVector2Array(cage)
	cage_outline.append(cage[0])
	draw_polyline(cage_outline, glow_col, 1.4, true)
	draw_circle(censer_local, 2.4, Color(1.0, 1.0, 1.0, 0.96))


# ---------------------------------------------------------------------------
# Helpers (Tapered Limbs, Safe Polygons, Easing, 2-Bone IK)
# ---------------------------------------------------------------------------

func _draw_tapered_limb(a: Vector2, b: Vector2, r_a: float, r_b: float, dark_col: Color, light_col: Color) -> void:
	var diff := b - a
	var length := diff.length()
	if length < 0.5:
		draw_circle(a, r_a, light_col)
		return
	var perp := Vector2(-diff.y, diff.x) / length
	var outer := PackedVector2Array([
		a - perp * r_a,
		a + perp * r_a,
		b + perp * r_b,
		b - perp * r_b,
	])
	_draw_safe_polygon(outer, dark_col)
	var inner := PackedVector2Array([
		a - perp * (r_a * 0.62),
		a + perp * (r_a * 0.75),
		b + perp * (r_b * 0.75),
		b - perp * (r_b * 0.62),
	])
	_draw_safe_polygon(inner, light_col)


func _draw_safe_polygon(pts: PackedVector2Array, col: Color) -> void:
	if pts.size() < 3:
		return
	if Geometry2D.triangulate_polygon(pts).is_empty():
		return
	draw_colored_polygon(pts, col)


func _ease_out_quad(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return 1.0 - (1.0 - x) * (1.0 - x)


func _ease_out_cubic(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0)


func _ease_in_out_cubic(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	if x < 0.5:
		return 4.0 * x * x * x
	return 1.0 - pow(-2.0 * x + 2.0, 3.0) * 0.5


func _solve_two_bone_ik(root_pos: Vector2, target_pos: Vector2, len_a: float, len_b: float, bend_sign: float) -> Vector2:
	var to_target := target_pos - root_pos
	var max_reach := (len_a + len_b) * 0.995
	var min_reach := absf(len_a - len_b) + 0.5
	var dist := clampf(to_target.length(), min_reach, max_reach)
	var dir := to_target.normalized() if to_target.length() > 0.001 else Vector2.DOWN

	var cos_angle := clampf((len_a * len_a + dist * dist - len_b * len_b) / (2.0 * len_a * dist), -1.0, 1.0)
	var angle := acos(cos_angle)
	var base_angle := dir.angle()
	var joint_angle := base_angle - angle * bend_sign
	return root_pos + Vector2(cos(joint_angle), sin(joint_angle)) * len_a
