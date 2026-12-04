extends Node
## Global VFX helper autoload (designed to be registered as `VfxManager` in project.godot).
## Spawns self-freeing VfxBurst instances cleanly onto the active scene tree with null-safety.


func spawn_burst(
	effect_type: VfxBurst.EffectType,
	world_pos: Vector2,
	scale_mult: float = 1.0,
	direction: Vector2 = Vector2.RIGHT
) -> void:
	if not is_inside_tree():
		return
	var tree := get_tree()
	if tree == null:
		return
	var parent_node: Node = tree.current_scene
	if parent_node == null or not is_instance_valid(parent_node):
		parent_node = tree.root
	if parent_node == null or not is_instance_valid(parent_node):
		return

	var burst := VfxBurst.new()
	burst.setup(effect_type, maxf(0.1, scale_mult), direction)
	parent_node.add_child(burst)
	burst.global_position = world_pos


func spawn_hit_sparks(
	pos: Vector2,
	dir: Vector2 = Vector2.RIGHT,
	scale_mult: float = 1.0
) -> void:
	spawn_burst(VfxBurst.EffectType.SLASH_SPARKS, pos, scale_mult, dir)


func spawn_heavy_explosion(pos: Vector2, scale_mult: float = 1.0) -> void:
	spawn_burst(VfxBurst.EffectType.HEAVY_SMASH, pos, scale_mult, Vector2.UP)


func spawn_parry_flash(pos: Vector2, scale_mult: float = 1.0) -> void:
	spawn_burst(VfxBurst.EffectType.PARRY_BURST, pos, scale_mult, Vector2.RIGHT)


func spawn_taunt_wave(pos: Vector2, scale_mult: float = 1.0) -> void:
	spawn_burst(VfxBurst.EffectType.TAUNT_WAVE, pos, scale_mult, Vector2.RIGHT)


func spawn_heal_bloom(pos: Vector2, scale_mult: float = 1.0) -> void:
	spawn_burst(VfxBurst.EffectType.HEAL_BLOOM, pos, scale_mult, Vector2.UP)


func spawn_empower_burst(pos: Vector2, scale_mult: float = 1.0) -> void:
	spawn_burst(VfxBurst.EffectType.EMPOWER_AURA, pos, scale_mult, Vector2.UP)


func spawn_shield_snap(pos: Vector2, scale_mult: float = 1.0) -> void:
	spawn_burst(VfxBurst.EffectType.SHIELD_WARD, pos, scale_mult, Vector2.RIGHT)


func spawn_stasis_wave(pos: Vector2, scale_mult: float = 1.0) -> void:
	spawn_burst(VfxBurst.EffectType.STASIS_PULSE, pos, scale_mult, Vector2.RIGHT)


func spawn_crystal_shatter(pos: Vector2, scale_mult: float = 1.0) -> void:
	spawn_burst(VfxBurst.EffectType.CRYSTAL_SHATTER, pos, scale_mult, Vector2.UP)


func spawn_landing_dust(pos: Vector2, heavy: bool = false) -> void:
	var scale_val := 1.35 if heavy else 0.78
	spawn_burst(VfxBurst.EffectType.LANDING_DUST, pos, scale_val, Vector2.UP)


func spawn_resurrect_pillar(pos: Vector2, scale_mult: float = 1.0) -> void:
	spawn_burst(VfxBurst.EffectType.RESURRECT_RITUAL, pos, scale_mult, Vector2.UP)


func spawn_relic_celebration(pos: Vector2, scale_mult: float = 1.0) -> void:
	spawn_burst(VfxBurst.EffectType.RELIC_UNLOCK, pos, scale_mult, Vector2.UP)
