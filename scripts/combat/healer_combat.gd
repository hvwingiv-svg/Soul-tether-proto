class_name HealerCombat
extends Node2D
## Healer's 100% support kit — STRICTLY 0 DAMAGE UNDER ALL CIRCUMSTANCES.
## - X (Tap): Fire homing/aimed HealProjectile toward Muscle
## - X (Hold >= 0.35s): Self-Heal with luminous cyan burst
## - Y: Empower Buff (1.45x Muscle damage for 8s + golden aura line/ring)
## - L1: Spirit Shield / Ward (45 shield HP to Muscle, or Self if holding Down)
## - R1: Stasis / Push Pulse (220px violet knockback + 2.8s slow, STRICTLY 0 DAMAGE)
## - Boss 3 Unlock: Resurrection Channel (locks Healer in place; moving/jumping/dodging cancels immediately)

signal resurrect_started()
signal resurrect_canceled()
signal resurrect_completed(revived_body: Node2D)
signal skill_cast(skill_name: StringName)

const SELF_HEAL_HOLD_SECONDS := 0.35
const DIRECT_HEAL_MANA := 18.0
const SELF_HEAL_MANA := 22.0
const HEAL_BASE_COOLDOWN := 0.65

const EMPOWER_MANA := 24.0
const EMPOWER_COOLDOWN_MAX := 6.0
const EMPOWER_MULTIPLIER := 1.45
const EMPOWER_DURATION := 8.0

const SHIELD_MANA := 22.0
const SHIELD_COOLDOWN_MAX := 5.0
const SHIELD_BASE_AMOUNT := 45.0

const STASIS_MANA := 20.0
const STASIS_COOLDOWN_MAX := 4.5
const STASIS_RADIUS := 220.0
const STASIS_SLOW_DURATION := 2.8

@export var resurrection_unlocked: bool = false
@export_range(0.5, 6.0, 0.1) var resurrect_channel_seconds: float = 2.2
@export_range(1.0, 12.0, 0.5) var resurrect_bleedout_seconds: float = 5.0

var muscle_target: CharacterController = null
var is_channeling_resurrect: bool = false
var channel_progress: float = 0.0

var heal_cooldown: float = 0.0
var empower_cooldown: float = 0.0
var shield_cooldown: float = 0.0
var stasis_cooldown: float = 0.0

var _controller: CharacterController = null
var _combat: CombatComponent = null
var _muscle_combat: CombatComponent = null

var _x_hold_time: float = 0.0
var _x_holding: bool = false
var _x_self_heal_fired: bool = false
var _channel_elapsed: float = 0.0

# Procedural VFX timers
var _self_heal_vfx_timer: float = 0.0
var _empower_vfx_timer: float = 0.0
var _shield_vfx_timer: float = 0.0
var _shield_vfx_on_self: bool = false
var _stasis_vfx_timer: float = 0.0
var _resurrect_burst_timer: float = 0.0
var _vfx_time: float = 0.0


func _ready() -> void:
	_controller = get_parent() as CharacterController
	_combat = _find_combat_component(get_parent())
	z_index = 26


func bind_partner(muscle: CharacterController) -> void:
	muscle_target = muscle
	_muscle_combat = _find_combat_component(muscle)


func _physics_process(delta: float) -> void:
	if _controller == null:
		_controller = get_parent() as CharacterController
	if _combat == null:
		_combat = _find_combat_component(get_parent())
	if muscle_target != null and _muscle_combat == null:
		_muscle_combat = _find_combat_component(muscle_target)
	if _controller == null or _combat == null:
		return

	_vfx_time += delta
	heal_cooldown = maxf(0.0, heal_cooldown - delta)
	empower_cooldown = maxf(0.0, empower_cooldown - delta)
	shield_cooldown = maxf(0.0, shield_cooldown - delta)
	stasis_cooldown = maxf(0.0, stasis_cooldown - delta)

	_self_heal_vfx_timer = maxf(0.0, _self_heal_vfx_timer - delta)
	_empower_vfx_timer = maxf(0.0, _empower_vfx_timer - delta)
	_shield_vfx_timer = maxf(0.0, _shield_vfx_timer - delta)
	_stasis_vfx_timer = maxf(0.0, _stasis_vfx_timer - delta)
	_resurrect_burst_timer = maxf(0.0, _resurrect_burst_timer - delta)

	if _combat.is_downed:
		if is_channeling_resurrect:
			_cancel_resurrect_channel(false)
		_reset_x_hold()
		queue_redraw()
		return

	if _can_read_player_input():
		_handle_player_input(delta)
	else:
		if is_channeling_resurrect:
			_cancel_resurrect_channel(false)
		_reset_x_hold()

	queue_redraw()


func _can_read_player_input() -> bool:
	if InputManager.is_edit_ui_mode:
		return false
	if _controller.control_mode == CharacterController.ControlMode.STANDBY:
		return false
	if _controller.control_mode == CharacterController.ControlMode.AI_COMPANION:
		return false
	return true


func _handle_player_input(delta: float) -> void:
	var prefix := "p1_" if _controller.control_mode == CharacterController.ControlMode.PLAYER_1 else "p2_"

	var move_vec := _read_move_vector(prefix)
	var jump_pressed := _is_action_just_pressed_safe(prefix + "jump")
	var dodge_pressed := _is_action_just_pressed_safe(prefix + "dodge")

	var x_just_pressed := _is_action_just_pressed_safe(prefix + "action_x")
	var x_held := _is_action_pressed_safe(prefix + "action_x")
	var x_just_released := _is_action_just_released_safe(prefix + "action_x")
	var y_just_pressed := _is_action_just_pressed_safe(prefix + "action_y")
	var y_held := _is_action_pressed_safe(prefix + "action_y")
	var l1_just_pressed := _is_action_just_pressed_safe(prefix + "aux_1")
	var r1_just_pressed := _is_action_just_pressed_safe(prefix + "aux_2")

	# --- Boss 3 Resurrection Channel ---
	var muscle_is_downed := (
		resurrection_unlocked
		and muscle_target != null
		and is_instance_valid(muscle_target)
		and _muscle_combat != null
		and _muscle_combat.is_downed
	)

	if is_channeling_resurrect:
		if not muscle_is_downed or move_vec.length() > 0.15 or jump_pressed or dodge_pressed:
			_cancel_resurrect_channel(muscle_is_downed)
			return
		# Lock Healer in place while channeling
		_controller.movement_locked = true
		_controller.velocity.x = 0.0
		_channel_elapsed += delta
		channel_progress = clampf(_channel_elapsed / maxf(0.1, resurrect_channel_seconds), 0.0, 1.0)
		if channel_progress >= 1.0:
			is_channeling_resurrect = false
			channel_progress = 0.0
			_channel_elapsed = 0.0
			_controller.movement_locked = false
			_resurrect_burst_timer = 0.65
			_muscle_combat.revive(0.6)
			var vfx := _get_vfx_manager()
			if vfx != null:
				vfx.call("spawn_resurrect_pillar", muscle_target.global_position, 1.15)
			resurrect_completed.emit(muscle_target)
		return

	if muscle_is_downed and move_vec.length() <= 0.15 and not jump_pressed and not dodge_pressed:
		if x_just_pressed or x_held or y_just_pressed or y_held:
			is_channeling_resurrect = true
			_channel_elapsed = 0.0
			channel_progress = 0.0
			_controller.movement_locked = true
			_controller.velocity.x = 0.0
			_reset_x_hold()
			_spawn_status_text("CHANNELING RESURRECT...", Color(1.0, 0.90, 0.44, 1.0), 15)
			resurrect_started.emit()
			return

	# --- X: Tap for Direct Heal Projectile / Hold >= 0.35s for Self-Heal ---
	if x_just_pressed:
		_x_holding = true
		_x_hold_time = 0.0
		_x_self_heal_fired = false

	if _x_holding and x_held:
		_x_hold_time += delta
		if _x_hold_time >= SELF_HEAL_HOLD_SECONDS and not _x_self_heal_fired:
			_x_self_heal_fired = true
			_cast_self_heal()

	if _x_holding and (x_just_released or not x_held):
		if not _x_self_heal_fired:
			_cast_direct_heal_projectile()
		_reset_x_hold()

	# --- Y: Empower Buff ---
	if y_just_pressed:
		_cast_empower_buff()

	# --- L1: Spirit Shield / Ward (Self if holding Down, otherwise Muscle) ---
	if l1_just_pressed:
		var target_self := move_vec.y > 0.5 or muscle_target == null
		_cast_spirit_shield(target_self)

	# --- R1: Stasis / Push Pulse (STRICTLY 0 DAMAGE) ---
	if r1_just_pressed:
		_cast_stasis_push()


func _cast_direct_heal_projectile() -> void:
	if heal_cooldown > 0.0:
		return
	if not _combat.consume_mana(DIRECT_HEAL_MANA):
		_spawn_status_text("LOW MANA", Color(0.48, 0.76, 1.0, 1.0), 13)
		return

	var cast_origin := _controller.global_position + Vector2(0.0, -26.0)
	var aim_dir := _resolve_heal_aim_direction(cast_origin)
	var heal_amt := 34.0 * _combat.stats.get_heal_multiplier()

	var proj := HealProjectile.new()
	var host := get_tree().current_scene if get_tree() != null else _controller.get_parent()
	if host != null:
		host.add_child(proj)
		proj.setup(cast_origin, muscle_target, aim_dir, heal_amt)

	var vfx := _get_vfx_manager()
	if vfx != null:
		vfx.call("spawn_heal_bloom", cast_origin, 0.72)

	heal_cooldown = HEAL_BASE_COOLDOWN * _combat.stats.get_cooldown_scale()
	skill_cast.emit(&"direct_heal")


func _cast_self_heal() -> void:
	if heal_cooldown > 0.0:
		return
	if not _combat.consume_mana(SELF_HEAL_MANA):
		_spawn_status_text("LOW MANA", Color(0.48, 0.76, 1.0, 1.0), 13)
		return

	var heal_amt := 32.0 * _combat.stats.get_heal_multiplier()
	_combat.receive_heal(heal_amt, &"healer")
	_self_heal_vfx_timer = 0.45
	var vfx := _get_vfx_manager()
	if vfx != null:
		vfx.call("spawn_heal_bloom", _controller.global_position + Vector2(0.0, -24.0), 1.05)
	heal_cooldown = HEAL_BASE_COOLDOWN * _combat.stats.get_cooldown_scale()
	skill_cast.emit(&"self_heal")


func _cast_empower_buff() -> void:
	if empower_cooldown > 0.0:
		return
	if _muscle_combat == null or _muscle_combat.is_downed:
		return
	if not _combat.consume_mana(EMPOWER_MANA):
		_spawn_status_text("LOW MANA", Color(0.48, 0.76, 1.0, 1.0), 13)
		return

	var spirit_bonus := maxf(0.0, (_combat.stats.get_heal_multiplier() - 1.0) * 0.25)
	var mult := EMPOWER_MULTIPLIER + spirit_bonus
	_muscle_combat.receive_empower(mult, EMPOWER_DURATION, &"healer")
	_empower_vfx_timer = 0.65
	var vfx := _get_vfx_manager()
	if vfx != null and muscle_target != null and is_instance_valid(muscle_target):
		vfx.call("spawn_empower_burst", muscle_target.global_position + Vector2(0.0, -28.0), 1.05)
	empower_cooldown = EMPOWER_COOLDOWN_MAX * _combat.stats.get_cooldown_scale()
	skill_cast.emit(&"empower")


func _cast_spirit_shield(target_self: bool) -> void:
	if shield_cooldown > 0.0:
		return
	var recipient := _combat if target_self else _muscle_combat
	if recipient == null or recipient.is_downed:
		recipient = _combat
		target_self = true
	if not _combat.consume_mana(SHIELD_MANA):
		_spawn_status_text("LOW MANA", Color(0.48, 0.76, 1.0, 1.0), 13)
		return

	var shield_amt := SHIELD_BASE_AMOUNT * _combat.stats.get_heal_multiplier()
	recipient.receive_shield(shield_amt, &"healer")
	_shield_vfx_on_self = target_self
	_shield_vfx_timer = 0.55
	var vfx := _get_vfx_manager()
	if vfx != null:
		var shield_pos := _controller.global_position + Vector2(0.0, -24.0)
		if not target_self and muscle_target != null and is_instance_valid(muscle_target):
			shield_pos = muscle_target.global_position + Vector2(0.0, -32.0)
		vfx.call("spawn_shield_snap", shield_pos, 1.05)
	shield_cooldown = SHIELD_COOLDOWN_MAX * _combat.stats.get_cooldown_scale()
	skill_cast.emit(&"spirit_shield")


func _cast_stasis_push() -> void:
	if stasis_cooldown > 0.0:
		return
	if not _combat.consume_mana(STASIS_MANA):
		_spawn_status_text("LOW MANA", Color(0.48, 0.76, 1.0, 1.0), 13)
		return

	_stasis_vfx_timer = 0.45
	stasis_cooldown = STASIS_COOLDOWN_MAX * _combat.stats.get_cooldown_scale()

	# Strictly 0 damage defensive knockback + 2.8s slow
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Node2D
		if enemy == null or not is_instance_valid(enemy):
			continue
		var offset := enemy.global_position - _controller.global_position
		if offset.length() <= STASIS_RADIUS:
			var away := offset.normalized() if offset.length() > 4.0 else Vector2(float(_controller.facing), -0.35).normalized()
			var impulse := Vector2(away.x * 420.0, minf(away.y * 200.0, -120.0))
			if enemy.has_method("apply_stasis_push"):
				enemy.call("apply_stasis_push", impulse, STASIS_SLOW_DURATION)

	var vfx := _get_vfx_manager()
	if vfx != null:
		vfx.call("spawn_stasis_wave", _controller.global_position + Vector2(0.0, -24.0), 1.0)
	_spawn_status_text("STASIS PULSE", Color(0.76, 0.56, 1.0, 1.0), 15)
	skill_cast.emit(&"stasis_push")


func _cancel_resurrect_channel(show_popup: bool) -> void:
	is_channeling_resurrect = false
	channel_progress = 0.0
	_channel_elapsed = 0.0
	if _controller != null:
		_controller.movement_locked = false
	if show_popup:
		_spawn_status_text("CHANNEL CANCELED", Color(1.0, 0.58, 0.38, 1.0), 14)
	resurrect_canceled.emit()


func _resolve_heal_aim_direction(cast_origin: Vector2) -> Vector2:
	if _controller.control_mode == CharacterController.ControlMode.PLAYER_1:
		if InputManager.touch_aim_vector.length() > 0.25:
			return InputManager.touch_aim_vector.normalized()
	if muscle_target != null and is_instance_valid(muscle_target):
		var target_pos := muscle_target.get_tether_anchor_global_position()
		var delta_vec := target_pos - cast_origin
		if delta_vec.length() > 2.0:
			return delta_vec.normalized()
	return Vector2(float(_controller.facing), 0.0)


func _read_move_vector(prefix: String) -> Vector2:
	var mx := 0.0
	var my := 0.0
	if InputMap.has_action(prefix + "move_left") and InputMap.has_action(prefix + "move_right"):
		mx = Input.get_axis(prefix + "move_left", prefix + "move_right")
	if InputMap.has_action(prefix + "move_up") and InputMap.has_action(prefix + "move_down"):
		my = Input.get_axis(prefix + "move_up", prefix + "move_down")
	if _controller.control_mode == CharacterController.ControlMode.PLAYER_1:
		var touch_vec := InputManager.touch_move_vector
		if absf(touch_vec.x) > absf(mx):
			mx = touch_vec.x
		if absf(touch_vec.y) > absf(my):
			my = touch_vec.y
	return Vector2(clampf(mx, -1.0, 1.0), clampf(my, -1.0, 1.0))


func _reset_x_hold() -> void:
	_x_holding = false
	_x_hold_time = 0.0
	_x_self_heal_fired = false


func _find_combat_component(node: Node) -> CombatComponent:
	if node == null:
		return null
	var direct := node.get_node_or_null("CombatComponent") as CombatComponent
	if direct != null:
		return direct
	for child in node.get_children():
		if child is CombatComponent:
			return child as CombatComponent
	return null


func _spawn_status_text(text: String, color: Color, font_size: int) -> void:
	var host := get_tree().current_scene if get_tree() != null else get_parent()
	if host != null and _controller != null:
		FloatingText.spawn(host, _controller.global_position + Vector2(0.0, -56.0), text, color, font_size)


func _get_vfx_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/VfxManager")


func _is_action_just_pressed_safe(action_name: StringName) -> bool:
	return InputMap.has_action(action_name) and Input.is_action_just_pressed(action_name)


func _is_action_pressed_safe(action_name: StringName) -> bool:
	return InputMap.has_action(action_name) and Input.is_action_pressed(action_name)


func _is_action_just_released_safe(action_name: StringName) -> bool:
	return InputMap.has_action(action_name) and Input.is_action_just_released(action_name)


func _draw() -> void:
	var center := Vector2(0.0, -24.0)

	# 1. Persistent Spirit Ward dome on Healer when shielded
	if _combat != null and _combat.shield_hp > 0.0:
		draw_circle(center, 29.0, Color(0.38, 0.92, 1.0, 0.14))
		draw_arc(center, 29.0, 0.0, TAU, 28, Color(0.48, 0.96, 1.0, 0.72), 2.2, true)

	# 2. Hold-to-Self-Heal subtle charge ring around Healer
	if _x_holding and not _x_self_heal_fired and _x_hold_time > 0.06:
		var ratio := clampf(_x_hold_time / SELF_HEAL_HOLD_SECONDS, 0.0, 1.0)
		draw_arc(center, 26.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 24, Color(0.32, 1.0, 0.78, 0.90), 3.0, true)

	# 3. Self-Heal cyan burst VFX
	if _self_heal_vfx_timer > 0.0:
		var t := 1.0 - clampf(_self_heal_vfx_timer / 0.45, 0.0, 1.0)
		var r := lerpf(14.0, 56.0, t)
		var alpha := (1.0 - t) * 0.88
		draw_circle(center, r * 0.65, Color(0.28, 0.98, 0.76, alpha * 0.25))
		draw_arc(center, r, 0.0, TAU, 32, Color(0.36, 1.0, 0.80, alpha), 4.0 * (1.0 - t * 0.5), true)

	# 4. Empower golden aura beam + ring toward Muscle
	if _empower_vfx_timer > 0.0 and muscle_target != null and is_instance_valid(muscle_target):
		var alpha := clampf(_empower_vfx_timer / 0.65, 0.0, 1.0)
		var target_local := to_local(muscle_target.get_tether_anchor_global_position())
		draw_line(center, target_local, Color(1.0, 0.84, 0.26, alpha * 0.75), 6.0 * alpha, true)
		draw_line(center, target_local, Color(1.0, 0.98, 0.82, alpha * 0.95), 2.2, true)
		draw_arc(target_local, lerpf(24.0, 56.0, 1.0 - alpha), 0.0, TAU, 32, Color(1.0, 0.84, 0.30, alpha * 0.85), 3.5, true)

	# 5. Spirit Shield cast ring
	if _shield_vfx_timer > 0.0:
		var alpha := clampf(_shield_vfx_timer / 0.55, 0.0, 1.0)
		var ring_center := center
		if not _shield_vfx_on_self and muscle_target != null and is_instance_valid(muscle_target):
			ring_center = to_local(muscle_target.get_tether_anchor_global_position())
			draw_line(center, ring_center, Color(0.40, 0.94, 1.0, alpha * 0.55), 3.0, true)
		draw_arc(ring_center, lerpf(20.0, 52.0, 1.0 - alpha), 0.0, TAU, 32, Color(0.45, 0.96, 1.0, alpha * 0.90), 4.0, true)

	# 6. Stasis / Push Pulse luminous violet ring (220px)
	if _stasis_vfx_timer > 0.0:
		var progress := 1.0 - clampf(_stasis_vfx_timer / 0.45, 0.0, 1.0)
		var ring_r := lerpf(18.0, STASIS_RADIUS, 1.0 - pow(1.0 - progress, 2.0))
		var alpha := (1.0 - progress) * 0.88
		draw_circle(center, ring_r * 0.96, Color(0.64, 0.42, 1.0, alpha * 0.10))
		draw_arc(center, ring_r, 0.0, TAU, 44, Color(0.76, 0.54, 1.0, alpha), 5.5 * (1.0 - progress * 0.5), true)
		draw_arc(center, ring_r * 0.78, 0.0, TAU, 36, Color(0.55, 0.86, 1.0, alpha * 0.65), 2.5, true)

	# 7. Boss 3 Resurrection Channeling Circles (Healer & Downed Muscle)
	if is_channeling_resurrect:
		var pulse := 1.0 + sin(_vfx_time * 10.0) * 0.06
		# Healer ritual ring
		draw_circle(center, 36.0 * pulse, Color(1.0, 0.86, 0.36, 0.14))
		draw_arc(center, 36.0 * pulse, 0.0, TAU, 36, Color(0.42, 0.96, 1.0, 0.75), 2.5, true)
		draw_arc(center, 42.0, -PI * 0.5, -PI * 0.5 + TAU * channel_progress, 40, Color(1.0, 0.88, 0.32, 0.98), 5.0, true)

		# Tethered resurrection circle around Muscle
		if muscle_target != null and is_instance_valid(muscle_target):
			var m_local := to_local(muscle_target.global_position + Vector2(0.0, -24.0))
			draw_line(center, m_local, Color(1.0, 0.90, 0.42, 0.65), 3.0, true)
			draw_circle(m_local, 40.0 * pulse, Color(0.42, 0.98, 0.86, 0.16))
			draw_arc(m_local, 44.0, -PI * 0.5, -PI * 0.5 + TAU * channel_progress, 40, Color(1.0, 0.88, 0.34, 0.96), 5.0, true)
			draw_arc(m_local, 34.0 * pulse, 0.0, TAU, 32, Color(0.46, 0.98, 0.92, 0.80), 2.5, true)

	# 8. Resurrection completion burst
	if _resurrect_burst_timer > 0.0 and muscle_target != null and is_instance_valid(muscle_target):
		var t := 1.0 - clampf(_resurrect_burst_timer / 0.65, 0.0, 1.0)
		var m_local := to_local(muscle_target.global_position + Vector2(0.0, -28.0))
		var alpha := (1.0 - t) * 0.92
		draw_arc(m_local, lerpf(20.0, 96.0, t), 0.0, TAU, 40, Color(1.0, 0.90, 0.42, alpha), 6.0 * (1.0 - t * 0.5), true)
		draw_arc(m_local, lerpf(12.0, 74.0, t), 0.0, TAU, 36, Color(0.45, 1.0, 0.86, alpha), 3.5, true)
