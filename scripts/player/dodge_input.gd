extends RefCounted
## Recibe pulsaciones ya filtradas por MovementInput, sin repeticiones.
## El controlador decide si se permite encolar y si se puede ejecutar.

var _jump_elapsed := -1.0
var _jump_move := Vector2.ZERO
var _last_forward_tap := -1.0
var _first: StringName = &""
var _remaining := 0.0
var _queued: StringName = &""


func tick(delta: float) -> void:
	if _jump_elapsed >= 0.0:
		_jump_elapsed += delta
	_remaining = maxf(0.0, _remaining - delta)


## W mantiene el reloj del dash frontal y no forma pares con A, D o S.
func register_forward_tap(now: float, window: float) -> bool:
	forget_tap()
	var matched := now - _last_forward_tap < window
	_last_forward_tap = now
	return matched


func register_tap(action: StringName, window: float, can_queue: bool) -> void:
	if action != _first or _remaining <= 0.0:
		_first = action
		_remaining = window
		return
	# El segundo toque consume el par, incluso si llegó demasiado pronto.
	forget_tap()
	if can_queue:
		_queued = action


## Un toque de salto en una sola dirección usa la misma cola que el doble toque.
## Recordamos la dirección inicial si se suelta justo antes de Espacio.
func begin_jump(move: Vector2) -> void:
	_jump_move = move
	_jump_elapsed = 0.0


func finish_jump(move: Vector2, tap_limit: float, can_queue: bool) -> bool:
	var tap := _jump_elapsed >= 0.0 and _jump_elapsed <= tap_limit + 0.00001
	_jump_elapsed = -1.0
	if not tap or not can_queue:
		return false
	var direction := _jump_move if move.is_zero_approx() else move
	if absf(direction.x) > 0.3 and absf(direction.y) < 0.3:
		_queued = &"move_left" if direction.x < 0.0 else &"move_right"
	elif direction.y > 0.3 and absf(direction.x) < 0.3:
		_queued = &"move_back"
	else:
		return false
	forget_tap()
	return true


func forget_tap() -> void:
	_first = &""
	_remaining = 0.0


func cancel() -> void:
	_jump_elapsed = -1.0
	forget_tap()
	clear_queue()


func clear_queue() -> void:
	_queued = &""


func has_queued() -> bool:
	return _queued != &""


func take_queued() -> StringName:
	var action := _queued
	_queued = &""
	return action
