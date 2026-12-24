extends RefCounted
## Recibe pulsaciones ya filtradas por MovementInput, sin repeticiones.
## El controlador decide si se permite encolar y si se puede ejecutar.

var _jump_elapsed := -1.0
var _jump_move := Vector2.ZERO
var _first: StringName = &""
var _remaining := 0.0
var _queued: StringName = &""
## Soltar la guardia durante la recuperación no alarga un paso ya pedido.
var queued_step := false
## Dirección local de una esquiva o un paso en diagonal. Cero si basta con la acción.
var queued_move := Vector2.ZERO


func tick(delta: float) -> void:
	if _jump_elapsed >= 0.0:
		_jump_elapsed += delta
	_remaining = maxf(0.0, _remaining - delta)


func register_tap(action: StringName, window: float, can_queue: bool, defensive := false) -> void:
	if action != _first or _remaining <= 0.0:
		_first = action
		_remaining = window
		return
	# El segundo toque consume el par, incluso si llegó demasiado pronto.
	forget_tap()
	if can_queue:
		_queued = action
		queued_step = defensive
		queued_move = Vector2.ZERO


## Un toque de salto con dirección usa la misma cola que el doble toque. Solo hacia
## delante es un salto, salvo que `forward` lo pida como esquiva (Shift + W).
## `forward_diagonal` a falso también reserva el salto para W+A y W+D.
## Recordamos la dirección inicial si se suelta justo antes de Espacio.
func begin_jump(move: Vector2) -> void:
	_jump_move = move
	_jump_elapsed = 0.0


func finish_jump(move: Vector2, tap_limit: float, can_queue: bool, defensive := false, forward_diagonal := true, forward := false) -> bool:
	var tap := _jump_elapsed >= 0.0 and _jump_elapsed <= tap_limit + 0.00001
	_jump_elapsed = -1.0
	if not tap or not can_queue:
		return false
	var direction := _jump_move if move.is_zero_approx() else move
	queued_move = Vector2.ZERO
	# Al soltar, una de las dos teclas puede levantarse un poco antes que Espacio.
	if _is_diagonal(_jump_move):
		direction = _jump_move
	if _is_diagonal(direction):
		if direction.y < 0.0 and not (forward_diagonal or defensive):
			return false
		_queued = &"move_left" if direction.x < 0.0 else &"move_right"
		queued_move = direction.sign().normalized()
	elif absf(direction.x) > 0.3 and absf(direction.y) < 0.3:
		_queued = &"move_left" if direction.x < 0.0 else &"move_right"
	elif direction.y > 0.3 and absf(direction.x) < 0.3:
		_queued = &"move_back"
	elif forward and direction.y < -0.3 and absf(direction.x) < 0.3:
		_queued = &"move_forward"
	else:
		return false
	queued_step = defensive
	forget_tap()
	return true


func _is_diagonal(move: Vector2) -> bool:
	return minf(absf(move.x), absf(move.y)) >= 0.3


func forget_tap() -> void:
	_first = &""
	_remaining = 0.0


func cancel() -> void:
	_jump_elapsed = -1.0
	forget_tap()
	clear_queue()


func clear_queue() -> void:
	_queued = &""
	queued_step = false
	queued_move = Vector2.ZERO


func has_queued() -> bool:
	return _queued != &""


func take_queued() -> StringName:
	var action := _queued
	clear_queue()
	return action
