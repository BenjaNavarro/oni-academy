class_name PlayerInput
extends MovementInput
## Implementación de MovementInput con el teclado, usando las acciones del Input Map.

const ACTIONS: Array[StringName] = [
	&"move_forward", &"move_back", &"move_left", &"move_right",
	&"sprint", &"jump", &"crouch", &"prone", &"use", &"throw_object", &"attack",
	&"bow", &"block-aim", &"kick", &"reload-grab",
	&"unarmed", &"pistol", &"rifle", &"baton", &"staff",
	&"shotgun", &"smg", &"launcher", &"rail",
	&"function", &"offhand_next", &"mainhand_next",
]

func _init() -> void:
	uses_device_input = true

func _input(event: InputEvent) -> void:
	for action in ACTIONS:
		if event.is_action_pressed(action):
			if not event.is_echo():
				emit_action(action, true)
		elif event.is_action_released(action):
			emit_action(action, false)

func get_move_vector() -> Vector2:
	return Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")

func is_held(action: StringName) -> bool:
	return Input.is_action_pressed(action)

func get_strength(action: StringName) -> float:
	return Input.get_action_strength(action)

func just_released(action: StringName) -> bool:
	return Input.is_action_just_released(action)
