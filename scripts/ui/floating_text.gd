class_name FloatingText
extends Node2D
## Self-freeing rising and fading combat/status popup drawn procedurally via _draw().

var _text: String = ""
var _color: Color = Color.WHITE
var _font_size: int = 16
var _elapsed: float = 0.0
var _lifetime: float = 0.85
var _rise_speed: float = 48.0
var _drift_x: float = 0.0


static func spawn(parent: Node, world_pos: Vector2, text: String, color: Color, font_size: int = 16) -> void:
	if parent == null or text.is_empty():
		return
	var popup := FloatingText.new()
	popup._text = text
	popup._color = color
	popup._font_size = maxi(10, font_size)
	popup._drift_x = randf_range(-14.0, 14.0)
	popup.z_index = 140
	var jitter := Vector2(randf_range(-10.0, 10.0), randf_range(-6.0, 4.0))
	popup.position = world_pos + jitter
	parent.add_child(popup)
	if popup.is_inside_tree():
		popup.global_position = world_pos + jitter


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= _lifetime:
		queue_free()
		return

	var t := clampf(_elapsed / _lifetime, 0.0, 1.0)
	var ease_rise := lerpf(_rise_speed, _rise_speed * 0.18, t)
	position.y -= ease_rise * delta
	position.x += _drift_x * (1.0 - t) * delta

	var pop_scale := 1.0
	if _elapsed < 0.10:
		pop_scale = lerpf(1.28, 1.0, _elapsed / 0.10)
	scale = Vector2.ONE * pop_scale
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	if font == null or _text.is_empty():
		return

	var t := clampf(_elapsed / _lifetime, 0.0, 1.0)
	var alpha := 1.0 if t < 0.55 else clampf(1.0 - (t - 0.55) / 0.45, 0.0, 1.0)

	var text_size := font.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size)
	var origin := Vector2(-text_size.x * 0.5, 0.0)

	var shadow_col := Color(0.03, 0.04, 0.07, alpha * 0.90)
	var draw_col := Color(_color.r, _color.g, _color.b, _color.a * alpha)

	draw_string(font, origin + Vector2(1.5, 1.5), _text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, shadow_col)
	draw_string(font, origin + Vector2(-1.0, 0.0), _text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, shadow_col)
	draw_string(font, origin, _text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, draw_col)
