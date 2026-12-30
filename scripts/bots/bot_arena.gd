extends Node3D
## Mapa de combate con bots: todos contra todos. Empiezan a puños y patadas y las armas
## cuerpo a cuerpo están en el suelo; vuelven a aparecer al rato de recogerlas. Calcula la
## malla de navegación al empezar (así se puede mover cualquier pieza del mapa en el
## editor), crea los bots, reparte los turnos de ataque, lleva el marcador y hace
## reaparecer a quien cae.

const Character = preload("res://scenes/player.tscn")
const Look = preload("res://scripts/character/character_look.gd")
const Catalog = preload("res://scripts/bots/bot_catalog.gd")
const Brain = preload("res://scripts/bots/bot_brain.gd")
const BotKeys = preload("res://scripts/bots/bot_input.gd")
const MeleeBrain = preload("res://scripts/bots/melee_brain.gd")
const Pickup = preload("res://scripts/shooter/shooter_pickup.gd")
const FloorItems = preload("res://scripts/shooter/shooter_catalog.gd")
const Spoils = preload("res://scripts/bots/spoils.gd")
const Progress = preload("res://scripts/progression/arena_progress.gd")
const UpgradePanel = preload("res://scripts/progression/upgrade_panel.gd")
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
## Lo que tarda en salir el menú de mejoras desde que caes (s): antes se te ve caer.
const UPGRADE_DELAY := 1.2
## Segundos entre que alguien gana y empieza la siguiente partida.
const RESTART_TIME := 8.0

signal score_changed
signal player_defeated
## El jugador recogió algo del suelo.
signal picked_up(text: String, color: Color)

@export_range(1, 8) var bot_count := 5
@export var difficulty: Catalog.Level = Catalog.Level.NORMAL
## Cada uno pelea contra todos los demás. Sin marcar, todos los bots van a por ti.
@export var free_for_all := true
## Con modo ogro, los demás son un solo bando contra él (y `free_for_all` es falso).
var ogre: CharacterBody3D
## Dos bandos (scripts/arena/teams.gd), o null.
var teams: Node3D
## Gana el primero que llega a estos derribos y empieza otra partida.
@export_range(1, 99) var frag_limit := 30
## Armas cuerpo a cuerpo en el suelo (los nodos de Pickups). Sin marcar, solo puños y
## patadas. No cuenta con `armed`.
@export var floor_weapons := true
## Con armas: tú llevas las del Player y cada bot, las de su tipo. Sin marcar, todos
## empiezan con el inventario vacío.
@export var armed := false
## Con armas, orden en que se reparten los tipos de bot; se repite si hay más bots.
@export var roster: Array[Catalog.Kind] = [Catalog.Kind.BRAWLER, Catalog.Kind.BATON, Catalog.Kind.GUNNER, Catalog.Kind.GUARD, Catalog.Kind.STAFF]
@export_range(1.0, 30.0, 0.5, "suffix:s") var bot_respawn_delay := 6.0
@export_range(1.0, 30.0, 0.5, "suffix:s") var player_respawn_delay := 4.0
## Trauma que recuperas con cada bot caído cuando todos van a por ti.
@export_range(0.0, 100.0, 1.0) var recovery_per_knockout := 20.0
## Al caer, tu marcador (derribos − caídas) da puntos para mejorar atributos y habilidades.
## Los bots mejoran sus atributos con la misma regla. Sin marcar, nadie mejora.
@export var progression := true
## Puntos con los que empiezas, para probar las mejoras.
@export_range(0, 60) var test_points := 0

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
## Puntos y mejoras de cada luchador.
var progress := Progress.new()
var winner: CharacterBody3D
var restart_left := 0.0
## Menú para gastarlos; sin `progression` no hay.
var upgrades: UpgradePanel
## Lo que se puede mejorar en este modo.
var offered: Array[StringName] = Progress.Catalog.useful(false, false)
## Todavía no se le ha ofrecido el menú por esta caída.
var _offer := false
var player_wait := 0.0
## Quién está fuera de combate -> segundos para reaparecer.
var _waiting := {}
## Brain -> segundos de turno que le quedan.
var _turns := {}
var _bodies: Array[RID] = []
## Luchador -> [último que lo golpeó, cuándo].
var _last_hits := {}
var _clock := 0.0
## Se recogen cosas del suelo y se pierden al caer.
var scavenging := false
## Las cosas del suelo están tiradas, en vez de flotar sobre una base.
var litter := false
## Segundos que dura en el suelo lo que deja un caído.
var drop_time := 20.0
## Luchador -> arma que llevaba antes de caer.
var _held := {}


func _enter_tree() -> void:
	# Antes de que el jugador y los suministros se preparen con lo que traen.
	_weaken($Player)
	scavenging = floor_weapons and not armed
	if not armed:
		$Player.starting_items = {}
		for supplies in [$SuppliesStart, $SuppliesStorehouse, $SuppliesTerrace]:
			supplies.items = {}


func _ready() -> void:
	if not scavenging:
		$Pickups.free()
	_add_fighter(player)
	for i in bot_count:
		_add_bot(i)
	player.player_camera.make_current()
	if progression:
		progress.gift(player, test_points)
		upgrades = UpgradePanel.new()
		upgrades.name = "Upgrades"
		upgrades.setup(progress, player, $Instructions, offers_for(player))
		add_child(upgrades)
	# Las líneas más largas crecen hacia la izquierda, sin salirse de la ventana.
	$Instructions/Controls.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	if armed:
		# Tras el título, las teclas que solo sirven con armas.
		var controls: Label = $Instructions/Controls
		controls.text = controls.text.insert(controls.text.find("\n"), "\n1–4 armas · 0 guardar · Tab inventario")
	elif scavenging:
		var controls: Label = $Instructions/Controls
		controls.text += "\n\nArmas en el suelo: pasa por encima\n3–7 armas · 0 puños · rueda abajo cambia\nRueda arriba: escudo, otra arma, agarre doble o telequinesis"
	if progression:
		$Instructions/Controls.text += "\n\nAl caer, derribos − caídas = puntos para mejoras\nHabilidades: rueda arriba elige, F usa"
	$Instructions/Controls.text += "\n\nPrimero a %d derribos" % frag_limit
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
	progress.add(body)
	_bodies.append(body.get_rid())
	body.vitality.state_changed.connect(_on_state_changed.bind(body))
	body._melee.hit_landed.connect(func(target: Node3D, _result: int) -> void: _note_hit(target, body))
	body._weapons.shot_landed.connect(_note_hit.bind(body))
	# Un empujón no le quita la baja a quien lo venía golpeando.
	body.abilities.shove.pushed.connect(func(other: CharacterBody3D) -> void:
		if attacker_of(other, CREDIT_TIME) == null:
			_note_hit(other, body))
	# Lanzado contra otro, el golpe que se lleva ese otro es de quien lo lanzó.
	body.struck_by.connect(func(other: CharacterBody3D) -> void:
		var by := attacker_of(other, CREDIT_TIME)
		if by and by != body:
			_note_hit(body, by))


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
	_weaken(bot)
	bot.max_vitality = _bot_vitality()
	bot.get_node("camera_mount/CameraArm/Camera3D").current = false
	var keys := BotKeys.new()
	keys.name = "BotInput"
	bot.add_child(keys)
	bot.movement_input = keys
	_assign_side(bot, index)
	var place := _free_spawn(bot)
	bot.position = place
	bot.rotation.y = _yaw_to_center(place)
	_prepare_bot(bot)
	if bot.is_ogre:
		look = Catalog.Ogre.JUGGERNAUT_LOOK if bot.is_juggernaut else Catalog.Ogre.LOOK
	else:
		bot.look = _character_of(index)
	$Bots.add_child(bot)
	# El teclado del jugador no debe llegar a los bots (panel F3, tecla K...).
	bot.set_process_input(false)
	bot.get_node("BhopDebugger").set_process_input(false)
	bot.tint(look.color)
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


# Lo que otros modos cambian de sus luchadores.
## A qué bando va, antes de elegir dónde aparece.
func _assign_side(_body: CharacterBody3D, _index: int) -> void:
	pass


## Cómo es (character_look.gd).
func _character_of(index: int) -> Dictionary:
	return Look.of(index % Look.BOTS + 1)


## Con qué valores parte. Antes de entrar en el árbol.
func _weaken(body: CharacterBody3D) -> void:
	Progress.Catalog.weaken(body)


func _bot_vitality() -> float:
	return Catalog.LEVELS[difficulty].vitality


## Antes de entrar en el árbol.
func _prepare_bot(_bot: CharacterBody3D) -> void:
	pass


func _make_brain() -> Brain:
	return MeleeBrain.new() if scavenging else Brain.new()


## Nombre y color.
func _look(index: int, data: Dictionary) -> Dictionary:
	return data if armed else Catalog.COLORS[index % Catalog.COLORS.size()]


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
			_leave_map(body)
		# Lo que le pase a quien levanta con telequinesis, también al soltarlo, es cosa suya.
		var lifted: CharacterBody3D = body._tk.character if body._tk.held else null
		if lifted:
			_note_hit(lifted, body)
	for body: CharacterBody3D in _waiting.keys():
		# Levantado con telequinesis: esperar a que lo suelten.
		if not body.is_lifted:
			_waiting[body] -= delta
		if _waiting[body] <= 0.0:
			_settle(body)
			_revive(body)
	if _offer and player_respawn_delay - float(_waiting.get(player, INF)) >= minf(UPGRADE_DELAY, player_respawn_delay * 0.5):
		_offer = false
		# Al final del paso: el menú pausa el juego, y no debe dejarlo a medias.
		_offer_upgrades.call_deferred()
	if scavenging:
		_collect_pickups()
	player_wait = maxf(0.0, _waiting.get(player, 0.0))
	if winner:
		restart_left -= delta
		if restart_left <= 0.0:
			restart()


## Se salió del mapa. Si otro lo echó, muere ahí y cuenta como cualquier caída, con su
## espera; si se salió solo, reaparece sin que cuente.
func _leave_map(body: CharacterBody3D) -> void:
	var by := attacker_of(body, CREDIT_TIME)
	if by and by != body:
		body.take_damage(0.0, body.vitality.max_vitality)
	else:
		_revive(body)


func _on_state_changed(state: int, body: CharacterBody3D) -> void:
	if state == body.vitality.State.CONSCIOUS or _waiting.has(body):
		return
	_waiting[body] = player_respawn_delay if body == player else bot_respawn_delay
	# Con muchas heridas despertaría en un momento y volvería a pelear antes de reaparecer.
	body.vitality.is_out = true
	falls[body] += 1
	if body == player:
		_offer = progression
		player_defeated.emit()
	else:
		end_turn(brain_of(body))
	if not free_for_all and teams == null and body != loner():
		loner().vitality.trauma = maxf(0.0, loner().vitality.trauma - recovery_per_knockout)
	_drop_items.call_deferred(body)
	# Un desmayo sin derribo (por ejemplo, de un disparo) también lo deja en el suelo.
	_collapse.call_deferred(body)
	# El golpe se anuncia después del daño: esperar a saber quién fue.
	_credit.call_deferred(body)


func _collect_pickups() -> void:
	# Lo que está recogido y esperando a volver ni se mira.
	var pickups := get_tree().get_nodes_in_group(Pickup.GROUP).filter(func(pickup: Pickup) -> bool: return pickup.is_available())
	for body in fighters:
		if not body.vitality.is_conscious() or body.is_knocked_down:
			continue
		_held[body] = body.chosen_weapon()
		for pickup: Pickup in pickups:
			if pickup.in_reach(body) and pickup.give(body) and body == player:
				picked_up.emit(pickup.data.name, pickup.data.color)


## Todo lo que llevaba queda en el suelo un rato: quien lo tumbó, o cualquiera que pase, se
## lo puede llevar. Con armas fijas (`armed`) solo sueltan los bots, y el jugador conserva
## las suyas.
func _drop_items(body: CharacterBody3D) -> void:
	if scavenging or body != player:
		Spoils.scatter(self, body, _held.get(body, body._knockdown_weapon), drop_time, litter, not scavenging)


## Quien reaparece pierde lo que recogió y vuelve con lo de su tipo.
func _lose_items(body: CharacterBody3D) -> void:
	for id in body.inventory.items():
		body.inventory.remove(id, body.inventory.count(id))
	for id in body.starting_items:
		body.inventory.add(id, int(body.starting_items[id]))


func _note_hit(target: Node3D, by: CharacterBody3D) -> void:
	# También se golpean cajas, y buscarlas en una lista de personajes es un error.
	if target != by and target is CharacterBody3D and target in fighters:
		_last_hits[target] = [by, _clock]


## Quién lo tumbó no se olvida hasta que reaparece: su cuerpo aún puede tumbar a otro.
func _credit(body: CharacterBody3D) -> void:
	# Con la partida decidida, el marcador queda como está.
	if winner:
		return
	var by := attacker_of(body, CREDIT_TIME)
	# Tumbar a uno de los suyos no puntúa.
	if by and are_rivals(by, body):
		knockouts[by] += 1
		for pair in [[body, by, false], [by, body, true]]:
			var brain := brain_of(pair[0])
			if brain:
				brain.remember_fall(pair[1], pair[2])
		# Su granada estalló cuando ya se le había ofrecido el menú: si le da algo, otra vez.
		if by in side_of(player) and _waiting.has(player) and progress.expected(player, score_of(player)) > progress.available(player):
			_offer = progression
	for other in fighters:
		if tally(other) >= frag_limit:
			declare_winner(other)
			break
	score_changed.emit()


func declare_winner(body: CharacterBody3D) -> void:
	winner = body
	restart_left = RESTART_TIME
	score_changed.emit()


## Lo que vale su marcador para las mejoras: a cuántos derribó menos las veces que cayó.
func score_of(body: CharacterBody3D) -> int:
	var total := 0
	for ally in _shares(body):
		total += knockouts[ally]
	return total - falls[body]


## De quiénes cobra los derribos. Contra el ogro, de todo su bando; por equipos, los suyos.
func _shares(body: CharacterBody3D) -> Array[CharacterBody3D]:
	var own: Array[CharacterBody3D] = [body]
	return own if teams else side_of(body)


## Derribos con los que se gana: los de cada uno o, si hay bandos, los de todo el suyo.
func tally(body: CharacterBody3D) -> int:
	var total := 0
	for ally in side_of(body):
		total += knockouts[ally]
	return total


## Con quiénes comparte los derribos, él incluido.
func side_of(body: CharacterBody3D) -> Array[CharacterBody3D]:
	var side: Array[CharacterBody3D] = [body]
	if ogre or teams:
		side = fighters.filter(func(other: CharacterBody3D) -> bool: return not are_rivals(body, other))
	return side


## Quien va solo cuando no es un todos contra todos.
func loner() -> CharacterBody3D:
	return ogre if ogre else player


func are_rivals(a: CharacterBody3D, b: CharacterBody3D) -> bool:
	if teams:
		return teams.are_rivals(a, b)
	return a != b and (free_for_all or (a == loner()) != (b == loner()))


## Cobra lo que vale su marcador. Aquí la baja de quien lo tumbó, y la suya si cayeron a la
## vez, ya están contadas. Los bots lo gastan en el acto.
func _settle(body: CharacterBody3D) -> void:
	if not progression:
		return
	progress.settle(body, score_of(body))
	var brain := brain_of(body)
	if brain:
		var liked: Array[StringName] = Progress.Catalog.favorites(body.look.get(&"profile", Progress.Catalog.BALANCED), offers_for(body)).filter(
			func(id: StringName) -> bool: return id not in Progress.Catalog.NOT_FOR_BOTS)
		progress.buy_profile(body, liked, _bot_upgrades(brains.find(brain)))


## En qué gastan los bots, del primero al último.
func _upgrade_order() -> Array[StringName]:
	return Progress.Catalog.BOT_MELEE


## Un ogro no aprende habilidades: solo atributos y combate. Sin blindaje que cuidar, su rama
## no le sirve.
func offers_for(body: CharacterBody3D) -> Array[StringName]:
	if not body.is_ogre:
		return offered
	return offered.filter(func(id: StringName) -> bool: return id in Progress.Catalog.ATTRIBUTES or id == &"cuerpo_a_cuerpo" or id in Progress.Catalog.COMBAT and body.is_juggernaut)


## Los bots se reparten por cuál empiezan; cada uno, siempre por la misma.
func _bot_upgrades(index: int) -> Array[StringName]:
	var allowed := offers_for(brains[index].body) if index < brains.size() else offered
	var order: Array[StringName] = _upgrade_order().filter(func(id: StringName) -> bool: return id in allowed)
	var first := posmod(index, order.size())
	return order.slice(first) + order.slice(0, first)


## Abre el menú si le alcanza para algo.
func _offer_upgrades() -> void:
	if get_tree().paused:
		_offer = true
		return
	_settle(player)
	if _can_upgrade() and progress.can_buy_any(player, offers_for(player)):
		upgrades.open(score_of(player) + falls[player], falls[player])


## Sigue en el suelo y hay alguien al teclado que pueda elegir.
func _can_upgrade() -> bool:
	# Con la partida decidida ya no hay nada que mejorar.
	return winner == null and _waiting.has(player) and player.movement_input.uses_device_input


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
	# Antes de reaparecer: respawn vuelve a sacar el arma que todavía tenga.
	if scavenging or body != player:
		_lose_items(body)
	if body == player:
		_offer = false
	if progression:
		# Entero antes de cambiarle los máximos: ni despierta a medias ni muere al bajarlos.
		body.vitality.revive()
		progress.apply(body)
	var place: Vector3 = $PlayerSpawn.global_position if body == player and not free_for_all and not ogre and not teams else _free_spawn(body)
	body.respawn(place, _yaw_to_center(place))
	var brain := brain_of(body)
	if brain:
		brain.reset()
	score_changed.emit()


## Marcador a cero, sin mejoras y todos de vuelta.
func restart() -> void:
	winner = null
	progress.reset()
	progress.gift(player, test_points)
	for body in fighters:
		_revive(body)
		knockouts[body] = 0
		falls[body] = 0
	for pickup: Pickup in get_tree().get_nodes_in_group(Pickup.GROUP):
		if pickup.dropped_ammo >= 0:
			pickup.queue_free()
		else:
			pickup.restore()
	score_changed.emit()


## Dónde puede aparecer.
func _spawn_places(_body: CharacterBody3D) -> Array[Vector3]:
	var places: Array[Vector3] = []
	for marker: Marker3D in $BotSpawns.get_children():
		places.append(marker.global_position)
	if free_for_all or ogre or teams:
		places.append($PlayerSpawn.global_position)
	return places


## El punto libre más lejos de los rivales, con algo de azar para que no se repita.
func _free_spawn(body: CharacterBody3D) -> Vector3:
	var places := _spawn_places(body)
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
		if are_rivals(body, other) and other.vitality.is_conscious():
			rivals.append(other)
	return rivals


func nearest_rival(body: CharacterBody3D) -> CharacterBody3D:
	var nearest: CharacterBody3D
	for other in rivals_of(body):
		if other.is_hidden_from(body):
			continue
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
	# Alrededor de un ogro cabe uno más.
	var room := int(Catalog.LEVELS[difficulty].attackers) + int(ogre != null and brain.target == ogre)
	if busy >= room:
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
		if brain != from and not are_rivals(brain.body, from.body) and brain.body.vitality.is_conscious() \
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
	# Lo que necesita de más para frenar con el sprint mejorado.
	var room: float = 2.4 + (pow(body.sprint_speed(), 2.0) - pow(body.speed_run, 2.0)) / 12.0
	for other in fighters:
		var gap := other.global_position - body.global_position
		if other != body and gap.length() < room and gap.normalized().dot(direction) > 0.5:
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
