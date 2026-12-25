extends Node
## Rival de la carrera de tackles. Espera en su tramo, sale al paso, avisa un instante y
## se lanza. Pulsa las mismas acciones que el jugador (BotInput): el tackle es una
## zambullida de verdad, así que falla, choca y tarda en levantarse como la tuya.

const Catalog = preload("res://scripts/tackle_run/wave_catalog.gd")
const Technique = preload("res://scripts/tackle_run/technique.gd")
const BotKeys = preload("res://scripts/bots/bot_input.gd")

enum State { WAIT, CHASE, WINDUP, FLYING, RECOVER, BEATEN }

## El tackle terminó sin tocar al corredor. `technique` va vacía si ni pasó cerca.
signal dodged(technique: StringName)
## Se llevó por delante a otro rival.
signal clashed(other: CharacterBody3D)

const TURN_SPEED := 7.0
## Mientras avisa casi no corrige: ese es el momento de cambiar de rumbo. Giro (rad/s)
## en la primera oleada y en las más duras.
const WINDUP_TURN := [0.2, 1.4]
## Pasar a menos de esto (m, entre centros) de quien se lanza cuenta como esquivarlo.
## Una esquiva lateral aparta 3,6 m.
const DODGE_RANGE := 3.8
## Tumbado tras fallar, antes de empezar a levantarse (s).
const REST_TIME := 0.7
const RETRY_TIME := 1.4
## Persiguiendo por detrás solo se lanza desde aquí (m): más lejos no alcanza.
const COMMIT_BEHIND := 2.4
## Con el corredor esta distancia por delante ya no hay nada que hacer (m).
const GIVE_UP := 9.0
const WALL_MARGIN := 0.9

var body: CharacterBody3D
var input: BotKeys
var arena: Node3D
var runner: CharacterBody3D
var kind: Dictionary
var state := State.WAIT
var _sharpness := 0.0
var _zone := Vector2.ZERO
var _timer := 0.0
## Si te deslizas antes de tiempo, espera a que termines. Ninguno en las primeras
## oleadas y casi todos en las más duras.
var _patient := false
var _technique: StringName = &""
## Lo más cerca que ha tenido al corredor desde que avisó (m).
var _nearest := INF
var _touched := false


func setup(owner_body: CharacterBody3D, owner_input: BotKeys, owner_arena: Node3D, target: CharacterBody3D) -> void:
	body = owner_body
	input = owner_input
	arena = owner_arena
	runner = target
	# Decidir antes de que el cuerpo lea la entrada en el mismo paso de física.
	process_physics_priority = -1
	body.tackle_connected.connect(_on_tackle_connected)


## Prepara al rival para la oleada; el cuerpo ya está en su sitio.
func reset(tackler: Dictionary, sharpness: float) -> void:
	kind = Catalog.KINDS[tackler.kind]
	_zone = tackler.zone
	_sharpness = sharpness
	body.speed_run = kind.speed
	body.dive_speed = kind.dive
	input.release_all()
	_timer = 0.0
	_clear_attempt()
	state = State.WAIT


## Está avisando o ya va por el aire.
func is_committed() -> bool:
	return state == State.WINDUP or state == State.FLYING


func _physics_process(delta: float) -> void:
	input.move = Vector2.ZERO
	if not arena.is_running():
		input.release_all()
		# Lo que quede en el aire ya no puntúa.
		_clear_attempt()
		if is_committed():
			state = State.RECOVER
		return
	if not body.vitality.is_conscious() or body.is_knocked_down or body.is_getting_up \
			or body.is_stumbling or body.is_exposed:
		input.release_all()
		if is_committed():
			_finish_attempt()
		state = State.RECOVER
		_timer = 0.0
		return
	_timer -= delta
	match state:
		State.WAIT:
			_face(_gap(), delta)
			if _gap().length() < float(kind.notice):
				state = State.CHASE
		State.CHASE: _chase(delta)
		State.WINDUP: _wind_up(delta)
		State.FLYING: _fly()
		State.RECOVER: _recover()
		State.BEATEN:
			input.set_held(&"sprint", false)
			_face(_gap(), delta)


# =============================================================================
# PERSECUCIÓN Y TACKLE
# =============================================================================

func _chase(delta: float) -> void:
	var gap := _gap()
	# La pista va hacia -Z: el corredor ya pasó si queda más allá de su z.
	var passed := gap.z < -1.0
	if passed and (not kind.chases or gap.length() > GIVE_UP or runner.global_position.z < _zone.x - 1.0):
		state = State.BEATEN
		return
	var aim := _intercept(float(kind.windup) * 0.5)
	_face(aim, delta)
	var target := _inside_zone(body.global_position + aim)
	if not kind.chases:
		# El guardián cierra el paso: se mueve de lado y deja que vengas.
		target.z = lerpf(body.global_position.z, target.z, 0.25)
	var way := _flat(target - body.global_position)
	input.set_held(&"sprint", true)
	if way.length() > 0.35:
		_steer(way.normalized())
	if gap.length() < _commit_distance() and _forward().dot(aim.normalized()) > 0.9 \
			and body.is_on_floor() and body.dive_cooldown <= 0.0 and not runner.is_knocked_down \
			and _clear_way() and arena.may_commit(self):
		state = State.WINDUP
		_timer = float(kind.windup) * lerpf(1.2, 0.75, _sharpness)
		_patient = randf() < remap(_sharpness, 0.45, 1.0, 0.0, 0.9)


func _wind_up(delta: float) -> void:
	_watch_runner()
	var aim := _intercept(maxf(_timer, 0.0))
	_face(aim, delta, lerpf(WINDUP_TURN[0], WINDUP_TURN[1], _sharpness))
	# Acorta el paso para plantarse; el toro no frena. La zambullida sale hacia donde
	# lleva el cuerpo, así que hay que enderezar la carrera antes.
	input.set_held(&"sprint", kind.charges)
	var drift := _flat(body.velocity)
	_steer((_forward() * float(kind.speed) * 1.5 - drift.slide(_forward()) * 3.0).normalized())
	if _timer > 0.0 or (_patient and runner.is_sliding):
		return
	input.set_held(&"sprint", false)
	# Espacio + Z y clic, como lo haría un jugador.
	input.set_held(&"jump", true)
	input.set_held(&"prone", true)
	input.set_held(&"prone", false)
	input.set_held(&"jump", false)
	input.tap(&"attack")
	if body.is_diving:
		state = State.FLYING
	else:
		_clear_attempt()
		state = State.CHASE


func _fly() -> void:
	_watch_runner()
	if body.is_diving:
		return
	_finish_attempt()
	state = State.RECOVER
	_timer = REST_TIME


func _recover() -> void:
	if body.is_rising_from_prone or body.is_diving:
		return
	if not body.is_prone:
		state = State.CHASE
	elif _timer <= 0.0 and body.is_on_floor():
		input.tap(&"prone")
		_timer = RETRY_TIME


## Se queda con la mejor maniobra del corredor desde que avisó.
func _watch_runner() -> void:
	_nearest = minf(_nearest, _gap().length())
	_technique = Technique.best(_technique, Technique.of(runner))


func _finish_attempt() -> void:
	if not _touched:
		dodged.emit(_technique if _nearest < DODGE_RANGE else &"")
	_clear_attempt()


func _clear_attempt() -> void:
	_technique = &""
	_nearest = INF
	_touched = false


func _on_tackle_connected(other: CharacterBody3D) -> void:
	if other == runner:
		_touched = true
	else:
		clashed.emit(other)


# =============================================================================
# CÁLCULOS
# =============================================================================

func _gap() -> Vector3:
	return _flat(runner.global_position - body.global_position)


## Hacia dónde estará el corredor cuando llegue el golpe, `wait` segundos después de
## lanzarse. Cada tipo se adelanta más o menos, y todos afinan con las oleadas.
func _intercept(wait: float) -> Vector3:
	var gap := _gap()
	var pace := _flat(runner.velocity)
	var closing := maxf(float(kind.dive) - pace.dot(gap.normalized()), 4.0)
	var lead := minf(float(kind.lead) + _sharpness * 0.15, 1.0)
	var aim := gap + pace * (wait + gap.length() / closing) * lead
	return aim if aim.length() > 0.5 else gap


func _commit_distance() -> float:
	if _gap().z < 0.0:
		return COMMIT_BEHIND
	return float(kind.commit) * lerpf(0.92, 1.08, _sharpness)


func _inside_zone(place: Vector3) -> Vector3:
	var side := Catalog.HALF_WIDTH - WALL_MARGIN
	return Vector3(clampf(place.x, -side, side), place.y, clampf(place.z, _zone.x, _zone.y))


## No lanzarse contra un muro o una viga que esté en medio. Los cuerpos no cuentan.
func _clear_way() -> bool:
	var chest := Vector3.UP * 1.1
	return arena.clear_way(body.global_position + chest, runner.global_position + chest)


func _face(toward: Vector3, delta: float, speed := TURN_SPEED) -> void:
	if toward.length_squared() < 0.0001:
		return
	var yaw := wrapf(atan2(-toward.x, -toward.z) - body.rotation.y, -PI, PI)
	yaw = clampf(yaw, -speed * delta, speed * delta)
	if absf(yaw) > 0.0001:
		body.rotate_y(yaw)
		body._turn_in_place.add_yaw(yaw)


## Moverse hacia `direction` (global) sin dejar de mirar al frente.
func _steer(direction: Vector3) -> void:
	var local := body.global_basis.orthonormalized().inverse() * direction
	input.move = Vector2(local.x, local.z).limit_length(1.0)


func _forward() -> Vector3:
	return _flat(-body.global_basis.z).normalized()


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
