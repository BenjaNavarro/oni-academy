extends RefCounted
## Desequilibrio: un pie enganchado, un empujón o el rebote de un choque. El
## cuerpo se va en una dirección mientras intenta no caer. Guarda el estado y
## detecta los obstáculos bajos; Player decide las consecuencias.

enum Kind { TRIP, PUSH, RECOIL }

## Margen para que el mismo obstáculo no cuente dos veces mientras se pasa por encima.
const RETRIP_TIME := 0.25
## Fracción de la velocidad de entrada que se conserva al tropezar.
const SPEED_KEPT := 0.75

var kind := Kind.TRIP
## Cuánto de la marcha pedida se puede sumar (0 = la inercia manda).
var control := 0.0
var left := 0.0
var duration := 0.0
var elapsed := 0.0
## 0..1: cuánto se descompone la postura visual.
var severity := 0.0
## Hacia dónde se va el cuerpo (global, horizontal).
var direction := Vector3.ZERO
## C pulsada durante el tropiezo: salir rodando al apoyar.
var roll_requested := false
var _entry_speed := 0.0
var _exit_speed := 0.0

var active: bool:
	get:
		return left > 0.0


func start(toward: Vector3, entry_speed: float, exit_speed: float, amount: float, time: float,
		cause := Kind.TRIP, steering := 0.0) -> void:
	kind = cause
	control = steering
	direction = toward.normalized()
	severity = clampf(amount, 0.0, 1.0)
	duration = maxf(time, 0.1)
	left = duration
	elapsed = 0.0
	roll_requested = false
	_entry_speed = entry_speed
	_exit_speed = minf(_entry_speed, exit_speed)


## El mismo empujón sigue: alargar sin volver a empezar la pose.
func sustain(entry_speed: float) -> void:
	elapsed = minf(elapsed, duration * 0.3)
	left = duration - elapsed
	_entry_speed = maxf(speed(), entry_speed)


func tick(delta: float) -> void:
	if not active:
		return
	elapsed += delta
	left = maxf(0.0, left - delta)


func stop() -> void:
	left = 0.0
	roll_requested = false


## Velocidad horizontal: los primeros pasos van lanzados y luego se frena.
func speed() -> float:
	return lerpf(_entry_speed, _exit_speed, smoothstep(0.15, 1.0, elapsed / maxf(duration, 0.1)))


func can_trip_again() -> bool:
	return not active or elapsed >= RETRIP_TIME


## Busca, entre los choques del último move_and_slide, un obstáculo contra el que
## se camina y cuya parte de arriba queda entre `min_height` y `max_height` sobre
## los pies. Devuelve {} o {"height": float} (altura en metros).
static func find_obstacle(body: CharacterBody3D, toward: Vector3, min_height: float, max_height: float) -> Dictionary:
	var s := body.global_basis.y.length()
	var feet := body.global_position.y
	var space := body.get_world_3d().direct_space_state
	var floor_dot := cos(body.floor_max_angle)
	for i in body.get_slide_collision_count():
		var collision := body.get_slide_collision(i)
		for j in collision.get_collision_count():
			var collider := collision.get_collider(j)
			# Las cajas sueltas se empujan; contra otro personaje no se tropieza.
			if collider is RigidBody3D or (collider is Node and (collider as Node).is_in_group(&"characters")):
				continue
			var normal := collision.get_normal(j)
			var up_dot := normal.dot(body.up_direction)
			if up_dot >= floor_dot or up_dot < -0.3:
				continue
			var inward := -normal.slide(body.up_direction).normalized()
			if inward.dot(toward) < 0.5:
				continue
			var contact := collision.get_position(j)
			# Arriba del todo: nada debe cortar el paso justo sobre la altura máxima.
			var high := feet + (max_height + 0.06) * s
			var over := Vector3(contact.x, high, contact.z) + inward * 0.1 * s
			var from := Vector3(body.global_position.x, high, body.global_position.z)
			var ahead := PhysicsRayQueryParameters3D.create(from, over, body.collision_mask, [body.get_rid()])
			if not space.intersect_ray(ahead).is_empty():
				continue
			# Medir la altura un poco más allá del borde tocado.
			var probe := Vector3(contact.x, 0.0, contact.z) + inward * 0.04 * s
			var down := PhysicsRayQueryParameters3D.create(
				Vector3(probe.x, high, probe.z), Vector3(probe.x, feet, probe.z), body.collision_mask, [body.get_rid()])
			var hit := space.intersect_ray(down)
			if hit.is_empty():
				continue
			var height: float = (hit.position.y - feet) / s
			if height >= min_height and height <= max_height:
				return {"height": height}
	return {}
