class_name CharacterVisualDriver
extends Node2D
## Base visual & animation bridge decoupling CharacterController physics from rendering.
## Swap PlaceholderVisualDriver for SpineVisualDriver on any character scene without
## touching movement physics, i-frame logic, or Soul Tether wiring.

@export var tether_anchor_path: NodePath = NodePath("TetherAnchor")

var _facing: int = 1
var _invulnerable: bool = false


func set_facing(dir: int) -> void:
	if dir == 0:
		return
	_facing = 1 if dir > 0 else -1


func set_motion_state(
	_state_name: StringName,
	_speed_ratio: float,
	_dodge_progress: float,
	_velocity: Vector2
) -> void:
	pass


func set_invulnerable(active: bool) -> void:
	_invulnerable = active


func on_jump() -> void:
	pass


func on_land(_impact_speed: float, _is_heavy: bool) -> void:
	pass


func on_footstep(_is_heavy: bool) -> void:
	pass


func on_dodge_start(_style: MovementProfile.DodgeStyle, _dir: int) -> void:
	pass


func get_tether_anchor_global_position() -> Vector2:
	var anchor := get_node_or_null(tether_anchor_path) as Node2D
	if anchor != null:
		return anchor.global_position
	return global_position + Vector2(0.0, -28.0)
