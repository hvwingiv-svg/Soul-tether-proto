class_name HealProjectile
extends Node2D
## Luminous homing/aimed healing orb fired by Healer.
## Strictly 0 damage to enemies under all circumstances; heals only its intended ally target.

var target_body: Node2D = null
var direction: Vector2 = Vector2.RIGHT
var speed: float = 540.0
var heal_amount: float = 34.0
var source_role: StringName = &"healer"
var arrive_distance: float = 34.0
var max_lifetime: float = 2.6

var _elapsed: float = 0.0
var _trail_points: Array[Vector2] = []


func setup(start_pos: Vector2, target: Node2D, aim_dir: Vector2, amount: float) -> void:
	global_position = start_pos
	target_body = target
	direction = aim_dir.normalized() if aim_dir.length() > 0.01 else Vector2.RIGHT
	heal_amount = maxf(1.0, amount)
	z_index = 95
	_trail_points.clear()
	_trail_points.append(start_pos)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= max_lifetime:
		queue_free()
		return

	if is_instance_valid(target_body):
		var target_pos := _get_target_anchor(target_body)
		var to_target := target_pos - global_position
		var dist := to_target.length()
		if dist < arrive_distance:
			_deliver_heal(target_body)
			queue_free()
			return
		if dist > 0.01:
			var desired_dir := to_target / dist
			direction = direction.lerp(desired_dir, minf(1.0, delta * 12.0)).normalized()

	global_position += direction * speed * delta

	# Re-check arrival after step so fast projectiles never overshoot
	if is_instance_valid(target_body):
		if global_position.distance_to(_get_target_anchor(target_body)) < arrive_distance:
			_deliver_heal(target_body)
			queue_free()
			return

	_trail_points.append(global_position)
	if _trail_points.size() > 11:
		_trail_points.pop_front()

	queue_redraw()


func _deliver_heal(body: Node2D) -> void:
	var comp := _find_combat_component(body)
	if comp != null:
		comp.receive_heal(heal_amount, source_role)


func _get_target_anchor(body: Node2D) -> Vector2:
	if body.has_method("get_tether_anchor_global_position"):
		var anchor_val: Variant = body.call("get_tether_anchor_global_position")
		if anchor_val is Vector2:
			return anchor_val
	return body.global_position + Vector2(0.0, -30.0)


func _find_combat_component(body: Node) -> CombatComponent:
	if body == null:
		return null
	var direct := body.get_node_or_null("CombatComponent") as CombatComponent
	if direct != null:
		return direct
	for child in body.get_children():
		if child is CombatComponent:
			return child as CombatComponent
	return null


func _draw() -> void:
	# Luminous cyan-green ribbon trail
	if _trail_points.size() >= 2:
		for i in range(1, _trail_points.size()):
			var ratio := float(i) / float(_trail_points.size() - 1)
			var p0 := to_local(_trail_points[i - 1])
			var p1 := to_local(_trail_points[i])
			var col := Color(0.28, 0.96, 0.78, ratio * 0.65)
			draw_line(p0, p1, col, 2.0 + ratio * 6.0, true)

	var pulse := 1.0 + sin(_elapsed * 18.0) * 0.14
	# Soft outer aura
	draw_circle(Vector2.ZERO, 16.0 * pulse, Color(0.26, 0.95, 0.74, 0.24))
	# Mid spirit orb
	draw_circle(Vector2.ZERO, 9.5 * pulse, Color(0.38, 1.0, 0.80, 0.82))
	# Bright core
	draw_circle(Vector2.ZERO, 4.8, Color(0.92, 1.0, 0.98, 0.98))

	# Orbiting spirit motes
	for idx in range(3):
		var angle := _elapsed * 8.5 + float(idx) * TAU / 3.0
		var mote_pos := Vector2(cos(angle), sin(angle)) * (11.5 * pulse)
		draw_circle(mote_pos, 2.2, Color(0.72, 1.0, 0.90, 0.90))
