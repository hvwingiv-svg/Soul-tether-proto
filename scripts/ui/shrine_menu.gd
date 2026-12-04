class_name ShrineMenu
extends CanvasLayer
## Touch-friendly dark-fantasy modal overlay for the Ember Shrine.
## Supports Resting (full HP/Stamina/Mana restore), spending Shared Soul Essence
## to level Muscle (VIT/END/STR) and Healer (MND/SPI/AGI) at escalating costs,
## and purchasing/equipping role-specific gear (Greatsword, Plate Mail, Spirit Censer, Aether Robe).

signal rest_requested()
signal closed()
signal souls_changed(new_amount: int)
signal stat_leveled(role_id: StringName, stat_name: StringName, new_value: int)
signal gear_equipped(role_id: StringName, item: GearItem)

const BASE_LEVEL_COST := 30
const LEVEL_COST_STEP := 15

var soul_essence: int = 150
var muscle_combat: CombatComponent = null
var healer_combat: CombatComponent = null

var catalog: Array[GearItem] = []
var owned_gear_ids: Dictionary = {}
var equipped_gear: Dictionary = {}

# UI Node references
var _backdrop: ColorRect = null
var _title_label: Label = null
var _souls_label: Label = null
var _status_label: Label = null

var _muscle_summary_label: Label = null
var _healer_summary_label: Label = null
var _stat_buttons: Dictionary = {} # key "muscle:vitality" -> Button
var _stat_value_labels: Dictionary = {} # key "muscle:vitality" -> Label
var _gear_buttons: Dictionary = {} # key item_id -> Button


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_init_catalog()
	_build_ui()
	refresh_ui()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var key_ev := event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.physical_keycode == KEY_ESCAPE:
			close_menu()
			get_viewport().set_input_as_handled()


func bind_characters(p_muscle_combat: CombatComponent, p_healer_combat: CombatComponent) -> void:
	muscle_combat = p_muscle_combat
	healer_combat = p_healer_combat
	refresh_ui()


func set_soul_essence(amount: int) -> void:
	soul_essence = maxi(0, amount)
	souls_changed.emit(soul_essence)
	refresh_ui()


func add_soul_essence(delta_amount: int) -> void:
	set_soul_essence(soul_essence + delta_amount)


func open_menu(shrine_title: String = "EMBER SHRINE") -> void:
	if _title_label != null:
		_title_label.text = shrine_title.to_upper()
	if _status_label != null:
		_status_label.text = "Warmth of the Ember Shrine steadies both tethered souls."
	visible = true
	refresh_ui()


func close_menu() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible


func get_level_cost(role_id: StringName) -> int:
	var comp := _get_combat_for_role(role_id)
	var upgrades := 0
	if comp != null and comp.stats != null:
		upgrades = comp.stats.get_total_role_upgrades()
	return BASE_LEVEL_COST + upgrades * LEVEL_COST_STEP


func refresh_ui() -> void:
	if _souls_label == null:
		return

	_souls_label.text = "SOUL ESSENCE: %d" % soul_essence

	# Update character stat summaries
	_update_role_summary(&"muscle", _muscle_summary_label)
	_update_role_summary(&"healer", _healer_summary_label)

	# Update stat upgrade buttons
	_refresh_stat_button(&"muscle", &"vitality", "VIT", "Max HP")
	_refresh_stat_button(&"muscle", &"endurance", "END", "Stamina & Def")
	_refresh_stat_button(&"muscle", &"strength", "STR", "Melee DMG")

	_refresh_stat_button(&"healer", &"mind", "MND", "Max Mana & Regen")
	_refresh_stat_button(&"healer", &"spirit", "SPI", "Heal & Ward")
	_refresh_stat_button(&"healer", &"agility", "AGI", "Cast Cooldown")

	# Update gear buttons
	for item in catalog:
		var btn := _gear_buttons.get(item.item_id) as Button
		if btn == null:
			continue
		var slot_key := "%s:%s" % [String(item.allowed_role), String(item.slot)]
		var current_equipped := equipped_gear.get(slot_key) as GearItem
		var is_equipped := current_equipped != null and current_equipped.item_id == item.item_id
		var is_owned := owned_gear_ids.has(item.item_id)

		if is_equipped:
			btn.text = "EQUIPPED"
			btn.disabled = true
		elif is_owned:
			btn.text = "EQUIP"
			btn.disabled = false
		else:
			btn.text = "BUY (%d)" % item.cost
			btn.disabled = soul_essence < item.cost


func _init_catalog() -> void:
	catalog.clear()
	catalog.append(GearItem.create(
		"iron_greatsword",
		"Greatsword",
		&"muscle",
		&"weapon",
		60,
		18.0,
		0.0,
		0.0,
		"+36% Melee DMG · Heavy Gothic Blade"
	))
	catalog.append(GearItem.create(
		"cathedral_plate",
		"Plate Mail",
		&"muscle",
		&"armor",
		65,
		0.0,
		18.0,
		0.0,
		"+18% DMG Reduction · Sanctified Iron"
	))
	catalog.append(GearItem.create(
		"spirit_censer",
		"Spirit Censer",
		&"healer",
		&"staff",
		60,
		0.0,
		0.0,
		20.0,
		"+40% Heal & Shield Output · 0 DMG"
	))
	catalog.append(GearItem.create(
		"aether_robe",
		"Aether Robe",
		&"healer",
		&"armor",
		65,
		0.0,
		12.0,
		6.0,
		"+12% DMG Reduction · +12% Heal"
	))


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.name = "ShrineBackdrop"
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.03, 0.04, 0.07, 0.78)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(940.0, 560.0)
	panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.08, 0.09, 0.14, 0.97), Color(0.95, 0.60, 0.24, 0.90), 2, 12))
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	panel.add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 12)
	margin.add_child(root_vbox)

	# --- Header Row ---
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root_vbox.add_child(header)

	_title_label = Label.new()
	_title_label.text = "EMBER SHRINE"
	_title_label.add_theme_font_size_override("font_size", 24)
	_title_label.add_theme_color_override("font_color", Color(1.0, 0.80, 0.44, 1.0))
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title_label)

	var soul_tex := ItemIconLibrary.get_icon(&"soul_essence")
	if soul_tex != null:
		var soul_icon := TextureRect.new()
		soul_icon.texture = soul_tex
		soul_icon.custom_minimum_size = Vector2(28.0, 28.0)
		soul_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		soul_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		header.add_child(soul_icon)

	_souls_label = Label.new()
	_souls_label.text = "SOUL ESSENCE: 150"
	_souls_label.add_theme_font_size_override("font_size", 18)
	_souls_label.add_theme_color_override("font_color", Color(0.54, 0.96, 1.0, 1.0))
	header.add_child(_souls_label)

	var rest_btn := _make_styled_button("REST (FULL RESTORE)", Color(0.20, 0.46, 0.34, 1.0), Color(0.45, 0.96, 0.68, 0.95))
	rest_btn.custom_minimum_size = Vector2(200.0, 44.0)
	rest_btn.pressed.connect(_on_rest_pressed)
	header.add_child(rest_btn)

	var close_btn := _make_styled_button("CLOSE", Color(0.36, 0.16, 0.18, 1.0), Color(0.95, 0.46, 0.44, 0.90))
	close_btn.custom_minimum_size = Vector2(104.0, 44.0)
	close_btn.pressed.connect(close_menu)
	header.add_child(close_btn)

	# --- Body: Two Asymmetric Role Columns ---
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(columns)

	columns.add_child(_build_role_column(
		&"muscle",
		"MUSCLE — HEAVY SENTINEL",
		Color(0.98, 0.64, 0.26, 1.0),
		[
			[&"vitality", "VIT", "Max HP"],
			[&"endurance", "END", "Stamina & Def"],
			[&"strength", "STR", "Melee DMG"],
		]
	))

	columns.add_child(_build_role_column(
		&"healer",
		"HEALER — SPIRIT-MENDER",
		Color(0.42, 0.92, 1.0, 1.0),
		[
			[&"mind", "MND", "Max Mana & Regen"],
			[&"spirit", "SPI", "Heal & Ward"],
			[&"agility", "AGI", "Cast Cooldown"],
		]
	))

	# --- Footer Feedback Line ---
	_status_label = Label.new()
	_status_label.text = "Spend Shared Soul Essence to empower your bond."
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 14)
	_status_label.add_theme_color_override("font_color", Color(0.84, 0.87, 0.94, 0.92))
	root_vbox.add_child(_status_label)


func _build_role_column(role_id: StringName, heading: String, accent: Color, stat_defs: Array) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.11, 0.13, 0.19, 0.94), Color(accent.r, accent.g, accent.b, 0.55), 1, 10))

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 12)
	card.add_child(pad)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	pad.add_child(vbox)

	var title := Label.new()
	title.text = heading
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", accent)
	vbox.add_child(title)

	var summary := Label.new()
	summary.text = "HP -- | Resource --"
	summary.add_theme_font_size_override("font_size", 13)
	summary.add_theme_color_override("font_color", Color(0.80, 0.84, 0.92, 0.90))
	vbox.add_child(summary)
	if role_id == &"muscle":
		_muscle_summary_label = summary
	else:
		_healer_summary_label = summary

	# Stat Level-Up Rows
	for def in stat_defs:
		var stat_name: StringName = def[0]
		var short_code: String = def[1]
		var desc: String = def[2]
		var key := "%s:%s" % [String(role_id), String(stat_name)]

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		vbox.add_child(row)

		var val_lbl := Label.new()
		val_lbl.text = "%s 5 (%s)" % [short_code, desc]
		val_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		val_lbl.add_theme_font_size_override("font_size", 14)
		val_lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98, 1.0))
		row.add_child(val_lbl)
		_stat_value_labels[key] = val_lbl

		var up_btn := _make_styled_button("+1 %s (30)" % short_code, Color(0.18, 0.21, 0.30, 1.0), accent)
		up_btn.custom_minimum_size = Vector2(150.0, 42.0)
		up_btn.pressed.connect(_on_level_stat_pressed.bind(role_id, stat_name))
		row.add_child(up_btn)
		_stat_buttons[key] = up_btn

	var sep := HSeparator.new()
	vbox.add_child(sep)

	var gear_header := Label.new()
	gear_header.text = "ROLE ARMORY"
	gear_header.add_theme_font_size_override("font_size", 13)
	gear_header.add_theme_color_override("font_color", Color(accent.r, accent.g, accent.b, 0.85))
	vbox.add_child(gear_header)

	# Gear Rows for this role
	for item in catalog:
		if item.allowed_role != role_id:
			continue
		var gear_row := HBoxContainer.new()
		gear_row.add_theme_constant_override("separation", 10)
		vbox.add_child(gear_row)

		var icon_tex := ItemIconLibrary.get_icon(StringName(item.item_id))
		if icon_tex != null:
			var icon_frame := PanelContainer.new()
			icon_frame.custom_minimum_size = Vector2(44.0, 44.0)
			icon_frame.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.08, 0.13, 0.95), Color(accent.r, accent.g, accent.b, 0.65), 1, 6))
			var icon_rect := TextureRect.new()
			icon_rect.texture = icon_tex
			icon_rect.custom_minimum_size = Vector2(38.0, 38.0)
			icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon_frame.add_child(icon_rect)
			gear_row.add_child(icon_frame)

		var info_box := VBoxContainer.new()
		info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gear_row.add_child(info_box)

		var name_lbl := Label.new()
		name_lbl.text = item.display_name
		name_lbl.add_theme_font_size_override("font_size", 14)
		name_lbl.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0, 1.0))
		info_box.add_child(name_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = item.description
		desc_lbl.add_theme_font_size_override("font_size", 11)
		desc_lbl.add_theme_color_override("font_color", Color(0.72, 0.76, 0.86, 0.90))
		info_box.add_child(desc_lbl)

		var buy_btn := _make_styled_button("BUY (%d)" % item.cost, Color(0.22, 0.20, 0.28, 1.0), accent)
		buy_btn.custom_minimum_size = Vector2(124.0, 42.0)
		buy_btn.pressed.connect(_on_gear_button_pressed.bind(item))
		gear_row.add_child(buy_btn)
		_gear_buttons[item.item_id] = buy_btn

	return card


func _on_rest_pressed() -> void:
	if muscle_combat != null:
		muscle_combat.reset_full()
	if healer_combat != null:
		healer_combat.reset_full()
	if _status_label != null:
		_status_label.text = "Rested at the Ember Shrine — HP, Stamina, and Mana fully restored!"
	rest_requested.emit()
	refresh_ui()


func _on_level_stat_pressed(role_id: StringName, stat_name: StringName) -> void:
	var comp := _get_combat_for_role(role_id)
	if comp == null or comp.stats == null:
		return
	var cost := get_level_cost(role_id)
	if soul_essence < cost:
		if _status_label != null:
			_status_label.text = "Not enough Soul Essence (%d required)." % cost
		return

	soul_essence -= cost
	comp.stats.level_stat(stat_name)
	comp.refresh_after_stat_change()
	# Grant the newly gained vital cap immediately for snappy RPG feedback
	if stat_name == &"vitality":
		comp.current_hp = minf(comp.stats.get_effective_max_hp(), comp.current_hp + 18.0)
		comp.hp_changed.emit(comp.current_hp, comp.stats.get_effective_max_hp())
	elif stat_name == &"endurance":
		comp.current_stamina = minf(comp.stats.get_effective_max_stamina(), comp.current_stamina + 12.0)
		comp.resource_changed.emit()
	elif stat_name == &"mind":
		comp.current_mana = minf(comp.stats.get_effective_max_mana(), comp.current_mana + 14.0)
		comp.resource_changed.emit()

	var new_val := comp.stats.get_stat_value(stat_name)
	if _status_label != null:
		_status_label.text = "%s raised %s to %d!" % [String(role_id).capitalize(), String(stat_name).to_upper(), new_val]

	souls_changed.emit(soul_essence)
	stat_leveled.emit(role_id, stat_name, new_val)
	refresh_ui()


func _on_gear_button_pressed(item: GearItem) -> void:
	var comp := _get_combat_for_role(item.allowed_role)
	if comp == null or comp.stats == null:
		return

	if not owned_gear_ids.has(item.item_id):
		if soul_essence < item.cost:
			if _status_label != null:
				_status_label.text = "Need %d Soul Essence to forge %s." % [item.cost, item.display_name]
			return
		soul_essence -= item.cost
		owned_gear_ids[item.item_id] = true
		souls_changed.emit(soul_essence)

	var slot_key := "%s:%s" % [String(item.allowed_role), String(item.slot)]
	equipped_gear[slot_key] = item
	_recalculate_role_gear_bonuses(item.allowed_role)

	if _status_label != null:
		_status_label.text = "Equipped %s on %s!" % [item.display_name, String(item.allowed_role).capitalize()]
	gear_equipped.emit(item.allowed_role, item)
	refresh_ui()


func _recalculate_role_gear_bonuses(role_id: StringName) -> void:
	var comp := _get_combat_for_role(role_id)
	if comp == null or comp.stats == null:
		return

	var dmg_total := 0.0
	var def_total := 0.0
	var heal_total := 0.0
	var prefix := String(role_id) + ":"
	for key in equipped_gear.keys():
		if String(key).begins_with(prefix):
			var item := equipped_gear[key] as GearItem
			if item != null:
				dmg_total += item.damage_bonus
				def_total += item.defense_bonus
				heal_total += item.heal_bonus

	comp.stats.weapon_damage_bonus = dmg_total if role_id == &"muscle" else 0.0
	comp.stats.armor_defense_bonus = def_total
	comp.stats.staff_heal_bonus = heal_total if role_id == &"healer" else 0.0
	comp.refresh_after_stat_change()


func _update_role_summary(role_id: StringName, lbl: Label) -> void:
	if lbl == null:
		return
	var comp := _get_combat_for_role(role_id)
	if comp == null or comp.stats == null:
		lbl.text = "Unbound"
		return
	var s := comp.stats
	if role_id == &"muscle":
		lbl.text = "HP %d/%d · STA %d · DMG x%.2f · DEF %d%%" % [
			int(roundf(comp.current_hp)),
			int(roundf(s.get_effective_max_hp())),
			int(roundf(s.get_effective_max_stamina())),
			s.get_damage_multiplier(),
			int(roundf(s.get_damage_reduction() * 100.0)),
		]
	else:
		lbl.text = "HP %d/%d · MANA %d · HEAL x%.2f · DEF %d%%" % [
			int(roundf(comp.current_hp)),
			int(roundf(s.get_effective_max_hp())),
			int(roundf(s.get_effective_max_mana())),
			s.get_heal_multiplier(),
			int(roundf(s.get_damage_reduction() * 100.0)),
		]


func _refresh_stat_button(role_id: StringName, stat_name: StringName, short_code: String, desc: String) -> void:
	var key := "%s:%s" % [String(role_id), String(stat_name)]
	var comp := _get_combat_for_role(role_id)
	var val_lbl := _stat_value_labels.get(key) as Label
	var btn := _stat_buttons.get(key) as Button
	var cost := get_level_cost(role_id)

	var current_val := 5
	if comp != null and comp.stats != null:
		current_val = comp.stats.get_stat_value(stat_name)

	if val_lbl != null:
		val_lbl.text = "%s %d  (%s)" % [short_code, current_val, desc]
	if btn != null:
		btn.text = "+1 %s (%d)" % [short_code, cost]
		btn.disabled = comp == null or soul_essence < cost


func _get_combat_for_role(role_id: StringName) -> CombatComponent:
	return muscle_combat if role_id == &"muscle" else healer_combat


func _make_panel_style(fill: Color, border: Color, border_w: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.border_width_left = border_w
	sb.border_width_right = border_w
	sb.border_width_top = border_w
	sb.border_width_bottom = border_w
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	return sb


func _make_styled_button(text: String, fill: Color, border: Color) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0, 1.0))
	btn.add_theme_color_override("font_disabled_color", Color(0.54, 0.56, 0.64, 0.85))
	btn.add_theme_stylebox_override("normal", _make_panel_style(fill, border, 1, 8))
	btn.add_theme_stylebox_override("hover", _make_panel_style(fill.lightened(0.14), border.lightened(0.15), 2, 8))
	btn.add_theme_stylebox_override("pressed", _make_panel_style(fill.darkened(0.15), border, 2, 8))
	btn.add_theme_stylebox_override("disabled", _make_panel_style(Color(0.12, 0.13, 0.17, 0.72), Color(0.30, 0.32, 0.40, 0.55), 1, 8))
	return btn
