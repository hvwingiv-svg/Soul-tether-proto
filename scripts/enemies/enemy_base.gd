class_name EnemyBase
extends CharacterBody2D
## Base class for all Soul Tether enemies and bosses.
## Supports Muscle's Heavy/Poise/Parry/Taunt kit, Healer's strictly 0-damage
## Stasis/Push pulse, Soul Tether minor chip damage, and Boss 3 mid-fight Revival.

signal died(enemy: EnemyBase, soul_reward: int)
signal damaged(amount: float, current_hp: float, max_hp: float)
signal staggered(duration: float)

enum AIState {
	IDLE,
	PATROL,
	CHASE,
	WINDUP,
	ATTACK_RECOVERY,
	STAGGERED,
	DEAD,
}

const LAYER_WORLD: int = 1
const LAYER_ENEMY: int = 8
const STASIS_SLOW_MULTIPLIER: float = 0.35

@export var enemy_name: String = "Hollow Sentinel"
@export var max_hp: float = 60.0
@export var move_speed: float = 115.0
@export var attack_damage: float = 16.0
@export var attack_range: float = 52.0
@export var aggro_range: float = 420.0
@export var soul_reward: int = 25
@export var prefers_healer: bool = false
@export var poise_max: float = 40.0

@export_group("Combat Tuning")
@export var attack_windup_time: float = 0.55
@export var attack_recovery_time: float = 0.65
@export var attack_cooldown: float = 0.75
@export var attack_knockback: float = 210.0
@export var gravity: float = 1480.0
@export var patrol_leash_distance: float = 110.0
@export var body_height: float = 56.0
@export var keep_corpse_on_death: bool = false

var current_hp: float = 60.0
var current_poise: float = 40.0
var facing: int = -1
var is_dead: bool = false
var ai_state: AIState = AIState.IDLE
var current_target: Node2D = null

var _taunt_target: Node2D = null
var _taunt_timer: float = 0.0
var _stasis_timer: float = 0.0
var _stagger_timer: float = 0.0
var _attack_state_timer: float = 0.0
var _attack_cooldown_timer: float = 0.0
var _hit_flash_timer: float = 0.0
var _tether_flash_timer: float = 0.0
var _attack_strike_flash: float = 0.0
var _poise_regen_delay: float = 0.0
var _death_fade_timer: float = 0.0
var _anim_time: float = 0.0
var _stride_phase: float = 0.0
var _spawn_origin: Vector2 = Vector2.ZERO
var _patrol_dir: int = 1
var _local_popups: Array[Dictionary] = []

static var _floating_text_checked: bool = false
static var _floating_text_script: Script = null
static var _floating_text_spawn_args: Array = []


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = LAYER_ENEMY
	collision_mask = LAYER_WORLD
	floor_snap_length = 8.0
	floor_stop_on_slope = true

	current_hp = max_hp
	current_poise = poise_max
	_spawn_origin = global_position
	_on_enemy_ready()


func _on_enemy_ready() -> void:
	pass


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_tick_common_timers(delta)
	_tick_local_popups(delta)

	if not is_on_floor():
		velocity.y = minf(velocity.y + gravity * delta, 980.0)

	if is_dead:
		velocity.x = move_toward(velocity.x, 0.0, 640.0 * delta)
		move_and_slide()
		if not keep_corpse_on_death:
			_death_fade_timer += delta
			modulate.a = clampf(1.0 - _death_fade_timer / 0.75, 0.0, 1.0)
			if _death_fade_timer >= 0.75:
				queue_free()
				return
		queue_redraw()
		return

	if _process_custom_state(delta):
		move_and_slide()
		queue_redraw()
		return

	var speed_mult: float = _get_speed_multiplier()
	match ai_state:
		AIState.STAGGERED:
			velocity.x = move_toward(velocity.x, 0.0, 520.0 * delta)
			_stagger_timer = maxf(0.0, _stagger_timer - delta)
			if _stagger_timer <= 0.0:
				ai_state = AIState.CHASE
		AIState.WINDUP:
			velocity.x = move_toward(velocity.x, 0.0, 760.0 * delta)
			_attack_state_timer -= delta * speed_mult
			if _attack_state_timer <= 0.0:
				_perform_attack_strike()
				ai_state = AIState.ATTACK_RECOVERY
				_attack_state_timer = attack_recovery_time
		AIState.ATTACK_RECOVERY:
			velocity.x = move_toward(velocity.x, 0.0, 620.0 * delta)
			_attack_state_timer -= delta * speed_mult
			if _attack_state_timer <= 0.0:
				_attack_cooldown_timer = attack_cooldown
				ai_state = AIState.CHASE
		_:
			_process_locomotion_and_aggro(delta, speed_mult)

	if absf(velocity.x) > 12.0 and is_on_floor():
		_stride_phase += delta * clampf(absf(velocity.x) / 18.0, 3.0, 12.0)
	else:
		_stride_phase = lerpf(_stride_phase, 0.0, minf(1.0, delta * 8.0))

	move_and_slide()
	queue_redraw()


func _process_custom_state(_delta: float) -> bool:
	return false


func _process_locomotion_and_aggro(delta: float, speed_mult: float) -> void:
	current_target = _select_target()
	if current_target == null:
		_process_patrol(delta, speed_mult)
		return

	var to_target: Vector2 = current_target.global_position - global_position
	var abs_dx: float = absf(to_target.x)
	var abs_dy: float = absf(to_target.y)
	if abs_dx > 6.0:
		facing = 1 if to_target.x > 0.0 else -1

	if _can_begin_attack(to_target, abs_dx, abs_dy):
		_begin_attack_windup()
		return

	ai_state = AIState.CHASE
	if abs_dx > maxf(18.0, attack_range * 0.72):
		var target_vx: float = float(facing) * move_speed * speed_mult
		velocity.x = move_toward(velocity.x, target_vx, 720.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 680.0 * delta)


func _process_patrol(delta: float, speed_mult: float) -> void:
	if patrol_leash_distance <= 8.0:
		ai_state = AIState.IDLE
		velocity.x = move_toward(velocity.x, 0.0, 620.0 * delta)
		return

	ai_state = AIState.PATROL
	var offset_x: float = global_position.x - _spawn_origin.x
	if offset_x > patrol_leash_distance:
		_patrol_dir = -1
	elif offset_x < -patrol_leash_distance:
		_patrol_dir = 1
	elif is_on_wall():
		_patrol_dir *= -1

	facing = _patrol_dir
	var patrol_vx: float = float(_patrol_dir) * move_speed * 0.45 * speed_mult
	velocity.x = move_toward(velocity.x, patrol_vx, 520.0 * delta)


func _can_begin_attack(_to_target: Vector2, abs_dx: float, abs_dy: float) -> bool:
	return _attack_cooldown_timer <= 0.0 and abs_dx <= attack_range and abs_dy <= 72.0


func _begin_attack_windup() -> void:
	ai_state = AIState.WINDUP
	_attack_state_timer = attack_windup_time
	velocity.x *= 0.25


func _perform_attack_strike() -> void:
	_attack_strike_flash = 0.18
	var reach: float = attack_range + 22.0
	for player in _find_players():
		if not _is_player_targetable(player):
			continue
		var delta_pos: Vector2 = player.global_position - global_position
		if absf(delta_pos.y) > 74.0:
			continue
		var forward_dist: float = delta_pos.x * float(facing)
		if forward_dist >= -18.0 and forward_dist <= reach:
			var kb := Vector2(float(facing) * attack_knockback, -125.0)
			_deal_damage_to_player(player, attack_damage, kb)


func take_damage(
	amount: float,
	attacker: Node2D = null,
	knockback: Vector2 = Vector2.ZERO,
	is_heavy: bool = false
) -> void:
	if is_dead or amount <= 0.0:
		return

	var mod: Dictionary = _modify_incoming_damage(amount, attacker, is_heavy)
	var final_damage: float = maxf(0.0, float(mod.get("damage", amount)))
	var was_blocked: bool = bool(mod.get("blocked", false))
	var guard_broken: bool = bool(mod.get("guard_broken", false))
	var poise_mult: float = float(mod.get("poise_mult", 1.0))

	current_hp = maxf(0.0, current_hp - final_damage)
	_hit_flash_timer = 0.14

	var kb_resist: float = _get_knockback_resistance()
	if knockback != Vector2.ZERO:
		var applied_kb: Vector2 = knockback * (0.35 if was_blocked else kb_resist)
		velocity += applied_kb
		if is_on_floor() and applied_kb.length() > 40.0:
			velocity.y = minf(velocity.y, -75.0)

	var dmg_color: Color = Color(1.0, 0.84, 0.32) if is_heavy else Color(1.0, 0.45, 0.38)
	if was_blocked:
		dmg_color = Color(0.68, 0.78, 0.92)
	spawn_floating_text(str(maxi(1, roundi(final_damage))), dmg_color, Vector2(randf_range(-10.0, 10.0), -body_height - 14.0), 1.15 if is_heavy else 0.95)

	if attacker != null and _taunt_timer <= 0.0 and current_target == null:
		current_target = attacker

	_poise_regen_delay = 2.8
	var poise_damage: float = final_damage * (1.7 if is_heavy else 0.55) * poise_mult
	current_poise = maxf(0.0, current_poise - poise_damage)

	damaged.emit(final_damage, current_hp, max_hp)
	_on_damaged(final_damage, attacker, is_heavy)

	if current_hp <= 0.0:
		_die()
		return

	if not guard_broken and (current_poise <= 0.0 or (is_heavy and poise_damage >= poise_max * 0.65)):
		apply_stagger(1.15 if is_heavy else 0.9)


func take_tether_chip_damage(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return

	current_hp = maxf(0.0, current_hp - amount)
	_tether_flash_timer = 0.18
	var shown: int = maxi(1, roundi(amount))
	spawn_floating_text(
		str(shown),
		Color(0.45, 0.96, 1.0),
		Vector2(randf_range(-14.0, 14.0), -body_height * 0.75),
		0.75
	)
	damaged.emit(amount, current_hp, max_hp)
	if current_hp <= 0.0:
		_die()


func apply_taunt(taunter: Node2D, duration: float) -> void:
	if is_dead or taunter == null:
		return
	_taunt_target = taunter
	_taunt_timer = maxf(_taunt_timer, maxf(0.5, duration))
	current_target = taunter
	spawn_floating_text("TAUNTED!", Color(1.0, 0.56, 0.20), Vector2(0.0, -body_height - 26.0), 1.1)


func apply_stasis_push(impulse: Vector2, slow_duration: float) -> void:
	# Strictly 0 damage! Pure defensive knockback + 65% movement/attack slow.
	if is_dead:
		return
	var kb_resist: float = _get_knockback_resistance()
	if impulse != Vector2.ZERO:
		velocity += impulse * kb_resist
		if is_on_floor():
			velocity.y = minf(velocity.y, -85.0)
	_stasis_timer = maxf(_stasis_timer, maxf(0.25, slow_duration))
	spawn_floating_text("STASIS", Color(0.44, 0.92, 1.0), Vector2(0.0, -body_height - 24.0), 1.05)


func apply_stagger(duration: float) -> void:
	if is_dead:
		return
	var dur: float = maxf(0.2, duration)
	ai_state = AIState.STAGGERED
	_stagger_timer = maxf(_stagger_timer, dur)
	_attack_state_timer = 0.0
	current_poise = poise_max
	_on_staggered(dur)
	spawn_floating_text("STAGGERED!", Color(1.0, 0.88, 0.28), Vector2(0.0, -body_height - 28.0), 1.15)
	staggered.emit(dur)


func revive_from_boss(hp_ratio: float = 0.75) -> void:
	is_dead = false
	current_hp = clampf(max_hp * hp_ratio, 1.0, max_hp)
	current_poise = poise_max
	ai_state = AIState.IDLE
	_stagger_timer = 0.0
	_stasis_timer = 0.0
	_attack_state_timer = 0.0
	_attack_cooldown_timer = 0.65
	_death_fade_timer = 0.0
	_hit_flash_timer = 0.30
	collision_layer = LAYER_ENEMY
	visible = true
	modulate = Color.WHITE
	spawn_floating_text("REVIVED!", Color(0.95, 0.74, 1.0), Vector2(0.0, -body_height - 26.0), 1.2)


func reset_to_spawn() -> void:
	global_position = _spawn_origin
	velocity = Vector2.ZERO
	is_dead = false
	current_hp = max_hp
	current_poise = poise_max
	ai_state = AIState.IDLE
	current_target = null
	_taunt_timer = 0.0
	_taunt_target = null
	_stasis_timer = 0.0
	_stagger_timer = 0.0
	_attack_state_timer = 0.0
	_attack_cooldown_timer = 0.0
	_death_fade_timer = 0.0
	_hit_flash_timer = 0.0
	_tether_flash_timer = 0.0
	_attack_strike_flash = 0.0
	collision_layer = LAYER_ENEMY
	visible = true
	modulate = Color.WHITE
	queue_redraw()


func _modify_incoming_damage(amount: float, _attacker: Node2D, _is_heavy: bool) -> Dictionary:
	return {
		"damage": amount,
		"blocked": false,
		"guard_broken": false,
		"poise_mult": 1.0,
	}


func _get_knockback_resistance() -> float:
	return 1.0


func _on_damaged(_amount: float, _attacker: Node2D, _is_heavy: bool) -> void:
	pass


func _on_staggered(_duration: float) -> void:
	pass


func _on_died() -> void:
	pass


func _die() -> void:
	if is_dead:
		return
	is_dead = true
	ai_state = AIState.DEAD
	current_hp = 0.0
	_taunt_timer = 0.0
	_taunt_target = null
	_stagger_timer = 0.0
	_stasis_timer = 0.0
	_death_fade_timer = 0.0
	collision_layer = 0
	_on_died()
	died.emit(self, soul_reward)


func _get_speed_multiplier() -> float:
	return STASIS_SLOW_MULTIPLIER if _stasis_timer > 0.0 else 1.0


func _tick_common_timers(delta: float) -> void:
	_hit_flash_timer = maxf(0.0, _hit_flash_timer - delta)
	_tether_flash_timer = maxf(0.0, _tether_flash_timer - delta)
	_attack_strike_flash = maxf(0.0, _attack_strike_flash - delta)
	_attack_cooldown_timer = maxf(0.0, _attack_cooldown_timer - delta)
	_stasis_timer = maxf(0.0, _stasis_timer - delta)

	if _taunt_timer > 0.0:
		_taunt_timer = maxf(0.0, _taunt_timer - delta)
		if _taunt_timer <= 0.0 or not is_instance_valid(_taunt_target):
			_taunt_target = null

	if _poise_regen_delay > 0.0:
		_poise_regen_delay = maxf(0.0, _poise_regen_delay - delta)
	elif current_poise < poise_max:
		current_poise = minf(poise_max, current_poise + poise_max * 0.25 * delta)


func _select_target() -> Node2D:
	if _taunt_timer > 0.0 and is_instance_valid(_taunt_target) and _is_player_targetable(_taunt_target):
		return _taunt_target

	var players: Array[Node2D] = _find_players()
	if players.is_empty():
		return null

	if prefers_healer:
		var best_healer: Node2D = null
		var best_healer_dist: float = aggro_range * 1.35
		for p in players:
			if not _is_player_targetable(p):
				continue
			if p.get("role_id") == &"healer":
				var d: float = global_position.distance_to(p.global_position)
				if d <= best_healer_dist:
					best_healer_dist = d
					best_healer = p
		if best_healer != null:
			return best_healer

	var nearest: Node2D = null
	var nearest_dist: float = aggro_range
	for p in players:
		if not _is_player_targetable(p):
			continue
		var d: float = global_position.distance_to(p.global_position)
		if d <= nearest_dist:
			nearest_dist = d
			nearest = p
	return nearest


func _find_players() -> Array[Node2D]:
	var result: Array[Node2D] = []
	var tree: SceneTree = get_tree()
	if tree == null:
		return result

	for node in tree.get_nodes_in_group("players"):
		if node is Node2D:
			result.append(node as Node2D)

	if result.is_empty() and tree.current_scene != null:
		for child in tree.current_scene.get_children():
			if child is CharacterController:
				result.append(child as Node2D)
	return result


func _is_player_targetable(player: Node2D) -> bool:
	if not is_instance_valid(player) or not player.visible:
		return false
	var combat: Node = player.get_node_or_null("CombatComponent")
	if combat != null:
		if combat.get("is_dead") == true or combat.get("is_downed") == true:
			return false
		var hp_val = combat.get("current_hp")
		if hp_val != null and float(hp_val) <= 0.0:
			return false
	return true


func _deal_damage_to_player(player: Node2D, damage: float, knockback: Vector2) -> void:
	if not is_instance_valid(player):
		return
	if player.get("is_invulnerable") == true:
		return

	var combat: Node = player.get_node_or_null("CombatComponent")
	if combat == null or not combat.has_method("take_damage"):
		return

	var arg_count: int = _get_method_arg_count(combat, &"take_damage")
	if arg_count >= 3:
		combat.call("take_damage", damage, self, knockback)
	elif arg_count == 2:
		combat.call("take_damage", damage, self)
	else:
		combat.call("take_damage", damage)


func _get_method_arg_count(target_obj: Object, method_name: StringName) -> int:
	var scr: Script = target_obj.get_script() as Script
	if scr != null:
		for m in scr.get_script_method_list():
			if StringName(m["name"]) == method_name:
				return (m["args"] as Array).size()
	for m in target_obj.get_method_list():
		if StringName(m["name"]) == method_name:
			return (m["args"] as Array).size()
	return 1


func spawn_floating_text(
	text: String,
	color: Color,
	local_offset: Vector2 = Vector2(0.0, -64.0),
	scale_mult: float = 1.0
) -> void:
	var world_pos: Vector2 = global_position + local_offset
	if _try_spawn_external_floating_text(world_pos, text, color):
		return
	_local_popups.append({
		"pos": local_offset,
		"vel": Vector2(randf_range(-16.0, 16.0), -42.0),
		"text": text,
		"color": color,
		"scale": scale_mult,
		"life": 0.0,
		"max_life": 0.95,
	})


func _try_spawn_external_floating_text(world_pos: Vector2, text: String, color: Color) -> bool:
	var tree: SceneTree = get_tree()
	if tree == null:
		return false

	var ft_autoload: Node = tree.root.get_node_or_null("FloatingText")
	if ft_autoload != null and ft_autoload.has_method("spawn"):
		var count: int = _get_method_arg_count(ft_autoload, &"spawn")
		if count >= 3:
			ft_autoload.call("spawn", world_pos, text, color)
			return true

	if not _floating_text_checked:
		_floating_text_checked = true
		for entry in ProjectSettings.get_global_class_list():
			if String(entry.get("class", "")) == "FloatingText":
				var path: String = String(entry.get("path", ""))
				if ResourceLoader.exists(path):
					_floating_text_script = load(path) as Script
					if _floating_text_script != null:
						for m in _floating_text_script.get_script_method_list():
							if String(m["name"]) == "spawn":
								_floating_text_spawn_args = m["args"] as Array
								break
				break

	if _floating_text_script != null and not _floating_text_spawn_args.is_empty():
		var parent_node: Node = get_parent() if get_parent() != null else tree.current_scene
		if parent_node == null:
			return false
		var first_arg: Dictionary = _floating_text_spawn_args[0] as Dictionary
		var first_type: int = int(first_arg.get("type", TYPE_NIL))
		var first_class: String = String(first_arg.get("class_name", ""))
		var arg_len: int = _floating_text_spawn_args.size()
		if first_type == TYPE_OBJECT:
			var ctx: Object = tree if first_class == "SceneTree" else parent_node
			if arg_len >= 4:
				_floating_text_script.call("spawn", ctx, world_pos, text, color)
				return true
			elif arg_len == 3:
				_floating_text_script.call("spawn", ctx, world_pos, text)
				return true
		elif first_type == TYPE_VECTOR2 and arg_len >= 3:
			_floating_text_script.call("spawn", world_pos, text, color)
			return true
	return false


func _tick_local_popups(delta: float) -> void:
	for i in range(_local_popups.size() - 1, -1, -1):
		var p: Dictionary = _local_popups[i]
		p["life"] = float(p["life"]) + delta
		if float(p["life"]) >= float(p["max_life"]):
			_local_popups.remove_at(i)
		else:
			p["pos"] = Vector2(p["pos"]) + Vector2(p["vel"]) * delta
			p["vel"] = Vector2(p["vel"]) * pow(0.35, delta)


func _draw() -> void:
	_draw_ground_shadow()
	if _stasis_timer > 0.0 and not is_dead:
		_draw_stasis_aura()
	_draw_body()
	if not is_dead:
		_draw_attack_telegraph()
		if ai_state == AIState.STAGGERED:
			_draw_stagger_indicator()
		if _taunt_timer > 0.0:
			_draw_taunt_indicator()
		_draw_health_bar()
	_draw_local_popups()


func _draw_ground_shadow() -> void:
	var shadow_w: float = 20.0 if body_height < 70.0 else 30.0
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(-shadow_w, 0.0),
			Vector2(0.0, -4.0),
			Vector2(shadow_w, 0.0),
			Vector2(0.0, 4.0),
		]),
		Color(0.02, 0.02, 0.05, 0.48)
	)


func _draw_body() -> void:
	var tint: Color = _get_active_tint(Color(0.36, 0.31, 0.44))
	var dark_tint: Color = _get_active_tint(Color(0.18, 0.15, 0.24))
	var f: float = float(facing)
	var bob: float = absf(sin(_stride_phase)) * 3.0 if absf(velocity.x) > 15.0 else sin(_anim_time * 2.6) * 1.4

	if is_dead:
		# Slumped fallen form (used by Prelate Acolyte corpse)
		draw_rect(Rect2(Vector2(-20.0, -14.0), Vector2(40.0, 14.0)), dark_tint)
		draw_circle(Vector2(14.0 * f, -10.0), 8.0, tint)
		var ember_alpha: float = 0.35 + 0.25 * sin(_anim_time * 4.5)
		draw_circle(Vector2(0.0, -12.0), 6.0, Color(0.72, 0.42, 0.98, ember_alpha))
		return

	# Dark gothic acolyte / sentinel cloak
	var robe := PackedVector2Array([
		Vector2(-13.0, 0.0),
		Vector2(-10.0, -34.0 - bob),
		Vector2(10.0, -34.0 - bob),
		Vector2(13.0, 0.0),
	])
	draw_colored_polygon(robe, dark_tint)
	draw_rect(Rect2(Vector2(-11.0, -36.0 - bob), Vector2(22.0, 18.0)), tint)

	# Hooded head + glowing eyes
	draw_circle(Vector2(0.0, -43.0 - bob), 10.0, dark_tint)
	draw_circle(Vector2(4.5 * f, -43.0 - bob), 2.8, Color(0.95, 0.32, 0.46))

	# Spectral blade / stave
	draw_line(
		Vector2(8.0 * f, -26.0 - bob),
		Vector2(20.0 * f, -42.0 - bob),
		Color(0.75, 0.72, 0.86),
		2.5,
		true
	)


func _get_active_tint(base_color: Color) -> Color:
	if _hit_flash_timer > 0.0:
		return base_color.lerp(Color.WHITE, 0.82)
	if _tether_flash_timer > 0.0:
		return base_color.lerp(Color(0.38, 0.95, 1.0), 0.72)
	if _stasis_timer > 0.0:
		return base_color.lerp(Color(0.45, 0.84, 1.0), 0.38)
	return base_color


func _draw_attack_telegraph() -> void:
	var center := Vector2(0.0, -body_height * 0.55)
	if ai_state == AIState.WINDUP:
		var progress: float = 1.0 - clampf(_attack_state_timer / maxf(0.01, attack_windup_time), 0.0, 1.0)
		var pulse: float = 0.55 + 0.45 * sin(_anim_time * 28.0)
		var ring_r: float = lerpf(36.0, 18.0, progress)
		draw_arc(center, ring_r, 0.0, TAU, 28, Color(1.0, 0.22, 0.22, 0.45 + 0.5 * pulse), 3.2, true)
		draw_circle(center + Vector2(float(facing) * 14.0, -14.0), 4.5 + 2.5 * pulse, Color(1.0, 0.30, 0.25, 0.92))
	elif _attack_strike_flash > 0.0:
		var alpha: float = clampf(_attack_strike_flash / 0.18, 0.0, 1.0)
		var start_ang: float = -0.85 if facing > 0 else PI - 0.85
		var end_ang: float = 0.85 if facing > 0 else PI + 0.85
		draw_arc(
			center + Vector2(float(facing) * 8.0, 0.0),
			attack_range * 0.85,
			start_ang,
			end_ang,
			18,
			Color(1.0, 0.28, 0.24, alpha * 0.88),
			6.0,
			true
		)


func _draw_stasis_aura() -> void:
	var center := Vector2(0.0, -body_height * 0.5)
	var r: float = body_height * 0.48
	draw_arc(center, r, 0.0, TAU, 24, Color(0.42, 0.92, 1.0, 0.65), 2.2, true)
	draw_circle(center, r * 0.88, Color(0.32, 0.82, 1.0, 0.12))


func _draw_stagger_indicator() -> void:
	var top := Vector2(0.0, -body_height - 10.0)
	for i in range(3):
		var ang: float = _anim_time * 6.5 + float(i) * (TAU / 3.0)
		var pos: Vector2 = top + Vector2(cos(ang) * 14.0, sin(ang) * 5.0)
		draw_circle(pos, 3.2, Color(1.0, 0.88, 0.28, 0.95))


func _draw_taunt_indicator() -> void:
	var top := Vector2(0.0, -body_height - 26.0)
	var pulse: float = 1.0 + 0.15 * sin(_anim_time * 12.0)
	var pts := PackedVector2Array([
		top + Vector2(0.0, -8.0 * pulse),
		top + Vector2(6.0 * pulse, 2.0),
		top + Vector2(-6.0 * pulse, 2.0),
	])
	draw_colored_polygon(pts, Color(1.0, 0.48, 0.16, 0.95))


func _draw_health_bar() -> void:
	var bar_w: float = 46.0 if max_hp < 150.0 else 92.0
	var bar_h: float = 6.0 if max_hp < 150.0 else 8.0
	var bar_pos := Vector2(-bar_w * 0.5, -body_height - 16.0)
	var hp_ratio: float = clampf(current_hp / maxf(1.0, max_hp), 0.0, 1.0)

	draw_rect(Rect2(bar_pos - Vector2(1.5, 1.5), Vector2(bar_w + 3.0, bar_h + 3.0)), Color(0.05, 0.05, 0.09, 0.88))
	draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), Color(0.18, 0.10, 0.14, 0.92))
	var fill_col: Color = Color(0.86, 0.20, 0.26) if max_hp < 150.0 else Color(0.76, 0.22, 0.42)
	draw_rect(Rect2(bar_pos, Vector2(bar_w * hp_ratio, bar_h)), fill_col)

	# Poise sub-bar
	var poise_ratio: float = clampf(current_poise / maxf(1.0, poise_max), 0.0, 1.0)
	draw_rect(Rect2(bar_pos + Vector2(0.0, bar_h + 1.5), Vector2(bar_w * poise_ratio, 2.0)), Color(0.96, 0.78, 0.30, 0.85))


func _draw_local_popups() -> void:
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	for p in _local_popups:
		var t: float = float(p["life"]) / maxf(0.01, float(p["max_life"]))
		var alpha: float = clampf(1.0 - t * t, 0.0, 1.0)
		var col: Color = Color(p["color"])
		col.a = alpha
		var pos: Vector2 = Vector2(p["pos"])
		var font_size: int = roundi(13.0 * float(p["scale"]))
		var txt: String = String(p["text"])
		var text_size: Vector2 = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
		var draw_pos := Vector2(pos.x - text_size.x * 0.5, pos.y)
		draw_string(font, draw_pos + Vector2(1.0, 1.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.04, 0.04, 0.08, alpha * 0.9))
		draw_string(font, draw_pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)
