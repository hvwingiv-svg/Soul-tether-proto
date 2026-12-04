class_name CompanionAI
extends Node
## Lightweight platformer follow-AI for solo testing.
## Feeds virtual inputs into whichever CharacterController is currently in AI_COMPANION mode,
## so the AI obeys the exact same weight, jump arc, and dodge physics as a human player.

@export var follow_deadzone_x: float = 84.0
@export var catchup_dodge_distance_x: float = 340.0
@export var jump_height_trigger: float = 48.0
@export var drop_height_trigger: float = 64.0
@export var rescue_distance: float = 920.0
@export var rescue_stuck_time: float = 3.2

var enabled: bool = true
var leader: CharacterController = null
var follower: CharacterController = null

var _jump_hold_timer: float = 0.0
var _decision_cooldown: float = 0.0
var _stuck_timer: float = 0.0


func configure(active_leader: CharacterController, active_follower: CharacterController, is_enabled: bool) -> void:
	leader = active_leader
	follower = active_follower
	enabled = is_enabled
	_stuck_timer = 0.0


func _physics_process(delta: float) -> void:
	if not enabled or leader == null or follower == null:
		return
	if follower.control_mode != CharacterController.ControlMode.AI_COMPANION:
		return

	_decision_cooldown = maxf(0.0, _decision_cooldown - delta)

	var to_leader := leader.global_position - follower.global_position
	var dist := to_leader.length()
	var abs_dx := absf(to_leader.x)

	# Anti-stuck safeguard so solo testing never leaves your partner stranded
	if dist > rescue_distance:
		_stuck_timer += delta
		if _stuck_timer >= rescue_stuck_time:
			_stuck_timer = 0.0
			follower.reset_to_position(leader.global_position + Vector2(-42.0 * leader.facing, -16.0))
			return
	else:
		_stuck_timer = maxf(0.0, _stuck_timer - delta * 2.0)

	var move_x := 0.0
	var move_y := 0.0
	var jump_pressed := false
	var jump_released := false
	var dodge_pressed := false

	# Horizontal follow with a comfortable buffer band
	if abs_dx > follow_deadzone_x:
		move_x = signf(to_leader.x)

	# Drop through one-way platforms when leader is well below
	if to_leader.y > drop_height_trigger and follower.is_on_floor() and _decision_cooldown <= 0.0:
		move_y = 1.0
		jump_pressed = true
		_decision_cooldown = 0.35
	else:
		# Jump over walls, gaps, or up toward a higher leader
		var needs_wall_jump := follower.is_on_floor() and follower.is_on_wall() and absf(move_x) > 0.1
		var needs_gap_jump := follower.is_on_floor() and absf(move_x) > 0.1 and not _has_ground_ahead(follower, int(signf(move_x)))
		var needs_climb_jump := follower.is_on_floor() and to_leader.y < -jump_height_trigger and abs_dx < 260.0 and _decision_cooldown <= 0.0

		if needs_wall_jump or needs_gap_jump or needs_climb_jump:
			jump_pressed = true
			_jump_hold_timer = 0.24
			_decision_cooldown = 0.32

	# Air-dash or catch-up dodge when crossing wide gaps or lagging far behind
	if abs_dx > catchup_dodge_distance_x and _decision_cooldown <= 0.0:
		if follower.is_on_floor() or (follower.profile != null and follower.profile.can_air_dodge and follower.velocity.y > -40.0):
			dodge_pressed = true
			_decision_cooldown = 0.55

	var jump_held := _jump_hold_timer > 0.0
	if _jump_hold_timer > 0.0:
		_jump_hold_timer -= delta
		if _jump_hold_timer <= 0.0:
			jump_released = true

	follower.set_ai_input(move_x, move_y, jump_pressed, jump_held, jump_released, dodge_pressed)


func _has_ground_ahead(body: CharacterController, dir: int) -> bool:
	var space_state := body.get_world_2d().direct_space_state
	var origin := body.global_position + Vector2(26.0 * float(dir), -8.0)
	var target := origin + Vector2(0.0, 56.0)
	var query := PhysicsRayQueryParameters2D.create(origin, target, 3) # World (1) | OneWayPlatform (2)
	query.exclude = [body.get_rid()]
	var hit := space_state.intersect_ray(query)
	return not hit.is_empty()
