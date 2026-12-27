extends RefCounted
## Detecta choques contra superficies verticales. Solo cuenta el primer contacto
## (mantener la tecla contra una pared no repite el golpe) y espera un instante
## antes de confirmarlo para que un agarre o salto de pared intencional lo anule.
## No mueve al cuerpo: Player conserva move_and_slide.

var cooldown_left := 0.0
var pending_speed := 0.0
var pending_left := 0.0
## Normal de la superficie del último choque y, si era un personaje, quién.
var normal_hit := Vector3.ZERO
var other: CharacterBody3D
var _touching := false


## Llamar después de move_and_slide con la velocidad previa a moverse. Verdadero si empieza
## un choque nuevo.
func scan(body: CharacterBody3D, pre_velocity: Vector3, min_speed: float, cap_speed: float, cooldown: float, grace: float) -> bool:
	var strongest := 0.0
	var strongest_normal := Vector3.ZERO
	var strongest_other: CharacterBody3D
	var touching := false
	var floor_dot := cos(body.floor_max_angle)
	for i in body.get_slide_collision_count():
		var collision := body.get_slide_collision(i)
		# Empujar una caja es una mecánica, no un choque.
		if collision.get_collider() is RigidBody3D:
			continue
		var normal := collision.get_normal()
		var up_dot := normal.dot(body.up_direction)
		# Se ignoran el suelo y los techos; los desniveles empinados cuentan como pared.
		if up_dot >= floor_dot or up_dot < -0.3:
			continue
		touching = true
		var relative := pre_velocity - collision.get_collider_velocity()
		if -relative.dot(normal) > strongest:
			strongest = -relative.dot(normal)
			strongest_normal = normal
			strongest_other = collision.get_collider() as CharacterBody3D
	var started := touching and not _touching and cooldown_left <= 0.0 and strongest >= min_speed
	if started:
		pending_speed = minf(strongest, cap_speed)
		normal_hit = strongest_normal
		other = strongest_other
		pending_left = grace
		cooldown_left = cooldown
	_touching = touching
	return started


## Avanza los temporizadores. Devuelve la velocidad del choque confirmado, o 0.
func advance(delta: float) -> float:
	cooldown_left = maxf(cooldown_left - delta, 0.0)
	if pending_speed <= 0.0:
		return 0.0
	pending_left -= delta
	if pending_left > 0.0:
		return 0.0
	var speed := pending_speed
	pending_speed = 0.0
	return speed


func cancel() -> void:
	pending_speed = 0.0
