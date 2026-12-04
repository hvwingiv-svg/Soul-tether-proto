class_name TraversalAbilities
extends Resource
## Item-gated Metroidvania traversal unlocks.
## All flags start false in Milestone 1 so base movement & traversal are tuned in isolation.
## Equipping items later simply flips these flags on a character's TraversalAbilities resource.

@export var has_double_jump: bool = false
@export var has_wall_slide_jump: bool = false
@export var has_wall_climb: bool = false     ## e.g., Climbing Gauntlets
@export var has_web_swing: bool = false      ## Future grappling / web-swinging item
