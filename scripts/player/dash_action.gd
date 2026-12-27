extends RefCounted
## Impulso y recuperación por personaje. Player decide admisión, costo y cancelaciones.

const DIRECTIONS := {
	&"move_forward": Vector3.FORWARD,
	&"move_left": Vector3.LEFT,
	&"move_right": Vector3.RIGHT,
	&"move_back": Vector3.BACK,
}
var input := preload("res://scripts/player/dodge_input.gd").new()
var active := false
var timer := 0.0
var cooldown := 0.0
var action: StringName = &""
var recovery_left := 0.0
var dodging: bool:
	get:
		return active and action != &""
## Esquiva hacia delante esprintando: sale con más velocidad y enlaza con el bunny hop.
var sprint := false
## La esquiva salió desde una carrera: los lados usan el salto abierto.
var running := false
var _step_duration := 0.0
var _step_vector := Vector3.ZERO
## Parte de la velocidad media con la que arranca la esquiva: el primer empujón.
const DODGE_KICK := 0.8
var _dodge_left := 0.0
var _dodge_pace := 0.0
var _dodge_speed := 0.0
var stepping: bool:
	get:
		return dodging and _step_duration > 0.0
var step_phase: float:
	get:
		return 1.0 - timer / _step_duration if stepping else 0.0

func tick(delta: float) -> bool:
	cooldown = maxf(0.0, cooldown - delta)
	input.tick(delta)
	recovery_left = maxf(0.0, recovery_left - delta)
	return active and is_zero_approx(timer)

func elapse_impulse(delta: float) -> void:
	timer = maxf(0.0, timer - delta)

## Paso con la guardia alta o el arma encarada. El cuerpo queda en el suelo
## y la dirección se fija al despegar el primer pie.
func start_step(next_action: StringName, direction: Vector3, distance: float, duration: float) -> void:
	sprint = false
	action = next_action
	active = true
	timer = duration
	_step_duration = duration
	_step_vector = direction.slide(Vector3.UP).normalized() * distance

## Integrar el tramo exacto de la curva, incluido el último paso de física.
func step_velocity(delta: float) -> Vector3:
	var before := smoothstep(0.0, 1.0, step_phase)
	var after := smoothstep(0.0, 1.0, step_phase + delta / _step_duration)
	return _step_vector * ((after - before) / delta)

func start_dodge(next_action: StringName, basis: Basis, gravity: Vector3, distance: float, duration: float, delta: float, move := Vector2.ZERO) -> Vector3:
	_step_duration = 0.0
	sprint = false
	running = false
	var direction: Vector3 = basis * DIRECTIONS[next_action]
	if move != Vector2.ZERO:
		# Las diagonales tienen su propio clip: dodge_forward_left, dodge_back_right...
		direction = basis * Vector3(move.x, 0.0, move.y)
		next_action = StringName("move_%s_%s" % ["forward" if move.y < 0.0 else "back", "left" if move.x < 0.0 else "right"])
	_dodge_left = distance
	_dodge_pace = DODGE_KICK * distance / duration
	_dodge_speed = _dodge_pace
	var velocity := direction.slide(Vector3.UP).normalized() * _dodge_pace
	velocity.y = maxf(-gravity.y, 0.0) * maxf(duration - delta, 0.0) * 0.5
	action = next_action
	active = true
	timer = duration
	return velocity

## Acelerar tras el empujón y llegar al suelo ya a la velocidad de salida. Una curva
## cúbica por el tramo que falta conserva la distancia aunque cambie el input.
## Escalar la velocidad real respeta los choques: una pared no se vuelve a empujar.
func dodge_velocity(velocity: Vector3, exit_speed: float, delta: float) -> Vector3:
	var left := maxf(timer, delta)
	var h := delta / left
	var from := _dodge_pace * left
	var to := exit_speed * left
	var step := from * h * (1.0 - h) * (1.0 - h) + to * h * h * (h - 1.0) + _dodge_left * h * h * (3.0 - 2.0 * h)
	_dodge_pace = (from * (1.0 - h) * (1.0 - 3.0 * h) + to * h * (3.0 * h - 2.0) + _dodge_left * 6.0 * h * (1.0 - h)) / left
	_dodge_left -= step
	var speed := maxf(step / delta, 0.01)
	var ratio := speed / _dodge_speed
	_dodge_speed = speed
	return Vector3(velocity.x * ratio, velocity.y, velocity.z * ratio)

func finish_dodge(velocity: Vector3, exit_speed: float, recovery: float) -> Vector3:
	var horizontal := Vector2(velocity.x, velocity.z).limit_length(exit_speed)
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	recovery_left = recovery
	return velocity

func start_forward(basis: Basis, move: Vector2, speed: float, duration: float, cooldown_max: float) -> Vector3:
	input.clear_queue()
	sprint = false
	action = &""
	active = true
	timer = duration
	cooldown = cooldown_max
	var direction := (basis * Vector3(move.x, 0, move.y)).normalized()
	if direction == Vector3.ZERO:
		direction = -basis.z
	return Vector3(direction.x * speed, 0.0, direction.z * speed)
