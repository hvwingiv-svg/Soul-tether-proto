extends Node2D
## Draws an atmospheric dark-fantasy prototype grid backdrop so movement speed,
## jump arcs, and distance attenuation are immediately readable during tuning.

@export var bounds: Rect2 = Rect2(-700.0, -700.0, 6800.0, 1500.0)
@export var major_grid: float = 128.0
@export var minor_grid: float = 32.0


func _draw() -> void:
	# Subtle vertical atmospheric gradient bands
	draw_rect(bounds, Color(0.065, 0.075, 0.115, 1.0))

	var minor_col := Color(0.16, 0.20, 0.30, 0.18)
	var major_col := Color(0.24, 0.31, 0.45, 0.30)

	# Minor grid lines
	var x := snappedf(bounds.position.x, minor_grid)
	while x <= bounds.end.x:
		var is_major := is_zero_approx(fmod(absf(x), major_grid))
		draw_line(Vector2(x, bounds.position.y), Vector2(x, bounds.end.y), major_col if is_major else minor_col, 1.0)
		x += minor_grid

	var y := snappedf(bounds.position.y, minor_grid)
	while y <= bounds.end.y:
		var is_major := is_zero_approx(fmod(absf(y), major_grid))
		draw_line(Vector2(bounds.position.x, y), Vector2(bounds.end.x, y), major_col if is_major else minor_col, 1.0)
		y += minor_grid

	# Subtle background gothic pillar silhouettes across the full seamless world
	var pillar_col := Color(0.10, 0.12, 0.19, 0.55)
	var px := snappedf(bounds.position.x, 384.0)
	while px <= bounds.end.x:
		draw_rect(Rect2(Vector2(px, -540.0), Vector2(44.0, 1060.0)), pillar_col)
		draw_rect(Rect2(Vector2(px - 10.0, -540.0), Vector2(64.0, 26.0)), Color(0.13, 0.16, 0.24, 0.6))
		px += 384.0
