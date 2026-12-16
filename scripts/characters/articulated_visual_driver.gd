class_name ArticulatedVisualDriver
extends CharacterVisualDriver
## Fluid, anatomically grounded, expressive 2D articulated rig for Soul Tether.
##
## Animation Suite Included:
## - Muscle (Tall Slim Gothic Sentinel):
##   * Zero-skate velocity-locked asymmetric gait (heel-strike -> flat stance -> toe-off -> high knee swing)
##   * Phase-lagged secondary motion (head, helm plume, shoulders, greatsword, Verlet cloak)
##   * Run-Start lunge, Run-Stop heel-brake skid, Turnaround pivot skid
##   * Continuous velocity-mapped Jump -> Weightless Apex -> Plunge Fall arc
##   * Soft landing absorb vs. heroic Deep One-Knee Heavy Landing crouch
##   * Living idle breathing + periodic weight shift & sword heft
##   * 3 distinct Light Combo poses (Horizontal Cleave, Crouching Rising Uppercut, Lunging Overhead Finisher)
##   * 2-Handed Overhead Heavy Smash + multi-frame curved weapon motion-blur smear trails
##   * Shield Fortress Guard, Timed Parry Riposte Bash, Battle-Cry Taunt, Hurt Flinch, Downed & Revival Rise
##   * Tucked eased 360-degree Armored Roll & Hand-over-Hand Wall Climb
## - Healer (Tall Willowy Luminous Spirit-Mender):
##   * Articulated 2-bone IK arms + flowing sleeves & glowing hands
##   * Articulated trailing floating legs beneath 3-layer out-of-phase flowing petal robe
##   * 7-segment luminous Verlet silk scarf + multi-segment pointed cowl tail + orbiting spirit censer
##   * Turnaround swirl, Run-Stop hover brake, continuous Jump/Apex/Fall aerial grace
##   * Razor-stretch Airy Dash with fading phantom streaks, Wall Slide, Pendulum Web Swing
##   * 6 distinct cast animations (Direct Heal, Self-Heal Embrace, Empower Lift, Spirit Ward Seal,
##     0-Damage Stasis Repulse, and Levitating Resurrection Channel) + Hurt Flinch
##
## Safe ribbon/strip cloth rendering guarantees zero Godot polygon triangulation errors.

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

# Locomotion inputs
var _state: StringName = &"idle"
var _prev_state: StringName = &"idle"
var _prev_facing: int = 1
var _speed_ratio: float = 0.0
var _dodge_progress: float = 0.0
var _velocity: Vector2 = Vector2.ZERO
var _prev_vx: float = 0.0

# Continuous animation clocks & smooth pose channels
var _time: float = 0.0
var _idle_time: float = 0.0
var _stride_phase: float = 0.0
var _climb_phase: float = 0.0
var _squash: Vector2 = Vector2.ONE
var _roll_angle: float = 0.0

var _smooth_hip_y: float = -42.0
var _smooth_hip_x: float = 0.0
var _smooth_lean: float = 0.0
var _smooth_head_tilt: float = 0.0
var _smooth_run_blend: float = 0.0
var _smooth_gait_intensity: float = 0.0 # 0.0 = natural walk, 1.0 = full athletic run
var _prev_stride_phase: float = 0.0
var _smooth_air_t: float = 0.0
var _smooth_healer_y: float = -32.0
var _smooth_healer_lean: float = 0.0

# Micro-animation & transition timers (fluid life!)
var _turn_timer: float = 0.0
var _run_start_timer: float = 0.0
var _stop_brake_timer: float = 0.0
var _heavy_land_timer: float = 0.0
var _hurt_timer: float = 0.0
var _hurt_dir: float = -1.0
var _parry_recoil_timer: float = 0.0
var _revive_timer: float = 0.0

# Secondary motion recoil & momentum channels
var _footstep_pulse: float = 0.0
var _land_recoil: float = 0.0
var _pauldron_recoil: float = 0.0
var _sword_sway: float = 0.0
var _afterimage_timer: float = 0.0
var _mote_timer: float = 0.0
var _dodge_style: MovementProfile.DodgeStyle = MovementProfile.DodgeStyle.HEAVY_ROLL

# Multi-frame weapon smear history (world-space blade tip & guard pairs during swings)
var _sword_smear: Array[Dictionary] = []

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
	_prev_facing = _facing
	_bind_sibling_combat()
	_init_cloth_chain()


func set_facing(dir: int) -> void:
	var old_facing := _facing
	super.set_facing(dir)
	if _facing != old_facing:
		# Trigger crisp turnaround pivot skid when reversing direction mid-run
		if absf(_velocity.x) > 75.0 and (_state == &"run" or _state == &"idle"):
			_turn_timer = 0.22
			_pauldron_recoil = 0.65
			_squash = Vector2(1.12, 0.90)
			_spawn_dust_burst(4, 0.85, Vector2(float(old_facing) * 10.0, 0.0))
		_prev_facing = _facing


func _process(delta: float) -> void:
	if not _combat_bound:
		_bind_sibling_combat()

	var dt := minf(delta, 0.05)
	_time += dt

	# Tick action & micro-transition timers
	if _action_timer > 0.0:
		_action_timer = maxf(0.0, _action_timer - dt)
		if _action_timer <= 0.0:
			_action_pose = &""

	_turn_timer = maxf(0.0, _turn_timer - dt)
	_run_start_timer = maxf(0.0, _run_start_timer - dt)
	_stop_brake_timer = maxf(0.0, _stop_brake_timer - dt)
	_heavy_land_timer = maxf(0.0, _heavy_land_timer - dt)
	_hurt_timer = maxf(0.0, _hurt_timer - dt)
	_parry_recoil_timer = maxf(0.0, _parry_recoil_timer - dt)
	_revive_timer = maxf(0.0, _revive_timer - dt)

	if _state == &"idle" and _action_timer <= 0.0 and not _is_downed():
		_idle_time += dt
	else:
		_idle_time = 0.0

	# Spring-relax squash & secondary recoil
	var relax_rate := 10.0 if archetype == VisualArchetype.HEAVY_KNIGHT else 14.0
	_squash = _squash.lerp(Vector2.ONE, minf(1.0, dt * relax_rate))
	_footstep_pulse = maxf(0.0, _footstep_pulse - dt * 5.0)
	_land_recoil = maxf(0.0, _land_recoil - dt * 4.2)
	_pauldron_recoil = lerpf(_pauldron_recoil, 0.0, minf(1.0, dt * 8.0))

	# Smooth blend weights for butter-smooth Idle <-> Walk <-> Run <-> Air transitions
	var on_ground_moving := (_state == &"run" or _state == &"walk")
	var want_move := clampf(absf(_velocity.x) / 75.0, 0.0, 1.0) if on_ground_moving else 0.0
	_smooth_run_blend = lerpf(_smooth_run_blend, want_move, minf(1.0, dt * 14.0))

	# Continuous walk (0.0) -> run (1.0) intensity driven by actual speed_ratio
	var want_gait := clampf((_speed_ratio - 0.38) / 0.44, 0.0, 1.0) if on_ground_moving else 0.0
	_smooth_gait_intensity = lerpf(_smooth_gait_intensity, want_gait, minf(1.0, dt * 10.0))

	var target_air_t := clampf(_velocity.y / 420.0, -1.0, 1.0)
	_smooth_air_t = lerpf(_smooth_air_t, target_air_t, minf(1.0, dt * 14.0))

	# NATURAL VELOCITY-LOCKED WALK & RUN GAIT PHASE:
	# Longer realistic stride wavelengths prevent rapid "cartoon tiny steps":
	# - Walk: ~118px full cycle (~1.8-2.2 steps/sec)
	# - Run:  ~156px full cycle (~3.0-3.5 athletic steps/sec)
	if on_ground_moving or (_smooth_run_blend > 0.08 and absf(_velocity.x) > 12.0):
		var stride_wavelength := lerpf(118.0, 156.0, _smooth_gait_intensity) if archetype == VisualArchetype.HEAVY_KNIGHT else lerpf(92.0, 118.0, _smooth_gait_intensity)
		var phase_step := (absf(_velocity.x) * dt / stride_wavelength) * TAU
		_prev_stride_phase = _stride_phase
		_stride_phase = wrapf(_stride_phase + phase_step, 0.0, TAU)

		# Fire footstep dust & subtle weight-transfer pulse on exact heel-strike (0 and PI)
		if on_ground_moving and _smooth_run_blend > 0.30 and phase_step > 0.001:
			var crossed_front := (_prev_stride_phase > PI and _stride_phase < PI)
			var crossed_back := (_prev_stride_phase < PI and _stride_phase >= PI)
			if crossed_front or crossed_back:
				var is_heavy := archetype == VisualArchetype.HEAVY_KNIGHT and _smooth_gait_intensity > 0.35
				on_footstep(is_heavy)
	elif _smooth_run_blend < 0.04:
		# Gracefully settle stride phase toward neutral stance
		_stride_phase = lerpf(_stride_phase, 0.0, minf(1.0, dt * 6.0))
		_prev_stride_phase = _stride_phase

	# BotW-inspired climbing phase locked to actual vertical climb velocity
	if _state == &"wall_climb":
		var climb_vel_step := (-_velocity.y * dt / 58.0) * TAU
		_climb_phase = wrapf(_climb_phase + climb_vel_step, 0.0, TAU)
	elif _state == &"climb_jump":
		_climb_phase = wrapf(_climb_phase + dt * 10.0, 0.0, TAU)

	# Phase-lagged greatsword weight sway
	var target_sway := clampf(-_velocity.x * 0.0014, -0.36, 0.36) + sin(_time * 2.2 - 0.8) * 0.04
	_sword_sway = lerpf(_sword_sway, target_sway, minf(1.0, dt * 7.5))

	# Smooth eased 360-degree tucked roll angle
	if _state == &"dodge_active" and _dodge_style == MovementProfile.DodgeStyle.HEAVY_ROLL:
		_roll_angle = float(_facing) * _ease_in_out_cubic(_dodge_progress) * TAU
	else:
		_roll_angle = lerpf(_roll_angle, 0.0, minf(1.0, dt * 18.0))

	# Ghost afterimages during Airy Dash (and crisp trail during Heavy Roll peak)
	if _state == &"dodge_active":
		_afterimage_timer -= dt
		var interval := 0.022 if _dodge_style == MovementProfile.DodgeStyle.AIRY_DASH else 0.055
		if _afterimage_timer <= 0.0:
			_afterimage_timer = interval
			_spawn_afterimage()
	else:
		_afterimage_timer = 0.0

	# Ambient spirit motes for Healer
	if archetype == VisualArchetype.AIRY_HEALER:
		var is_ritual := _is_channeling_resurrect() or _action_timer > 0.0
		_mote_timer -= dt
		if _mote_timer <= 0.0:
			_mote_timer = 0.045 if is_ritual else 0.22
			_spawn_spirit_mote(is_ritual)

	# Decay weapon smear history
	for i in range(_sword_smear.size() - 1, -1, -1):
		var s: Dictionary = _sword_smear[i]
		s["life"] = float(s["life"]) + dt
		if float(s["life"]) >= float(s["max_life"]):
			_sword_smear.remove_at(i)

	_update_tether_anchor(dt)
	_update_cloth_chain(dt)
	if archetype == VisualArchetype.AIRY_HEALER:
		_update_healer_censer(dt)
	_update_fx(dt)
	_prev_vx = _velocity.x
	queue_redraw()


func set_motion_state(
	state_name: StringName,
	speed_ratio: float,
	dodge_progress: float,
	velocity: Vector2
) -> void:
	# Detect meaningful locomotion state transitions for micro-animations
	if state_name != _state:
		if _state == &"idle" and state_name == &"run":
			_run_start_timer = 0.18
			_squash = Vector2(1.06, 0.94)
			_spawn_dust_burst(3, 0.60, Vector2(-float(_facing) * 8.0, 0.0))
		elif (_state == &"run" or _state == &"walk") and state_name == &"idle" and absf(_prev_vx) > 120.0:
			_stop_brake_timer = 0.22
			_pauldron_recoil = 0.45
			_spawn_dust_burst(4, 0.65, Vector2(float(_facing) * 10.0, 0.0))
		elif state_name == &"climb_jump":
			_squash = Vector2(0.80, 1.24)
			_spawn_dust_burst(5, 0.85, Vector2(float(_facing) * 10.0, -18.0))
		elif state_name == &"mantle":
			_squash = Vector2(1.10, 0.90)
			_spawn_dust_burst(4, 0.70, Vector2(float(_facing) * 12.0, -48.0))

	_prev_state = _state
	_state = state_name
	_speed_ratio = speed_ratio
	_dodge_progress = dodge_progress
	_velocity = velocity


func on_jump() -> void:
	_heavy_land_timer = 0.0
	if archetype == VisualArchetype.HEAVY_KNIGHT:
		_squash = Vector2(0.76, 1.28)
		_pauldron_recoil = -0.75
		_spawn_dust_burst(6, 1.05, Vector2.ZERO)
	else:
		_squash = Vector2(0.68, 1.38)
		_spawn_dust_burst(4, 0.65, Vector2.ZERO)
		_spawn_spirit_mote(false)


func on_land(impact_speed: float, is_heavy: bool) -> void:
	var intensity := clampf(impact_speed / 600.0, 0.24, 1.0)
	if archetype == VisualArchetype.HEAVY_KNIGHT:
		_squash = Vector2(1.0 + 0.34 * intensity, 1.0 - 0.30 * intensity)
		_land_recoil = 0.75 + 0.40 * intensity
		_pauldron_recoil = 1.1
		_spawn_dust_burst(11 if is_heavy else 5, 1.4 if is_heavy else 0.85, Vector2.ZERO)
		if is_heavy:
			_heavy_land_timer = 0.36
			_spawn_shockwave(global_position + Vector2(0.0, -2.0), 62.0 + 28.0 * intensity, accent_color)
	else:
		_squash = Vector2(1.0 + 0.22 * intensity, 1.0 - 0.18 * intensity)
		_spawn_dust_burst(3, 0.5, Vector2.ZERO)


func on_footstep(is_heavy: bool) -> void:
	if is_heavy:
		_footstep_pulse = 1.0
		_pauldron_recoil = 0.58
		_squash = Vector2(1.08, 0.92)
		_spawn_dust_burst(3, 0.75, Vector2(float(_facing) * 10.0, 0.0))
	else:
		_spawn_dust_burst(1, 0.35, Vector2.ZERO)


func on_dodge_start(style: MovementProfile.DodgeStyle, _dir: int) -> void:
	_dodge_style = style
	_heavy_land_timer = 0.0
	if style == MovementProfile.DodgeStyle.HEAVY_ROLL:
		_squash = Vector2(1.28, 0.72)
		_pauldron_recoil = 0.90
		_spawn_dust_burst(7, 1.15, Vector2.ZERO)
	else:
		_squash = Vector2(1.52, 0.60)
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
# Sibling Combat Integration (Attack, Taunt, Cast, Hurt Flinch, Parry, Revive)
# ---------------------------------------------------------------------------

func _bind_sibling_combat() -> void:
	var parent := get_parent()
	if parent == null:
		return
	_combat_bound = true
	_combat = parent.get_node_or_null("CombatComponent") as CombatComponent
	_muscle_combat = parent.get_node_or_null("MuscleCombat") as MuscleCombat
	_healer_combat = parent.get_node_or_null("HealerCombat") as HealerCombat

	if _combat != null:
		if not _combat.damaged.is_connected(_on_combat_damaged):
			_combat.damaged.connect(_on_combat_damaged)
		if not _combat.parry_succeeded.is_connected(_on_combat_parry_succeeded):
			_combat.parry_succeeded.connect(_on_combat_parry_succeeded)
		if not _combat.revived.is_connected(_on_combat_revived):
			_combat.revived.connect(_on_combat_revived)

	if _muscle_combat != null:
		if not _muscle_combat.attack_started.is_connected(_on_muscle_attack_started):
			_muscle_combat.attack_started.connect(_on_muscle_attack_started)
		if not _muscle_combat.taunt_triggered.is_connected(_on_muscle_taunt_triggered):
			_muscle_combat.taunt_triggered.connect(_on_muscle_taunt_triggered)

	if _healer_combat != null:
		if not _healer_combat.skill_cast.is_connected(_on_healer_skill_cast):
			_healer_combat.skill_cast.connect(_on_healer_skill_cast)


func _on_combat_damaged(_amount: float, source: Node2D) -> void:
	_hurt_timer = 0.24
	if source != null and is_instance_valid(source):
		_hurt_dir = -1.0 if source.global_position.x >= global_position.x else 1.0
	else:
		_hurt_dir = -float(_facing)
	_squash = Vector2(1.20, 0.84)
	_pauldron_recoil = 0.95


func _on_combat_parry_succeeded(_attacker: Node2D) -> void:
	_parry_recoil_timer = 0.28
	_squash = Vector2(0.86, 1.18)
	_spawn_shockwave(global_position + Vector2(float(_facing) * 18.0, -48.0), 68.0, Color(1.0, 0.90, 0.36, 0.95))


func _on_combat_revived(_body: Node2D) -> void:
	_revive_timer = 0.55
	_squash = Vector2(0.82, 1.24)
	_spawn_shockwave(global_position + Vector2(0.0, -4.0), 74.0, Color(0.55, 0.96, 1.0, 0.95))


func _on_muscle_attack_started(attack_name: StringName, is_heavy: bool) -> void:
	_heavy_land_timer = 0.0
	if is_heavy:
		play_action_pose(&"attack_heavy", 0.72, true, 2)
		_squash = Vector2(0.82, 1.20)
	else:
		var step := 0
		if attack_name == &"light_2":
			step = 1
		elif attack_name == &"light_3":
			step = 2
		play_action_pose(&"attack_light", 0.40 if step < 2 else 0.52, false, step)
		_squash = Vector2(1.16, 0.86)


func _on_muscle_taunt_triggered(_origin: Vector2, _radius: float) -> void:
	play_action_pose(&"taunt", 0.66, false, 0)
	_squash = Vector2(1.20, 0.84)
	_spawn_shockwave(global_position + Vector2(0.0, -2.0), 86.0, Color(0.98, 0.34, 0.28, 0.92))


func _on_healer_skill_cast(skill_name: StringName) -> void:
	match skill_name:
		&"self_heal":
			play_action_pose(&"self_heal", 0.48)
			_squash = Vector2(0.86, 1.18)
		&"direct_heal":
			play_action_pose(&"cast_heal", 0.42)
			_squash = Vector2(0.88, 1.16)
		&"empower":
			play_action_pose(&"cast_buff", 0.58)
			_squash = Vector2(0.82, 1.24)
		&"spirit_shield":
			play_action_pose(&"cast_shield", 0.48)
			_squash = Vector2(1.12, 0.92)
		&"stasis_push":
			play_action_pose(&"cast_stasis", 0.46)
			_squash = Vector2(1.28, 0.80)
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


func _is_exhausted() -> bool:
	return _combat != null and _combat.is_exhausted


func _get_stamina_ratio() -> float:
	if _combat == null:
		return 1.0
	return _combat.get_stamina_ratio()


# ---------------------------------------------------------------------------
# Animated TetherAnchor (Soul Tether Chest Synchronization)
# ---------------------------------------------------------------------------

func _update_tether_anchor(dt: float) -> void:
	var target_local := _base_tether_local
	var f := float(_facing)

	if archetype == VisualArchetype.HEAVY_KNIGHT:
		var breath := sin(_time * 2.2) * 1.4
		var gait_bob := _compute_gait_hip_bob() * _smooth_run_blend
		var recoil_drop := _land_recoil * 9.5 + _footstep_pulse * 1.8
		var x_shift := _smooth_hip_x + f * 2.5
		var y_shift := breath + gait_bob + recoil_drop

		if _state == &"dodge_active" and _dodge_style == MovementProfile.DodgeStyle.HEAVY_ROLL:
			var roll_center := Vector2(0.0, -28.0)
			target_local = roll_center + Vector2(0.0, -10.0).rotated(_roll_angle)
		else:
			if _is_downed():
				y_shift = 24.0 + sin(_time * 2.6) * 0.8
				x_shift = f * 5.0
			elif _heavy_land_timer > 0.0:
				y_shift += 18.0 * (_heavy_land_timer / 0.36)
			elif _state == &"dodge_startup" or _state == &"dodge_recovery":
				y_shift += 13.0
				x_shift += f * 5.0
			elif _is_guarding():
				y_shift += 6.5
				x_shift -= f * 2.0
			elif _state == &"wall_climb" or _state == &"climb_idle" or _state == &"climb_jump":
				y_shift = -cos(_climb_phase * 2.0) * 2.8 if _state == &"wall_climb" else breath * 0.8
				x_shift = f * 4.5
			elif _state == &"mantle":
				y_shift = lerpf(8.0, 0.0, _dodge_progress)
				x_shift = f * lerpf(6.0, 2.0, _dodge_progress)
			target_local = _base_tether_local + Vector2(x_shift, y_shift)
	else:
		var hover_bob := sin(_time * 4.2) * 3.8
		if _state == &"run" or _state == &"walk":
			hover_bob = sin(_stride_phase * 2.0) * 2.2 - 1.5
		var tilt_x := clampf(_velocity.x * 0.015, -6.0, 6.0)
		var y_shift := hover_bob

		if _is_channeling_resurrect():
			y_shift = -12.0 + sin(_time * 6.0) * 2.5
			tilt_x = 0.0
		elif _state == &"dodge_active":
			tilt_x = f * 7.5
			y_shift = -1.5
		elif _state == &"web_swing":
			tilt_x = clampf(_velocity.x * 0.022, -9.0, 9.0)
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
	var count := 6 if archetype == VisualArchetype.HEAVY_KNIGHT else 7
	var seg_len := 11.5 if archetype == VisualArchetype.HEAVY_KNIGHT else 8.2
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

	var seg_len := 11.5 if archetype == VisualArchetype.HEAVY_KNIGHT else 8.2
	var gravity_y := 480.0 if archetype == VisualArchetype.HEAVY_KNIGHT else 70.0
	var wind_x := -float(_facing) * (88.0 if archetype == VisualArchetype.HEAVY_KNIGHT else 140.0)
	if _state == &"run" or _state == &"dodge_active":
		wind_x -= _velocity.x * (0.62 if archetype == VisualArchetype.HEAVY_KNIGHT else 0.85)
	if _turn_timer > 0.0:
		# Dramatic cape/scarf whip across body during turnaround skid!
		wind_x += float(_facing) * 420.0
	if _is_channeling_resurrect():
		gravity_y = -220.0
		wind_x = -float(_facing) * 80.0

	_cloth_points[0] = anchor
	_cloth_prev[0] = anchor

	for i in range(1, _cloth_points.size()):
		var cur: Vector2 = _cloth_points[i]
		var prev: Vector2 = _cloth_prev[i]
		var vel: Vector2 = (cur - prev) * cloth_damping
		_cloth_prev[i] = cur

		var wave := 0.0
		if archetype == VisualArchetype.AIRY_HEALER:
			wave = sin(_time * 8.8 - float(i) * 1.12) * 170.0 * scarf_wave_amplitude
		else:
			wave = sin(_time * 4.6 - float(i) * 0.92) * 48.0

		var accel := Vector2(wind_x, gravity_y + wave)
		if _state == &"fall":
			accel.y -= 560.0 if archetype == VisualArchetype.HEAVY_KNIGHT else 340.0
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
	var orbit_speed := 6.5 if _is_channeling_resurrect() else (4.6 if _action_timer > 0.0 else 2.4)
	_censer_orbit_angle += dt * orbit_speed
	var f := float(_facing)

	# Living idle figure-8 gentle censer flourish when standing calmly
	var idle_fig8 := Vector2.ZERO
	if _idle_time > 1.2:
		idle_fig8 = Vector2(sin(_censer_orbit_angle) * 7.0, sin(_censer_orbit_angle * 2.0) * 4.5)

	var target_local := _animated_tether_local + Vector2(
		f * 14.0 + cos(_censer_orbit_angle) * 5.0,
		2.0 + sin(_censer_orbit_angle * 1.4) * 4.0
	) + idle_fig8

	if _is_channeling_resurrect():
		target_local = _animated_tether_local + Vector2(cos(_censer_orbit_angle) * 19.0, -25.0 + sin(_censer_orbit_angle) * 5.0)
	elif _action_pose == &"cast_buff":
		target_local = _animated_tether_local + Vector2(f * 5.0 + cos(_censer_orbit_angle) * 8.0, -26.0)
	elif _action_pose == &"self_heal":
		target_local = _animated_tether_local + Vector2(cos(_censer_orbit_angle * 2.0) * 10.0, -4.0)
	elif _action_pose == &"cast_heal" or _action_pose == &"cast_shield":
		target_local = _animated_tether_local + Vector2(f * 21.0, -7.0)
	elif _state == &"dodge_active":
		target_local = _animated_tether_local + Vector2(-f * 17.0, 2.0)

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
		var spread_x := randf_range(-64.0, 64.0) * scale_factor
		var lift_y := randf_range(-46.0, -10.0) * scale_factor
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
		"is_knight": archetype == VisualArchetype.HEAVY_KNIGHT,
		"life": 0.0,
		"max_life": 0.24,
	})


func _spawn_spirit_mote(rising_ritual: bool) -> void:
	var origin := _censer_world_pos if _censer_initialized else to_global(_animated_tether_local)
	var spread := Vector2(randf_range(-14.0, 14.0), randf_range(-6.0, 6.0))
	var vel := Vector2(randf_range(-18.0, 18.0), randf_range(-66.0, -26.0) if rising_ritual else randf_range(-30.0, -12.0))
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
	_draw_ground_shadow()
	_draw_shockwaves()
	_draw_afterimages()
	_draw_dust_puffs()
	_draw_spirit_motes()
	_draw_sword_smear_ribbon()

	if archetype == VisualArchetype.HEAVY_KNIGHT:
		_draw_heavy_knight()
	else:
		_draw_airy_healer()


func _draw_ground_shadow() -> void:
	# Subtle grounding contact shadow directly beneath feet
	var rx := 15.0 if archetype == VisualArchetype.HEAVY_KNIGHT else 11.0
	var alpha := 0.36 if (_state != &"jump" and _state != &"fall") else 0.14
	var pts := PackedVector2Array()
	for i in range(16):
		var ang := float(i) / 16.0 * TAU
		pts.append(Vector2(cos(ang) * rx, sin(ang) * 3.0))
	_draw_safe_polygon(pts, Color(0.02, 0.02, 0.06, alpha))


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
		var alpha := (1.0 - t) * 0.46
		var f := float(int(a["facing"]))

		if bool(a.get("is_knight", false)):
			# Dark-steel tucked roll streak ghost
			draw_arc(local_pos + Vector2(0.0, -28.0), 22.0, 0.0, TAU, 18, Color(iframe_glow_color.r, iframe_glow_color.g, iframe_glow_color.b, alpha * 0.65), 2.5, true)
			draw_line(local_pos + Vector2(-f * 26.0, -28.0), local_pos + Vector2(f * 6.0, -28.0), Color(accent_color.r, accent_color.g, accent_color.b, alpha * 0.45), 3.0, true)
			continue

		var ghost_col := Color(accent_color.r, accent_color.g, accent_color.b, alpha)
		var rim_col := Color(iframe_glow_color.r, iframe_glow_color.g, iframe_glow_color.b, alpha * 0.85)
		draw_line(local_pos + Vector2(-f * 36.0, -40.0), local_pos + Vector2(f * 10.0, -40.0), Color(accent_color.r, accent_color.g, accent_color.b, alpha * 0.72), 2.2, true)
		draw_line(local_pos + Vector2(-f * 28.0, -24.0), local_pos + Vector2(f * 6.0, -24.0), Color(iframe_glow_color.r, iframe_glow_color.g, iframe_glow_color.b, alpha * 0.52), 1.5, true)

		var pts := PackedVector2Array([
			local_pos + Vector2(-6.0 * f, -8.0),
			local_pos + Vector2(6.0 * f, -14.0),
			local_pos + Vector2(4.0 * f, -50.0),
			local_pos + Vector2(-7.0 * f, -42.0),
		])
		_draw_safe_polygon(pts, ghost_col)
		draw_circle(local_pos + Vector2(3.5 * f, -54.0), 5.6, ghost_col)
		draw_arc(local_pos + Vector2(3.5 * f, -54.0), 6.0, 0.0, TAU, 14, rim_col, 1.1, true)


func _draw_sword_smear_ribbon() -> void:
	## Renders a crisp curved motion-blur crescent behind Muscle's greatsword during swings!
	if _sword_smear.size() < 2:
		return
	for i in range(_sword_smear.size() - 1):
		var a: Dictionary = _sword_smear[i]
		var b: Dictionary = _sword_smear[i + 1]
		var life_t := clampf(float(a["life"]) / float(a["max_life"]), 0.0, 1.0)
		var alpha := (1.0 - life_t) * (0.62 if bool(a["heavy"]) else 0.44)
		var col := Color(accent_color.r, accent_color.g, accent_color.b, alpha) if bool(a["heavy"]) else Color(0.86, 0.93, 1.0, alpha)

		var a_base := to_local(Vector2(a["base"]))
		var a_tip := to_local(Vector2(a["tip"]))
		var b_base := to_local(Vector2(b["base"]))
		var b_tip := to_local(Vector2(b["tip"]))
		_draw_safe_polygon(PackedVector2Array([a_base, a_tip, b_tip, b_base]), col)
		draw_line(a_tip, b_tip, Color(1.0, 0.98, 0.92, alpha * 1.35), 2.4, true)


# ---------------------------------------------------------------------------
# ANATOMICAL GOTHIC KNIGHT RIG (Muscle — Zero-Skate Gait + Rich Animations)
# ---------------------------------------------------------------------------

func _compute_gait_hip_bob() -> float:
	# Smoothly transitions between:
	# - Walk (g = 0): gentle inverted-pendulum rise at mid-stance (-sin)
	# - Run  (g = 1): athletic springy double-bounce (dip on weight absorb, lift on push-off)
	var u := fmod(_stride_phase / TAU, 1.0)
	var walk_bob := -sin(u * TAU * 2.0) * 1.9
	var run_bob := -cos(u * TAU * 2.0 - 0.50) * 3.6 + 1.0
	return lerpf(walk_bob, run_bob, _smooth_gait_intensity)


func _draw_heavy_knight() -> void:
	var f := float(_facing)
	var body_alpha := 0.70 if _invulnerable else 1.0
	var hurt_flash := clampf(_hurt_timer / 0.18, 0.0, 1.0)

	var iron_light := Color(primary_color.r, primary_color.g, primary_color.b, body_alpha).lerp(Color(1.0, 0.92, 0.88, body_alpha), hurt_flash * 0.78)
	var iron_mid := iron_light.darkened(0.22)
	var iron_dark := Color(secondary_color.r, secondary_color.g, secondary_color.b, body_alpha).lerp(Color(0.95, 0.55, 0.50, body_alpha), hurt_flash * 0.45)
	var iron_rim := Color(0.88, 0.92, 0.98, body_alpha * 0.80)
	var cloak_col := Color(0.34, 0.11, 0.15, body_alpha)
	var cloak_hi := Color(0.56, 0.20, 0.24, body_alpha * 0.92)
	var visor_col := Color(accent_color.r, accent_color.g, accent_color.b, 1.0)

	var downed := _is_downed()
	var guarding := _is_guarding()
	var parrying := _is_parrying()
	var exhausted := _is_exhausted()
	var rolling := _state == &"dodge_active" and _dodge_style == MovementProfile.DodgeStyle.HEAVY_ROLL
	var heavy_landing := _heavy_land_timer > 0.0 and _state == &"idle" and not downed
	var climbing_any := (_state == &"wall_climb" or _state == &"climb_idle" or _state == &"climb_jump" or _state == &"mantle")

	# 1. Safe Verlet trailing tattered cloak (zero triangulation errors)
	_draw_knight_cloak_safe(cloak_col, cloak_hi)

	# 2. Compute continuous, richly animated hip & torso pose targets
	var breath := sin(_time * (6.2 if exhausted else 2.3)) * (2.2 if exhausted else 1.4)
	var idle_shift := sin(_idle_time * 0.85) * 2.2 if (_idle_time > 0.4 and not exhausted) else 0.0
	var gait_bob := _compute_gait_hip_bob() * _smooth_run_blend
	var recoil_y := _land_recoil * 10.0 + _footstep_pulse * 1.4

	# Lower hip slightly during athletic run so knees stay bent & never hyper-extend
	var base_hip_y := lerpf(-42.0, lerpf(-41.0, -38.2, _smooth_gait_intensity), _smooth_run_blend)
	var target_hip_y := base_hip_y + breath * 0.45 + gait_bob + recoil_y
	var target_hip_x := idle_shift
	var target_lean := (0.22 * f if exhausted else 0.03 * f) + sin(_idle_time * 0.85) * 0.025
	var target_head_tilt := (0.18 * f if exhausted else sin(_time * 2.3 - 0.65) * 0.04)

	if exhausted and _state == &"idle" and not downed:
		target_hip_y = -37.5 + breath * 0.7

	if _state == &"walk" or _state == &"run":
		var walk_lean := (0.06 + sin(_stride_phase * 2.0) * 0.025) * f
		var run_lean := (0.22 + sin(_stride_phase * 2.0 - 0.35) * 0.055) * f
		target_lean = lerpf(walk_lean, run_lean, _smooth_gait_intensity)
		target_hip_x = f * lerpf(1.2, 3.2, _smooth_gait_intensity)
		target_head_tilt = lerpf(-0.02, -0.10, _smooth_gait_intensity) * f
		if _run_start_timer > 0.0 and _state == &"run":
			var burst := _run_start_timer / 0.18
			target_lean += 0.18 * f * burst
			target_hip_y += 4.2 * burst
	elif _state == &"jump" or _state == &"fall":
		# Continuous velocity-mapped aerial arc (Takeoff -> Weightless Apex -> Plunge!)
		target_hip_y = lerpf(-45.5, -37.5, (_smooth_air_t + 1.0) * 0.5)
		target_lean = lerpf(-0.14, 0.28, (_smooth_air_t + 1.0) * 0.5) * f
		target_head_tilt = lerpf(-0.16, 0.20, (_smooth_air_t + 1.0) * 0.5) * f
	elif _state == &"dodge_startup":
		target_hip_y = -22.0
		target_lean = 0.68 * f
		target_hip_x = -f * 5.0
	elif _state == &"dodge_recovery":
		target_hip_y = -28.0
		target_lean = 0.44 * f
		target_hip_x = f * 6.0
	elif _state == &"climb_idle":
		# BotW resting wall-cling pose (with subtle low-stamina strain tremor < 28%)
		var strain := 1.0 if _get_stamina_ratio() < 0.28 else 0.0
		var tremor := sin(_time * 28.0) * 1.1 * strain
		target_hip_x = f * 3.5 + tremor
		target_hip_y = -40.5 + breath * 0.85
		target_lean = (0.12 + 0.06 * strain) * f
		target_head_tilt = -0.14 * f # Looking up the cliff face
	elif _state == &"wall_climb":
		# BotW rhythmic pull-and-reach heave along the wall
		var strain := 1.0 if _get_stamina_ratio() < 0.28 else 0.0
		var tremor := sin(_time * 26.0) * 1.0 * strain
		var heave := -cos(_climb_phase * 2.0) * 3.2
		var reach_shift := sin(_climb_phase) * 1.8
		target_hip_x = f * 4.0 + reach_shift * f + tremor
		target_hip_y = -40.5 + heave
		target_lean = (0.15 + sin(_climb_phase * 2.0) * 0.05) * f
		target_head_tilt = -0.18 * f
	elif _state == &"climb_jump":
		# Explosive BotW upward wall-lunge stretch!
		var cj := _dodge_progress
		if cj < 0.22:
			var coil := cj / 0.22
			target_hip_y = lerpf(-40.0, -33.0, coil)
			target_hip_x = f * 2.0
			target_lean = 0.26 * f
		else:
			var stretch := _ease_out_cubic((cj - 0.22) / 0.78)
			target_hip_y = lerpf(-33.0, -47.0, sin(stretch * PI))
			target_hip_x = f * 4.5
			target_lean = lerpf(0.04, 0.14, stretch) * f
			target_head_tilt = -0.26 * f
	elif _state == &"mantle":
		# 3-Phase BotW Ledge Vault Up-and-Over:
		# Phase 1 (0.0-0.30): Hook lip & brace knees
		# Phase 2 (0.30-0.72): Tricep press-up heave & knee swing over edge
		# Phase 3 (0.72-1.00): Rise cleanly to standing on top!
		var mt := _dodge_progress
		if mt < 0.30:
			var p1 := _ease_out_quad(mt / 0.30)
			target_hip_y = lerpf(-40.0, -32.0, p1)
			target_hip_x = f * lerpf(4.0, 6.0, p1)
			target_lean = lerpf(0.18, 0.34, p1) * f
			target_head_tilt = -0.10 * f
		elif mt < 0.72:
			var p2 := _ease_in_out_cubic((mt - 0.30) / 0.42)
			target_hip_y = lerpf(-32.0, -35.0, p2)
			target_hip_x = f * lerpf(6.0, 3.0, p2)
			target_lean = lerpf(0.34, 0.50, sin(p2 * PI)) * f
			target_head_tilt = 0.14 * f
		else:
			var p3 := _ease_out_cubic((mt - 0.72) / 0.28)
			target_hip_y = lerpf(-35.0, -42.0, p3)
			target_hip_x = f * lerpf(3.0, 0.0, p3)
			target_lean = lerpf(0.36, 0.03, p3) * f
			target_head_tilt = lerpf(0.12, 0.0, p3) * f
	elif guarding:
		target_hip_y = -34.0
		target_lean = 0.22 * f
		target_hip_x = -f * 3.5
		if _parry_recoil_timer > 0.0:
			var p := sin((_parry_recoil_timer / 0.28) * PI)
			target_lean -= 0.24 * f * p
			target_hip_x += f * 6.0 * p
	elif downed:
		target_hip_x = f * 3.0
		target_hip_y = -17.0 + sin(_time * 2.6) * 0.8
		target_lean = 0.52 * f
		target_head_tilt = 0.42 * f
	elif heavy_landing:
		# Dramatic Dark Souls one-knee impact crouch!
		var hl := _ease_out_quad(_heavy_land_timer / 0.36)
		target_hip_y = lerpf(-42.0, -22.0, hl)
		target_lean = lerpf(0.03, 0.48, hl) * f
		target_head_tilt = 0.28 * f * hl

	# Micro-transitions: Run-Stop heel-brake & Turnaround pivot skid
	if _stop_brake_timer > 0.0 and _state == &"idle":
		var br := _stop_brake_timer / 0.24
		target_lean -= 0.22 * f * br
		target_hip_y += 5.5 * br
		target_hip_x -= f * 4.5 * br
	if _turn_timer > 0.0:
		var tn := _turn_timer / 0.22
		target_lean -= 0.26 * f * tn
		target_hip_y += 4.5 * tn
		target_head_tilt -= 0.24 * f * tn

	# Hurt flinch recoil overlay
	if _hurt_timer > 0.0:
		var hf := sin((_hurt_timer / 0.24) * PI)
		target_lean += _hurt_dir * 0.42 * hf
		target_hip_x += _hurt_dir * 7.5 * hf
		target_hip_y += 4.5 * hf
		target_head_tilt += _hurt_dir * 0.30 * hf

	# Revival stand-up swell
	if _revive_timer > 0.0:
		var rv := _revive_timer / 0.55
		target_hip_y = lerpf(target_hip_y, -24.0, rv * rv)
		target_lean = lerpf(target_lean, -0.18 * f, sin(rv * PI))

	# Combat action extreme keyframes (3 distinct light combo hits + 2-handed Heavy Smash + Taunt!)
	var action_t := 0.0
	var two_handed_heavy := false
	if _action_timer > 0.0:
		action_t = 1.0 - clampf(_action_timer / _action_duration, 0.0, 1.0)
		if _action_pose == &"attack_light":
			if _action_step == 0:
				# Hit 1: Deep coiled horizontal cleave
				if action_t < 0.24:
					var w := _ease_out_quad(action_t / 0.24)
					target_lean = -0.36 * f * w
					target_hip_x = -f * 6.5 * w
					target_hip_y += 4.0 * w
				elif action_t < 0.56:
					var sw := _ease_out_cubic((action_t - 0.24) / 0.32)
					target_lean = lerpf(-0.36, 0.50, sw) * f
					target_hip_x = f * lerpf(-6.5, 13.0, sw)
					target_hip_y += 6.0 * sw
				else:
					var rec := _ease_in_out_cubic((action_t - 0.56) / 0.44)
					target_lean = lerpf(0.50, 0.04, rec) * f
					target_hip_x = f * lerpf(13.0, 0.0, rec)
			elif _action_step == 1:
				# Hit 2: Deep low crouch -> explosive rising uppercut cleave!
				if action_t < 0.26:
					var w := _ease_out_quad(action_t / 0.26)
					target_lean = 0.44 * f * w
					target_hip_y += 12.5 * w
					target_hip_x = -f * 4.0 * w
				elif action_t < 0.58:
					var sw := _ease_out_cubic((action_t - 0.26) / 0.32)
					target_lean = lerpf(0.44, -0.28, sw) * f
					target_hip_y += lerpf(12.5, -5.5, sw)
					target_hip_x = f * lerpf(-4.0, 12.5, sw)
				else:
					var rec := _ease_in_out_cubic((action_t - 0.58) / 0.42)
					target_lean = lerpf(-0.28, 0.04, rec) * f
					target_hip_y += lerpf(-5.5, 0.0, rec)
					target_hip_x = f * lerpf(12.5, 0.0, rec)
			else:
				# Hit 3: Lunging overhead finisher cleave!
				if action_t < 0.28:
					var w := _ease_out_quad(action_t / 0.28)
					target_lean = -0.44 * f * w
					target_hip_y -= 5.0 * w
					target_hip_x = -f * 5.0 * w
				elif action_t < 0.56:
					var sw := _ease_out_cubic((action_t - 0.28) / 0.28)
					target_lean = lerpf(-0.44, 0.62, sw) * f
					target_hip_y += lerpf(-5.0, 11.5, sw)
					target_hip_x = f * lerpf(-5.0, 16.5, sw)
				else:
					var rec := _ease_in_out_cubic((action_t - 0.56) / 0.44)
					target_lean = lerpf(0.62, 0.04, rec) * f
					target_hip_y += lerpf(11.5, 0.0, rec)
					target_hip_x = f * lerpf(16.5, 0.0, rec)
		elif _action_pose == &"attack_heavy":
			two_handed_heavy = true
			if action_t < 0.38:
				# Dramatic 2-handed overhead Dark Souls charge!
				var w := _ease_out_quad(action_t / 0.38)
				target_lean = -0.52 * f * w
				target_hip_x = -f * 8.0 * w
				target_hip_y -= 6.0 * w
				target_head_tilt = -0.25 * f * w
			elif action_t < 0.56:
				# Earth-shattering full-body slam!
				var slam := _ease_out_cubic((action_t - 0.38) / 0.18)
				target_lean = lerpf(-0.52, 0.74, slam) * f
				target_hip_x = f * lerpf(-8.0, 16.5, slam)
				target_hip_y += lerpf(-6.0, 15.0, slam)
				target_head_tilt = 0.28 * f * slam
			else:
				var rec := _ease_in_out_cubic((action_t - 0.56) / 0.44)
				target_lean = lerpf(0.74, 0.04, rec) * f
				target_hip_x = f * lerpf(16.5, 0.0, rec)
				target_hip_y += lerpf(15.0, 0.0, rec)
		elif _action_pose == &"taunt":
			var roar := sin(action_t * PI)
			target_lean = -0.36 * f * roar
			target_hip_y -= 6.0 * roar
			target_head_tilt = -0.28 * f * roar

	# Smooth pose tracking (snappy on combat/hurt, buttery on locomotion)
	var pose_rate := 26.0 if (_action_timer > 0.0 or _hurt_timer > 0.0) else 17.0
	var dt_step := 1.0 - exp(-pose_rate * maxf(0.008, get_process_delta_time()))
	_smooth_hip_y = lerpf(_smooth_hip_y, target_hip_y, dt_step)
	_smooth_hip_x = lerpf(_smooth_hip_x, target_hip_x, dt_step)
	_smooth_lean = lerpf(_smooth_lean, target_lean, dt_step)
	_smooth_head_tilt = lerpf(_smooth_head_tilt, target_head_tilt, dt_step * 0.8)

	var hip_pos := Vector2(_smooth_hip_x, _smooth_hip_y)
	var torso_lean := _smooth_lean

	if rolling:
		draw_set_transform(Vector2(0.0, -28.0), _roll_angle, _squash * Vector2(0.86, 0.74))
		hip_pos = Vector2(0.0, 4.0)
		torso_lean = 0.54 * f
	else:
		draw_set_transform(Vector2.ZERO, 0.0, _squash)

	if _invulnerable:
		var aura_center := Vector2(0.0, -4.0) if rolling else hip_pos + Vector2(0.0, -10.0)
		draw_circle(aura_center, 34.0, Color(iframe_glow_color.r, iframe_glow_color.g, iframe_glow_color.b, 0.13))
		draw_arc(aura_center, 36.0, 0.0, TAU, 32, iframe_glow_color, 2.8, true)
		draw_arc(aura_center, 30.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.44), 1.2, true)

	# 3. Anatomically Grounded Articulated 2-Bone Legs with Ankle Pitch!
	var back_foot_data := _compute_knight_foot_data(false, hip_pos, f, downed, rolling, heavy_landing)
	var front_foot_data := _compute_knight_foot_data(true, hip_pos, f, downed, rolling, heavy_landing)
	_draw_knight_leg(hip_pos + Vector2(-f * 2.8, 2.0), back_foot_data["pos"], float(back_foot_data["pitch"]), f, iron_dark, iron_dark.darkened(0.20), iron_mid)
	_draw_knight_leg(hip_pos + Vector2(f * 2.8, 2.0), front_foot_data["pos"], float(front_foot_data["pitch"]), f, iron_mid, iron_dark, iron_rim)

	# 4. Tall Sculpted Torso Spine, Shoulders & Head Anchors
	var torso_up := Vector2(sin(torso_lean), -cos(torso_lean))
	var torso_right := Vector2(cos(torso_lean), sin(torso_lean)) * f
	var chest_pos := hip_pos + torso_up * 18.5
	var shoulder_center := hip_pos + torso_up * 30.0 + Vector2(0.0, _pauldron_recoil * 3.0)
	var back_shoulder := shoulder_center - torso_right * 7.8
	var front_shoulder := shoulder_center + torso_right * 7.8
	var head_pos := shoulder_center + torso_up * 11.5 + torso_right * (2.6 if downed else 1.2)

	# 5. Compute Front Arm + Greatsword first so 2-Handed Heavy Smash lets Back Hand grip hilt!
	var front_hand := front_shoulder + torso_right * 3.5 - torso_up * 17.5
	var sword_angle := -0.44 * f + _sword_sway
	var sword_grounded := false
	var record_smear := false

	# Subtle idle sword heft every ~5 seconds
	if _idle_time > 1.5:
		var heft := maxf(0.0, sin(_idle_time * 1.35) - 0.72) / 0.28
		front_hand += torso_up * (heft * 5.0)
		sword_angle -= 0.14 * f * heft

	if downed:
		front_hand = chest_pos + torso_right * 10.5 - torso_up * 8.0
		sword_angle = PI * 0.5
		sword_grounded = true
	elif heavy_landing:
		var hl := _heavy_land_timer / 0.36
		front_hand = chest_pos + torso_right * (11.0 * hl + 3.5 * (1.0 - hl)) - torso_up * (10.0 * hl + 17.5 * (1.0 - hl))
		sword_angle = lerpf(-0.44 * f, 1.32 * f, hl)
	elif rolling:
		front_hand = chest_pos + torso_right * 3.5 - torso_up * 6.0
		sword_angle = torso_lean + 0.70 * f
	elif _state == &"climb_idle":
		# Balanced 4-point BotW wall cling (front hand grips slightly higher hold)
		front_hand = shoulder_center + torso_right * 11.5 + torso_up * 15.5
		sword_angle = -2.35 * f
	elif _state == &"wall_climb":
		# Contralateral BotW reach-and-pull (curved arc reaching out to grab, then pulling down)
		var reach_y := sin(_climb_phase)
		var reach_out := maxf(0.0, cos(_climb_phase)) * 3.5
		front_hand = shoulder_center + torso_right * (11.0 + reach_out) + torso_up * (9.0 + reach_y * 15.0)
		sword_angle = -2.35 * f
	elif _state == &"climb_jump":
		# Explosive upward reach for higher holds!
		var cj := _dodge_progress
		var lift := lerpf(6.0, 25.0, sin(clampf(cj, 0.0, 1.0) * PI))
		front_hand = shoulder_center + torso_right * 10.0 + torso_up * lift
		sword_angle = -2.35 * f
	elif _state == &"mantle":
		# 3-Phase BotW Mantle arms:
		# Phase 1 (0.0-0.30): Hook ledge lip high ahead
		# Phase 2 (0.30-0.72): Tricep press-up pushing straight down against ledge top!
		# Phase 3 (0.72-1.00): Release ledge and return to ready carry
		var mt := _dodge_progress
		if mt < 0.30:
			var p1 := _ease_out_quad(mt / 0.30)
			front_hand = shoulder_center + torso_right * lerpf(11.0, 15.0, p1) + torso_up * lerpf(14.0, 11.0, p1)
		elif mt < 0.72:
			var p2 := _ease_in_out_cubic((mt - 0.30) / 0.42)
			front_hand = shoulder_center + torso_right * lerpf(15.0, 7.0, p2) + torso_up * lerpf(11.0, -18.0, p2)
		else:
			var p3 := _ease_out_cubic((mt - 0.72) / 0.28)
			front_hand = (shoulder_center + torso_right * 7.0 - torso_up * 18.0).lerp(front_shoulder + torso_right * 3.5 - torso_up * 17.5, p3)
		sword_angle = -2.35 * f
	elif guarding:
		front_hand = front_shoulder - torso_right * 3.5 - torso_up * 12.0
		sword_angle = -1.22 * f
	elif _action_pose == &"attack_light" and _action_timer > 0.0:
		if _action_step == 0:
			if action_t < 0.24:
				var w := _ease_out_quad(action_t / 0.24)
				front_hand = front_shoulder - torso_right * (13.0 * w) + torso_up * (15.0 * w)
				sword_angle = (-2.42 * f)
			elif action_t < 0.56:
				var sw := _ease_out_cubic((action_t - 0.24) / 0.32)
				front_hand = chest_pos + torso_right * 22.0 + torso_up * lerpf(18.0, -16.0, sw)
				sword_angle = lerpf(-2.25, 1.08, sw) * f
				record_smear = true
			else:
				var rec := _ease_in_out_cubic((action_t - 0.56) / 0.44)
				front_hand = chest_pos + torso_right * lerpf(21.0, 4.5, rec) - torso_up * lerpf(16.0, 14.0, rec)
				sword_angle = lerpf(1.08, -0.44, rec) * f
		elif _action_step == 1:
			# Rising crouched uppercut!
			if action_t < 0.26:
				var w := _ease_out_quad(action_t / 0.26)
				front_hand = chest_pos - torso_right * (10.0 * w) - torso_up * (16.0 * w)
				sword_angle = 1.65 * f
			elif action_t < 0.58:
				var sw := _ease_out_cubic((action_t - 0.26) / 0.32)
				front_hand = chest_pos + torso_right * 20.0 + torso_up * lerpf(-18.0, 24.0, sw)
				sword_angle = lerpf(1.55, -2.05, sw) * f
				record_smear = true
			else:
				var rec := _ease_in_out_cubic((action_t - 0.58) / 0.42)
				front_hand = chest_pos + torso_right * lerpf(19.0, 4.5, rec) + torso_up * lerpf(22.0, -14.0, rec)
				sword_angle = lerpf(-2.05, -0.44, rec) * f
		else:
			# Finisher leaping overhead cleave!
			if action_t < 0.28:
				var w := _ease_out_quad(action_t / 0.28)
				front_hand = shoulder_center - torso_right * (8.0 * w) + torso_up * (22.0 * w)
				sword_angle = -2.60 * f
			elif action_t < 0.56:
				var sw := _ease_out_cubic((action_t - 0.28) / 0.28)
				front_hand = chest_pos + torso_right * 24.0 + torso_up * lerpf(24.0, -21.0, sw)
				sword_angle = lerpf(-2.50, 1.24, sw) * f
				record_smear = true
			else:
				var rec := _ease_in_out_cubic((action_t - 0.56) / 0.44)
				front_hand = chest_pos + torso_right * lerpf(23.0, 4.5, rec) - torso_up * lerpf(20.0, 14.0, rec)
				sword_angle = lerpf(1.24, -0.44, rec) * f
	elif _action_pose == &"attack_heavy" and _action_timer > 0.0:
		if action_t < 0.38:
			var w := _ease_out_quad(action_t / 0.38)
			front_hand = shoulder_center - torso_right * (10.0 * w) + torso_up * (25.0 * w)
			sword_angle = (-2.75 * f) * w
		elif action_t < 0.56:
			var slam := _ease_out_cubic((action_t - 0.38) / 0.18)
			front_hand = chest_pos + torso_right * 24.0 + torso_up * lerpf(26.0, -22.0, slam)
			sword_angle = lerpf(-2.65, 1.34, slam) * f
			record_smear = true
		else:
			var rec := _ease_in_out_cubic((action_t - 0.56) / 0.44)
			front_hand = chest_pos + torso_right * lerpf(23.0, 4.5, rec) - torso_up * lerpf(21.0, 14.0, rec)
			sword_angle = lerpf(1.34, -0.44, rec) * f
	elif _action_pose == &"taunt" and _action_timer > 0.0:
		var roar := sin(action_t * PI)
		front_hand = front_shoulder + torso_right * (12.0 * roar) + torso_up * (22.0 * roar)
		sword_angle = -1.72 * f
	elif _state == &"jump" or _state == &"fall":
		var air_u := (_smooth_air_t + 1.0) * 0.5
		front_hand = front_shoulder + torso_right * lerpf(8.0, 6.0, air_u) + torso_up * lerpf(-13.0, 6.0, air_u)
		sword_angle = lerpf(-0.90, -1.68, air_u) * f
	elif _smooth_run_blend > 0.05:
		var swing_f := sin(_stride_phase - 0.35) # Opposite leg swing + slight natural lag
		var arm_amp := lerpf(6.5, 13.5, _smooth_gait_intensity)
		var arm_lift := lerpf(2.2, 5.5, _smooth_gait_intensity)
		var run_hand := front_shoulder + torso_right * (swing_f * arm_amp) - torso_up * (15.5 - maxf(0.0, swing_f) * arm_lift)
		front_hand = front_hand.lerp(run_hand, _smooth_run_blend)
		var base_sw := lerpf(-0.48, -0.68, _smooth_gait_intensity)
		var sw_amp := lerpf(0.12, 0.28, _smooth_gait_intensity)
		sword_angle = lerpf(sword_angle, (base_sw + swing_f * sw_amp) * f + _sword_sway, _smooth_run_blend)

	# 6. Back Arm + Tall Curved Gothic Tower Shield (or 2nd hand on Greatsword during Heavy Smash!)
	var back_hand := back_shoulder + torso_right * 5.0 - torso_up * 16.5
	if two_handed_heavy:
		# Both hands grip the Greatsword pommel for true Dark Souls 2-handed overhead cleave!
		var sw_dir := Vector2(cos(sword_angle) * f, sin(sword_angle))
		back_hand = front_hand - sw_dir * 7.5
	elif guarding:
		var parry_push := 5.5 * sin((_parry_recoil_timer / 0.28) * PI) if _parry_recoil_timer > 0.0 else 0.0
		back_hand = chest_pos + torso_right * (15.5 + parry_push) + torso_up * 4.5
	elif _state == &"climb_idle":
		back_hand = shoulder_center + torso_right * 10.0 + torso_up * 6.5
	elif _state == &"wall_climb":
		var reach_yl := sin(_climb_phase + PI)
		var reach_outl := maxf(0.0, cos(_climb_phase + PI)) * 3.5
		back_hand = shoulder_center + torso_right * (10.0 + reach_outl) + torso_up * (9.0 + reach_yl * 15.0)
	elif _state == &"climb_jump":
		var cj := _dodge_progress
		var lift := lerpf(5.0, 23.0, sin(clampf(cj, 0.0, 1.0) * PI))
		back_hand = shoulder_center + torso_right * 9.0 + torso_up * lift
	elif _state == &"mantle":
		var mt := _dodge_progress
		if mt < 0.30:
			var p1 := _ease_out_quad(mt / 0.30)
			back_hand = shoulder_center + torso_right * lerpf(10.0, 14.0, p1) + torso_up * lerpf(12.0, 10.5, p1)
		elif mt < 0.72:
			var p2 := _ease_in_out_cubic((mt - 0.30) / 0.42)
			back_hand = shoulder_center + torso_right * lerpf(14.0, 6.0, p2) + torso_up * lerpf(10.5, -17.5, p2)
		else:
			var p3 := _ease_out_cubic((mt - 0.72) / 0.28)
			back_hand = (shoulder_center + torso_right * 6.0 - torso_up * 17.5).lerp(back_shoulder + torso_right * 5.0 - torso_up * 16.5, p3)
	elif _state == &"jump" or _state == &"fall":
		var air_u := (_smooth_air_t + 1.0) * 0.5
		back_hand = back_shoulder - torso_right * lerpf(7.0, 10.0, air_u) + torso_up * lerpf(6.0, 14.0, air_u)
	elif _action_pose == &"taunt" and _action_timer > 0.0:
		var roar := sin(action_t * PI)
		back_hand = back_shoulder - torso_right * (13.0 * roar) + torso_up * (16.0 * roar)
	elif rolling:
		back_hand = chest_pos + torso_right * 5.0 - torso_up * 5.0
	elif _smooth_run_blend > 0.05:
		var swing_b := sin(_stride_phase + PI - 0.35)
		var arm_amp := lerpf(6.5, 13.5, _smooth_gait_intensity)
		var arm_lift := lerpf(2.2, 5.5, _smooth_gait_intensity)
		var run_bhand := back_shoulder + torso_right * (swing_b * arm_amp) - torso_up * (15.5 - maxf(0.0, swing_b) * arm_lift)
		back_hand = back_hand.lerp(run_bhand, _smooth_run_blend)

	_draw_knight_arm(back_shoulder, back_hand, f, iron_dark, iron_mid)
	if climbing_any:
		# BotW-style stowed greatsword & shield cleanly slung on back while both hands climb/mantle!
		var stowed_hilt := shoulder_center - torso_right * 7.0 + torso_up * 10.0
		_draw_greatsword(stowed_hilt, 1.92 * f, f, false, false, iron_mid, iron_dark, iron_rim, visor_col)
	elif not two_handed_heavy:
		_draw_knight_shield(back_hand, torso_lean, f, guarding, parrying, iron_dark, iron_light, iron_rim, visor_col)
	_draw_pauldron(back_shoulder, torso_lean, f, 5.5, iron_dark, iron_mid, body_alpha)

	# 7. Sculpted Hourglass Gothic Cuirass & Flowing Tasset
	_draw_knight_torso(hip_pos, torso_up, torso_right, iron_light, iron_mid, iron_dark, iron_rim, body_alpha)

	var core_pos := chest_pos + torso_right * 2.0
	draw_circle(core_pos, 4.2, Color(iframe_glow_color.r, iframe_glow_color.g, iframe_glow_color.b, 0.25))
	draw_circle(core_pos, 2.0, Color(0.86, 0.98, 1.0, 0.88))

	# 8. Stylized Curved Gothic Sallet Helm + Phase-Lagged Plume
	_draw_knight_helm(head_pos, torso_lean + _smooth_head_tilt, f, iron_light, iron_dark, iron_rim, visor_col, cloak_hi, downed)

	# 9. Front Arm + Long Greatsword (records motion-blur smear during swings!) + Front Pauldron
	_draw_knight_arm(front_shoulder, front_hand, f, iron_light, iron_dark)
	if not climbing_any:
		_draw_greatsword(front_hand, sword_angle, f, sword_grounded, record_smear, iron_light, iron_dark, iron_rim, visor_col)
	_draw_pauldron(front_shoulder, torso_lean, f, 6.4, iron_light, iron_rim, body_alpha)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _compute_knight_foot_data(is_front: bool, hip_pos: Vector2, f: float, downed: bool, rolling: bool, heavy_landing: bool) -> Dictionary:
	var side := 1.0 if is_front else -1.0
	if rolling:
		return {"pos": hip_pos + Vector2(f * (5.5 * side), 15.0), "pitch": 0.25 * f}
	if downed:
		return {
			"pos": Vector2(f * 15.0, -1.0) if is_front else Vector2(-f * 16.0, -1.5),
			"pitch": 0.0 if is_front else 0.45 * f,
		}
	if heavy_landing:
		# Deep one-knee Dark Souls landing stance!
		return {
			"pos": Vector2(hip_pos.x + f * 15.0, 0.0) if is_front else Vector2(hip_pos.x - f * 14.0, -1.5),
			"pitch": 0.0 if is_front else 0.48 * f,
		}
	if _state == &"climb_idle":
		# Balanced 4-point wall brace (front boot slightly higher than back boot)
		var y_off := 26.0 if is_front else 34.0
		return {"pos": hip_pos + Vector2(f * 8.5, y_off), "pitch": -0.35 * f}
	if _state == &"wall_climb":
		# Contralateral BotW footwork: front leg moves OPPOSITE front arm (in phase with back arm!)
		var ph := _climb_phase + (PI if is_front else 0.0)
		var foot_pull := sin(ph)
		var foot_out := maxf(0.0, cos(ph)) * 3.0
		return {"pos": hip_pos + Vector2(f * (8.0 + foot_out), 29.0 - foot_pull * 11.5), "pitch": -0.32 * f}
	if _state == &"climb_jump":
		# Explosive push-off then tucked knees during upward wall lunge
		var cj := _dodge_progress
		if cj < 0.22:
			return {"pos": hip_pos + Vector2(f * 7.0, 32.0), "pitch": -0.35 * f}
		var tuck := sin(clampf((cj - 0.22) / 0.78, 0.0, 1.0) * PI)
		var y_base := 28.0 if is_front else 35.0
		return {"pos": hip_pos + Vector2(f * lerpf(8.0, 2.0, tuck), y_base - tuck * 8.0), "pitch": lerpf(-0.25, 0.22, tuck) * f}
	if _state == &"mantle":
		# 3-Phase BotW Ledge Vault legs:
		# Phase 1 (0.0-0.30): Both knees tucked tight against wall face
		# Phase 2 (0.30-0.72): Front boot swings up & plants on ledge top while back leg trails/pushes
		# Phase 3 (0.72-1.00): Back boot swings up onto ledge, both feet settle flat on top!
		var mt := _dodge_progress
		if mt < 0.30:
			var p1 := _ease_out_quad(mt / 0.30)
			var y_t := lerpf(32.0, 22.0 if is_front else 28.0, p1)
			return {"pos": hip_pos + Vector2(f * 8.0, y_t), "pitch": -0.30 * f}
		elif mt < 0.72:
			var p2 := _ease_in_out_cubic((mt - 0.30) / 0.42)
			if is_front:
				# Front foot swings up and plants forward on the ledge
				var fx := hip_pos.x + f * lerpf(8.0, 14.0, p2)
				var fy := lerpf(hip_pos.y + 22.0, 0.0, p2)
				return {"pos": Vector2(fx, fy), "pitch": lerpf(-0.25, 0.0, p2) * f}
			else:
				# Back leg pushes off wall then trails behind
				var bx := hip_pos.x + f * lerpf(8.0, -10.0, p2)
				var by := lerpf(hip_pos.y + 28.0, 4.0, p2)
				return {"pos": Vector2(bx, by), "pitch": lerpf(-0.20, 0.32, p2) * f}
		else:
			var p3 := _ease_out_cubic((mt - 0.72) / 0.28)
			var target_x := hip_pos.x + f * side * 7.2
			if is_front:
				return {"pos": Vector2(lerpf(hip_pos.x + f * 14.0, target_x, p3), 0.0), "pitch": 0.0}
			return {"pos": Vector2(lerpf(hip_pos.x - f * 10.0, target_x, p3), lerpf(4.0, 0.0, p3)), "pitch": lerpf(0.28, 0.0, p3) * f}
	if _state == &"jump" or _state == &"fall":
		# Continuous aerial leg pose across Takeoff -> Apex -> Plunge!
		var air_u := (_smooth_air_t + 1.0) * 0.5
		if is_front:
			var p := hip_pos + Vector2(f * lerpf(13.0, 9.0, air_u), lerpf(22.0, 31.0, air_u))
			return {"pos": p, "pitch": lerpf(0.32, -0.18, air_u) * f}
		var pb := hip_pos + Vector2(-f * lerpf(13.0, 10.0, air_u), lerpf(40.0, 36.0, air_u))
		return {"pos": pb, "pitch": lerpf(0.42, 0.12, air_u) * f}

	# Grounded idle / guard / combat stance (with heel-brake & turnaround plant!)
	var stance_w := 11.5 if (_is_guarding() or _action_timer > 0.0) else 7.2
	var idle_pos := Vector2(hip_pos.x + f * side * stance_w, 0.0)
	var idle_pitch := 0.0
	if _stop_brake_timer > 0.0 and is_front:
		idle_pos.x += f * 8.0 * (_stop_brake_timer / 0.22)
		idle_pitch = -0.24 * f * (_stop_brake_timer / 0.22)

	if _smooth_run_blend <= 0.01:
		return {"pos": idle_pos, "pitch": idle_pitch}

	# NATURAL BLENDED WALK <-> RUN GAIT (ZERO FOOT-SKATING, NO HYPER-EXTENSION):
	# - Walk (g = 0): longer double-support stance (0.62), 33px sweep, gentle 8.5px lift
	# - Run  (g = 1): crisp athletic stance (0.48), 50px covering sweep, 16.5px knee drive
	var g := _smooth_gait_intensity
	var stance_frac := lerpf(0.62, 0.48, g)
	var front_reach := lerpf(16.5, 24.5, g)
	var back_push := lerpf(-16.5, -25.5, g)
	var swing_lift := lerpf(8.5, 16.5, g)

	var u := fmod((_stride_phase + (0.0 if is_front else PI)) / TAU, 1.0)
	var foot_x: float
	var foot_y: float = 0.0
	var pitch: float = 0.0

	if u <= stance_frac:
		var s := u / stance_frac
		foot_x = hip_pos.x + f * lerpf(front_reach, back_push, s)
		foot_y = 0.0
		if s < 0.16:
			# Crisp heel-strike rolling flat onto sole
			pitch = lerpf(lerpf(-0.20, -0.28, g), 0.0, s / 0.16) * f
		elif s > 0.76:
			# Heel lifting into strong toe-off push
			pitch = lerpf(0.0, lerpf(0.26, 0.40, g), (s - 0.76) / 0.24) * f
	else:
		var w := (u - stance_frac) / (1.0 - stance_frac)
		foot_x = hip_pos.x + f * lerpf(back_push, front_reach, _ease_in_out_cubic(w))
		foot_y = -pow(sin(w * PI), 0.85) * swing_lift
		pitch = lerpf(lerpf(0.24, 0.36, g), lerpf(-0.20, -0.28, g), w) * f

	return {
		"pos": idle_pos.lerp(Vector2(foot_x, foot_y), _smooth_run_blend),
		"pitch": lerpf(idle_pitch, pitch, _smooth_run_blend),
	}


func _draw_knight_leg(
	hip_joint: Vector2,
	foot_pos: Vector2,
	ankle_pitch: float,
	f: float,
	armor_col: Color,
	dark_col: Color,
	rim_col: Color
) -> void:
	# Generous 23.5 + 23.5 = 47.0px IK reach ensures natural knee bend at full stride!
	var knee := _solve_two_bone_ik(hip_joint, foot_pos, 23.5, 23.5, f)
	_draw_tapered_limb(hip_joint, knee, 3.6, 2.5, dark_col, armor_col)

	var k_dir := (knee - hip_joint).normalized()
	var k_tip := knee + Vector2(f * 3.8, -1.0)
	_draw_safe_polygon(PackedVector2Array([
		knee - k_dir * 3.5 + Vector2(-f * 1.5, 0.0),
		k_tip,
		knee + k_dir * 3.5 + Vector2(-f * 1.5, 0.0),
	]), armor_col)
	draw_line(knee - k_dir * 2.5, k_tip, rim_col, 1.1, true)

	var ankle := foot_pos + Vector2(0.0, -3.2)
	_draw_tapered_limb(knee, ankle, 3.0, 1.9, dark_col, armor_col)

	# Articulated pointed gothic sabaton rotating smoothly with ankle pitch (heel-strike / toe-off!)
	var b_pts: Array[Vector2] = [
		Vector2(-3.2 * f, -3.8),
		Vector2(3.5 * f, -3.5),
		Vector2(9.4 * f, -0.4),
		Vector2(7.8 * f, 0.2),
		Vector2(-4.0 * f, 0.2),
	]
	var boot := PackedVector2Array()
	for bp in b_pts:
		boot.append(foot_pos + bp.rotated(ankle_pitch))
	_draw_safe_polygon(boot, dark_col)
	draw_line(foot_pos + Vector2(-2.5 * f, -3.2).rotated(ankle_pitch), foot_pos + Vector2(8.6 * f, -0.8).rotated(ankle_pitch), rim_col, 1.1, true)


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

	var shade_half := PackedVector2Array([
		hip_pos - right * 5.6 - up * 2.0,
		hip_pos + right * 0.8 - up * 2.0,
		hip_pos + right * 1.4 + up * 31.0,
		hip_pos - right * 7.8 + up * 31.0,
		hip_pos - right * 10.2 + up * 26.0,
		hip_pos - right * 4.8 + up * 9.0,
	])
	_draw_safe_polygon(shade_half, iron_mid)

	draw_line(hip_pos + right * 1.2 + up * 2.0, hip_pos + right * 1.8 + up * 29.5, iron_rim, 1.4, true)

	var belt := PackedVector2Array([
		hip_pos - right * 6.4 - up * 2.5,
		hip_pos + right * 6.4 - up * 2.5,
		hip_pos + right * 5.8 + up * 3.0,
		hip_pos - right * 5.8 + up * 3.0,
	])
	_draw_safe_polygon(belt, iron_dark)
	var tasset_sway := -clampf(_velocity.x * 0.014, -4.5, 4.5)
	var tasset := PackedVector2Array([
		hip_pos - right * 5.4 - up * 2.5,
		hip_pos + right * 5.4 - up * 2.5,
		hip_pos + right * (2.6 + tasset_sway) - up * 16.5,
		hip_pos - right * (4.2 - tasset_sway) - up * 14.0,
	])
	_draw_safe_polygon(tasset, Color(0.32, 0.11, 0.15, alpha * 0.94))
	draw_circle(hip_pos + right * 1.6, 2.2, Color(accent_color.r, accent_color.g, accent_color.b, alpha * 0.9))


func _draw_pauldron(center: Vector2, lean: float, f: float, radius: float, fill_col: Color, rim_col: Color, alpha: float) -> void:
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

	# Phase-lagged streaming gothic helm plume reacting to velocity & airfall!
	var plume_drag := clampf(_velocity.x * 0.015 * f, -4.0, 6.0)
	var plume_lift := clampf(_velocity.y * 0.012, -5.0, 8.0)
	var plume_wave := sin(_time * 8.0 - 1.1) * 2.4
	var p0 := head_pos - right * 2.0 + up * 9.5
	var p1 := head_pos - right * (10.0 + plume_drag) + up * (12.0 + plume_lift * 0.5 + plume_wave * 0.5)
	var p2 := head_pos - right * (19.5 + plume_drag * 1.4) + up * (4.0 + plume_lift + plume_wave)
	draw_line(p0, p1, plume_col, 4.4, true)
	draw_line(p1, p2, Color(plume_col.r, plume_col.g, plume_col.b, plume_col.a * 0.85), 2.4, true)

	var helm := PackedVector2Array([
		head_pos - right * 5.2 - up * 6.5,
		head_pos + right * 4.0 - up * 7.2,
		head_pos + right * 7.8 - up * 0.5,
		head_pos + right * 5.2 + up * 6.2,
		head_pos + right * 0.6 + up * 11.2,
		head_pos - right * 5.6 + up * 5.5,
	])
	_draw_safe_polygon(helm, iron_light)

	var crest := PackedVector2Array([
		head_pos - right * 5.6 + up * 5.5,
		head_pos + right * 0.6 + up * 11.2,
		head_pos + right * 5.2 + up * 6.2,
		head_pos + right * 1.2 + up * 4.0,
		head_pos - right * 5.2 + up * 2.0,
	])
	_draw_safe_polygon(crest, iron_dark)
	draw_line(head_pos + right * 0.6 + up * 11.2, head_pos + right * 7.8 - up * 0.5, iron_rim, 1.3, true)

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
	var s_width := 6.4 if guarding else 4.0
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
	draw_polyline(outline, rim, 2.2 if parrying else 1.4, true)
	draw_circle(hand_pos + up * 3.0, 2.2, iron_light)


func _draw_greatsword(
	hand_pos: Vector2,
	angle: float,
	f: float,
	grounded: bool,
	record_smear: bool,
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

	if record_smear:
		_sword_smear.append({
			"base": to_global(guard_pt),
			"tip": to_global(tip),
			"heavy": _action_heavy,
			"life": 0.0,
			"max_life": 0.16 if _action_heavy else 0.12,
		})
		if _sword_smear.size() > 8:
			_sword_smear.remove_at(0)

	draw_line(pommel, guard_pt, iron_dark, 2.6, true)
	draw_circle(pommel, 2.4, visor_col)

	draw_polyline(PackedVector2Array([
		guard_pt - perp * 8.0 - dir * 1.8,
		guard_pt,
		guard_pt + perp * 8.0 - dir * 1.8,
	]), iron_dark, 3.6, true)
	draw_line(guard_pt - perp * 6.5, guard_pt + perp * 6.5, iron_rim, 1.2, true)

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
		draw_line(guard_pt + perp * 3.0, tip, Color(visor_col.r, visor_col.g, visor_col.b, ember_alpha * 0.94), 2.8, true)


func _draw_knight_cloak_safe(cloak_col: Color, edge_col: Color) -> void:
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

	draw_polyline(PackedVector2Array(local_pts), edge_col, 1.6, true)

	var tail := local_pts[count - 1]
	var prev := local_pts[count - 2]
	var tail_dir := (tail - prev).normalized() if tail.distance_to(prev) > 0.5 else Vector2.DOWN
	var perp := Vector2(-tail_dir.y, tail_dir.x)
	draw_line(tail - perp * 5.0, tail - perp * 6.5 + tail_dir * 8.5, cloak_col, 3.2, true)
	draw_line(tail, tail + tail_dir * 11.5, cloak_col, 3.4, true)
	draw_line(tail + perp * 5.0, tail + perp * 6.5 + tail_dir * 7.5, cloak_col, 2.8, true)


# ---------------------------------------------------------------------------
# FLUID WILLOWY AIRY HEALER RIG (Articulated 2-Bone Arms/Legs + 6 Cast Poses)
# ---------------------------------------------------------------------------

func _draw_airy_healer() -> void:
	var f := float(_facing)
	var body_alpha := 0.58 if _invulnerable else 1.0
	var hurt_flash := clampf(_hurt_timer / 0.18, 0.0, 1.0)
	var is_channel := _is_channeling_resurrect()
	var is_casting := _action_timer > 0.0
	var is_dash := _state == &"dodge_active" and _dodge_style == MovementProfile.DodgeStyle.AIRY_DASH

	var robe_main := Color(primary_color.r, primary_color.g, primary_color.b, body_alpha).lerp(Color(1.0, 0.85, 0.85, body_alpha), hurt_flash * 0.72)
	var robe_shade := Color(secondary_color.r, secondary_color.g, secondary_color.b, body_alpha)
	var spirit_cyan := Color(accent_color.r, accent_color.g, accent_color.b, 0.96)
	var spirit_violet := Color(iframe_glow_color.r, iframe_glow_color.g, iframe_glow_color.b, 0.92)
	var ritual_gold := Color(1.0, 0.90, 0.48, 0.96)
	var active_glow := ritual_gold if (is_channel or _action_pose == &"cast_buff") else (spirit_violet if _action_pose == &"cast_stasis" else spirit_cyan)

	# 1. 7-Segment Verlet luminous silk scarf
	_draw_healer_scarf(spirit_cyan, spirit_violet, body_alpha)

	# 2. Continuous velocity-mapped buoyant hover & directional lean
	var target_y := -32.0 + sin(_time * 4.4) * 3.8
	var target_lean := clampf(_velocity.x / 1080.0, -0.36, 0.36)
	if _state == &"walk" or _state == &"run":
		target_y = lerpf(-33.0, -34.8, _smooth_gait_intensity) + sin(_stride_phase * 2.0) * lerpf(1.8, 2.8, _smooth_gait_intensity)
		target_lean = lerpf(0.14, 0.34, _smooth_gait_intensity) * f
	elif _state == &"jump" or _state == &"fall":
		var air_u := (_smooth_air_t + 1.0) * 0.5
		target_y = lerpf(-37.0, -30.5, air_u)
		target_lean = lerpf(0.18, -0.10, air_u) * f
	elif is_channel:
		target_y = -43.0 + sin(_time * 6.2) * 2.8
		target_lean = 0.0
	elif is_dash:
		target_y = -33.0
		target_lean = 0.56 * f
	elif _state == &"wall_slide":
		target_lean = -0.26 * f
	elif _state == &"web_swing":
		target_lean = clampf(_velocity.x / 720.0, -0.56, 0.56) + 0.18 * f

	if _stop_brake_timer > 0.0 and _state == &"idle":
		target_lean -= 0.22 * f * (_stop_brake_timer / 0.24)
	if _turn_timer > 0.0:
		target_lean -= 0.28 * f * (_turn_timer / 0.22)
	if _hurt_timer > 0.0:
		target_lean += _hurt_dir * 0.44 * sin((_hurt_timer / 0.24) * PI)

	var dt_step := 1.0 - exp(-18.0 * maxf(0.008, get_process_delta_time()))
	_smooth_healer_y = lerpf(_smooth_healer_y, target_y, dt_step)
	_smooth_healer_lean = lerpf(_smooth_healer_lean, target_lean, dt_step)

	var scale_vec := _squash
	if is_dash:
		scale_vec = Vector2(1.48, 0.62)

	var pivot := Vector2(0.0, _smooth_healer_y)
	draw_set_transform(pivot, _smooth_healer_lean, scale_vec)

	# 3. I-frame luminous halo & dash light ribbons
	if _invulnerable:
		draw_circle(Vector2.ZERO, 24.0, Color(spirit_violet.r, spirit_violet.g, spirit_violet.b, 0.16))
		draw_arc(Vector2.ZERO, 27.0, 0.0, TAU, 28, spirit_violet, 2.3, true)
		draw_arc(Vector2.ZERO, 21.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.52), 1.1, true)

	if is_dash:
		draw_line(Vector2(-f * 40.0, -7.0), Vector2(f * 16.0, -7.0), Color(spirit_cyan.r, spirit_cyan.g, spirit_cyan.b, 0.86), 2.8, true)
		draw_line(Vector2(-f * 32.0, 6.0), Vector2(f * 12.0, 6.0), Color(spirit_violet.r, spirit_violet.g, spirit_violet.b, 0.66), 1.8, true)

	# 4. Articulated 2-Bone Slender Floating Legs peeking beneath robe!
	var leg_drag := clampf(-_velocity.x * 0.022, -9.0, 9.0)
	var leg_scissor := sin(_stride_phase) * 5.0 * _smooth_run_blend + sin(_time * 3.8) * 1.8
	var back_foot := Vector2(-2.2 + leg_drag - leg_scissor * f, 28.0 + cos(_time * 3.8) * 1.5)
	var front_foot := Vector2(2.2 + leg_drag * 0.75 + leg_scissor * f, 27.0 - cos(_time * 3.8) * 1.5)
	if is_channel:
		back_foot = Vector2(-2.0, 31.0)
		front_foot = Vector2(2.4, 29.0)
	elif _state == &"jump":
		front_foot = Vector2(f * 4.5, 22.0)
		back_foot = Vector2(-f * 5.5, 30.0)
	_draw_healer_leg(Vector2(-1.6, 8.0), back_foot, f, robe_shade.darkened(0.16))
	_draw_healer_leg(Vector2(1.6, 8.0), front_foot, f, robe_shade)

	# 5. Articulated 2-Bone IK Arms & Flowing Bell Sleeves (6 Distinct Cast Animations!)
	var back_shoulder := Vector2(-f * 3.2, -13.5)
	var front_shoulder := Vector2(f * 3.2, -13.5)
	var back_hand := back_shoulder + Vector2(-f * 6.5, 16.5 + sin(_time * 4.4 + 1.0) * 2.4)
	var front_hand := front_shoulder + Vector2(f * 7.2, 15.0 + sin(_time * 4.4) * 2.4)

	if is_channel:
		var lift := 23.0 + sin(_time * 6.8) * 2.8
		back_hand = back_shoulder + Vector2(-f * 13.0, -lift)
		front_hand = front_shoulder + Vector2(f * 13.0, -lift)
	elif is_casting:
		var ct := 1.0 - clampf(_action_timer / _action_duration, 0.0, 1.0)
		var flourish := sin(ct * PI)
		if _action_pose == &"self_heal":
			# Serene crossed-arms inward embrace!
			back_hand = Vector2(f * 4.0, -4.0 - 4.0 * flourish)
			front_hand = Vector2(-f * 4.0, -3.0 - 4.0 * flourish)
		elif _action_pose == &"cast_buff":
			# Sweeping conductor's overhead empower lift!
			back_hand = back_shoulder + Vector2(-f * 10.0, -21.0 * flourish)
			front_hand = front_shoulder + Vector2(f * 10.0, -23.0 * flourish)
		elif _action_pose == &"cast_stasis":
			# Dramatic twin-arm outward repulse burst!
			back_hand = back_shoulder + Vector2(-f * (19.0 * flourish), -5.0)
			front_hand = front_shoulder + Vector2(f * (19.0 * flourish), -5.0)
		elif _action_pose == &"cast_shield":
			# Crisp palm-forward luminous ward seal trace!
			back_hand = back_shoulder + Vector2(f * (8.0 * flourish), -13.0 * flourish)
			front_hand = front_shoulder + Vector2(f * (17.0 * flourish), -12.0 * flourish + cos(ct * TAU) * 3.5)
		else:
			# Direct Heal: gather at chest -> sweeping forward release!
			if ct < 0.35:
				var g := ct / 0.35
				front_hand = Vector2(f * 2.0, -5.0) * g + front_hand * (1.0 - g)
				back_hand = Vector2(-f * 1.0, -5.0) * g + back_hand * (1.0 - g)
			else:
				var r := _ease_out_cubic((ct - 0.35) / 0.65)
				front_hand = front_shoulder + Vector2(f * lerpf(2.0, 19.5, r), lerpf(-2.0, -11.0, r))
				back_hand = back_shoulder + Vector2(-f * lerpf(1.0, 8.0, r), lerpf(-2.0, -7.0, r))
	elif _state == &"web_swing":
		front_hand = front_shoulder + Vector2(f * 4.0, -24.0)
		back_hand = back_shoulder + Vector2(-f * 12.0, 10.0)
	elif _state == &"wall_slide":
		front_hand = front_shoulder + Vector2(f * 9.5, -9.5)
		back_hand = back_shoulder + Vector2(-f * 5.5, 13.5)
	elif is_dash:
		back_hand = back_shoulder + Vector2(-f * 16.0, 6.0)
		front_hand = front_shoulder + Vector2(-f * 14.0, 9.0)
	elif _state == &"jump" or _state == &"fall":
		var air_u := (_smooth_air_t + 1.0) * 0.5
		back_hand = back_shoulder + Vector2(-f * lerpf(9.0, 14.5, air_u), lerpf(11.0, -5.0, air_u))
		front_hand = front_shoulder + Vector2(f * lerpf(9.0, 14.5, air_u), lerpf(9.0, -5.0, air_u))
	elif _smooth_run_blend > 0.05:
		var run_bh := back_shoulder + Vector2(-f * 12.0, 9.0 + sin(_stride_phase) * 3.5)
		var run_fh := front_shoulder + Vector2(-f * 6.5, 11.0 - sin(_stride_phase) * 3.5)
		back_hand = back_hand.lerp(run_bh, _smooth_run_blend)
		front_hand = front_hand.lerp(run_fh, _smooth_run_blend)

	_draw_healer_ik_arm(back_shoulder, back_hand, f, robe_shade, active_glow, is_channel or is_casting)

	# 6. Multi-Layer Flowing Petal Spirit Robe (3 out-of-phase fluttering ribbons!)
	var hem_wave_a := sin(_time * 7.8) * 2.8
	var hem_wave_b := sin(_time * 7.8 - 1.3) * 2.4
	var hem_spread := 10.2 if _state == &"fall" else (9.2 if is_channel else 7.2)
	var hem_shift := -f * (7.2 if (_state == &"run" or is_dash) else 0.0)

	# Under-cloak shaded petal layer
	var under_robe := PackedVector2Array([
		Vector2(-3.4, -15.0),
		Vector2(3.4, -15.0),
		Vector2(hem_spread * 1.15 + hem_shift * 1.15, 25.5 + hem_wave_b * 0.5),
		Vector2(-hem_spread * 1.15 + hem_shift * 1.15, 25.5 - hem_wave_b * 0.5),
	])
	_draw_safe_polygon(under_robe, Color(robe_shade.r, robe_shade.g, robe_shade.b, body_alpha * 0.52))

	# Primary sculpted hourglass spirit robe
	var robe := PackedVector2Array([
		Vector2(-3.4, -16.0),
		Vector2(3.4, -16.0),
		Vector2(3.2, -5.0),
		Vector2(hem_spread + hem_shift, 24.5 + hem_wave_a * 0.4),
		Vector2(2.6 + hem_shift * 0.5, 19.0 - hem_wave_b * 0.35),
		Vector2(-2.0 + hem_shift * 0.5, 23.0 + hem_wave_a * 0.45),
		Vector2(-hem_spread + hem_shift, 24.5 - hem_wave_a * 0.4),
		Vector2(-3.2, -5.0),
	])
	_draw_safe_polygon(robe, robe_main)

	var hem_line := PackedVector2Array([
		Vector2(-hem_spread + hem_shift, 24.5 - hem_wave_a * 0.4),
		Vector2(-2.0 + hem_shift * 0.5, 23.0 + hem_wave_a * 0.45),
		Vector2(2.6 + hem_shift * 0.5, 19.0 - hem_wave_b * 0.35),
		Vector2(hem_spread + hem_shift, 24.5 + hem_wave_a * 0.4),
	])
	draw_polyline(hem_line, Color(robe_shade.r, robe_shade.g, robe_shade.b, body_alpha * 0.92), 1.7, true)
	draw_polyline(hem_line, Color(active_glow.r, active_glow.g, active_glow.b, body_alpha * 0.55), 1.0, true)

	# 7. Luminous Chest Soul Core
	var core_pos := Vector2(f * 1.4, -7.0)
	var core_pulse := 1.0 + sin(_time * 6.5) * 0.16
	draw_circle(core_pos, 5.4 * core_pulse, Color(active_glow.r, active_glow.g, active_glow.b, 0.26))
	draw_circle(core_pos, 3.0 * core_pulse, active_glow)
	draw_circle(core_pos, 1.5, Color(1.0, 1.0, 1.0, 0.96))

	# 8. Graceful Pointed Spirit Hood + 2-Segment Whipping Cowl Tail
	var cowl_breath := sin(_time * 4.4 - 0.5) * 0.65
	var head_center := Vector2(0.0, -23.0 + cowl_breath * 0.4)
	var tail_mid := head_center + Vector2(-f * 8.0, -2.5 + sin(_time * 7.2 - 0.6) * 1.4)
	var tail_tip := head_center + Vector2(-f * 16.0, 0.5 + sin(_time * 7.2 - 1.5) * 2.4)
	draw_line(head_center + Vector2(-f * 2.0, -3.5), tail_mid, robe_shade, 6.2, true)
	draw_line(tail_mid, tail_tip, robe_shade, 2.8, true)

	draw_circle(head_center, 6.5, robe_main)
	draw_arc(head_center, 6.5, -PI * 0.85, PI * 0.15, 16, Color(1.0, 1.0, 1.0, body_alpha * 0.60), 1.2, true)
	draw_circle(head_center + Vector2(f * 2.3, 0.4), 4.0, Color(0.14, 0.20, 0.34, body_alpha * 0.90))
	draw_circle(head_center + Vector2(f * 3.9, -0.4), 1.7, active_glow)
	draw_circle(head_center + Vector2(f * 3.9, -0.4), 0.85, Color(1.0, 1.0, 1.0, 0.96))

	# 9. Front Articulated IK Arm & Sleeve
	_draw_healer_ik_arm(front_shoulder, front_hand, f, robe_main, active_glow, is_channel or is_casting)

	if is_channel:
		var h_pulse := 1.0 + sin(_time * 9.5) * 0.10
		draw_arc(head_center + Vector2(0.0, -2.5), 14.5 * h_pulse, 0.0, TAU, 24, Color(ritual_gold.r, ritual_gold.g, ritual_gold.b, 0.84), 2.0, true)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 10. Orbiting Spirit Censer Lantern
	_draw_spirit_censer(active_glow, is_channel or is_casting)


func _draw_healer_leg(hip: Vector2, foot: Vector2, f: float, col: Color) -> void:
	var knee := _solve_two_bone_ik(hip, foot, 11.0, 11.5, f)
	draw_line(hip, knee, col, 2.6, true)
	draw_line(knee, foot, col, 2.0, true)


func _draw_healer_ik_arm(shoulder: Vector2, hand: Vector2, f: float, sleeve_col: Color, glow_col: Color, glowing_cast: bool) -> void:
	var elbow := _solve_two_bone_ik(shoulder, hand, 10.5, 10.5, -f)
	_draw_tapered_limb(shoulder, elbow, 1.9, 2.4, sleeve_col.darkened(0.14), sleeve_col)
	_draw_tapered_limb(elbow, hand, 2.5, 3.2, sleeve_col.darkened(0.10), sleeve_col)
	if glowing_cast:
		draw_circle(hand, 6.0, Color(glow_col.r, glow_col.g, glow_col.b, 0.34))
		draw_circle(hand, 3.0, glow_col)
		draw_circle(hand, 1.4, Color(1.0, 1.0, 1.0, 0.96))
	else:
		draw_circle(hand, 2.0, Color(glow_col.r, glow_col.g, glow_col.b, 0.74))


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
		seg_col.a = alpha * lerpf(0.88, 0.34, t1)
		var width := lerpf(4.8, 1.5, t1)
		draw_line(local_pts[i], local_pts[i + 1], seg_col, width, true)
		draw_line(local_pts[i], local_pts[i + 1], Color(1.0, 1.0, 1.0, seg_col.a * 0.58), width * 0.30, true)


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
