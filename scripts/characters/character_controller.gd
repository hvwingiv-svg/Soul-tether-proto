class_name CharacterController
extends CharacterBody2D
## Core 2D side-scrolling platformer controller for Soul Tether.
## Supports:
## - Base traversal: Run, Variable Jump (coyote + buffer), One-Way Drop-Through, Dodge Roll/Dash w/ i-frames
## - Item-gated Metroidvania unlocks via TraversalAbilities:
##   * Healer: Double Jump, Wall Slide & Wall Jump, Web Swinging
##   * Muscle: Climbing Gauntlets (sheer wall climbing)
## - Combat/Resurrection hooks: movement_locked (downed/channeling), raw input query for cancel-on-move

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
	WALL_SLIDE,
	WALL_CLIMB,
	WEB_SWING,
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
var movement_locked: bool = false

var _visual_driver: CharacterVisualDriver = null
var _hurtbox_shape: CollisionShape2D = null

# Platformer feel timers
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _dodge_buffer_timer: float = 0.0
var _dodge_cooldown_timer: float = 0.0
var _drop_through_timer: float = 0.0
var _footstep_timer: float = 0.0
var _wall_jump_lock_timer: float = 0.0

# Item-gated traversal runtime state
var _double_jump_available: bool = true
var _web_anchor: Node2D = null
var _highlighted_web_anchor: Node2D = null
var _web_length: float = 140.0
var _web_cooldown: float = 0.0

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
	add_to_group("players")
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


func is_receiving_movement_input() -> bool:
	if InputManager.is_edit_ui_mode or control_mode == ControlMode.STANDBY:
		return false
	var raw := _read_raw_player_input()
	return absf(float(raw["move_x"])) > 0.16 or absf(float(raw["move_y"])) > 0.35 or bool(raw["jump_pressed"]) or bool(raw["dodge_pressed"])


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
		MoveState.WALL_SLIDE:
			return &"wall_slide"
		MoveState.WALL_CLIMB:
			return &"wall_climb"
		MoveState.WEB_SWING:
			return &"web_swing"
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
	_double_jump_available = true
	_release_web_swing()
	_set_invulnerable(false)
	set_collision_mask_value(LAYER_ONE_WAY, true)
	_set_state(MoveState.IDLE)


func _physics_process(delta: float) -> void:
	var input := _read_input_frame()
	var prev_vy := velocity.y

	_tick_timers(delta)

	if input.jump_pressed:
		_jump_buffer_timer = profile.jump_buffer_time
	if input.dodge_pressed:
		_dodge_buffer_timer = DODGE_BUFFER_TIME

	if is_on_floor():
		_coyote_timer = profile.coyote_time
		_air_dodge_used = false
		_double_jump_available = true

	if _web_anchor != null:
		_process_web_swing(delta, input)
	elif _is_in_dodge():
		_process_dodge(delta, input)
	else:
		if _dodge_buffer_timer > 0.0 and _can_start_dodge():
			_start_dodge(input.move_x)
			_process_dodge(delta, input)
		else:
			_process_normal_movement(delta, input)

	move_and_slide()
	_update_floor_contact(prev_vy)
	_update_web_anchor_highlight()
	_update_visual_driver()
	queue_redraw()

	_ai_jump_pressed = false
	_ai_jump_released = false
	_ai_dodge_pressed = false


func _tick_timers(delta: float) -> void:
	_coyote_timer = maxf(0.0, _coyote_timer - delta)
	_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)
	_dodge_buffer_timer = maxf(0.0, _dodge_buffer_timer - delta)
	_dodge_cooldown_timer = maxf(0.0, _dodge_cooldown_timer - delta)
	_wall_jump_lock_timer = maxf(0.0, _wall_jump_lock_timer - delta)
	_web_cooldown = maxf(0.0, _web_cooldown - delta)

	if _drop_through_timer > 0.0:
		_drop_through_timer -= delta
		if _drop_through_timer <= 0.0:
			set_collision_mask_value(LAYER_ONE_WAY, true)


func _process_normal_movement(delta: float, input: Dictionary) -> void:
	var move_x: float = input.move_x
	var move_y: float = input.move_y

	if absf(move_x) > 0.08 and _wall_jump_lock_timer <= 0.0:
		facing = 1 if move_x > 0.0 else -1

	# Item-gated: Muscle Climbing Gauntlets (sheer stone wall climbing)
	if abilities.has_wall_climb and is_on_wall() and not is_on_floor() and (absf(move_y) > 0.25 or signf(move_x) == -signf(get_wall_normal().x)):
		if _jump_buffer_timer > 0.0:
			_jump_buffer_timer = 0.0
			var wn := get_wall_normal()
			velocity.x = wn.x * profile.max_run_speed * 0.95
			velocity.y = profile.jump_velocity * 0.92
			facing = 1 if wn.x > 0.0 else -1
			_wall_jump_lock_timer = 0.14
			if _visual_driver != null:
				_visual_driver.on_jump()
			_set_state(MoveState.JUMP)
			return
		var climb_speed := 155.0
		velocity.y = move_y * climb_speed
		velocity.x = -get_wall_normal().x * 24.0
		_set_state(MoveState.WALL_CLIMB)
		return

	# Item-gated: Healer Web Swinging attachment (mid-air jump near overhead WebAnchor)
	if abilities.has_web_swing and not is_on_floor() and _web_cooldown <= 0.0 and input.jump_pressed:
		var anchor := _find_nearest_web_anchor()
		if anchor != null:
			_start_web_swing(anchor)
			_jump_buffer_timer = 0.0
			return

	# Item-gated: Healer Wall Slide & Wall Jump
	var wall_sliding := false
	if abilities.has_wall_slide_jump and not is_on_floor() and is_on_wall() and velocity.y > 0.0:
		var wn := get_wall_normal()
		if signf(move_x) == -signf(wn.x) or absf(move_x) > 0.1:
			wall_sliding = true
			_double_jump_available = true

	# Jump / Drop-Through / Wall Jump / Double Jump resolution
	if _jump_buffer_timer > 0.0 and move_y > 0.5 and is_on_floor() and _on_one_way_platform:
		_jump_buffer_timer = 0.0
		_coyote_timer = 0.0
		_drop_through_timer = profile.drop_through_disable_time
		set_collision_mask_value(LAYER_ONE_WAY, false)
		position.y += 2.0
		velocity.y = maxf(velocity.y, 90.0)
	elif _jump_buffer_timer > 0.0 and _coyote_timer > 0.0:
		_jump_buffer_timer = 0.0
		_coyote_timer = 0.0
		velocity.y = profile.jump_velocity
		if _visual_driver != null:
			_visual_driver.on_jump()
	elif _jump_buffer_timer > 0.0 and wall_sliding:
		_jump_buffer_timer = 0.0
		var wn := get_wall_normal()
		velocity.x = wn.x * profile.max_run_speed * 1.15
		velocity.y = profile.jump_velocity * 0.96
		facing = 1 if wn.x > 0.0 else -1
		_wall_jump_lock_timer = 0.14
		wall_sliding = false
		if _visual_driver != null:
			_visual_driver.on_jump()
	elif _jump_buffer_timer > 0.0 and abilities.has_double_jump and _double_jump_available and not is_on_floor():
		_jump_buffer_timer = 0.0
		_double_jump_available = false
		velocity.y = profile.jump_velocity * 0.92
		if _visual_driver != null:
			_visual_driver.on_jump()

	if input.jump_released and velocity.y < 0.0:
		velocity.y *= profile.jump_cut_multiplier

	# Horizontal acceleration & friction
	if _wall_jump_lock_timer <= 0.0:
		var target_vx := move_x * profile.max_run_speed
		if absf(move_x) > 0.08:
			var accel := profile.ground_acceleration if is_on_floor() else profile.air_acceleration
			if is_on_floor() and signf(velocity.x) != 0.0 and signf(move_x) != signf(velocity.x):
				accel *= profile.turn_around_multiplier
			velocity.x = move_toward(velocity.x, target_vx, accel * delta)
		else:
			var decel := profile.ground_deceleration if is_on_floor() else profile.air_deceleration
			velocity.x = move_toward(velocity.x, 0.0, decel * delta)

	# Gravity (capped cleanly during Wall Slide)
	_apply_gravity(delta, 1.0)
	if wall_sliding:
		velocity.y = minf(velocity.y, 135.0)

	# Footstep cadence
	if is_on_floor() and absf(velocity.x) > 35.0:
		_footstep_timer += delta
		if _footstep_timer >= profile.footstep_cadence:
			_footstep_timer -= profile.footstep_cadence
			if _visual_driver != null:
				var is_heavy := profile.dodge_style == MovementProfile.DodgeStyle.HEAVY_ROLL
				_visual_driver.on_footstep(is_heavy)
	else:
		_footstep_timer = profile.footstep_cadence * 0.55

	# Locomotion state
	if wall_sliding:
		_set_state(MoveState.WALL_SLIDE)
	elif not is_on_floor():
		_set_state(MoveState.JUMP if velocity.y < 0.0 else MoveState.FALL)
	elif absf(velocity.x) > 15.0:
		_set_state(MoveState.RUN)
	else:
		_set_state(MoveState.IDLE)


func _find_nearest_web_anchor() -> Node2D:
	var best: Node2D = null
	var best_dist := INF
	for node in get_tree().get_nodes_in_group("web_anchors"):
		var anchor := node as Node2D
		if anchor == null:
			continue
		var max_r: float = float(anchor.get("swing_radius")) if anchor.get("swing_radius") != null else 240.0
		var d := global_position.distance_to(anchor.global_position)
		if d <= max_r and anchor.global_position.y < global_position.y - 12.0 and d < best_dist:
			best = anchor
			best_dist = d
	return best


func _start_web_swing(anchor: Node2D) -> void:
	_web_anchor = anchor
	_web_length = clampf(global_position.distance_to(anchor.global_position), 72.0, 210.0)
	_double_jump_available = true
	_air_dodge_used = false
	if _web_anchor != null and _web_anchor.has_method("set_attached"):
		_web_anchor.call("set_attached", true)
	_set_state(MoveState.WEB_SWING)


func _release_web_swing() -> void:
	if _web_anchor != null and is_instance_valid(_web_anchor) and _web_anchor.has_method("set_attached"):
		_web_anchor.call("set_attached", false)
	_web_anchor = null
	_web_cooldown = 0.22


func _update_web_anchor_highlight() -> void:
	var candidate: Node2D = null
	if abilities != null and abilities.has_web_swing and _web_anchor == null and not is_on_floor():
		candidate = _find_nearest_web_anchor()
	if candidate == _highlighted_web_anchor:
		return
	if _highlighted_web_anchor != null and is_instance_valid(_highlighted_web_anchor) and _highlighted_web_anchor.has_method("set_highlighted"):
		_highlighted_web_anchor.call("set_highlighted", false)
	_highlighted_web_anchor = candidate
	if _highlighted_web_anchor != null and _highlighted_web_anchor.has_method("set_highlighted"):
		_highlighted_web_anchor.call("set_highlighted", true)


func _process_web_swing(delta: float, input: Dictionary) -> void:
	if _web_anchor == null or not is_instance_valid(_web_anchor):
		_release_web_swing()
		return

	# Release with momentum boost on jump release, dodge, or touching ground
	if not input.jump_held or input.dodge_pressed or is_on_floor():
		velocity.y = minf(velocity.y - 120.0, profile.jump_velocity * 0.72)
		_release_web_swing()
		_set_state(MoveState.JUMP)
		return

	# Pendulum physics + player pump impulse
	velocity.y += profile.gravity_fall * 0.85 * delta
	velocity.x += float(input.move_x) * 760.0 * delta
	if absf(float(input.move_x)) > 0.1:
		facing = 1 if float(input.move_x) > 0.0 else -1

	var offset := global_position - _web_anchor.global_position
	var dist := offset.length()
	if dist > _web_length and dist > 1.0:
		var radial := offset / dist
		var outward_speed := velocity.dot(radial)
		if outward_speed > 0.0:
			velocity -= radial * outward_speed
		global_position = _web_anchor.global_position + radial * _web_length
	_set_state(MoveState.WEB_SWING)


func _can_start_dodge() -> bool:
	if movement_locked or _dodge_cooldown_timer > 0.0:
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


func _draw() -> void:
	# Render active spider-silk tether during Healer Web Swinging
	if _web_anchor != null and is_instance_valid(_web_anchor):
		var anchor_local := to_local(_web_anchor.global_position)
		draw_line(Vector2(0.0, -36.0), anchor_local, Color(0.86, 0.96, 1.0, 0.92), 2.5, true)
		draw_circle(anchor_local, 5.0, Color(0.54, 0.92, 1.0, 0.95))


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


func _read_raw_player_input() -> Dictionary:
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


func _read_input_frame() -> Dictionary:
	if InputManager.is_edit_ui_mode or control_mode == ControlMode.STANDBY or movement_locked:
		return {
			"move_x": 0.0,
			"move_y": 0.0,
			"jump_pressed": false,
			"jump_held": false,
			"jump_released": false,
			"dodge_pressed": false,
		}
	return _read_raw_player_input()
