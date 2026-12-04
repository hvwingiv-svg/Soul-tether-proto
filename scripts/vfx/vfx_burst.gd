class_name VfxBurst
extends Node2D
## Self-freeing procedural VFX burst renderer for Soul Tether.
## Supports 12 distinct Gothic (Muscle) and Luminous Fantasy (Healer / World) effects
## with crisp antialiased geometry, layered bloom, easing curves, and zero external dependencies.

enum EffectType {
	SLASH_SPARKS,
	HEAVY_SMASH,
	PARRY_BURST,
	TAUNT_WAVE,
	HEAL_BLOOM,
	EMPOWER_AURA,
	SHIELD_WARD,
	STASIS_PULSE,
	CRYSTAL_SHATTER,
	LANDING_DUST,
	RESURRECT_RITUAL,
	RELIC_UNLOCK,
}

@export var effect_type: EffectType = EffectType.SLASH_SPARKS
@export var scale_mult: float = 1.0
@export var direction: Vector2 = Vector2.RIGHT

var _elapsed: float = 0.0
var _duration: float = 0.5
var _initialized: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _particles: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _orbitals: Array[Dictionary] = []


func setup(
	p_effect_type: EffectType,
	p_scale_mult: float = 1.0,
	p_direction: Vector2 = Vector2.RIGHT
) -> void:
	effect_type = p_effect_type
	scale_mult = maxf(0.1, p_scale_mult)
	direction = p_direction.normalized() if p_direction.length_squared() > 0.0001 else Vector2.RIGHT
	_initialize_burst()


func _ready() -> void:
	z_index = 45
	if not _initialized:
		_initialize_burst()


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= _duration:
		queue_free()
		return

	_update_particles(delta)
	queue_redraw()


func _initialize_burst() -> void:
	_initialized = true
	_elapsed = 0.0
	_particles.clear()
	_rings.clear()
	_orbitals.clear()
	_rng.randomize()

	match effect_type:
		EffectType.SLASH_SPARKS:
			_build_slash_sparks()
		EffectType.HEAVY_SMASH:
			_build_heavy_smash()
		EffectType.PARRY_BURST:
			_build_parry_burst()
		EffectType.TAUNT_WAVE:
			_build_taunt_wave()
		EffectType.HEAL_BLOOM:
			_build_heal_bloom()
		EffectType.EMPOWER_AURA:
			_build_empower_aura()
		EffectType.SHIELD_WARD:
			_build_shield_ward()
		EffectType.STASIS_PULSE:
			_build_stasis_pulse()
		EffectType.CRYSTAL_SHATTER:
			_build_crystal_shatter()
		EffectType.LANDING_DUST:
			_build_landing_dust()
		EffectType.RESURRECT_RITUAL:
			_build_resurrect_ritual()
		EffectType.RELIC_UNLOCK:
			_build_relic_unlock()

	queue_redraw()


func _build_slash_sparks() -> void:
	_duration = 0.34
	var base_angle := direction.angle()

	_add_ring(0.0, 0.20, 6.0, 36.0, Color(1.0, 0.72, 0.30, 0.92), 3.2, 0.6, &"circle")
	_add_ring(0.02, 0.16, 4.0, 24.0, Color(0.95, 0.97, 1.0, 0.95), 2.0, 0.4, &"circle")

	for i in range(15):
		var spread := _rng.randf_range(-1.15, 1.15)
		if i < 4:
			spread = _rng.randf_range(-0.32, 0.32)
		var ang := base_angle + spread
		var spd := _rng.randf_range(150.0, 420.0) * scale_mult
		var col := Color(1.0, 0.68, 0.24, 1.0)
		if i % 3 == 0:
			col = Color(0.92, 0.96, 1.0, 1.0)
		elif i % 3 == 2:
			col = Color(0.96, 0.42, 0.14, 1.0)
		_particles.append({
			"kind": &"spark",
			"pos": Vector2.from_angle(ang) * _rng.randf_range(2.0, 10.0) * scale_mult,
			"vel": Vector2.from_angle(ang) * spd,
			"gravity": 260.0 * scale_mult,
			"drag": 4.2,
			"size": _rng.randf_range(2.0, 3.8) * scale_mult,
			"trail": _rng.randf_range(10.0, 22.0) * scale_mult,
			"life": _rng.randf_range(0.16, 0.32),
			"age": 0.0,
			"color": col,
			"rot": ang,
			"spin": 0.0,
		})


func _build_heavy_smash() -> void:
	_duration = 0.68

	_add_ring(0.0, 0.40, 14.0, 138.0, Color(1.0, 0.62, 0.20, 0.95), 8.0, 1.2, &"circle")
	_add_ring(0.03, 0.48, 12.0, 168.0, Color(0.84, 0.86, 0.92, 0.68), 4.5, 0.8, &"wavy")
	_add_ring(0.0, 0.22, 8.0, 74.0, Color(1.0, 0.95, 0.78, 0.98), 5.0, 0.8, &"circle")

	# Angular gothic stone & masonry debris chunks
	for i in range(13):
		var ang := _rng.randf_range(-PI * 0.96, -PI * 0.04)
		if i % 4 == 0:
			ang = _rng.randf_range(0.0, TAU)
		var spd := _rng.randf_range(160.0, 410.0) * scale_mult
		var shade := _rng.randf_range(0.24, 0.40)
		_particles.append({
			"kind": &"stone",
			"pos": Vector2(_rng.randf_range(-16.0, 16.0), _rng.randf_range(-10.0, 6.0)) * scale_mult,
			"vel": Vector2.from_angle(ang) * spd,
			"gravity": 660.0 * scale_mult,
			"drag": 1.1,
			"size": _rng.randf_range(6.0, 13.0) * scale_mult,
			"aspect": _rng.randf_range(0.55, 0.95),
			"life": _rng.randf_range(0.42, 0.66),
			"age": 0.0,
			"color": Color(shade, shade * 1.04, shade * 1.18, 1.0),
			"edge_color": Color(0.72, 0.74, 0.80, 0.85),
			"rot": _rng.randf_range(0.0, TAU),
			"spin": _rng.randf_range(-11.0, 11.0),
		})

	# Forge-amber impact embers
	for i in range(18):
		var ang := _rng.randf_range(0.0, TAU)
		var spd := _rng.randf_range(120.0, 390.0) * scale_mult
		var col := Color(1.0, 0.68, 0.22, 1.0) if i % 2 == 0 else Color(0.96, 0.38, 0.14, 1.0)
		_particles.append({
			"kind": &"spark",
			"pos": Vector2.from_angle(ang) * _rng.randf_range(4.0, 18.0) * scale_mult,
			"vel": Vector2.from_angle(ang) * spd + Vector2(0.0, -70.0 * scale_mult),
			"gravity": 210.0 * scale_mult,
			"drag": 3.0,
			"size": _rng.randf_range(2.2, 4.4) * scale_mult,
			"trail": _rng.randf_range(10.0, 24.0) * scale_mult,
			"life": _rng.randf_range(0.28, 0.56),
			"age": 0.0,
			"color": col,
			"rot": ang,
			"spin": 0.0,
		})

	# Ground ash/smoke puffs
	for i in range(7):
		var ang := _rng.randf_range(0.0, TAU)
		var spd := _rng.randf_range(45.0, 135.0) * scale_mult
		_particles.append({
			"kind": &"dust",
			"pos": Vector2.from_angle(ang) * _rng.randf_range(4.0, 16.0) * scale_mult,
			"vel": Vector2.from_angle(ang) * spd,
			"gravity": -30.0 * scale_mult,
			"drag": 3.6,
			"size": _rng.randf_range(10.0, 20.0) * scale_mult,
			"grow": 1.65,
			"life": _rng.randf_range(0.35, 0.58),
			"age": 0.0,
			"color": Color(0.42, 0.44, 0.50, 0.62),
			"rot": 0.0,
			"spin": 0.0,
		})


func _build_parry_burst() -> void:
	_duration = 0.48

	_add_ring(0.0, 0.38, 10.0, 128.0, Color(1.0, 0.84, 0.28, 0.96), 6.2, 0.8, &"circle")
	_add_ring(0.03, 0.30, 8.0, 88.0, Color(1.0, 0.98, 0.88, 0.98), 4.2, 0.6, &"circle")

	for i in range(18):
		var ang := (float(i) / 18.0) * TAU + _rng.randf_range(-0.14, 0.14)
		var spd := _rng.randf_range(210.0, 480.0) * scale_mult
		var col := Color(1.0, 0.88, 0.38, 1.0) if i % 2 == 0 else Color(1.0, 0.98, 0.90, 1.0)
		_particles.append({
			"kind": &"spark",
			"pos": Vector2.from_angle(ang) * _rng.randf_range(4.0, 12.0) * scale_mult,
			"vel": Vector2.from_angle(ang) * spd,
			"gravity": 90.0 * scale_mult,
			"drag": 4.4,
			"size": _rng.randf_range(2.2, 4.0) * scale_mult,
			"trail": _rng.randf_range(14.0, 28.0) * scale_mult,
			"life": _rng.randf_range(0.22, 0.42),
			"age": 0.0,
			"color": col,
			"rot": ang,
			"spin": 0.0,
		})


func _build_taunt_wave() -> void:
	_duration = 0.62

	# 3 staggered aggressive blood-crimson battle-cry shockwaves
	_add_ring(0.0, 0.46, 18.0, 320.0, Color(0.92, 0.16, 0.24, 0.94), 7.5, 1.2, &"wavy")
	_add_ring(0.08, 0.44, 14.0, 265.0, Color(1.0, 0.34, 0.26, 0.86), 5.2, 0.9, &"circle")
	_add_ring(0.16, 0.42, 12.0, 210.0, Color(0.68, 0.08, 0.18, 0.82), 4.0, 0.7, &"wavy")

	for i in range(16):
		var ang := (float(i) / 16.0) * TAU + _rng.randf_range(-0.12, 0.12)
		var spd := _rng.randf_range(240.0, 480.0) * scale_mult
		var col := Color(0.96, 0.20, 0.26, 0.95) if i % 2 == 0 else Color(1.0, 0.48, 0.32, 0.95)
		_particles.append({
			"kind": &"spark",
			"pos": Vector2.from_angle(ang) * _rng.randf_range(10.0, 22.0) * scale_mult,
			"vel": Vector2.from_angle(ang) * spd,
			"gravity": 0.0,
			"drag": 3.4,
			"size": _rng.randf_range(2.6, 4.4) * scale_mult,
			"trail": _rng.randf_range(18.0, 34.0) * scale_mult,
			"life": _rng.randf_range(0.24, 0.44),
			"age": 0.0,
			"color": col,
			"rot": ang,
			"spin": 0.0,
		})


func _build_heal_bloom() -> void:
	_duration = 0.78

	_add_ring(0.0, 0.50, 10.0, 84.0, Color(0.36, 0.96, 0.80, 0.92), 4.5, 0.8, &"circle")
	_add_ring(0.08, 0.46, 8.0, 62.0, Color(0.55, 0.94, 1.0, 0.75), 2.8, 0.5, &"circle")

	# Rising luminous emerald-cyan petals
	for i in range(13):
		var col := Color(0.34, 0.96, 0.76, 0.94) if i % 2 == 0 else Color(0.48, 0.95, 1.0, 0.94)
		_particles.append({
			"kind": &"petal",
			"pos": Vector2(_rng.randf_range(-34.0, 34.0), _rng.randf_range(-12.0, 18.0)) * scale_mult,
			"vel": Vector2(_rng.randf_range(-28.0, 28.0), _rng.randf_range(-135.0, -65.0)) * scale_mult,
			"gravity": -18.0 * scale_mult,
			"drag": 1.4,
			"size": _rng.randf_range(5.5, 9.5) * scale_mult,
			"sway_amp": _rng.randf_range(18.0, 42.0) * scale_mult,
			"sway_freq": _rng.randf_range(4.0, 7.2),
			"phase": _rng.randf_range(0.0, TAU),
			"life": _rng.randf_range(0.48, 0.76),
			"age": 0.0,
			"color": col,
			"rot": _rng.randf_range(-0.6, 0.6),
			"spin": _rng.randf_range(-2.6, 2.6),
		})

	# Soft rising spirit motes
	for i in range(14):
		var col := Color(0.76, 1.0, 0.94, 0.96) if i % 2 == 0 else Color(0.42, 0.92, 1.0, 0.92)
		_particles.append({
			"kind": &"mote",
			"pos": Vector2(_rng.randf_range(-28.0, 28.0), _rng.randf_range(-18.0, 16.0)) * scale_mult,
			"vel": Vector2(_rng.randf_range(-36.0, 36.0), _rng.randf_range(-155.0, -55.0)) * scale_mult,
			"gravity": -25.0 * scale_mult,
			"drag": 1.8,
			"size": _rng.randf_range(2.2, 4.4) * scale_mult,
			"phase": _rng.randf_range(0.0, TAU),
			"life": _rng.randf_range(0.42, 0.74),
			"age": 0.0,
			"color": col,
			"rot": 0.0,
			"spin": 0.0,
		})


func _build_empower_aura() -> void:
	_duration = 0.76

	_add_ring(0.0, 0.46, 14.0, 94.0, Color(1.0, 0.84, 0.30, 0.94), 5.0, 0.9, &"circle")
	_add_ring(0.07, 0.40, 10.0, 68.0, Color(1.0, 0.96, 0.76, 0.90), 3.0, 0.6, &"circle")

	# Ascending golden flame wisps
	for i in range(11):
		var col := Color(1.0, 0.80, 0.24, 0.94) if i % 2 == 0 else Color(1.0, 0.62, 0.16, 0.90)
		_particles.append({
			"kind": &"wisp",
			"pos": Vector2(_rng.randf_range(-34.0, 34.0), _rng.randf_range(-6.0, 20.0)) * scale_mult,
			"vel": Vector2(_rng.randf_range(-18.0, 18.0), _rng.randf_range(-170.0, -90.0)) * scale_mult,
			"gravity": -45.0 * scale_mult,
			"drag": 1.2,
			"size": _rng.randf_range(7.0, 13.0) * scale_mult,
			"sway_amp": _rng.randf_range(12.0, 26.0) * scale_mult,
			"sway_freq": _rng.randf_range(5.5, 9.0),
			"phase": _rng.randf_range(0.0, TAU),
			"life": _rng.randf_range(0.42, 0.72),
			"age": 0.0,
			"color": col,
			"rot": 0.0,
			"spin": 0.0,
		})

	# Upward golden buff chevrons
	for i in range(8):
		var col := Color(1.0, 0.92, 0.48, 0.98) if i % 2 == 0 else Color(1.0, 0.98, 0.84, 0.96)
		_particles.append({
			"kind": &"chevron",
			"pos": Vector2(_rng.randf_range(-38.0, 38.0), _rng.randf_range(-12.0, 22.0)) * scale_mult,
			"vel": Vector2(0.0, _rng.randf_range(-145.0, -85.0)) * scale_mult,
			"gravity": -30.0 * scale_mult,
			"drag": 1.4,
			"size": _rng.randf_range(6.5, 11.0) * scale_mult,
			"life": _rng.randf_range(0.44, 0.74),
			"age": 0.0,
			"color": col,
			"rot": 0.0,
			"spin": 0.0,
		})


func _build_shield_ward() -> void:
	_duration = 0.58

	# Snappy hexagonal crystalline cyan barrier + outer rim ring
	_add_ring(0.0, 0.44, 16.0, 78.0, Color(0.32, 0.94, 1.0, 0.96), 4.6, 1.0, &"hex")
	_add_ring(0.02, 0.48, 12.0, 88.0, Color(0.76, 0.98, 1.0, 0.88), 2.8, 0.6, &"circle")
	_add_ring(0.06, 0.36, 10.0, 58.0, Color(0.45, 0.84, 1.0, 0.72), 2.4, 0.5, &"hex")

	# 6 orbiting crystalline spirit runes
	for i in range(6):
		_orbitals.append({
			"angle": (float(i) / 6.0) * TAU,
			"ang_vel": 4.2,
			"r_start": 32.0 * scale_mult,
			"r_end": 64.0 * scale_mult,
			"y_lift": 0.0,
			"size": 7.0 * scale_mult,
			"glyph": i % 4,
			"color": Color(0.68, 0.98, 1.0, 0.96),
		})

	# Crisp crystalline sparkle glints
	for i in range(10):
		var ang := _rng.randf_range(0.0, TAU)
		var r := _rng.randf_range(26.0, 56.0) * scale_mult
		_particles.append({
			"kind": &"glint",
			"pos": Vector2.from_angle(ang) * r,
			"vel": Vector2.from_angle(ang) * _rng.randf_range(25.0, 65.0) * scale_mult,
			"gravity": 0.0,
			"drag": 3.5,
			"size": _rng.randf_range(5.0, 9.5) * scale_mult,
			"phase": _rng.randf_range(0.0, TAU),
			"life": _rng.randf_range(0.28, 0.52),
			"age": 0.0,
			"color": Color(0.84, 0.99, 1.0, 0.98),
			"rot": ang,
			"spin": 2.4,
		})


func _build_stasis_pulse() -> void:
	_duration = 0.68

	# Expanding 0-damage violet distortion wave matching Healer Stasis radius (~220px)
	_add_ring(0.0, 0.52, 16.0, 220.0, Color(0.64, 0.40, 1.0, 0.94), 6.5, 1.0, &"wavy")
	_add_ring(0.06, 0.50, 12.0, 178.0, Color(0.82, 0.68, 1.0, 0.85), 3.8, 0.7, &"circle")
	_add_ring(0.13, 0.46, 10.0, 130.0, Color(0.50, 0.34, 0.96, 0.74), 2.8, 0.5, &"wavy")

	# Suspended floating stasis motes that burst outward then decelerate to hover
	for i in range(20):
		var ang := (float(i) / 20.0) * TAU + _rng.randf_range(-0.22, 0.22)
		var spd := _rng.randf_range(120.0, 330.0) * scale_mult
		var col := Color(0.84, 0.72, 1.0, 0.95)
		if i % 3 == 0:
			col = Color(0.58, 0.34, 0.98, 0.95)
		elif i % 3 == 2:
			col = Color(0.70, 0.82, 1.0, 0.92)
		_particles.append({
			"kind": &"mote",
			"pos": Vector2.from_angle(ang) * _rng.randf_range(8.0, 24.0) * scale_mult,
			"vel": Vector2.from_angle(ang) * spd,
			"gravity": -10.0 * scale_mult,
			"drag": 4.8,
			"size": _rng.randf_range(2.8, 5.4) * scale_mult,
			"phase": _rng.randf_range(0.0, TAU),
			"life": _rng.randf_range(0.44, 0.66),
			"age": 0.0,
			"color": col,
			"rot": 0.0,
			"spin": 0.0,
		})


func _build_crystal_shatter() -> void:
	_duration = 0.72

	_add_ring(0.0, 0.34, 10.0, 82.0, Color(0.46, 0.94, 1.0, 0.94), 4.2, 0.8, &"hex")
	_add_ring(0.03, 0.28, 6.0, 56.0, Color(0.90, 0.99, 1.0, 0.96), 2.6, 0.5, &"circle")

	# Faceted glittering cyan crystal shards
	for i in range(16):
		var ang := _rng.randf_range(0.0, TAU)
		var spd := _rng.randf_range(110.0, 310.0) * scale_mult
		var col := Color(0.36, 0.90, 1.0, 0.95) if i % 2 == 0 else Color(0.70, 0.96, 1.0, 0.95)
		_particles.append({
			"kind": &"shard",
			"pos": Vector2(_rng.randf_range(-24.0, 24.0), _rng.randf_range(-10.0, 10.0)) * scale_mult,
			"vel": Vector2.from_angle(ang) * spd + Vector2(0.0, -85.0 * scale_mult),
			"gravity": 480.0 * scale_mult,
			"drag": 1.2,
			"size": _rng.randf_range(6.5, 13.5) * scale_mult,
			"aspect": _rng.randf_range(0.32, 0.55),
			"life": _rng.randf_range(0.42, 0.70),
			"age": 0.0,
			"color": col,
			"edge_color": Color(0.94, 0.99, 1.0, 0.98),
			"rot": _rng.randf_range(0.0, TAU),
			"spin": _rng.randf_range(-12.0, 12.0),
		})

	# Lingering crystalline glints
	for i in range(12):
		_particles.append({
			"kind": &"glint",
			"pos": Vector2(_rng.randf_range(-42.0, 42.0), _rng.randf_range(-26.0, 18.0)) * scale_mult,
			"vel": Vector2(_rng.randf_range(-28.0, 28.0), _rng.randf_range(-36.0, 14.0)) * scale_mult,
			"gravity": 35.0 * scale_mult,
			"drag": 2.4,
			"size": _rng.randf_range(4.5, 8.5) * scale_mult,
			"phase": _rng.randf_range(0.0, TAU),
			"life": _rng.randf_range(0.32, 0.64),
			"age": 0.0,
			"color": Color(0.86, 0.99, 1.0, 0.98),
			"rot": _rng.randf_range(0.0, PI * 0.5),
			"spin": _rng.randf_range(-3.0, 3.0),
		})


func _build_landing_dust() -> void:
	_duration = 0.48

	# Ground-level horizontal dust plumes billowing left and right
	for i in range(12):
		var side := -1.0 if i % 2 == 0 else 1.0
		var vx := side * _rng.randf_range(55.0, 185.0) * scale_mult
		var vy := _rng.randf_range(-52.0, -10.0) * scale_mult
		var shade := _rng.randf_range(0.42, 0.62)
		_particles.append({
			"kind": &"dust",
			"pos": Vector2(side * _rng.randf_range(4.0, 18.0), _rng.randf_range(-5.0, 2.0)) * scale_mult,
			"vel": Vector2(vx, vy),
			"gravity": -22.0 * scale_mult,
			"drag": 4.2,
			"size": _rng.randf_range(7.0, 15.0) * scale_mult,
			"grow": 1.85,
			"life": _rng.randf_range(0.28, 0.46),
			"age": 0.0,
			"color": Color(shade, shade * 1.02, shade * 1.08, 0.72),
			"rot": 0.0,
			"spin": 0.0,
		})

	# Radial flying dark-slate stone pebbles
	for i in range(10):
		var side := -1.0 if i % 2 == 0 else 1.0
		var vx := side * _rng.randf_range(70.0, 210.0) * scale_mult
		var vy := _rng.randf_range(-190.0, -85.0) * scale_mult
		var shade := _rng.randf_range(0.26, 0.44)
		_particles.append({
			"kind": &"stone",
			"pos": Vector2(side * _rng.randf_range(3.0, 16.0), -2.0 * scale_mult),
			"vel": Vector2(vx, vy),
			"gravity": 580.0 * scale_mult,
			"drag": 0.8,
			"size": _rng.randf_range(2.8, 5.4) * scale_mult,
			"aspect": _rng.randf_range(0.65, 1.0),
			"life": _rng.randf_range(0.30, 0.46),
			"age": 0.0,
			"color": Color(shade, shade * 1.03, shade * 1.12, 0.96),
			"edge_color": Color(0.62, 0.65, 0.72, 0.75),
			"rot": _rng.randf_range(0.0, TAU),
			"spin": _rng.randf_range(-14.0, 14.0),
		})


func _build_resurrect_ritual() -> void:
	_duration = 1.15

	# Dramatic golden-violet ritual shockwaves
	_add_ring(0.0, 0.65, 16.0, 145.0, Color(1.0, 0.84, 0.36, 0.96), 6.0, 1.0, &"circle")
	_add_ring(0.08, 0.72, 14.0, 118.0, Color(0.68, 0.44, 1.0, 0.92), 4.4, 0.8, &"hex")
	_add_ring(0.20, 0.65, 12.0, 165.0, Color(1.0, 0.95, 0.76, 0.82), 3.0, 0.5, &"circle")

	# 8 ascending orbiting runes spiraling up the resurrection pillar
	for i in range(8):
		_orbitals.append({
			"angle": (float(i) / 8.0) * TAU,
			"ang_vel": 3.2 if i % 2 == 0 else -2.6,
			"r_start": 42.0 * scale_mult,
			"r_end": 58.0 * scale_mult,
			"y_lift": -260.0 * scale_mult * (0.55 + 0.45 * (float(i) / 7.0)),
			"size": 8.0 * scale_mult,
			"glyph": i % 4,
			"color": Color(1.0, 0.90, 0.48, 0.96) if i % 2 == 0 else Color(0.78, 0.60, 1.0, 0.94),
		})

	# Rising golden & violet soul sparks within the pillar
	for i in range(26):
		var col := Color(1.0, 0.86, 0.38, 0.98)
		if i % 3 == 1:
			col = Color(0.72, 0.50, 1.0, 0.96)
		elif i % 3 == 2:
			col = Color(1.0, 0.98, 0.86, 0.98)
		_particles.append({
			"kind": &"mote",
			"pos": Vector2(_rng.randf_range(-40.0, 40.0), _rng.randf_range(-20.0, 16.0)) * scale_mult,
			"vel": Vector2(_rng.randf_range(-34.0, 34.0), _rng.randf_range(-340.0, -135.0)) * scale_mult,
			"gravity": -65.0 * scale_mult,
			"drag": 1.0,
			"size": _rng.randf_range(2.6, 5.6) * scale_mult,
			"phase": _rng.randf_range(0.0, TAU),
			"life": _rng.randf_range(0.65, 1.12),
			"age": 0.0,
			"color": col,
			"rot": 0.0,
			"spin": 0.0,
		})


func _build_relic_unlock() -> void:
	_duration = 1.10

	# Celebratory halo rings
	_add_ring(0.0, 0.60, 12.0, 155.0, Color(1.0, 0.86, 0.36, 0.96), 5.6, 0.9, &"circle")
	_add_ring(0.10, 0.65, 10.0, 120.0, Color(1.0, 0.98, 0.84, 0.92), 3.6, 0.6, &"circle")
	_add_ring(0.22, 0.68, 8.0, 185.0, Color(0.56, 0.96, 1.0, 0.72), 2.8, 0.5, &"circle")

	# Swirling celebratory orbital light motes
	for i in range(10):
		_orbitals.append({
			"angle": (float(i) / 10.0) * TAU,
			"ang_vel": 3.8 if i % 2 == 0 else -3.1,
			"r_start": 16.0 * scale_mult,
			"r_end": (86.0 + float(i % 3) * 24.0) * scale_mult,
			"y_lift": -55.0 * scale_mult,
			"size": 7.5 * scale_mult,
			"glyph": -1,
			"color": Color(1.0, 0.92, 0.52, 0.98) if i % 2 == 0 else Color(1.0, 0.99, 0.90, 0.98),
		})

	# Radiant rising glints & stardust motes
	for i in range(20):
		var ang := _rng.randf_range(0.0, TAU)
		var spd := _rng.randf_range(65.0, 210.0) * scale_mult
		var is_glint := (i % 2 == 0)
		var col := Color(1.0, 0.90, 0.44, 0.98)
		if i % 3 == 1:
			col = Color(1.0, 0.99, 0.88, 0.98)
		elif i % 3 == 2:
			col = Color(0.68, 0.96, 1.0, 0.94)
		_particles.append({
			"kind": &"glint" if is_glint else &"mote",
			"pos": Vector2.from_angle(ang) * _rng.randf_range(6.0, 24.0) * scale_mult,
			"vel": Vector2.from_angle(ang) * spd + Vector2(0.0, -50.0 * scale_mult),
			"gravity": -28.0 * scale_mult,
			"drag": 2.2,
			"size": _rng.randf_range(4.2, 8.8) * scale_mult if is_glint else _rng.randf_range(2.6, 5.2) * scale_mult,
			"phase": _rng.randf_range(0.0, TAU),
			"life": _rng.randf_range(0.58, 1.05),
			"age": 0.0,
			"color": col,
			"rot": _rng.randf_range(0.0, PI * 0.5),
			"spin": _rng.randf_range(-3.0, 3.0),
		})


func _add_ring(
	delay: float,
	life: float,
	r_start: float,
	r_end: float,
	color: Color,
	w_start: float,
	w_end: float,
	style: StringName
) -> void:
	_rings.append({
		"delay": delay,
		"life": life,
		"r_start": r_start * scale_mult,
		"r_end": r_end * scale_mult,
		"color": color,
		"w_start": w_start * scale_mult,
		"w_end": w_end * scale_mult,
		"style": style,
		"rot": _rng.randf_range(0.0, TAU),
	})


func _update_particles(delta: float) -> void:
	for p in _particles:
		var age: float = float(p["age"]) + delta
		p["age"] = age
		if age >= float(p["life"]):
			continue

		var vel: Vector2 = p["vel"]
		var drag: float = float(p["drag"])
		if drag > 0.0:
			vel = vel.lerp(Vector2.ZERO, minf(1.0, drag * delta))
		vel.y += float(p["gravity"]) * delta
		p["vel"] = vel

		var pos: Vector2 = p["pos"] + vel * delta
		if p.has("sway_amp"):
			var sway: float = cos(age * float(p["sway_freq"]) + float(p["phase"])) * float(p["sway_amp"])
			pos.x += sway * delta
		p["pos"] = pos
		p["rot"] = float(p["rot"]) + float(p["spin"]) * delta


func _draw() -> void:
	var t_norm := clampf(_elapsed / maxf(0.001, _duration), 0.0, 1.0)

	# 1. Effect-specific backdrop / core centerpiece elements
	match effect_type:
		EffectType.SLASH_SPARKS:
			_draw_slash_centerpiece(t_norm)
		EffectType.HEAVY_SMASH:
			_draw_heavy_smash_centerpiece(t_norm)
		EffectType.PARRY_BURST:
			_draw_parry_centerpiece(t_norm)
		EffectType.TAUNT_WAVE:
			_draw_taunt_centerpiece(t_norm)
		EffectType.HEAL_BLOOM:
			_draw_heal_centerpiece(t_norm)
		EffectType.EMPOWER_AURA:
			_draw_empower_centerpiece(t_norm)
		EffectType.SHIELD_WARD:
			_draw_shield_centerpiece(t_norm)
		EffectType.STASIS_PULSE:
			_draw_stasis_centerpiece(t_norm)
		EffectType.CRYSTAL_SHATTER:
			_draw_crystal_centerpiece(t_norm)
		EffectType.LANDING_DUST:
			_draw_landing_centerpiece(t_norm)
		EffectType.RESURRECT_RITUAL:
			_draw_resurrect_centerpiece(t_norm)
		EffectType.RELIC_UNLOCK:
			_draw_relic_centerpiece(t_norm)

	# 2. Expanding shockwave / barrier rings
	_draw_rings()

	# 3. Orbiting runes & light motes
	_draw_orbitals(t_norm)

	# 4. Individual particles
	_draw_particles()


func _draw_slash_centerpiece(t_norm: float) -> void:
	var flare_t := clampf(_elapsed / 0.16, 0.0, 1.0)
	if flare_t < 1.0:
		var fade := 1.0 - flare_t
		var base_ang := direction.angle()
		var slash_r := lerpf(16.0, 44.0, _ease_out_cubic(flare_t)) * scale_mult
		# Forged steel outer crescent + hot amber inner arc
		draw_arc(
			-direction * (10.0 * scale_mult),
			slash_r,
			base_ang - 0.85,
			base_ang + 0.85,
			16,
			Color(1.0, 0.72, 0.28, fade * 0.88),
			lerpf(7.5, 1.5, flare_t) * scale_mult,
			true
		)
		draw_arc(
			-direction * (8.0 * scale_mult),
			slash_r * 0.92,
			base_ang - 0.65,
			base_ang + 0.65,
			14,
			Color(0.98, 0.98, 1.0, fade * 0.96),
			lerpf(3.4, 0.6, flare_t) * scale_mult,
			true
		)
		_draw_star_flare(
			Vector2.ZERO,
			lerpf(22.0, 6.0, flare_t) * scale_mult,
			lerpf(5.0, 1.5, flare_t) * scale_mult,
			4,
			base_ang,
			Color(1.0, 0.96, 0.84, fade * 0.95)
		)
	if t_norm < 0.25:
		var core_a := (1.0 - t_norm / 0.25) * 0.55
		draw_circle(Vector2.ZERO, 12.0 * scale_mult, Color(1.0, 0.80, 0.38, core_a))


func _draw_heavy_smash_centerpiece(_t_norm: float) -> void:
	var flash_t := clampf(_elapsed / 0.20, 0.0, 1.0)
	if flash_t < 1.0:
		var fade := 1.0 - _ease_out_cubic(flash_t)
		var r := lerpf(18.0, 74.0, _ease_out_expo(flash_t)) * scale_mult
		draw_circle(Vector2.ZERO, r, Color(1.0, 0.58, 0.16, fade * 0.42))
		draw_circle(Vector2.ZERO, r * 0.58, Color(1.0, 0.94, 0.74, fade * 0.82))
		_draw_star_flare(
			Vector2.ZERO,
			r * 1.15,
			r * 0.26,
			8,
			flash_t * 0.4,
			Color(1.0, 0.86, 0.42, fade * 0.72)
		)


func _draw_parry_centerpiece(_t_norm: float) -> void:
	var flash_t := clampf(_elapsed / 0.34, 0.0, 1.0)
	if flash_t < 1.0:
		var pop := sin(minf(1.0, flash_t * 2.6) * PI * 0.5)
		var fade := pow(1.0 - flash_t, 1.4)
		var main_r := lerpf(18.0, 118.0, pop) * (1.0 - flash_t * 0.35) * scale_mult

		# Warm golden outer halo
		draw_circle(Vector2.ZERO, main_r * 0.45, Color(1.0, 0.80, 0.24, fade * 0.42))
		# Diagonal 4-point secondary golden flare
		_draw_star_flare(
			Vector2.ZERO,
			main_r * 0.68,
			main_r * 0.11,
			4,
			PI * 0.25 + flash_t * 0.25,
			Color(1.0, 0.82, 0.28, fade * 0.90)
		)
		# Blinding primary 4-point star-flare
		_draw_star_flare(
			Vector2.ZERO,
			main_r,
			main_r * 0.14,
			4,
			flash_t * 0.12,
			Color(1.0, 0.98, 0.86, fade)
		)
		draw_circle(Vector2.ZERO, lerpf(18.0, 4.0, flash_t) * scale_mult, Color(1.0, 1.0, 0.96, fade))


func _draw_taunt_centerpiece(t_norm: float) -> void:
	if t_norm < 0.55:
		var k := t_norm / 0.55
		var fade := (1.0 - k) * 0.32
		var r := lerpf(24.0, 140.0, _ease_out_cubic(k)) * scale_mult
		draw_circle(Vector2.ZERO, r, Color(0.84, 0.10, 0.18, fade))


func _draw_heal_centerpiece(t_norm: float) -> void:
	var fade := sin(t_norm * PI) * (1.0 - t_norm * 0.35)
	if fade > 0.01:
		var r := lerpf(18.0, 56.0, _ease_out_cubic(t_norm)) * scale_mult
		draw_circle(Vector2.ZERO, r, Color(0.32, 0.94, 0.78, fade * 0.26))
		draw_circle(Vector2.ZERO, r * 0.52, Color(0.76, 1.0, 0.94, fade * 0.42))


func _draw_empower_centerpiece(t_norm: float) -> void:
	var fade := sin(t_norm * PI) * (1.0 - t_norm * 0.3)
	if fade > 0.01:
		var r := lerpf(20.0, 62.0, _ease_out_cubic(t_norm)) * scale_mult
		draw_circle(Vector2.ZERO, r, Color(1.0, 0.78, 0.22, fade * 0.26))
		draw_circle(Vector2.ZERO, r * 0.48, Color(1.0, 0.96, 0.74, fade * 0.44))


func _draw_shield_centerpiece(t_norm: float) -> void:
	if t_norm < 0.65:
		var k := t_norm / 0.65
		var fade := (1.0 - k)
		var r := lerpf(18.0, 62.0, _ease_out_expo(k)) * scale_mult
		draw_circle(Vector2.ZERO, r, Color(0.28, 0.86, 1.0, fade * 0.24))
		# Inner hexagonal lattice echo
		_draw_polygon_ring(
			Vector2.ZERO,
			r * 0.72,
			6,
			_elapsed * 1.4,
			Color(0.74, 0.98, 1.0, fade * 0.55),
			1.8 * scale_mult
		)


func _draw_stasis_centerpiece(t_norm: float) -> void:
	if t_norm < 0.75:
		var k := t_norm / 0.75
		var fade := (1.0 - k) * 0.22
		var r := lerpf(16.0, 175.0, _ease_out_cubic(k)) * scale_mult
		draw_circle(Vector2.ZERO, r, Color(0.56, 0.34, 0.96, fade))


func _draw_crystal_centerpiece(_t_norm: float) -> void:
	var flash_t := clampf(_elapsed / 0.22, 0.0, 1.0)
	if flash_t < 1.0:
		var fade := 1.0 - flash_t
		var r := lerpf(14.0, 52.0, _ease_out_cubic(flash_t)) * scale_mult
		draw_circle(Vector2.ZERO, r * 0.7, Color(0.56, 0.96, 1.0, fade * 0.40))
		_draw_star_flare(
			Vector2.ZERO,
			r,
			r * 0.18,
			6,
			flash_t * 0.5,
			Color(0.90, 0.99, 1.0, fade * 0.92)
		)


func _draw_landing_centerpiece(t_norm: float) -> void:
	if t_norm < 0.55:
		var k := t_norm / 0.55
		var fade := (1.0 - k) * 0.55
		var rx := lerpf(12.0, 64.0, _ease_out_cubic(k)) * scale_mult
		var ry := lerpf(4.0, 13.0, _ease_out_cubic(k)) * scale_mult
		_draw_ellipse_ring(
			Vector2(0.0, 1.0 * scale_mult),
			rx,
			ry,
			Color(0.68, 0.70, 0.76, fade),
			lerpf(3.0, 0.8, k) * scale_mult
		)


func _draw_resurrect_centerpiece(t_norm: float) -> void:
	# Dramatic ascending golden-violet vertical light pillar
	var intro := clampf(t_norm / 0.14, 0.0, 1.0)
	var outro := clampf((1.0 - t_norm) / 0.38, 0.0, 1.0)
	var envelope := _ease_out_cubic(intro) * _ease_out_cubic(outro)
	if envelope <= 0.005:
		return

	var shimmer := 0.92 + 0.08 * sin(_elapsed * 22.0)
	var pillar_h := lerpf(180.0, 440.0, _ease_out_cubic(minf(1.0, t_norm * 2.2))) * scale_mult
	var outer_w := 84.0 * envelope * shimmer * scale_mult
	var mid_w := 48.0 * envelope * shimmer * scale_mult
	var core_w := 20.0 * envelope * shimmer * scale_mult

	# Layered luminous vertical beam shafts rising skyward from local origin
	draw_rect(
		Rect2(-outer_w * 0.5, -pillar_h, outer_w, pillar_h + 14.0 * scale_mult),
		Color(0.62, 0.38, 1.0, 0.26 * envelope),
		true
	)
	draw_rect(
		Rect2(-mid_w * 0.5, -pillar_h * 0.94, mid_w, pillar_h * 0.94 + 10.0 * scale_mult),
		Color(1.0, 0.82, 0.34, 0.42 * envelope),
		true
	)
	draw_rect(
		Rect2(-core_w * 0.5, -pillar_h * 0.88, core_w, pillar_h * 0.88 + 6.0 * scale_mult),
		Color(1.0, 0.98, 0.88, 0.78 * envelope),
		true
	)

	# Ground ritual magic circles (flattened perspective ellipses)
	var base_rx := lerpf(32.0, 88.0, _ease_out_cubic(minf(1.0, t_norm * 1.8))) * scale_mult
	var base_ry := base_rx * 0.28
	_draw_ellipse_ring(
		Vector2.ZERO,
		base_rx,
		base_ry,
		Color(1.0, 0.86, 0.40, 0.90 * envelope),
		3.0 * scale_mult
	)
	_draw_ellipse_ring(
		Vector2.ZERO,
		base_rx * 0.68,
		base_ry * 0.68,
		Color(0.74, 0.54, 1.0, 0.82 * envelope),
		2.0 * scale_mult
	)
	draw_circle(Vector2.ZERO, 24.0 * envelope * scale_mult, Color(1.0, 0.96, 0.82, 0.70 * envelope))


func _draw_relic_centerpiece(t_norm: float) -> void:
	# Celebratory rotating radiant sunburst
	var intro := clampf(t_norm / 0.16, 0.0, 1.0)
	var outro := clampf((1.0 - t_norm) / 0.42, 0.0, 1.0)
	var envelope := _ease_out_cubic(intro) * _ease_out_cubic(outro)
	if envelope <= 0.005:
		return

	var ray_count := 12
	var base_rot := _elapsed * 0.85
	var max_len := lerpf(36.0, 155.0, _ease_out_cubic(minf(1.0, t_norm * 1.6))) * scale_mult
	for i in range(ray_count):
		var ang := base_rot + (float(i) / float(ray_count)) * TAU
		var is_primary := (i % 2 == 0)
		var ray_len := max_len * (1.0 if is_primary else 0.72)
		var half_spread := 0.12 if is_primary else 0.08
		var col := Color(1.0, 0.86, 0.36, 0.34 * envelope) if is_primary else Color(1.0, 0.98, 0.84, 0.28 * envelope)
		var pts := PackedVector2Array([
			Vector2.ZERO,
			Vector2.from_angle(ang - half_spread) * ray_len,
			Vector2.from_angle(ang + half_spread) * ray_len,
		])
		draw_colored_polygon(pts, col)

	draw_circle(Vector2.ZERO, 34.0 * envelope * scale_mult, Color(1.0, 0.86, 0.36, 0.48 * envelope))
	_draw_star_flare(
		Vector2.ZERO,
		52.0 * envelope * scale_mult,
		11.0 * envelope * scale_mult,
		4,
		-base_rot * 1.4,
		Color(1.0, 0.99, 0.90, 0.95 * envelope)
	)


func _draw_rings() -> void:
	for ring in _rings:
		var local_t := (_elapsed - float(ring["delay"])) / maxf(0.001, float(ring["life"]))
		if local_t < 0.0 or local_t >= 1.0:
			continue

		var eased := _ease_out_cubic(local_t)
		var radius := lerpf(float(ring["r_start"]), float(ring["r_end"]), eased)
		var width := maxf(0.6, lerpf(float(ring["w_start"]), float(ring["w_end"]), local_t))
		var base_col: Color = ring["color"]
		var alpha := base_col.a * pow(1.0 - local_t, 1.35)
		if alpha <= 0.005 or radius <= 0.5:
			continue

		var col := Color(base_col.r, base_col.g, base_col.b, alpha)
		var style: StringName = ring["style"]
		if style == &"hex":
			_draw_polygon_ring(Vector2.ZERO, radius, 6, float(ring["rot"]) + _elapsed * 0.9, col, width)
		elif style == &"wavy":
			var amp := maxf(1.5, radius * 0.045) * (1.0 - local_t * 0.4)
			_draw_wavy_ring(Vector2.ZERO, radius, amp, 10.0, _elapsed * 9.0 + float(ring["rot"]), col, width)
		else:
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, 36, col, width, true)


func _draw_orbitals(t_norm: float) -> void:
	if _orbitals.is_empty():
		return

	var env := sin(minf(1.0, t_norm * 3.0) * PI * 0.5) * pow(1.0 - t_norm, 0.9)
	if env <= 0.005:
		return

	for orb in _orbitals:
		var ang := float(orb["angle"]) + float(orb["ang_vel"]) * _elapsed
		var r := lerpf(float(orb["r_start"]), float(orb["r_end"]), _ease_out_cubic(t_norm))
		var y_lift := float(orb["y_lift"]) * _ease_out_cubic(t_norm)
		var pos := Vector2(cos(ang) * r, sin(ang) * r * (0.42 if effect_type == EffectType.RESURRECT_RITUAL else 1.0) + y_lift)
		var base_col: Color = orb["color"]
		var col := Color(base_col.r, base_col.g, base_col.b, base_col.a * env)
		var sz := float(orb["size"]) * (0.65 + 0.35 * env)
		var glyph := int(orb["glyph"])

		if glyph < 0:
			draw_circle(pos, sz * 0.65, Color(col.r, col.g, col.b, col.a * 0.32))
			_draw_star_flare(pos, sz, sz * 0.24, 4, ang, col)
		else:
			_draw_rune_glyph(pos, sz, glyph, ang * 0.5, col)


func _draw_particles() -> void:
	for p in _particles:
		var age: float = float(p["age"])
		var life: float = maxf(0.001, float(p["life"]))
		if age >= life:
			continue

		var t := clampf(age / life, 0.0, 1.0)
		var fade := pow(1.0 - t, 1.25)
		var base_col: Color = p["color"]
		var alpha := base_col.a * fade
		if alpha <= 0.005:
			continue

		var col := Color(base_col.r, base_col.g, base_col.b, alpha)
		var pos: Vector2 = p["pos"]
		var size: float = float(p["size"])
		var kind: StringName = p["kind"]

		if kind == &"spark":
			var vel: Vector2 = p["vel"]
			var dir := vel.normalized() if vel.length_squared() > 1.0 else Vector2.from_angle(float(p["rot"]))
			var trail_len := float(p["trail"]) * (1.0 - t * 0.65)
			var tail := pos - dir * trail_len
			draw_line(tail, pos, col, maxf(1.0, size * (1.0 - t * 0.5)), true)
			draw_circle(pos, maxf(0.8, size * 0.55 * (1.0 - t * 0.4)), Color(1.0, 0.99, 0.94, alpha))
		elif kind == &"stone" or kind == &"shard":
			var edge_col: Color = p["edge_color"]
			var ec := Color(edge_col.r, edge_col.g, edge_col.b, edge_col.a * fade)
			var s := size * (1.0 - t * 0.28)
			_draw_shard(pos, s, float(p["aspect"]), float(p["rot"]), col, ec)
		elif kind == &"dust":
			var grow := lerpf(0.75, float(p["grow"]), _ease_out_cubic(t))
			var r := size * grow
			draw_circle(pos, r, col)
			draw_circle(pos + Vector2(-r * 0.22, -r * 0.18), r * 0.62, Color(col.r + 0.08, col.g + 0.08, col.b + 0.10, alpha * 0.55))
		elif kind == &"petal":
			var s := size * (0.75 + 0.25 * sin(t * PI))
			_draw_petal(pos, s * 1.45, s * 0.65, float(p["rot"]), col)
		elif kind == &"mote":
			var twinkle := 0.7 + 0.3 * sin(_elapsed * 14.0 + float(p["phase"]))
			var r := size * (0.6 + 0.4 * sin(t * PI)) * twinkle
			draw_circle(pos, r * 2.1, Color(col.r, col.g, col.b, alpha * 0.26))
			draw_circle(pos, r, col)
			draw_circle(pos, r * 0.48, Color(1.0, 1.0, 1.0, alpha * 0.9))
		elif kind == &"wisp":
			var s := size * (1.0 - t * 0.45)
			_draw_flame_wisp(pos, s, col)
		elif kind == &"chevron":
			var s := size * (0.85 + 0.25 * (1.0 - t))
			_draw_chevron(pos, s, col, maxf(1.4, 2.5 * scale_mult * (1.0 - t * 0.4)))
		elif kind == &"glint":
			var twinkle := 0.55 + 0.45 * sin(_elapsed * 18.0 + float(p["phase"]))
			var s := size * sin(t * PI) * twinkle
			if s > 0.6:
				_draw_star_flare(pos, s, s * 0.22, 4, float(p["rot"]), col)


func _draw_star_flare(
	center: Vector2,
	outer_r: float,
	inner_r: float,
	points_count: int,
	rot: float,
	col: Color
) -> void:
	if outer_r <= 0.5 or points_count < 2:
		return
	var verts := PackedVector2Array()
	var total := points_count * 2
	verts.resize(total)
	for i in range(total):
		var ang := rot + (float(i) / float(total)) * TAU
		var r := outer_r if i % 2 == 0 else inner_r
		verts[i] = center + Vector2.from_angle(ang) * r
	draw_colored_polygon(verts, col)


func _draw_polygon_ring(
	center: Vector2,
	radius: float,
	sides: int,
	rot: float,
	col: Color,
	width: float
) -> void:
	if radius <= 0.5 or sides < 3:
		return
	var pts := PackedVector2Array()
	pts.resize(sides + 1)
	for i in range(sides + 1):
		var ang := rot + (float(i % sides) / float(sides)) * TAU
		pts[i] = center + Vector2.from_angle(ang) * radius
	draw_polyline(pts, col, width, true)


func _draw_wavy_ring(
	center: Vector2,
	radius: float,
	amp: float,
	freq: float,
	phase: float,
	col: Color,
	width: float
) -> void:
	if radius <= 0.5:
		return
	var segs := 44
	var pts := PackedVector2Array()
	pts.resize(segs + 1)
	for i in range(segs + 1):
		var ang := (float(i % segs) / float(segs)) * TAU
		var r := radius + sin(ang * freq + phase) * amp
		pts[i] = center + Vector2.from_angle(ang) * r
	draw_polyline(pts, col, width, true)


func _draw_ellipse_ring(
	center: Vector2,
	rx: float,
	ry: float,
	col: Color,
	width: float
) -> void:
	if rx <= 0.5 or ry <= 0.5:
		return
	var segs := 32
	var pts := PackedVector2Array()
	pts.resize(segs + 1)
	for i in range(segs + 1):
		var ang := (float(i % segs) / float(segs)) * TAU
		pts[i] = center + Vector2(cos(ang) * rx, sin(ang) * ry)
	draw_polyline(pts, col, width, true)


func _draw_chevron(center: Vector2, size: float, col: Color, width: float) -> void:
	var pts := PackedVector2Array([
		center + Vector2(-size * 0.72, size * 0.42),
		center + Vector2(0.0, -size * 0.48),
		center + Vector2(size * 0.72, size * 0.42),
	])
	draw_polyline(pts, col, width, true)


func _draw_petal(center: Vector2, length: float, width: float, rot: float, col: Color) -> void:
	var f := Vector2.from_angle(rot)
	var r := Vector2(-f.y, f.x)
	var pts := PackedVector2Array([
		center + f * length,
		center + r * width,
		center - f * (length * 0.65),
		center - r * width,
	])
	draw_colored_polygon(pts, col)
	draw_circle(center + f * (length * 0.15), width * 0.35, Color(0.92, 1.0, 0.98, col.a * 0.75))


func _draw_flame_wisp(center: Vector2, size: float, col: Color) -> void:
	var pts := PackedVector2Array([
		center + Vector2(0.0, -size * 1.45),
		center + Vector2(size * 0.48, -size * 0.15),
		center + Vector2(0.0, size * 0.55),
		center + Vector2(-size * 0.48, -size * 0.15),
	])
	draw_colored_polygon(pts, col)
	draw_circle(center + Vector2(0.0, -size * 0.12), size * 0.28, Color(1.0, 0.98, 0.86, col.a * 0.85))


func _draw_shard(
	center: Vector2,
	size: float,
	aspect: float,
	rot: float,
	col: Color,
	edge_col: Color
) -> void:
	var f := Vector2.from_angle(rot)
	var r := Vector2(-f.y, f.x)
	var p0 := center + f * size
	var p1 := center + r * (size * aspect)
	var p2 := center - f * (size * 0.82)
	var p3 := center - r * (size * aspect * 0.85)
	draw_colored_polygon(PackedVector2Array([p0, p1, p2, p3]), col)
	draw_line(p0, p1, edge_col, maxf(1.0, size * 0.14), true)


func _draw_rune_glyph(center: Vector2, size: float, glyph_id: int, rot: float, col: Color) -> void:
	var w := maxf(1.3, size * 0.22)
	var f := Vector2.from_angle(rot)
	var r := Vector2(-f.y, f.x)
	match glyph_id:
		0:
			# Diamond spirit ward glyph
			var pts := PackedVector2Array([
				center + f * size,
				center + r * (size * 0.62),
				center - f * size,
				center - r * (size * 0.62),
				center + f * size,
			])
			draw_polyline(pts, col, w, true)
		1:
			# Arcane triad chevron
			draw_line(center - f * size, center + f * size, col, w, true)
			draw_line(center - r * (size * 0.65), center + f * (size * 0.65), col, w, true)
			draw_line(center + r * (size * 0.65), center + f * (size * 0.65), col, w, true)
		2:
			# Sacred hourglass rune
			var pts := PackedVector2Array([
				center + f * size - r * (size * 0.55),
				center + f * size + r * (size * 0.55),
				center - f * size - r * (size * 0.55),
				center - f * size + r * (size * 0.55),
				center + f * size - r * (size * 0.55),
			])
			draw_polyline(pts, col, w, true)
		_:
			# Radiant cross-star glyph
			draw_line(center - f * size, center + f * size, col, w, true)
			draw_line(center - r * (size * 0.8), center + r * (size * 0.8), col, w, true)
			draw_circle(center, size * 0.28, Color(1.0, 1.0, 1.0, col.a))


func _ease_out_cubic(t: float) -> float:
	var inv := 1.0 - clampf(t, 0.0, 1.0)
	return 1.0 - inv * inv * inv


func _ease_out_expo(t: float) -> float:
	var clamped := clampf(t, 0.0, 1.0)
	if clamped >= 1.0:
		return 1.0
	return 1.0 - pow(2.0, -10.0 * clamped)
