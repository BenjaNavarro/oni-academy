extends RefCounted
## Empujar cuerpos pesados (grupo "pushable", p. ej. push_container.gd): al caminar
## contra una de sus caras, el personaje apoya las manos y lo arrastra a su paso.
## El cuerpo recibe impulsos hasta igualar la velocidad que pide el jugador, sin
## pasar del límite que permiten su masa y la Fuerza. Si el empuje es descentrado,
## el cuerpo gira, como un contenedor con ruedas.

const GROUP := &"pushable"
## Tiempo que se mantiene el empuje sin contacto, para no parpadear entre pasos.
const GRACE := 0.18
## Velocidad máxima empujando 100 kg sin Fuerza (m/s).
const BASE_SPEED := 1.6
## Fracción de la diferencia de velocidad que se corrige en cada paso.
const DRIVE := 0.6
## Desvío del centro (m) que no hace girar el cuerpo, y cuánto cuenta el resto.
const CENTER_DEADZONE := 0.2
const TURN_FACTOR := 0.5
## Freno del giro por paso al empujar por el centro.
const STRAIGHTEN := 0.6
## Mínimo de alineación entre el movimiento y la cara para empujar.
const MIN_ALIGNMENT := 0.6

var active := false
var target: RigidBody3D
## Normal horizontal de la cara empujada, hacia el personaje.
var normal := Vector3.ZERO
## Punto de contacto (global).
var contact := Vector3.ZERO
## Velocidad máxima del personaje mientras empuja (m/s).
var speed_limit := BASE_SPEED
var _grace := 0.0


## Contacto de este paso con una cara empujable hacia la que se camina, o {}.
func find_contact(body: CharacterBody3D, move_dir: Vector3) -> Dictionary:
	move_dir.y = 0.0
	if move_dir.length() < 0.2:
		return {}
	var wanted := move_dir.normalized()
	for i in body.get_slide_collision_count():
		var collision := body.get_slide_collision(i)
		var other := collision.get_collider() as RigidBody3D
		if other == null or not other.is_in_group(GROUP):
			continue
		var face := collision.get_normal()
		face.y = 0.0
		# Desde encima del cuerpo no se empuja.
		if face.length() < 0.5:
			continue
		face = face.normalized()
		if wanted.dot(-face) < MIN_ALIGNMENT:
			continue
		return {"body": other, "normal": face, "position": collision.get_position()}
	return {}


## Velocidad máxima empujando `mass` kg con la eficiencia de Fuerza `strength` (0..1).
static func speed_for(mass: float, strength: float) -> float:
	return BASE_SPEED * clampf(100.0 / maxf(mass, 1.0) * (1.0 + 0.5 * strength), 0.3, 1.3)


## Avanza el empuje. `found` viene de find_contact; `intended` es la velocidad que
## el jugador quería antes de chocar. Devuelve true si este paso movió el cuerpo.
func tick(found: Dictionary, intended: Vector3, strength: float, delta: float) -> bool:
	if not found.is_empty():
		target = found["body"]
		normal = found["normal"]
		contact = found["position"]
		active = true
		_grace = GRACE
	elif active:
		_grace -= delta
		if _grace <= 0.0 or not is_instance_valid(target):
			release()
		return false
	if not active:
		return false
	speed_limit = speed_for(target.mass, strength)
	var push := -normal
	# Un poco por debajo del jugador: así sigue apoyado en la cara en cada paso.
	var desired := clampf(intended.dot(push), 0.0, speed_limit) * 0.95
	var along := target.linear_velocity.dot(push)
	if desired <= along:
		return desired > 0.05
	# Solo cuenta el desvío a lo largo de la cara, y a medias: empujar casi en el
	# centro no lo hace girar, empujar junto a una esquina sí.
	var along_face := normal.cross(Vector3.UP).normalized()
	var lateral := (contact - target.global_position).dot(along_face)
	var offset := along_face * signf(lateral) * maxf(0.0, absf(lateral) - CENTER_DEADZONE) * TURN_FACTOR
	target.sleeping = false
	target.apply_impulse(push * (desired - along) * target.mass * DRIVE, offset)
	# Empujando por el centro va recto: el roce con la cápsula del personaje no
	# debe hacerlo girar poco a poco.
	if absf(lateral) < CENTER_DEADZONE:
		target.angular_velocity.y *= STRAIGHTEN
	return true


func release() -> void:
	active = false
	target = null
	_grace = 0.0


## Esfuerzo relativo a 100 kg, para el costo de estamina.
func effort() -> float:
	return target.mass / 100.0 if is_instance_valid(target) else 0.0


## Altura (global) de la parte de arriba del cuerpo empujado.
func top_height() -> float:
	var top := -INF
	if is_instance_valid(target):
		for child in target.get_children():
			var shape := child as CollisionShape3D
			if shape and shape.shape is BoxShape3D:
				top = maxf(top, shape.global_position.y + (shape.shape as BoxShape3D).size.y * 0.5)
	return top if top > -INF else contact.y + 0.5
