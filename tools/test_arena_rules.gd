extends SceneTree
## godot --headless --fixed-fps 60 --script tools/test_arena_rules.gd [-- seccion ...]
## PRESET=2 en el entorno juega solo esa combinación en `partida`.
## Arena configurable: opciones y combinaciones, lo que cambia cada regla, el inventario
## realista y bots que juegan con todas. Secciones: reglas, modos, peso, cargadores, partida.

const ItemModels = preload("res://scripts/inventory/item_models.gd")
const Rules = preload("res://scripts/arena/arena_rules.gd")
const Keys = preload("res://scripts/bots/bot_input.gd")
const Pickup = preload("res://scripts/shooter/shooter_pickup.gd")
const Floor = preload("res://scripts/shooter/shooter_catalog.gd")
const Items = preload("res://scripts/inventory/item_catalog.gd")
const Abilities = preload("res://scripts/player/abilities/ability_catalog.gd")
const Upgrades = preload("res://scripts/progression/progression_catalog.gd")
const Guns = preload("res://scripts/player/weapons/gun_catalog.gd")
const W = Rules.Weapons

var failures := 0
var checks := 0
var arena
var player


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(int(OS.get_environment("BOT_SEED")) if OS.has_environment("BOT_SEED") else 11)
	# Lo que el jugador tenga guardado no se toca.
	Rules.path = "user://arena_test.cfg"
	var only := OS.get_cmdline_user_args()
	for section in [["reglas", _options], ["modos", _modes], ["peso", _weight], ["cargadores", _magazines], ["partida", _match]]:
		if only.is_empty() or section[0] in only:
			await section[1].call()
	if arena:
		arena.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Rules.path))
	await process_frame
	print("Arena configurable. Comprobaciones: ", checks, ". Fallos: ", failures)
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


func open(changes: Dictionary, quiet := true) -> void:
	if arena:
		arena.free()
	Rules.current = Rules.DEFAULTS.duplicate()
	Rules.current.merge(changes, true)
	arena = load(Rules.scene()).instantiate()
	player = arena.get_node("Player")
	var keys := Keys.new()
	player.add_child(keys)
	player.movement_input = keys
	root.add_child(arena)
	check(await until(func() -> bool: return arena.is_ready, 3.0), "La malla queda lista")
	if quiet:
		for brain in arena.brains:
			brain.process_mode = Node.PROCESS_MODE_DISABLED
			brain.input.release_all()


func on_floor() -> Dictionary:
	var counts := {}
	for pickup: Pickup in get_nodes_in_group(Pickup.GROUP):
		counts[pickup.item] = int(counts.get(pickup.item, 0)) + 1
	return counts


func kinds() -> Array:
	var found := []
	for id in on_floor():
		var kind: int = Floor.ITEMS[StringName(id)].kind
		if kind not in found:
			found.append(kind)
	return found


## Que no haya quedado dentro de una pared ni bajo el suelo.
func check_clear(pickup: Pickup, label: String) -> void:
	var query := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.3
	query.shape = ball
	query.transform.origin = pickup.global_position + Vector3.UP * 0.6
	query.collision_mask = 1
	var hits := root.get_world_3d().direct_space_state.intersect_shape(query).filter(func(hit: Dictionary) -> bool:
		return not hit.collider is CharacterBody3D and not hit.collider is RigidBody3D)
	check(hits.is_empty(), "%s: %s no está dentro de nada (%s)" % [label, pickup.item, pickup.global_position])


func pickup_of(item: String) -> Pickup:
	for pickup: Pickup in get_nodes_in_group(Pickup.GROUP):
		if pickup.item == item and pickup.is_available():
			return pickup
	return null


# =============================================================================

func _options() -> void:
	for option in Rules.OPTIONS:
		check(Rules.DEFAULTS.has(option.id), "%s tiene un valor de partida" % option.name)
		check(option.values.any(func(row: Array) -> bool: return row[0] == Rules.DEFAULTS[option.id]), "Y es uno de los que se pueden elegir")
	for place in Rules.SCENES:
		check(ResourceLoader.exists(Rules.SCENES[place]), "Existe %s" % Rules.SCENES[place])
	Rules.current = Rules.DEFAULTS.duplicate()
	check(Rules.preset() == 0, "Se empieza con la primera combinación")
	for i in Rules.PRESETS.size():
		check(Rules.preset() == i, "Combinación %s" % Rules.PRESETS[i].name)
		Rules.step_preset(1)
	check(Rules.preset() == 0, "Y da la vuelta")
	Rules.step(Rules.OPTIONS[2], 1)
	check(Rules.current.powers == false and Rules.preset() == -1, "Cambiar una regla la hace a tu medida")
	Rules.step(Rules.OPTIONS.filter(func(option: Dictionary) -> bool: return option.id == &"bots")[0], -1)
	check(Rules.current.bots == 4, "Hacia atrás también")
	Rules.save()
	Rules.current = Rules.DEFAULTS.duplicate()
	Rules.load_saved()
	check(Rules.current.powers == false and Rules.current.bots == 4, "Lo elegido se guarda")
	var file := ConfigFile.new()
	file.set_value(Rules.SECTIONS[Rules.Mode.FRAGS], "bots", 99)
	file.set_value(Rules.SECTIONS[Rules.Mode.FRAGS], "weapons", "nada")
	file.save(Rules.path)
	Rules.current = Rules.DEFAULTS.duplicate()
	Rules.load_saved()
	check(Rules.current == Rules.DEFAULTS, "Un valor que ya no existe no se usa")


func _modes() -> void:
	for place in Rules.SCENES:
		for weapons in [W.ALL, W.GUNS, W.MELEE, W.FISTS]:
			await open({&"place": place, &"weapons": weapons, &"bots": 2, &"frags": 15, &"difficulty": 2})
			var label := "%d/%d" % [place, weapons]
			var found := kinds()
			var guns: bool = weapons in [W.ALL, W.GUNS]
			check(arena.fighters.size() == 3 and arena.frag_limit == 15 and arena.brains[0].level.name == "Difícil", "%s: bots, meta y dificultad" % label)
			check((Floor.Kind.WEAPON in found) == guns, "%s: armas de fuego en el suelo solo si toca" % label)
			check((Floor.Kind.MELEE in found) == (weapons in [W.ALL, W.MELEE]), "%s: armas de mano solo si toca" % label)
			check((Floor.Kind.AMMO in found) == guns and (Floor.Kind.GRENADE in found) == guns, "%s: munición y granadas, con las de fuego" % label)
			check((Floor.Kind.SHIELD in found) == (weapons != W.FISTS), "%s: a puños no hay escudos" % label)
			check(Floor.Kind.PACK not in found, "%s: sin peso no hay mochilas" % label)
			for body in arena.fighters:
				check(body.inventory.items() == ([&"pistol"] if guns else []), "%s: %s parte con lo suyo" % [label, body.name])
				check(body._weapons.equipped == (&"pistol" if guns else &"unarmed"), "%s: y lo lleva en la mano" % label)
				check(body.max_stamina == Upgrades.BASE.max_stamina and body.abilities.owned().is_empty(), "%s: con progresión, todos débiles" % label)
			for node in ["ThrowHint", "InventoryMenu", "BotHud", "StatusPanel"]:
				check(arena.has_node("Instructions/" + node), "%s: el HUD tiene %s" % [label, node])
			check(not arena.has_node("Instructions/InventoryPanel"), "%s: sin barra de carga" % label)
			for pickup: Pickup in get_nodes_in_group(Pickup.GROUP):
				var path: PackedVector3Array = arena.find_path(player.global_position, pickup.global_position)
				check(not path.is_empty() and path[-1].distance_to(pickup.global_position) < 0.9, "%s: hay camino hasta %s" % [label, pickup.item])
				check_clear(pickup, label)
	# Sin progresión, con poderes: todos completos desde el principio.
	await open({&"powers": true, &"progression": false, &"bots": 2})
	for body in arena.fighters:
		check(body.max_stamina == 100.0 and body.abilities.rank(Abilities.LIGHTNING) == arena.POWER_RANK, "%s: fuerza completa y poderes" % body.name)
		check(body.abilities.rank(Abilities.ACROBATICS) == 4, "%s: acrobacias completas" % body.name)
	check(arena.upgrades == null, "Sin menú de mejoras")
	arena._revive(player)
	check(player.abilities.rank(Abilities.LIGHTNING) == arena.POWER_RANK, "Se conservan al reaparecer")
	# Sin poderes, con progresión.
	await open({&"powers": false, &"progression": true, &"bots": 3})
	check(Abilities.LIGHTNING not in arena.offered and &"fuerza" in arena.offered and Abilities.ACROBATICS in arena.offered, "Se mejoran atributos y acrobacias")
	check(&"cuerpo_a_cuerpo" in arena.offered and (&"armas_de_fuego" in arena.offered) == arena.has_guns and (&"armaduras" in arena.offered) == arena.rules.armor, "Y las ramas de combate que sirven con esas reglas")
	check(not arena.upgrades.rows.has(Abilities.LIGHTNING) and not arena.upgrades.rows.has(Abilities.SUPER_JUMP) and arena.upgrades.rows.has(&"fuerza"), "El menú no ofrece poderes")
	for i in 3:
		check(arena._bot_upgrades(i).all(func(id: StringName) -> bool: return id in arena.offered), "Los bots tampoco los compran")
	# Ni poderes ni progresión.
	await open({&"powers": false, &"progression": false, &"bots": 1, &"free_for_all": false})
	check(player.abilities.owned().is_empty() and player.abilities.rank(Abilities.SHOVE) == 0, "Nadie tiene poderes")
	check(arena.rivals_of(arena.brains[0].body) == [player], "Todos contra ti")


## Pone al jugador encima de algo del suelo y pulsa F.
func take(item: String) -> bool:
	var pickup := pickup_of(item)
	if pickup == null:
		return false
	player.global_position = pickup.global_position + Vector3(0, 0.05, 0.2)
	player.velocity = Vector3.ZERO
	await frames(3)
	if arena.offer != pickup:
		return false
	player.movement_input.tap(&"function")
	await frames(3)
	return not pickup.is_available()


func _weight() -> void:
	for weapons in [W.ALL, W.GUNS, W.MELEE, W.FISTS]:
		for place in Rules.SCENES:
			await open({&"weapons": weapons, &"place": place, &"realistic": true, &"bots": 1})
			var found := on_floor()
			check(found.get("backpack", 0) == arena.PACKS and found.has("medkit") and found.has("plate"), "%d/%d: mochilas, botiquines y blindaje" % [place, weapons])
			check(arena.has_node("Instructions/InventoryPanel"), "Con barra de carga")
			for pickup: Pickup in get_nodes_in_group(Pickup.GROUP):
				check_clear(pickup, "%d/%d" % [place, weapons])
				var body: AABB = pickup._visual.transform * ItemModels.bounds(pickup._visual)
				check(pickup.lying and absf(body.position.y) < 0.03 and body.size.y < 0.36 and Vector2(body.get_center().x, body.get_center().z).length() < 0.02,
					"%d/%d: %s está tirado en el suelo (%s)" % [place, weapons, pickup.item, body])
				for marker in arena.get_node("BotSpawns").get_children():
					check(marker.global_position.distance_to(pickup.global_position) > Pickup.REACH or not pickup.name.begins_with("Extra"), "Nadie reaparece encima de %s" % pickup.name)
	await open({&"weapons": W.GUNS, &"realistic": true, &"powers": false, &"progression": false, &"bots": 1})
	check(player.inventory.total_capacity() == arena.REALISTIC_CARRY, "Capacidad corta")
	check(player.carried_weight() < 1.5 and player.load_effect(Items.Effect.SPEED) == 1.0, "Con la pistola vas ligero")
	# Pasar por encima no basta.
	var rifle := pickup_of("rifle")
	player.global_position = rifle.global_position + Vector3(0, 0.05, 0.2)
	await frames(10)
	check(not player.inventory.has(&"rifle") and arena.offer == rifle, "Pasar por encima solo lo ofrece")
	var light: float = player.carried_weight()
	player.movement_input.tap(&"function")
	await frames(3)
	check(player.inventory.has(&"rifle") and not rifle.is_available(), "F lo recoge")
	var rounds: int = player._weapons.rounds(&"rifle")
	check(absf(player.carried_weight() - light - Items.weight(&"rifle") - rounds * 0.025) < 0.01, "Pesan el arma y sus balas (%.2f kg)" % player.carried_weight())
	check(await take("plate"), "Coraza")
	check(absf(player.worn_weight() - 8.0) < 0.01, "La coraza pesa puesta")
	check(player.is_overloaded() and not player._sprint_requested() and player.load_effect(Items.Effect.SPEED) < 0.8, "Con rifle y coraza vas sobrecargado (%.2f)" % player.load_ratio())
	check(await take("backpack"), "Mochila")
	check(not player.is_overloaded() and player.load_ratio() < 0.7, "Con la mochila ya no (%.2f)" % player.load_ratio())
	check(await take("medkit"), "Botiquín")
	check(player.inventory.count(&"medkit") == 1, "El botiquín se guarda")
	# Soltar el arma con sus balas y volver a cogerla.
	var before: float = player.carried_weight()
	player.equip(&"unarmed")
	var dropped = player.drop_item(&"rifle")
	check(dropped.rounds == rounds and player.carried_weight() < before - 3.5, "Soltar el rifle aligera")
	check(player.pick_up(dropped) == 1 and player._weapons.rounds(&"rifle") == rounds, "Al recogerlo vuelve con sus balas")
	# Usar el botiquín.
	player.vitality.take_damage(20.0, 30.0)
	var health: float = player.vitality.available()
	player.choose_off_hand(&"medkit")
	await frames(60)
	player.movement_input.tap(&"function")
	check(await until(func() -> bool: return player.vitality.available() > health + 30.0, 3.0), "F lo usa y cura")
	check(player.inventory.count(&"medkit") == 0, "Y se gasta")
	player.armor = 0.0
	check(player.worn_weight() == 0.0, "Sin blindaje no pesa")
	arena._revive(player)
	check(player.inventory.items() == [&"pistol", &"bandage"], "Al caer se pierde todo")
	# El bot mira el peso: cargado, no quiere la coraza; con la mochila, sí.
	var bot = arena.brains[0].body
	bot.inventory.add(&"rifle")
	bot.inventory.add(&"shotgun")
	var plate: Pickup
	for pickup: Pickup in get_nodes_in_group(Pickup.GROUP):
		if pickup.item == "plate":
			plate = pickup
	check(plate.worth(bot) > 0.0 and plate.appeal(bot) == 0.0, "Un bot cargado deja la coraza")
	bot.inventory.add(&"backpack")
	check(plate.appeal(bot) > 0.0, "Con mochila le interesa")
	bot.inventory.remove(&"backpack")
	bot._weapons.ammo[&"rifle"] = 10
	bot._weapons.ammo[&"shotgun"] = 0
	arena.brains[0]._lighten()
	check(not bot.inventory.has(&"shotgun") and bot.inventory.has(&"rifle"), "Suelta primero el arma sin balas")


func _shoot() -> void:
	player.movement_input.set_held(&"attack", true)
	await frames(2)
	player.movement_input.set_held(&"attack", false)


## Con el inventario realista, todas las armas de fuego recargan de lo que lleves suelto.
func _magazines() -> void:
	await open({&"weapons": W.GUNS, &"realistic": true, &"powers": false, &"progression": false, &"bots": 1})
	var w = player._weapons
	for id: StringName in [&"rifle", &"shotgun", &"smg", &"launcher", &"rail"]:
		var gun: Dictionary = w.GUNS[id]
		arena._reset_loadout(player)
		player.inventory.add(id)
		w.set_rounds(id, int(gun.capacity) + 2)
		check(w.magazine(id) == gun.capacity and w.ammo[id] == gun.capacity and w.spare[id] == 2, "%s: el cargador lleno y el resto suelto" % id)
		player.equip(id)
		w.finish_switch()
		await frames(5)
		w.ammo[id] = 1
		player.movement_input.tap(&"reload-grab")
		await frames(4)
		check(w.reload_left > 0.0, "%s: R recarga" % id)
		await frames(int(float(gun.reload) * 60.0) + 6)
		check(w.ammo[id] == mini(3, gun.capacity) and w.spare[id] == 0, "%s: carga solo lo que le queda (%d + %d)" % [id, w.ammo[id], w.spare[id]])
		player.movement_input.tap(&"reload-grab")
		await frames(4)
		check(w.reload_left == 0.0, "%s: sin repuesto no recarga" % id)
		# Al vaciarse recarga sola; si no queda nada, sale la pistola.
		w.set_rounds(id, int(gun.capacity) * 2)
		w.ammo[id] = 0
		await frames(3)
		check(w.equipped == id and w.reload_left > 0.0, "%s: vacía, recarga sola" % id)
		w.set_rounds(id, 0)
		w.reload_left = 0.0
		await frames(60)
		check(w.equipped == &"pistol", "%s: sin balas pasa a la pistola" % id)
	# Disparar gasta el cargador, no lo suelto.
	arena._reset_loadout(player)
	player.vitality.revive()
	check(await take("rifle"), "Recoge un rifle")
	w.finish_switch()
	await frames(40)
	check(w.equipped == &"rifle" and w.ammo[&"rifle"] == 5 and w.spare[&"rifle"] == 5, "Viene cargado y con repuesto")
	var kg: float = player.carried_weight()
	await _shoot()
	await frames(4)
	check(w.ammo[&"rifle"] == 4 and w.spare[&"rifle"] == 5, "Un disparo gasta el cargador")
	check(player.carried_weight() < kg, "Y aligera")
	check(await take("rifle_ammo"), "Recoge munición")
	check(w.ammo[&"rifle"] == 4 and w.spare[&"rifle"] == 15, "La munición va al repuesto")
	# Soltarla y recogerla no es una recarga.
	player.equip(&"unarmed")
	var dropped = player.drop_item(&"rifle")
	check(w.rounds(&"rifle") == 0 and player.pick_up(dropped) == 1, "La suelta y la recoge")
	check(w.ammo[&"rifle"] == 4 and w.spare[&"rifle"] == 15, "Vuelve como estaba (%d + %d)" % [w.ammo[&"rifle"], w.spare[&"rifle"]])
	arena._revive(player)
	check(w.rounds(&"rifle") == 0 and w.ammo[&"pistol"] == 10, "Al caer se pierde la munición")
	# Un bot también recarga.
	var brain = arena.brains[0]
	var bot = brain.body
	bot.inventory.add(&"rifle")
	bot._weapons.set_rounds(&"rifle", 12)
	bot._weapons.ammo[&"rifle"] = 0
	bot._weapons.spare[&"rifle"] = 12
	bot.global_position = player.global_position + Vector3(0, 0, -7)
	brain.process_mode = Node.PROCESS_MODE_INHERIT
	check(await until(func() -> bool: return bot._weapons.ammo[&"rifle"] > 0, 8.0), "Un bot recarga su rifle")
	# Sin peso, todo sigue igual.
	await open({&"weapons": W.GUNS, &"realistic": false, &"bots": 1})
	check(player._weapons.magazine(&"rifle") == 30 and not player._weapons.magazines and not pickup_of("rifle").lying, "Con el inventario libre no se recarga ni hay cosas tiradas")


## Cada combinación, jugada por los bots: se derriban, se mueven y nadie se queda atascado.
func _match() -> void:
	var chosen := OS.get_environment("PRESET")
	for i in Rules.PRESETS.size():
		if chosen != "" and int(chosen) != i:
			continue
		var rules: Dictionary = Rules.PRESETS[i].rules.duplicate()
		rules.merge({&"bots": 5, &"frags": 50, &"difficulty": 2}, true)
		await open(rules, false)
		player.global_position = Vector3(0, -3, 0)
		arena._leave_map(player)
		var start := {}
		for brain in arena.brains:
			start[brain] = brain.body.global_position
		await frames(60 * 40)
		var falls := 0
		var used := {}
		for brain in arena.brains:
			falls += arena.falls[brain.body]
			for id in brain.powers.used:
				used[id] = int(used.get(id, 0)) + brain.powers.used[id]
			check(brain.body.global_position.distance_to(start[brain]) > 0.5 or arena.falls[brain.body] > 0, "%s se mueve" % brain.label)
			check(brain.body.inventory.count(&"pistol") <= 2 * int(arena.has_guns), "Nadie lleva lo que no toca")
		check(falls > 0, "%s: hay derribos" % Rules.PRESETS[i].name)
		check(used.is_empty() == not (rules.powers and not rules.progression) or rules.progression, "%s: poderes solo si los hay" % Rules.PRESETS[i].name)
		print("  %s: %d caídas en 40 s, poderes %s" % [Rules.PRESETS[i].name, falls, used])
