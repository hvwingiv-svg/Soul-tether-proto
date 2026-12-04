class_name PuzzlePlate
extends Area2D
## Asymmetric floor pressure plate / switch.
## - Set required_role = &"muscle" for a Heavy Iron Weight Plate (Healer is too light!).
## - Set required_role = &"" (or &"healer") inside tight crawlspaces only Healer can reach.
## - Set stays_latched = true for a one-time unlock switch, or false to require sustained weight.

signal state_changed(active: bool)

@export var required_role: StringName = &"muscle"
@export var stays_latched: bool = false
@export var plate_width: float = 76.0
@export var accent_color: Color = Color(0.98, 0.66, 0.24, 1.0)
@export var hint_when_too_light: String = "TOO LIGHT — NEEDS MUSCLE"
@export var target_gate_path: NodePath

var is_active: bool = false
var _bodies_on_plate: Array[CharacterController] = []
var _too_light_present: bool = false
var _press_depth: float = 0.0
var _target_gate: PuzzleGate = null


func _ready() -> void:
	collision_layer = 0
	collision_mask = 4 # Player layer
	monitoring = true
	monitorable = false

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

	if not target_gate_path.is_empty():
		_target_gate = get_node_or_null(target_gate_path) as PuzzleGate


func _process(delta: float) -> void:
	var target_depth := 6.0 if is_active else (1.5 if _too_light_present else 0.0)
	_press_depth = lerpf(_press_depth, target_depth, minf(1.0, delta * 14.0))
	queue_redraw()


func _on_body_entered(body: Node) -> void:
	var ch := body as CharacterController
	if ch == null:
		return
	if ch not in _bodies_on_plate:
		_bodies_on_plate.append(ch)
	_reevaluate()


func _on_body_exited(body: Node) -> void:
	var ch := body as CharacterController
	if ch == null:
		return
	_bodies_on_plate.erase(ch)
	_reevaluate()


func _reevaluate() -> void:
	var qualified := false
	_too_light_present = false

	for ch in _bodies_on_plate:
		if required_role.is_empty() or ch.role_id == required_role:
			qualified = true
		else:
			_too_light_present = true

	var next_active := is_active or qualified if stays_latched else qualified
	if next_active != is_active:
		is_active = next_active
		state_changed.emit(is_active)
		if _target_gate != null:
			_target_gate.set_open(is_active)
	queue_redraw()


func _draw() -> void:
	var half_w := plate_width * 0.5
	# Stone socket base flush with floor (y = 0)
	draw_rect(Rect2(Vector2(-half_w - 6.0, -5.0), Vector2(plate_width + 12.0, 8.0)), Color(0.18, 0.21, 0.28, 1.0))

	# Moving plate cap
	var plate_y := -11.0 + _press_depth
	var plate_col := accent_color if is_active else Color(0.42, 0.46, 0.56, 1.0)
	draw_rect(Rect2(Vector2(-half_w, plate_y), Vector2(plate_width, 9.0 - _press_depth * 0.45)), plate_col)
	draw_rect(Rect2(Vector2(-half_w, plate_y), Vector2(plate_width, 2.5)), accent_color.lightened(0.25))

	# Luminous status rune glow when activated
	if is_active:
		draw_rect(Rect2(Vector2(-half_w, plate_y - 3.0), Vector2(plate_width, 3.0)), Color(accent_color.r, accent_color.g, accent_color.b, 0.45))

	# Floating readability hint when Healer steps on Muscle's Heavy Plate
	var font := ThemeDB.fallback_font
	if font != null and _too_light_present and not is_active:
		var font_size := 12
		var sz := font.get_string_size(hint_when_too_light, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
		draw_string(
			font,
			Vector2(-sz.x * 0.5, -24.0),
			hint_when_too_light,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			font_size,
			Color(1.0, 0.72, 0.34, 0.96)
		)
