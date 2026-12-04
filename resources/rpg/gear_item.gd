class_name GearItem
extends Resource
## Role-specific equippable gear resource purchased and equipped at Ember Shrines.

@export var item_id: String = ""
@export var display_name: String = ""
@export var allowed_role: StringName = &"muscle"
@export var slot: StringName = &"weapon"
@export var cost: int = 50
@export var damage_bonus: float = 0.0
@export var defense_bonus: float = 0.0
@export var heal_bonus: float = 0.0
@export var description: String = ""


static func create(
	p_item_id: String,
	p_display_name: String,
	p_allowed_role: StringName,
	p_slot: StringName,
	p_cost: int,
	p_damage_bonus: float = 0.0,
	p_defense_bonus: float = 0.0,
	p_heal_bonus: float = 0.0,
	p_description: String = ""
) -> GearItem:
	var item := GearItem.new()
	item.item_id = p_item_id
	item.display_name = p_display_name
	item.allowed_role = p_allowed_role
	item.slot = p_slot
	item.cost = p_cost
	item.damage_bonus = p_damage_bonus
	item.defense_bonus = p_defense_bonus
	item.heal_bonus = p_heal_bonus
	item.description = p_description
	return item
