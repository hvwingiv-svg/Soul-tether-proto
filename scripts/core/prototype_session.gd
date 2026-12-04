class_name PrototypeSession
extends Node2D
## Coordinates Muscle, Healer, SoulTether, CoopCamera2D, and MovementHUD.
## Default mode is SOLO SWITCH: switch freely between Muscle & Healer (Q / SWAP)
## while the inactive character stays put where you left them for asymmetric puzzles.
## Optional 2P Local Co-op testing can still be toggled with Tab / 2P.

@export var local_2p_enabled: bool = false
@export var p1_controls_muscle: bool = true
@export var respawn_y_threshold: float = 1200.0

@onready var muscle: CharacterController = $Muscle
@onready var healer: CharacterController = $Healer
@onready var soul_tether: SoulTether = $SoulTether
@onready var coop_camera: CoopCamera2D = $CoopCamera2D
@onready var movement_hud: MovementHUD = $MovementHUD
@onready var muscle_spawn: Marker2D = $Spawns/MuscleSpawn
@onready var healer_spawn: Marker2D = $Spawns/HealerSpawn


func _ready() -> void:
	soul_tether.bind_characters(muscle, healer)
	coop_camera.bind_targets(muscle, healer)
	movement_hud.bind_context(muscle, healer, soul_tether)

	muscle.heavy_landed.connect(coop_camera.add_trauma)
	healer.heavy_landed.connect(coop_camera.add_trauma)

	movement_hud.ai_toggle_requested.connect(_toggle_local_2p_mode)
	movement_hud.swap_character_requested.connect(_swap_active_character)
	movement_hud.reset_requested.connect(_reset_characters)

	_apply_control_assignments()


func _unhandled_input(event: InputEvent) -> void:
	if InputManager.is_edit_ui_mode:
		return
	if event.is_action_pressed("dev_toggle_ai"):
		_toggle_local_2p_mode()
	elif event.is_action_pressed("dev_swap_character"):
		_swap_active_character()
	elif event.is_action_pressed("dev_reset_positions"):
		_reset_characters()
	elif event.is_action_pressed("dev_toggle_debug"):
		movement_hud.toggle_debug_overlay()


func _toggle_local_2p_mode() -> void:
	local_2p_enabled = not local_2p_enabled
	_apply_control_assignments()


func _swap_active_character() -> void:
	p1_controls_muscle = not p1_controls_muscle
	_apply_control_assignments()


func _physics_process(_delta: float) -> void:
	if muscle.global_position.y > respawn_y_threshold:
		muscle.reset_to_position(muscle_spawn.global_position)
	if healer.global_position.y > respawn_y_threshold:
		healer.reset_to_position(healer_spawn.global_position)


func _apply_control_assignments() -> void:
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
	muscle.reset_to_position(muscle_spawn.global_position)
	healer.reset_to_position(healer_spawn.global_position)
