extends Node3D
## Modo «Último en pie» de la arena configurable: una vida por cabeza, la zona que se cierra
## y, cuando caes tú, una cámara que sigue a los que quedan. La arena (configured_arena.gd)
## avisa de cada caída; aquí se decide quién gana.

const Zone = preload("res://scripts/arena/safe_zone.gd")
## Lo que se ve al caído antes de retirarlo (s).
const BODY_TIME := 6.0
## Lo que se espera para dar la partida por acabada: dos pueden caer casi a la vez (s).
const VERDICT_TIME := 0.6
## Lo que se ve tu caída antes de pasar a mirar a otro (s).
const OWN_FALL_TIME := 2.5
## Cámara de espectador: distancia, altura (m) y giro del ratón.
const VIEW_DISTANCE := 4.6
const VIEW_HEIGHT := 1.7
const VIEW_TURN := 0.004
## Dónde se dejan los retirados: lejos de todo lo que mira posiciones.
const AWAY := Vector3(0, -200, 0)

var arena: Node3D
var zone := Zone.new()
var camera := Camera3D.new()
## Los caídos, del primero al último.
var fallen: Array[CharacterBody3D] = []
## A quién se está mirando; null mientras juegas.
var watched: CharacterBody3D

## Caído -> segundos para retirarlo.
var _bodies := {}
var _verdict_left := VERDICT_TIME
var _own_fall_left := 0.0
var _turn := Vector2(0.0, -0.25)


func setup(owner_arena: Node3D) -> void:
	arena = owner_arena
	name = "LastStanding"
	add_child(zone)
	camera.far = 400.0
	add_child(camera)


## Con todos en su sitio y la malla lista.
func begin() -> void:
	zone.begin(_map_radius(), func(place: Vector3) -> Vector3:
		return NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, place))


## Devuelve los cuerpos al juego. Antes de que la arena los haga reaparecer.
func clear() -> void:
	for body: CharacterBody3D in fallen:
		body.visible = true
		body.process_mode = Node.PROCESS_MODE_INHERIT
	fallen.clear()
	_bodies.clear()
	_verdict_left = VERDICT_TIME
	watched = null
	_show_panels(true)
	arena.player.player_camera.make_current()


func alive() -> Array[CharacterBody3D]:
	return arena.fighters.filter(func(body: CharacterBody3D) -> bool: return body not in fallen)


## Puesto en el que quedó: 1 es quien ganó.
func place_of(body: CharacterBody3D) -> int:
	return arena.fighters.size() - fallen.find(body) if body in fallen else 1


func eliminate(body: CharacterBody3D) -> void:
	if body in fallen:
		return
	fallen.append(body)
	_bodies[body] = BODY_TIME
	if body == arena.player:
		_own_fall_left = OWN_FALL_TIME


## Del primero al último: quien sigue en pie y, después, quien más aguantó.
func ranking() -> Array[CharacterBody3D]:
	var order := alive()
	order.sort_custom(func(a: CharacterBody3D, b: CharacterBody3D) -> bool:
		if arena.knockouts[a] != arena.knockouts[b]:
			return arena.knockouts[a] > arena.knockouts[b]
		return arena.fighters.find(a) < arena.fighters.find(b))
	var out := fallen.duplicate()
	out.reverse()
	order.append_array(out)
	return order


func _physics_process(delta: float) -> void:
	if not arena.is_ready:
		return
	for body: CharacterBody3D in _bodies.keys():
		_bodies[body] -= delta
		# Alguien puede estar usándolo de proyectil.
		if _bodies[body] <= 0.0 and not body.is_lifted and (body != arena.player or watched):
			_retire(body)
	if watched == null and arena.player in fallen:
		_own_fall_left -= delta
		if _own_fall_left <= 0.0:
			_watch(arena.attacker_of(arena.player, INF))
	elif watched in fallen and arena.winner == null and _bodies.get(watched, 0.0) < BODY_TIME - OWN_FALL_TIME:
		_watch(arena.attacker_of(watched, INF))
	if arena.winner:
		return
	zone.tick(delta)
	for body in alive():
		if zone.margin(body.global_position) < 0.0:
			_burn(body, zone.damage * delta)
	_judge(delta)


## Lo que quita estar fuera. No es un golpe: el bot no debe buscar a quién culpar.
func _burn(body: CharacterBody3D, amount: float) -> void:
	body.take_damage(0.0, amount)
	var brain = arena.brain_of(body)
	if brain:
		brain._last_health = minf(brain._last_health, body.vitality.available())


func _judge(delta: float) -> void:
	var standing := alive()
	var over := standing.size() <= 1
	if not arena.free_for_all:
		# Se acaba cuando cae el que va solo o cuando no queda nadie del otro bando.
		over = over or arena.loner() in fallen
	if not over:
		_verdict_left = VERDICT_TIME
		return
	_verdict_left -= delta
	if _verdict_left <= 0.0:
		# Si cayeron todos, gana el último en hacerlo.
		arena.declare_winner(ranking()[0])


func _retire(body: CharacterBody3D) -> void:
	_bodies.erase(body)
	body._grapple.release()
	body._ragdoll.stop()
	body.visible = false
	body.process_mode = Node.PROCESS_MODE_DISABLED
	body.global_position = AWAY


## Lo más lejos del centro que se puede estar de pie.
func _map_radius() -> float:
	var far := 0.0
	for vertex in arena._region.navigation_mesh.get_vertices():
		far = maxf(far, Vector2(vertex.x, vertex.z).length())
	return far + 1.0


# =============================================================================
# LO QUE CONSULTAN LOS BOTS
# =============================================================================

## Un punto al que ir dentro de la zona que va a quedar.
func shelter(from: Vector3) -> Vector3:
	var options := _shelters(from)
	return options.pick_random() if not options.is_empty() else _spot_inside(from.y)


## El que menos se tarda en alcanzar: uno arriba de la pagoda puede obligar a salir de la
## zona para subir a él.
func nearest_shelter(from: Vector3) -> Vector3:
	var options := _shelters(from)
	options.shuffle()
	options.resize(mini(options.size(), 4))
	for i in 2:
		options.append(_spot_inside(from.y))
	var best := options[0]
	var shortest := INF
	for place in options:
		var path: PackedVector3Array = arena.find_path(from, place)
		var length := 0.0 if not path.is_empty() else INF
		for i in range(1, path.size()):
			length += path[i - 1].distance_to(path[i])
		if length < shortest:
			shortest = length
			best = place
	return best


func _shelters(from: Vector3) -> Array[Vector3]:
	var options: Array[Vector3] = []
	for marker: Marker3D in arena.get_node(^"PatrolPoints").get_children():
		if zone.next_margin(marker.global_position) > minf(3.0, zone.next_radius * 0.5) and marker.global_position.distance_to(from) > 4.0:
			options.append(marker.global_position)
	return options


func _spot_inside(height: float) -> Vector3:
	var place := zone.next_center + Vector2.from_angle(randf() * TAU) * zone.next_radius * 0.7 * sqrt(randf())
	return NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, Vector3(place.x, height, place.y))


# =============================================================================
# MIRAR A LOS DEMÁS
# =============================================================================

## Pasa a mirar a `body` o, si no puede ser, al primero que siga en pie.
func _watch(body: CharacterBody3D) -> void:
	var standing := alive()
	if standing.is_empty():
		return
	watched = body if body in standing else standing[0]
	_turn.x = watched.rotation.y
	_show_panels(false)
	camera.make_current()
	_place_camera()


## Tu estado y tus manos no dicen nada mientras miras a otro.
func _show_panels(shown: bool) -> void:
	for panel in ["StatusPanel", "ThrowHint", "InventoryPanel", "InventoryMenu"]:
		var node := arena.get_node_or_null("Instructions/" + panel) as CanvasItem
		if node:
			node.visible = shown
	# Quien enseña la lista de teclas es este panel.
	arena.get_node(^"Instructions/ThrowHint").show_controls = shown


func _unhandled_input(event: InputEvent) -> void:
	if watched == null:
		return
	if event is InputEventMouseMotion:
		_turn.x -= event.relative.x * VIEW_TURN
		_turn.y = clampf(_turn.y - event.relative.y * VIEW_TURN, -1.2, 0.6)
	elif event.is_action_pressed(&"attack"):
		var standing := alive()
		if not standing.is_empty():
			_watch(standing[(standing.find(watched) + 1) % standing.size()])
	elif event.is_action_pressed(&"jump") and not event.is_echo():
		arena.restart.call_deferred()


func _process(_delta: float) -> void:
	if watched and _bodies.has(watched) or watched in alive():
		_place_camera()


func _place_camera() -> void:
	var focus := watched.global_position + Vector3.UP * VIEW_HEIGHT
	var back := Basis.from_euler(Vector3(_turn.y, _turn.x, 0.0)).z
	var place := focus + back * VIEW_DISTANCE
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(focus, place, arena.WORLD, arena._bodies))
	if not hit.is_empty():
		place = hit.position - back * 0.2
	camera.look_at_from_position(place, focus)
