class_name CharacterController
extends CharacterBody2D
## Core 2D side-scrolling platformer controller for Soul Tether.
## Driven entirely by a MovementProfile resource so Muscle (heavy Dark Souls knight)
## and Healer (light, airy support) share one clean, rock-solid physics pipeline
## while feeling dramatically different in weight, jump arc, and dodge/dash i-frames.

signal invulnerability_changed(active: bool)
signal state_changed(new_state: StringName)
signal heavy_landed(trauma: float)
signal dodged(style: MovementProfile.DodgeStyle)

enum ControlMode {
	PLAYER_1,
	PLAYER_2,
	STANDBY,
	AI_COMPANION,
}

enum MoveState {
	IDLE,
	RUN,
	JUMP,
	FALL,
	DODGE_STARTUP,
	DODGE_ACTIVE,
	DODGE_RECOVERY,
}

const LAYER_WORLD := 1
const LAYER_ONE_WAY := 2
const DODGE_BUFFER_TIME := 0.10

@export var role_id: StringName = &"muscle"
@export var profile: MovementProfile
@export var abilities: TraversalAbilities
@export var control_mode: ControlMode = ControlMode.PLAYER_1
@export var visual_driver_path: NodePath = NodePath("VisualDriver")
@export var hurtbox_shape_path: NodePath = NodePath("Hurtbox/CollisionShape2D")

var facing: int = 1
var state: MoveState = MoveState.IDLE
var is_invulnerable: bool = false

var _visual_driver: CharacterVisualDriver = null
var _hurtbox_shape: CollisionShape2D = null

# Platformer feel timers
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _dodge_buffer_timer: float = 0.0
var _dodge_cooldown_timer: float = 0.0
var _drop_through_timer: float = 0.0
var _footstep_timer: float = 0.0

# Dodge timeline state
var _dodge_elapsed: float = 0.0
var _dodge_dir: int = 1
var _air_dodge_used: bool = false
var _was_on_floor: bool = false
var _on_one_way_platform: bool = false

# AI-injected virtual input frame
var _ai_move_x: float = 0.0
var _ai_move_y: float = 0.0
var _ai_jump_pressed: bool = false
var _ai_jump_held: bool = false
var _ai_jump_released: bool = false
var _ai_dodge_pressed: bool = false


func _ready() -> void:
	if profile == null:
		profile = MovementProfile.new()
	if abilities == null:
		abilities = TraversalAbilities.new()

	_visual_driver = get_node_or_null(visual_driver_path) as CharacterVisualDriver
	_hurtbox_shape = get_node_or_null(hurtbox_shape_path) as CollisionShape2D

	floor_snap_length = 8.0
	floor_stop_on_slope = true


func set_ai_input(
	move_x: float,
	move_y: float,
	jump_pressed: bool,
	jump_held: bool,
	jump_released: bool,
	dodge_pressed: bool
) -> void:
	_ai_move_x = clampf(move_x, -1.0, 1.0)
	_ai_move_y = clampf(move_y, -1.0, 1.0)
	_ai_jump_pressed = jump_pressed
	_ai_jump_held = jump_held
	_ai_jump_released = jump_released
	_ai_dodge_pressed = dodge_pressed


func get_tether_anchor_global_position() -> Vector2:
	if _visual_driver != null:
		return _visual_driver.get_tether_anchor_global_position()
	return global_position + Vector2(0.0, -28.0)


func get_state_name() -> StringName:
	match state:
		MoveState.IDLE:
			return &"idle"
		MoveState.RUN:
			return &"run"
		MoveState.JUMP:
			return &"jump"
		MoveState.FALL:
			return &"fall"
		MoveState.DODGE_STARTUP:
			return &"dodge_startup"
		MoveState.DODGE_ACTIVE:
			return &"dodge_active"
		MoveState.DODGE_RECOVERY:
			return &"dodge_recovery"
	return &"idle"


func reset_to_position(target_pos: Vector2) -> void:
	global_position = target_pos
	velocity = Vector2.ZERO
	_coyote_timer = 0.0
	_jump_buffer_timer = 0.0
	_dodge_buffer_timer = 0.0
	_dodge_cooldown_timer = 0.0
	_drop_through_timer = 0.0
	_dodge_elapsed = 0.0
	_air_dodge_used = false
	_set_invulnerable(false)
	set_collision_mask_value(LAYER_ONE_WAY, true)
	_set_state(MoveState.IDLE)


func _physics_process(delta: float) -> void:
	var input := _read_input_frame()
	var prev_vy := velocity.y

	_tick_timers(delta)

	# Buffer jump & dodge presses for snappy feel
	if input.jump_pressed:
		_jump_buffer_timer = profile.jump_buffer_time
	if input.dodge_pressed:
		_dodge_buffer_timer = DODGE_BUFFER_TIME

	# Update coyote & air-dodge refresh when grounded
	if is_on_floor():
		_coyote_timer = profile.coyote_time
		_air_dodge_used = false

	# Handle active dodge state vs normal movement
	if _is_in_dodge():
		_process_dodge(delta, input)
	else:
		# Check buffered dodge first
		if _dodge_buffer_timer > 0.0 and _can_start_dodge():
			_start_dodge(input.move_x)
			_process_dodge(delta, input)
		else:
			_process_normal_movement(delta, input)

	# Move character
	move_and_slide()
	_update_floor_contact(prev_vy)
	_update_visual_driver()

	# Clear one-shot AI flags after consumption
	_ai_jump_pressed = false
	_ai_jump_released = false
	_ai_dodge_pressed = false


func _tick_timers(delta: float) -> void:
	_coyote_timer = maxf(0.0, _coyote_timer - delta)
	_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)
	_dodge_buffer_timer = maxf(0.0, _dodge_buffer_timer - delta)
	_dodge_cooldown_timer = maxf(0.0, _dodge_cooldown_timer - delta)

	if _drop_through_timer > 0.0:
		_drop_through_timer -= delta
		if _drop_through_timer <= 0.0:
			set_collision_mask_value(LAYER_ONE_WAY, true)


func _process_normal_movement(delta: float, input: Dictionary) -> void:
	var move_x: float = input.move_x
	var move_y: float = input.move_y

	# Facing update
	if absf(move_x) > 0.08:
		facing = 1 if move_x > 0.0 else -1

	# One-way platform drop-through (Hold Down + Jump while standing on Layer 2 platform)
	if _jump_buffer_timer > 0.0 and move_y > 0.5 and is_on_floor() and _on_one_way_platform:
		_jump_buffer_timer = 0.0
		_coyote_timer = 0.0
		_drop_through_timer = profile.drop_through_disable_time
		set_collision_mask_value(LAYER_ONE_WAY, false)
		position.y += 2.0
		velocity.y = maxf(velocity.y, 90.0)
	elif _jump_buffer_timer > 0.0 and _coyote_timer > 0.0:
		# Execute ground / coyote jump
		_jump_buffer_timer = 0.0
		_coyote_timer = 0.0
		velocity.y = profile.jump_velocity
		if _visual_driver != null:
			_visual_driver.on_jump()

	# Variable jump height on early button release
	if input.jump_released and velocity.y < 0.0:
		velocity.y *= profile.jump_cut_multiplier

	# Horizontal acceleration & friction
	var target_vx := move_x * profile.max_run_speed
	if absf(move_x) > 0.08:
		var accel := profile.ground_acceleration if is_on_floor() else profile.air_acceleration
		if is_on_floor() and signf(velocity.x) != 0.0 and signf(move_x) != signf(velocity.x):
			accel *= profile.turn_around_multiplier
		velocity.x = move_toward(velocity.x, target_vx, accel * delta)
	else:
		var decel := profile.ground_deceleration if is_on_floor() else profile.air_deceleration
		velocity.x = move_toward(velocity.x, 0.0, decel * delta)

	# Gravity with rise / apex / fall shaping
	_apply_gravity(delta, 1.0)

	# Footstep cadence for deliberate heavy/light gait feel
	if is_on_floor() and absf(velocity.x) > 35.0:
		_footstep_timer += delta
		if _footstep_timer >= profile.footstep_cadence:
			_footstep_timer -= profile.footstep_cadence
			if _visual_driver != null:
				var is_heavy := profile.dodge_style == MovementProfile.DodgeStyle.HEAVY_ROLL
				_visual_driver.on_footstep(is_heavy)
	else:
		_footstep_timer = profile.footstep_cadence * 0.55

	# Update locomotion state
	if not is_on_floor():
		_set_state(MoveState.JUMP if velocity.y < 0.0 else MoveState.FALL)
	elif absf(velocity.x) > 15.0:
		_set_state(MoveState.RUN)
	else:
		_set_state(MoveState.IDLE)

	# Future item-gated Metroidvania hooks (disabled in Milestone 1 by default):
	# - if abilities.has_double_jump: ...
	# - if abilities.has_wall_slide_jump: ...
	# - if abilities.has_wall_climb: ...
	# - if abilities.has_web_swing: ...


func _can_start_dodge() -> bool:
	if _dodge_cooldown_timer > 0.0:
		return false
	if is_on_floor():
		return true
	return profile.can_air_dodge and not _air_dodge_used


func _start_dodge(move_x: float) -> void:
	_dodge_buffer_timer = 0.0
	_dodge_elapsed = 0.0
	_dodge_cooldown_timer = profile.dodge_duration + profile.dodge_recovery + profile.dodge_cooldown

	if absf(move_x) > 0.1:
		_dodge_dir = 1 if move_x > 0.0 else -1
	else:
		_dodge_dir = facing
	facing = _dodge_dir

	if not is_on_floor():
		_air_dodge_used = true

	if profile.dodge_gravity_scale <= 0.01:
		velocity.y = 0.0

	_set_state(MoveState.DODGE_STARTUP if profile.dodge_startup > 0.0 else MoveState.DODGE_ACTIVE)
	if _visual_driver != null:
		_visual_driver.on_dodge_start(profile.dodge_style, _dodge_dir)
	dodged.emit(profile.dodge_style)


func _process_dodge(delta: float, _input: Dictionary) -> void:
	_dodge_elapsed += delta

	var iframe_start := profile.dodge_startup
	var iframe_end := profile.dodge_startup + profile.iframe_duration
	var should_be_invuln := _dodge_elapsed >= iframe_start and _dodge_elapsed <= iframe_end
	_set_invulnerable(should_be_invuln)

	var total_duration := profile.dodge_duration + profile.dodge_recovery
	if _dodge_elapsed < profile.dodge_startup:
		_set_state(MoveState.DODGE_STARTUP)
		velocity.x = _dodge_dir * profile.dodge_speed * 0.65
		_apply_gravity(delta, profile.dodge_gravity_scale)
	elif _dodge_elapsed < profile.dodge_duration:
		_set_state(MoveState.DODGE_ACTIVE)
		# Slight ease-out at the tail of a heavy roll for grounded Dark Souls feel
		var progress := clampf(_dodge_elapsed / maxf(0.001, profile.dodge_duration), 0.0, 1.0)
		var speed_curve := 1.0
		if profile.dodge_style == MovementProfile.DodgeStyle.HEAVY_ROLL:
			speed_curve = lerpf(1.08, 0.72, progress * progress)
		velocity.x = _dodge_dir * profile.dodge_speed * speed_curve
		if profile.dodge_gravity_scale <= 0.01:
			velocity.y = 0.0
		else:
			_apply_gravity(delta, profile.dodge_gravity_scale)
	elif _dodge_elapsed < total_duration:
		_set_state(MoveState.DODGE_RECOVERY)
		var target_vx := _dodge_dir * profile.dodge_speed * profile.recovery_speed_retention
		velocity.x = move_toward(velocity.x, target_vx, profile.ground_deceleration * 1.4 * delta)
		_apply_gravity(delta, 1.0)
	else:
		_set_invulnerable(false)
		_set_state(MoveState.IDLE if is_on_floor() else MoveState.FALL)


func _apply_gravity(delta: float, scale_factor: float) -> void:
	if is_on_floor() and velocity.y >= 0.0:
		return
	var grav := profile.gravity_rise if velocity.y < 0.0 else profile.gravity_fall
	if absf(velocity.y) < profile.apex_velocity_threshold:
		grav *= profile.apex_gravity_multiplier
	velocity.y = minf(velocity.y + grav * scale_factor * delta, profile.max_fall_speed)


func _update_floor_contact(prev_vy: float) -> void:
	var grounded := is_on_floor()
	_on_one_way_platform = false

	if grounded:
		for i in range(get_slide_collision_count()):
			var col := get_slide_collision(i)
			if col.get_normal().y < -0.5:
				var body := col.get_collider() as CollisionObject2D
				if body != null:
					var layer_mask: int = body.collision_layer
					if (layer_mask & (1 << (LAYER_ONE_WAY - 1))) != 0 and (layer_mask & (1 << (LAYER_WORLD - 1))) == 0:
						_on_one_way_platform = true

	# Detect landing transition
	if grounded and not _was_on_floor and prev_vy > 80.0:
		var is_heavy := prev_vy >= profile.heavy_landing_threshold
		if _visual_driver != null:
			_visual_driver.on_land(prev_vy, is_heavy)
		if is_heavy and profile.landing_camera_trauma > 0.0:
			heavy_landed.emit(profile.landing_camera_trauma)

	_was_on_floor = grounded


func _update_visual_driver() -> void:
	if _visual_driver == null:
		return
	_visual_driver.set_facing(facing)
	var speed_ratio := clampf(absf(velocity.x) / maxf(1.0, profile.max_run_speed), 0.0, 1.5)
	var dodge_progress := 0.0
	if _is_in_dodge():
		dodge_progress = clampf(_dodge_elapsed / maxf(0.001, profile.dodge_duration), 0.0, 1.0)
	_visual_driver.set_motion_state(get_state_name(), speed_ratio, dodge_progress, velocity)


func _is_in_dodge() -> bool:
	return state == MoveState.DODGE_STARTUP or state == MoveState.DODGE_ACTIVE or state == MoveState.DODGE_RECOVERY


func _set_state(new_state: MoveState) -> void:
	if state == new_state:
		return
	state = new_state
	state_changed.emit(get_state_name())


func _set_invulnerable(active: bool) -> void:
	if is_invulnerable == active:
		return
	is_invulnerable = active
	if _hurtbox_shape != null:
		_hurtbox_shape.set_deferred("disabled", active)
	if _visual_driver != null:
		_visual_driver.set_invulnerable(active)
	invulnerability_changed.emit(active)


func _read_input_frame() -> Dictionary:
	if InputManager.is_edit_ui_mode or control_mode == ControlMode.STANDBY:
		return {
			"move_x": 0.0,
			"move_y": 0.0,
			"jump_pressed": false,
			"jump_held": false,
			"jump_released": false,
			"dodge_pressed": false,
		}

	if control_mode == ControlMode.AI_COMPANION:
		return {
			"move_x": _ai_move_x,
			"move_y": _ai_move_y,
			"jump_pressed": _ai_jump_pressed,
			"jump_held": _ai_jump_held,
			"jump_released": _ai_jump_released,
			"dodge_pressed": _ai_dodge_pressed,
		}

	var prefix := "p1_" if control_mode == ControlMode.PLAYER_1 else "p2_"
	var move_x := Input.get_axis(prefix + "move_left", prefix + "move_right")
	var move_y := Input.get_axis(prefix + "move_up", prefix + "move_down")

	if control_mode == ControlMode.PLAYER_1:
		var touch_vec := InputManager.touch_move_vector
		if absf(touch_vec.x) > absf(move_x):
			move_x = touch_vec.x
		if absf(touch_vec.y) > absf(move_y):
			move_y = touch_vec.y

	return {
		"move_x": clampf(move_x, -1.0, 1.0),
		"move_y": clampf(move_y, -1.0, 1.0),
		"jump_pressed": Input.is_action_just_pressed(prefix + "jump"),
		"jump_held": Input.is_action_pressed(prefix + "jump"),
		"jump_released": Input.is_action_just_released(prefix + "jump"),
		"dodge_pressed": Input.is_action_just_pressed(prefix + "dodge"),
	}
