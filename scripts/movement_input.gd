class_name MovementInput
extends Node
## Interfaz de entrada de movimiento: describe QUÉ quiere hacer el personaje,
## sin saber de dónde viene (teclado, bot, repetición grabada...).
## `player.gd` solo habla con esta clase; PlayerInput la implementa con el teclado.

## Se emite al comenzar a pulsar una acción (sin repeticiones del sistema operativo).
signal action_pressed(action: StringName)
## Se emite al soltar una acción.
signal action_released(action: StringName)

## true si la fuente es un dispositivo real (teclado y ratón). Activa la cámara con
## ratón y su captura en el personaje; un bot lo deja en false.
var uses_device_input: bool = false

## Notifica una transición desde el teclado, un bot o una repetición.
func emit_action(action: StringName, pressed: bool) -> void:
	if pressed:
		action_pressed.emit(action)
	else:
		action_released.emit(action)

## Vector de movimiento en el rango -1..1: x = izquierda/derecha, y = adelante(-)/atrás(+).
## Equivale a Input.get_vector("move_left", "move_right", "move_forward", "move_back").
func get_move_vector() -> Vector2:
	return Vector2.ZERO

## true mientras la acción esté mantenida (sprint, jump, crouch, prone...).
func is_held(_action: StringName) -> bool:
	return false

## Intensidad de la acción de 0.0 a 1.0.
func get_strength(_action: StringName) -> float:
	return 0.0

## true durante el frame de física en el que se soltó la acción.
func just_released(_action: StringName) -> bool:
	return false
