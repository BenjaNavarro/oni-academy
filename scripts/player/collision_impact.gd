extends RefCounted
## Detecta choques contra superficies verticales. Solo cuenta el primer contacto
## (mantener la tecla contra una pared no repite el golpe) y espera un instante
## antes de confirmarlo para que un agarre o salto de pared intencional lo anule.
## No mueve al cuerpo: Player conserva move_and_slide.

var cooldown_left := 0.0
var pending_speed := 0.0
var pending_left := 0.0
var _touching := false


## Llamar después de move_and_slide con la velocidad previa a moverse.
func scan(body: CharacterBody3D, pre_velocity: Vector3, min_speed: float, cap_speed: float, cooldown: float, grace: float) -> void:
	var strongest := 0.0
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
		strongest = maxf(strongest, -relative.dot(normal))
	if touching and not _touching and cooldown_left <= 0.0 and strongest >= min_speed:
		pending_speed = minf(strongest, cap_speed)
		pending_left = grace
		cooldown_left = cooldown
	_touching = touching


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
