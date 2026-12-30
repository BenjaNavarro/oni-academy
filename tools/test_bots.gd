extends SceneTree
## godot --headless --fixed-fps 60 --script tools/test_bots.gd
## Mapa con bots: arranque, todos contra todos, rutas, ronda, pelea de cada tipo,
## turnos y reaparición. Con el nombre de una sección (arranque, todos, rutas, piezas,
## ronda, pelea, defensa, turnos, caidas, vista) solo se ejecuta esa:
## godot ... --script tools/test_bots.gd -- pelea
## BOT_SEED=n repite la prueba con otro azar.

const Arena = preload("res://scenes/bot_arena.tscn")
const Keys = preload("res://scripts/bots/bot_input.gd")
const Catalog = preload("res://scripts/bots/bot_catalog.gd")
const Brain = preload("res://scripts/bots/bot_brain.gd")
const Strike = preload("res://scripts/player/melee/melee_strike.gd")
const Strikes = preload("res://scripts/player/melee/melee_catalog.gd")
const Guard = preload("res://scripts/player/melee/melee_guard.gd")
const ItemPickup = preload("res://scripts/inventory/item_pickup.gd")

var failures := 0
var checks := 0
var arena
var player


func _initialize() -> void:
	var chosen := OS.get_cmdline_user_args()
	if chosen.is_empty() or "arranque" in chosen:
		# Antes del primer cuadro, igual que al abrir el mapa con F6. Crearlo más tarde
		# no sirve: con el servidor de navegación ya en marcha no aparecía el fallo.
		arena = Arena.instantiate()
		root.add_child(arena)
	_run.call_deferred()


func _run() -> void:
	seed(int(OS.get_environment("BOT_SEED")) if OS.has_environment("BOT_SEED") else 11)
	var sections := {"arranque": _startup, "todos": _everyone, "rutas": _routes, "piezas": _solids, "ronda": _patrol, "pelea": _kinds, "defensa": _defence, "turnos": _turns, "caidas": _defeats, "vista": _sight}
	var chosen := OS.get_cmdline_user_args()
	for section in sections:
		if chosen.is_empty() or section in chosen:
			await sections[section].call()
	arena.free()
	await process_frame
	print("Bots. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


## Espera a que se cumpla la condición. Devuelve false si se agota el tiempo (s).
func until(condition: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


## Un mapa nuevo con el jugador quieto y sin teclado. Los bots solo van a por él,
## salvo en `_everyone`; con `roster` llevan las armas de su tipo.
func open(count: int, roster: Array[Catalog.Kind] = [], free_for_all := false) -> void:
	if arena:
		arena.free()
	arena = Arena.instantiate()
	arena.bot_count = count
	arena.free_for_all = free_for_all
	# Las armas del suelo tienen su prueba: test_melee_arena.gd.
	arena.floor_weapons = false
	arena.armed = not roster.is_empty()
	if arena.armed:
		arena.roster = roster
	player = arena.get_node("Player")
	var keys := Keys.new()
	player.add_child(keys)
	player.movement_input = keys
	root.add_child(arena)
	check(await until(func() -> bool: return arena.is_ready, 3.0), "La malla de navegación queda lista")
	# Las peleas se comprueban sin que la carga frene las trepadas.
	for body in arena.find_children("*", "CharacterBody3D", true, false):
		if "climb_time_per_kg" in body:
			body.equipped_climb_time = 1.0
			body.climb_time_per_kg = 0.0


## Aparta al jugador de la vista de todos.
func hide_player() -> void:
	player.set_physics_process(false)
	player.global_position = Vector3(0, 60, 0)


## La escena tal cual, sin tocar ningún valor: es lo que se juega.
func _startup() -> void:
	check(arena.free_for_all and not arena.armed and arena.scavenging, "De serie: todos contra todos y con las armas en el suelo")
	check(await until(func() -> bool: return arena.is_ready, 4.0), "Al abrir el mapa, la malla queda lista")
	var start := {}
	for brain: Brain in arena.brains:
		start[brain] = brain.body.global_position
	for brain: Brain in arena.brains:
		check(await until(func() -> bool: return brain.body.global_position.distance_to(start[brain]) > 1.5, 8.0), "%s se mueve" % brain.label)


func _everyone() -> void:
	await open(5, [], true)
	var labels := {}
	for body: CharacterBody3D in arena.fighters:
		check(body.inventory.items().is_empty(), "%s empieza con el inventario vacío" % body.name)
		check(body._weapons.equipped == &"unarmed" and not body.has_shield(), "%s va con las manos vacías" % body.name)
		check(arena.rivals_of(body).size() == 5, "%s tiene de rivales a todos los demás" % body.name)
		for other: CharacterBody3D in arena.fighters:
			check(other == body or other.global_position.distance_to(body.global_position) > 6.0, "Aparecen repartidos por el patio")
	for brain: Brain in arena.brains:
		labels[brain.label] = true
	check(labels.size() == 5, "Cada bot tiene su nombre")
	check(find_pickups().is_empty(), "No hay objetos que guardar en el mapa")
	# Con el jugador fuera, los golpes y los derribos son entre bots.
	hide_player()
	check(await until(func() -> bool: return total(arena.knockouts) >= 2, 60.0), "Se derriban entre ellos")
	check(arena.falls[player] == 0 and arena.knockouts[player] == 0, "Lo que hacen los bots no se le apunta al jugador")
	check(total(arena.falls) >= total(arena.knockouts), "Cada derribo tiene su caída")
	var order: Array = arena.ranking()
	check(arena.knockouts[order[0]] >= arena.knockouts[order[-1]], "El primero es quien más derriba")
	# Un golpe del jugador lo apunta en el marcador.
	await open(2, [], true)
	var bot: CharacterBody3D = arena.brains[0].body
	arena.brains[1].body.set_physics_process(false)
	arena.brains[1].body.global_position = Vector3(0, 60, 0)
	player.global_position = Vector3(0, 0, 1.0)
	bot.global_position = Vector3.ZERO
	bot.vitality.trauma = bot.vitality.max_vitality - 1.0
	player.movement_input.set_held(&"attack", true)
	await frames(8)
	check(await until(func() -> bool:
		player.movement_input.set_held(&"attack", Engine.get_physics_frames() % 40 < 30)
		return arena.falls[bot] == 1, 4.0), "El jugador derriba a un bot")
	await frames(2)
	check(arena.knockouts[player] == 1, "Y el derribo es suyo")
	check(await until(func() -> bool: return bot.vitality.is_conscious(), 7.0), "El bot reaparece")
	check(bot.inventory.items().is_empty(), "Y sigue con el inventario vacío")
	# Le pega un tercero mientras pelea con otro que está más lejos.
	await open(2, [], true)
	var brain: Brain = arena.brains[0]
	var third: CharacterBody3D = arena.brains[1].body
	third.set_physics_process(false)
	arena.brains[1].set_physics_process(false)
	brain.body.global_position = Vector3.ZERO
	player.global_position = Vector3(0, 0, 5)
	third.global_position = Vector3(1.3, 0, 0)
	brain._engage(player)
	await frames(2)
	third._melee.hit_landed.emit(brain.body, 0)
	brain.body.take_damage(5.0)
	check(await until(func() -> bool: return brain.target == third, 0.5), "Responde a quien le pega de cerca")


func total(counts: Dictionary) -> int:
	return counts.values().reduce(func(sum: int, n: int) -> int: return sum + n, 0)


func find_pickups() -> Array:
	return arena.find_children("*", "RigidBody3D", true, false).filter(func(node: Node) -> bool: return node is ItemPickup)


func _routes() -> void:
	await open(1)
	var points: Array[Vector3] = [arena.get_node("PlayerSpawn").global_position]
	for group in ["BotSpawns", "PatrolPoints"]:
		for marker in arena.get_node(group).get_children():
			points.append(marker.global_position)
	for from in points:
		check(arena.is_walkable(from), "%s está sobre la malla" % from)
		for to in points:
			var path: PackedVector3Array = arena.find_path(from, to)
			check(not path.is_empty() and path[-1].distance_to(to) < 0.6, "Hay camino de %s a %s" % [from, to])


## Lo que se ve macizo tiene que chocar.
func _solids() -> void:
	await open(1)
	for piece: CSGShape3D in arena.get_node("Navigation/Map").find_children("*", "CSGBox3D", true, false):
		# Los adornos van pegados a otra pieza. Las cornisas del muro quedan bajo el
		# límite invisible del mapa, donde nadie llega.
		var flat: bool = minf(piece.size.x, minf(piece.size.y, piece.size.z)) < 0.1
		check(piece.use_collision or flat or piece.get_parent().name == &"Walls", "%s choca" % piece.name)
	for i in range(1, 5):
		var cap: CSGBox3D = arena.get_node("Navigation/Map/Ring/LanternCap%d" % i)
		var top := cap.global_position.y + cap.size.y * 0.5
		player.global_position = Vector3(cap.global_position.x, top + 0.8, cap.global_position.z)
		player.velocity = Vector3.ZERO
		await frames(60)
		check(player.is_on_floor() and absf(player.global_position.y - top) < 0.05, "De pie sobre la lámpara %d (%.2f de %.2f m)" % [i, player.global_position.y, top])


func _patrol() -> void:
	await open(5)
	hide_player()
	var travelled := {}
	var last := {}
	var worst := 0
	for i in 60:
		await frames(20)
		for brain: Brain in arena.brains:
			var here := brain.body.global_position
			travelled[brain] = travelled.get(brain, 0.0) + here.distance_to(last.get(brain, here))
			last[brain] = here
			worst = maxi(worst, brain._stuck_count)
	for brain: Brain in arena.brains:
		check(brain.state == Brain.State.PATROL, "%s sigue de ronda sin rivales" % brain.label)
		check(travelled[brain] > 12.0, "%s recorre el mapa (%.1f m)" % [brain.label, travelled[brain]])
	check(worst < 4, "Nadie se queda atascado (%d)" % worst)


func _kinds() -> void:
	for kind in Catalog.KINDS:
		var roster: Array[Catalog.Kind] = [kind]
		await open(1, roster)
		var brain: Brain = arena.brains[0]
		var label: String = brain.kind.name
		player.global_position = Vector3.ZERO
		brain.body.global_position = Vector3(0, 0, -7)
		brain.body.rotation.y = PI
		check(brain.body._weapons.equipped == brain.kind.weapon, label + " lleva su arma")
		check(brain.body.has_shield() == brain.kind.items.has(&"shield"), label + ": escudo según su tipo")
		check(await until(func() -> bool: return brain.state == Brain.State.FIGHT, 2.0), label + " ve al jugador de frente")
		check(await until(func() -> bool: return player.vitality.available() < player.vitality.max_vitality, 12.0), label + " le hace daño")
		if brain.is_gunner():
			check(player.vitality.wounds > 0.0, "El tirador hiere a distancia")
			check(arena.attacker_of(player, 0.5) == brain.body, "Y el disparo se le apunta a él")
			check(brain.body.global_position.distance_to(player.global_position) > 4.0, "El tirador guarda la distancia")
			brain.body._weapons.ammo[&"pistol"] = 0
			check(await until(func() -> bool: return brain.body._weapons.ammo[&"pistol"] > 0, 4.0), "El tirador recarga")


## Con las probabilidades al máximo se ve qué respuesta elige.
func _defence() -> void:
	await open(2, [], true)
	var brain: Brain = arena.brains[0]
	var bot: CharacterBody3D = brain.body
	var other: CharacterBody3D = arena.brains[1].body
	other.set_physics_process(false)
	arena.brains[1].set_physics_process(false)
	brain.level = brain.level.duplicate()
	brain.level.merge({"parry": 0.0, "dodge": 1.0, "guard": 0.0, "charge": 0.0, "punish": 1.0}, true)
	var results := []
	player._melee.hit_landed.connect(func(target: Node3D, result: int) -> void:
		if target == bot: results.append(result))
	# [acción, dirección, estamina, ¿paso en guardia?, texto]
	for case in [[&"attack", Vector2.ZERO, 1.0, true, "un puño"], [&"attack", Vector2.LEFT, 1.0, true, "un gancho"],
			[&"attack", Vector2.ZERO, 0.1, true, "un puño, casi sin estamina"],
			[&"kick", Vector2.UP, 1.0, false, "una patada baja"], [&"kick", Vector2.UP, 0.4, true, "una patada baja, cansado"]]:
		other.global_position = Vector3(0, 60, 0)
		await _face_off(brain)
		bot.stamina = bot.max_stamina * case[2]
		var before: float = bot.stamina
		var evade := await _attacked_by(player, bot, case[0], case[1])
		check(evade.moved, "Se aparta de %s" % case[4])
		check(evade.step == case[3], "%s de %s" % ["Con el paso en guardia" if case[3] else "Con la esquiva larga", case[4]])
		check(not evade.step or (evade.guarded and before - bot.stamina < 4.5 + 4.0), "Cubierto y a mitad de costo ante %s" % case[4])
	check(not Guard.Result.PARRIED in results, "El paso no regala desvíos")
	# Lo ataca otro mientras mira a su rival.
	await _face_off(brain)
	other.set_physics_process(true)
	other.global_position = bot.global_position + Vector3(0.75, 0, 0.75)
	other.rotation.y = atan2(0.75, 0.75)
	await frames(2)
	brain.target = player
	check((await _attacked_by(other, bot, &"attack", Vector2.ZERO)).moved, "También se defiende de quien no es su rival")
	other.set_physics_process(false)
	other.global_position = Vector3(0, 60, 0)
	# Al rival se le rompe la postura: no espera su descanso.
	await _face_off(brain)
	brain._pause_left = 30.0
	player.posture.lose(1000.0, 1.0)
	var trauma: float = player.vitality.trauma
	check(await until(func() -> bool: return player.vitality.trauma > trauma, 2.0), "Castiga a un rival expuesto")
	# El escudero entra detrás del escudo.
	var roster: Array[Catalog.Kind] = [Catalog.Kind.GUARD]
	await open(1, roster)
	brain = arena.brains[0]
	brain.level = brain.level.duplicate()
	brain.level.charge = 1.0
	player.global_position = Vector3.ZERO
	brain.body.global_position = Vector3(0, 0, -7)
	brain.body.rotation.y = PI
	var strikes := []
	var shoved := [false]
	brain.body._melee.strike_started.connect(func(kind: int, cut: int) -> void: strikes.append([kind, cut]))
	brain.body._melee.hit_landed.connect(func(_target: Node3D, result: int) -> void:
		shoved[0] = shoved[0] or (result == Guard.Result.BLOCKED and player._melee.is_shoved))
	await frames(20)
	player.movement_input.set_held(&"block-aim", true)
	check(await until(func() -> bool: return not strikes.is_empty(), 6.0), "El escudero ataca")
	await frames(40)
	check(not strikes.is_empty() and strikes[0] == [Strikes.Kind.BASH, Strikes.Cut.THRUST], "Carga con el escudo (%s)" % [strikes])
	check(shoved[0], "Y arrolla la guardia del jugador")
	player.movement_input.set_held(&"block-aim", false)


## Bot y jugador frente a frente, a distancia de golpe y sin que el bot ataque.
func _face_off(brain: Brain) -> void:
	brain.reset()
	brain.body.respawn(Vector3(0, 0, -1.15), PI)
	player.respawn(Vector3.ZERO, 0.0)
	for i in 20:
		brain._pause_left = 3.0
		await physics_frame
	brain.body.global_position = Vector3(0, 0, -1.15)
	brain.body.rotation.y = PI
	brain._engage(player)
	await frames(2)


## Un golpe completo contra el bot; cuenta cómo se aparta.
func _attacked_by(attacker: CharacterBody3D, bot: CharacterBody3D, action: StringName, move: Vector2) -> Dictionary:
	var seen := {"moved": false, "step": false, "guarded": false}
	attacker.movement_input.move = move
	attacker.movement_input.set_held(action, true)
	for i in 40:
		await physics_frame
		attacker.movement_input.move = Vector2.ZERO
		if bot._dash.dodging and not seen.moved:
			seen.moved = true
			seen.step = bot._dash.stepping
			seen.guarded = bot._melee.guard.active
	attacker.movement_input.set_held(action, false)
	return seen


func _turns() -> void:
	var roster: Array[Catalog.Kind] = [Catalog.Kind.BRAWLER, Catalog.Kind.BATON, Catalog.Kind.STAFF]
	await open(5, roster)
	player.global_position = Vector3.ZERO
	# Aguanta toda la prueba: aquí solo interesa cuántos atacan.
	player.vitality.set_max(100000.0)
	for i in arena.brains.size():
		var body: CharacterBody3D = arena.brains[i].body
		body.global_position = Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 5.0) * 4.0
		arena.brains[i]._engage(player)
		# Quieto, acabarían agarrándolo por la espalda y ya no habría a quién pegar.
		arena.brains[i]._sneaks = false
	var most := 0
	var strikes := 0
	var mutiny := false
	var last := {}
	for i in 900:
		await physics_frame
		var now := 0
		for brain: Brain in arena.brains:
			var strike: Strike = brain.body._melee.strike
			mutiny = mutiny or (brain.target != null and brain.target != player)
			if strike.phase in [Strike.Phase.WINDUP, Strike.Phase.ACTIVE]:
				now += 1
			if strike.sequence != last.get(brain, 0):
				last[brain] = strike.sequence
				strikes += 1
		most = maxi(most, now)
	check(strikes > 8, "Atacan con regularidad (%d golpes)" % strikes)
	check(not mutiny, "Un golpe perdido no enfrenta a los compañeros")
	check(most <= Catalog.LEVELS[Catalog.Level.NORMAL].attackers, "Respetan los turnos (%d a la vez)" % most)


func _defeats() -> void:
	await open(2)
	hide_player()
	var bot: CharacterBody3D = arena.brains[0].body
	await frames(30)
	# Desmayo, y luego muerte por heridas.
	for damage in [[500.0, 0.0], [0.0, 500.0]]:
		var before: int = arena.falls[bot]
		bot.take_damage(damage[0], damage[1])
		await frames(5)
		check(arena.falls[bot] == before + 1, "Cuenta la caída una vez")
		check(bot._ragdoll.is_active, "El cuerpo cae al suelo")
		check(await until(func() -> bool: return bot.vitality.is_conscious(), arena.bot_respawn_delay + 1.0), "El bot reaparece")
		check(is_equal_approx(bot.vitality.available(), bot.vitality.max_vitality), "Reaparece entero")
		check(not bot._ragdoll.is_active and not bot.is_knocked_down, "Reaparece de pie")
		check(bot._weapons.equipped == arena.brains[0].kind.weapon, "Reaparece con lo suyo en la mano")
		var start := bot.global_position
		check(await until(func() -> bool: return bot.global_position.distance_to(start) > 2.0, 6.0), "Vuelve a la ronda")
		check(not bot.collision_shape.disabled, "Recupera la colisión")
	# El jugador, con el arma en la mano y el daño de cada caso.
	player.set_physics_process(true)
	for damage in [[500.0, 0.0], [0.0, 500.0]]:
		player.global_position = Vector3(8, 0, 12)
		await frames(5)
		var falls: int = arena.falls[player]
		player.take_damage(damage[0], damage[1])
		await frames(5)
		check(arena.falls[player] == falls + 1 and player._ragdoll.is_active, "El jugador cae")
		check(await until(func() -> bool: return player.vitality.is_conscious(), arena.player_respawn_delay + 1.0), "El jugador reaparece")
		await frames(5)
		check(player.global_position.distance_to(arena.get_node("PlayerSpawn").global_position) < 0.5, "En el punto de partida")
		player.movement_input.move = Vector2.UP
		var from: Vector3 = player.global_position
		await frames(60)
		player.movement_input.move = Vector2.ZERO
		check(player.global_position.distance_to(from) > 1.5, "Y puede moverse")
	player.vitality.take_damage(50.0)
	bot.take_damage(500.0)
	check(player.vitality.trauma < 31.0, "Derribar a un rival devuelve el aliento")


func _sight() -> void:
	var roster: Array[Catalog.Kind] = [Catalog.Kind.BATON]
	await open(1, roster)
	var brain: Brain = arena.brains[0]
	# Al otro lado del muro del almacén.
	brain.body.global_position = Vector3(-10.5, 0, 3)
	brain.body.rotation.y = PI * 0.5
	player.global_position = Vector3(-17.5, 0, 3)
	await frames(3)
	check(not brain._sees(player, 7.0), "Una pared tapa la vista")
	brain.body.global_position = Vector3(0, 0, 0)
	brain.body.rotation.y = 0.0
	player.global_position = Vector3(0, 0, 8)
	await frames(3)
	check(not brain._sees(player, 8.0), "No ve lo que tiene a la espalda")
	brain.body.rotation.y = PI
	await frames(1)
	check(brain._sees(player, 8.0), "Ve lo que tiene delante")
	brain.body.rotation.y = 0.0
	brain.body.take_damage(5.0)
	check(await until(func() -> bool: return brain.state == Brain.State.FIGHT, 1.0), "Un golpe por la espalda lo pone en guardia")
	# Se esconde: lo busca y, si no lo encuentra, vuelve a la ronda.
	hide_player()
	check(await until(func() -> bool: return brain.state == Brain.State.SEARCH, 10.0), "Al perderlo de vista, lo busca")
	check(await until(func() -> bool: return brain.state == Brain.State.PATROL, 22.0), "Y al rato lo deja")
