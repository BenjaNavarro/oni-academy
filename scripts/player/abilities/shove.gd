extends RefCounted
## Empuje: al correr, esquivar o hacer bunny hop, a quien tienes delante lo apartas a un lado en vez de
## chocar con él, y sigues tu camino. No hiere ni cansa: desequilibra, y lo manda más lejos
## cuanto más rápido vas y más Fuerza tienes. Los saltos sueltos y las volteretas no empujan.

const Catalog = preload("res://scripts/player/abilities/ability_catalog.gd")

## Corriendo o saltando, a la misma persona no se la vuelve a empujar hasta pasado esto (s). Cada
## esquiva empuja a cada uno una vez.
const REST := 0.8
## Hacia dónde sale: parte hacia delante y parte hacia el lado por el que lo pasas.
const AHEAD := 0.6
const ASIDE := 0.8
## Hueco que necesita a ese lado (m); si no lo tiene y al otro sí, sale por el otro.
const ROOM := 0.5
## Velocidad propia que cuenta como mucho: una esquiva pasa de 13 m/s.
const TOP_SPEED := 8.0
## Tope del empujón (m/s): estrellarse contra un muro cuesta postura, no sangre.
const TOP_PUSH := 7.5
## Distancia de más (m) a la que se da por hecho el contacto.
const MARGIN := 0.02
## Ya separados pero todavía yendo hacia él: hasta esta distancia (m) sigue sin chocar.
const CLEARANCE := 0.4
## Lo que dura como mucho ese pase (s). Si aún están uno dentro del otro, se separan a
## `PART_SPEED` (m/s).
const HOLD := 0.5
const PART_SPEED := 1.5
## Lo mismo al pasar por encima: desde esta distancia (m) deja de chocar.
const GLIDE := 0.6

## Empujó a `other`.
signal pushed(other: CharacterBody3D)

## A quién está apartando -> segundos que lleva. Hasta dejar de tocarse no chocan.
var _passing := {}
## A quién empujó -> segundos que le quedan de tregua.
var _resting := {}
## A quién empujó ya la esquiva en curso.
var _dashed: Array[CharacterBody3D] = []


## Antes de mover el cuerpo, con la velocidad de este paso ya decidida.
func update(body: CharacterBody3D, rank: int, delta: float) -> void:
	for other in _resting.keys():
		_resting[other] -= delta
		if _resting[other] <= 0.0 or not is_instance_valid(other):
			_resting.erase(other)
	for other in _passing.keys():
		_pass(body, other, delta)
	if not body.is_dashing:
		_dashed.clear()
	if rank <= 0 or not is_charging(body):
		return
	# A quién ya empujó: con esta misma esquiva o, corriendo, hace un momento.
	var done: Array = _dashed if body.is_dashing else _resting.keys()
	for other: Node in body.get_tree().get_nodes_in_group(&"characters"):
		if other == body or not other is CharacterBody3D or other in done or _passing.has(other) \
				or not _meets(body, other, delta):
			continue
		if other._can_lose_balance():
			_push(body, other, Catalog.values(Catalog.SHOVE, rank))
		elif other.is_getting_up:
			# Bastante tiene con levantarse: lo pasa sin empujarlo.
			_let_through(body, other)


## Corre por el suelo, encadena saltos de bunny hop o esquiva, aunque acabe de recibir un
## golpe.
static func is_charging(body: CharacterBody3D) -> bool:
	if body.is_stumbling or (body._melee.strike.is_busy() and not body._melee.charging) or body._melee.is_lunging:
		return false
	if body.is_dashing:
		return true
	if body._melee.stagger_left > 0.0 or body.is_crouching or body.is_prone or body.is_diving or body.is_air_flipping \
			or body.is_wall_running or body._standing_guard() or body._beam.active or body._push.active:
		return false
	# En el aire, en el apoyo entre dos saltos, o con el siguiente ya pedido.
	if body.is_bunny_hopping() or body._jump.sprint_pending:
		return body.get_horizontal_speed() > body.speed_base * 1.3
	return body.is_on_floor() and body.velocity.y <= 0.0 and body._sprint_requested() and body._gait_speed() > body.speed_base * 1.3


## Va hacia él y se tocarán en este paso.
func _meets(body: CharacterBody3D, other: CharacterBody3D, delta: float) -> bool:
	var gap := other.global_position - body.global_position
	if absf(gap.y) >= minf(_height(body), _height(other)) or body._slide_under_with.has(other) or other._slide_under_with.has(body):
		return false
	var away := Vector2(gap.x, gap.z)
	if Vector2(body.velocity.x, body.velocity.z).dot(away) <= 0.0:
		return false
	var closing := body.velocity - other.velocity
	var nearest := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, away, away - Vector2(closing.x, closing.z) * delta)
	return nearest.length() <= _radius(body) + _radius(other) + MARGIN


func _push(body: CharacterBody3D, other: CharacterBody3D, row: Dictionary) -> void:
	var flat := body.velocity.slide(Vector3.UP)
	var toward := flat.normalized()
	_let_through(body, other)
	_resting[other] = REST
	if body.is_dashing:
		_dashed.append(other)
	var aside := toward.cross(Vector3.UP)
	if aside.dot(other.global_position - body.global_position) < 0.0:
		aside = -aside
	if other.test_move(other.global_transform, aside * ROOM) and not other.test_move(other.global_transform, -aside * ROOM):
		aside = -aside
	var pace := flat.length()
	if body._dash.stepping:
		# El paso en guardia arranca casi parado: cuenta su ritmo medio.
		pace = maxf(pace, body.defensive_step_distance / body.defensive_step_duration)
	var strength: float = body.stats.melee_power_multiplier()
	var speed := minf(minf(pace, TOP_SPEED) * float(row.speed) * strength, TOP_PUSH)
	# Un choque entre los dos que estuviera por contarse ya no viene a cuento.
	for pair in [[body, other], [other, body]]:
		if pair[0]._collision.other == pair[1]:
			pair[0]._collision.cancel()
	other.receive_shove((toward * AHEAD + aside * ASIDE) * speed, float(row.balance) * strength)
	pushed.emit(other)


## Deja de chocar con él mientras lo pasa.
func _let_through(body: CharacterBody3D, other: CharacterBody3D) -> void:
	body.add_collision_exception_with(other)
	other.add_collision_exception_with(body)
	_passing[other] = 0.0


## Una voltereta de ataque pasa por encima de quien tenga debajo, sin apoyarse en él.
func glide_over(body: CharacterBody3D) -> void:
	for other: Node in body.get_tree().get_nodes_in_group(&"characters"):
		if other == body or not other is CharacterBody3D:
			continue
		var gap: Vector3 = (other.global_position - body.global_position).slide(Vector3.UP)
		if gap.length() >= _radius(body) + _radius(other) + GLIDE:
			continue
		if _passing.has(other):
			_passing[other] = 0.0
		else:
			_let_through(body, other)


## Hasta que termina de pasarlo no chocan. Volver a hacerlo antes lo frenaría en seco, y
## estando aún uno dentro del otro los separaría de un salto.
func _pass(body: CharacterBody3D, other: Variant, delta: float) -> void:
	if not is_instance_valid(other):
		_passing.erase(other)
		return
	_passing[other] += delta
	var gap: Vector3 = (other.global_position - body.global_position).slide(Vector3.UP)
	var apart: float = gap.length() - _radius(body) - _radius(other) - MARGIN
	if apart > 0.0:
		# Cada uno se mueve en su turno: basta con que uno de los dos vaya hacia el otro.
		var nearing: bool = body.velocity.dot(gap) > 0.0 or other.velocity.dot(gap) < 0.0
		if not nearing or apart > CLEARANCE or _passing[other] > HOLD:
			body.remove_collision_exception_with(other)
			other.remove_collision_exception_with(body)
			_passing.erase(other)
	elif _passing[other] > HOLD and not other.is_knocked_down:
		# Uno de los dos no tiene sitio: cederlo a partes iguales.
		var away := gap.normalized() if gap.length() > 0.01 else body.global_basis.x.normalized()
		other.move_and_collide(away * PART_SPEED * delta)
		body.move_and_collide(-away * PART_SPEED * delta)


static func _radius(body: CharacterBody3D) -> float:
	return float(body.collision_shape.shape.radius) * body.global_basis.x.length()


static func _height(body: CharacterBody3D) -> float:
	return float(body.collision_shape.shape.height) * body.global_basis.y.length()
