extends Node3D
## Mapa de combate con bots: todos contra todos y con el inventario vacío. Calcula la
## malla de navegación al empezar (así se puede mover cualquier pieza del mapa en el
## editor), crea los bots, reparte los turnos de ataque, lleva el marcador y hace
## reaparecer a quien cae.

const Character = preload("res://scenes/player.tscn")
const Catalog = preload("res://scripts/bots/bot_catalog.gd")
const Brain = preload("res://scripts/bots/bot_brain.gd")
const BotKeys = preload("res://scripts/bots/bot_input.gd")
const WORLD := 1
## Un turno de ataque se libera solo si el bot no llega a usarlo.
const TURN_TIME := 4.0
const ALARM_RADIUS := 13.0
## Por debajo de esta altura se considera caído fuera del mapa.
const VOID_HEIGHT := -8.0
## Una caída cuenta para el último que lo golpeó, si fue hace menos de esto (s).
const CREDIT_TIME := 8.0
## Pasos de física que se espera a la malla antes de avisar de que algo va mal.
const NAVIGATION_STEPS := 180

signal score_changed
signal player_defeated

@export_range(1, 8) var bot_count := 5
@export var difficulty: Catalog.Level = Catalog.Level.NORMAL
## Cada uno pelea contra todos los demás. Sin marcar, todos los bots van a por ti.
@export var free_for_all := true
## Con armas: tú llevas las del Player y cada bot, las de su tipo. Sin marcar, todos
## tienen el inventario vacío y pelean a puños y patadas.
@export var armed := false
## Con armas, orden en que se reparten los tipos de bot; se repite si hay más bots.
@export var roster: Array[Catalog.Kind] = [Catalog.Kind.BRAWLER, Catalog.Kind.BATON, Catalog.Kind.GUNNER, Catalog.Kind.GUARD, Catalog.Kind.STAFF]
@export_range(1.0, 30.0, 0.5, "suffix:s") var bot_respawn_delay := 6.0
@export_range(1.0, 30.0, 0.5, "suffix:s") var player_respawn_delay := 4.0
## Trauma que recuperas con cada bot caído cuando todos van a por ti.
@export_range(0.0, 100.0, 1.0) var recovery_per_knockout := 20.0

@onready var player: CharacterBody3D = $Player
@onready var _region: NavigationRegion3D = $Navigation

## La malla está lista y los bots pueden moverse.
var is_ready := false
## Jugador y bots, en orden de aparición.
var fighters: Array[CharacterBody3D] = []
var brains: Array[Brain] = []
## Luchador -> rivales que ha derribado y veces que ha caído.
var knockouts := {}
var falls := {}
var player_wait := 0.0
## Quién está fuera de combate -> segundos para reaparecer.
var _waiting := {}
## Brain -> segundos de turno que le quedan.
var _turns := {}
var _bodies: Array[RID] = []
## Luchador -> [último que lo golpeó, cuándo].
var _last_hits := {}
var _clock := 0.0


func _enter_tree() -> void:
	# Antes de que el jugador y los suministros se preparen con lo que traen.
	if not armed:
		$Player.starting_items = {}
		for supplies in [$SuppliesStart, $SuppliesStorehouse, $SuppliesTerrace]:
			supplies.items = {}


func _ready() -> void:
	_add_fighter(player)
	for i in bot_count:
		_add_bot(i)
	player.player_camera.make_current()
	if armed:
		# Tras el título, las teclas que solo sirven con armas.
		var controls: Label = $Instructions/Controls
		controls.text = controls.text.insert(controls.text.find("\n"), "\n1–4 armas · 0 guardar · Tab inventario")
	_prepare_navigation()


func _prepare_navigation() -> void:
	# Por defecto el servidor procesa los cambios en otro hilo, y si la malla llega
	# mientras prepara la región todavía vacía, la descarta y nadie encuentra camino.
	# Pasa al abrir el mapa directamente: el primer cuadro da varios pasos seguidos.
	var map := get_world_3d().navigation_map
	NavigationServer3D.map_set_use_async_iterations(map, false)
	NavigationServer3D.region_set_use_async_iterations(_region.get_rid(), false)
	# Las piezas CSG crean su colisión al final del primer cuadro.
	await get_tree().physics_frame
	await get_tree().physics_frame
	var mesh := NavigationMesh.new()
	mesh.agent_height = 2.0
	# El cilindro del personaje mide 0,5 m de radio; el resto es holgura en las esquinas.
	mesh.agent_radius = 0.75
	mesh.agent_max_climb = 0.25
	mesh.agent_max_slope = 40.0
	NavigationServer3D.bake_from_source_geometry_data(mesh, _walkable_geometry())
	_region.navigation_mesh = mesh
	# El servidor incorpora la malla al mapa en uno de los pasos siguientes.
	for i in NAVIGATION_STEPS:
		await get_tree().physics_frame
		if NavigationServer3D.map_get_iteration_id(map) > 0 \
				and NavigationServer3D.map_get_closest_point_owner(map, $PlayerSpawn.global_position).is_valid():
			is_ready = true
			return
	push_error("El mapa se quedó sin malla de navegación: los bots no pueden moverse.")


## Las caras de todo lo que choca en el mapa: piezas CSG y cajas de cuerpos estáticos
## (la escalera, con su rampa invisible).
func _walkable_geometry() -> NavigationMeshSourceGeometryData3D:
	var data := NavigationMeshSourceGeometryData3D.new()
	var to_region := _region.global_transform.affine_inverse()
	for node: Node3D in _region.find_children("*", "Node3D", true, false):
		var at := to_region * node.global_transform
		if node is CSGShape3D and node.use_collision:
			data.add_faces(node.bake_collision_shape().get_faces(), at)
		elif node is CollisionShape3D and node.shape is BoxShape3D and node.get_parent() is StaticBody3D:
			var box := BoxMesh.new()
			box.size = node.shape.size
			data.add_faces(box.get_faces(), at)
	return data


func _add_fighter(body: CharacterBody3D) -> void:
	fighters.append(body)
	knockouts[body] = 0
	falls[body] = 0
	_bodies.append(body.get_rid())
	body.vitality.state_changed.connect(_on_state_changed.bind(body))
	body._melee.hit_landed.connect(func(target: Node3D, _result: int) -> void: _note_hit(target, body))
	body._weapons.shot_landed.connect(_note_hit.bind(body))


func _add_bot(index: int) -> void:
	var kind := Catalog.Kind.BRAWLER
	if armed:
		kind = roster[index % roster.size()] if not roster.is_empty() else index % Catalog.KINDS.size() as Catalog.Kind
	var data: Dictionary = Catalog.KINDS[kind]
	# Sin armas todos pelean igual: se distinguen por el color.
	var look: Dictionary = _look(index, data)
	var bot: CharacterBody3D = Character.instantiate()
	bot.name = "Bot%d" % (index + 1)
	bot.scale = Vector3.ONE
	bot.starting_items = data.items
	bot.max_vitality = _bot_vitality()
	bot.get_node("camera_mount/CameraArm/Camera3D").current = false
	var keys := BotKeys.new()
	keys.name = "BotInput"
	bot.add_child(keys)
	bot.movement_input = keys
	var place := _free_spawn(bot)
	bot.position = place
	bot.rotation.y = _yaw_to_center(place)
	_prepare_bot(bot)
	$Bots.add_child(bot)
	# El teclado del jugador no debe llegar a los bots (panel F3, tecla K...).
	bot.set_process_input(false)
	bot.get_node("BhopDebugger").set_process_input(false)
	paint(bot, look.color)
	_add_fighter(bot)
	var brain := _make_brain()
	brain.name = "Brain"
	brain.setup(bot, keys, self, kind, difficulty)
	var twins := brains.filter(func(other: Brain) -> bool: return other.label.begins_with(look.name)).size()
	brain.label = look.name if twins == 0 else "%s %d" % [look.name, twins + 1]
	brain.color = look.color
	bot.add_child(brain)
	brains.append(brain)
	brain.reset()


# Lo que otros modos cambian de sus bots.
func _bot_vitality() -> float:
	return Catalog.LEVELS[difficulty].vitality


## Antes de entrar en el árbol.
func _prepare_bot(_bot: CharacterBody3D) -> void:
	pass


func _make_brain() -> Brain:
	return Brain.new()


## Nombre y color.
func _look(index: int, data: Dictionary) -> Dictionary:
	return data if armed else Catalog.COLORS[index % Catalog.COLORS.size()]


## Para reconocerlos de lejos.
static func paint(bot: Node, color: Color) -> void:
	for part in [["Beta_Surface", color], ["Beta_Joints", color.darkened(0.55)]]:
		var mesh := bot.get_node("visuals/mixamo_base/Armature/Skeleton3D/" + part[0]) as MeshInstance3D
		var material := mesh.get_active_material(0).duplicate() as StandardMaterial3D
		material.albedo_color = part[1]
		mesh.set_surface_override_material(0, material)


func brain_of(body: Node) -> Brain:
	return body.get_node_or_null(^"Brain") as Brain


# =============================================================================
# CAÍDAS Y REAPARICIÓN
# =============================================================================

func _physics_process(delta: float) -> void:
	_clock += delta
	for brain in _turns.keys():
		_turns[brain] -= delta
		if _turns[brain] <= 0.0:
			_turns.erase(brain)
	for body in fighters:
		if body.global_position.y < VOID_HEIGHT and not _waiting.has(body):
			_revive(body)
		# Solo el jugador usa telequinesis: lo que pase al soltarlo es cosa suya.
		if body.is_lifted and body != player:
			_note_hit(body, player)
	for body: CharacterBody3D in _waiting.keys():
		# Levantado con telequinesis: esperar a que lo suelten.
		if not body.is_lifted:
			_waiting[body] -= delta
		if _waiting[body] <= 0.0:
			_revive(body)
	player_wait = maxf(0.0, _waiting.get(player, 0.0))


func _on_state_changed(state: int, body: CharacterBody3D) -> void:
	if state == body.vitality.State.CONSCIOUS or _waiting.has(body):
		return
	_waiting[body] = player_respawn_delay if body == player else bot_respawn_delay
	falls[body] += 1
	if body == player:
		player_defeated.emit()
	else:
		end_turn(brain_of(body))
		if not free_for_all:
			player.vitality.trauma = maxf(0.0, player.vitality.trauma - recovery_per_knockout)
	# Un desmayo sin derribo (por ejemplo, de un disparo) también lo deja en el suelo.
	_collapse.call_deferred(body)
	# El golpe se anuncia después del daño: esperar a saber quién fue.
	_credit.call_deferred(body)


func _note_hit(target: Node3D, by: CharacterBody3D) -> void:
	if target != by and target in fighters:
		_last_hits[target] = [by, _clock]


func _credit(body: CharacterBody3D) -> void:
	var by := attacker_of(body, CREDIT_TIME)
	if by:
		knockouts[by] += 1
	_last_hits.erase(body)
	score_changed.emit()


## Luchadores del primero al último: más derribos y, a igualdad, menos caídas.
func ranking() -> Array[CharacterBody3D]:
	var order := fighters.duplicate()
	order.sort_custom(func(a: CharacterBody3D, b: CharacterBody3D) -> bool:
		if knockouts[a] != knockouts[b]:
			return knockouts[a] > knockouts[b]
		if falls[a] != falls[b]:
			return falls[a] < falls[b]
		return fighters.find(a) < fighters.find(b))
	return order


func _collapse(body: CharacterBody3D) -> void:
	if not body.vitality.is_conscious() and not body.vitality.is_dead() and not body.is_knocked_down:
		body.knock_down(Vector3.ZERO)


func _revive(body: CharacterBody3D) -> void:
	_waiting.erase(body)
	_last_hits.erase(body)
	var place: Vector3 = $PlayerSpawn.global_position if body == player and not free_for_all else _free_spawn(body)
	body.respawn(place, _yaw_to_center(place))
	var brain := brain_of(body)
	if brain:
		brain.reset()
	score_changed.emit()


## El punto libre más lejos de los rivales, con algo de azar para que no se repita.
func _free_spawn(body: CharacterBody3D) -> Vector3:
	var places: Array[Vector3] = []
	for marker: Marker3D in $BotSpawns.get_children():
		places.append(marker.global_position)
	if free_for_all:
		places.append($PlayerSpawn.global_position)
	var rivals := rivals_of(body)
	var best := places[0]
	var best_score := -INF
	for place in places:
		var nearest := 25.0
		for rival in rivals:
			nearest = minf(nearest, place.distance_to(rival.global_position))
		var score := nearest + randf() * 8.0
		for other in fighters:
			if other != body and other.global_position.distance_to(place) < 2.5:
				score -= 100.0
		if score > best_score:
			best_score = score
			best = place
	return best


func _yaw_to_center(place: Vector3) -> float:
	var toward := global_position - place
	return atan2(-toward.x, -toward.z)


# =============================================================================
# LO QUE CONSULTAN LOS BOTS
# =============================================================================

func rivals_of(body: CharacterBody3D) -> Array[CharacterBody3D]:
	var rivals: Array[CharacterBody3D] = []
	for other in fighters:
		if other != body and (free_for_all or (other == player) != (body == player)) and other.vitality.is_conscious():
			rivals.append(other)
	return rivals


func nearest_rival(body: CharacterBody3D) -> CharacterBody3D:
	var nearest: CharacterBody3D
	for other in rivals_of(body):
		if nearest == null or body.global_position.distance_squared_to(other.global_position) < body.global_position.distance_squared_to(nearest.global_position):
			nearest = other
	return nearest


## Quien lo golpeó hace menos de `within` segundos, o null.
func attacker_of(body: CharacterBody3D, within: float) -> CharacterBody3D:
	var hit: Array = _last_hits.get(body, [])
	return hit[0] if not hit.is_empty() and _clock - float(hit[1]) <= within else null


## Pide turno para golpear a su rival. Limita cuántos atacan a la vez al mismo.
func take_turn(brain: Brain) -> bool:
	if _turns.has(brain):
		return true
	var busy := 0
	for other: Brain in _turns:
		if other.target == brain.target:
			busy += 1
	if busy >= int(Catalog.LEVELS[difficulty].attackers):
		return false
	_turns[brain] = TURN_TIME
	return true


func has_turn(brain: Brain) -> bool:
	return _turns.has(brain)


func end_turn(brain: Brain) -> void:
	_turns.erase(brain)


## Avisa a los compañeros cercanos de dónde está el rival.
func raise_alarm(from: Brain, place: Vector3) -> void:
	if free_for_all:
		return
	for brain in brains:
		if brain != from and brain.body.vitality.is_conscious() \
				and brain.body.global_position.distance_to(from.body.global_position) < ALARM_RADIUS:
			brain.investigate(place)


## Los cuerpos no tapan la vista; el escenario y las cajas, sí.
func clear_view(from: Vector3, to: Vector3) -> bool:
	return get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, to, WORLD, _bodies)).is_empty()


## Línea de tiro desde el pecho: lo primero que toca debe ser el rival.
func clear_shot(shooter: CharacterBody3D, target: CharacterBody3D, point: Vector3) -> bool:
	var chest := shooter.global_position + Vector3.UP * 1.35
	var hit := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(chest, point, WORLD, [shooter.get_rid()]))
	return hit.is_empty() or hit.collider == target


func someone_ahead(body: CharacterBody3D, direction: Vector3) -> bool:
	for other in fighters:
		var gap := other.global_position - body.global_position
		if other != body and gap.length() < 2.4 and gap.normalized().dot(direction) > 0.5:
			return true
	return false


func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(get_world_3d().navigation_map, from, to, true)


func is_walkable(place: Vector3) -> bool:
	var nearest := NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, place)
	return Vector2(nearest.x - place.x, nearest.z - place.z).length() < 0.3 and absf(nearest.y - place.y) < 0.9


## Un punto de ronda al azar que no sea el destino de otro bot.
func patrol_point(brain: Brain) -> Vector3:
	var options: Array[Vector3] = []
	for marker: Marker3D in $PatrolPoints.get_children():
		var place := marker.global_position
		var taken := brains.any(func(other: Brain) -> bool: return other != brain and other._goal.is_equal_approx(place))
		if not taken and brain.body.global_position.distance_to(place) > 4.0:
			options.append(place)
	return options.pick_random() if not options.is_empty() else brain.body.global_position
