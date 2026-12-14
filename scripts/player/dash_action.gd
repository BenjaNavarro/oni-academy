extends RefCounted
## Impulso y recuperación por personaje. Player decide admisión, costo y cancelaciones.

const DIRECTIONS := {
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

func tick(delta: float) -> bool:
	cooldown = maxf(0.0, cooldown - delta)
	input.tick(delta)
	recovery_left = maxf(0.0, recovery_left - delta)
	return active and is_zero_approx(timer)

func elapse_impulse(delta: float) -> void:
	timer = maxf(0.0, timer - delta)

func start_dodge(next_action: StringName, basis: Basis, gravity: Vector3, speed: float, duration: float, delta: float) -> Vector3:
	var direction: Vector3 = basis * DIRECTIONS[next_action]
	var velocity := direction.slide(Vector3.UP).normalized() * speed
	velocity.y = maxf(-gravity.y, 0.0) * maxf(duration - delta, 0.0) * 0.5
	action = next_action
	active = true
	timer = duration
	return velocity

func finish_dodge(velocity: Vector3, exit_speed: float, recovery: float) -> Vector3:
	var horizontal := Vector2(velocity.x, velocity.z).limit_length(exit_speed)
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	recovery_left = recovery
	return velocity

func start_forward(basis: Basis, move: Vector2, speed: float, duration: float, cooldown_max: float) -> Vector3:
	input.clear_queue()
	action = &""
	active = true
	timer = duration
	cooldown = cooldown_max
	var direction := (basis * Vector3(move.x, 0, move.y)).normalized()
	if direction == Vector3.ZERO:
		direction = -basis.z
	return Vector3(direction.x * speed, 0.0, direction.z * speed)
