extends RefCounted
## Una pasada de golpe: preparación, golpe y recuperación.
## No toca la física ni la escena: el controlador la avanza y la consulta.

const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")

enum Phase { IDLE, WINDUP, ACTIVE, RECOVER }
enum Event { NONE, STARTED_ACTIVE, FINISHED }

## El gesto insinúa el comienzo del arco y se frena antes de la zona de daño.
const FEINT_SWEEP := 0.16
const FEINT_ARM := 0.40
const FEINT_LINK := 0.55
const FEINT_PEAK := 0.60
## Fracción del recorrido de la estocada en que el brazo alcanza su extensión.
const THRUST_REACH := 0.82
## Al retomar el arco, el tiempo de aceleración depende del ritmo del golpe.
const RESUME_ACTIVE_FRACTION := 0.36
## Parte de la vuelta que ya se da al final de la preparación, cargando el giro.
const SPIN_WIND := 0.16

var phase: int = Phase.IDLE
var sequence := 0
var kind := 0
var cut := 0
## Miembro que golpea: -1 izquierdo, +1 derecho.
var side := 1
var tech := {}
var riposte := false
var blocked := false
## Ya devolvió estamina por acertar.
var refunded := false
var feint := false
## Avance de la preparación al soltar el ataque.
var feint_from := 0.0
## Parte del arco que ya se recorrió al retomar el mismo golpe.
var entry_sweep := 0.0
## Punto del arco donde se detuvo el arma y normal en el espacio del atacante.
## Un valor negativo indica que el golpe sigue su recorrido normal.
var rebound_from := -1.0
var rebound_normal := Vector3.ZERO
## Punto del arco en que la hoja se clavó en el suelo, o negativo si no se clavó.
var planted_at := -1.0
## El arma espera en alto: la preparación no termina hasta que se suelta.
var hanging := false
## Fuerza del retroceso al rebotar: 1 en una pared o un bloqueo.
var rebound_force := 1.0
## Objetivos ya alcanzados en este golpe, para no golpearlos dos veces.
var hit_targets: Array = []
## Ya alcanzó a un rival: un ataque no hiere a nadie más.
var landed := false
var elapsed := 0.0
var _duration := 0.0
var _recover_bonus := 0.0


func is_busy() -> bool:
	return phase != Phase.IDLE


func is_rod_thrust() -> bool:
	return is_busy() and cut == Catalog.Cut.THRUST and kind in [Catalog.Kind.BATON, Catalog.Kind.STAFF]


## Avance 0..1 dentro de la fase actual.
func progress() -> float:
	if phase == Phase.IDLE or _duration <= 0.0:
		return 0.0
	return clampf(elapsed / _duration, 0.0, 1.0)


## `windup_scale` acorta la preparación (por ejemplo, tras un desvío exitoso).
func begin(next_kind: int, next_cut: int, next_side: int, technique: Dictionary, windup_scale := 1.0) -> void:
	var retained := 0.0
	if feint and kind == next_kind and cut == next_cut and side == next_side and tech.crouched == technique.crouched and tech.aerial == technique.aerial:
		retained = 1.0 - feint_return()
	entry_sweep = FEINT_SWEEP * retained
	sequence += 1
	kind = next_kind
	cut = next_cut
	side = next_side
	tech = technique.duplicate()
	riposte = bool(tech.get("riposte", false))
	blocked = false
	refunded = false
	var windup := float(tech["windup"]) * windup_scale
	var resume_time := minf(windup, float(tech.active) * RESUME_ACTIVE_FRACTION)
	tech["windup"] = lerpf(windup, resume_time, retained)
	feint = false
	feint_from = 0.0
	rebound_from = -1.0
	planted_at = -1.0
	hanging = false
	hit_targets.clear()
	landed = false
	_recover_bonus = 0.0
	phase = Phase.WINDUP
	elapsed = 0.0
	_duration = float(tech["windup"])


## Se pasa directamente a recuperación. El gesto parcial nunca activa impactos.
func try_feint() -> bool:
	# A media voltereta ya no hay amague posible.
	if phase != Phase.WINDUP or kind == Catalog.Kind.KICK or tech.flip:
		return false
	feint = true
	feint_from = progress()
	phase = Phase.RECOVER
	_duration = clampf(0.46 * float(tech.active) + 0.62 * float(tech.recover), 0.16, 0.36)
	# Descontar lo que ya se preparó antes de soltar, sin repetir ese gesto.
	elapsed = _duration * FEINT_ARM * feint_from
	return true


## Incluso un toque entre dos pasos de física alcanza a armar el golpe.
func windup_progress() -> float:
	if not feint:
		return progress()
	return minf(progress() / FEINT_ARM, 1.0)


## Avance del gesto al armar el golpe. La mano llega con velocidad y sale disparada,
## en vez de pararse justo antes.
func arming() -> float:
	var t := windup_progress()
	return t * t if tech.get("fluid", false) else smoothstep(0.0, 1.0, t)


func preparation_sweep() -> float:
	if not feint:
		return entry_sweep
	return lerpf(entry_sweep, FEINT_SWEEP, smoothstep(FEINT_ARM, FEINT_PEAK, progress()))


## La mano ya está armada al retomar el mismo golpe.
func preparation_pull() -> float:
	var armed := arming() if kind == Catalog.Kind.PUNCH else smoothstep(0.0, 1.0, windup_progress())
	return sin(PI * armed) * (1.0 - entry_sweep / FEINT_SWEEP)


func feint_return() -> float:
	return smoothstep(FEINT_PEAK, 1.0, progress()) if feint else 0.0


## La pose y el barrido físico comparten la misma aceleración y punto de salida.
func active_sweep() -> float:
	var p := progress()
	var lateral := Catalog.travel_sign(cut) != 0
	if kind == Catalog.Kind.KICK:
		return smoothstep(0.0, 0.88, p) if lateral else 1.0 - pow(1.0 - p, 1.55)
	var t := smoothstep(0.0, 0.90, p) if lateral else 1.0 - pow(1.0 - p, 1.45)
	return lerpf(entry_sweep, 1.0, t)


## Ángulo (rad) que lleva girado el cuerpo en un golpe con vuelta; positivo hacia su
## izquierda. Con `sample`, el de ese punto del arco; sin él, el de este momento. Termina
## en una vuelta entera, que es volver a mirar al frente.
func spin_angle(sample := -1.0) -> float:
	if not is_busy() or not tech.get("spin", false):
		return 0.0
	var turned := 1.0
	if sample >= 0.0:
		turned = lerpf(SPIN_WIND, 1.0, sample)
	elif feint:
		turned = SPIN_WIND * smoothstep(0.5, 1.0, feint_from) * (1.0 - feint_return())
	elif phase == Phase.WINDUP:
		turned = SPIN_WIND * smoothstep(0.5, 1.0, progress())
	elif phase == Phase.ACTIVE:
		turned = lerpf(SPIN_WIND, 1.0, active_sweep())
	elif rebound_from >= 0.0:
		# Al chocar, seguir girando o deshacer el giro, lo que quede más cerca.
		var at := lerpf(SPIN_WIND, 1.0, rebound_sweep())
		turned = lerpf(at, roundf(at), smoothstep(0.3, 1.0, progress()))
	return -float(Catalog.travel_sign(cut)) * TAU * turned


## Lo que hay que aplicarle a un punto del mundo calculado mirando al frente.
func spin_around(body: Node3D, sample := -1.0) -> Transform3D:
	var angle := spin_angle(sample)
	if angle == 0.0:
		return Transform3D.IDENTITY
	var basis := Basis(body.global_basis.y.normalized(), angle)
	return Transform3D(basis, body.global_position - basis * body.global_position)


## Segundos que faltan para llegar a esa fracción de la fase actual.
func time_until(fraction: float) -> float:
	return maxf(0.0, fraction * _duration - elapsed)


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
	rebound_force = 1.0
	phase = Phase.RECOVER
	elapsed = 0.0
	_duration = float(tech.recover) + _recover_bonus


## La hoja se queda clavada donde tocó el suelo mientras dura la recuperación.
func plant(at: float) -> void:
	planted_at = at
	phase = Phase.RECOVER
	elapsed = 0.0
	_duration = float(tech.recover) + _recover_bonus


## Tocó el suelo antes de acabar el arco: el golpe termina ahí.
func settle() -> void:
	phase = Phase.RECOVER
	elapsed = 0.0
	_duration = float(tech.recover) + _recover_bonus


## Lo que tarda la hoja en soltarse y volver a la guardia (1 → 0).
func planted_weight() -> float:
	return 1.0 - smoothstep(0.62, 1.0, progress())


## Lo que le queda a este golpe, contando la recuperación.
func remaining() -> float:
	var left := maxf(0.0, _duration - elapsed)
	return left + float(tech.recover) + _recover_bonus if phase == Phase.ACTIVE else left


## Convierte este golpe en la imagen de otro que rebota en un defensor durante `seconds`.
func echo(source: RefCounted, at: float, normal: Vector3, seconds: float, force: float) -> void:
	sequence = source.sequence
	kind = source.kind
	cut = source.cut
	side = source.side
	tech = source.tech
	entry_sweep = source.entry_sweep
	feint = false
	rebound(at, normal)
	rebound_force = force
	_duration = seconds


## El arma sale rápido del contacto y se frena antes de volver a la guardia.
func recoil_weight() -> float:
	return 1.0 - pow(1.0 - minf(progress() / 0.33, 1.0), 2.0)


func rebound_sweep() -> float:
	# Dejar unos grados de retroceso incluso si el arma ya tocaba al salir.
	return maxf(-0.10, rebound_from - 0.19 * rebound_force * recoil_weight())


func interrupt() -> void:
	phase = Phase.IDLE
	feint = false
	rebound_from = -1.0
	planted_at = -1.0
	hanging = false
	elapsed = 0.0
	_duration = 0.0
	hit_targets.clear()


## Avanza el reloj. Devuelve el evento más importante ocurrido en este paso.
func tick(delta: float) -> int:
	if phase == Phase.IDLE:
		return Event.NONE
	var result := Event.NONE
	elapsed += delta
	if hanging and phase == Phase.WINDUP:
		elapsed = minf(elapsed, _duration - 0.0001)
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
				if tech.get("plunge", false):
					planted_at = 1.0
			Phase.RECOVER:
				phase = Phase.IDLE
				feint = false
				rebound_from = -1.0
				planted_at = -1.0
				elapsed = 0.0
				_duration = 0.0
				hit_targets.clear()
				result = Event.FINISHED
	return result
