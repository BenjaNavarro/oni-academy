extends SceneTree
## godot --headless --fixed-fps 60 --script tools/test_gun_arena.gd
## Arena de armas: equipo inicial, recogidas, blindaje, cada arma, caídas y partida.

const Arena = preload("res://scenes/gun_arena.tscn")
const Keys = preload("res://scripts/bots/bot_input.gd")
const Pickup = preload("res://scripts/shooter/shooter_pickup.gd")
const Guns = preload("res://scripts/player/weapons/gun_catalog.gd")
const Upgrades = preload("res://scripts/progression/progression_catalog.gd")
const ThrowPose = preload("res://scripts/player/animation/throw_pose.gd")

var failures := 0
var checks := 0
var arena
var player


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(int(OS.get_environment("BOT_SEED")) if OS.has_environment("BOT_SEED") else 11)
	await _loadout()
	await _weapons()
	await _bot_rail()
	await _moving()
	await _throwing()
	await _shield_and_head()
	await _free_mode()
	await _match()
	arena.free()
	await process_frame
	print("Arena de armas. Comprobaciones: ", checks, ". Fallos: ", failures)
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


func open(count: int) -> void:
	if arena:
		arena.free()
	arena = Arena.instantiate()
	arena.bot_count = count
	player = arena.get_node("Player")
	var keys := Keys.new()
	player.add_child(keys)
	player.movement_input = keys
	root.add_child(arena)
	check(await until(func() -> bool: return arena.is_ready, 3.0), "La malla de navegación queda lista")


func pickup_of(item: String) -> Pickup:
	for pickup: Pickup in get_nodes_in_group(Pickup.GROUP):
		if pickup.item == item:
			return pickup
	return null


func _loadout() -> void:
	await open(5)
	for body: CharacterBody3D in arena.fighters:
		check(body.scale.is_equal_approx(Vector3.ONE), "%s tiene el mismo tamaño que los demás" % body.name)
		check(body.inventory.items() == [&"pistol"], "%s empieza solo con la pistola" % body.name)
		check(body._weapons.equipped == &"pistol", "%s la lleva en la mano" % body.name)
		check(body.vitality.max_vitality == Upgrades.BASE.max_vitality and body.vitality.max_vitality < 100.0 and body.armor == 0.0, "%s: menos vida que en el mapa de movimiento y sin blindaje" % body.name)
	# Todos los objetos se alcanzan andando desde la salida.
	for pickup: Pickup in get_nodes_in_group(Pickup.GROUP):
		var path: PackedVector3Array = arena.find_path(player.global_position, pickup.global_position)
		check(not path.is_empty() and path[-1].distance_to(pickup.global_position) < 0.9, "Hay camino hasta %s en %s" % [pickup.item, pickup.global_position])


## Deja al jugador y a un bot solos, frente a frente y quietos.
func duel(distance: float) -> CharacterBody3D:
	await open(1)
	var bot: CharacterBody3D = arena.brains[0].body
	arena.brains[0].process_mode = Node.PROCESS_MODE_DISABLED
	arena.brains[0].input.release_all()
	player.respawn(Vector3(-4, 0.05, 17.5), PI / -2.0)
	bot.respawn(Vector3(-4 + distance, 0.05, 17.5), PI / 2.0)
	arena._reset_loadout(player)
	await frames(20)
	return bot


## Lleva el centro de la cámara al pecho del rival.
func aim_at(bot: CharacterBody3D) -> void:
	for i in 40:
		var camera: Camera3D = player.player_camera
		var toward := camera.global_position.direction_to(bot.global_position + Vector3.UP * 1.1)
		var view := -camera.global_basis.z.normalized()
		player.rotate_y(wrapf(atan2(-toward.x, -toward.z) - atan2(-view.x, -view.z), -PI, PI) * 0.5)
		player.camera_mount.rotation.x += (asin(toward.y) - asin(view.y)) * 0.5
		await physics_frame


func _weapons() -> void:
	for id in ["smg", "shotgun", "rifle", "launcher", "rail"]:
		var bot := await duel(7.0)
		var pickup := pickup_of(id)
		player.global_position = pickup.global_position
		await frames(3)
		check(player.inventory.has(StringName(id)) and not pickup.visible, "Se recoge: %s" % id)
		check(await until(func() -> bool: return player._weapons.equipped == StringName(id) and not player._weapons.switching, 2.0), "Sale a la mano: %s" % id)
		player.respawn(Vector3(-4, 0.05, 17.5), PI / -2.0)
		player.equip(StringName(id))
		await frames(40)
		var before: int = player._weapons.ammo[StringName(id)]
		var health: float = bot.vitality.available()
		player.movement_input.set_held(&"block-aim", true)
		await frames(30)
		await aim_at(bot)
		health = bot.vitality.available()
		player.movement_input.set_held(&"attack", true)
		await frames(40)
		player.movement_input.set_held(&"attack", false)
		await frames(20)
		var spent: int = before - player._weapons.ammo[StringName(id)]
		check(spent > 0, "Dispara: %s" % id)
		check(id != "smg" or spent > 3, "El subfusil es automático (%d)" % spent)
		check(bot.vitality.available() < health, "Hace daño: %s" % id)
		print("  %s: %d balas, %.0f de daño" % [id, spent, health - bot.vitality.available()])
	# Blindaje.
	await duel(8.0)
	player.global_position = pickup_of("plate").global_position
	await frames(3)
	check(player.armor == 100.0 and player.armor_absorb == 0.7, "La coraza se recoge")
	player.receive_shot(player.global_basis.z.normalized(), player.global_position + Vector3.UP, 20.0, 1.0)
	check(is_equal_approx(player.vitality.wounds, 6.0) and is_equal_approx(player.armor, 86.0), "Y absorbe el 70 %")
	player.global_position = pickup_of("vest").global_position
	await frames(3)
	check(pickup_of("vest").visible, "Un chaleco peor no se recoge")
	player.global_position = pickup_of("medkit").global_position
	await frames(3)
	check(player.vitality.wounds == 0.0, "El botiquín cura")
	# La explosión propia resta una baja.
	await duel(10.0)
	player.vitality.take_damage(0.0, 95.0)
	player.receive_blast(Vector3.UP, 20.0, 5.0)
	arena._note_hit(player, player)
	await frames(3)
	check(arena.knockouts[player] == -1, "Morir con el propio cohete resta")


## Disparar deslizándose y andar más lento al recargar.
## Un bot carga el riel hasta el tope antes de soltarlo.
func _bot_rail() -> void:
	var bot := await duel(9.0)
	bot.inventory.add(&"rail")
	bot.equip(&"rail")
	var gun = bot._weapons
	await until(func() -> bool: return gun.equipped == &"rail" and not gun.switching, 2.0)
	arena.brains[0].process_mode = Node.PROCESS_MODE_INHERIT
	player.vitality.max_vitality = 9999.0
	player.vitality.revive()
	var powers := []
	var ammo: int = gun.ammo[&"rail"]
	var last := 0.0
	for i in 60 * 14:
		if gun.ammo[&"rail"] < ammo:
			powers.append(snappedf(last, 0.01))
		ammo = gun.ammo[&"rail"]
		last = gun.bend
		await physics_frame
		if powers.size() == 2:
			break
	check(powers.size() == 2 and powers.min() > 0.95, "Un bot dispara el riel a plena carga: %s" % [powers])


func _moving() -> void:
	await duel(22.0)
	player.rotation.y = PI / -2.0
	var keys = player.movement_input
	keys.move = Vector2.UP
	keys.set_held(&"sprint", true)
	await frames(60)
	keys.set_held(&"sprint", false)
	# El slide sale del bunny hop, no de la carrera.
	player.bhop_speed_bonus = 4.0
	keys.set_held(&"crouch", true)
	await frames(6)
	check(player.is_sliding, "Se desliza")
	var before: int = player._weapons.ammo[&"pistol"]
	keys.tap(&"attack")
	await frames(12)
	check(player._weapons.ammo[&"pistol"] < before, "Y dispara deslizándose")
	keys.release_all()
	for running in [false, true]:
		await duel(22.0)
		keys = player.movement_input
		keys.move = Vector2.UP
		keys.set_held(&"sprint", running)
		await frames(60)
		var normal: float = player.get_horizontal_speed()
		player._weapons.ammo[&"pistol"] = 3
		keys.tap(&"reload-grab")
		await frames(45)
		check(player.is_reloading(), "Recarga en marcha")
		var slow: float = player.get_horizontal_speed()
		check(slow < normal * 0.8, "Más lento al recargar (%.2f de %.2f)" % [slow, normal])
		await frames(60)
		check(player.get_horizontal_speed() > normal * 0.9, "Y recupera la velocidad")
		keys.release_all()


## Lo lanzado golpea a los rivales, y las granadas estallan.
func _throwing() -> void:
	for scene in ["res://scenes/arena_ball.tscn", "res://scenes/purple_physics_box.tscn", "pistol"]:
		var bot := await duel(5.0)
		var item: RigidBody3D = preload("res://scripts/inventory/item_pickup.gd").create(&"pistol") if scene == "pistol" else load(scene).instantiate()
		item.position = Vector3(-3.0, 1.1, 17.5)
		arena.add_child(item)
		var health: float = bot.vitality.available()
		var balance: float = bot.balance.ratio()
		preload("res://scripts/inventory/thrown_impact.gd").arm(item, player)
		item.linear_velocity = Vector3(13, 1.5, 0)
		await frames(40)
		check(bot.vitality.available() < health - 5.0, "Lanzado, daña: %s (%.0f)" % [scene.get_file(), health - bot.vitality.available()])
		check(bot.balance.ratio() < balance or bot.is_knocked_down, "Y tambalea: %s" % scene.get_file())
		check(arena.attacker_of(bot, 5.0) == player, "Y cuenta para quien lo lanzó: %s" % scene.get_file())
	# El balón lanzado con el pase de siempre.
	var bot := await duel(5.0)
	var ball: RigidBody3D = load("res://scenes/arena_ball.tscn").instantiate()
	ball.position = Vector3(-3.2, 0.2, 17.5)
	arena.add_child(ball)
	await frames(10)
	player.movement_input.tap(&"function")
	await frames(60)
	check(player.held_object == ball, "Recoge el balón")
	await aim_at(bot)
	var health: float = bot.vitality.available()
	player.movement_input.set_held(&"attack", true)
	await frames(40)
	player.movement_input.set_held(&"attack", false)
	await frames(40)
	check(bot.vitality.available() < health, "El pase de balón golpea")
	# Granada.
	bot = await duel(9.0)
	player.global_position = pickup_of("grenades").global_position
	await frames(3)
	check(player.inventory.count(&"grenade") == 2, "Recoge dos granadas")
	bot = await duel(9.0)
	player.inventory.add(&"grenade", 2)
	await aim_at(bot)
	health = bot.vitality.available()
	player.movement_input.tap(&"offhand_next")
	await frames(20)
	check(player._off_hand.item == &"grenade" and player._weapons.equipped == &"pistol", "La rueda la pone en la otra mano sin guardar la pistola (%s)" % player._off_hand.item)
	check(player._off_hand_pose.model.visible, "La granada se ve en la mano")
	player.movement_input.tap(&"function")
	# El brazo la suelta al final del gesto.
	await frames(ceili(ThrowPose.RELEASE * 60.0) + 4)
	check(player.inventory.count(&"grenade") == 1 and player._weapons.equipped == &"pistol", "F lanza una")
	await frames(150)
	check(bot.vitality.available() < health - 10.0, "La granada daña (%.0f)" % (health - bot.vitality.available()))
	player.movement_input.tap(&"function")
	await frames(60)
	check(player.inventory.count(&"grenade") == 0 and player._off_hand.item == &"free", "Sin granadas, la mano queda libre")


## El escudo tapa lo que alcanza, en la mano o a la espalda, y la cabeza duele el doble.
func _shield_and_head() -> void:
	await duel(9.0)
	player.global_position = pickup_of("shield").global_position
	await frames(5)
	check(player.inventory.has(&"shield") and not player.has_shield(), "El escudo del suelo va a la espalda")
	await duel(9.0)
	player.inventory.add(&"shield")
	await frames(20)
	var ahead: Vector3 = -player.global_basis.z.normalized()
	var chest: Vector3 = player.global_position + Vector3.UP * 1.25
	var knees: Vector3 = player.global_position + Vector3.UP * 0.45
	check(await shot(ahead, chest) == null, "A la espalda, la bala por la espalda se detiene en el pecho")
	check(await shot(ahead, knees) != null, "Las piernas quedan sin cubrir")
	check(await shot(-ahead, chest) != null, "Desde el frente, el escudo de la espalda no tapa")
	var body_damage: float = await shot(-ahead, knees)
	check(is_equal_approx(await shot(ahead, knees), body_damage * 1.25), "Por la espalda, una bala hiere un 25 % más")
	var head_damage: float = await shot(-ahead, player.head_position())
	check(player.last_headshot and is_equal_approx(head_damage, body_damage * 2.0), "A la cabeza duele el doble (%.0f y %.0f)" % [head_damage, body_damage])
	player.movement_input.tap(&"offhand_next")
	await frames(20)
	check(player.has_shield(), "La rueda pasa el escudo a la mano (%s)" % player._off_hand.item)
	player.movement_input.set_held(&"block-aim", true)
	await frames(30)
	check(await shot(-ahead, chest) == null, "Levantado, detiene lo que llega de frente")
	check(await shot(-ahead, knees) != null, "Levantado, las piernas siguen expuestas")
	check(await shot(-ahead, player.head_position()) != null, "Levantado, la cabeza asoma")
	check(is_equal_approx(await shot(ahead, chest), body_damage * 1.5), "En la mano, la espalda queda expuesta y duele un 50 % más")
	player.movement_input.set_held(&"block-aim", false)


## Dispara una bala de 10 contra el jugador, ya sano; devuelve cuánto dañó, o null si
## la detuvo el escudo.
func shot(direction: Vector3, point: Vector3) -> Variant:
	player.vitality.revive()
	player.posture.restore()
	player.balance.restore()
	var health: float = player.vitality.available()
	var stopped: Variant = player.receive_shot(direction, point - direction * 0.14, 10.0, 0.1)
	return null if stopped != null else health - player.vitality.available()


## El mapa de movimiento trae las armas de las dos arenas en el suelo.
func _free_mode() -> void:
	arena.free()
	var map: Node3D = load("res://scenes/movement_test.tscn").instantiate()
	root.add_child(map)
	var walker: CharacterBody3D = map.get_node("Player")
	# Aquí se mide el reparto de teclas: la regla de las armas pesadas, que impide
	# guardar la alabarda, se prueba en test_stealth_heavy.gd.
	walker.heavy_in_hands_only = false
	await frames(120)
	var found := {}
	for item in get_nodes_in_group(&"inventory_items"):
		# Quieto y a ras del piso: dentro de la valla, la física lo hunde.
		if absf(item.global_position.y) < 0.4 and item.linear_velocity.length() < 0.1:
			found[item.item_id] = true
		if item.item_id in [&"smg", &"shotgun", &"launcher", &"rail", &"grenade", &"knife", &"katana", &"hammer"]:
			walker.pick_up(item)
	for id in [&"smg", &"shotgun", &"launcher", &"rail", &"grenade", &"knife", &"katana", &"hammer",
			&"pistol", &"rifle", &"baton", &"staff", &"shield", &"backpack"]:
		check(found.has(id), "Está en el suelo: %s" % id)
	for id in [&"smg", &"shotgun", &"launcher", &"rail"]:
		walker.equip(id)
		await frames(20)
		check(walker._weapons.equipped == id and walker._weapons.ammo[id] > 0, "Se equipa cargada: %s" % id)
	await _shared_keys(walker)
	map.free()
	arena = Node.new()
	root.add_child(arena)


## Las armas de las dos arenas comparten las teclas 5, 6 y 7: con ambas, se alternan.
func _shared_keys(walker: CharacterBody3D) -> void:
	for row in [[KEY_5, &"knife", &"shotgun"], [KEY_6, &"katana", &"smg"], [KEY_7, &"hammer", &"launcher"]]:
		walker.equip(&"unarmed")
		await frames(5)
		for id in [row[1], row[2], row[1]]:
			_tap(walker, row[0])
			await frames(90)
			check(walker._weapons.equipped == id, "La tecla alterna y saca: %s" % id)
	# Cambiar de idea a medio guardar.
	walker.equip(&"katana")
	await frames(5)
	_tap(walker, KEY_6)
	await frames(3)
	_tap(walker, KEY_6)
	await frames(90)
	check(walker._weapons.equipped == &"katana", "Repetir la tecla a medio cambio vuelve a la primera")
	# Con una sola de las dos, siempre sale esa.
	walker.inventory.remove(&"smg", 1)
	walker.equip(&"unarmed")
	for i in 2:
		_tap(walker, KEY_6)
		await frames(90)
		check(walker._weapons.equipped == &"katana", "Sin subfusil, la tecla saca la katana")


func _tap(walker: CharacterBody3D, code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		walker.movement_input._input(event)


func _match() -> void:
	# Los bots solos: recogen armas, se matan y la partida termina.
	await open(5)
	player.set_physics_process(false)
	player.global_position = Vector3(0, 60, 0)
	arena.frag_limit = 5
	var seen := {}
	var over := await until(func() -> bool:
		for brain in arena.brains:
			seen[brain.body._weapons.equipped] = true
		return arena.winner != null, 240.0)
	print("  armas usadas: ", seen.keys(), " · bajas: ", arena.knockouts.values(), " · caídas: ", arena.falls.values())
	check(over, "Alguien llega al tope de bajas")
	check(seen.size() >= 3, "Usan armas recogidas")
	arena.frag_limit = 20
	check(await until(func() -> bool: return arena.winner == null, 10.0), "Empieza otra partida")
	for body: CharacterBody3D in arena.fighters:
		check(arena.knockouts[body] == 0 and body.inventory.items() == [&"pistol"], "Marcador a cero y solo pistola")
