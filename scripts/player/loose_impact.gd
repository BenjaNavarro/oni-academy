extends RefCounted
## Objetos sueltos que golpean al personaje o le pesan encima. La cápsula del personaje
## no cede: para un objeto físico es una columna, que lo frena en seco. Aquí se mide
## cuánta velocidad perdió contra ella (el golpe) y qué se quedó apoyado sobre la cabeza
## (el peso). Player decide si aguanta. Si no aguanta, `resume` devuelve al objeto la
## velocidad que llevaba y el choque de verdad ocurre contra las piezas del ragdoll.

const RagdollController = preload("res://scripts/ragdoll/ragdoll_controller.gd")

## Lo más ligero ni se nota (kg).
const MIN_MASS := 5.0
## Impulso mínimo de un golpe (N·s).
const MIN_IMPULSE := 25.0
## Margen alrededor de la cápsula donde se vigila la velocidad de lo que llega (m), y
## margen con el que cuenta como contacto.
const WATCH := 0.45
const TOUCH := 0.07
## Tumbado se vigila esta distancia alrededor de la cadera (m).
const DOWN_WATCH := 1.6

## Último golpe: quién, cuánto (N·s), hacia dónde y a qué altura (global).
var body: RigidBody3D
var impulse := 0.0
var direction := Vector3.ZERO
## Masa apoyada sobre la cabeza (kg).
var load_mass := 0.0
## Tras aguantar un tackle, el cuerpo que se estrelló no vuelve a cobrarse (s).
var ignore_bodies := 0.0
## objeto -> [velocidad, giro] al terminar el paso anterior.
var _seen := {}


## De pie: verdadero si algo golpeó en el último paso. `ignored` es lo que empuja o
## arrastra el propio personaje.
func scan(character: CharacterBody3D, collider: CollisionShape3D, ignored: RigidBody3D, delta: float) -> bool:
	body = null
	impulse = 0.0
	load_mass = 0.0
	ignore_bodies = maxf(0.0, ignore_bodies - delta)
	var shape := collider.shape as CylinderShape3D
	if shape == null or collider.disabled:
		_seen.clear()
		return false
	var size := character.global_basis.y.length()
	var center := collider.global_position
	var radius := shape.radius * size
	var height := shape.height * size
	var mask := 1 if ignore_bodies > 0.0 else 1 | RagdollController.RAGDOLL_LAYER
	var near := _near(character, _cylinder(radius + WATCH, height + WATCH * 2.0), center, mask)
	near.erase(ignored)
	var touching := {}
	for other: RigidBody3D in near:
		var hit := _lost_speed(other, center, delta)
		if hit.length() * _mass_of(other) < maxf(MIN_IMPULSE, impulse):
			continue
		if touching.is_empty():
			touching = _near(character, _cylinder(radius + TOUCH, height + TOUCH * 2.0), center)
		if touching.has(other):
			body = other
			impulse = hit.length() * _mass_of(other)
			direction = hit.normalized()
	if not near.is_empty():
		# Solo lo que descansa sobre la cabeza, no lo que toca un costado.
		var top := center + Vector3.UP * (height * 0.5 + TOUCH * 0.5)
		for other: RigidBody3D in _near(character, _cylinder(radius * 0.7, TOUCH), top):
			if other != ignored and other.global_position.y > center.y and absf(other.linear_velocity.y) < 1.0:
				load_mass += other.mass
	_remember(near, body)
	return body != null


## Tirado en el suelo: verdadero si algo pesado cayó sobre el cuerpo en el último paso.
## `contacts` viene de RagdollController.loose_contacts().
func scan_down(character: CharacterBody3D, contacts: Dictionary, center: Vector3, delta: float) -> bool:
	body = null
	impulse = 0.0
	var watch := SphereShape3D.new()
	watch.radius = DOWN_WATCH
	var near := _near(character, watch, center, 1)
	for other: RigidBody3D in near:
		if not contacts.has(other):
			continue
		var hit := _lost_speed(other, center, delta)
		if hit.length() * other.mass > maxf(MIN_IMPULSE, impulse):
			body = other
			impulse = hit.length() * other.mass
			direction = hit.normalized()
	_remember(near, null)
	return body != null


## Objetos de al menos `mass` kg en el hueco donde el caído tendría que ponerse en pie.
func above(character: CharacterBody3D, center: Vector3, mass: float) -> Array[RigidBody3D]:
	var result: Array[RigidBody3D] = []
	var middle := Vector3(center.x, character.global_position.y + 1.0, center.z)
	for other: RigidBody3D in _near(character, _cylinder(0.4, 1.5), middle, 1):
		if other.mass >= mass:
			result.append(other)
	return result


## El objeto sigue con la velocidad de antes del choque.
func resume() -> void:
	if is_instance_valid(body) and _seen.has(body):
		body.linear_velocity = _seen[body][0]
		body.angular_velocity = _seen[body][1]
		body.sleeping = false


## Lo que estaba apoyado sobre el personaje puede estar dormido: despertarlo para que
## caiga cuando la cápsula deja de sostenerlo.
func wake() -> void:
	for other in _seen:
		if is_instance_valid(other):
			other.sleeping = false


func clear() -> void:
	_seen.clear()


## Velocidad que perdió contra el personaje, en la dirección del golpe. Cuenta solo lo
## que ya traía hacia él: ni un empujón que se le da ni el roce del suelo son golpes.
func _lost_speed(other: RigidBody3D, center: Vector3, delta: float) -> Vector3:
	if not _seen.has(other):
		return Vector3.ZERO
	var before: Vector3 = _seen[other][0]
	var lost := before + other.get_gravity() * other.gravity_scale * delta - other.linear_velocity
	var toward := lost.normalized()
	if toward.dot(center - other.global_position) <= 0.0:
		return Vector3.ZERO
	return toward * minf(lost.length(), before.dot(toward)) if before.dot(toward) > 0.5 else Vector3.ZERO


## Una pieza de un cuerpo lanzado arrastra buena parte del resto.
func _mass_of(other: RigidBody3D) -> float:
	if other.collision_layer & RagdollController.RAGDOLL_LAYER:
		return maxf(other.mass, 25.0)
	return other.mass


func _remember(near: Dictionary, hitter: RigidBody3D) -> void:
	var kept: Array = _seen.get(hitter, []) if hitter else []
	_seen.clear()
	for other: RigidBody3D in near:
		_seen[other] = [other.linear_velocity, other.angular_velocity]
	# Para `resume`: la velocidad anterior al golpe.
	if hitter and not kept.is_empty():
		_seen[hitter] = kept


func _cylinder(radius: float, height: float) -> CylinderShape3D:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	return shape


## Cuerpos sueltos con masa suficiente dentro de `shape`, sin repetir.
func _near(character: CharacterBody3D, shape: Shape3D, center: Vector3, mask := 1 | RagdollController.RAGDOLL_LAYER) -> Dictionary:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, center)
	query.collision_mask = mask
	query.exclude = [character.get_rid()]
	var result := {}
	for hit in character.get_world_3d().direct_space_state.intersect_shape(query, 24):
		var other := hit.collider as RigidBody3D
		if other == null or other.freeze or other.has_meta(&"_carried_by"):
			continue
		if _mass_of(other) >= MIN_MASS:
			result[other] = true
	return result
