extends RefCounted
## Recibe pulsaciones ya filtradas por MovementInput, sin repeticiones.
## El controlador decide si se permite encolar y si se puede ejecutar.

var _last_forward_tap := -1.0
var _first: StringName = &""
var _remaining := 0.0
var _queued: StringName = &""


func tick(delta: float) -> void:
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


func forget_tap() -> void:
	_first = &""
	_remaining = 0.0


func cancel() -> void:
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
