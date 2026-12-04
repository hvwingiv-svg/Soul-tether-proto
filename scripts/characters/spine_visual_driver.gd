class_name SpineVisualDriver
extends CharacterVisualDriver
## Drop-in Spine2D (spine-godot) animation bridge.
##
## How to switch a character from PlaceholderVisualDriver to Spine:
## 1. Replace (or disable) PlaceholderVisualDriver with a SpineVisualDriver node.
## 2. Add a SpineSprite child node (with your imported SpineSkeletonDataResource)
##    and point `spine_sprite_path` to it.
## 3. Map your Spine animation names in `animation_map` in the Inspector.
## 4. Optionally set `tether_bone_name` (e.g., "chest" or "soul_anchor") so the
##    Soul Tether snaps directly to that animated Spine bone.
##
## NOTE: Typed as Node2D rather than SpineSprite so this script compiles cleanly
## both in spine-godot builds and vanilla Godot builds before Spine assets exist.

@export var spine_sprite_path: NodePath = NodePath("SpineSprite")
@export var animation_track: int = 0
@export var default_mix_duration: float = 0.12
## Optional Spine bone name for exact Soul Tether attachment (falls back to TetherAnchor Marker2D).
@export var tether_bone_name: String = "soul_anchor"

@export var animation_map: Dictionary = {
	&"idle": "idle",
	&"run": "run",
	&"jump": "jump",
	&"fall": "fall",
	&"dodge_startup": "dodge_start",
	&"dodge_active": "dodge",
	&"dodge_recovery": "dodge_recover",
	&"land": "land",
}

@export var looping_states: Array[StringName] = [&"idle", &"run", &"fall"]

var _spine_sprite: Node2D = null
var _current_state: StringName = &""


func _ready() -> void:
	_spine_sprite = get_node_or_null(spine_sprite_path) as Node2D
	if _spine_sprite != null and _spine_sprite.has_method("get_animation_state"):
		var anim_state = _spine_sprite.call("get_animation_state")
		if anim_state != null and anim_state.has_method("get_data"):
			var state_data = anim_state.call("get_data")
			if state_data != null and state_data.has_method("set_default_mix"):
				state_data.call("set_default_mix", default_mix_duration)


func set_facing(dir: int) -> void:
	super.set_facing(dir)
	if _spine_sprite == null:
		return
	if _spine_sprite.has_method("get_skeleton"):
		var skeleton = _spine_sprite.call("get_skeleton")
		if skeleton != null and skeleton.has_method("set_scale_x"):
			skeleton.call("set_scale_x", float(_facing))
			return
	_spine_sprite.scale.x = absf(_spine_sprite.scale.x) * float(_facing)


func set_motion_state(
	state_name: StringName,
	speed_ratio: float,
	_dodge_progress: float,
	_velocity: Vector2
) -> void:
	if _spine_sprite == null or state_name == _current_state:
		return
	_current_state = state_name

	var anim_name: String = str(animation_map.get(state_name, String(state_name)))
	var loop := state_name in looping_states
	_play_spine_animation(anim_name, loop, speed_ratio if state_name == &"run" else 1.0)


func set_invulnerable(active: bool) -> void:
	super.set_invulnerable(active)
	if _spine_sprite != null:
		_spine_sprite.modulate = Color(0.75, 0.96, 1.0, 0.65) if active else Color.WHITE


func get_tether_anchor_global_position() -> Vector2:
	if _spine_sprite != null and not tether_bone_name.is_empty():
		if _spine_sprite.has_method("get_skeleton"):
			var skeleton = _spine_sprite.call("get_skeleton")
			if skeleton != null and skeleton.has_method("find_bone"):
				var bone = skeleton.call("find_bone", tether_bone_name)
				if bone != null and bone.has_method("get_world_x") and bone.has_method("get_world_y"):
					var local_bone := Vector2(float(bone.call("get_world_x")), float(bone.call("get_world_y")))
					return _spine_sprite.to_global(local_bone)
	return super.get_tether_anchor_global_position()


func _play_spine_animation(anim_name: String, loop: bool, time_scale: float = 1.0) -> void:
	if not _spine_sprite.has_method("get_animation_state"):
		return
	var anim_state = _spine_sprite.call("get_animation_state")
	if anim_state == null or not anim_state.has_method("set_animation"):
		return
	var entry = anim_state.call("set_animation", anim_name, loop, animation_track)
	if entry != null and entry.has_method("set_time_scale"):
		entry.call("set_time_scale", clampf(time_scale, 0.5, 1.8))
