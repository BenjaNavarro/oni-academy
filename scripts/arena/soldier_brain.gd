extends "res://scripts/arena/team_brain.gd"
## NPC de tropa: pelea con lo que lleva y hace lo que manda su capitán. No aprende de sus
## rivales, no usa poderes, no mejora y no sale a buscar nada; solo se cura o coge balas para
## su arma si le pillan al lado.

## Hasta dónde se desvía a por algo (m).
const REACH := 6.0


func setup(owner_body: CharacterBody3D, owner_input: BotKeys, owner_arena: Node, bot_kind: int, bot_level: int) -> void:
	super(owner_body, owner_input, owner_arena, bot_kind, bot_level)
	level = level.duplicate()
	level.learn = 0.0
	level.power = 0.0


func _best_pickup(within: float) -> Pickup:
	return super(minf(within, REACH))


func _is_worth_the_trip(pickup: Pickup) -> bool:
	return pickup.data.kind in [FloorItems.Kind.HEALTH, FloorItems.Kind.AMMO]
