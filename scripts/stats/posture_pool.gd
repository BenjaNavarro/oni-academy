extends RefCounted
## Reserva que se rompe al agotarse y vuelve a servir al recuperar una fracción.
## Cada personaje tiene dos: la postura (rota, queda expuesto) y el equilibrio
## (roto, se cae). Ver «Postura y equilibrio» en el README.

signal posture_broken
signal posture_recovered

var max_posture: float
var current: float
var recovery_left := 0.0
var is_broken := false
## Fracción del máximo necesaria para dejar de estar rota (histéresis).
var recover_ratio := 0.5
## Espera extra antes de recuperarse cuando se rompe.
var break_delay := 1.0


func _init(maximum: float) -> void:
	max_posture = maxf(maximum, 1.0)
	current = max_posture


func ratio() -> float:
	return current / max_posture


func set_max(maximum: float) -> void:
	max_posture = maxf(maximum, 1.0)
	current = minf(current, max_posture)


## Resta y reinicia la espera de recuperación. Devuelve true si se rompió. Una vez rota
## no pierde más: los golpes que siguen no alargan la espera.
func lose(amount: float, delay: float) -> bool:
	if amount <= 0.0 or is_broken:
		return false
	current = maxf(0.0, current - amount)
	recovery_left = maxf(recovery_left, delay)
	if current <= 0.0:
		is_broken = true
		recovery_left = maxf(recovery_left, break_delay)
		posture_broken.emit()
		return true
	return false


## Llena de inmediato.
func restore() -> void:
	current = max_posture
	recovery_left = 0.0
	if is_broken:
		is_broken = false
		posture_recovered.emit()


func tick(delta: float, rate: float) -> void:
	if recovery_left > 0.0:
		recovery_left = maxf(0.0, recovery_left - delta)
		return
	current = minf(current + maxf(rate, 0.0) * delta, max_posture)
	if is_broken and current >= recover_ratio * max_posture:
		is_broken = false
		posture_recovered.emit()
