class_name PlayerInput
extends MovementInput
## Implementación de MovementInput con el teclado, usando las acciones del Input Map.

const ACTIONS: Array[StringName] = [
	&"move_forward", &"move_back", &"move_left", &"move_right",
	&"sprint", &"jump", &"crouch", &"prone", &"use", &"throw_object", &"attack",
	&"bow", &"block-aim", &"kick", &"reload-grab",
	&"unarmed", &"pistol", &"rifle", &"baton", &"staff", &"knife", &"katana", &"hammer",
	&"shotgun", &"smg", &"launcher", &"rail",
	&"carbine", &"lever", &"quarterstaff", &"crossbow", &"longbow",
	&"longsword", &"luma", &"cleaver", &"vibro",
	&"function", &"offhand_next", &"mainhand_next",
]

## Elige entre las acciones que comparten la tecla pulsada; la pone el personaje.
var pick_shared: Callable
## Las que existen en el Input Map: sin una de ellas, las demás siguen funcionando.
var _known: Array[StringName] = ACTIONS.filter(func(action: StringName) -> bool: return InputMap.has_action(action))

func _init() -> void:
	uses_device_input = true

func _input(event: InputEvent) -> void:
	var pressed: Array[StringName] = []
	for action in _known:
		if event.is_action_pressed(action):
			if not event.is_echo():
				pressed.append(action)
		elif event.is_action_released(action):
			emit_action(action, false)
	if pressed.size() > 1 and pick_shared.is_valid():
		pressed = pick_shared.call(pressed)
	for action in pressed:
		emit_action(action, true)

func get_move_vector() -> Vector2:
	return Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")

func is_held(action: StringName) -> bool:
	return Input.is_action_pressed(action)

func get_strength(action: StringName) -> float:
	return Input.get_action_strength(action)

func just_released(action: StringName) -> bool:
	return Input.is_action_just_released(action)
