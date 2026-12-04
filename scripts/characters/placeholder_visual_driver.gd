class_name PlaceholderVisualDriver
extends CharacterVisualDriver
## Procedural placeholder rig for Milestone 1 movement prototyping.
## Renders distinct silhouettes for Muscle (heavy Dark Souls-style armored knight)
## and Healer (small, light, airy spirit support), complete with gait cadence,
## squash-and-stretch, i-frame glow, dodge roll/dash motion, dust puffs, and afterimages.

enum VisualArchetype {
	HEAVY_KNIGHT,
	AIRY_HEALER,
}

@export var archetype: VisualArchetype = VisualArchetype.HEAVY_KNIGHT
@export var primary_color: Color = Color(0.54, 0.58, 0.66, 1.0)
@export var secondary_color: Color = Color(0.24, 0.27, 0.34, 1.0)
@export var accent_color: Color = Color(0.95, 0.62, 0.28, 1.0)
@export var iframe_glow_color: Color = Color(0.55, 0.94, 1.0, 0.9)

var _state: StringName = &"idle"
var _speed_ratio: float = 0.0
var _dodge_progress: float = 0.0
var _velocity: Vector2 = Vector2.ZERO
var _time: float = 0.0
var _stride_phase: float = 0.0
var _squash: Vector2 = Vector2.ONE
var _roll_angle: float = 0.0
var _footstep_pulse: float = 0.0
var _afterimage_timer: float = 0.0
var _dodge_style: MovementProfile.DodgeStyle = MovementProfile.DodgeStyle.HEAVY_ROLL

# Lightweight procedural FX pools stored in world space for crisp trails & dust
var _dust_puffs: Array[Dictionary] = []
var _afterimages: Array[Dictionary] = []


func _process(delta: float) -> void:
	_time += delta

	# Relax squash-and-stretch back toward neutral
	var relax_rate := 10.0 if archetype == VisualArchetype.HEAVY_KNIGHT else 14.0
	_squash = _squash.lerp(Vector2.ONE, minf(1.0, delta * relax_rate))
	_footstep_pulse = maxf(0.0, _footstep_pulse - delta * 6.5)

	# Advance stride cycle when running
	if _state == &"run":
		var cycle_speed := 6.8 if archetype == VisualArchetype.HEAVY_KNIGHT else 12.5
		_stride_phase += delta * cycle_speed * maxf(0.35, _speed_ratio)
	else:
		_stride_phase = lerpf(_stride_phase, 0.0, minf(1.0, delta * 8.0))

	# Roll rotation for Heavy Knight dodge roll
	if _state == &"dodge_active" and _dodge_style == MovementProfile.DodgeStyle.HEAVY_ROLL:
		_roll_angle = _facing * _dodge_progress * TAU
	else:
		_roll_angle = lerpf(_roll_angle, 0.0, minf(1.0, delta * 18.0))

	# Spawn afterimages during Airy Dash or active i-frames
	if _state == &"dodge_active" and _dodge_style == MovementProfile.DodgeStyle.AIRY_DASH:
		_afterimage_timer -= delta
		if _afterimage_timer <= 0.0:
			_afterimage_timer = 0.032
			_spawn_afterimage()
	else:
		_afterimage_timer = 0.0

	_update_fx(delta)
	queue_redraw()


func set_motion_state(
	state_name: StringName,
	speed_ratio: float,
	dodge_progress: float,
	velocity: Vector2
) -> void:
	_state = state_name
	_speed_ratio = speed_ratio
	_dodge_progress = dodge_progress
	_velocity = velocity


func on_jump() -> void:
	if archetype == VisualArchetype.HEAVY_KNIGHT:
		_squash = Vector2(0.84, 1.18)
		_spawn_dust_burst(4, 1.0)
	else:
		_squash = Vector2(0.76, 1.28)
		_spawn_dust_burst(3, 0.65)


func on_land(impact_speed: float, is_heavy: bool) -> void:
	var intensity := clampf(impact_speed / 650.0, 0.2, 1.0)
	if archetype == VisualArchetype.HEAVY_KNIGHT:
		_squash = Vector2(1.0 + 0.34 * intensity, 1.0 - 0.30 * intensity)
		_spawn_dust_burst(8 if is_heavy else 4, 1.35 if is_heavy else 0.85)
	else:
		_squash = Vector2(1.0 + 0.18 * intensity, 1.0 - 0.16 * intensity)
		_spawn_dust_burst(3, 0.55)


func on_footstep(is_heavy: bool) -> void:
	if is_heavy:
		_footstep_pulse = 1.0
		_squash = Vector2(1.08, 0.92)
		_spawn_dust_burst(2, 0.7)
	else:
		_spawn_dust_burst(1, 0.35)


func on_dodge_start(style: MovementProfile.DodgeStyle, _dir: int) -> void:
	_dodge_style = style
	if style == MovementProfile.DodgeStyle.HEAVY_ROLL:
		_squash = Vector2(1.22, 0.78)
		_spawn_dust_burst(6, 1.15)
	else:
		_squash = Vector2(1.38, 0.70)
		_spawn_afterimage()
		_spawn_dust_burst(4, 0.6)


func _spawn_dust_burst(count: int, scale_factor: float) -> void:
	for i in range(count):
		var spread_x := randf_range(-55.0, 55.0) * scale_factor
		var lift_y := randf_range(-38.0, -10.0) * scale_factor
		_dust_puffs.append({
			"pos": global_position + Vector2(randf_range(-10.0, 10.0), -2.0),
			"vel": Vector2(spread_x, lift_y),
			"radius": randf_range(3.5, 7.5) * scale_factor,
			"life": 0.0,
			"max_life": randf_range(0.24, 0.42),
		})


func _spawn_afterimage() -> void:
	_afterimages.append({
		"pos": global_position,
		"facing": _facing,
		"life": 0.0,
		"max_life": 0.22,
	})


func _update_fx(delta: float) -> void:
	for i in range(_dust_puffs.size() - 1, -1, -1):
		var p: Dictionary = _dust_puffs[i]
		p["life"] = float(p["life"]) + delta
		if float(p["life"]) >= float(p["max_life"]):
			_dust_puffs.remove_at(i)
		else:
			p["pos"] = Vector2(p["pos"]) + Vector2(p["vel"]) * delta
			p["vel"] = Vector2(p["vel"]) * pow(0.18, delta)

	for i in range(_afterimages.size() - 1, -1, -1):
		var a: Dictionary = _afterimages[i]
		a["life"] = float(a["life"]) + delta
		if float(a["life"]) >= float(a["max_life"]):
			_afterimages.remove_at(i)


func _draw() -> void:
	# Draw world-space FX converted into local coordinates
	_draw_afterimages()
	_draw_dust_puffs()

	# Character rig transform (origin sits at feet: y = 0)
	if archetype == VisualArchetype.HEAVY_KNIGHT:
		_draw_heavy_knight()
	else:
		_draw_airy_healer()


func _draw_dust_puffs() -> void:
	for p in _dust_puffs:
		var t := float(p["life"]) / float(p["max_life"])
		var local_pos := to_local(Vector2(p["pos"]))
		var col := Color(0.76, 0.80, 0.88, (1.0 - t) * 0.45)
		if archetype == VisualArchetype.AIRY_HEALER:
			col = Color(0.60, 0.90, 1.0, (1.0 - t) * 0.42)
		draw_circle(local_pos, float(p["radius"]) * (1.0 + t * 0.55), col)


func _draw_afterimages() -> void:
	for a in _afterimages:
		var t := float(a["life"]) / float(a["max_life"])
		var local_pos := to_local(Vector2(a["pos"]))
		var alpha := (1.0 - t) * 0.48
		var ghost_col := Color(accent_color.r, accent_color.g, accent_color.b, alpha)
		var f := int(a["facing"])
		var pts := PackedVector2Array([
			local_pos + Vector2(-10.0 * f, -4.0),
			local_pos + Vector2(10.0 * f, -10.0),
			local_pos + Vector2(6.0 * f, -34.0),
			local_pos + Vector2(-12.0 * f, -26.0),
		])
		draw_colored_polygon(pts, ghost_col)
		draw_circle(local_pos + Vector2(2.0 * f, -37.0), 8.5, ghost_col)


func _draw_heavy_knight() -> void:
	var f := float(_facing)
	# Heavy deliberate "one footstep at a time" stomp bob
	var step_bob := absf(sin(_stride_phase)) * 3.8 if _state == &"run" else sin(_time * 2.1) * 0.8
	var lean := (0.09 if _state == &"run" else 0.0) * f
	if _state == &"dodge_recovery":
		lean = 0.22 * f

	var pivot := Vector2(0.0, -28.0)
	draw_set_transform(pivot, _roll_angle + lean, _squash)

	var body_alpha := 0.62 if _invulnerable else 1.0
	var armor_main := Color(primary_color.r, primary_color.g, primary_color.b, body_alpha)
	var armor_dark := Color(secondary_color.r, secondary_color.g, secondary_color.b, body_alpha)
	var visor_col := Color(accent_color.r, accent_color.g, accent_color.b, 1.0)

	# Grounded i-frame aura ring when invulnerable
	if _invulnerable:
		draw_arc(Vector2.ZERO, 32.0, 0.0, TAU, 28, iframe_glow_color, 3.0, true)

	# Heavy tattered cloak behind knight
	var cloak_sway := -f * (6.0 + clampf(absf(_velocity.x) * 0.04, 0.0, 12.0))
	var cloak := PackedVector2Array([
		Vector2(-10.0 * f, -14.0 + step_bob * 0.4),
		Vector2(-18.0 * f + cloak_sway, 22.0),
		Vector2(2.0 * f + cloak_sway * 0.4, 24.0),
		Vector2(6.0 * f, -10.0),
	])
	draw_colored_polygon(cloak, Color(0.32, 0.14, 0.18, body_alpha))

	# Heavy armored legs (alternating chunky stride)
	var leg_swing := sin(_stride_phase) * 9.0 if _state == &"run" else 0.0
	var back_leg := Rect2(Vector2(-11.0 - leg_swing * 0.6, 8.0 - step_bob * 0.3), Vector2(10.0, 20.0))
	var front_leg := Rect2(Vector2(1.0 + leg_swing * 0.6, 8.0 + step_bob * 0.2), Vector2(10.0, 20.0))
	draw_rect(back_leg, armor_dark)
	draw_rect(front_leg, armor_main)

	# Broad heavy cuirass / torso
	var torso := Rect2(Vector2(-16.0, -16.0 - step_bob), Vector2(32.0, 28.0))
	draw_rect(torso, armor_main)
	draw_rect(Rect2(Vector2(-16.0, 2.0 - step_bob), Vector2(32.0, 7.0)), armor_dark) # Heavy belt

	# Large Dark Souls-style shoulder pauldrons
	draw_circle(Vector2(-15.0, -12.0 - step_bob), 9.5, armor_dark)
	draw_circle(Vector2(15.0, -12.0 - step_bob), 10.5, armor_main)
	draw_arc(Vector2(15.0, -12.0 - step_bob), 10.5, 0.0, TAU, 16, Color(0.82, 0.86, 0.92, body_alpha * 0.7), 1.5, true)

	# Greathelm + glowing visor slit indicating facing direction
	var helm_rect := Rect2(Vector2(-11.0, -34.0 - step_bob), Vector2(22.0, 20.0))
	draw_rect(helm_rect, armor_main)
	draw_rect(Rect2(Vector2(-11.0, -34.0 - step_bob), Vector2(22.0, 5.0)), armor_dark)
	var visor_x := 1.0 if _facing > 0 else -10.0
	draw_rect(Rect2(Vector2(visor_x, -26.0 - step_bob), Vector2(9.0, 3.5)), visor_col)

	# Subtle heavy recovery cue (hunched flash)
	if _state == &"dodge_recovery":
		draw_rect(Rect2(Vector2(-18.0, 24.0), Vector2(36.0, 3.0)), Color(0.95, 0.62, 0.28, 0.55))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_airy_healer() -> void:
	var f := float(_facing)
	# Gentle buoyant hover bob
	var hover_bob := sin(_time * 4.4) * 3.0
	if _state == &"run":
		hover_bob = sin(_stride_phase * 2.0) * 2.2
	var lean := clampf(_velocity.x / 1800.0, -0.22, 0.22)
	if _state == &"dodge_active":
		lean = 0.28 * f

	var pivot := Vector2(0.0, -22.0 + hover_bob)
	draw_set_transform(pivot, lean, _squash)

	var body_alpha := 0.52 if _invulnerable else 1.0
	var robe_main := Color(primary_color.r, primary_color.g, primary_color.b, body_alpha)
	var robe_trim := Color(secondary_color.r, secondary_color.g, secondary_color.b, body_alpha)
	var spirit_glow := Color(accent_color.r, accent_color.g, accent_color.b, 0.95)

	# Airy i-frame shimmer halo
	if _invulnerable:
		draw_arc(Vector2.ZERO, 24.0, 0.0, TAU, 24, iframe_glow_color, 2.5, true)
		draw_circle(Vector2.ZERO, 20.0, Color(iframe_glow_color.r, iframe_glow_color.g, iframe_glow_color.b, 0.18))

	# Flowing wispy scarf trailing behind movement
	var trail_x := -f * (12.0 + clampf(absf(_velocity.x) * 0.045, 0.0, 18.0))
	var trail_y := sin(_time * 8.0) * 3.5 - clampf(_velocity.y * 0.015, -8.0, 8.0)
	var scarf := PackedVector2Array([
		Vector2(-2.0 * f, -8.0),
		Vector2(trail_x, -4.0 + trail_y),
		Vector2(trail_x * 0.85, 6.0 + trail_y),
		Vector2(-3.0 * f, 4.0),
	])
	draw_colored_polygon(scarf, Color(accent_color.r, accent_color.g, accent_color.b, body_alpha * 0.65))

	# Slender bell-shaped airy cloak/robe
	var robe := PackedVector2Array([
		Vector2(0.0, -14.0),
		Vector2(11.0, 18.0),
		Vector2(0.0, 14.0),
		Vector2(-11.0, 18.0),
	])
	draw_colored_polygon(robe, robe_main)
	draw_polyline(PackedVector2Array([
		Vector2(-11.0, 18.0),
		Vector2(0.0, 14.0),
		Vector2(11.0, 18.0),
	]), robe_trim, 2.0, true)

	# Glowing soul core at chest
	draw_circle(Vector2(1.5 * f, -2.0), 4.2, spirit_glow)

	# Hooded head + luminous eye/face dot
	draw_circle(Vector2(0.0, -18.0), 9.5, robe_main)
	draw_circle(Vector2(4.2 * f, -18.0), 2.6, spirit_glow)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
