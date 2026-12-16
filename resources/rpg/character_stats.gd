class_name CharacterStats
extends Resource
## RPG progression stats, core vitals, and equipped gear modifiers for Soul Tether.
## Muscle scales Vitality, Endurance, and Strength (100% offense/tank).
## Healer scales Mind, Spirit, and Agility (100% support, strictly 0 damage).

@export var role_id: StringName = &"muscle"

@export_group("Core Vitals & Resources")
@export_range(20.0, 500.0, 5.0) var max_hp: float = 120.0
@export_range(0.0, 400.0, 5.0) var max_stamina: float = 100.0
@export_range(0.0, 120.0, 1.0) var stamina_regen: float = 34.0
@export_range(0.1, 3.0, 0.05) var stamina_regen_delay: float = 0.65
@export_range(0.0, 400.0, 5.0) var max_mana: float = 100.0
@export_range(0.0, 80.0, 1.0) var mana_regen: float = 14.0

@export_group("RPG Attributes")
@export_range(1, 50, 1) var vitality: int = 5
@export_range(1, 50, 1) var endurance: int = 5
@export_range(1, 50, 1) var strength: int = 5
@export_range(1, 50, 1) var mind: int = 5
@export_range(1, 50, 1) var spirit: int = 5
@export_range(1, 50, 1) var agility: int = 5

@export_group("Equipped Gear Bonuses")
@export_range(0.0, 200.0, 1.0) var weapon_damage_bonus: float = 0.0
@export_range(0.0, 100.0, 1.0) var armor_defense_bonus: float = 0.0
@export_range(0.0, 200.0, 1.0) var staff_heal_bonus: float = 0.0


func get_effective_max_hp() -> float:
	return maxf(20.0, max_hp + float(vitality - 5) * 18.0)


func get_effective_max_stamina() -> float:
	return maxf(20.0, max_stamina + float(endurance - 5) * 12.0)


func get_effective_stamina_regen() -> float:
	return maxf(8.0, stamina_regen + float(endurance - 5) * 2.5)


func get_effective_max_mana() -> float:
	return maxf(20.0, max_mana + float(mind - 5) * 14.0)


func get_effective_mana_regen() -> float:
	return maxf(4.0, mana_regen + float(mind - 5) * 1.6)


func get_damage_multiplier() -> float:
	# Core Soul Tether rule: Healer deals strictly 0 damage under all circumstances.
	if role_id == &"healer":
		return 0.0
	return maxf(0.1, 1.0 + float(strength - 5) * 0.12 + weapon_damage_bonus * 0.02)


func get_heal_multiplier() -> float:
	return maxf(0.1, 1.0 + float(spirit - 5) * 0.12 + staff_heal_bonus * 0.02)


func get_damage_reduction() -> float:
	var end_bonus := float(maxi(0, endurance - 5)) * 0.015
	var armor_bonus := maxf(0.0, armor_defense_bonus) * 0.01
	return clampf(end_bonus + armor_bonus, 0.0, 0.70)


func get_cooldown_scale() -> float:
	return clampf(1.0 - float(maxi(0, agility - 5)) * 0.03, 0.60, 1.0)


func level_stat(stat_name: StringName) -> void:
	match String(stat_name).to_lower():
		"vitality", "vit":
			vitality += 1
		"endurance", "end":
			endurance += 1
		"strength", "str":
			strength += 1
		"mind", "mnd":
			mind += 1
		"spirit", "spi":
			spirit += 1
		"agility", "agi":
			agility += 1
		_:
			return
	emit_changed()


func get_stat_value(stat_name: StringName) -> int:
	match String(stat_name).to_lower():
		"vitality", "vit":
			return vitality
		"endurance", "end":
			return endurance
		"strength", "str":
			return strength
		"mind", "mnd":
			return mind
		"spirit", "spi":
			return spirit
		"agility", "agi":
			return agility
	return 0


func get_total_role_upgrades() -> int:
	if role_id == &"healer":
		return maxi(0, (mind - 5) + (spirit - 5) + (agility - 5))
	return maxi(0, (vitality - 5) + (endurance - 5) + (strength - 5))
