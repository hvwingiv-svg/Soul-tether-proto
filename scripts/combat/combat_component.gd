class_name CombatComponent
extends Node
## Shared vitals, stamina/mana resource pipeline, guard/parry, shield, empower,
## downed/revive state, and strict Soul Tether role-symbiosis enforcement.

signal hp_changed(current: float, maximum: float)
signal resource_changed()
signal died(owner_body: Node2D)
signal downed(owner_body: Node2D)
signal revived(owner_body: Node2D)
signal parry_succeeded(attacker: Node2D)
signal damaged(amount: float, source: Node2D)
signal exhausted_changed(exhausted: bool)

@export var stats: CharacterStats
@export var can_self_heal: bool = false
@export var can_deal_damage: bool = true

var current_hp: float = 120.0
var current_stamina: float = 100.0
var current_mana: float = 100.0
var shield_hp: float = 0.0
var empower_timer: float = 0.0
var empower_multiplier: float = 1.0
var is_guarding: bool = false
var parry_window_timer: float = 0.0
var is_downed: bool = false
var downed_timer: float = 0.0
var downed_max_time: float = 5.0
var is_exhausted: bool = false
var is_stamina_paused: bool = false

var _stamina_regen_delay_timer: float = 0.0


func _ready() -> void:
	if stats == null:
		stats = CharacterStats.new()
		var parent_ctrl := get_parent() as CharacterController
		if parent_ctrl != null:
			stats.role_id = parent_ctrl.role_id
			if parent_ctrl.role_id == &"healer":
				can_self_heal = true
				can_deal_damage = false
			else:
				can_self_heal = false
				can_deal_damage = true
	if stats.role_id == &"healer":
		can_deal_damage = false
	if stats.role_id == &"muscle":
		can_self_heal = false
	reset_full()


func _process(delta: float) -> void:
	if stats == null:
		return

	if parry_window_timer > 0.0:
		parry_window_timer = maxf(0.0, parry_window_timer - delta)

	if empower_timer > 0.0:
		empower_timer = maxf(0.0, empower_timer - delta)
		if empower_timer <= 0.0:
			empower_multiplier = 1.0
			resource_changed.emit()

	if is_downed:
		downed_timer = maxf(0.0, downed_timer - delta)
		if downed_timer <= 0.0:
			is_downed = false
			died.emit(_get_owner_body())
		return

	var resources_updated := false

	if _stamina_regen_delay_timer > 0.0:
		_stamina_regen_delay_timer = maxf(0.0, _stamina_regen_delay_timer - delta)
	elif not is_guarding and not is_stamina_paused:
		var max_stam := stats.get_effective_max_stamina()
		if current_stamina < max_stam:
			var regen_rate := stats.get_effective_stamina_regen()
			if is_exhausted:
				# BotW-style slightly slower red recovery bar until full
				regen_rate *= 0.82
			current_stamina = minf(max_stam, current_stamina + regen_rate * delta)
			resources_updated = true
			if is_exhausted and current_stamina >= max_stam - 0.05:
				current_stamina = max_stam
				is_exhausted = false
				exhausted_changed.emit(false)

	var max_m := stats.get_effective_max_mana()
	if current_mana < max_m:
		current_mana = minf(max_m, current_mana + stats.get_effective_mana_regen() * delta)
		resources_updated = true

	if resources_updated:
		resource_changed.emit()


func reset_full() -> void:
	if stats == null:
		stats = CharacterStats.new()
	current_hp = stats.get_effective_max_hp()
	current_stamina = stats.get_effective_max_stamina()
	current_mana = stats.get_effective_max_mana()
	shield_hp = 0.0
	empower_timer = 0.0
	empower_multiplier = 1.0
	is_guarding = false
	parry_window_timer = 0.0
	is_downed = false
	downed_timer = 0.0
	is_exhausted = false
	is_stamina_paused = false
	_stamina_regen_delay_timer = 0.0
	var owner_body := _get_owner_body()
	if owner_body != null and "movement_locked" in owner_body:
		owner_body.set("movement_locked", false)
	hp_changed.emit(current_hp, stats.get_effective_max_hp())
	resource_changed.emit()


func refresh_after_stat_change() -> void:
	if stats == null:
		return
	var max_hp_eff := stats.get_effective_max_hp()
	var max_stam := stats.get_effective_max_stamina()
	var max_m := stats.get_effective_max_mana()
	current_hp = minf(current_hp, max_hp_eff)
	current_stamina = minf(current_stamina, max_stam)
	current_mana = minf(current_mana, max_m)
	hp_changed.emit(current_hp, max_hp_eff)
	resource_changed.emit()


func consume_stamina(amount: float) -> bool:
	if amount <= 0.0:
		return true
	if is_exhausted or current_stamina < amount:
		return false
	current_stamina = maxf(0.0, current_stamina - amount)
	_stamina_regen_delay_timer = stats.stamina_regen_delay
	if current_stamina <= 0.01:
		current_stamina = 0.0
		is_exhausted = true
		exhausted_changed.emit(true)
	resource_changed.emit()
	return true


func drain_stamina(amount: float, allow_last_gasp: bool = false, exhausted_delay: float = 1.35) -> bool:
	## BotW-style stamina drain for climbing & climb-jumps.
	## When allow_last_gasp is true (Climb-Jump), any stamina > 0 permits one final burst,
	## draining to 0 and entering Exhausted state.
	if amount <= 0.0:
		return not is_exhausted
	if is_exhausted:
		return false
	if allow_last_gasp:
		if current_stamina <= 0.01:
			return false
		current_stamina = maxf(0.0, current_stamina - amount)
	else:
		if current_stamina <= 0.01:
			is_exhausted = true
			_stamina_regen_delay_timer = exhausted_delay
			exhausted_changed.emit(true)
			resource_changed.emit()
			return false
		current_stamina = maxf(0.0, current_stamina - amount)

	_stamina_regen_delay_timer = stats.stamina_regen_delay
	if current_stamina <= 0.01:
		current_stamina = 0.0
		is_exhausted = true
		_stamina_regen_delay_timer = exhausted_delay
		exhausted_changed.emit(true)
	resource_changed.emit()
	return true


func get_stamina_ratio() -> float:
	if stats == null:
		return 1.0
	var max_s := stats.get_effective_max_stamina()
	if max_s <= 0.01:
		return 1.0
	return clampf(current_stamina / max_s, 0.0, 1.0)


func consume_mana(amount: float) -> bool:
	if amount <= 0.0:
		return true
	if current_mana < amount:
		return false
	current_mana = maxf(0.0, current_mana - amount)
	resource_changed.emit()
	return true


func take_damage(amount: float, attacker: Node2D = null, knockback: Vector2 = Vector2.ZERO) -> bool:
	if amount <= 0.0 or is_downed or current_hp <= 0.0:
		return false

	var owner_body := _get_owner_body()
	var popup_pos := _get_popup_world_position(owner_body)

	# 1. Check dodge invulnerability frames
	if owner_body != null and owner_body.get("is_invulnerable") == true:
		_spawn_text(popup_pos, "DODGE", Color(0.55, 0.94, 1.0, 1.0), 15)
		return false

	# 2. Check timed parry window
	if parry_window_timer > 0.0:
		parry_window_timer = 0.0
		_spawn_text(popup_pos, "PARRY!", Color(1.0, 0.88, 0.34, 1.0), 20)
		parry_succeeded.emit(attacker)
		if attacker != null and attacker.has_method("apply_stagger"):
			attacker.call("apply_stagger", 1.8)
		return false

	var incoming := amount
	var applied_knockback := knockback

	# 3. Check active guard block (reduces damage by 70% & consumes stamina)
	if is_guarding:
		var guard_stamina_cost := clampf(incoming * 0.65, 10.0, 32.0)
		if consume_stamina(guard_stamina_cost):
			incoming *= 0.30
			applied_knockback *= 0.35
			_spawn_text(popup_pos + Vector2(0.0, -16.0), "BLOCKED", Color(0.84, 0.88, 0.98, 1.0), 13)
		else:
			# Guard broken when stamina is insufficient
			current_stamina = 0.0
			_stamina_regen_delay_timer = stats.stamina_regen_delay * 1.35
			is_guarding = false
			incoming *= 0.75
			resource_changed.emit()
			_spawn_text(popup_pos + Vector2(0.0, -16.0), "GUARD BREAK!", Color(1.0, 0.56, 0.24, 1.0), 15)

	# 4. Absorb with Spirit Shield / Ward first
	if shield_hp > 0.0:
		var absorbed := minf(shield_hp, incoming)
		shield_hp = maxf(0.0, shield_hp - absorbed)
		incoming -= absorbed
		resource_changed.emit()
		if incoming <= 0.01:
			_spawn_text(popup_pos, "WARD -%d" % int(roundf(absorbed)), Color(0.42, 0.92, 1.0, 1.0), 15)
			if owner_body is CharacterBody2D and applied_knockback != Vector2.ZERO:
				(owner_body as CharacterBody2D).velocity += applied_knockback * 0.25
			return true

	# 5. Apply armor & Endurance damage reduction
	var final_damage := maxf(1.0, incoming * (1.0 - stats.get_damage_reduction()))
	current_hp = maxf(0.0, current_hp - final_damage)

	if owner_body is CharacterBody2D and applied_knockback != Vector2.ZERO:
		(owner_body as CharacterBody2D).velocity += applied_knockback

	_spawn_text(popup_pos, "-%d" % int(roundf(final_damage)), Color(1.0, 0.28, 0.30, 1.0), 18)
	hp_changed.emit(current_hp, stats.get_effective_max_hp())
	damaged.emit(final_damage, attacker)

	if current_hp <= 0.0:
		died.emit(owner_body)
	return true


func take_fall_damage(amount: float) -> bool:
	## Height-based fall damage: bypasses dodge i-frames, parry, and guard,
	## while still allowing Spirit Ward absorption.
	if amount <= 0.0 or is_downed or current_hp <= 0.0:
		return false

	var owner_body := _get_owner_body()
	var popup_pos := _get_popup_world_position(owner_body)
	var incoming := amount

	if shield_hp > 0.0:
		var absorbed := minf(shield_hp, incoming)
		shield_hp = maxf(0.0, shield_hp - absorbed)
		incoming -= absorbed
		resource_changed.emit()
		if incoming <= 0.01:
			_spawn_text(popup_pos, "FALL WARD -%d" % int(roundf(absorbed)), Color(0.42, 0.92, 1.0, 1.0), 15)
			return true

	var final_damage := maxf(1.0, incoming)
	current_hp = maxf(0.0, current_hp - final_damage)
	_spawn_text(popup_pos, "FALL -%d" % int(roundf(final_damage)), Color(1.0, 0.42, 0.24, 1.0), 19)
	hp_changed.emit(current_hp, stats.get_effective_max_hp())
	damaged.emit(final_damage, null)

	if current_hp <= 0.0:
		died.emit(owner_body)
	return true


func receive_heal(amount: float, source_role: StringName) -> bool:
	if amount <= 0.0 or is_downed:
		return false
	# STRICT SYMBIOSIS CHECK: Muscle can never heal himself.
	if not can_self_heal and source_role == stats.role_id:
		return false

	var max_hp_eff := stats.get_effective_max_hp()
	current_hp = minf(max_hp_eff, current_hp + amount)
	var popup_pos := _get_popup_world_position(_get_owner_body())
	_spawn_text(popup_pos, "+%d" % int(roundf(amount)), Color(0.32, 0.98, 0.56, 1.0), 17)
	hp_changed.emit(current_hp, max_hp_eff)
	return true


func receive_shield(amount: float, source_role: StringName) -> bool:
	if amount <= 0.0 or is_downed:
		return false
	# STRICT SYMBIOSIS CHECK: Muscle can never shield/buff himself.
	if not can_self_heal and source_role == stats.role_id:
		return false

	var max_shield := stats.get_effective_max_hp() * 0.65
	shield_hp = minf(max_shield, shield_hp + amount)
	var popup_pos := _get_popup_world_position(_get_owner_body())
	_spawn_text(popup_pos, "+%d WARD" % int(roundf(amount)), Color(0.44, 0.92, 1.0, 1.0), 15)
	resource_changed.emit()
	return true


func receive_empower(multiplier: float, duration: float, source_role: StringName) -> bool:
	if duration <= 0.0 or multiplier <= 1.0 or is_downed:
		return false
	# STRICT SYMBIOSIS CHECK: Muscle can never buff himself.
	if not can_self_heal and source_role == stats.role_id:
		return false

	empower_multiplier = maxf(empower_multiplier, multiplier)
	empower_timer = maxf(empower_timer, duration)
	var popup_pos := _get_popup_world_position(_get_owner_body())
	_spawn_text(popup_pos, "EMPOWERED!", Color(1.0, 0.84, 0.30, 1.0), 16)
	resource_changed.emit()
	return true


func enter_downed(bleedout_seconds: float) -> void:
	is_downed = true
	downed_max_time = maxf(0.5, bleedout_seconds)
	downed_timer = downed_max_time
	current_hp = 0.0
	shield_hp = 0.0
	is_guarding = false
	parry_window_timer = 0.0

	var owner_body := _get_owner_body()
	if owner_body != null and "movement_locked" in owner_body:
		owner_body.set("movement_locked", true)
	_spawn_text(_get_popup_world_position(owner_body), "DOWNED!", Color(1.0, 0.34, 0.26, 1.0), 20)
	hp_changed.emit(0.0, stats.get_effective_max_hp())
	resource_changed.emit()
	downed.emit(owner_body)


func revive(hp_ratio: float = 0.6) -> void:
	var owner_body := _get_owner_body()
	is_downed = false
	downed_timer = 0.0
	if owner_body != null and "movement_locked" in owner_body:
		owner_body.set("movement_locked", false)
	var max_hp_eff := stats.get_effective_max_hp()
	current_hp = clampf(max_hp_eff * hp_ratio, 1.0, max_hp_eff)
	current_stamina = stats.get_effective_max_stamina() * 0.75
	_spawn_text(_get_popup_world_position(owner_body), "REVIVED!", Color(0.54, 1.0, 0.78, 1.0), 22)
	hp_changed.emit(current_hp, max_hp_eff)
	resource_changed.emit()
	revived.emit(owner_body)


func _get_owner_body() -> Node2D:
	return get_parent() as Node2D


func _get_popup_world_position(owner_body: Node2D) -> Vector2:
	if owner_body == null:
		return Vector2.ZERO
	var head_offset := -92.0 if (stats != null and stats.role_id == &"muscle") else -70.0
	return owner_body.global_position + Vector2(0.0, head_offset)


func _spawn_text(world_pos: Vector2, text: String, color: Color, font_size: int) -> void:
	var host := get_tree().current_scene if get_tree() != null else null
	if host == null:
		host = get_parent()
	if host != null:
		FloatingText.spawn(host, world_pos, text, color, font_size)
