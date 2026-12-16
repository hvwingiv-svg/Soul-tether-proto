class_name PrototypeSession
extends Node2D
## Master coordinator for the Soul Tether vertical slice:
## - Solo Switch Mode (inactive partner stays put; camera tracks active character)
## - Optional 2P Local Co-op & ENet Online Host/Join Co-op via CoopNetwork
## - Shared Soul Essence economy, Ember Shrine checkpoints & ShrineMenu leveling/armory
## - Strict Shared Death -> Boss 3 (The Undying Prelate) defeat unlocking Healer Resurrection
##   with tunable Inspector sliders (resurrect_bleedout_seconds, resurrect_channel_seconds)
## - Asymmetric Relic Pickup notifications & enemy Souls-like Shrine respawns

@export var local_2p_enabled: bool = false
@export var p1_controls_muscle: bool = true
@export var respawn_y_threshold: float = 1200.0
@export var starting_soul_essence: int = 150

@export_group("Muscle — Movement & Gravity")
@export_range(80.0, 650.0, 5.0) var muscle_move_speed: float = 265.0
@export_range(0.25, 0.85, 0.05) var muscle_walk_ratio: float = 0.48
@export_range(300.0, 4000.0, 50.0) var muscle_ground_accel: float = 1250.0
@export_range(-900.0, -250.0, 5.0) var muscle_jump_velocity: float = -515.0
@export_range(300.0, 3500.0, 20.0) var muscle_gravity_rise: float = 1380.0
@export_range(300.0, 4000.0, 20.0) var muscle_gravity_fall: float = 2150.0
@export_range(300.0, 1500.0, 20.0) var muscle_max_fall_speed: float = 840.0
@export_range(150.0, 800.0, 10.0) var muscle_dodge_speed: float = 365.0

@export_group("Muscle — Starting Vitals & Resources")
@export_range(20.0, 500.0, 5.0) var muscle_starting_hp: float = 150.0
@export_range(10.0, 400.0, 5.0) var muscle_starting_stamina: float = 110.0
@export_range(5.0, 120.0, 1.0) var muscle_stamina_regen: float = 36.0
@export_range(0.1, 3.0, 0.05) var muscle_stamina_regen_delay: float = 0.60
@export_range(0.0, 400.0, 5.0) var muscle_starting_mana: float = 0.0
@export_range(0.0, 80.0, 1.0) var muscle_mana_regen: float = 0.0

@export_group("Muscle — Climbing & Mantle (BotW-Style)")
@export var muscle_can_climb: bool = true
@export_range(40.0, 320.0, 5.0) var muscle_climb_speed: float = 138.0
@export_range(-650.0, -140.0, 10.0) var muscle_climb_jump_velocity: float = -360.0
@export_range(0.0, 60.0, 1.0) var muscle_climb_stamina_per_sec: float = 16.0
@export_range(0.0, 60.0, 1.0) var muscle_climb_jump_stamina_cost: float = 28.0
@export_range(0.0, 20.0, 0.5) var muscle_climb_idle_drain: float = 0.0
@export_range(0.15, 0.70, 0.02) var muscle_mantle_duration: float = 0.36
@export_range(0.3, 3.0, 0.1) var muscle_exhausted_regen_delay: float = 1.35

@export_group("Healer — Movement & Gravity")
@export_range(80.0, 700.0, 5.0) var healer_move_speed: float = 370.0
@export_range(0.25, 0.85, 0.05) var healer_walk_ratio: float = 0.50
@export_range(300.0, 5000.0, 50.0) var healer_ground_accel: float = 2900.0
@export_range(-950.0, -250.0, 5.0) var healer_jump_velocity: float = -565.0
@export_range(250.0, 3500.0, 20.0) var healer_gravity_rise: float = 960.0
@export_range(250.0, 4000.0, 20.0) var healer_gravity_fall: float = 1340.0
@export_range(250.0, 1500.0, 20.0) var healer_max_fall_speed: float = 540.0
@export_range(200.0, 1000.0, 10.0) var healer_dodge_speed: float = 650.0

@export_group("Healer — Starting Vitals & Resources")
@export_range(20.0, 500.0, 5.0) var healer_starting_hp: float = 90.0
@export_range(0.0, 400.0, 5.0) var healer_starting_stamina: float = 100.0
@export_range(0.0, 120.0, 1.0) var healer_stamina_regen: float = 34.0
@export_range(0.1, 3.0, 0.05) var healer_stamina_regen_delay: float = 0.65
@export_range(0.0, 400.0, 5.0) var healer_starting_mana: float = 120.0
@export_range(0.0, 80.0, 1.0) var healer_mana_regen: float = 16.0

@export_group("Fall Damage")
@export var fall_damage_enabled: bool = true
## Vertical fall distance (px) at or above which landing deals fall damage.
@export_range(60.0, 900.0, 10.0) var fall_damage_min_height: float = 260.0
## Base HP damage dealt when falling at or above fall_damage_min_height.
@export_range(0.0, 200.0, 1.0) var fall_damage_amount: float = 25.0
## Extra HP damage per 100px fallen past fall_damage_min_height (0 = flat damage).
@export_range(0.0, 100.0, 1.0) var fall_damage_per_100px: float = 10.0
## Multiplier applied to Healer's fall damage (1.0 = same as Muscle, 0.0 = immune).
@export_range(0.0, 2.0, 0.05) var healer_fall_damage_multiplier: float = 0.80

@export_group("Boss 3 Resurrection Tuning")
@export var resurrection_unlocked: bool = false
@export_range(1.0, 12.0, 0.5) var resurrect_bleedout_seconds: float = 5.0
@export_range(0.5, 6.0, 0.1) var resurrect_channel_seconds: float = 2.2

@onready var muscle: CharacterController = $Muscle
@onready var healer: CharacterController = $Healer
@onready var soul_tether: SoulTether = $SoulTether
@onready var coop_camera: CoopCamera2D = $CoopCamera2D
@onready var movement_hud: MovementHUD = $MovementHUD
@onready var muscle_spawn: Marker2D = $Spawns/MuscleSpawn
@onready var healer_spawn: Marker2D = $Spawns/HealerSpawn

var muscle_combat: CombatComponent = null
var healer_combat: CombatComponent = null
var muscle_kit: MuscleCombat = null
var healer_kit: HealerCombat = null
var shrine_menu: ShrineMenu = null

var shared_soul_essence: int = 150
var active_shrine: EmberShrine = null

var _muscle_was_bleeding_out: bool = false
var _shared_death_in_progress: bool = false
var _connected_enemy_ids: Dictionary = {}
var _net_sync_accumulator: float = 0.0


func _ready() -> void:
	shared_soul_essence = starting_soul_essence

	# Core scene bindings
	soul_tether.bind_characters(muscle, healer)
	coop_camera.bind_targets(muscle, healer)
	movement_hud.bind_context(muscle, healer, soul_tether)
	if movement_hud.has_method("bind_session"):
		movement_hud.call("bind_session", self)
	movement_hud.set_soul_essence(shared_soul_essence)

	muscle.heavy_landed.connect(coop_camera.add_trauma)
	healer.heavy_landed.connect(coop_camera.add_trauma)

	# Combat component & kit wiring
	muscle_combat = muscle.get_node_or_null("CombatComponent") as CombatComponent
	healer_combat = healer.get_node_or_null("CombatComponent") as CombatComponent
	muscle_kit = muscle.get_node_or_null("MuscleCombat") as MuscleCombat
	healer_kit = healer.get_node_or_null("HealerCombat") as HealerCombat

	# Apply all master engine tuning sliders and initialize starting vitals
	apply_tuning_sliders(true)

	if healer_kit != null:
		healer_kit.bind_partner(muscle)
		healer_kit.resurrection_unlocked = resurrection_unlocked
		healer_kit.resurrect_bleedout_seconds = resurrect_bleedout_seconds
		healer_kit.resurrect_channel_seconds = resurrect_channel_seconds
		healer_kit.resurrect_completed.connect(_on_muscle_resurrected)

	if muscle_combat != null:
		muscle_combat.died.connect(_on_muscle_died)
		muscle_combat.revived.connect(func(_body: Node2D): _muscle_was_bleeding_out = false)
		muscle_combat.parry_succeeded.connect(func(_atk: Node2D): coop_camera.add_trauma(0.45))

	if healer_combat != null:
		healer_combat.died.connect(_on_healer_died)

	# Build ShrineMenu modal & connect signals
	shrine_menu = ShrineMenu.new()
	shrine_menu.name = "ShrineMenu"
	add_child(shrine_menu)
	shrine_menu.bind_characters(muscle_combat, healer_combat)
	shrine_menu.set_soul_essence(shared_soul_essence)
	shrine_menu.souls_changed.connect(_on_shrine_souls_changed)
	shrine_menu.rest_requested.connect(_on_shrine_rest_requested)
	shrine_menu.closed.connect(_on_shrine_menu_closed)

	# HUD quick buttons
	movement_hud.ai_toggle_requested.connect(_toggle_local_2p_mode)
	movement_hud.swap_character_requested.connect(_swap_active_character)
	movement_hud.reset_requested.connect(_reset_characters)
	movement_hud.shrine_requested.connect(_open_active_shrine_menu)
	movement_hud.coop_lobby_requested.connect(func(): movement_hud.toggle_coop_lobby())

	# Wire Ember Shrines, Relic Pickups, Enemies, and Boss 3
	_wire_world_interactables()
	_wire_existing_enemies()
	var enemies_container := get_node_or_null("Enemies")
	if enemies_container != null:
		enemies_container.child_entered_tree.connect(_on_enemy_node_added)

	# Wire Online Co-op networking
	if CoopNetwork != null:
		CoopNetwork.peer_role_assigned.connect(_on_network_role_assigned)
		CoopNetwork.connection_state_changed.connect(func(_s: String): _apply_control_assignments())

	_apply_control_assignments()


func apply_tuning_sliders(refill_vitals: bool = false) -> void:
	## Synchronizes all Inspector / in-game engine sliders to Muscle & Healer profiles and stats.
	if muscle != null and muscle.profile != null:
		var mp := muscle.profile
		mp.max_run_speed = muscle_move_speed
		mp.walk_speed_ratio = muscle_walk_ratio
		mp.ground_acceleration = muscle_ground_accel
		mp.jump_velocity = muscle_jump_velocity
		mp.gravity_rise = muscle_gravity_rise
		mp.gravity_fall = muscle_gravity_fall
		mp.max_fall_speed = muscle_max_fall_speed
		mp.dodge_speed = muscle_dodge_speed
		mp.climb_speed = muscle_climb_speed
		mp.climb_jump_velocity = muscle_climb_jump_velocity
		mp.climb_stamina_per_sec = muscle_climb_stamina_per_sec
		mp.climb_jump_stamina_cost = muscle_climb_jump_stamina_cost
		mp.climb_idle_stamina_per_sec = muscle_climb_idle_drain
		mp.mantle_duration = muscle_mantle_duration
		mp.exhausted_regen_delay = muscle_exhausted_regen_delay
		mp.fall_damage_enabled = fall_damage_enabled
		mp.fall_damage_min_height = fall_damage_min_height
		mp.fall_damage_amount = fall_damage_amount
		mp.fall_damage_per_100px = fall_damage_per_100px
		if muscle.abilities != null:
			muscle.abilities.has_wall_climb = muscle_can_climb

	if healer != null and healer.profile != null:
		var hp := healer.profile
		hp.max_run_speed = healer_move_speed
		hp.walk_speed_ratio = healer_walk_ratio
		hp.ground_acceleration = healer_ground_accel
		hp.jump_velocity = healer_jump_velocity
		hp.gravity_rise = healer_gravity_rise
		hp.gravity_fall = healer_gravity_fall
		hp.max_fall_speed = healer_max_fall_speed
		hp.dodge_speed = healer_dodge_speed
		hp.fall_damage_enabled = fall_damage_enabled
		hp.fall_damage_min_height = fall_damage_min_height
		hp.fall_damage_amount = fall_damage_amount * healer_fall_damage_multiplier
		hp.fall_damage_per_100px = fall_damage_per_100px * healer_fall_damage_multiplier

	if muscle_combat != null and muscle_combat.stats != null:
		var ms := muscle_combat.stats
		var changed := (
			not is_equal_approx(ms.max_hp, muscle_starting_hp)
			or not is_equal_approx(ms.max_stamina, muscle_starting_stamina)
			or not is_equal_approx(ms.stamina_regen, muscle_stamina_regen)
			or not is_equal_approx(ms.stamina_regen_delay, muscle_stamina_regen_delay)
			or not is_equal_approx(ms.max_mana, muscle_starting_mana)
			or not is_equal_approx(ms.mana_regen, muscle_mana_regen)
		)
		ms.max_hp = muscle_starting_hp
		ms.max_stamina = muscle_starting_stamina
		ms.stamina_regen = muscle_stamina_regen
		ms.stamina_regen_delay = muscle_stamina_regen_delay
		ms.max_mana = muscle_starting_mana
		ms.mana_regen = muscle_mana_regen
		if refill_vitals:
			muscle_combat.reset_full()
		elif changed:
			muscle_combat.refresh_after_stat_change()

	if healer_combat != null and healer_combat.stats != null:
		var hs := healer_combat.stats
		var changed := (
			not is_equal_approx(hs.max_hp, healer_starting_hp)
			or not is_equal_approx(hs.max_stamina, healer_starting_stamina)
			or not is_equal_approx(hs.stamina_regen, healer_stamina_regen)
			or not is_equal_approx(hs.stamina_regen_delay, healer_stamina_regen_delay)
			or not is_equal_approx(hs.max_mana, healer_starting_mana)
			or not is_equal_approx(hs.mana_regen, healer_mana_regen)
		)
		hs.max_hp = healer_starting_hp
		hs.max_stamina = healer_starting_stamina
		hs.stamina_regen = healer_stamina_regen
		hs.stamina_regen_delay = healer_stamina_regen_delay
		hs.max_mana = healer_starting_mana
		hs.mana_regen = healer_mana_regen
		if refill_vitals:
			healer_combat.reset_full()
		elif changed:
			healer_combat.refresh_after_stat_change()


func _unhandled_input(event: InputEvent) -> void:
	if InputManager.is_edit_ui_mode:
		return
	if shrine_menu != null and shrine_menu.is_open():
		return
	if movement_hud != null and movement_hud.is_any_modal_open():
		return

	if event.is_action_pressed("dev_toggle_ai"):
		_toggle_local_2p_mode()
	elif event.is_action_pressed("dev_swap_character"):
		_swap_active_character()
	elif event.is_action_pressed("dev_reset_positions"):
		_reset_characters()
	elif event.is_action_pressed("dev_toggle_debug"):
		movement_hud.toggle_debug_overlay()


func _physics_process(delta: float) -> void:
	# Keep ALL Inspector & in-game engine tuning sliders live during playtesting
	apply_tuning_sliders(false)

	if healer_kit != null:
		healer_kit.resurrect_bleedout_seconds = resurrect_bleedout_seconds
		healer_kit.resurrect_channel_seconds = resurrect_channel_seconds

	# Safety pit recovery
	if muscle.global_position.y > respawn_y_threshold:
		muscle.reset_to_position(_get_respawn_position(&"muscle"))
	if healer.global_position.y > respawn_y_threshold:
		healer.reset_to_position(_get_respawn_position(&"healer"))

	# Stream local character transform over ENet when online co-op is active (~20 Hz)
	if CoopNetwork != null and CoopNetwork.is_online():
		_net_sync_accumulator += delta
		if _net_sync_accumulator >= 0.05:
			_net_sync_accumulator = 0.0
			var local_role: StringName = CoopNetwork.get_local_role()
			var local_char := muscle if local_role == &"muscle" else healer
			CoopNetwork.send_local_character_state(
				local_role,
				local_char.global_position,
				local_char.velocity,
				local_char.facing,
				local_char.get_state_name()
			)


# ------------------------------------------------------------------------------
# World Wiring: Shrines, Relics, Enemies & Boss 3
# ------------------------------------------------------------------------------

func _wire_world_interactables() -> void:
	for node in get_tree().get_nodes_in_group("ember_shrines"):
		var shrine := node as EmberShrine
		if shrine == null:
			continue
		if active_shrine == null:
			active_shrine = shrine
			shrine.is_active_checkpoint = true
		if not shrine.shrine_interacted.is_connected(_on_shrine_interacted):
			shrine.shrine_interacted.connect(_on_shrine_interacted)
		if not shrine.checkpoint_activated.is_connected(_on_checkpoint_activated):
			shrine.checkpoint_activated.connect(_on_checkpoint_activated)

	for node in get_tree().get_nodes_in_group("relic_pickups"):
		var relic := node as RelicPickup
		if relic == null:
			continue
		if not relic.relic_collected.is_connected(_on_relic_collected):
			relic.relic_collected.connect(_on_relic_collected)


func _wire_existing_enemies() -> void:
	for node in get_tree().get_nodes_in_group("enemies"):
		_connect_enemy_signals(node)


func _on_enemy_node_added(node: Node) -> void:
	call_deferred("_connect_enemy_signals", node)


func _connect_enemy_signals(node: Node) -> void:
	if not is_instance_valid(node):
		return
	var enemy := node as EnemyBase
	if enemy == null:
		return
	var eid := enemy.get_instance_id()
	if _connected_enemy_ids.has(eid):
		return
	_connected_enemy_ids[eid] = true

	if not enemy.died.is_connected(_on_enemy_died):
		enemy.died.connect(_on_enemy_died)

	var prelate := enemy as BossUndyingPrelate
	if prelate != null:
		if not prelate.boss_defeated.is_connected(_on_boss_defeated):
			prelate.boss_defeated.connect(_on_boss_defeated)
		if not prelate.resurrection_channel_started.is_connected(_on_boss_resurrect_started):
			prelate.resurrection_channel_started.connect(_on_boss_resurrect_started)


func _on_enemy_died(_enemy: EnemyBase, soul_reward: int) -> void:
	if soul_reward > 0:
		add_soul_essence(soul_reward)


func _on_boss_resurrect_started(_duration: float) -> void:
	movement_hud.show_toast(
		"THE UNDYING PRELATE CASTS RESURRECTION! HEAVY SMASH (Y) OR PARRY TO INTERRUPT!",
		Color(1.0, 0.78, 0.34, 1.0),
		3.6
	)
	coop_camera.add_trauma(0.4)


func _on_boss_defeated(boss_id: StringName) -> void:
	if boss_id == &"boss_3_prelate":
		resurrection_unlocked = true
		if healer_kit != null:
			healer_kit.resurrection_unlocked = true
		coop_camera.add_trauma(0.7)
		movement_hud.show_toast(
			"BOSS 3 DEFEATED! HEALER UNLOCKED RESURRECTION (%.1fs BLEED-OUT WINDOW)" % resurrect_bleedout_seconds,
			Color(1.0, 0.90, 0.42, 1.0),
			5.2
		)


func _on_relic_collected(_relic_id: StringName, target_role: StringName, display_name: String) -> void:
	var role_label := "MUSCLE" if target_role == &"muscle" else "HEALER"
	var accent := Color(0.98, 0.70, 0.32, 1.0) if target_role == &"muscle" else Color(0.45, 0.94, 1.0, 1.0)
	movement_hud.show_toast("RELIC UNLOCKED [%s]: %s" % [role_label, display_name], accent, 4.0)


# ------------------------------------------------------------------------------
# Shared Death & Boss 3 Resurrection Twist
# ------------------------------------------------------------------------------

func _on_muscle_died(_owner_body: Node2D) -> void:
	if _shared_death_in_progress:
		return

	# Post-Boss 3 Twist: Muscle enters a tunable bleed-out window if Healer is alive!
	var healer_alive := healer_combat != null and healer_combat.current_hp > 0.0 and not healer_combat.is_downed
	if resurrection_unlocked and healer_alive and not _muscle_was_bleeding_out and muscle_combat != null:
		_muscle_was_bleeding_out = true
		muscle_combat.enter_downed(resurrect_bleedout_seconds)
		coop_camera.add_trauma(0.5)

		# In Solo Switch mode, immediately hand control to Healer so player can attempt the clutch revive
		if not local_2p_enabled and (CoopNetwork == null or not CoopNetwork.is_online()) and p1_controls_muscle:
			p1_controls_muscle = false
			_apply_control_assignments()

		movement_hud.show_toast(
			"MUSCLE DOWNED! %.1fs — HEALER PRESS X TO CHANNEL RESURRECTION (MOVE TO CANCEL)" % resurrect_bleedout_seconds,
			Color(1.0, 0.80, 0.36, 1.0),
			4.0
		)
		return

	# Before Boss 3 OR bleed-out expired -> Strict Shared Death
	_trigger_shared_death("MUSCLE FELL — SHARED SOUL DEATH!")


func _on_healer_died(_owner_body: Node2D) -> void:
	if _shared_death_in_progress:
		return
	# Core GDD Rule: Healer dying is ALWAYS instant Shared Death even post-Boss 3
	_trigger_shared_death("HEALER FELL — INSTANT SHARED SOUL DEATH!")


func _on_muscle_resurrected(_revived_body: Node2D) -> void:
	_muscle_was_bleeding_out = false
	coop_camera.add_trauma(0.35)
	movement_hud.show_toast("MUSCLE RESURRECTED! THE SOUL TETHER HOLDS!", Color(0.48, 1.0, 0.80, 1.0), 3.0)


func _trigger_shared_death(reason_text: String) -> void:
	_shared_death_in_progress = true
	_muscle_was_bleeding_out = false
	coop_camera.add_trauma(0.85)
	movement_hud.show_toast("%s RESPAWNING AT EMBER SHRINE..." % reason_text, Color(1.0, 0.36, 0.34, 1.0), 3.4)
	call_deferred("_complete_shared_respawn")


func _complete_shared_respawn() -> void:
	await get_tree().create_timer(1.1).timeout
	_respawn_at_shrine()
	_shared_death_in_progress = false


func _respawn_at_shrine() -> void:
	muscle.reset_to_position(_get_respawn_position(&"muscle"))
	healer.reset_to_position(_get_respawn_position(&"healer"))
	if muscle_combat != null:
		muscle_combat.reset_full()
	if healer_combat != null:
		healer_combat.reset_full()
	_reset_world_enemies()


func _reset_world_enemies() -> void:
	for node in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(node) and node.has_method("reset_to_spawn"):
			node.call("reset_to_spawn")


func _get_respawn_position(role_id: StringName) -> Vector2:
	if active_shrine != null and is_instance_valid(active_shrine):
		return active_shrine.get_respawn_position(role_id)
	return muscle_spawn.global_position if role_id == &"muscle" else healer_spawn.global_position


# ------------------------------------------------------------------------------
# Ember Shrine & Shared Soul Essence Economy
# ------------------------------------------------------------------------------

func add_soul_essence(amount: int) -> void:
	shared_soul_essence = maxi(0, shared_soul_essence + amount)
	movement_hud.set_soul_essence(shared_soul_essence)
	if shrine_menu != null and shrine_menu.soul_essence != shared_soul_essence:
		shrine_menu.set_soul_essence(shared_soul_essence)


func _on_shrine_souls_changed(new_amount: int) -> void:
	shared_soul_essence = maxi(0, new_amount)
	movement_hud.set_soul_essence(shared_soul_essence)


func _on_checkpoint_activated(shrine: EmberShrine) -> void:
	active_shrine = shrine
	movement_hud.show_toast("CHECKPOINT LIT: %s" % shrine.shrine_name.to_upper(), Color(1.0, 0.74, 0.30, 1.0), 2.8)


func _on_shrine_interacted(shrine: EmberShrine) -> void:
	active_shrine = shrine
	_open_active_shrine_menu()


func _open_active_shrine_menu() -> void:
	if shrine_menu == null:
		return
	if shrine_menu.is_open():
		shrine_menu.close_menu()
		return
	var title := active_shrine.shrine_name if active_shrine != null else "SANCTUARY EMBER SHRINE"
	shrine_menu.set_soul_essence(shared_soul_essence)
	shrine_menu.open_menu(title)
	movement_hud.set_external_modal_open(true)


func _on_shrine_menu_closed() -> void:
	movement_hud.set_external_modal_open(false)


func _on_shrine_rest_requested() -> void:
	_muscle_was_bleeding_out = false
	_reset_world_enemies()
	movement_hud.show_toast("RESTED AT EMBER SHRINE — VITALS & WORLD RENEWED", Color(0.46, 0.96, 0.72, 1.0), 2.6)


# ------------------------------------------------------------------------------
# Control Assignments (Solo Switch / 2P Local / Online Host-Client Co-op)
# ------------------------------------------------------------------------------

func _on_network_role_assigned(role_id: StringName) -> void:
	p1_controls_muscle = (role_id == &"muscle")
	local_2p_enabled = false
	_apply_control_assignments()


func _toggle_local_2p_mode() -> void:
	if CoopNetwork != null and CoopNetwork.is_online():
		movement_hud.show_toast("DISCONNECT ONLINE CO-OP TO TOGGLE LOCAL 2P", Color(0.95, 0.72, 0.40, 1.0), 2.2)
		return
	local_2p_enabled = not local_2p_enabled
	_apply_control_assignments()


func _swap_active_character() -> void:
	if CoopNetwork != null and CoopNetwork.is_online():
		movement_hud.show_toast("ROLE LOCKED IN ONLINE CO-OP", Color(0.76, 0.84, 1.0, 1.0), 2.0)
		return
	p1_controls_muscle = not p1_controls_muscle
	_apply_control_assignments()


func _apply_control_assignments() -> void:
	if CoopNetwork != null and CoopNetwork.is_online():
		var local_is_muscle: bool = CoopNetwork.get_local_role() == &"muscle"
		p1_controls_muscle = local_is_muscle
		var local_char := muscle if local_is_muscle else healer
		var remote_char := healer if local_is_muscle else muscle
		local_char.control_mode = CharacterController.ControlMode.PLAYER_1
		remote_char.control_mode = CharacterController.ControlMode.STANDBY
		coop_camera.set_solo_focus(local_char)
		movement_hud.update_mode_banner(true, p1_controls_muscle)
		return

	var primary := muscle if p1_controls_muscle else healer
	var secondary := healer if p1_controls_muscle else muscle

	primary.control_mode = CharacterController.ControlMode.PLAYER_1
	if local_2p_enabled:
		secondary.control_mode = CharacterController.ControlMode.PLAYER_2
		coop_camera.set_dual_framing()
	else:
		# Inactive character stays right where you left them for asymmetric puzzles
		secondary.control_mode = CharacterController.ControlMode.STANDBY
		coop_camera.set_solo_focus(primary)

	movement_hud.update_mode_banner(not local_2p_enabled, p1_controls_muscle)


func _reset_characters() -> void:
	_muscle_was_bleeding_out = false
	_respawn_at_shrine()
