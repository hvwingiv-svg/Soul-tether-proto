class_name MuscleCombat
extends Node2D
## Muscle's deliberate Souls-like combat kit:
## - X: 3-hit melee combo (stamina, steel/amber slash arc, Layer 4 Enemy hits)
## - Y: Heavy / Charged Smash (high poise damage + smashes BreakableWall on Layer 1)
## - L1: Hold to Guard + 0.22s Timed Parry window
## - R1: Taunt / Battle Cry (360px crimson shockwave pulling enemy aggro)
## Enforces Muscle's core GDD identity: 100% offense & tanking, 0% self-heal/self-buff.

signal attack_started(attack_name: StringName, is_heavy: bool)
signal taunt_triggered(origin: Vector2, radius: float)

enum AttackPhase {
	NONE,
	WINDUP,
	ACTIVE,
	RECOVERY,
}

const LAYER_WORLD_MASK := 1
const LAYER_ENEMY_MASK := 8
const PARRY_WINDOW_SECONDS := 0.22
const TAUNT_RADIUS := 360.0
const TAUNT_DURATION := 6.0
const TAUNT_COOLDOWN_MAX := 5.0
const COMBO_RESET_WINDOW := 0.58

const LIGHT_DAMAGES: Array[float] = [22.0, 26.0, 38.0]
const LIGHT_STAMINA: Array[float] = [14.0, 16.0, 22.0]
const LIGHT_WINDUPS: Array[float] = [0.09, 0.09, 0.13]
const LIGHT_ACTIVES: Array[float] = [0.12, 0.12, 0.14]
const LIGHT_RECOVERIES: Array[float] = [0.16, 0.17, 0.24]

const HEAVY_DAMAGE := 58.0
const HEAVY_STAMINA := 32.0
const HEAVY_WINDUP := 0.26
const HEAVY_ACTIVE := 0.15
const HEAVY_RECOVERY := 0.30
const DODGE_STAMINA := 18.0

var combo_step: int = 0
var taunt_cooldown: float = 0.0
var is_attacking: bool = false

var _controller: CharacterController = null
var _combat: CombatComponent = null

var _phase: AttackPhase = AttackPhase.NONE
var _phase_timer: float = 0.0
var _combo_reset_timer: float = 0.0
var _active_is_heavy: bool = false
var _active_combo_index: int = 0
var _swing_dir: Vector2 = Vector2.RIGHT
var _hit_instance_ids: Dictionary = {}

# Procedural VFX timers
var _slash_vfx_timer: float = 0.0
var _slash_vfx_duration: float = 0.22
var _slash_vfx_heavy: bool = false
var _slash_vfx_step: int = 0
var _slash_vfx_dir: Vector2 = Vector2.RIGHT

var _taunt_vfx_timer: float = 0.0
var _taunt_vfx_duration: float = 0.45
var _aura_time: float = 0.0


func _ready() -> void:
	_controller = get_parent() as CharacterController
	_combat = _find_sibling_combat()
	if _controller != null and not _controller.dodged.is_connected(_on_controller_dodged):
		_controller.dodged.connect(_on_controller_dodged)
	if _combat != null and not _combat.parry_succeeded.is_connected(_on_parry_succeeded):
		_combat.parry_succeeded.connect(_on_parry_succeeded)
	z_index = 25


func _physics_process(delta: float) -> void:
	if _controller == null:
		_controller = get_parent() as CharacterController
		if _controller != null and not _controller.dodged.is_connected(_on_controller_dodged):
			_controller.dodged.connect(_on_controller_dodged)
	if _combat == null:
		_combat = _find_sibling_combat()
		if _combat != null and not _combat.parry_succeeded.is_connected(_on_parry_succeeded):
			_combat.parry_succeeded.connect(_on_parry_succeeded)
	if _controller == null or _combat == null:
		return

	_aura_time += delta
	taunt_cooldown = maxf(0.0, taunt_cooldown - delta)
	_slash_vfx_timer = maxf(0.0, _slash_vfx_timer - delta)
	_taunt_vfx_timer = maxf(0.0, _taunt_vfx_timer - delta)

	if _combo_reset_timer > 0.0 and _phase == AttackPhase.NONE:
		_combo_reset_timer = maxf(0.0, _combo_reset_timer - delta)
		if _combo_reset_timer <= 0.0:
			combo_step = 0

	if _combat.is_downed:
		_cancel_combat_states()
		queue_redraw()
		return

	# Process active swing phases
	if _phase != AttackPhase.NONE:
		_process_attack_phase(delta)

	# Process player inputs only when actively controlled
	if _can_read_player_input():
		_handle_player_input()
	else:
		_combat.is_guarding = false

	queue_redraw()


func _can_read_player_input() -> bool:
	if InputManager.is_edit_ui_mode:
		return false
	if _controller.control_mode == CharacterController.ControlMode.STANDBY:
		return false
	if _controller.control_mode == CharacterController.ControlMode.AI_COMPANION:
		return false
	return true


func _handle_player_input() -> void:
	var prefix := "p1_" if _controller.control_mode == CharacterController.ControlMode.PLAYER_1 else "p2_"

	var press_x := _is_action_just_pressed_safe(prefix + "action_x")
	var press_y := _is_action_just_pressed_safe(prefix + "action_y")
	var press_guard := _is_action_just_pressed_safe(prefix + "aux_1")
	var hold_guard := _is_action_pressed_safe(prefix + "aux_1")
	var press_taunt := _is_action_just_pressed_safe(prefix + "aux_2")

	# R1: Taunt / Battle Cry
	if press_taunt and taunt_cooldown <= 0.0:
		_execute_taunt()

	# L1: Hold to Guard + Initial 0.22s Timed Parry
	if _phase == AttackPhase.NONE:
		if press_guard and _combat.current_stamina >= 6.0:
			_combat.is_guarding = true
			_combat.parry_window_timer = PARRY_WINDOW_SECONDS
		elif hold_guard and _combat.current_stamina > 1.0:
			_combat.is_guarding = true
			_controller.velocity.x *= 0.72
		else:
			_combat.is_guarding = false
	else:
		_combat.is_guarding = false

	# Attacks cannot start while already mid-swing or dodging
	if _phase != AttackPhase.NONE:
		return
	if _controller.is_invulnerable:
		return

	if press_y:
		_try_start_heavy_attack()
	elif press_x:
		_try_start_light_attack()


func _try_start_light_attack() -> void:
	var step := clampi(combo_step, 0, 2)
	var cost := LIGHT_STAMINA[step]
	if not _combat.consume_stamina(cost):
		_spawn_out_of_stamina()
		return

	_combat.is_guarding = false
	_active_is_heavy = false
	_active_combo_index = step
	_swing_dir = _resolve_aim_direction()
	_hit_instance_ids.clear()
	_phase = AttackPhase.WINDUP
	_phase_timer = LIGHT_WINDUPS[step]
	is_attacking = true

	# Deliberate forward step commitment
	_controller.velocity.x = _swing_dir.x * (115.0 if step < 2 else 165.0)

	combo_step = (step + 1) % 3
	_combo_reset_timer = COMBO_RESET_WINDOW
	attack_started.emit(&"light_%d" % (step + 1), false)


func _try_start_heavy_attack() -> void:
	if not _combat.consume_stamina(HEAVY_STAMINA):
		_spawn_out_of_stamina()
		return

	_combat.is_guarding = false
	_active_is_heavy = true
	_active_combo_index = 2
	_swing_dir = _resolve_aim_direction()
	_hit_instance_ids.clear()
	_phase = AttackPhase.WINDUP
	_phase_timer = HEAVY_WINDUP
	is_attacking = true
	combo_step = 0
	_combo_reset_timer = 0.0

	# Heavy stance momentum
	_controller.velocity.x = _swing_dir.x * 75.0
	attack_started.emit(&"heavy_smash", true)


func _process_attack_phase(delta: float) -> void:
	_phase_timer -= delta
	match _phase:
		AttackPhase.WINDUP:
			if _phase_timer <= 0.0:
				_phase = AttackPhase.ACTIVE
				_phase_timer = HEAVY_ACTIVE if _active_is_heavy else LIGHT_ACTIVES[_active_combo_index]
				_slash_vfx_duration = 0.28 if _active_is_heavy else 0.20
				_slash_vfx_timer = _slash_vfx_duration
				_slash_vfx_heavy = _active_is_heavy
				_slash_vfx_step = _active_combo_index
				_slash_vfx_dir = _swing_dir
				if _active_is_heavy:
					_controller.velocity.x = _swing_dir.x * 190.0
					var vfx := _get_vfx_manager()
					if vfx != null:
						vfx.call("spawn_heavy_explosion", _controller.global_position + Vector2(0.0, -28.0) + _swing_dir * 66.0, 0.85)
				_perform_melee_hit_query()
		AttackPhase.ACTIVE:
			_perform_melee_hit_query()
			if _phase_timer <= 0.0:
				_phase = AttackPhase.RECOVERY
				_phase_timer = HEAVY_RECOVERY if _active_is_heavy else LIGHT_RECOVERIES[_active_combo_index]
		AttackPhase.RECOVERY:
			if _phase_timer <= 0.0:
				_phase = AttackPhase.NONE
				is_attacking = false
				_hit_instance_ids.clear()


func _perform_melee_hit_query() -> void:
	var space_state := get_world_2d().direct_space_state
	if space_state == null:
		return

	var reach := 76.0 if _active_is_heavy else (58.0 + float(_active_combo_index) * 6.0)
	var radius := 46.0 if _active_is_heavy else (34.0 + float(_active_combo_index) * 4.0)
	var hit_origin := _controller.global_position + Vector2(0.0, -32.0) + _swing_dir * reach

	var shape := CircleShape2D.new()
	shape.radius = radius

	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, hit_origin)
	query.collision_mask = LAYER_ENEMY_MASK
	query.collide_with_areas = true
	query.collide_with_bodies = true

	var base_dmg := HEAVY_DAMAGE if _active_is_heavy else LIGHT_DAMAGES[_active_combo_index]
	var total_dmg := base_dmg * _combat.stats.get_damage_multiplier() * _combat.empower_multiplier
	var kb_x := _swing_dir.x * (360.0 if _active_is_heavy else (175.0 + float(_active_combo_index) * 55.0))
	var kb_y := -170.0 if _active_is_heavy else (-70.0 if _active_combo_index < 2 else -125.0)
	var knockback := Vector2(kb_x, kb_y)

	var results := space_state.intersect_shape(query, 16)
	for hit in results:
		var collider := hit.get("collider") as Node
		if collider == null or collider == _controller:
			continue
		var target := _resolve_damage_target(collider)
		if target == null or target == _controller:
			continue
		var tid := target.get_instance_id()
		if _hit_instance_ids.has(tid):
			continue
		_hit_instance_ids[tid] = true
		_apply_damage_to_target(target, total_dmg, knockback, _active_is_heavy)

	# Check BreakableWall nodes on Layer 1 (World): Heavy smashes, Light notifies player to use Heavy (Y)
	var wall_query := PhysicsShapeQueryParameters2D.new()
	wall_query.shape = shape
	wall_query.transform = Transform2D(0.0, hit_origin)
	wall_query.collision_mask = LAYER_WORLD_MASK
	wall_query.collide_with_areas = true
	wall_query.collide_with_bodies = true
	var wall_hits := space_state.intersect_shape(wall_query, 12)
	for w_hit in wall_hits:
		var w_col := w_hit.get("collider") as Node
		if w_col == null:
			continue
		var wall_node := _resolve_wall_target(w_col)
		if wall_node == null:
			continue
		var wid := wall_node.get_instance_id()
		if _hit_instance_ids.has(wid):
			continue
		_hit_instance_ids[wid] = true
		if _active_is_heavy and wall_node.has_method("try_heavy_smash"):
			_invoke_heavy_smash(wall_node)
		elif not _active_is_heavy and wall_node.has_method("notify_light_hit"):
			_invoke_light_wall_hit(wall_node)


func _execute_taunt() -> void:
	taunt_cooldown = TAUNT_COOLDOWN_MAX
	_taunt_vfx_timer = _taunt_vfx_duration
	var origin := _controller.global_position + Vector2(0.0, -32.0)

	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Node2D
		if enemy == null or not is_instance_valid(enemy):
			continue
		if enemy.global_position.distance_to(_controller.global_position) <= TAUNT_RADIUS:
			if enemy.has_method("apply_taunt"):
				enemy.call("apply_taunt", _controller, TAUNT_DURATION)

	var vfx := _get_vfx_manager()
	if vfx != null:
		vfx.call("spawn_taunt_wave", origin, 1.0)
	var host := get_tree().current_scene if get_tree() != null else get_parent()
	if host != null:
		FloatingText.spawn(host, _controller.global_position + Vector2(0.0, -72.0), "TAUNT!", Color(1.0, 0.36, 0.28, 1.0), 18)
	taunt_triggered.emit(origin, TAUNT_RADIUS)


func _resolve_aim_direction() -> Vector2:
	if _controller.control_mode == CharacterController.ControlMode.PLAYER_1:
		var aim := InputManager.touch_aim_vector
		if aim.length() > 0.25:
			var aim_dir := aim.normalized()
			if absf(aim_dir.x) > 0.15:
				_controller.facing = 1 if aim_dir.x >= 0.0 else -1
			return Vector2(aim_dir.x, clampf(aim_dir.y, -0.45, 0.35)).normalized()
	return Vector2(float(_controller.facing), 0.0)


func _resolve_damage_target(collider: Node) -> Node:
	if collider.has_method("take_damage"):
		return collider
	if collider.get_parent() != null and collider.get_parent().has_method("take_damage"):
		return collider.get_parent()
	return null


func _apply_damage_to_target(target: Node, damage: float, knockback: Vector2, is_heavy: bool) -> void:
	var arg_count := _get_method_arg_count(target, &"take_damage")
	if arg_count >= 4:
		target.call("take_damage", damage, _controller, knockback, is_heavy)
	elif arg_count == 3:
		target.call("take_damage", damage, _controller, knockback)
	elif arg_count == 2:
		target.call("take_damage", damage, _controller)
	else:
		target.call("take_damage", damage)

	var vfx := _get_vfx_manager()
	if vfx != null:
		var hit_pos := _controller.global_position + Vector2(0.0, -32.0) + _swing_dir * 52.0
		if target is Node2D:
			hit_pos = (target as Node2D).global_position + Vector2(0.0, -32.0)
		if is_heavy:
			vfx.call("spawn_heavy_explosion", hit_pos, 1.05)
		else:
			vfx.call("spawn_hit_sparks", hit_pos, _swing_dir, 0.95 + float(_active_combo_index) * 0.12)


func _resolve_wall_target(collider: Node) -> Node:
	if collider.has_method("try_heavy_smash") or collider.has_method("notify_light_hit"):
		return collider
	if collider.get_parent() != null and (collider.get_parent().has_method("try_heavy_smash") or collider.get_parent().has_method("notify_light_hit")):
		return collider.get_parent()
	return null


func _invoke_heavy_smash(wall_node: Node) -> void:
	var arg_count := _get_method_arg_count(wall_node, &"try_heavy_smash")
	if arg_count >= 1:
		wall_node.call("try_heavy_smash", _controller)
	else:
		wall_node.call("try_heavy_smash")


func _invoke_light_wall_hit(wall_node: Node) -> void:
	var arg_count := _get_method_arg_count(wall_node, &"notify_light_hit")
	if arg_count >= 1:
		wall_node.call("notify_light_hit", _controller)
	else:
		wall_node.call("notify_light_hit")


func _on_controller_dodged(_style: MovementProfile.DodgeStyle) -> void:
	if _combat == null:
		return
	if not _combat.consume_stamina(DODGE_STAMINA):
		_combat.consume_stamina(_combat.current_stamina)


func _on_parry_succeeded(_attacker: Node2D) -> void:
	var vfx := _get_vfx_manager()
	if vfx != null and _controller != null:
		var parry_pos := _controller.global_position + Vector2(float(_controller.facing) * 24.0, -34.0)
		vfx.call("spawn_parry_flash", parry_pos, 1.1)


func _get_vfx_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/VfxManager")


func _get_method_arg_count(obj: Object, method_name: StringName) -> int:
	for info in obj.get_method_list():
		if StringName(info.get("name", "")) == method_name:
			var args: Array = info.get("args", [])
			return args.size()
	return 0


func _spawn_out_of_stamina() -> void:
	var host := get_tree().current_scene if get_tree() != null else get_parent()
	if host != null:
		FloatingText.spawn(host, _controller.global_position + Vector2(0.0, -68.0), "LOW STAMINA", Color(0.95, 0.72, 0.34, 1.0), 13)


func _cancel_combat_states() -> void:
	_phase = AttackPhase.NONE
	is_attacking = false
	_hit_instance_ids.clear()
	if _combat != null:
		_combat.is_guarding = false


func _find_sibling_combat() -> CombatComponent:
	var parent := get_parent()
	if parent == null:
		return null
	var direct := parent.get_node_or_null("CombatComponent") as CombatComponent
	if direct != null:
		return direct
	for child in parent.get_children():
		if child is CombatComponent:
			return child as CombatComponent
	return null


func _is_action_just_pressed_safe(action_name: StringName) -> bool:
	return InputMap.has_action(action_name) and Input.is_action_just_pressed(action_name)


func _is_action_pressed_safe(action_name: StringName) -> bool:
	return InputMap.has_action(action_name) and Input.is_action_pressed(action_name)


func _draw() -> void:
	if _controller == null:
		return
	var center := Vector2(0.0, -48.0)

	# 1. Empowered golden aura (from Healer buff)
	if _combat != null and _combat.empower_timer > 0.0:
		var pulse := 1.0 + sin(_aura_time * 9.0) * 0.08
		draw_arc(center, 34.0 * pulse, 0.0, TAU, 28, Color(1.0, 0.82, 0.28, 0.45), 3.0, true)
		for i in range(4):
			var a := _aura_time * 3.5 + float(i) * PI * 0.5
			var pt := center + Vector2(cos(a) * 28.0, sin(a) * 32.0)
			draw_circle(pt, 2.8, Color(1.0, 0.90, 0.45, 0.85))

	# 2. Spirit Shield / Ward dome (from Healer L1)
	if _combat != null and _combat.shield_hp > 0.0:
		draw_circle(center, 38.0, Color(0.35, 0.90, 1.0, 0.14))
		draw_arc(center, 38.0, 0.0, TAU, 32, Color(0.45, 0.95, 1.0, 0.72), 2.5, true)

	# 3. Heavy Smash windup telegraph
	if _phase == AttackPhase.WINDUP and _active_is_heavy:
		var charge_ratio := 1.0 - clampf(_phase_timer / HEAVY_WINDUP, 0.0, 1.0)
		var glint_pos := center + Vector2(-float(_controller.facing) * 14.0, -28.0)
		draw_circle(glint_pos, 8.0 + charge_ratio * 10.0, Color(1.0, 0.68, 0.20, 0.42 + charge_ratio * 0.45))
		draw_circle(glint_pos, 4.0 + charge_ratio * 4.0, Color(1.0, 0.96, 0.82, 0.95))

	# 4. Bold Steel / Molten-Amber Slash Arc
	if _slash_vfx_timer > 0.0:
		var t := clampf(_slash_vfx_timer / maxf(0.01, _slash_vfx_duration), 0.0, 1.0)
		var base_angle := _slash_vfx_dir.angle()
		var arc_radius := 88.0 if _slash_vfx_heavy else (64.0 + float(_slash_vfx_step) * 8.0)
		var span := 1.35 if _slash_vfx_heavy else (0.95 + float(_slash_vfx_step) * 0.14)
		var outer_col := Color(1.0, 0.62, 0.18, t * 0.88) if _slash_vfx_heavy else Color(0.98, 0.68, 0.28, t * 0.78)
		var core_col := Color(1.0, 0.96, 0.88, t * 0.96) if _slash_vfx_heavy else Color(0.88, 0.93, 1.0, t * 0.92)
		var width := (16.0 if _slash_vfx_heavy else 10.5) * t

		draw_arc(center, arc_radius, base_angle - span, base_angle + span, 22, outer_col, width + 6.0, true)
		draw_arc(center, arc_radius - 5.0, base_angle - span * 0.92, base_angle + span * 0.92, 22, core_col, width, true)
		if _slash_vfx_heavy:
			var impact_pt := center + _slash_vfx_dir * (arc_radius * 0.85)
			draw_circle(impact_pt, 24.0 * (1.2 - t * 0.4), Color(1.0, 0.74, 0.26, t * 0.42))

	# 5. Guard & Timed Parry Shield Arc
	if _combat != null and _combat.is_guarding:
		var is_parry := _combat.parry_window_timer > 0.0
		var facing_angle := 0.0 if _controller.facing >= 0 else PI
		var shield_col := Color(1.0, 0.88, 0.30, 0.96) if is_parry else Color(0.68, 0.76, 0.88, 0.85)
		var rim_col := Color(1.0, 0.98, 0.84, 0.95) if is_parry else Color(0.95, 0.68, 0.30, 0.75)
		draw_arc(center, 34.0, facing_angle - 0.85, facing_angle + 0.85, 16, shield_col, 8.0 if is_parry else 5.5, true)
		draw_arc(center, 38.0, facing_angle - 0.75, facing_angle + 0.75, 16, rim_col, 2.5, true)

	# 6. Taunt / Battle Cry Crimson Shockwave Ring
	if _taunt_vfx_timer > 0.0:
		var progress := 1.0 - clampf(_taunt_vfx_timer / _taunt_vfx_duration, 0.0, 1.0)
		var ring_r := lerpf(24.0, TAUNT_RADIUS, 1.0 - pow(1.0 - progress, 2.0))
		var alpha := (1.0 - progress) * 0.85
		draw_arc(center, ring_r, 0.0, TAU, 48, Color(0.98, 0.26, 0.24, alpha), 6.0 * (1.0 - progress * 0.6), true)
		draw_arc(center, ring_r * 0.72, 0.0, TAU, 36, Color(1.0, 0.62, 0.26, alpha * 0.65), 3.0, true)
