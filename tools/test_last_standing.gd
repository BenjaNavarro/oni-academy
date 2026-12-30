extends SceneTree
## godot --headless --fixed-fps 60 --script tools/test_last_standing.gd [-- seccion ...]
## Último en pie: la zona, una sola vida, quién gana, la cámara de espectador, los bots que
## escapan de la zona y una partida entera. También los mapas verticales: que se llegue a
## todo y que los bots bajen de un piso a otro dejándose caer.
## Secciones: menu, zona, vidas, final, bots, partida, alturas.

const Rules = preload("res://scripts/arena/arena_rules.gd")
const Zone = preload("res://scripts/arena/safe_zone.gd")
const Keys = preload("res://scripts/bots/bot_input.gd")
const Pickup = preload("res://scripts/shooter/shooter_pickup.gd")

var failures := 0
var checks := 0
var arena
var player
var survival


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(int(OS.get_environment("BOT_SEED")) if OS.has_environment("BOT_SEED") else 11)
	# Uno por proceso: las secciones se pueden lanzar a la vez.
	Rules.path = "user://last_test_%d.cfg" % OS.get_process_id()
	var only := OS.get_cmdline_user_args()
	for section in [["menu", _menu], ["zona", _zone], ["vidas", _lives], ["final", _endings], ["bots", _bots], ["partida", _match], ["alturas", _heights]]:
		if only.is_empty() or section[0] in only:
			await section[1].call()
	if arena:
		arena.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Rules.path))
	await process_frame
	print("Último en pie. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func until(condition: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func open(changes := {}, quiet := true) -> void:
	if arena:
		arena.free()
	Rules.current = Rules.LAST_DEFAULTS.duplicate()
	Rules.current.merge(changes, true)
	arena = load(Rules.scene()).instantiate()
	player = arena.get_node("Player")
	var keys := Keys.new()
	player.add_child(keys)
	player.movement_input = keys
	root.add_child(arena)
	survival = arena.survival
	check(await until(func() -> bool: return arena.is_ready, 5.0), "La malla queda lista")
	await frames(3)
	if quiet:
		for brain in arena.brains:
			brain.process_mode = Node.PROCESS_MODE_DISABLED
			brain.input.release_all()


func kill(body: CharacterBody3D, by: CharacterBody3D = null) -> void:
	if by:
		arena._note_hit(body, by)
	body.take_damage(0.0, 1000.0)
	await frames(3)


# =============================================================================

func _menu() -> void:
	Rules.current = Rules.DEFAULTS.duplicate()
	Rules.current.bots = 3
	Rules.save()
	Rules.use_mode(Rules.Mode.LAST)
	check(Rules.current == Rules.LAST_DEFAULTS and Rules.preset() == 0, "El modo tiene sus propias reglas")
	check(Rules.scene() == Rules.SCENES[Rules.Place.CITADEL], "Y se juega en el mapa grande")
	check(not Rules.applies(&"frags") and not Rules.applies(&"progression") and Rules.applies(&"weapons"), "Sin meta de derribos ni progresión")
	for i in Rules.LAST_PRESETS.size():
		check(Rules.preset() == i, "Combinación %s" % Rules.LAST_PRESETS[i].name)
		Rules.step_preset(1)
	Rules.current.bots = 8
	Rules.save()
	Rules.use_mode(Rules.Mode.FRAGS)
	check(Rules.current.bots == 3 and Rules.current.mode == Rules.Mode.FRAGS, "La arena conserva lo suyo")
	Rules.use_mode(Rules.Mode.LAST)
	check(Rules.current.bots == 8, "Y este modo, lo suyo")


func _zone() -> void:
	for size in [58.0, 30.0]:
		var zone := Zone.new()
		root.add_child(zone)
		zone.begin(size, func(place: Vector3) -> Vector3: return place)
		check(zone.radius == size and zone.margin(Vector3(size - 1.0, 9.0, 0.0)) > 0.0, "Empieza cubriéndolo todo, a cualquier altura")
		var steps := 0
		var inside := true
		var last := zone.radius
		var shrinks := true
		var seen := {}
		while not zone.is_closed and steps < 60 * 400:
			zone.tick(1.0 / 60.0)
			steps += 1
			seen[zone.phase] = zone.damage
			shrinks = shrinks and zone.radius <= last + 0.001
			last = zone.radius
			inside = inside and zone.center.distance_to(zone.next_center) <= zone.radius - zone.next_radius + 0.01
		check(zone.is_closed and zone.radius < 0.01, "Acaba por cerrarse del todo")
		check(shrinks and inside, "Nunca crece, y la siguiente siempre queda dentro")
		check(steps > 60 * 100 and steps < 60 * 200, "Dura entre 2 y 3 minutos (%d s con %d m)" % [steps / 60, size])
		check(seen[4] > seen[0] * 4.0, "Y cada vez quema más")
		zone.free()


func _lives() -> void:
	await open({&"bots": 3})
	check(arena.fighters.size() == 4 and survival.alive().size() == 4 and not arena.progression, "Empiezan todos y sin mejoras")
	check(get_nodes_in_group(Pickup.GROUP).size() > 60, "Hay de todo por el mapa (%d cosas)" % get_nodes_in_group(Pickup.GROUP).size())
	check(survival.zone.radius > 55.0, "La zona cubre el mapa (%.0f m)" % survival.zone.radius)
	for body in arena.fighters:
		check(survival.zone.margin(body.global_position) > 0.0, "Nadie empieza fuera")
	# Lo que se recoge no vuelve.
	var vest: Pickup
	for pickup: Pickup in get_nodes_in_group(Pickup.GROUP):
		if pickup.item == "vest":
			vest = pickup
	check(vest.give(player) and is_inf(vest.wait), "Lo que se recoge no vuelve")
	# Quedarse fuera quema; dentro, no.
	player.global_position = Vector3(36, 0.05, -8)
	survival.zone.center = Vector2(-20, 0)
	survival.zone.radius = 20.0
	survival.zone.next_center = Vector2(-20, 0)
	var bot = arena.brains[0].body
	bot.global_position = Vector3(-13, 0.05, 5)
	var before: float = player.vitality.available()
	var calm: float = bot.vitality.available()
	await frames(60)
	check(absf(before - player.vitality.available() - survival.zone.damage) < 0.2, "Fuera se pierde vida (%.1f en 1 s)" % (before - player.vitality.available()))
	check(bot.vitality.available() >= calm, "Dentro, no")
	survival.zone.radius = 90.0
	# Una baja: nadie vuelve y el cuerpo se retira.
	var killer = arena.brains[1].body
	await kill(bot, killer)
	check(survival.alive().size() == 3 and arena.knockouts[killer] == 1 and survival.place_of(bot) == 4, "Una baja cuenta y queda el cuarto")
	await frames(60 * 7)
	check(not bot.visible and not bot.vitality.is_conscious() and arena.winner == null, "No reaparece, y su cuerpo se retira")
	check(bot not in arena.rivals_of(player), "Nadie lo busca")
	# Caes tú: se sigue mirando.
	await kill(player, killer)
	check(survival.place_of(player) == 3 and arena.player_wait == 0.0, "Quedas tercero, sin cuenta atrás")
	check(await until(func() -> bool: return survival.watched == killer, 4.0) and survival.camera.current, "La cámara pasa a quien te derribó")
	var click := InputEventAction.new()
	click.action = &"attack"
	click.pressed = true
	survival._unhandled_input(click)
	check(survival.watched != killer and survival.watched in survival.alive(), "Un clic mira a otro")
	await frames(60 * 7)
	check(not player.visible and survival.watched != null, "También se retira el tuyo")
	# Espacio: otra partida.
	var again := InputEventAction.new()
	again.action = &"jump"
	again.pressed = true
	survival._unhandled_input(again)
	await frames(5)
	check(survival.alive().size() == 4 and survival.watched == null and player.player_camera.current, "Espacio empieza otra")
	for body in arena.fighters:
		check(body.visible and body.can_process() and body.vitality.is_conscious() and body.global_position.y > -5.0, "%s vuelve entero" % body.name)
		check(arena.knockouts[body] == 0, "Con el marcador a cero")
	check(vest.is_available() and survival.zone.phase == 0 and survival.zone.radius > 55.0, "Con las cosas en su sitio y la zona abierta")
	player.movement_input.move = Vector2(0, -1)
	var from: Vector3 = player.global_position
	await frames(60)
	check(player.global_position.distance_to(from) > 1.0 and player.is_on_floor(), "Y te puedes mover")


func _endings() -> void:
	await open({&"bots": 2})
	await kill(arena.brains[0].body, player)
	check(arena.winner == null, "Con dos en pie no ha terminado")
	await kill(arena.brains[1].body, player)
	check(await until(func() -> bool: return arena.winner == player, 2.0), "Gana quien queda")
	check(survival.ranking()[0] == player and arena.knockouts[player] == 2, "Y encabeza la lista")
	check(await until(func() -> bool: return arena.winner == null and survival.alive().size() == 3, arena.RESTART_TIME + 1.0), "Y empieza otra partida sola")
	# Todos a la vez: gana el último en caer.
	await frames(5)
	for body in [player, arena.brains[0].body, arena.brains[1].body]:
		body.take_damage(0.0, 1000.0)
	check(await until(func() -> bool: return arena.winner == arena.brains[1].body, 2.0), "Si caen todos, gana el último en hacerlo")
	# Los bots como equipo.
	await open({&"bots": 2, &"free_for_all": false})
	await kill(player, arena.brains[1].body)
	check(await until(func() -> bool: return arena.winner == arena.brains[1].body, 2.0), "En equipo, si caes ganan los bots")
	# Caerse al vacío elimina.
	await open({&"bots": 2, &"place": Rules.Place.GORGE})
	player.global_position = Vector3(5, -9, 5)
	await frames(5)
	check(survival.place_of(player) == 3, "Caerse al vacío elimina")
	# A derribos, el mapa grande es una arena más.
	arena.free()
	Rules.current = Rules.DEFAULTS.duplicate()
	Rules.current.merge({&"place": Rules.Place.CITADEL, &"bots": 1}, true)
	arena = load(Rules.scene()).instantiate()
	root.add_child(arena)
	check(await until(func() -> bool: return arena.is_ready, 5.0) and arena.survival == null and not arena.has_node("Instructions/ZoneMap"), "A derribos no hay zona")


## Escapan de la zona a tiempo, estén donde estén.
func _bots() -> void:
	# En equipo y contigo fuera de su alcance: un duelo los entretendría, y aquí se mide la huida.
	await open({&"bots": 4, &"weapons": Rules.Weapons.FISTS, &"free_for_all": false}, false)
	player.set_physics_process(false)
	player.global_position = Vector3(0, 60, 0)
	var zone: Zone = survival.zone
	# Fuera de golpe, cada uno en una esquina.
	zone.center = Vector2.ZERO
	zone.radius = 22.0
	zone.next_center = Vector2(4, 0)
	zone.next_radius = 12.0
	zone.time_left = 60.0
	var corners := [Vector3(-38, 0.05, -38), Vector3(38.5, 9.05, -36), Vector3(37, 0.05, -8), Vector3(-32, 6.05, -15)]
	for i in 4:
		var body = arena.brains[i].body
		body.global_position = corners[i]
		body.max_vitality = 1000.0
		body.vitality.set_max(1000.0)
	check(await until(func() -> bool:
		return arena.brains.all(func(brain) -> bool: return zone.margin(brain.body.global_position) > 0.0), 35.0), "Desde fuera, todos entran en la zona")
	for brain in arena.brains:
		if zone.margin(brain.body.global_position) <= 0.0:
			print("  fuera: ", brain.label, " ", brain.body.global_position, " estado ", brain.state)
	# Otra vez en las esquinas, dentro de la zona y con el tiempo de la primera fase: salen
	# solos antes de que los alcance.
	zone.radius = 58.0
	zone.time_left = float(Zone.PHASES[0].wait)
	for i in 4:
		arena.brains[i].body.respawn(corners[i], 0.0)
		arena.brains[i].reset()
	check(await until(func() -> bool: return zone.closing and zone.time_left < 0.5, 55.0), "Se cierra")
	for brain in arena.brains:
		check(zone.margin(brain.body.global_position) > -2.0, "%s llega antes de que se cierre (%.1f m)" % [brain.label, zone.margin(brain.body.global_position)])


## Una partida entera entre bots, con la zona más rápida para que la prueba no se eternice.
func _match() -> void:
	await open({&"bots": 7, &"difficulty": 2}, false)
	survival.zone._pace = 0.35
	survival.zone.time_left *= 0.35
	await kill(player)
	var kills := 0
	check(await until(func() -> bool: return arena.winner != null, 110.0), "La partida termina")
	for body in arena.fighters:
		kills += arena.knockouts[body]
	check(survival.alive().size() <= 1 and arena.winner != player, "Con uno en pie como mucho")
	check(kills >= 2, "Y se derriban entre ellos, no solo los quema la zona (%d derribos)" % kills)
	print("  ganó ", arena.brain_of(arena.winner).label, " en la fase ", survival.zone.phase, " con ", kills, " derribos en total")


func _heights() -> void:
	for place in [Rules.Place.PAGODA, Rules.Place.GORGE, Rules.Place.CITADEL]:
		await open({&"place": place, &"bots": 1, &"weapons": Rules.Weapons.FISTS, &"realistic": false})
		var label: String = Rules.SCENES[place].get_file()
		var home: Vector3 = arena.get_node("PlayerSpawn").global_position
		var levels := {}
		for group in ["Pickups", "BotSpawns", "PatrolPoints"]:
			for node: Node3D in arena.get_node(group).get_children():
				var goal := node.global_position
				levels[roundi(goal.y / 3.1)] = true
				for way in [[home, goal], [goal, home]]:
					var path: PackedVector3Array = arena.find_path(way[0], way[1])
					check(not path.is_empty() and path[-1].distance_to(way[1]) < 0.9, "%s: camino entre la entrada y %s/%s" % [label, group, node.name])
		check(levels.size() >= 3, "%s: se juega a %d alturas" % [label, levels.size()])
		# Un bot se deja caer por el borde en vez de dar toda la vuelta.
		var drop: NavigationLink3D = arena.get_node("Drops").get_child(0)
		var brain = arena.brains[0]
		brain.body.global_position = drop.start_position + Vector3.UP * 0.05
		brain.reset()
		await frames(5)
		var landed := false
		# Un poco más allá: a pie de muro ya se da por llegado.
		var goal := drop.end_position + (drop.end_position - drop.start_position).slide(Vector3.UP).normalized() * 1.2
		for i in 60 * 5:
			await physics_frame
			brain.input.move = Vector2.ZERO
			landed = landed or (brain.body.is_on_floor() and brain.body.global_position.y < drop.start_position.y - 1.5)
			brain._go_to(goal, false, 1.0 / 60.0)
			if landed:
				break
		check(landed and not brain.body.is_knocked_down and brain.body.vitality.wounds == 0.0, "%s: un bot baja de un salto, sin hacerse daño" % label)
