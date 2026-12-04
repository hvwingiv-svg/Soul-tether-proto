class_name WebAnchor
extends Area2D
## Overhead grapple / swing point for Healer's Web Swinging traversal unlock.
## Registered in group "web_anchors" for fast target acquisition.

signal highlight_changed(active: bool)

const LAYER_PLAYER := 4

@export var swing_radius: float = 240.0
@export var anchor_color: Color = Color(0.56, 0.94, 1.0, 1.0)
@export var highlight_color: Color = Color(0.88, 0.99, 1.0, 1.0)
@export var show_prompt_when_highlighted: bool = true
@export var prompt_text: String = "WEB SWING"

var is_highlighted: bool = false
var is_attached: bool = false

var _healer_in_range: bool = false
var _highlight_blend: float = 0.0
var _range_ring_blend: float = 0.0
var _time: float = 0.0


func _ready() -> void:
	add_to_group("web_anchors")
	collision_layer = 0
	collision_mask = LAYER_PLAYER
	monitoring = true
	monitorable = false

	_setup_range_sensor()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta

	var target_hi := 1.0 if (is_highlighted or is_attached) else 0.0
	_highlight_blend = lerpf(_highlight_blend, target_hi, minf(1.0, delta * 12.0))

	var target_ring := 1.0 if (is_highlighted or is_attached or _healer_in_range) else 0.0
	_range_ring_blend = lerpf(_range_ring_blend, target_ring, minf(1.0, delta * 8.0))

	queue_redraw()


func set_highlighted(active: bool) -> void:
	if is_highlighted == active:
		return
	is_highlighted = active
	highlight_changed.emit(active)
	queue_redraw()


func set_attached(active: bool) -> void:
	if is_attached == active:
		return
	is_attached = active
	queue_redraw()


func get_anchor_global_position() -> Vector2:
	return global_position


func is_position_in_range(world_pos: Vector2) -> bool:
	return global_position.distance_to(world_pos) <= swing_radius


func _setup_range_sensor() -> void:
	var shape_node := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape_node != null and shape_node.shape is CircleShape2D:
		swing_radius = (shape_node.shape as CircleShape2D).radius
		return

	if shape_node == null:
		shape_node = CollisionShape2D.new()
		shape_node.name = "CollisionShape2D"
		add_child(shape_node)

	var circle := CircleShape2D.new()
	circle.radius = swing_radius
	shape_node.shape = circle


func _on_body_entered(body: Node) -> void:
	var ch := body as CharacterController
	if ch != null and ch.role_id == &"healer":
		_healer_in_range = true


func _on_body_exited(body: Node) -> void:
	var ch := body as CharacterController
	if ch != null and ch.role_id == &"healer":
		_healer_in_range = false


func _draw() -> void:
	var pulse := 0.78 + 0.22 * sin(_time * 3.2)
	var core_col := anchor_color.lerp(highlight_color, _highlight_blend)

	# Subtle dashed swing range ring when Healer is nearby or anchor is highlighted
	if _range_ring_blend > 0.02:
		var ring_alpha := (0.14 + 0.22 * _highlight_blend) * _range_ring_blend
		var ring_col := Color(core_col.r, core_col.g, core_col.b, ring_alpha)
		var dash_count := 36
		var step := TAU / float(dash_count)
		var spin_offset := _time * (0.35 if is_attached else 0.14)
		for i in range(dash_count):
			var a0 := spin_offset + step * float(i)
			var a1 := a0 + step * 0.52
			draw_arc(Vector2.ZERO, swing_radius, a0, a1, 3, ring_col, 1.5 + _highlight_blend * 0.6, true)

	# Upper stone/silk ceiling mount bracket
	draw_line(Vector2(0.0, -24.0), Vector2(0.0, -10.0), Color(core_col.r, core_col.g, core_col.b, 0.55), 2.0, true)
	draw_rect(Rect2(Vector2(-10.0, -27.0), Vector2(20.0, 5.0)), Color(0.24, 0.28, 0.36, 0.92))

	# Radial spider-silk gossamer mandala
	var spoke_count := 6
	var outer_r := 18.0 + _highlight_blend * 4.5
	var inner_r := 10.0 + _highlight_blend * 2.0
	var silk_col := Color(core_col.r, core_col.g, core_col.b, 0.36 + 0.36 * _highlight_blend)
	var outer_pts := PackedVector2Array()
	var inner_pts := PackedVector2Array()
	var web_rot := _time * (1.2 if is_attached else 0.2)

	for i in range(spoke_count):
		var angle := web_rot + (TAU * float(i) / float(spoke_count))
		var dir := Vector2(cos(angle), sin(angle))
		var p_out := dir * outer_r
		var p_in := dir * inner_r
		outer_pts.append(p_out)
		inner_pts.append(p_in)
		draw_line(Vector2.ZERO, p_out, silk_col, 1.2, true)

	outer_pts.append(outer_pts[0])
	inner_pts.append(inner_pts[0])
	draw_polyline(outer_pts, silk_col, 1.1, true)
	draw_polyline(inner_pts, Color(core_col.r, core_col.g, core_col.b, 0.55 + 0.35 * _highlight_blend), 1.3, true)

	# Ambient luminous halo
	draw_circle(Vector2.ZERO, 15.0 + _highlight_blend * 6.0, Color(core_col.r, core_col.g, core_col.b, (0.14 + 0.18 * _highlight_blend) * pulse))

	# Faceted diamond silk crystal core
	var cr := 8.5 + _highlight_blend * 2.0
	var diamond := PackedVector2Array([
		Vector2(0.0, -cr * 1.25),
		Vector2(cr * 0.85, 0.0),
		Vector2(0.0, cr * 1.25),
		Vector2(-cr * 0.85, 0.0),
	])
	draw_colored_polygon(diamond, Color(core_col.r, core_col.g, core_col.b, 0.88))
	draw_colored_polygon(PackedVector2Array([
		Vector2(0.0, -cr * 0.65),
		Vector2(cr * 0.42, 0.0),
		Vector2(0.0, cr * 0.65),
		Vector2(-cr * 0.42, 0.0),
	]), Color(1.0, 1.0, 1.0, 0.92 * pulse))

	# Rotating lock-on reticle brackets when highlighted or actively swinging
	if _highlight_blend > 0.08:
		var ret_r := 25.0 - _highlight_blend * 2.0
		var ret_col := Color(highlight_color.r, highlight_color.g, highlight_color.b, 0.90 * _highlight_blend)
		var rot_base := -_time * 1.8
		for q in range(4):
			var a := rot_base + PI * 0.5 * float(q)
			draw_arc(Vector2.ZERO, ret_r, a - 0.24, a + 0.24, 5, ret_col, 2.2, true)

		if show_prompt_when_highlighted and not is_attached:
			var font := ThemeDB.fallback_font
			if font != null:
				var font_size := 11
				var sz := font.get_string_size(prompt_text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
				draw_string(
					font,
					Vector2(-sz.x * 0.5, 38.0),
					prompt_text,
					HORIZONTAL_ALIGNMENT_LEFT,
					-1,
					font_size,
					Color(highlight_color.r, highlight_color.g, highlight_color.b, 0.92 * _highlight_blend)
				)
