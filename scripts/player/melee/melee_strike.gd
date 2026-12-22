extends RefCounted
## Una pasada de golpe (puñetazo o patada): preparación, golpe y recuperación.
## No toca la física ni la escena: el controlador la avanza y la consulta.

enum Phase { IDLE, WINDUP, ACTIVE, RECOVER }
enum Event { NONE, STARTED_ACTIVE, FINISHED }

## Recuperación tras amagar un puñetazo.
const FEINT_RECOVER := 0.20

var phase: int = Phase.IDLE
var kind := 0
var cut := 0
## Miembro que golpea: -1 izquierdo, +1 derecho.
var side := 1
var tech := {}
var riposte := false
var blocked := false
var feint := false
## Avance de la preparación (0..1) desde el que se recoge el puño.
var feint_from := 0.0
## Punto del arco donde se detuvo la vara y normal en el espacio del atacante.
## Un valor negativo indica que el golpe sigue su recorrido normal.
var rebound_from := -1.0
var rebound_normal := Vector3.ZERO
## Objetivos ya alcanzados en este golpe, para no golpearlos dos veces.
var hit_targets: Array = []
var elapsed := 0.0
var _duration := 0.0
var _recover_bonus := 0.0


func is_busy() -> bool:
	return phase != Phase.IDLE


## Avance 0..1 dentro de la fase actual.
func progress() -> float:
	if phase == Phase.IDLE or _duration <= 0.0:
		return 0.0
	return clampf(elapsed / _duration, 0.0, 1.0)


## `windup_scale` acorta la preparación (por ejemplo, tras un desvío exitoso).
func begin(next_kind: int, next_cut: int, next_side: int, technique: Dictionary, windup_scale := 1.0) -> void:
	kind = next_kind
	cut = next_cut
	side = next_side
	tech = technique.duplicate()
	riposte = bool(tech.get("riposte", false))
	blocked = false
	tech["windup"] = float(tech["windup"]) * windup_scale
	feint = false
	feint_from = 0.0
	rebound_from = -1.0
	hit_targets.clear()
	_recover_bonus = 0.0
	phase = Phase.WINDUP
	elapsed = 0.0
	_duration = float(tech["windup"])


## Soltar ataque o pulsar guardia durante la preparación amaga el puñetazo.
## Solo los puñetazos se pueden amagar. Devuelve verdadero si lo convirtió.
func feint_punch() -> bool:
	if phase != Phase.WINDUP or kind != 0:
		return false
	feint = true
	feint_from = progress()
	phase = Phase.RECOVER
	elapsed = 0.0
	_duration = FEINT_RECOVER
	return true


## Alarga la recuperación (rebote al ser bloqueado).
func add_recovery(seconds: float) -> void:
	if phase == Phase.RECOVER:
		_duration += seconds
	else:
		_recover_bonus += seconds


## También puede ocurrir en la última muestra, ya en el primer paso de recuperación.
func rebound(at: float, normal: Vector3) -> void:
	rebound_from = at
	rebound_normal = normal
	phase = Phase.RECOVER
	elapsed = 0.0
	_duration = float(tech.recover) + _recover_bonus


## La vara sale rápido del contacto y se frena antes de volver a la guardia.
func recoil_weight() -> float:
	return 1.0 - pow(1.0 - minf(progress() / 0.33, 1.0), 2.0)


func rebound_sweep() -> float:
	# Dejar unos grados de retroceso incluso si la vara ya tocaba al salir.
	return maxf(-0.10, rebound_from - 0.19 * recoil_weight())


func interrupt() -> void:
	phase = Phase.IDLE
	feint = false
	rebound_from = -1.0
	elapsed = 0.0
	_duration = 0.0
	hit_targets.clear()


## Avanza el reloj. Devuelve el evento más importante ocurrido en este paso.
func tick(delta: float) -> int:
	if phase == Phase.IDLE:
		return Event.NONE
	var result := Event.NONE
	elapsed += delta
	while phase != Phase.IDLE and elapsed >= _duration:
		elapsed -= _duration
		match phase:
			Phase.WINDUP:
				phase = Phase.ACTIVE
				_duration = float(tech["active"])
				result = Event.STARTED_ACTIVE
			Phase.ACTIVE:
				phase = Phase.RECOVER
				_duration = float(tech["recover"]) + _recover_bonus
			Phase.RECOVER:
				phase = Phase.IDLE
				feint = false
				rebound_from = -1.0
				elapsed = 0.0
				_duration = 0.0
				hit_targets.clear()
				result = Event.FINISHED
	return result
