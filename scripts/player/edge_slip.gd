extends RefCounted
## La cápsula es un cilindro ancho: puede quedar apoyada en una orilla con los dos
## pies sobre el vacío. Con un pie colgando no pasa nada; si ninguno de los dos
## tiene suelo debajo, el cuerpo sale rápido del borde y cae.
##
## En un hueco estrecho, la pared de enfrente no deja caer al cilindro. Ahí se afina
## al ancho de una persona hasta que vuelve a tener sitio. Si ni así cabe, regresa a
## la orilla de la que venía.

## Velocidad con la que deja el borde, en m/s para un personaje de escala 1.
const SLIP_SPEED := 4.0
## Tiempo con ambos pies sin apoyo antes de caer, para ignorar un cuadro suelto.
const GRACE_TIME := 0.06
## Radio del cilindro (m, escala 1) para pasar por un hueco.
const SLIM_RADIUS := 0.24
## Aire que debe quedar alrededor para volver al radio normal.
const FULL_MARGIN := 0.02
## Empujando menos que esta parte de lo pedido durante STUCK_TIME, está atascado.
const STUCK_RATIO := 0.3
const STUCK_TIME := 0.08
## Salir de una orilla lleva unos 0,13 s. Si tarda más, resbala sin llegar a caer.
const ESCAPE_TIME := 0.3

var _body: CharacterBody3D
var _unsupported_time := 0.0
## Para depurar y para pruebas: está saliendo del borde.
var slipping := false
## Último contacto de suelo. Con Jolt, el ajuste al suelo puede dejar el cuerpo
## "en el suelo" sin choques en ese paso; mientras resbala se reutiliza este.
var _last_contact: Variant = null
var _collider: CollisionShape3D
var _full_radius := 0.5
## Cilindro afinado para pasar por un hueco.
var slim := false
var _stuck_time := 0.0
var _retreating := false


func setup(body: CharacterBody3D, collider: CollisionShape3D) -> void:
	_body = body
	_collider = collider
	_full_radius = collider.shape.radius


## Una vez por paso de física, después de move_and_slide y de la IK de pies.
## `feet_unsupported`: ninguno de los dos pies tiene suelo debajo.
func update(delta: float, feet_unsupported: bool) -> void:
	# Solo pisando firme: en la propia orilla también "cabe", y volvería a apoyarse.
	if slim and _body.is_on_floor() and not feet_unsupported and _has_room():
		slim = false
		_collider.shape.radius = _full_radius
	if not feet_unsupported or not _body.is_on_floor():
		_unsupported_time = 0.0
		_stuck_time = 0.0
		_retreating = false
		slipping = false
		_last_contact = null
		return
	_unsupported_time += delta
	if _unsupported_time < GRACE_TIME:
		return
	var contact: Variant = _floor_contact()
	if contact == null:
		contact = _resting_contact()
	if contact == null:
		contact = _last_contact
	var s := _body.global_basis.y.length()
	var step := SLIP_SPEED * s * delta
	var moved := 0.0
	if contact != null:
		_last_contact = contact
		var away: Vector3 = _body.global_position - contact
		away.y = 0.0
		if away.length() >= 0.01 * s:
			var before := _body.global_position
			_body.move_and_collide(away.normalized() * (-step if _retreating else step))
			moved = before.distance_to(_body.global_position)
			slipping = true
	# Encajado entre dos paredes ni siquiera hay un suelo del que separarse.
	_stuck_time = _stuck_time + delta if moved < step * STUCK_RATIO else 0.0
	if _stuck_time >= STUCK_TIME or _unsupported_time >= ESCAPE_TIME:
		_stuck_time = 0.0
		_unsupported_time = GRACE_TIME
		if slim:
			_retreating = not _retreating
		else:
			slim = true
			_collider.shape.radius = SLIM_RADIUS


## El cilindro completo cabe donde está ahora.
func _has_room() -> bool:
	var s := _body.global_basis.y.length()
	var shape := CylinderShape3D.new()
	shape.radius = (_full_radius + FULL_MARGIN) * s
	shape.height = (_collider.shape.height - 0.06) * s
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, _collider.global_position + _body.up_direction * 0.04 * s)
	query.collision_mask = _body.collision_mask
	query.exclude = [_body.get_rid()]
	return _body.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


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
	return null if count == 0 else contact / count


## Quieto, move_and_slide no informa de ningún choque: buscar el apoyo justo debajo.
## Sin esto, el cuerpo se quedaba de pie en el aire al pararse en la orilla.
func _resting_contact() -> Variant:
	var s := _body.global_basis.y.length()
	var hit := _body.move_and_collide(-_body.up_direction * 0.06 * s, true, 0.001, false, 6)
	if hit == null:
		return null
	var contact := Vector3.ZERO
	var count := 0
	for j in hit.get_collision_count():
		if hit.get_normal(j).angle_to(_body.up_direction) <= _body.floor_max_angle + 0.01:
			contact += hit.get_position(j)
			count += 1
	return null if count == 0 else contact / count
