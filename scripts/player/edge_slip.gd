extends RefCounted
## La cápsula es un cilindro ancho: puede quedar apoyada en una orilla con los dos
## pies sobre el vacío. Con un pie colgando no pasa nada; si ninguno de los dos
## tiene suelo debajo, el cuerpo sale rápido del borde y cae.

## Velocidad con la que deja el borde, en m/s para un personaje de escala 1.
const SLIP_SPEED := 4.0
## Tiempo con ambos pies sin apoyo antes de caer, para ignorar un cuadro suelto.
const GRACE_TIME := 0.06

var _body: CharacterBody3D
var _unsupported_time := 0.0
## Para depurar y para pruebas: está saliendo del borde.
var slipping := false
## Último contacto de suelo. Con Jolt, el ajuste al suelo puede dejar el cuerpo
## "en el suelo" sin choques en ese paso; mientras resbala se reutiliza este.
var _last_contact: Variant = null


func setup(body: CharacterBody3D) -> void:
	_body = body


## Una vez por paso de física, después de move_and_slide y de la IK de pies.
## `feet_unsupported`: ninguno de los dos pies tiene suelo debajo.
func update(delta: float, feet_unsupported: bool) -> void:
	if not feet_unsupported or not _body.is_on_floor():
		_unsupported_time = 0.0
		slipping = false
		_last_contact = null
		return
	_unsupported_time += delta
	if _unsupported_time < GRACE_TIME:
		return
	var contact: Variant = _floor_contact()
	if contact == null:
		contact = _last_contact
	if contact == null:
		return
	_last_contact = contact
	var away: Vector3 = _body.global_position - contact
	away.y = 0.0
	var s := _body.global_basis.y.length()
	if away.length() < 0.01 * s:
		return
	_body.move_and_collide(away.normalized() * SLIP_SPEED * s * delta)
	slipping = true


## Punto medio de los contactos de suelo del último move_and_slide.
func _floor_contact() -> Variant:
	var contact := Vector3.ZERO
	var count := 0
	for i in _body.get_slide_collision_count():
		var collision := _body.get_slide_collision(i)
		for j in collision.get_collision_count():
			if collision.get_normal(j).angle_to(_body.up_direction) <= _body.floor_max_angle + 0.01:
				contact += collision.get_position(j)
				count += 1
	if count == 0:
		return null
	return contact / count
