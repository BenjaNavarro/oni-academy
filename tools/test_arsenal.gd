extends "res://tools/test_new_weapons.gd"
## godot --headless --fixed-fps 60 --script tools/test_arsenal.gd
## Espada de dos manos, luma, cuchilla, vibrokatana, escudo antidisturbios y munición por tipo.

const Turn = preload("res://scripts/player/turn_weight.gd")
const Pickup = preload("res://scripts/shooter/shooter_pickup.gd")
const GunArena = preload("res://scenes/gun_arena.tscn")
const MoveMap = preload("res://scenes/movement_test.tscn")
const BLADES: Array[StringName] = [&"longsword", &"luma", &"cleaver", &"vibro"]


func _run() -> void:
	_catalogs()
	await _sword()
	await _hit_all()
	await _pairs()
	await _vibro()
	await _riot()
	await _by_type()
	await _off_hand_ammo()
	await _crates()
	await _map()
	if is_instance_valid(stage):
		stage.free()
	await process_frame
	print("Arsenal. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func cut(id: StringName) -> Dictionary:
	return Melee.technique(Melee.WEAPONS[id].kind, Melee.Cut.LEFT, false, false, null, id)


func _catalogs() -> void:
	for id in BLADES + ([&"riot_shield"] as Array[StringName]):
		check(Items.has(id) and Floor.ITEMS.has(id), "%s: catálogos" % id)
		check(id == &"riot_shield" or (InputMap.has_action(id) and id in PlayerInput.ACTIONS), "%s: tecla" % id)
	for gun: StringName in Guns.GUNS:
		check(Items.has(Guns.ammo_of(gun)) and Items.kind(Guns.ammo_of(gun)) == Items.Kind.SUPPLY, "%s: tiene su munición" % gun)
		check(Items.stack_limit(Guns.ammo_of(gun)) >= Guns.GUNS[gun].capacity, "%s: cabe una recarga entera" % gun)
	check(Guns.ammo_of(&"shotgun") != Guns.ammo_of(&"rifle") and Guns.ammo_of(&"smg") == Guns.ammo_of(&"pistol"), "Cada tipo, la suya")


## Igual de rápida que la katana, y siempre a dos manos.
func _sword() -> void:
	var sword := cut(&"longsword")
	var katana := cut(&"katana")
	for phase in ["windup", "active", "recover"]:
		check(absf(sword[phase] - katana[phase]) < 0.003, "%s: %.3f y %.3f s" % [phase, sword[phase], katana[phase]])
	await open(&"longsword")
	player.inventory.add(&"knife")
	check(OffHand.two_handed(&"longsword") and not player._off_hand.available(&"knife", &"longsword", player.inventory), "Nada en la otra mano")
	check(player.turn_limit() == INF, "No frena el giro")
	player.inventory.add(&"shield")
	player.toggle_shield()
	await frames(80)
	check(player._weapons.equipped == &"unarmed" and player.has_shield(), "Sacar el escudo la guarda")


func _hit_all() -> void:
	var dealt := {}
	for id in BLADES:
		var rival = await open(id, 1.0, true)
		player.movement_input.tap(&"attack")
		await until(func() -> bool: return player._melee.strike.is_busy(), 0.3)
		check(player._melee.strike.tech.get("weapon") == id, "Golpea con %s" % id)
		check(is_equal_approx(player._weapons.pose.model.rod_length, player._melee.strike.tech.reach), "%s: el modelo mide lo que alcanza" % id)
		await until(func() -> bool: return not player._melee.strike.is_busy(), 1.5)
		dealt[id] = rival.vitality.max_vitality - rival.vitality.available()
		check(dealt[id] > 0.0, "%s hiere" % id)
	check(dealt[&"luma"] < dealt[&"cleaver"], "La luma hiere menos que la cuchilla (%s)" % dealt)
	check(cut(&"luma").topple > cut(&"baton").topple and cut(&"luma").stamina < cut(&"baton").stamina, "La luma desequilibra y cansa poco")


func _pairs() -> void:
	for id: StringName in [&"luma", &"cleaver"]:
		await open(id)
		player.inventory.add(id)
		check(player.choose_off_hand(id), "%s: una en cada mano" % id)
		await frames(20)
		player.movement_input.tap(&"function")
		check(await until(func() -> bool: return player._melee.strike.is_busy(), 0.4) and player._melee.strike.tech.off_hand, "%s: F golpea con la otra" % id)
	await open(&"vibro")
	player.inventory.add(&"luma")
	check(player.choose_off_hand(OffHand.GRIP) and player.choose_off_hand(&"luma"), "La vibrokatana va a dos manos o con un arma corta")


## Con la misma armadura, la vibrokatana entra más que la katana.
func _vibro() -> void:
	var passed := {}
	for id: StringName in [&"katana", &"vibro"]:
		var rival = await open(id, 1.2, true)
		for piece: StringName in [&"helm", &"plate", &"greaves"]:
			rival.body_armor.wear(piece)
		player.movement_input.tap(&"attack")
		await until(func() -> bool: return player._melee.strike.is_busy(), 0.3)
		await until(func() -> bool: return not player._melee.strike.is_busy(), 1.5)
		var hurt: float = rival.vitality.max_vitality - rival.vitality.available()
		passed[id] = hurt / float(cut(id).trauma)
		check(hurt > 0.0, "%s acierta" % id)
	check(passed[&"vibro"] > passed[&"katana"] * 1.2, "Se salta parte de la armadura (%s)" % passed)


func _riot() -> void:
	var left := {}
	for id: StringName in OffHand.Shields.SHIELDS:
		var rival = await open(&"pistol", 6.0, true)
		rival.inventory.add(id)
		rival.toggle_shield()
		check(rival.has_shield() and rival._off_hand.item == id, "%s: en la mano" % id)
		rival.movement_input.set_held(&"block-aim", true)
		player.movement_input.set_held(&"block-aim", true)
		await frames(40)
		var life: float = rival.vitality.available()
		var energy: float = rival.stamina
		player.movement_input.tap(&"attack")
		await until(func() -> bool: return not hits.is_empty(), 1.0)
		await frames(2)
		check(not hits.is_empty() and rival.vitality.available() == life, "%s: para la bala" % id)
		left[id] = energy - rival.stamina
		left[String(id) + "_turn"] = rival.turn_limit()
	check(left[&"riot_shield"] > left[&"shield"], "Al de plástico le cuestan más las balas (%s)" % left)
	check(left["riot_shield_turn"] > left["shield_turn"], "Y deja girar antes")
	# Un golpe, en cambio, le cuesta menos.
	var spent := {}
	for id: StringName in OffHand.Shields.SHIELDS:
		var rival = await open(&"baton", 1.2, true)
		rival.inventory.add(id)
		rival.toggle_shield()
		rival.movement_input.set_held(&"block-aim", true)
		await frames(40)
		var life: float = rival.vitality.available()
		var energy: float = rival.stamina
		player.movement_input.tap(&"attack")
		await until(func() -> bool: return rival.stamina < energy, 1.0)
		spent[id] = energy - rival.stamina
		check(rival.vitality.available() == life and spent[id] > 0.0, "%s: para el golpe" % id)
	check(spent[&"riot_shield"] < spent[&"shield"], "Los golpes le cuestan menos (%s)" % spent)


func reload(seconds: float) -> void:
	player.movement_input.tap(&"reload-grab")
	await frames(ceili(seconds * 60.0) + 8)


## Con `uses_stock`, cada arma recarga de la suya y de ninguna otra.
func _by_type() -> void:
	for gun: StringName in Guns.GUNS:
		await open(gun)
		var w = player._weapons
		w.uses_stock = true
		var data: Dictionary = Guns.GUNS[gun]
		var type := Guns.ammo_of(gun)
		for other in [&"pistol_ammo", &"shells"]:
			if other != type:
				player.inventory.add(other, 20)
		w.ammo[gun] = 0
		check(not w.can_reload(gun), "%s: sin la suya no recarga" % gun)
		await reload(0.2)
		check(w.reload_left == 0.0 and w.ammo[gun] == 0, "%s: R no hace nada" % gun)
		var given := mini(int(data.capacity) + 1, Items.stack_limit(type))
		player.inventory.add(type, given)
		await reload(data.reload)
		check(w.ammo[gun] == data.capacity and player.inventory.count(type) == given - data.capacity, "%s: gasta %s (%d y quedan %d)" % [gun, type, w.ammo[gun], player.inventory.count(type)])
	# Con menos de un cargador, entra lo que hay.
	await open(&"rifle")
	player._weapons.uses_stock = true
	player._weapons.ammo[&"rifle"] = 1
	player.inventory.add(&"rifle_ammo", 2)
	await reload(Guns.GUNS[&"rifle"].reload)
	check(player._weapons.ammo[&"rifle"] == 3 and not player.inventory.has(&"rifle_ammo"), "Carga solo lo que queda")
	# Sin la opción, no se acaba.
	await open(&"rifle")
	player._weapons.ammo[&"rifle"] = 0
	await reload(Guns.GUNS[&"rifle"].reload)
	check(player._weapons.ammo[&"rifle"] == 5, "Sin la opción, reserva sin límite")


func _off_hand_ammo() -> void:
	await open(&"pistol")
	player._weapons.uses_stock = true
	player.inventory.add(&"pistol")
	player.choose_off_hand(&"pistol")
	await frames(10)
	player._off_hand.ammo = 0
	player._weapons.ammo[&"pistol"] = 0
	await reload(0.2)
	check(player._off_hand.reload_left == 0.0, "La segunda tampoco recarga de la nada")
	player.inventory.add(&"pistol_ammo", 14)
	await reload(1.05)
	check(player._off_hand.ammo + player._weapons.ammo[&"pistol"] == 14 and not player.inventory.has(&"pistol_ammo"), "Las dos se reparten lo que hay")


## Las cajas de la arena van de un tipo a otro y solo sirven a las armas del suyo.
func _crates() -> void:
	stage.free()
	stage = GunArena.instantiate()
	root.add_child(stage)
	await until(func() -> bool: return stage.is_ready, 3.0)
	for brain in stage.brains:
		brain.process_mode = Node.PROCESS_MODE_DISABLED
	player = stage.player
	var crates := get_nodes_in_group(Pickup.GROUP).filter(func(p: Pickup) -> bool: return not p.types.is_empty())
	check(crates.size() == 4 and crates.all(func(p: Pickup) -> bool: return p.item != "ammo"), "Todas tienen un tipo")
	var seen := {}
	for turn in 5:
		for crate: Pickup in crates:
			seen[crate.item] = true
			crate.restore()
	check(seen.size() == crates[0].types.size(), "Salen todos los tipos: %s" % [seen.keys()])
	player.inventory.add(&"rifle")
	player.inventory.add(&"shotgun")
	var crate: Pickup = crates[0]
	crate.types = []
	crate.item = "rifle_ammo"
	check(crate.give(player) and player._weapons.rounds(&"rifle") > 0 and player._weapons.rounds(&"shotgun") == 0, "La de rifle no carga la escopeta")
	crate.restore()
	crate.item = "bolts"
	check(crate.worth(player) == 0.0, "Sin ballesta, los virotes no se recogen")


func _map() -> void:
	stage.free()
	stage = MoveMap.instantiate()
	root.add_child(stage)
	await frames(60)
	check(stage.get_node("Player")._weapons.uses_stock, "En el mapa de movimiento se gasta la munición")
	var found := {}
	for item in get_nodes_in_group(&"inventory_items"):
		found[item.item_id] = item
	for id in BLADES + ([&"riot_shield"] as Array[StringName]):
		check(found.has(id) and found[id].global_position.y > -0.05, "%s: en el suelo del mapa" % id)
	for gun: StringName in Guns.GUNS:
		check(found.has(Guns.ammo_of(gun)), "Hay munición de %s" % gun)
