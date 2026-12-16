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
	WALK,
	RUN,
	JUMP,
	FALL,
	WALL_SLIDE,
	CLIMB_IDLE,
	WALL_CLIMB,
	CLIMB_JUMP,
	MANTLE,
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
var _combat: CombatComponent = null

# Platformer feel timers
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _dodge_buffer_timer: float = 0.0
var _dodge_cooldown_timer: float = 0.0
var _drop_through_timer: float = 0.0
var _footstep_timer: float = 0.0
var _wall_jump_lock_timer: float = 0.0

# BotW-style Climbing & Mantle runtime state
var _climb_wall_dir: int = 1            # +1 = wall is to the right, -1 = wall is to the left
var _climb_wall_x: float = 0.0          # World X of the latched wall face
var _climb_regrab_cooldown: float = 0.0
var _climb_rhythm_phase: float = 0.0    # Drives discrete hand-pull velocity surges
var _climb_jump_timer: float = 0.0
var _mantle_timer: float = 0.0
var _mantle_duration: float = 0.36
var _mantle_start_pos: Vector2 = Vector2.ZERO
var _mantle_apex_pos: Vector2 = Vector2.ZERO
var _mantle_end_pos: Vector2 = Vector2.ZERO
var _stamina_wheel_alpha: float = 0.0
var _wheel_pulse_time: float = 0.0

# Fall damage height tracking
var _is_tracking_fall: bool = false
var _fall_start_y: float = 0.0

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
	_combat = get_node_or_null("CombatComponent") as CombatComponent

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
		MoveState.WALK:
			return &"walk"
		MoveState.RUN:
			return &"run"
		MoveState.JUMP:
			return &"jump"
		MoveState.FALL:
			return &"fall"
		MoveState.WALL_SLIDE:
			return &"wall_slide"
		MoveState.CLIMB_IDLE:
			return &"climb_idle"
		MoveState.WALL_CLIMB:
			return &"wall_climb"
		MoveState.CLIMB_JUMP:
			return &"climb_jump"
		MoveState.MANTLE:
			return &"mantle"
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
	_climb_regrab_cooldown = 0.0
	_climb_jump_timer = 0.0
	_mantle_timer = 0.0
	_is_tracking_fall = false
	_fall_start_y = target_pos.y
	_air_dodge_used = false
	_double_jump_available = true
	_release_web_swing()
	if _combat != null:
		_combat.is_stamina_paused = false
	_set_invulnerable(false)
	set_collision_mask_value(LAYER_ONE_WAY, true)
	_set_state(MoveState.IDLE)


func _physics_process(delta: float) -> void:
	var input := _read_input_frame()
	var prev_vy := velocity.y

	_tick_timers(delta)
	_update_stamina_wheel_fade(delta)

	if input.jump_pressed:
		_jump_buffer_timer = profile.jump_buffer_time
	if input.dodge_pressed:
		_dodge_buffer_timer = DODGE_BUFFER_TIME

	if is_on_floor():
		_coyote_timer = profile.coyote_time
		_air_dodge_used = false
		_double_jump_available = true

	var skip_slide := false

	if state == MoveState.MANTLE:
		_process_mantle(delta)
		skip_slide = true
	elif state == MoveState.CLIMB_JUMP:
		_process_climb_jump(delta, input)
	elif state == MoveState.WALL_CLIMB or state == MoveState.CLIMB_IDLE:
		_process_wall_climb(delta, input)
	elif _web_anchor != null:
		_process_web_swing(delta, input)
	elif _is_in_dodge():
		_process_dodge(delta, input)
	else:
		if _dodge_buffer_timer > 0.0 and _can_start_dodge():
			_start_dodge(input.move_x)
			_process_dodge(delta, input)
		else:
			_process_normal_movement(delta, input)

	# Pause stamina regen while actively climbing or performing a climb-jump (BotW rule)
	if _combat != null:
		var straining := (
			state == MoveState.WALL_CLIMB
			or state == MoveState.CLIMB_IDLE
			or state == MoveState.CLIMB_JUMP
		)
		_combat.is_stamina_paused = straining

	if not skip_slide:
		move_and_slide()
		_update_floor_contact(prev_vy)
	else:
		_was_on_floor = false
		_is_tracking_fall = false

	_update_fall_tracking()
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
	_climb_regrab_cooldown = maxf(0.0, _climb_regrab_cooldown - delta)
	_wheel_pulse_time += delta

	if _drop_through_timer > 0.0:
		_drop_through_timer -= delta
		if _drop_through_timer <= 0.0:
			set_collision_mask_value(LAYER_ONE_WAY, true)


func _update_stamina_wheel_fade(delta: float) -> void:
	if _combat == null or _combat.stats == null or _combat.stats.get_effective_max_stamina() <= 0.01:
		_stamina_wheel_alpha = 0.0
		return
	var ratio := _combat.get_stamina_ratio()
	var should_show := (
		ratio < 0.995
		or _combat.is_exhausted
		or state == MoveState.WALL_CLIMB
		or state == MoveState.CLIMB_IDLE
		or state == MoveState.CLIMB_JUMP
		or state == MoveState.MANTLE
	)
	var target_a := 1.0 if should_show else 0.0
	var rate := 10.0 if should_show else 4.0
	_stamina_wheel_alpha = lerpf(_stamina_wheel_alpha, target_a, minf(1.0, delta * rate))


func _can_climb_walls() -> bool:
	if abilities == null or not abilities.has_wall_climb:
		return false
	if _climb_regrab_cooldown > 0.0 or movement_locked:
		return false
	if _combat != null and _combat.is_exhausted:
		return false
	return true


func _probe_wall_ahead(dir: int, reach: float = 18.0) -> Dictionary:
	var space := get_world_2d().direct_space_state
	if space == null:
		return {}
	var mask := 1 << (LAYER_WORLD - 1)
	var exclude := [get_rid()]
	# Probe chest height first, then hip height
	for y_off in [-44.0, -24.0]:
		var from := global_position + Vector2(0.0, y_off)
		var to := from + Vector2(float(dir) * reach, 0.0)
		var query := PhysicsRayQueryParameters2D.create(from, to, mask, exclude)
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			var n: Vector2 = hit["normal"]
			if absf(n.x) > 0.65:
				return hit
	return {}


func _probe_ledge_mantle(dir: int) -> Dictionary:
	## Detects a climbable/mantleable ledge lip ahead of Muscle:
	## 1. Solid wall at chest/upper-torso height
	## 2. Open air above the wall at head height
	## 3. Solid flat top surface below head height
	## 4. Standing headroom above that top surface
	var space := get_world_2d().direct_space_state
	if space == null:
		return {}
	var world_mask := 1 << (LAYER_WORLD - 1)
	var top_mask := (1 << (LAYER_WORLD - 1)) | (1 << (LAYER_ONE_WAY - 1))
	var exclude := [get_rid()]
	var f := float(dir)

	# 1. Confirm wall face in front of torso/shoulders
	var wall_hit: Dictionary = {}
	for y_off in [-48.0, -32.0, -60.0]:
		var w_from := global_position + Vector2(0.0, y_off)
		var w_to := w_from + Vector2(f * 22.0, 0.0)
		var q_wall := PhysicsRayQueryParameters2D.create(w_from, w_to, world_mask, exclude)
		var h := space.intersect_ray(q_wall)
		if not h.is_empty() and absf(Vector2(h["normal"]).x) > 0.65:
			wall_hit = h
			break
	if wall_hit.is_empty():
		return {}

	var wall_x: float = Vector2(wall_hit["position"]).x

	# 2. Check that space above head is open (no wall continuing upward)
	var head_from := global_position + Vector2(0.0, -84.0)
	var head_to := Vector2(wall_x + f * 14.0, global_position.y - 84.0)
	var q_head := PhysicsRayQueryParameters2D.create(head_from, head_to, world_mask, exclude)
	if not space.intersect_ray(q_head).is_empty():
		return {}

	# 3. Cast downward just past the wall face to find exact top ledge Y
	var down_from := Vector2(wall_x + f * 12.0, global_position.y - 86.0)
	var down_to := Vector2(wall_x + f * 12.0, global_position.y - 18.0)
	var q_down := PhysicsRayQueryParameters2D.create(down_from, down_to, top_mask, exclude)
	var top_hit := space.intersect_ray(q_down)
	if top_hit.is_empty():
		return {}
	if Vector2(top_hit["normal"]).y > -0.6:
		return {}

	var ledge_y: float = Vector2(top_hit["position"]).y
	var ledge_pos := Vector2(wall_x + f * 15.0, ledge_y)

	# 4. Verify standing clearance above the ledge so Muscle won't clip into a ceiling
	var clear_from := ledge_pos + Vector2(0.0, -4.0)
	var clear_to := ledge_pos + Vector2(0.0, -76.0)
	var q_clear := PhysicsRayQueryParameters2D.create(clear_from, clear_to, world_mask, exclude)
	if not space.intersect_ray(q_clear).is_empty():
		return {}

	return {
		"wall_x": wall_x,
		"ledge_pos": ledge_pos,
		"dir": dir,
	}


func _start_wall_climb(wall_dir: int, wall_x: float) -> void:
	_climb_wall_dir = wall_dir
	_climb_wall_x = wall_x
	facing = wall_dir
	velocity = Vector2.ZERO
	_is_tracking_fall = false
	_coyote_timer = 0.0
	_jump_buffer_timer = 0.0
	_set_state(MoveState.CLIMB_IDLE)


func _start_mantle(ledge_info: Dictionary) -> void:
	var dir: int = int(ledge_info["dir"])
	var wall_x: float = float(ledge_info["wall_x"])
	var ledge_pos: Vector2 = Vector2(ledge_info["ledge_pos"])
	facing = dir
	_climb_wall_dir = dir
	_mantle_duration = maxf(0.15, profile.mantle_duration)
	_mantle_timer = 0.0
	_mantle_start_pos = global_position
	# Stage 1 apex: hands planted on lip, chest rising above ledge top
	_mantle_apex_pos = Vector2(wall_x - float(dir) * 8.0, ledge_pos.y + 8.0)
	# Stage 2 end: firmly standing on top of the ledge
	_mantle_end_pos = Vector2(ledge_pos.x, ledge_pos.y - 1.0)
	velocity = Vector2.ZERO
	_is_tracking_fall = false
	_jump_buffer_timer = 0.0
	_dodge_buffer_timer = 0.0
	_set_state(MoveState.MANTLE)


func _process_mantle(delta: float) -> void:
	_mantle_timer += delta
	var t := clampf(_mantle_timer / maxf(0.01, _mantle_duration), 0.0, 1.0)
	# 2-stage smooth arc: vertical heave up onto lip (0.0 -> 0.55), then vault forward & stand (0.55 -> 1.0)
	if t < 0.55:
		var u := t / 0.55
		var eased := 1.0 - pow(1.0 - u, 2.2)
		global_position = _mantle_start_pos.lerp(_mantle_apex_pos, eased)
	else:
		var u := (t - 0.55) / 0.45
		var eased := u * u * (3.0 - 2.0 * u)
		global_position = _mantle_apex_pos.lerp(_mantle_end_pos, eased)

	velocity = Vector2.ZERO
	if t >= 1.0:
		global_position = _mantle_end_pos
		_climb_regrab_cooldown = 0.16
		if _visual_driver != null:
			_visual_driver.on_footstep(true)
		_set_state(MoveState.IDLE)


func _process_wall_climb(delta: float, input: Dictionary) -> void:
	var move_x: float = input.move_x
	var move_y: float = input.move_y
	facing = _climb_wall_dir

	# Drop off wall cleanly on Dodge/B button
	if input.dodge_pressed or _dodge_buffer_timer > 0.0:
		_dodge_buffer_timer = 0.0
		_detach_from_wall(-float(_climb_wall_dir) * 45.0, 40.0)
		return

	# Check exhaustion -> lose grip and fall!
	if _combat != null and _combat.is_exhausted:
		_detach_from_wall(-float(_climb_wall_dir) * 70.0, 50.0)
		return

	# Verify wall is still ahead; if wall ended above while climbing up, auto-mantle!
	var wall_hit := _probe_wall_ahead(_climb_wall_dir, 22.0)
	if wall_hit.is_empty():
		var ledge := _probe_ledge_mantle(_climb_wall_dir)
		if not ledge.is_empty():
			_start_mantle(ledge)
			return
		_detach_from_wall(0.0, 0.0)
		return
	_climb_wall_x = Vector2(wall_hit["position"]).x

	# Check for ledge top while pressing up so Muscle smoothly vaults up and over!
	if move_y < -0.18:
		var ledge := _probe_ledge_mantle(_climb_wall_dir)
		if not ledge.is_empty():
			var ledge_y: float = float(Vector2(ledge["ledge_pos"]).y)
			# Trigger mantle once head/shoulders clear near the lip
			if global_position.y - ledge_y <= 78.0:
				_start_mantle(ledge)
				return

	# Jump input while climbing:
	# - Holding away from wall -> Wall Kick-Off!
	# - Holding Up or Neutral -> BotW Climb-Jump Upward Lunge!
	if _jump_buffer_timer > 0.0:
		_jump_buffer_timer = 0.0
		if move_x * float(_climb_wall_dir) < -0.35:
			# Wall kick-off away from surface
			var kick_dir := -_climb_wall_dir
			facing = kick_dir
			velocity.x = float(kick_dir) * profile.max_run_speed * 0.92
			velocity.y = profile.jump_velocity * 0.90
			_wall_jump_lock_timer = 0.14
			_climb_regrab_cooldown = 0.22
			if _visual_driver != null:
				_visual_driver.on_jump()
			_set_state(MoveState.JUMP)
			return
		else:
			# BotW Climb-Jump upward burst (supports last-gasp jump if stamina > 0)
			if _combat != null:
				if not _combat.drain_stamina(profile.climb_jump_stamina_cost, true, profile.exhausted_regen_delay):
					_detach_from_wall(-float(_climb_wall_dir) * 65.0, 40.0)
					return
			_climb_jump_timer = profile.climb_jump_duration
			velocity.x = float(_climb_wall_dir) * 28.0
			velocity.y = profile.climb_jump_velocity
			if _visual_driver != null:
				_visual_driver.on_jump()
			_set_state(MoveState.CLIMB_JUMP)
			return

	# Climb Idle (holding still on wall) vs Active Climbing (rhythmic hand-pull heave)
	if absf(move_y) < 0.18:
		velocity = Vector2(float(_climb_wall_dir) * 18.0, 0.0)
		if profile.climb_idle_stamina_per_sec > 0.0 and _combat != null:
			if not _combat.drain_stamina(profile.climb_idle_stamina_per_sec * delta, false, profile.exhausted_regen_delay):
				_detach_from_wall(-float(_climb_wall_dir) * 70.0, 50.0)
				return
		_set_state(MoveState.CLIMB_IDLE)
		return

	# Climbing down to the floor -> dismount cleanly
	if move_y > 0.25 and is_on_floor():
		_climb_regrab_cooldown = 0.22
		velocity = Vector2.ZERO
		_set_state(MoveState.IDLE)
		return

	# Active hand-over-hand climbing with BotW-style pull-and-reach rhythm
	if _combat != null and profile.climb_stamina_per_sec > 0.0:
		if not _combat.drain_stamina(profile.climb_stamina_per_sec * delta, false, profile.exhausted_regen_delay):
			_detach_from_wall(-float(_climb_wall_dir) * 70.0, 50.0)
			return

	_climb_rhythm_phase = wrapf(_climb_rhythm_phase + delta * 6.8 * absf(move_y), 0.0, TAU)
	# Subtle surge on each hand pull, slight settle on reach (not a flat elevator!)
	var rhythm_surge := 0.78 + 0.42 * absf(sin(_climb_rhythm_phase))
	var fatigue_scale := 1.0
	if _combat != null and _combat.get_stamina_ratio() < 0.25:
		fatigue_scale = 0.78
	var effective_speed := profile.climb_speed * rhythm_surge * fatigue_scale
	velocity.y = move_y * effective_speed
	velocity.x = float(_climb_wall_dir) * 28.0
	_set_state(MoveState.WALL_CLIMB)


func _process_climb_jump(delta: float, _input: Dictionary) -> void:
	facing = _climb_wall_dir
	_climb_jump_timer -= delta

	# During climb-jump, check at every step if we reached a ledge top to auto-mantle!
	var ledge := _probe_ledge_mantle(_climb_wall_dir)
	if not ledge.is_empty():
		var ledge_y: float = float(Vector2(ledge["ledge_pos"]).y)
		if global_position.y - ledge_y <= 82.0:
			_start_mantle(ledge)
			return

	# Gentle deceleration during upward lunge burst
	var t := clampf(1.0 - (_climb_jump_timer / maxf(0.01, profile.climb_jump_duration)), 0.0, 1.0)
	velocity.y = lerpf(profile.climb_jump_velocity, profile.climb_jump_velocity * 0.22, t * t)
	velocity.x = float(_climb_wall_dir) * 28.0

	if _climb_jump_timer <= 0.0:
		# If last-gasp climb-jump exhausted stamina and didn't reach a ledge -> fall!
		if _combat != null and _combat.is_exhausted:
			_detach_from_wall(-float(_climb_wall_dir) * 60.0, 20.0)
			return
		var wall_hit := _probe_wall_ahead(_climb_wall_dir, 22.0)
		if not wall_hit.is_empty():
			velocity = Vector2.ZERO
			_set_state(MoveState.CLIMB_IDLE)
		else:
			_detach_from_wall(0.0, -40.0)


func _detach_from_wall(push_vx: float, push_vy: float) -> void:
	_climb_regrab_cooldown = 0.26
	velocity.x = push_vx
	velocity.y = push_vy
	_set_state(MoveState.FALL)


func _process_normal_movement(delta: float, input: Dictionary) -> void:
	var move_x: float = input.move_x
	var move_y: float = input.move_y

	if absf(move_x) > 0.08 and _wall_jump_lock_timer <= 0.0:
		facing = 1 if move_x > 0.0 else -1

	# BotW-style Muscle Climbing & Mid-Air Ledge Grab/Mantle!
	if _can_climb_walls():
		# 1. Mid-air or wall-approach auto-mantle if near a ledge lip and pushing toward wall or up
		if not is_on_floor() and (move_y < -0.20 or absf(move_x) > 0.25):
			var probe_dir := (1 if move_x > 0.0 else -1) if absf(move_x) > 0.2 else facing
			var ledge := _probe_ledge_mantle(probe_dir)
			if not ledge.is_empty():
				var ledge_y: float = float(Vector2(ledge["ledge_pos"]).y)
				if global_position.y - ledge_y <= 80.0 and global_position.y - ledge_y >= 16.0:
					_start_mantle(ledge)
					return

		# 2. Seamless wall latch: push toward a wall (or press Up while touching a wall)
		var want_latch := false
		var check_dir := facing
		if is_on_wall():
			var wn := get_wall_normal()
			var wall_dir := -int(signf(wn.x))
			if wall_dir != 0:
				check_dir = wall_dir
				var pushing_into_wall := (move_x * float(wall_dir) > 0.28)
				var pressing_up := (move_y < -0.35)
				if (not is_on_floor() and (pushing_into_wall or pressing_up)) or (is_on_floor() and pressing_up and pushing_into_wall):
					want_latch = true
		elif not is_on_floor() and move_y < -0.35:
			want_latch = true

		if want_latch:
			var wall_hit := _probe_wall_ahead(check_dir, 18.0)
			if not wall_hit.is_empty():
				_start_wall_climb(check_dir, Vector2(wall_hit["position"]).x)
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

	# Horizontal acceleration & friction (exhausted slightly slows sprint speed like BotW)
	if _wall_jump_lock_timer <= 0.0:
		var speed_cap := profile.max_run_speed
		if _combat != null and _combat.is_exhausted:
			speed_cap *= 0.65
		var target_vx := move_x * speed_cap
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

	# Footstep cadence (only for non-articulated drivers; ArticulatedVisualDriver fires footsteps on exact heel-strike!)
	if is_on_floor() and absf(velocity.x) > 35.0:
		_footstep_timer += delta
		if _footstep_timer >= profile.footstep_cadence:
			_footstep_timer -= profile.footstep_cadence
			if _visual_driver != null and not (_visual_driver is ArticulatedVisualDriver):
				var is_heavy := profile.dodge_style == MovementProfile.DodgeStyle.HEAVY_ROLL
				_visual_driver.on_footstep(is_heavy)
	else:
		_footstep_timer = profile.footstep_cadence * 0.55

	# Locomotion state (distinct WALK vs RUN based on speed_ratio)
	var speed_ratio := absf(velocity.x) / maxf(1.0, profile.max_run_speed)
	if wall_sliding:
		_set_state(MoveState.WALL_SLIDE)
	elif not is_on_floor():
		_set_state(MoveState.JUMP if velocity.y < 0.0 else MoveState.FALL)
	elif absf(velocity.x) > 14.0:
		if speed_ratio <= profile.walk_speed_ratio + 0.06:
			_set_state(MoveState.WALK)
		else:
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
	if _combat != null and _combat.is_exhausted:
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


func _update_fall_tracking() -> void:
	var safe_state := (
		is_on_floor()
		or state == MoveState.WALL_CLIMB
		or state == MoveState.CLIMB_IDLE
		or state == MoveState.CLIMB_JUMP
		or state == MoveState.MANTLE
		or state == MoveState.WEB_SWING
		or state == MoveState.WALL_SLIDE
	)
	if safe_state:
		_is_tracking_fall = false
		_fall_start_y = global_position.y
		return
	if velocity.y > 0.0:
		if not _is_tracking_fall:
			_is_tracking_fall = true
			_fall_start_y = global_position.y
		elif global_position.y < _fall_start_y:
			_fall_start_y = global_position.y
	else:
		# Still rising (jump/double-jump) — keep tracking apex highest point
		_is_tracking_fall = false
		_fall_start_y = global_position.y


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

	if grounded and not _was_on_floor:
		var took_fall_damage := false
		if profile.fall_damage_enabled and _is_tracking_fall:
			var fall_height := global_position.y - _fall_start_y
			if fall_height >= profile.fall_damage_min_height:
				var extra_height := maxf(0.0, fall_height - profile.fall_damage_min_height)
				var dmg := profile.fall_damage_amount + (extra_height / 100.0) * profile.fall_damage_per_100px
				if dmg > 0.0 and _combat != null:
					took_fall_damage = _combat.take_fall_damage(dmg)
		_is_tracking_fall = false

		if prev_vy > 80.0 or took_fall_damage:
			var is_heavy := took_fall_damage or (prev_vy >= profile.heavy_landing_threshold)
			if _visual_driver != null:
				_visual_driver.on_land(maxf(prev_vy, 520.0 if took_fall_damage else prev_vy), is_heavy)
			if is_heavy:
				var trauma := maxf(profile.landing_camera_trauma, 0.36 if took_fall_damage else 0.0)
				if trauma > 0.0:
					heavy_landed.emit(trauma)

	_was_on_floor = grounded


func _update_visual_driver() -> void:
	if _visual_driver == null:
		return
	_visual_driver.set_facing(facing)
	var speed_ratio := clampf(absf(velocity.x) / maxf(1.0, profile.max_run_speed), 0.0, 1.5)
	var action_progress := 0.0
	if _is_in_dodge():
		action_progress = clampf(_dodge_elapsed / maxf(0.001, profile.dodge_duration), 0.0, 1.0)
	elif state == MoveState.MANTLE:
		action_progress = clampf(_mantle_timer / maxf(0.001, _mantle_duration), 0.0, 1.0)
	elif state == MoveState.CLIMB_JUMP:
		action_progress = clampf(1.0 - (_climb_jump_timer / maxf(0.001, profile.climb_jump_duration)), 0.0, 1.0)
	_visual_driver.set_motion_state(get_state_name(), speed_ratio, action_progress, velocity)


func _draw() -> void:
	# Render active spider-silk tether during Healer Web Swinging
	if _web_anchor != null and is_instance_valid(_web_anchor):
		var anchor_local := to_local(_web_anchor.global_position)
		draw_line(Vector2(0.0, -36.0), anchor_local, Color(0.86, 0.96, 1.0, 0.92), 2.5, true)
		draw_circle(anchor_local, 5.0, Color(0.54, 0.92, 1.0, 0.95))

	# BotW-inspired Diegetic Radial Stamina Wheel beside character while climbing / using stamina
	if _stamina_wheel_alpha > 0.02 and _combat != null and _combat.stats != null:
		var ratio := _combat.get_stamina_ratio()
		var wheel_center := Vector2(-float(facing) * 28.0, -68.0)
		var outer_r := 11.5
		var a := _stamina_wheel_alpha

		# Dark recessed backing circle
		draw_circle(wheel_center, outer_r + 2.5, Color(0.05, 0.07, 0.11, 0.78 * a))
		draw_arc(wheel_center, outer_r, 0.0, TAU, 28, Color(0.20, 0.24, 0.30, 0.75 * a), 4.2, true)

		# Color transitions: Emerald/Gold (healthy) -> Pulsing Orange-Red (low < 30%) -> Flashing Red (Exhausted)
		var fill_col := Color(0.32, 0.96, 0.54, 0.96 * a)
		if _combat.is_exhausted:
			var flash := 0.55 + 0.45 * sin(_wheel_pulse_time * 16.0)
			fill_col = Color(1.0, 0.22, 0.20, flash * a)
		elif ratio < 0.30:
			var warn := 0.65 + 0.35 * sin(_wheel_pulse_time * 11.0)
			fill_col = Color(1.0, 0.48, 0.18, warn * a)

		if ratio > 0.005:
			var start_ang := -PI * 0.5
			var end_ang := start_ang + TAU * ratio
			draw_arc(wheel_center, outer_r, start_ang, end_ang, 28, fill_col, 4.2, true)

		# Crisp outer rim
		var rim_col := Color(1.0, 0.36, 0.30, 0.90 * a) if _combat.is_exhausted else Color(0.92, 0.98, 1.0, 0.65 * a)
		draw_arc(wheel_center, outer_r + 2.4, 0.0, TAU, 28, rim_col, 1.2, true)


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
