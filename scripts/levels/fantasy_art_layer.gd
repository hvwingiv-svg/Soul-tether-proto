@tool
class_name FantasyArtLayer
extends Node2D
## Renders Luminous Illustrated Fantasy environments (Ori x Ender Lilies aesthetic)
## strictly inside designated Fantasy zones without bleeding into Gothic areas.
## Loads custom illustrated SVG assets for bioluminescent vines, azure/amethyst crystal
## clusters, gossamer spider-silk canopies, floating spirit lanterns, ancient silver-barked
## sanctuary trees, and translucent crystal walkway tiles, layered with gentle vine sway
## and drifting glowing firefly motes.

const TEX_VINE: Texture2D = preload("res://assets/art/environment/fantasy/bioluminescent_vine.svg")
const TEX_CRYSTAL: Texture2D = preload("res://assets/art/environment/fantasy/crystal_cluster.svg")
const TEX_CANOPY: Texture2D = preload("res://assets/art/environment/fantasy/gossamer_canopy.svg")
const TEX_LANTERN: Texture2D = preload("res://assets/art/environment/fantasy/spirit_lantern.svg")
const TEX_TREE: Texture2D = preload("res://assets/art/environment/fantasy/luminous_tree.svg")
const TEX_BRIDGE_TILE: Texture2D = preload("res://assets/art/environment/fantasy/crystal_bridge_tile.svg")

@export var fantasy_zones: Array[Rect2] = [
	# Bioluminescent One-Way Sanctuary
	Rect2(-440.0, -160.0, 520.0, 520.0),
	# Air-Dash Crystal Chasm
	Rect2(1120.0, -160.0, 705.0, 684.0),
	# Fragile Crystal Bridge Chasm & Gossamer Web Canopy
	Rect2(2830.0, -160.0, 860.0, 684.0),
]:
	set(value):
		fantasy_zones = value
		_rebuild_layout()
		queue_redraw()

@export_range(0.0, 1.5, 0.05) var atmosphere_intensity: float = 1.0:
	set(value):
		atmosphere_intensity = value
		queue_redraw()

@export_range(0.1, 3.0, 0.05) var sway_speed: float = 1.15
@export_range(4, 60, 1) var spores_per_zone: int = 24:
	set(value):
		spores_per_zone = value
		_rebuild_layout()
		queue_redraw()

@export var ground_reference_y: float = 320.0:
	set(value):
		ground_reference_y = value
		_rebuild_layout()
		queue_redraw()

@export var zone_edge_feather: float = 64.0:
	set(value):
		zone_edge_feather = maxf(8.0, value)
		queue_redraw()

var _time: float = 0.0
var _zone_layouts: Array[Dictionary] = []


func _ready() -> void:
	z_index = -8
	_rebuild_layout()
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if _zone_layouts.size() != fantasy_zones.size():
		_rebuild_layout()
	queue_redraw()


func rebuild() -> void:
	_rebuild_layout()
	queue_redraw()


func _rebuild_layout() -> void:
	_zone_layouts.clear()

	for zone_idx in range(fantasy_zones.size()):
		var zone: Rect2 = fantasy_zones[zone_idx].abs()
		if zone.size.x < 32.0 or zone.size.y < 32.0:
			continue

		var rng := RandomNumberGenerator.new()
		rng.seed = int(zone_idx * 9187 + int(zone.position.x * 13.0) + int(zone.size.x * 31.0))

		var floor_y: float = clampf(ground_reference_y, zone.position.y + zone.size.y * 0.45, zone.end.y)
		var is_deep_chasm: bool = (zone.end.y - floor_y) > 90.0

		var trees: Array[Dictionary] = []
		var canopies: Array[Dictionary] = []
		var vines: Array[Dictionary] = []
		var crystals: Array[Dictionary] = []
		var lanterns: Array[Dictionary] = []
		var bridge_accents: Array[Dictionary] = []
		var rays: Array[Dictionary] = []
		var spores: Array[Dictionary] = []

		# 1. Soft moonlit god-ray shafts strictly inside the zone
		var ray_count: int = maxi(2, int(zone.size.x / 220.0))
		var ray_margin: float = minf(zone.size.x * 0.35, 56.0)
		for i in range(ray_count):
			var frac: float = (float(i) + rng.randf_range(0.28, 0.72)) / float(ray_count)
			var rx: float = lerpf(zone.position.x + ray_margin, zone.end.x - ray_margin, frac)
			var rw: float = minf(zone.size.x * 0.3, rng.randf_range(44.0, 92.0))
			rays.append({
				"x": rx,
				"width": rw,
				"slant": rng.randf_range(26.0, 58.0),
				"phase": rng.randf_range(0.0, TAU),
				"tint": Color(0.45, 0.94, 0.96, 1.0) if (i % 2 == 0) else Color(0.76, 0.66, 1.0, 1.0),
			})

		# 2. Ancient silver-barked sanctuary trees along the distant sanctuary horizon
		var tree_count: int = maxi(1, int(zone.size.x / 270.0))
		for i in range(tree_count):
			var scale_f: float = rng.randf_range(0.78, 1.08)
			var draw_w: float = minf(zone.size.x * 0.85, 256.0 * scale_f)
			var draw_h: float = draw_w * (320.0 / 256.0)
			var margin_x: float = minf(zone.size.x * 0.45, draw_w * 0.52)
			var frac: float = (float(i) + 0.5) / float(tree_count)
			var tx: float = lerpf(zone.position.x + margin_x, zone.end.x - margin_x, frac)
			tx = clampf(tx + rng.randf_range(-24.0, 24.0), zone.position.x + margin_x, zone.end.x - margin_x)
			var base_y: float = floor_y + rng.randf_range(2.0, 14.0)
			if is_deep_chasm:
				base_y = minf(zone.end.y, floor_y + rng.randf_range(70.0, 145.0))
			trees.append({
				"pos": Vector2(tx, base_y),
				"size": Vector2(draw_w, draw_h),
				"flip_x": rng.randf() > 0.5,
				"alpha": rng.randf_range(0.42, 0.62),
				"tint": Color(0.84, 0.96, 1.0, 1.0) if (i % 2 == 0) else Color(0.88, 0.86, 1.0, 1.0),
			})

		# 3. Overhead gossamer spider-silk web arches
		var canopy_count: int = maxi(1, int(zone.size.x / 250.0))
		for i in range(canopy_count):
			var span_w: float = minf(zone.size.x * 0.92, rng.randf_range(210.0, 268.0))
			var span_h: float = span_w * (160.0 / 256.0)
			var canopy_margin: float = minf(zone.size.x * 0.48, span_w * 0.5 + 6.0)
			var frac: float = (float(i) + 0.5) / float(canopy_count)
			var cx: float = lerpf(zone.position.x + canopy_margin, zone.end.x - canopy_margin, frac)
			canopies.append({
				"pos": Vector2(cx, zone.position.y + rng.randf_range(0.0, 20.0)),
				"size": Vector2(span_w, span_h),
				"phase": rng.randf_range(0.0, TAU),
				"alpha": rng.randf_range(0.58, 0.82),
			})

		# 4. Draping bioluminescent vines with independent sway phases
		var vine_count: int = maxi(3, int(zone.size.x / 128.0))
		for i in range(vine_count):
			var v_scale: float = rng.randf_range(0.62, 1.05)
			var max_h: float = minf(256.0 * v_scale, zone.size.y * 0.72)
			var actual_scale: float = max_h / 256.0
			var vine_margin: float = minf(zone.size.x * 0.44, 64.0 * actual_scale + 8.0)
			var frac: float = (float(i) + rng.randf_range(0.2, 0.8)) / float(vine_count)
			var vx: float = lerpf(zone.position.x + vine_margin, zone.end.x - vine_margin, frac)
			var vy: float = zone.position.y + rng.randf_range(-4.0, 26.0)
			vines.append({
				"pivot": Vector2(vx, vy),
				"scale": Vector2(actual_scale * (-1.0 if rng.randf() > 0.5 else 1.0), actual_scale),
				"phase": rng.randf_range(0.0, TAU),
				"speed": rng.randf_range(0.75, 1.35),
				"amp": rng.randf_range(0.032, 0.068),
				"alpha": rng.randf_range(0.64, 0.90),
			})

		# 5. Faceted azure & amethyst crystal clusters along sanctuary floor / chasm bed
		var crystal_count: int = maxi(2, int(zone.size.x / 185.0))
		for i in range(crystal_count):
			var c_scale: float = rng.randf_range(0.54, 0.96)
			var cw: float = minf(zone.size.x * 0.45, 160.0 * c_scale)
			var ch: float = cw
			var c_margin: float = minf(zone.size.x * 0.45, cw * 0.5 + 10.0)
			var frac: float = (float(i) + rng.randf_range(0.22, 0.78)) / float(crystal_count)
			var cx: float = lerpf(zone.position.x + c_margin, zone.end.x - c_margin, frac)
			var cy: float = floor_y + rng.randf_range(2.0, 8.0)
			if is_deep_chasm and (i % 2 == 1):
				cy = minf(zone.end.y, zone.end.y - rng.randf_range(16.0, 32.0))
			crystals.append({
				"pos": Vector2(cx, cy),
				"size": Vector2(cw, ch),
				"flip_x": rng.randf() > 0.5,
				"phase": rng.randf_range(0.0, TAU),
				"alpha": rng.randf_range(0.68, 0.92),
			})

		# 6. Floating translucent blossom spirit lanterns
		var lantern_count: int = maxi(2, int(zone.size.x / 230.0))
		var min_ly: float = zone.position.y + minf(115.0, zone.size.y * 0.24)
		var max_ly: float = maxf(min_ly + 16.0, floor_y - 84.0)
		for i in range(lantern_count):
			var l_scale: float = rng.randf_range(0.58, 0.88)
			var lw: float = 96.0 * l_scale
			var lh: float = 128.0 * l_scale
			var l_margin: float = minf(zone.size.x * 0.44, lw * 0.6 + 14.0)
			var frac: float = (float(i) + rng.randf_range(0.25, 0.75)) / float(lantern_count)
			var lx: float = lerpf(zone.position.x + l_margin, zone.end.x - l_margin, frac)
			var ly: float = lerpf(min_ly, max_ly, rng.randf_range(0.18, 0.82))
			lanterns.append({
				"base_pos": Vector2(lx, ly),
				"size": Vector2(lw, lh),
				"bob_amp": rng.randf_range(6.0, 12.5),
				"bob_speed": rng.randf_range(0.85, 1.45),
				"phase": rng.randf_range(0.0, TAU),
				"alpha": rng.randf_range(0.76, 0.95),
			})

		# 7. Translucent crystal walkway accent segments along sanctuary ledges / chasm rim
		var bridge_count: int = maxi(1, int(zone.size.x / 340.0))
		for i in range(bridge_count):
			var bw: float = minf(zone.size.x * 0.78, 128.0 * rng.randf_range(0.95, 1.35))
			var bh: float = 48.0 * (bw / 128.0)
			var b_margin: float = minf(zone.size.x * 0.46, bw * 0.5 + 16.0)
			var frac: float = (float(i) + 0.5) / float(bridge_count)
			var bx: float = lerpf(zone.position.x + b_margin, zone.end.x - b_margin, frac)
			var by: float = floor_y - 6.0 if not is_deep_chasm else minf(zone.end.y - bh, floor_y + 18.0)
			bridge_accents.append({
				"rect": Rect2(Vector2(bx - bw * 0.5, by), Vector2(bw, bh)),
				"phase": rng.randf_range(0.0, TAU),
				"alpha": rng.randf_range(0.45, 0.70),
			})

		# 8. Floating bioluminescent firefly motes / sanctuary spores
		var spore_palette: Array[Color] = [
			Color(0.48, 0.96, 0.95, 1.0), # Ethereal cyan
			Color(0.74, 0.99, 0.98, 1.0), # Moonlight aqua
			Color(0.76, 0.66, 1.00, 1.0), # Soft amethyst lavender
			Color(0.92, 0.96, 1.00, 1.0), # Pearl wisp white
		]
		for i in range(spores_per_zone):
			spores.append({
				"seed_x": rng.randf(),
				"seed_y": rng.randf(),
				"drift_x": rng.randf_range(-10.0, 10.0),
				"rise_speed": rng.randf_range(7.0, 18.0),
				"wobble_amp": rng.randf_range(10.0, 28.0),
				"wobble_freq": rng.randf_range(0.55, 1.45),
				"twinkle_freq": rng.randf_range(1.4, 3.4),
				"phase": rng.randf_range(0.0, TAU),
				"radius": rng.randf_range(1.6, 3.6),
				"color": spore_palette[i % spore_palette.size()],
			})

		_zone_layouts.append({
			"rect": zone,
			"floor_y": floor_y,
			"rays": rays,
			"trees": trees,
			"canopies": canopies,
			"vines": vines,
			"crystals": crystals,
			"lanterns": lanterns,
			"bridge_accents": bridge_accents,
			"spores": spores,
		})


func _draw() -> void:
	if atmosphere_intensity <= 0.001:
		return

	for layout: Dictionary in _zone_layouts:
		var zone: Rect2 = layout["rect"]
		_draw_zone_atmosphere(zone, layout)
		_draw_zone_trees(zone, layout)
		_draw_zone_canopies(zone, layout)
		_draw_zone_vines(zone, layout)
		_draw_zone_bridge_accents(zone, layout)
		_draw_zone_crystals(zone, layout)
		_draw_zone_lanterns(zone, layout)
		_draw_zone_spores(zone, layout)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _edge_fade(x: float, zone: Rect2) -> float:
	var dist_left: float = x - zone.position.x
	var dist_right: float = zone.end.x - x
	var min_dist: float = minf(dist_left, dist_right)
	if min_dist <= 0.0:
		return 0.0
	return clampf(min_dist / zone_edge_feather, 0.0, 1.0)


func _draw_zone_atmosphere(zone: Rect2, layout: Dictionary) -> void:
	# Feathered ethereal twilight-teal & moonlit-indigo sanctuary mist wash (zero horizontal bleed)
	var strip_count: int = 12
	var strip_w: float = zone.size.x / float(strip_count)
	for s in range(strip_count):
		var sx: float = zone.position.x + strip_w * float(s)
		var center_x: float = sx + strip_w * 0.5
		var edge_a: float = _edge_fade(center_x, zone)
		if edge_a <= 0.01:
			continue

		var upper_rect := Rect2(Vector2(sx, zone.position.y), Vector2(strip_w + 0.5, zone.size.y * 0.58))
		var lower_rect := Rect2(Vector2(sx, zone.position.y + zone.size.y * 0.52), Vector2(strip_w + 0.5, zone.size.y * 0.48))

		draw_rect(upper_rect, Color(0.08, 0.24, 0.34, 0.24 * edge_a * atmosphere_intensity))
		draw_rect(lower_rect, Color(0.14, 0.36, 0.46, 0.16 * edge_a * atmosphere_intensity))

	# Gentle diagonal moonlight god-rays clamped inside the zone bounds
	for ray: Dictionary in layout["rays"]:
		var rx: float = ray["x"]
		var rw: float = ray["width"]
		var slant: float = ray["slant"]
		var phase: float = ray["phase"]
		var tint: Color = ray["tint"]
		var shimmer: float = 0.72 + 0.28 * sin(_time * 0.65 + phase)

		var top_l: float = clampf(rx - rw * 0.5, zone.position.x + 4.0, zone.end.x - 4.0)
		var top_r: float = clampf(rx + rw * 0.5, zone.position.x + 4.0, zone.end.x - 4.0)
		var bot_l: float = clampf(top_l + slant, zone.position.x + 4.0, zone.end.x - 4.0)
		var bot_r: float = clampf(top_r + slant * 1.25, zone.position.x + 4.0, zone.end.x - 4.0)
		var edge_a: float = _edge_fade((top_l + top_r) * 0.5, zone)

		var ray_alpha: float = 0.055 * shimmer * edge_a * atmosphere_intensity
		var poly := PackedVector2Array([
			Vector2(top_l, zone.position.y),
			Vector2(top_r, zone.position.y),
			Vector2(bot_r, zone.end.y),
			Vector2(bot_l, zone.end.y),
		])
		draw_colored_polygon(poly, Color(tint.r, tint.g, tint.b, ray_alpha))

	# Soft bioluminescent ground mist ribbon along the sanctuary floor line
	var floor_y: float = layout["floor_y"]
	var mist_h: float = 54.0
	var mist_y: float = clampf(floor_y - mist_h * 0.7, zone.position.y, zone.end.y - mist_h)
	for s in range(strip_count):
		var sx: float = zone.position.x + strip_w * float(s)
		var edge_a: float = _edge_fade(sx + strip_w * 0.5, zone)
		var pulse: float = 0.82 + 0.18 * sin(_time * 0.9 + float(s) * 0.55)
		draw_rect(
			Rect2(Vector2(sx, mist_y), Vector2(strip_w + 0.5, mist_h)),
			Color(0.32, 0.86, 0.92, 0.08 * pulse * edge_a * atmosphere_intensity)
		)


func _draw_zone_trees(zone: Rect2, layout: Dictionary) -> void:
	for tree: Dictionary in layout["trees"]:
		var pos: Vector2 = tree["pos"]
		var sz: Vector2 = tree["size"]
		var flip_x: bool = tree["flip_x"]
		var alpha: float = tree["alpha"] * _edge_fade(pos.x, zone) * atmosphere_intensity
		if alpha <= 0.01:
			continue

		var tint: Color = tree["tint"]
		var draw_rect_local := Rect2(Vector2(-sz.x * 0.5, -sz.y), sz)
		var sx: float = -1.0 if flip_x else 1.0
		draw_set_transform(pos, 0.0, Vector2(sx, 1.0))
		draw_texture_rect(TEX_TREE, draw_rect_local, false, Color(tint.r, tint.g, tint.b, alpha))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_zone_canopies(zone: Rect2, layout: Dictionary) -> void:
	for canopy: Dictionary in layout["canopies"]:
		var pos: Vector2 = canopy["pos"]
		var sz: Vector2 = canopy["size"]
		var phase: float = canopy["phase"]
		var shimmer: float = 0.86 + 0.14 * sin(_time * 1.1 + phase)
		var alpha: float = canopy["alpha"] * shimmer * _edge_fade(pos.x, zone) * atmosphere_intensity
		if alpha <= 0.01:
			continue

		var rect := Rect2(Vector2(pos.x - sz.x * 0.5, pos.y), sz)
		draw_texture_rect(TEX_CANOPY, rect, false, Color(0.92, 0.98, 1.0, alpha))


func _draw_zone_vines(zone: Rect2, layout: Dictionary) -> void:
	for vine: Dictionary in layout["vines"]:
		var pivot: Vector2 = vine["pivot"]
		var v_scale: Vector2 = vine["scale"]
		var phase: float = vine["phase"]
		var speed: float = vine["speed"]
		var amp: float = vine["amp"]
		var alpha: float = vine["alpha"] * _edge_fade(pivot.x, zone) * atmosphere_intensity
		if alpha <= 0.01:
			continue

		# Gentle layered wind sway around the top anchor pivot
		var sway_angle: float = sin(_time * sway_speed * speed + phase) * amp
		sway_angle += sin(_time * sway_speed * speed * 0.47 + phase * 1.7) * (amp * 0.35)

		draw_set_transform(pivot, sway_angle, v_scale)
		draw_texture_rect(
			TEX_VINE,
			Rect2(Vector2(-64.0, 0.0), Vector2(128.0, 256.0)),
			false,
			Color(0.92, 1.0, 0.99, alpha)
		)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_zone_bridge_accents(zone: Rect2, layout: Dictionary) -> void:
	for accent: Dictionary in layout["bridge_accents"]:
		var rect: Rect2 = accent["rect"]
		var phase: float = accent["phase"]
		var shimmer: float = 0.82 + 0.18 * sin(_time * 1.6 + phase)
		var alpha: float = accent["alpha"] * shimmer * _edge_fade(rect.get_center().x, zone) * atmosphere_intensity
		if alpha <= 0.01:
			continue

		draw_texture_rect(TEX_BRIDGE_TILE, rect, false, Color(0.88, 0.98, 1.0, alpha))


func _draw_zone_crystals(zone: Rect2, layout: Dictionary) -> void:
	for crystal: Dictionary in layout["crystals"]:
		var pos: Vector2 = crystal["pos"]
		var sz: Vector2 = crystal["size"]
		var flip_x: bool = crystal["flip_x"]
		var phase: float = crystal["phase"]
		var pulse: float = 0.84 + 0.16 * sin(_time * 1.45 + phase)
		var alpha: float = crystal["alpha"] * _edge_fade(pos.x, zone) * atmosphere_intensity
		if alpha <= 0.01:
			continue

		var sx: float = -1.0 if flip_x else 1.0
		draw_set_transform(pos, 0.0, Vector2(sx, 1.0))

		# Subtle luminous crystal refraction aura in local crystal coordinates
		draw_circle(
			Vector2(0.0, -sz.y * 0.36),
			sz.x * 0.34,
			Color(0.38, 0.90, 0.98, 0.11 * pulse * alpha)
		)

		draw_texture_rect(
			TEX_CRYSTAL,
			Rect2(Vector2(-sz.x * 0.5, -sz.y), sz),
			false,
			Color(0.92 + 0.08 * pulse, 0.96 + 0.04 * pulse, 1.0, alpha)
		)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_zone_lanterns(zone: Rect2, layout: Dictionary) -> void:
	for lantern: Dictionary in layout["lanterns"]:
		var base_pos: Vector2 = lantern["base_pos"]
		var sz: Vector2 = lantern["size"]
		var bob_amp: float = lantern["bob_amp"]
		var bob_speed: float = lantern["bob_speed"]
		var phase: float = lantern["phase"]

		var bob_y: float = sin(_time * bob_speed + phase) * bob_amp
		var sway_x: float = cos(_time * bob_speed * 0.65 + phase) * (bob_amp * 0.35)
		var tilt: float = sin(_time * bob_speed * 0.8 + phase) * 0.055
		var pos: Vector2 = base_pos + Vector2(sway_x, bob_y)
		var pulse: float = 0.82 + 0.18 * sin(_time * 2.2 + phase)
		var alpha: float = lantern["alpha"] * _edge_fade(pos.x, zone) * atmosphere_intensity
		if alpha <= 0.01:
			continue

		draw_set_transform(pos, tilt, Vector2.ONE)

		# Soft layered spirit glow halo behind the floating lantern
		draw_circle(Vector2.ZERO, sz.x * 0.58, Color(0.42, 0.95, 0.94, 0.12 * pulse * alpha))
		draw_circle(Vector2.ZERO, sz.x * 0.30, Color(0.84, 0.98, 1.0, 0.18 * pulse * alpha))

		draw_texture_rect(
			TEX_LANTERN,
			Rect2(-sz * 0.5, sz),
			false,
			Color(1.0, 1.0, 1.0, alpha)
		)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_zone_spores(zone: Rect2, layout: Dictionary) -> void:
	var pad: float = 12.0
	var inner_w: float = maxf(16.0, zone.size.x - pad * 2.0)
	var inner_h: float = maxf(16.0, zone.size.y - pad * 2.0)

	for spore: Dictionary in layout["spores"]:
		var seed_x: float = spore["seed_x"]
		var seed_y: float = spore["seed_y"]
		var drift_x: float = spore["drift_x"]
		var rise_speed: float = spore["rise_speed"]
		var wobble_amp: float = spore["wobble_amp"]
		var wobble_freq: float = spore["wobble_freq"]
		var twinkle_freq: float = spore["twinkle_freq"]
		var phase: float = spore["phase"]
		var radius: float = spore["radius"]
		var col: Color = spore["color"]

		# Vertical upward drift wrapped seamlessly inside the zone height
		var norm_y: float = fposmod(seed_y - (_time * rise_speed) / inner_h, 1.0)
		var py: float = zone.position.y + pad + norm_y * inner_h

		# Gentle horizontal wandering wrapped & clamped strictly inside the zone width
		var base_x: float = fposmod(seed_x * inner_w + _time * drift_x, inner_w)
		var px: float = zone.position.x + pad + base_x + sin(_time * wobble_freq + phase) * wobble_amp
		px = clampf(px, zone.position.x + pad, zone.end.x - pad)

		# Smooth vertical and horizontal edge fade so spores never pop or cross into Gothic zones
		var v_fade: float = clampf(minf(norm_y, 1.0 - norm_y) * 5.0, 0.0, 1.0)
		var h_fade: float = _edge_fade(px, zone)
		var twinkle: float = 0.42 + 0.58 * (0.5 + 0.5 * sin(_time * twinkle_freq + phase))
		var alpha: float = v_fade * h_fade * twinkle * atmosphere_intensity
		if alpha <= 0.02:
			continue

		var pos := Vector2(px, py)
		draw_circle(pos, radius * 3.1, Color(col.r, col.g, col.b, 0.16 * alpha))
		draw_circle(pos, radius * 1.65, Color(col.r, col.g, col.b, 0.42 * alpha))
		draw_circle(pos, radius * 0.72, Color(1.0, 1.0, 1.0, 0.92 * alpha))
