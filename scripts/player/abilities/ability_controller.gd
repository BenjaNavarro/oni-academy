extends RefCounted
## Habilidades del personaje: se eligen en la mano secundaria (off_hand.gd), sin ocuparla,
## y F lanza la elegida. Gastan concentración. Sin ninguna comprada, no hace nada.

const Catalog = preload("res://scripts/player/abilities/ability_catalog.gd")
const Effects = preload("res://scripts/player/abilities/ability_effects.gd")
const Ghost = preload("res://scripts/player/abilities/ghost.gd")
const Shove = preload("res://scripts/player/abilities/shove.gd")

## Por qué no salió la que se pidió.
enum Refusal { NONE, BUSY, CONCENTRATION, NO_TARGET, TOO_FAR }

const WORLD := 1
## Pedirla un poco antes de poder lanzarla también sirve (s).
const BUFFER := 0.3
## Altura del pecho, de donde sale y a donde llega lo que se lanza: parte de la que tiene el
## cuerpo de pie, agachado o tumbado y, derribado, metros.
const CHEST := 0.62
const LYING_CHEST := 0.3
## Cuánto puede quedar la mira del pecho del rival: metros, y por cada metro de lejanía.
const AIM_RADIUS := 0.9
const AIM_SPREAD := 0.09
## La invisibilidad no se enciende si no va a durar al menos esto (s).
const LEAST_INVISIBLE := 1.0

signal cast(id: StringName)
signal refused(why: Refusal)

## La que lanza F: la de la mano secundaria, o &"" si lleva otra cosa.
var selected: StringName:
	get:
		var id: StringName = _body._off_hand.item
		return id if id in Catalog.ACTIVE and rank(id) > 0 else &""
## Los demás te pierden de vista (ver is_hidden_from en player.gd).
var invisible := false
## Empuje al correr y esquivar.
var shove := Shove.new()

var _body: CharacterBody3D
var _ghost := Ghost.new()
var _ranks := {}
var _request_left := 0.0
## La que se pidió: si cambia antes de salir, ya no se lanza.
var _requested: StringName = &""


func setup(body: CharacterBody3D) -> void:
	_body = body


func rank(id: StringName) -> int:
	return int(_ranks.get(id, 0))


## Los valores del nivel que tiene.
func values(id: StringName) -> Dictionary:
	return Catalog.values(id, rank(id))


func set_rank(id: StringName, value: int) -> void:
	if value == rank(id):
		return
	_ranks[id] = clampi(value, 0, Catalog.MAX_RANK)
	if id == Catalog.INVISIBILITY and rank(id) == 0:
		reveal()
	if id == Catalog.TELEKINESIS:
		_body._tk.upgrade = values(id) if rank(id) > 0 else {}
	_body._off_hand.learned = owned()


## Las que puede lanzar, en el orden en que las recorre la rueda.
func owned() -> Array[StringName]:
	return Catalog.ACTIVE.filter(func(id: StringName) -> bool: return rank(id) > 0)


## F. Invisible, la misma tecla te devuelve a la vista.
func press() -> void:
	if selected == &"":
		return
	if selected == Catalog.INVISIBILITY and invisible:
		reveal()
	else:
		_requested = selected
		_request_left = BUFFER


## Olvida lo pedido y te devuelve a la vista: al caer, al reaparecer.
func cancel() -> void:
	_request_left = 0.0
	reveal()


func reveal() -> void:
	if not invisible:
		return
	invisible = false
	_ghost.stop()
	Effects.veil(_body, false)


func tick(delta: float) -> void:
	if invisible:
		# Sin conciencia, sin postura o sin concentración no se sostiene.
		if _body.is_knocked_down or not _body._spend_concentration(float(values(Catalog.INVISIBILITY).drain) * delta):
			reveal()
		else:
			_ghost.cover()
	if _request_left <= 0.0:
		return
	if selected != _requested:
		_request_left = 0.0
		return
	var why := _try_cast(_requested)
	_request_left -= delta
	if why == Refusal.NONE:
		_request_left = 0.0
	elif why == Refusal.CONCENTRATION or _request_left <= 0.0:
		_request_left = 0.0
		refused.emit(why)


## Concentración que hay que tener para lanzarla.
func needed(id: StringName) -> float:
	var cost := float(Catalog.COSTS[id])
	return cost + float(values(id).drain) * LEAST_INVISIBLE if id == Catalog.INVISIBILITY else cost


## La elegida se lanza a un rival, así que hace falta mira.
func is_aimed() -> bool:
	return selected in [Catalog.LIGHTNING, Catalog.MIND_TRICK]


## El rival al que iría la elegida si saliera ahora, o null.
func aimed_target() -> CharacterBody3D:
	return _aimed_within(float(values(selected).range)) if is_aimed() else null


## A quién mira de los que están a menos de `reach` metros.
func _aimed_within(reach: float) -> CharacterBody3D:
	if _body.orbit_camera_active:
		return null
	var eyes: Vector3 = _body.player_camera.global_position
	var look: Vector3 = -_body.player_camera.global_basis.z.normalized()
	var from := chest_of(_body)
	var best: CharacterBody3D
	var best_miss := INF
	for other: Node in _body.get_tree().get_nodes_in_group(&"characters"):
		if other == _body or not other is CharacterBody3D or not _affects(other):
			continue
		var center := chest_of(other)
		if from.distance_to(center) > reach or (center - from).dot(look) <= 0.0:
			continue
		var depth := maxf(0.0, (center - eyes).dot(look))
		var miss := (eyes + look * depth).distance_to(center)
		if miss < best_miss and miss < maxf(AIM_RADIUS, depth * AIM_SPREAD) and _clear(from, center):
			best = other
			best_miss = miss
	return best


## Pecho de un personaje (global).
static func chest_of(body: CharacterBody3D) -> Vector3:
	var height: float = LYING_CHEST if body.is_knocked_down else float(body.collision_shape.shape.height) * CHEST
	return body.global_position + Vector3.UP * height


func _affects(other: CharacterBody3D) -> bool:
	if not other.vitality.is_conscious():
		return false
	return selected != Catalog.MIND_TRICK or other.can_be_dazed()


func _try_cast(id: StringName) -> Refusal:
	if not _can_cast():
		return Refusal.BUSY
	if _body.concentration < needed(id):
		return Refusal.CONCENTRATION
	var target := aimed_target()
	if is_aimed() and target == null:
		return Refusal.NO_TARGET if _aimed_within(INF) == null else Refusal.TOO_FAR
	if not _body._spend_concentration(float(Catalog.COSTS[id])):
		return Refusal.CONCENTRATION
	match id:
		Catalog.LIGHTNING:
			_strike(target)
		Catalog.MIND_TRICK:
			reveal()
			target.receive_daze(float(values(id).time))
			Effects.daze(target)
			_body._weapons.shot_landed.emit(target)
		Catalog.INVISIBILITY:
			invisible = true
			_ghost.start(_body)
			Effects.veil(_body, true)
	_body._off_hand.start_throw()
	cast.emit(id)
	return Refusal.NONE


## Con las manos libres para el gesto y sin otra cosa entre ellas.
func _can_cast() -> bool:
	return _body._can_handle_weapons() and not _body.inventory_open and not _body._push.active \
		and not (_body._off_hand.busy or _body._tk.held or _body._weapons.switching or _body._weapons.throw_charge >= 0.0 \
			or _body.is_reloading() or _body._melee.is_busy or _body.is_charging)


## El rayo alcanza al primero y salta a los que tenga cerca, cada vez con menos fuerza.
func _strike(target: CharacterBody3D) -> void:
	reveal()
	var row := values(Catalog.LIGHTNING)
	var struck: Array[CharacterBody3D] = [target]
	while struck.size() <= int(row.jumps):
		var near := _nearest_to(struck)
		if near == null:
			break
		struck.append(near)
	var path := PackedVector3Array([_body.to_global(_body._weapons.pose.chest()) - _body.global_basis.z.normalized() * 0.45])
	for other in struck:
		path.append(chest_of(other))
	Effects.lightning(_body, path)
	var force := 1.0
	for i in struck.size():
		struck[i].receive_spell(path[i].direction_to(path[i + 1]), float(row.damage) * force, float(row.posture) * force)
		_body._weapons.shot_landed.emit(struck[i])
		force *= Catalog.JUMP_FACTOR


## A quién salta el rayo desde el último alcanzado.
func _nearest_to(struck: Array[CharacterBody3D]) -> CharacterBody3D:
	var from := chest_of(struck.back())
	var best: CharacterBody3D
	var best_distance := Catalog.JUMP_RADIUS
	for other: Node in _body.get_tree().get_nodes_in_group(&"characters"):
		if other == _body or not other is CharacterBody3D or other in struck or not other.vitality.is_conscious():
			continue
		var distance := from.distance_to(chest_of(other))
		if distance < best_distance and _clear(from, chest_of(other)):
			best = other
			best_distance = distance
	return best


## Los cuerpos no lo tapan; el escenario y las cajas, sí.
func _clear(from: Vector3, to: Vector3) -> bool:
	var bodies: Array[RID] = []
	for other: Node in _body.get_tree().get_nodes_in_group(&"characters"):
		if other is CollisionObject3D:
			bodies.append(other.get_rid())
	return _body.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, to, WORLD, bodies)).is_empty()
