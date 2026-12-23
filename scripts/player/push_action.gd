extends RefCounted
## Empujar cuerpos pesados (grupo "pushable", p. ej. push_container.gd): al caminar
## contra una de sus caras, el personaje apoya las manos y lo arrastra a su paso.
## El cuerpo recibe impulsos hasta igualar la velocidad que pide el jugador, sin
## pasar del límite que permiten su masa y la Fuerza. Si el empuje es descentrado,
## el cuerpo gira, como un contenedor con ruedas.
## Con F junto a un asa (ver `handles()` del cuerpo) se agarra: el asa queda unida a
## las manos como por una barra rígida y el cuerpo sigue al personaje, hacia
## delante, hacia atrás (tirar) o de lado (lo hace girar).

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
## Agarrado de un asa con F.
var grabbing := false
## Puntos del asa para cada mano (0 = izquierda), globales.
var grip_points: Array[Vector3] = []
var _grace := 0.0
## Contacto y normal en el espacio del cuerpo: siguen a la cara aunque se mueva.
var _local_point := Vector3.ZERO
var _local_normal := Vector3.ZERO
## Asa agarrada (espacio del cuerpo): centro y medio ancho entre manos.
var _grip_center := Vector3.ZERO
var _grip_spread := 0.0
## Distancia horizontal del personaje al asa al agarrarla.
var _grip_length := 0.0

## Distancia máxima al asa para agarrarla (m, desde el centro del personaje).
const GRAB_REACH := 1.05
## Cuánto se puede estirar o comprimir la barra antes de soltar (m).
const GRIP_SLACK := 0.35
## Corrección de la distancia al asa por segundo.
const GRIP_STIFFNESS := 12.0
## Distancia horizontal cómoda del centro del personaje al asa: los brazos llegan
## sin estirarse. Al agarrar desde más lejos, el asa se acerca a ella.
## Deja unos centímetros entre la cápsula y la cara.
const GRIP_HOLD := 0.45
## Velocidad a la que se acerca el asa al agarrarla (m/s).
const GRIP_SETTLE := 1.0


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
	if grabbing:
		return false
	if not found.is_empty():
		target = found["body"]
		_local_point = target.to_local(found["position"])
		_local_normal = target.global_basis.inverse() * (found["normal"] as Vector3)
		active = true
		_grace = GRACE
	elif active:
		_grace -= delta
		if _grace <= 0.0 or not is_instance_valid(target):
			release()
			return false
		refresh()
		return false
	if not active:
		return false
	refresh()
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


## Recalcula el contacto y la normal globales desde el cuerpo, que se mueve y gira.
func refresh() -> void:
	if not is_instance_valid(target):
		return
	contact = target.to_global(_local_point)
	normal = target.global_basis * _local_normal
	normal.y = 0.0
	normal = normal.normalized()
	if grabbing:
		var center := target.to_global(_grip_center)
		var across := Vector3.UP.cross(normal).normalized() * _grip_spread
		grip_points = [center - across, center + across]


## El asa más cercana al alcance de `body` y frente a él, o {}.
## Cada asa es {point, normal, spread} en el espacio del cuerpo que la tiene.
static func find_handle(body: Node3D) -> Dictionary:
	var best := {}
	var best_distance := GRAB_REACH
	var forward := -body.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	for node in body.get_tree().get_nodes_in_group(GROUP):
		var other := node as RigidBody3D
		if other == null or not other.has_method(&"handles"):
			continue
		for handle in other.handles():
			var point: Vector3 = other.to_global(handle["point"])
			var face: Vector3 = other.global_basis * (handle["normal"] as Vector3)
			var to_handle := point - body.global_position
			var height := to_handle.y
			to_handle.y = 0.0
			var distance := to_handle.length()
			# De frente al asa, a la altura de las manos y del lado de fuera.
			if distance >= best_distance or height < 0.3 or height > 1.6:
				continue
			if to_handle.normalized().dot(forward) < 0.5 or face.dot(-to_handle) <= 0.0:
				continue
			best_distance = distance
			best = {"body": other, "handle": handle}
	return best


func grab(found: Dictionary, from: Vector3) -> void:
	release()
	target = found["body"]
	var handle: Dictionary = found["handle"]
	_grip_center = handle["point"]
	_grip_spread = handle["spread"]
	_local_point = _grip_center
	_local_normal = handle["normal"]
	var to_handle := target.to_global(_grip_center) - from
	to_handle.y = 0.0
	_grip_length = to_handle.length()
	active = true
	grabbing = true
	refresh()


## Avanza el agarre: el asa sigue a `from` (centro del personaje) a la distancia del
## agarre. Devuelve false si hay que soltar (el cuerpo se atascó o quedó lejos).
func tick_grab(from: Vector3, player_velocity: Vector3, strength: float, delta: float) -> bool:
	if not grabbing or not is_instance_valid(target):
		return false
	speed_limit = speed_for(target.mass, strength)
	refresh()
	var handle := target.to_global(_grip_center)
	var rod := handle - from
	rod.y = 0.0
	var length := rod.length()
	_grip_length = move_toward(_grip_length, GRIP_HOLD, GRIP_SETTLE * delta)
	if length < 0.01 or absf(length - _grip_length) > GRIP_SLACK:
		return false
	var dir := rod / length
	# Velocidad del asa a lo largo de la barra, contando el giro del cuerpo.
	var offset := handle - target.global_position
	offset.y = 0.0
	var handle_velocity := target.linear_velocity + target.angular_velocity.cross(offset)
	var wanted := player_velocity.dot(dir) - (length - _grip_length) * GRIP_STIFFNESS
	var change := wanted - handle_velocity.dot(dir)
	target.sleeping = false
	target.apply_impulse(dir * change * target.mass * DRIVE, offset)
	return true


## Si `body` chocó en este paso con el cuerpo agarrado o empujado.
func touching(body: CharacterBody3D) -> bool:
	for i in body.get_slide_collision_count():
		if body.get_slide_collision(i).get_collider() == target:
			return true
	return false


## Si el agarre mueve el cuerpo (para cobrar estamina).
func grab_moving() -> bool:
	return grabbing and is_instance_valid(target) and Vector2(target.linear_velocity.x, target.linear_velocity.z).length() > 0.1


func release() -> void:
	active = false
	grabbing = false
	target = null
	grip_points = []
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
