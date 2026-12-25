extends MovementInput
## Entrada de un bot: el cerebro decide y aquí se convierte en las mismas
## pulsaciones que haría un jugador con el teclado y el ratón.

var move := Vector2.ZERO
var _held := {}
## Acción -> paso de física en que se soltó.
var _released := {}


func get_move_vector() -> Vector2:
	return move


func is_held(action: StringName) -> bool:
	return _held.has(action)


func get_strength(action: StringName) -> float:
	return 1.0 if _held.has(action) else 0.0


func just_released(action: StringName) -> bool:
	return _released.get(action, -1) == Engine.get_physics_frames()


func set_held(action: StringName, down: bool) -> void:
	if down == _held.has(action):
		return
	if down:
		_held[action] = true
	else:
		_held.erase(action)
		_released[action] = Engine.get_physics_frames()
	emit_action(action, down)


func tap(action: StringName) -> void:
	set_held(action, true)
	set_held(action, false)


func release_all() -> void:
	move = Vector2.ZERO
	for action in _held.keys():
		set_held(action, false)
