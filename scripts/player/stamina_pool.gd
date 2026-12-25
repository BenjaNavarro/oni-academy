extends RefCounted
## Saldo que se gasta y se recupera tras una espera: estamina y concentración.
## Una instancia por personaje y recurso. Los ajustes exportados permanecen en player.gd.

var current: float
var recovery_left := 0.0


func _init(initial: float) -> void:
	current = initial


## Solo una acción aceptada con costo positivo reinicia la espera.
func try_spend(cost: float, delay: float) -> bool:
	var amount := maxf(0.0, cost)
	if current < amount:
		return false
	if amount > 0.0:
		current -= amount
		recovery_left = delay
	return true


## El llamador calcula la tasa según el movimiento y pasa el máximo del perfil.
func tick(delta: float, rate: float, maximum: float) -> void:
	if recovery_left > 0.0:
		recovery_left = maxf(0.0, recovery_left - delta)
		return
	current = minf(current + rate * delta, maximum)
