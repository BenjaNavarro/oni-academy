extends RefCounted
## Gancho de balanceo: se lanza a pulso y, si agarra, el cuerpo cuelga de la cuerda como
## un péndulo. Aquí están el vuelo, la cuerda y la física; Player decide cuándo se puede
## usar y qué hacen las teclas.
##
## Nada elige el blanco: el gancho sale hacia la mira con la fuerza cargada, cae en arco
## y agarra o rebota según dónde dé. La cuerda no rodea esquinas: va recta de las manos
## al gancho.

const TraversalQueries = preload("res://scripts/player/traversal_queries.gd")

## Largo de la cuerda (m).
const RANGE := 22.0
## Lo que el punto debe quedar por encima de las manos (m): el gancho es para subir.
const MIN_RISE := 0.4
## Velocidad con la que sale el gancho, sin fuerza y con toda (m/s).
const MIN_SPEED := 6.0
const MAX_THROW := 22.0
## Tiempo en cargar toda la fuerza (s).
const CHARGE_TIME := 1.2
## Distancia a la que el lanzamiento cruza el centro de la mira, sin contar la caída (m).
const CONVERGE := 15.0
## Lo que queda del golpe al rebotar, y tiempo hasta empezar a recogerlo (s).
const BOUNCE := 0.35
const MISS_TIME := 0.8
## Velocidad al arrastrarse hasta el borde y al recogerlo tras fallar (m/s).
const DRAG_SPEED := 14.0
const RECALL_SPEED := 32.0
## Altura de las manos sobre los pies, con los brazos en alto (m).
const GRIP_HEIGHT := 1.95
const THROW_HEIGHT := 1.5
## Cuerda mínima al colgar de un techo o de una pared sin borde (m).
const MIN_LENGTH := 0.55
## Las uñas alcanzan el borde si dan a menos de esto por debajo (m).
const LIP_REACH := 0.25
## Subir y soltar cuerda (m/s).
const REEL_SPEED := 4.5
const PAY_SPEED := 4.0
## Impulso de WASD al balancearse (m/s²), rozamiento (1/s) y tope de velocidad (m/s).
const SWING_ACCEL := 7.0
const DRAG := 0.05
const MAX_SPEED := 14.0
## Impulso hacia arriba al soltarse (m/s).
const RELEASE_UP := 3.8
## Control en el vuelo tras soltarse (m/s²). Conserva la velocidad del balanceo.
const GLIDE_ACCEL := 7.0
## THROWN: en el aire. DRAGGED: pasó por encima y la cuerda lo trae al borde.
## MISSED: rebotó o se quedó corto. RECALLED: vuelve a la mano.
enum State { NONE, THROWN, DRAGGED, LATCHED, MISSED, RECALLED }

var state := State.NONE
## Apuntando: F mantenida, antes de lanzarlo.
var aiming := false
## Fuerza cargada (0..1).
var charge := 0.0
## Colgado: la cuerda manda sobre el movimiento.
var swinging := false
## Volando tras soltarse, hasta tocar el suelo o empezar otra maniobra.
var gliding := false
var length := 0.0
## Punta del gancho mientras vuela (global).
var tip := Vector3.ZERO
## Borde en el que se enganchó. Permite subirse al llegar arriba.
var has_lip := false
var normal := Vector3.ZERO

var active: bool:
	get:
		return state != State.NONE
var latched: bool:
	get:
		return state == State.LATCHED
## Falló y todavía no está de vuelta.
var missed: bool:
	get:
		return state == State.MISSED or state == State.RECALLED

var _speed := Vector3.ZERO
## Punto más alto del vuelo.
var _peak := 0.0
## Último borde sobre el que pasó la cuerda en este vuelo (ver _draped).
var _snag := {}
var _miss_left := 0.0
var _collider: Node3D
## Punto clavado, respecto del cuerpo que lo sostiene: acompaña a los móviles.
var _local := Vector3.ZERO
## Separación entre el gancho y la vertical de las manos: el cuerpo no cabe en el muro.
var _standoff := Vector3.ZERO


## Empieza a cargar la fuerza.
func begin_aim() -> void:
	aiming = true
	charge = 0.0


func build_charge(delta: float) -> void:
	charge = minf(1.0, charge + delta / CHARGE_TIME)


static func launch_speed(power: float) -> float:
	return lerpf(MIN_SPEED, MAX_THROW, clampf(power, 0.0, 1.0))


static func launch_point(body: CharacterBody3D) -> Vector3:
	return body.global_position + Vector3.UP * THROW_HEIGHT * body.global_basis.y.length()


## Dirección de salida: hacia el centro de la mira. No mira qué hay delante.
static func launch_direction(body: CharacterBody3D, camera: Camera3D) -> Vector3:
	if camera == null:
		return -body.global_basis.z.normalized()
	var from := launch_point(body)
	var aim := -camera.global_basis.z.normalized()
	# La cámara va detrás: el punto se cuenta desde la altura del personaje.
	var ahead := maxf(0.0, (from - camera.global_position).dot(aim)) + CONVERGE
	return from.direction_to(camera.global_position + aim * ahead)


## Altura sobre los pies a la que llegaría con esta fuerza y esta inclinación, sin chocar.
static func reach_height(body: CharacterBody3D, camera: Camera3D, power: float) -> float:
	var up := maxf(0.0, launch_direction(body, camera).y * launch_speed(power))
	return THROW_HEIGHT + minf(up * up / (2.0 * body.get_gravity().length()), RANGE)


## Borde superior de la cara tocada, si está cerca y se puede pisar.
static func _lip_above(body: CharacterBody3D, hit: Dictionary, s: float) -> Variant:
	var inside: Vector3 = hit.position - hit.normal * 0.03
	var top := _ray(body, inside + Vector3.UP * LIP_REACH * s, inside)
	if top.is_empty() or top.collider != hit.collider or top.normal.y < 0.94:
		return null
	return Vector3(hit.position.x, top.position.y, hit.position.z)


## Solo el escenario: ni personajes ni objetos sueltos.
static func _holds(collider: Object) -> bool:
	return collider is Node3D and not (collider is RigidBody3D or collider is CharacterBody3D or collider is Area3D)


static func _ray(body: CharacterBody3D, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, body.collision_mask, [body.get_rid()])
	return body.get_world_3d().direct_space_state.intersect_ray(query)


## Sale hacia la mira con la fuerza cargada y el impulso que lleve el cuerpo.
func throw(body: CharacterBody3D, camera: Camera3D) -> void:
	release()
	state = State.THROWN
	tip = launch_point(body)
	_peak = tip.y
	_speed = launch_direction(body, camera) * launch_speed(charge) + body.velocity


## Queda clavado en `at`. Con `lip` se puede subir al llegar arriba.
func _catch(body: CharacterBody3D, collider: Node3D, at: Vector3, face: Vector3, lip: bool) -> void:
	_collider = collider
	_local = _collider.to_local(at)
	normal = face.slide(Vector3.UP).normalized()
	has_lip = lip
	_standoff = Vector3.ZERO
	if not normal.is_zero_approx():
		var shape: CylinderShape3D = body.collision_shape.shape
		_standoff = normal * (shape.radius * body.global_basis.x.length() + TraversalQueries.LEDGE_CLEARANCE)


func _miss() -> void:
	state = State.MISSED
	_miss_left = MISS_TIME


## Hay que quedar colgando: lo que está a la altura de las manos no sirve.
func _hangs(body: CharacterBody3D, height: float) -> bool:
	return height >= body.global_position.y + (GRIP_HEIGHT + MIN_RISE) * body.global_basis.y.length()


## Si la cuerda cae sobre un borde entre las manos y el gancho: {collider, position, normal}.
## El vuelo es un arco por encima de esa recta, así que lo que la corta quedó debajo de él.
func _draped(body: CharacterBody3D) -> Dictionary:
	var hand := launch_point(body)
	var across := (tip - hand).slide(Vector3.UP).normalized()
	if across.is_zero_approx():
		return {}
	var hit := _ray(body, hand, tip + hand.direction_to(tip) * 0.03)
	if hit.is_empty() or not _holds(hit.collider):
		return {}
	var inside: Vector3 = hit.position + across * 0.05
	var top := _ray(body, Vector3(inside.x, _peak + 0.05, inside.z), inside + Vector3.DOWN * 0.05)
	if top.is_empty() or top.collider != hit.collider or top.normal.y < 0.94:
		return {}
	var level := Vector3(hand.x, top.position.y - 0.04, hand.z)
	var front := _ray(body, level, Vector3(inside.x, level.y, inside.z) + across * 0.05)
	if front.is_empty() or front.collider != hit.collider or absf(front.normal.y) > 0.15:
		return {}
	return {"collider": front.collider, "normal": front.normal, "position": Vector3(front.position.x, top.position.y, front.position.z)}


## La cuerda se queda sobre el borde que tocó aunque el gancho siga cayendo por detrás.
func _track_drape(body: CharacterBody3D) -> void:
	var edge := _draped(body)
	if not edge.is_empty() and _hangs(body, edge.position.y):
		_snag = edge


## Si la cuerda quedó sobre un borde, trae el gancho hasta él.
func _pull_back(body: CharacterBody3D) -> bool:
	if _snag.is_empty() or not is_instance_valid(_snag.collider):
		return false
	_catch(body, _snag.collider, _snag.position, _snag.normal, true)
	state = State.DRAGGED
	return true


## El gancho da contra algo: agarra en un borde o en un techo; en lo demás, rebota.
func _strike(body: CharacterBody3D, hit: Dictionary) -> void:
	var face: Vector3 = hit.normal
	tip = hit.position + face * 0.02
	_track_drape(body)
	if _pull_back(body):
		return
	if _holds(hit.collider):
		var at: Vector3 = hit.position
		var lip := false
		if absf(face.y) < 0.15:
			var edge: Variant = _lip_above(body, hit, body.global_basis.y.length())
			if edge != null:
				at = edge
				lip = true
		if (lip or face.y < -0.7) and _hangs(body, at.y):
			_catch(body, hit.collider, at, face, lip)
			state = State.LATCHED
			return
	_speed = _speed.bounce(face) * BOUNCE
	_miss()


func release() -> void:
	state = State.NONE
	aiming = false
	_speed = Vector3.ZERO
	swinging = false
	gliding = false
	has_lip = false
	_collider = null
	_snag = {}


## Suelta con impulso. La velocidad del balanceo sigue en el aire.
func fling(body: CharacterBody3D) -> void:
	release()
	gliding = true
	body.velocity.y += RELEASE_UP


## Dónde está clavado (global).
func anchor() -> Vector3:
	return _collider.to_global(_local) if is_instance_valid(_collider) else tip


## Punto del que cuelgan las manos (global).
func pivot() -> Vector3:
	return anchor() + _standoff


static func grip(body: CharacterBody3D) -> Vector3:
	return body.global_position + Vector3.UP * GRIP_HEIGHT * body.global_basis.y.length()


func distance(body: CharacterBody3D) -> float:
	return grip(body).distance_to(pivot())


func min_length() -> float:
	return 0.02 if has_lip else MIN_LENGTH


## Ya no puede subir más.
func at_top() -> bool:
	return swinging and length <= min_length() + 0.01


## Mueve la punta. Verdadero en el paso en que golpea o se clava.
func advance(body: CharacterBody3D, delta: float) -> bool:
	if state in [State.DRAGGED, State.LATCHED] and (not is_instance_valid(_collider) or not _collider.is_inside_tree()):
		release()
		return false
	match state:
		State.LATCHED:
			tip = anchor()
		State.DRAGGED:
			tip = tip.move_toward(anchor(), DRAG_SPEED * delta)
			if tip.is_equal_approx(anchor()):
				state = State.LATCHED
				return true
		State.THROWN:
			return _fly(body, delta)
		State.MISSED:
			_miss_left -= delta
			if _miss_left <= 0.0:
				state = State.RECALLED
			return _fly(body, delta)
		State.RECALLED:
			var hand := launch_point(body)
			tip = tip.move_toward(hand, RECALL_SPEED * delta)
			if tip.distance_to(hand) < 0.3:
				release()
	return false


## Un paso de vuelo libre, hasta donde da la cuerda.
func _fly(body: CharacterBody3D, delta: float) -> bool:
	var gravity := body.get_gravity()
	var next := tip + _speed * delta + gravity * (0.5 * delta * delta)
	_speed += gravity * delta
	var hit := _ray(body, tip, next)
	if not hit.is_empty():
		if state == State.THROWN:
			_strike(body, hit)
			return true
		tip = hit.position + hit.normal * 0.02
		_speed = _speed.bounce(hit.normal) * BOUNCE
		return _speed.length() > 1.5
	tip = next
	_peak = maxf(_peak, tip.y)
	var hand := launch_point(body)
	var taut := hand.distance_to(tip) > RANGE
	if state == State.THROWN:
		_track_drape(body)
		if (taut or (not _snag.is_empty() and tip.y < _snag.position.y)) and _pull_back(body):
			return true
	if taut:
		# Se acabó la cuerda: el tirón lo frena y cae.
		var out := hand.direction_to(tip)
		tip = hand + out * RANGE
		_speed = _speed.slide(out) * BOUNCE if _speed.dot(out) > 0.0 else _speed
		if state == State.THROWN:
			_miss()
	return false


func begin_swing(body: CharacterBody3D) -> void:
	swinging = true
	gliding = false
	length = distance(body)


## Un paso colgado. `steer`: dirección global de WASD (0..1). `reel`: 1 sube, -1 suelta
## cuerda. Devuelve la velocidad de caída con la que llega al final del paso.
func swing(body: CharacterBody3D, delta: float, steer: Vector3, reel: float) -> float:
	var hold := pivot()
	var hand := grip(body)
	var span := hand.distance_to(hold)
	if reel > 0.0:
		# Primero se recoge la cuerda floja.
		length = maxf(min_length(), minf(length, span) - REEL_SPEED * reel * delta)
	elif reel < 0.0:
		length = minf(RANGE, length - PAY_SPEED * reel * delta)
	var out := hold.direction_to(hand)
	var taut := span >= length - 0.02
	var speed := body.velocity + body.get_gravity() * delta
	var push := steer * SWING_ACCEL
	if taut:
		# Con la cuerda tensa solo empuja lo que va a lo largo del arco.
		push = push.slide(out)
	speed = ((speed + push * delta) * exp(-DRAG * delta)).limit_length(MAX_SPEED)
	var next := hand + speed * delta
	if next.distance_to(hold) > length and not out.is_zero_approx():
		var outward := hold.direction_to(next)
		next = hold + outward * length
		if speed.dot(out) > 0.0:
			speed = speed.slide(out)
		# Girar con el arco sin frenar: proyectar la velocidad gastaría energía.
		speed = speed.slide(outward).normalized() * speed.length()
	var falling := -speed.y
	body.velocity = ((next - hand) / delta).limit_length(MAX_SPEED + REEL_SPEED)
	body.move_and_slide()
	for i in body.get_slide_collision_count():
		var wall := body.get_slide_collision(i).get_normal()
		if speed.dot(wall) < 0.0:
			speed = speed.slide(wall)
	body.velocity = speed
	# Atascado contra algo, la cuerda no sigue acumulando tirón.
	length = maxf(length, distance(body) - 0.15)
	return falling


## Vuelo tras soltarse: se corrige el rumbo sin ganar más velocidad que la de carrera.
func glide(velocity: Vector3, steer: Vector3, run_speed: float, delta: float) -> Vector3:
	var flat := velocity.slide(Vector3.UP)
	var top := maxf(flat.length(), run_speed)
	flat = (flat + steer * GLIDE_ACCEL * delta).limit_length(top)
	return Vector3(flat.x, velocity.y, flat.z)
