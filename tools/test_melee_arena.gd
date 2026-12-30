extends SceneTree
## godot --headless --fixed-fps 60 --script tools/test_melee_arena.gd
## Arena con bots y armas cuerpo a cuerpo en el suelo: recogida, golpes de cada arma,
## dos manos, caídas y bots. Con el nombre de una sección (suelo, armas, filo, uno, manos, caidas, bots) solo se
## ejecuta esa: godot ... --script tools/test_melee_arena.gd -- bots

const Arena = preload("res://scenes/bot_arena.tscn")
const Keys = preload("res://scripts/bots/bot_input.gd")
const Pickup = preload("res://scripts/shooter/shooter_pickup.gd")
const Strikes = preload("res://scripts/player/melee/melee_catalog.gd")
const Catalog = preload("res://scripts/bots/bot_catalog.gd")
const Strike = preload("res://scripts/player/melee/melee_strike.gd")
const Brain = preload("res://scripts/bots/bot_brain.gd")

var failures := 0
var checks := 0
var arena
var player


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(int(OS.get_environment("BOT_SEED")) if OS.has_environment("BOT_SEED") else 11)
	var sections := {"suelo": _floor, "armas": _weapons, "filo": _reach, "uno": _single, "manos": _both_hands, "caidas": _defeats, "bots": _bots}
	var chosen := OS.get_cmdline_user_args()
	for section in sections:
		if chosen.is_empty() or section in chosen:
			await sections[section].call()
	arena.free()
	await process_frame
	print("Arena cuerpo a cuerpo. Comprobaciones: ", checks, ". Fallos: ", failures)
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


func still(brain: Brain) -> CharacterBody3D:
	brain.process_mode = Node.PROCESS_MODE_DISABLED
	brain.input.release_all()
	return brain.body


func pickup_of(item: String) -> Pickup:
	for pickup: Pickup in get_nodes_in_group(Pickup.GROUP):
		if pickup.item == item:
			return pickup
	return null


func _floor() -> void:
	await open(1)
	still(arena.brains[0]).global_position = Vector3(20.3, 0, 14)
	for body: CharacterBody3D in arena.fighters:
		check(body._weapons.equipped == &"unarmed" and body.inventory.items().is_empty(), "%s empieza a puños" % body.name)
	for id: StringName in Strikes.WEAPONS:
		check(pickup_of(id) != null, "Hay en el suelo: %s" % id)
	for pickup: Pickup in get_nodes_in_group(Pickup.GROUP):
		var path: PackedVector3Array = arena.find_path(player.global_position, pickup.global_position)
		check(not path.is_empty() and path[-1].distance_to(pickup.global_position) < 0.6, "Hay camino hasta %s en %s" % [pickup.item, pickup.global_position])
		check(pickup.worth(player) > 0.0, "Le sirve a quien va a puños: %s" % pickup.item)
	# La primera sale sola a la mano; las siguientes se guardan.
	var baton := pickup_of("baton")
	player.global_position = baton.global_position
	await frames(3)
	check(player.inventory.has(&"baton") and not baton.is_available() and not baton.visible, "Se recoge al pasar por encima")
	check(await until(func() -> bool: return player._weapons.equipped == &"baton" and not player._weapons.switching, 2.0), "Sale a la mano")
	player.global_position = pickup_of("hammer").global_position
	await frames(3)
	check(player.inventory.has(&"hammer") and player._main_hand() == &"baton", "La segunda se guarda sin cambiar la de la mano")
	player.global_position = pickup_of("shield").global_position
	await frames(3)
	check(player.inventory.has(&"shield"), "Se recoge el escudo")
	player.toggle_shield()
	await frames(3)
	check(player.has_shield(), "El escudo va con un arma de una mano")
	player.movement_input.tap(&"hammer")
	check(await until(func() -> bool: return player._weapons.equipped == &"hammer" and not player._weapons.switching, 2.0), "La tecla elige el mazo")
	check(not player.has_shield(), "El mazo ocupa las dos manos")
	player.movement_input.tap(&"unarmed")
	check(await until(func() -> bool: return player._weapons.equipped == &"unarmed", 2.0), "Se puede volver a los puños")
	check(await until(func() -> bool: return baton.is_available() and baton.visible, baton.data.respawn + 1.0), "La vara vuelve a aparecer")
	# Sin la opción, el modo de siempre.
	arena.free()
	arena = Arena.instantiate()
	arena.floor_weapons = false
	root.add_child(arena)
	check(get_nodes_in_group(Pickup.GROUP).is_empty(), "Sin la opción no hay nada en el suelo")


func _weapons() -> void:
	await open(1)
	var bot := still(arena.brains[0])
	bot.vitality.set_max(100000.0)
	player.max_stamina = 100000.0
	var dealt := {}
	for id: StringName in Strikes.WEAPONS:
		player.inventory.add(id)
		player.equip(id)
		var reach: float = Catalog.WEAPON_REACH[id]
		for way in [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			player.global_position = Vector3(0, 0, reach)
			player.rotation.y = 0.0
			player.velocity = Vector3.ZERO
			player.stamina = player.max_stamina
			bot.respawn(Vector3.ZERO, 0.0)
			await frames(12)
			var before: float = bot.vitality.available()
			player.movement_input.move = way
			player.movement_input.set_held(&"attack", true)
			await frames(2)
			player.movement_input.move = Vector2.ZERO
			check(player._melee.strike.tech.get("weapon") == id, "Golpea con %s" % id)
			var length: float = player._weapons.pose.model.rod_length
			check(is_equal_approx(length, player._melee.strike.tech.reach), "El modelo mide lo que alcanza: %s" % id)
			await until(func() -> bool: return not player._melee.strike.is_busy(), 3.0)
			player.movement_input.set_held(&"attack", false)
			var damage: float = before - bot.vitality.available()
			check(damage > 0.0, "%s conecta a %.2f m hacia %s" % [id, reach, way])
			if way == Vector2.ZERO:
				dealt[id] = damage
	check(dealt[&"hammer"] > dealt[&"katana"] and dealt[&"katana"] > dealt[&"baton"] and dealt[&"baton"] > dealt[&"knife"], "Cada arma hiere distinto (%s)" % dealt)


## Alcance efectivo: de cerca se pega con el palo o junto a la guarda, y hiere mucho menos.
func _reach() -> void:
	for id: StringName in Strikes.WEAPONS:
		var tech: Dictionary = Strikes.WEAPONS[id]
		var reach: float = Strikes.technique(tech.kind, Strikes.Cut.LEFT, false, false, null, id).reach
		check(tech.root < tech.sweet and tech.sweet < reach, "%s: el tramo bueno llega hasta la punta" % id)
		check(is_equal_approx(Strikes.edge_factor(tech, reach), 1.0) and is_equal_approx(Strikes.edge_factor(tech, 0.0), tech.weak), "%s: entero en la punta, flojo en la mano" % id)
	check(Strikes.edge_factor(Strikes.technique(Strikes.Kind.PUNCH, Strikes.Cut.STRAIGHT), 0.0) == 1.0, "Los puños no tienen tramo flojo")
	await open(1)
	var bot := still(arena.brains[0])
	bot.vitality.set_max(100000.0)
	player.max_stamina = 100000.0
	var ratios := {}
	for id: StringName in [&"hammer", &"staff", &"baton"]:
		player.inventory.add(id)
		player.equip(id)
		await until(func() -> bool: return not player._weapons.switching, 2.0)
		var far: Array = await strike(bot, &"attack", Catalog.WEAPON_REACH[id])
		var near: Array = await strike(bot, &"attack", 1.08)
		ratios[id] = near[1] / far[1]
		check(near[1] > 0.0, "%s: pegado también toca" % id)
	print("  de cerca / a su distancia: ", ratios)
	check(ratios[&"hammer"] < 0.45, "La alabarda, pegado, hace mucho menos (%.2f)" % ratios[&"hammer"])
	check(ratios[&"staff"] < 0.8, "El montante, pegado, hace menos (%.2f)" % ratios[&"staff"])


## Un golpe alcanza a un solo rival, aunque el arco pase por varios.
func _single() -> void:
	await open(3)
	var bots: Array[CharacterBody3D] = []
	for brain in arena.brains:
		bots.append(still(brain))
		bots.back().vitality.set_max(100000.0)
	player.max_stamina = 100000.0
	# Sin recogidas de por medio: en el centro del ring está la katana.
	for pickup: Pickup in get_nodes_in_group(Pickup.GROUP):
		pickup.global_position.y += 50.0
	await frames(5)
	var cases: Array = [[&"", &"attack", 1.08], [&"", &"kick", 1.15]]
	for id: StringName in Strikes.WEAPONS:
		cases.append([id, &"attack", Catalog.WEAPON_REACH[id] - 0.1])
	for case in cases:
		if case[0]:
			player.inventory.add(case[0])
			player.equip(case[0])
			await until(func() -> bool: return not player._weapons.switching, 2.0)
		for way in [Vector2.LEFT, Vector2.RIGHT, Vector2(1, -1)]:
			# En abanico, todos a la misma distancia y hombro con hombro.
			var spread := 2.0 * asin(0.53 / float(case[2]))
			for i in 3:
				bots[i].global_position = Vector3(0, 0, 8 + i * 2)
			player.respawn(Vector3.ZERO, 0.0)
			for i in 3:
				bots[i].respawn(Vector3.FORWARD.rotated(Vector3.UP, (i - 1) * spread) * float(case[2]), (i - 1) * spread + PI)
			await frames(30)
			var before := bots.map(func(b: CharacterBody3D) -> float: return b.vitality.available())
			player.movement_input.move = way
			player.movement_input.set_held(case[1], true)
			await frames(2)
			player.movement_input.move = Vector2.ZERO
			await until(func() -> bool: return not player._melee.strike.is_busy(), 3.0)
			player.movement_input.set_held(case[1], false)
			var hurt := range(3).filter(func(i: int) -> bool: return bots[i].vitality.available() < before[i])
			check(hurt.size() == 1, "%s %s hacia %s: hiere a uno solo (%s)" % [case[0], case[1], way, hurt])


## Pulsa atacar hasta que termina el golpe. Devuelve [datos del golpe, vitalidad que quita].
func strike(bot: CharacterBody3D, action: StringName, distance: float) -> Array:
	player.global_position = Vector3(0, 0, distance)
	player.rotation.y = 0.0
	player.velocity = Vector3.ZERO
	player.stamina = player.max_stamina
	bot.respawn(Vector3.ZERO, 0.0)
	await frames(12)
	var before: float = bot.vitality.available()
	player.movement_input.set_held(action, true)
	await frames(2)
	var tech: Dictionary = player._melee.strike.tech.duplicate()
	await until(func() -> bool: return not player._melee.strike.is_busy(), 3.0)
	player.movement_input.set_held(action, false)
	return [tech, before - bot.vitality.available()]


func _both_hands() -> void:
	await open(1)
	var bot := still(arena.brains[0])
	bot.vitality.set_max(100000.0)
	player.max_stamina = 100000.0
	var hand = player._off_hand
	# La katana sola: una mano, y con la rueda las dos.
	player.inventory.add(&"katana")
	player._make_room_for(&"katana")
	player.equip(&"katana")
	await frames(3)
	check(hand.item == hand.FREE and not player._melee.both_hands, "La katana sola va a una mano")
	var single: Array = await strike(bot, &"attack", Catalog.WEAPON_REACH[&"katana"])
	player.movement_input.tap(&"offhand_next")
	await frames(20)
	check(hand.item == hand.GRIP and player._melee.both_hands and player._weapons.pose.both == 1.0, "La rueda la toma con las dos")
	var double: Array = await strike(bot, &"attack", Catalog.WEAPON_REACH[&"katana"])
	check(double[1] > single[1] and single[1] > 0.0, "A dos manos pega más (%.1f y %.1f)" % [double[1], single[1]])
	# Con un arma corta, una en cada mano.
	player.global_position = pickup_of("knife").global_position
	await frames(4)
	check(hand.item == &"knife" and not player._melee.both_hands, "Al recoger la daga, va en la otra mano")
	check(player._weapons.equipped == &"katana", "La katana sigue en la principal")
	for blade: StringName in [&"knife", &"baton"]:
		player.inventory.add(blade)
		hand.choose(blade)
		await frames(20)
		var off: Array = await strike(bot, &"function", Catalog.WEAPON_REACH[blade])
		check(off[0].weapon == blade and off[0].off_hand and off[1] > 0.0, "F golpea con la secundaria: %s" % blade)
	# Encadenando, alternan sin que las armas den saltos.
	var order: Array[StringName] = []
	var last := 0
	var jump := 0.0
	var spots := {}
	player.global_position = Vector3(8, 0, 12)
	await frames(120)
	# Cada mano tiene su botón: clic para la principal y F para la secundaria.
	var next: StringName = &"attack"
	for i in 200:
		# Soltar durante la preparación sería un amague.
		if player._melee.strike.phase == Strike.Phase.ACTIVE:
			player.movement_input.set_held(&"attack", false)
			player.movement_input.set_held(&"function", false)
			next = &"attack" if player._melee.strike.tech.off_hand else &"function"
		else:
			player.movement_input.set_held(next, true)
		await physics_frame
		await process_frame
		var melee = player._melee
		if melee.strike.is_busy() and melee.strike.sequence != last:
			last = melee.strike.sequence
			order.append(melee.strike.tech.weapon)
		for model: Node3D in [player._weapons.pose.model, player._off_hand_pose.model]:
			var idle: bool = (model == player._weapons.pose.model) == melee.strike.tech.off_hand
			if idle and spots.has(model):
				jump = maxf(jump, spots[model].distance_to(model.position))
			spots[model] = model.position
	player.movement_input.set_held(&"attack", false)
	player.movement_input.set_held(&"function", false)
	check(order.size() >= 4 and range(1, order.size()).all(func(i: int) -> bool: return order[i] != order[i - 1]), "Los golpes alternan de mano (%s)" % [order])
	check(jump < 0.12, "La mano que no golpea no da saltos (%.3f m por paso)" % jump)
	await frames(60)
	# Tras un derribo sigue con las dos, y un arma larga guarda la secundaria.
	player.knock_down(Vector3(0, 0, 3))
	check(await until(func() -> bool: return not player.is_knocked_down and not player.is_getting_up, 12.0), "Se levanta")
	await frames(5)
	check(player._weapons.equipped == &"katana" and hand.item == &"baton", "Al levantarse lleva las dos")
	player.inventory.add(&"staff")
	player.movement_input.tap(&"staff")
	await until(func() -> bool: return player._weapons.equipped == &"staff" and not player._weapons.switching, 2.0)
	check(hand.item == hand.FREE, "El montante ocupa las dos manos")
	player.movement_input.tap(&"baton")
	await until(func() -> bool: return player._weapons.equipped == &"baton" and not player._weapons.switching, 2.0)
	await frames(2)
	check(hand.item == &"knife", "Maza y daga")
	check(not hand.available(hand.GRIP, &"knife", player.inventory) and not hand.available(hand.GRIP, &"baton", player.inventory), "Las cortas no se toman con las dos manos")
	player.movement_input.tap(&"unarmed")
	await until(func() -> bool: return player._weapons.equipped == &"unarmed", 2.0)
	await frames(2)
	check(hand.item == hand.FREE, "A puños no queda nada en la secundaria")


func _defeats() -> void:
	await open(1)
	var bot := still(arena.brains[0])
	bot.global_position = Vector3(8, 0, 12)
	bot.inventory.add(&"katana")
	bot.inventory.add(&"knife")
	bot.inventory.add(&"shield")
	bot.equip(&"katana")
	bot.body_armor.wear(&"helm", 30.0)
	await frames(5)
	bot.take_damage(500.0)
	await frames(5)
	var dropped := get_nodes_in_group(Pickup.GROUP).filter(func(p: Pickup) -> bool: return p.dropped_ammo >= 0)
	var spoils := dropped.map(func(p: Pickup) -> String: return p.item)
	spoils.sort()
	check(spoils == ["helm", "katana", "knife", "shield"], "Suelta todo lo que llevaba (%s)" % [spoils])
	check(bot.inventory.items().is_empty() and bot.body_armor.total() == 0.0, "Y no se queda con nada")
	check(dropped.all(func(p: Pickup) -> bool: return absf(p.global_position.y) < 0.05 and p.global_position.distance_to(bot.global_position) < 2.0), "Queda en el suelo, alrededor")
	for i in dropped.size():
		# De camino a una puede recoger otra.
		if is_instance_valid(dropped[i]):
			player.global_position = dropped[i].global_position
			await frames(4)
	check(player.inventory.has(&"katana") and player.inventory.has(&"knife") and player.inventory.has(&"shield"), "Y otro puede recogerlo")
	check(is_equal_approx(player.body_armor.total(), 30.0), "La armadura conserva los puntos que le quedaban")
	check(not dropped.any(func(p: Variant) -> bool: return is_instance_valid(p)), "Lo soltado no vuelve a aparecer")
	check(await until(func() -> bool: return bot.vitality.is_conscious(), arena.bot_respawn_delay + 1.0), "Reaparece")
	await frames(3)
	check(bot.inventory.items().is_empty() and bot._weapons.equipped == &"unarmed" and not bot.has_shield(), "A puños otra vez")
	player.take_damage(500.0)
	check(await until(func() -> bool: return arena.falls[player] == 1 and player.vitality.is_conscious(), arena.player_respawn_delay + 1.0), "El jugador reaparece")
	await frames(3)
	check(player.inventory.items().is_empty() and player._weapons.equipped == &"unarmed", "El jugador también pierde lo suyo")


## Partida completa entre bots, con el jugador fuera.
func _bots() -> void:
	await open(5)
	player.set_physics_process(false)
	player.global_position = Vector3(0, 60, 0)
	var used := {}
	var hits := {}
	var shields := 0
	var wrong := 0
	var modes := {"par": 0, "doble": 0}
	for brain: Brain in arena.brains:
		brain.body._melee.hit_landed.connect(func(_target: Node3D, _result: int) -> void:
			var id: StringName = brain.body._melee.strike.tech.get("weapon", &"unarmed")
			hits[id] = hits.get(id, 0) + 1)
	var worst := 0
	for i in 60 * 90:
		await physics_frame
		for brain: Brain in arena.brains:
			var body := brain.body
			used[body._weapons.equipped] = true
			worst = maxi(worst, brain._stuck_count)
			modes.par += int(body._melee.off_weapon != &"")
			modes.doble += int(body._melee.both_hands)
			if body.has_shield():
				shields += 1
				if Strikes.is_long(body._main_hand()):
					wrong += 1
	print("Golpes por arma: ", hits, ". Derribos: ", arena.knockouts.values(), ". Atasco: ", worst, ". Escudo (pasos): ", shields, ". Manos (pasos): ", modes)
	check(modes.par > 0 or modes.doble > 0, "Usan las dos manos (%s)" % modes)
	check(used.size() >= 5, "Usan armas variadas (%s)" % [used.keys()])
	var armed_hits := 0
	for id in hits:
		if id != &"unarmed":
			armed_hits += hits[id]
	check(armed_hits > 10, "Golpean con ellas (%s)" % hits)
	check(shields > 0 and wrong == 0, "Usan el escudo solo con una mano (%d)" % wrong)
	check(arena.knockouts.values().reduce(func(sum: int, n: int) -> int: return sum + n, 0) >= 3, "Se derriban entre ellos")
	check(worst < 6, "Nadie se queda atascado (%d)" % worst)
