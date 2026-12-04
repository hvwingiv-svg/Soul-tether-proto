class_name ItemIconLibrary
extends RefCounted
## Static icon registry and texture cache for all Soul Tether relics, weapons,
## armors, staves, robes, charms, consumables, skills, and currency SVGs.

const ICON_BASE_PATH := "res://assets/art/items/"

const ICON_PATHS: Dictionary = {
	# Metroidvania Traversal Relics (matches RelicPickup.relic_id & descriptive aliases)
	&"double_jump": ICON_BASE_PATH + "relic_double_jump.svg",
	&"relic_double_jump": ICON_BASE_PATH + "relic_double_jump.svg",
	&"aether_plume": ICON_BASE_PATH + "relic_double_jump.svg",

	&"wall_slide_jump": ICON_BASE_PATH + "relic_wall_jump.svg",
	&"wall_jump": ICON_BASE_PATH + "relic_wall_jump.svg",
	&"relic_wall_jump": ICON_BASE_PATH + "relic_wall_jump.svg",
	&"zephyr_claws": ICON_BASE_PATH + "relic_wall_jump.svg",

	&"wall_climb": ICON_BASE_PATH + "relic_climbing_gauntlets.svg",
	&"climbing_gauntlets": ICON_BASE_PATH + "relic_climbing_gauntlets.svg",
	&"iron_climbing_gauntlets": ICON_BASE_PATH + "relic_climbing_gauntlets.svg",
	&"relic_climbing_gauntlets": ICON_BASE_PATH + "relic_climbing_gauntlets.svg",

	&"web_swing": ICON_BASE_PATH + "relic_web_swing.svg",
	&"relic_web_swing": ICON_BASE_PATH + "relic_web_swing.svg",
	&"gossamer_spool": ICON_BASE_PATH + "relic_web_swing.svg",

	# Muscle Weapons (matches ShrineMenu catalog & planned upgrades)
	&"iron_greatsword": ICON_BASE_PATH + "weapon_iron_greatsword.svg",
	&"weapon_iron_greatsword": ICON_BASE_PATH + "weapon_iron_greatsword.svg",
	&"greatsword": ICON_BASE_PATH + "weapon_iron_greatsword.svg",

	&"sunforged_greatsword": ICON_BASE_PATH + "weapon_sunforged_greatsword.svg",
	&"weapon_sunforged_greatsword": ICON_BASE_PATH + "weapon_sunforged_greatsword.svg",

	&"warhammer": ICON_BASE_PATH + "weapon_warhammer.svg",
	&"crag_warhammer": ICON_BASE_PATH + "weapon_warhammer.svg",
	&"weapon_warhammer": ICON_BASE_PATH + "weapon_warhammer.svg",

	# Muscle Armor (matches ShrineMenu "cathedral_plate" & Sentinel/Obsidian upgrades)
	&"cathedral_plate": ICON_BASE_PATH + "armor_sentinel_plate.svg",
	&"sentinel_plate": ICON_BASE_PATH + "armor_sentinel_plate.svg",
	&"armor_sentinel_plate": ICON_BASE_PATH + "armor_sentinel_plate.svg",
	&"plate_mail": ICON_BASE_PATH + "armor_sentinel_plate.svg",

	&"obsidian_plate": ICON_BASE_PATH + "armor_obsidian_plate.svg",
	&"obsidian_plate_mail": ICON_BASE_PATH + "armor_obsidian_plate.svg",
	&"armor_obsidian_plate": ICON_BASE_PATH + "armor_obsidian_plate.svg",

	# Healer Staves (matches ShrineMenu "spirit_censer" & Aether Rod upgrade)
	&"spirit_censer": ICON_BASE_PATH + "staff_spirit_censer.svg",
	&"staff_spirit_censer": ICON_BASE_PATH + "staff_spirit_censer.svg",

	&"aether_rod": ICON_BASE_PATH + "staff_aether_rod.svg",
	&"aether_staff": ICON_BASE_PATH + "staff_aether_rod.svg",
	&"staff_aether_rod": ICON_BASE_PATH + "staff_aether_rod.svg",

	# Healer Robes & Charms (matches ShrineMenu "aether_robe")
	&"aether_robe": ICON_BASE_PATH + "robe_luminous_cloak.svg",
	&"luminous_cloak": ICON_BASE_PATH + "robe_luminous_cloak.svg",
	&"robe_luminous_cloak": ICON_BASE_PATH + "robe_luminous_cloak.svg",

	&"soul_pendant": ICON_BASE_PATH + "charm_soul_pendant.svg",
	&"twin_soul_pendant": ICON_BASE_PATH + "charm_soul_pendant.svg",
	&"charm_soul_pendant": ICON_BASE_PATH + "charm_soul_pendant.svg",

	# Consumables, Boss Skills, and Shared Currency
	&"mana_flask": ICON_BASE_PATH + "consumable_mana_flask.svg",
	&"consumable_mana_flask": ICON_BASE_PATH + "consumable_mana_flask.svg",

	&"resurrection": ICON_BASE_PATH + "skill_resurrection_tome.svg",
	&"resurrection_tome": ICON_BASE_PATH + "skill_resurrection_tome.svg",
	&"tome_of_undying_return": ICON_BASE_PATH + "skill_resurrection_tome.svg",
	&"skill_resurrection_tome": ICON_BASE_PATH + "skill_resurrection_tome.svg",

	&"soul_essence": ICON_BASE_PATH + "currency_soul_essence.svg",
	&"currency_soul_essence": ICON_BASE_PATH + "currency_soul_essence.svg",
	&"souls": ICON_BASE_PATH + "currency_soul_essence.svg",
}

const CANONICAL_IDS: Array[StringName] = [
	&"double_jump",
	&"wall_slide_jump",
	&"wall_climb",
	&"web_swing",
	&"iron_greatsword",
	&"sunforged_greatsword",
	&"warhammer",
	&"cathedral_plate",
	&"obsidian_plate",
	&"spirit_censer",
	&"aether_rod",
	&"aether_robe",
	&"soul_pendant",
	&"mana_flask",
	&"resurrection",
	&"soul_essence",
]

static var _cache: Dictionary = {}


static func get_icon(icon_id: StringName) -> Texture2D:
	var path: String = get_icon_path(icon_id)
	if path.is_empty():
		return null

	if _cache.has(path):
		return _cache[path] as Texture2D

	if not ResourceLoader.exists(path):
		return null

	var tex := load(path) as Texture2D
	if tex != null:
		_cache[path] = tex
	return tex


static func get_icon_path(icon_id: StringName) -> String:
	if ICON_PATHS.has(icon_id):
		return String(ICON_PATHS[icon_id])
	var normalized := StringName(String(icon_id).strip_edges().to_lower())
	if ICON_PATHS.has(normalized):
		return String(ICON_PATHS[normalized])
	return ""


static func has_icon(icon_id: StringName) -> bool:
	return not get_icon_path(icon_id).is_empty()


static func get_all_canonical_ids() -> Array[StringName]:
	return CANONICAL_IDS.duplicate()


static func preload_all() -> void:
	for icon_id: StringName in CANONICAL_IDS:
		get_icon(icon_id)


static func clear_cache() -> void:
	_cache.clear()
