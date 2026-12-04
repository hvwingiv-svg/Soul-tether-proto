@tool
class_name GothicArtLayer
extends Node2D
## Renders atmospheric Dark Fantasy Gothic Ruin architecture strictly inside
## designated `gothic_zones` Rect2 bounds (Sanctuary Crypt, Heavy Puzzle Vault,
## Combat Courtyard, Boss 3 Cathedral Sanctum) without bleeding into Fantasy zones.

const TEX_GOTHIC_ARCH: Texture2D = preload("res://assets/art/environment/gothic/gothic_arch.svg")
const TEX_CRACKED_PILLAR: Texture2D = preload("res://assets/art/environment/gothic/cracked_pillar.svg")
const TEX_EMBER_BRAZIER: Texture2D = preload("res://assets/art/environment/gothic/ember_brazier.svg")
const TEX_HANGING_CHAINS: Texture2D = preload("res://assets/art/environment/gothic/hanging_chains.svg")
const TEX_CRYPT_STATUE: Texture2D = preload("res://assets/art/environment/gothic/crypt_statue.svg")
const TEX_STONE_BRICK_TILE: Texture2D = preload("res://assets/art/environment/gothic/stone_brick_tile.svg")

const TILE_SIZE: float = 128.0

## World-space rectangles where Dark Fantasy Gothic architecture renders.
## Default rectangles align to Sanctuary Crypt, Heavy Puzzle Vault, Combat Courtyard,
## and Boss 3 Cathedral Sanctum in `movement_gym.tscn` (floor top at y = 320.0).
@export var gothic_zones: Array[Rect2] = [
	Rect2(-440.0, -320.0, 1560.0, 640.0),
	Rect2(1825.0, -320.0, 1000.0, 640.0),
	Rect2(3575.0, -320.0, 1150.0, 640.0),
	Rect2(4725.0, -360.0, 1000.0, 680.0),
]:
	set(value):
		gothic_zones = value
		_rebuild_layout()
		queue_redraw()

@export_range(220.0, 520.0, 8.0) var arch_bay_spacing: float = 344.0:
	set(value):
		arch_bay_spacing = value
		_rebuild_layout()
		queue_redraw()

@export_range(0.0, 1.5, 0.05) var ember_flicker_strength: float = 1.0
@export var enable_ash_specks: bool = true
@export_range(4, 48, 2) var ash_specks_per_zone: int = 22:
	set(value):
		ash_specks_per_zone = value
		_rebuild_layout()
		queue_redraw()

@export_range(0.3, 1.0, 0.05) var backdrop_opacity: float = 0.92:
	set(value):
		backdrop_opacity = value
		queue_redraw()

var _elapsed: float = 0.0
var _zone_layouts: Array[Dictionary] = []


func _init() -> void:
	z_index = -5


func _ready() -> void:
	_rebuild_layout()
	queue_redraw()


func _process(delta: float) -> void:
	_elapsed += delta
	if not Engine.is_editor_hint() or enable_ash_specks or ember_flicker_strength > 0.0:
		queue_redraw()


func _rebuild_layout() -> void:
	_zone_layouts.clear()
	for zone_idx: int in range(gothic_zones.size()):
		var zone: Rect2 = gothic_zones[zone_idx]
		if zone.size.x <= 8.0 or zone.size.y <= 8.0:
			continue

		var rng := RandomNumberGenerator.new()
		rng.seed = hash(Vector4i(
			int(roundf(zone.position.x)),
			int(roundf(zone.position.y)),
			int(roundf(zone.size.x)),
			zone_idx * 7919 + 1337
		))

		var floor_y: float = zone.end.y
		var ceil_y: float = zone.position.y
		var usable_w: float = maxf(0.0, zone.size.x - 64.0)
		var bay_count: int = maxi(1, int(floorf(usable_w / arch_bay_spacing)))
		var actual_spacing: float = zone.size.x / float(bay_count)

		var windows: Array[Rect2] = []
		var arches: Array[Dictionary] = []
		var pillars: Array[Rect2] = []
		var statues: Array[Dictionary] = []
		var braziers: Array[Dictionary] = []
		var chains: Array[Dictionary] = []
		var ash_specks: Array[Dictionary] = []

		# Cathedral bay arches, distant pointed nave windows, pillars, statues & braziers
		for b: int in range(bay_count):
			var bay_left: float = zone.position.x + float(b) * actual_spacing
			var bay_center_x: float = bay_left + actual_spacing * 0.5

			# Distant tall pointed lancet cathedral window centered in each bay
			var win_w: float = clampf(actual_spacing * 0.28, 54.0, 92.0)
			var win_h: float = clampf(zone.size.y * 0.44, 150.0, 270.0)
			var win_top: float = clampf(ceil_y + zone.size.y * 0.10, ceil_y + 24.0, floor_y - win_h - 90.0)
			var win_rect := Rect2(bay_center_x - win_w * 0.5, win_top, win_w, win_h)
			if win_rect.position.x >= zone.position.x + 12.0 and win_rect.end.x <= zone.end.x - 12.0:
				windows.append(win_rect)

			# Background gothic pointed arch colonnade grounded to floor
			var arch_h: float = clampf(zone.size.y * 0.56, 220.0, 340.0)
			var arch_w: float = arch_h * (256.0 / 320.0)
			var arch_rect := Rect2(bay_center_x - arch_w * 0.5, floor_y - arch_h, arch_w, arch_h)
			if arch_rect.position.x >= zone.position.x + 4.0 and arch_rect.end.x <= zone.end.x - 4.0:
				arches.append({
					"rect": arch_rect,
					"tint": Color(0.76, 0.78, 0.84, 0.88),
				})

			# Grounded standing ember brazier placed rhythmically in bays
			var brazier_h: float = rng.randf_range(92.0, 112.0)
			var brazier_w: float = brazier_h * (96.0 / 128.0)
			var brazier_offset: float = actual_spacing * (0.28 if (b % 2 == 0) else -0.28)
			var bx: float = clampf(
				bay_center_x + brazier_offset - brazier_w * 0.5,
				zone.position.x + 28.0,
				zone.end.x - brazier_w - 28.0
			)
			var brazier_rect := Rect2(bx, floor_y - brazier_h, brazier_w, brazier_h)
			braziers.append({
				"rect": brazier_rect,
				"phase": rng.randf_range(0.0, TAU),
				"speed": rng.randf_range(2.6, 4.4),
				"glow_radius": rng.randf_range(52.0, 74.0),
			})

			# Solemn hooded sentinel crypt statues placed in alternating alcoves
			if (b % 2 == 1) or (bay_count == 1):
				var statue_h: float = clampf(zone.size.y * 0.34, 168.0, 224.0)
				var statue_w: float = statue_h * (160.0 / 240.0)
				var sx: float = clampf(
					bay_center_x - statue_w * 0.5,
					zone.position.x + 24.0,
					zone.end.x - statue_w - 24.0
				)
				statues.append({
					"rect": Rect2(sx, floor_y - statue_h, statue_w, statue_h),
					"flip_h": (b % 4 == 3),
				})

			# Hanging rusted iron chains & shackles from upper vault
			var chain_count_bay: int = rng.randi_range(1, 2)
			for c: int in range(chain_count_bay):
				var chain_h: float = rng.randf_range(135.0, minf(240.0, zone.size.y * 0.42))
				var chain_w: float = chain_h * (64.0 / 240.0)
				var cx: float = clampf(
					bay_left + rng.randf_range(0.14, 0.86) * actual_spacing - chain_w * 0.5,
					zone.position.x + 18.0,
					zone.end.x - chain_w - 18.0
				)
				chains.append({
					"rect": Rect2(cx, ceil_y, chain_w, chain_h),
					"sway_phase": rng.randf_range(0.0, TAU),
					"sway_amp": rng.randf_range(0.008, 0.022),
					"tint": Color(0.78, 0.76, 0.78, rng.randf_range(0.72, 0.92)),
				})

		# Flanking fluted cracked gothic pillars on bay dividers (strictly inside zone)
		var pillar_w: float = 84.0
		var pillar_h: float = minf(zone.size.y, 440.0)
		for p: int in range(bay_count + 1):
			var divider_x: float = zone.position.x + float(p) * actual_spacing
			var px: float = clampf(
				divider_x - pillar_w * 0.5,
				zone.position.x + 2.0,
				zone.end.x - pillar_w - 2.0
			)
			pillars.append(Rect2(px, floor_y - pillar_h, pillar_w, pillar_h))

		# Drifting dark-fantasy ash specks strictly bounded to this zone
		for _i: int in range(ash_specks_per_zone):
			ash_specks.append({
				"u": rng.randf(),
				"v": rng.randf(),
				"fall_speed": rng.randf_range(9.0, 22.0),
				"drift_amp": rng.randf_range(6.0, 20.0),
				"drift_freq": rng.randf_range(0.35, 0.95),
				"phase": rng.randf_range(0.0, TAU),
				"radius": rng.randf_range(1.0, 2.3),
				"warmth": rng.randf(),
				"alpha": rng.randf_range(0.22, 0.55),
			})

		_zone_layouts.append({
			"zone": zone,
			"windows": windows,
			"arches": arches,
			"pillars": pillars,
			"statues": statues,
			"braziers": braziers,
			"chains": chains,
			"ash_specks": ash_specks,
		})


func _draw() -> void:
	for layout: Dictionary in _zone_layouts:
		var zone: Rect2 = layout["zone"]
		_draw_gothic_stone_wall(zone)
		_draw_distant_nave_windows(zone, layout["windows"])
		_draw_arches(layout["arches"])
		_draw_statues(layout["statues"])
		_draw_pillars(layout["pillars"])
		_draw_hanging_chains(layout["chains"])
		_draw_braziers(zone, layout["braziers"])
		if enable_ash_specks:
			_draw_ash_specks(zone, layout["ash_specks"])
		_draw_zone_crypt_vignette(zone)


func _draw_gothic_stone_wall(zone: Rect2) -> void:
	# Deep charcoal crypt base fill
	draw_rect(zone, Color(0.055, 0.062, 0.085, backdrop_opacity))

	# Seamless 128x128 gothic ashlar brick wall clipped strictly to `zone`
	var tile_tint := Color(0.74, 0.76, 0.84, 0.72 * backdrop_opacity)
	var start_x: float = zone.position.x
	var start_y: float = zone.position.y
	var end_x: float = zone.end.x
	var end_y: float = zone.end.y

	var y: float = start_y
	while y < end_y:
		var slice_h: float = minf(TILE_SIZE, end_y - y)
		var x: float = start_x
		while x < end_x:
			var slice_w: float = minf(TILE_SIZE, end_x - x)
			var dest := Rect2(x, y, slice_w, slice_h)
			var src := Rect2(0.0, 0.0, slice_w, slice_h)
			draw_texture_rect_region(TEX_STONE_BRICK_TILE, dest, src, tile_tint)
			x += TILE_SIZE
		y += TILE_SIZE

	# Subtle dark vault ceiling shadow band & floor grime shadow band
	var top_band_h: float = minf(120.0, zone.size.y * 0.24)
	draw_rect(Rect2(zone.position, Vector2(zone.size.x, top_band_h)), Color(0.03, 0.035, 0.05, 0.52 * backdrop_opacity))
	var bottom_band_h: float = minf(56.0, zone.size.y * 0.12)
	draw_rect(Rect2(Vector2(zone.position.x, zone.end.y - bottom_band_h), Vector2(zone.size.x, bottom_band_h)), Color(0.025, 0.028, 0.04, 0.48 * backdrop_opacity))


func _draw_distant_nave_windows(zone: Rect2, windows: Array) -> void:
	for win_variant: Variant in windows:
		var win: Rect2 = win_variant
		var cx: float = win.position.x + win.size.x * 0.5
		var spring_y: float = win.position.y + win.size.y * 0.34
		var left_x: float = win.position.x
		var right_x: float = win.end.x
		var bottom_y: float = win.end.y

		# Pointed gothic lancet window polygon
		var pts := PackedVector2Array([
			Vector2(left_x, bottom_y),
			Vector2(left_x, spring_y),
			Vector2(lerpf(left_x, cx, 0.25), lerpf(spring_y, win.position.y, 0.52)),
			Vector2(lerpf(left_x, cx, 0.65), lerpf(spring_y, win.position.y, 0.86)),
			Vector2(cx, win.position.y),
			Vector2(lerpf(right_x, cx, 0.65), lerpf(spring_y, win.position.y, 0.86)),
			Vector2(lerpf(right_x, cx, 0.25), lerpf(spring_y, win.position.y, 0.52)),
			Vector2(right_x, spring_y),
			Vector2(right_x, bottom_y),
		])

		# Recessed dark slate exterior twilight (strictly muted cold slate/ash — never bright fantasy)
		draw_colored_polygon(pts, Color(0.11, 0.135, 0.185, 0.85 * backdrop_opacity))

		# Upper pale ash-moonlight atmospheric gradient slice inside lancet
		var inner_pts := PackedVector2Array([
			Vector2(left_x + 5.0, bottom_y - 4.0),
			Vector2(left_x + 5.0, spring_y + 2.0),
			Vector2(cx, win.position.y + 7.0),
			Vector2(right_x - 5.0, spring_y + 2.0),
			Vector2(right_x - 5.0, bottom_y - 4.0),
		])
		draw_colored_polygon(inner_pts, Color(0.18, 0.215, 0.285, 0.55 * backdrop_opacity))

		# Faint cold diagonal moonlight shaft strictly clipped inside zone
		var shaft_bottom_y: float = zone.end.y
		var shaft_left_x: float = clampf(left_x - 36.0, zone.position.x, zone.end.x)
		var shaft_right_x: float = clampf(right_x + 14.0, zone.position.x, zone.end.x)
		var shaft_pts := PackedVector2Array([
			Vector2(left_x + 4.0, spring_y),
			Vector2(right_x - 4.0, spring_y),
			Vector2(shaft_right_x, shaft_bottom_y),
			Vector2(shaft_left_x, shaft_bottom_y),
		])
		draw_colored_polygon(shaft_pts, Color(0.24, 0.28, 0.36, 0.055 * backdrop_opacity))

		# Stone gothic mullions, transoms & quatrefoil tracery ribs
		var mullion_col := Color(0.06, 0.07, 0.095, 0.92 * backdrop_opacity)
		draw_polyline(pts, Color(0.25, 0.29, 0.37, 0.78 * backdrop_opacity), 2.5)
		draw_line(Vector2(cx, win.position.y + 8.0), Vector2(cx, bottom_y), mullion_col, 3.0)
		draw_line(Vector2(left_x + 2.0, spring_y + 18.0), Vector2(right_x - 2.0, spring_y + 18.0), mullion_col, 2.5)
		draw_line(Vector2(left_x + 2.0, lerpf(spring_y, bottom_y, 0.56)), Vector2(right_x - 2.0, lerpf(spring_y, bottom_y, 0.56)), mullion_col, 2.5)
		draw_arc(Vector2(cx, spring_y - 12.0), win.size.x * 0.18, 0.0, TAU, 16, mullion_col, 2.4)


func _draw_arches(arches: Array) -> void:
	for arch_variant: Variant in arches:
		var entry: Dictionary = arch_variant
		var rect: Rect2 = entry["rect"]
		var tint: Color = entry["tint"]
		tint.a *= backdrop_opacity
		draw_texture_rect(TEX_GOTHIC_ARCH, rect, false, tint)


func _draw_statues(statues: Array) -> void:
	for statue_variant: Variant in statues:
		var entry: Dictionary = statue_variant
		var rect: Rect2 = entry["rect"]
		var flip_h: bool = entry["flip_h"]
		var draw_rect_target: Rect2 = rect
		if flip_h:
			draw_rect_target = Rect2(rect.position.x + rect.size.x, rect.position.y, -rect.size.x, rect.size.y)
		draw_texture_rect(TEX_CRYPT_STATUE, draw_rect_target, false, Color(0.84, 0.86, 0.90, 0.92 * backdrop_opacity))


func _draw_pillars(pillars: Array) -> void:
	for pillar_variant: Variant in pillars:
		var rect: Rect2 = pillar_variant
		draw_texture_rect(TEX_CRACKED_PILLAR, rect, false, Color(0.82, 0.84, 0.90, 0.94 * backdrop_opacity))


func _draw_hanging_chains(chains: Array) -> void:
	for chain_variant: Variant in chains:
		var entry: Dictionary = chain_variant
		var rect: Rect2 = entry["rect"]
		var phase: float = entry["sway_phase"]
		var amp: float = entry["sway_amp"]
		var tint: Color = entry["tint"]
		tint.a *= backdrop_opacity

		var pivot := Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y)
		var angle: float = sin(_elapsed * 0.9 + phase) * amp
		draw_set_transform(pivot, angle, Vector2.ONE)
		draw_texture_rect(
			TEX_HANGING_CHAINS,
			Rect2(-rect.size.x * 0.5, 0.0, rect.size.x, rect.size.y),
			false,
			tint
		)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_braziers(zone: Rect2, braziers: Array) -> void:
	for brazier_variant: Variant in braziers:
		var entry: Dictionary = brazier_variant
		var rect: Rect2 = entry["rect"]
		var phase: float = entry["phase"]
		var speed: float = entry["speed"]
		var base_radius: float = entry["glow_radius"]

		# Organic dim ember flicker (warm dark-souls ember tone, subtle & grounded)
		var flicker: float = 0.86
		if ember_flicker_strength > 0.0:
			var wave: float = (
				sin(_elapsed * speed + phase) * 0.55
				+ sin(_elapsed * (speed * 2.13) + phase * 1.7) * 0.30
				+ cos(_elapsed * (speed * 0.67) + phase * 0.5) * 0.15
			)
			flicker = clampf(0.88 + wave * 0.16 * ember_flicker_strength, 0.62, 1.18)

		var coal_center := Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y + rect.size.y * 0.33)
		var max_r_x: float = minf(coal_center.x - zone.position.x, zone.end.x - coal_center.x)
		var max_r_y: float = minf(coal_center.y - zone.position.y, zone.end.y - coal_center.y)
		var clamped_r: float = minf(base_radius * flicker, minf(max_r_x, max_r_y))

		if clamped_r > 8.0 and ember_flicker_strength > 0.0:
			draw_circle(coal_center, clamped_r, Color(0.58, 0.18, 0.07, 0.09 * flicker * backdrop_opacity))
			draw_circle(coal_center, clamped_r * 0.62, Color(0.82, 0.32, 0.10, 0.13 * flicker * backdrop_opacity))
			draw_circle(coal_center, clamped_r * 0.30, Color(0.96, 0.58, 0.22, 0.18 * flicker * backdrop_opacity))

		draw_texture_rect(TEX_EMBER_BRAZIER, rect, false, Color(0.95, 0.92, 0.90, backdrop_opacity))

		# Tiny rising smoldering ember sparks above coals (clamped inside zone)
		if ember_flicker_strength > 0.0:
			for s: int in range(3):
				var cycle: float = fposmod(_elapsed * (0.45 + float(s) * 0.17) + phase + float(s) * 0.37, 1.0)
				var sx: float = coal_center.x + sin(_elapsed * 2.1 + phase + float(s) * 2.4) * (5.0 + cycle * 9.0)
				var sy: float = coal_center.y - 4.0 - cycle * 36.0
				if zone.has_point(Vector2(sx, sy)):
					var spark_alpha: float = (1.0 - cycle) * 0.65 * backdrop_opacity
					var spark_col := Color(0.95, 0.48, 0.16, spark_alpha) if s != 1 else Color(1.0, 0.78, 0.42, spark_alpha)
					draw_circle(Vector2(sx, sy), lerpf(1.6, 0.7, cycle), spark_col)


func _draw_ash_specks(zone: Rect2, specks: Array) -> void:
	for speck_variant: Variant in specks:
		var s: Dictionary = speck_variant
		var fall_speed: float = s["fall_speed"]
		var drift_amp: float = s["drift_amp"]
		var drift_freq: float = s["drift_freq"]
		var phase: float = s["phase"]
		var radius: float = s["radius"]
		var warmth: float = s["warmth"]
		var alpha: float = s["alpha"] * backdrop_opacity

		var y_offset: float = fposmod(float(s["v"]) * zone.size.y + _elapsed * fall_speed, zone.size.y)
		var base_x: float = float(s["u"]) * zone.size.x + sin(_elapsed * drift_freq + phase) * drift_amp
		var wrapped_x: float = fposmod(base_x, zone.size.x)
		var pos := Vector2(zone.position.x + wrapped_x, zone.position.y + y_offset)

		# Pale muted ash grey with occasional dim warm cinder flake
		var col: Color = Color(0.56, 0.58, 0.63, alpha)
		if warmth > 0.84:
			col = Color(0.86, 0.42, 0.18, alpha * 0.85)
		draw_circle(pos, radius, col)


func _draw_zone_crypt_vignette(zone: Rect2) -> void:
	# Subtle dark border pilaster edges so Gothic zones frame cleanly with zero bleed
	var edge_w: float = minf(22.0, zone.size.x * 0.04)
	var edge_col := Color(0.03, 0.035, 0.05, 0.42 * backdrop_opacity)
	draw_rect(Rect2(zone.position, Vector2(edge_w, zone.size.y)), edge_col)
	draw_rect(Rect2(Vector2(zone.end.x - edge_w, zone.position.y), Vector2(edge_w, zone.size.y)), edge_col)
