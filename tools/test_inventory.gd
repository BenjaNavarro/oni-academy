extends "res://tools/test_object_carry.gd"
## godot --headless --fixed-fps 60 --script tools/test_inventory.gd

const Inventory = preload("res://scripts/inventory/inventory.gd")
const ItemCatalog = preload("res://scripts/inventory/item_catalog.gd")
const Stats = preload("res://scripts/stats/character_stats.gd")
const WeaponPickup = preload("res://scripts/inventory/weapon_pickup.gd")


func _run() -> void:
	_rules()
	await _player()
	await _throwing()
	await _panel()
	if stage:
		stage.free()
	await process_frame
	print("Inventario. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func near(a: float, b: float, eps := 0.001) -> bool:
	return absf(a - b) <= eps


func _rules() -> void:
	var inv := Inventory.new({&"pistol": 1, &"rifle": 1})
	var signals := [0]
	inv.changed.connect(func() -> void: signals[0] += 1)
	check(near(inv.total_weight(), 4.7), "El peso suma los objetos")
	check(inv.add(&"pistol") == 0 and inv.count(&"pistol") == 1, "Un arma no se apila")
	check(inv.add(&"granada_inventada") == 0, "Un id fuera del catálogo se rechaza")
	check(signals[0] == 0, "Sin cambios no se emite la señal")
	check(inv.remove(&"rifle") == 1 and not inv.has(&"rifle") and signals[0] == 1, "Quitar avisa del cambio")
	check(inv.remove(&"rifle") == 0, "No se quita lo que no está")
	check(inv.items() == [&"pistol"], "La lista sigue el orden del catálogo")

	inv.capacity = 2.0
	check(near(inv.load_ratio(), 0.45) and inv.load_level() == ItemCatalog.Load.MEDIUM, "La carga se mide contra la capacidad")
	inv.add(&"staff")
	check(inv.load_level() == ItemCatalog.Load.OVERLOADED and inv.load_ratio() > 1.0, "Se puede exceder la capacidad")
	check(ItemCatalog.load_level(0.0) == ItemCatalog.Load.LIGHT and ItemCatalog.load_level(1.0) == ItemCatalog.Load.HEAVY, "Límites de los niveles")

	var weak := Stats.new()
	var strong := Stats.new({&"fuerza": 200.0})
	check(near(weak.carry_capacity_multiplier(), 1.0), "Sin Fuerza no hay bonus de carga")
	check(strong.carry_capacity_multiplier() > 1.3, "La Fuerza aumenta la capacidad")


func _player() -> void:
	fixture()
	await frames(10)
	var inv = player.inventory
	var w = player._weapons
	check(inv.items().size() == 4, "El jugador empieza con las cuatro armas de prueba")
	check(near(inv.total_weight(), 7.1), "Peso inicial de las armas")
	check(near(inv.capacity, player.carry_capacity * player.stats.carry_capacity_multiplier()), "La capacidad sale del Player y la Fuerza")

	player.stats.train(&"fuerza", 500.0)
	await frames(1)
	check(inv.capacity > player.carry_capacity, "Entrenar Fuerza sube la capacidad")

	tap(KEY_2)
	await frames(5)
	check(w.equipped == &"rifle", "Con el rifle en el inventario, 2 lo equipa")
	inv.remove(&"rifle")
	await frames(2)
	check(w.equipped == &"unarmed", "Perder el arma equipada vuelve a sin arma")
	tap(KEY_2)
	await frames(5)
	check(w.equipped == &"unarmed", "Sin rifle, 2 no hace nada")
	tap(KEY_1)
	await frames(5)
	check(w.equipped == &"pistol", "Las demás armas siguen disponibles")
	inv.add(&"rifle")
	tap(KEY_2)
	await frames(5)
	check(w.equipped == &"rifle", "Recuperar el rifle permite equiparlo")


func _pickups() -> Array:
	return stage.get_children().filter(func(n: Node) -> bool: return n is WeaponPickup)


func _throwing() -> void:
	fixture()
	var dummy := PlayerScene.instantiate()
	dummy.scale = Vector3.ONE
	dummy.position = Vector3(0.0, 0, -4.0)
	var bot := Bot.new()
	dummy.add_child(bot)
	dummy.movement_input = bot
	stage.add_child(dummy)
	dummy.rotation.y = PI
	await frames(10)
	var inv = player.inventory
	var w = player._weapons
	tap(KEY_3)
	await frames(10)
	check(w.equipped == &"baton" and w.pose.active, "3 equipa la vara corta")
	var stamina_before: float = player.stamina
	key(KEY_G, true)
	await frames(30)
	check(w.throw_charge > 0.5 and w.equipped == &"baton", "Mantener G carga el lanzamiento sin soltar el arma")
	_click()
	await frames(5)
	check(not player._melee.strike.is_busy(), "Cargando, el clic no golpea")
	key(KEY_G, false)
	await frames(2)
	var thrown := _pickups()
	check(thrown.size() == 1 and thrown[0].item_id == &"baton", "Soltar G lanza la vara")
	check(not inv.has(&"baton") and w.equipped == &"unarmed", "El arma lanzada sale del inventario y de la mano")
	check(player.stamina < stamina_before, "Lanzar cuesta estamina")
	if thrown.is_empty():
		return
	var item: RigidBody3D = thrown[0]
	check(item.linear_velocity.length() > 6.0 and item.linear_velocity.dot(-player.global_basis.z) > 0.0, "La vara sale hacia adelante")
	await frames(40)
	check(dummy.vitality.trauma > 0.0, "La vara golpea a quien está delante")

	# Recoger: dejar la vara delante del jugador, quieta en el suelo.
	dummy.queue_free()
	item.global_position = player.global_position + (-player.global_basis.z) * 1.0 + Vector3.UP * 0.1
	item.linear_velocity = Vector3.ZERO
	item.angular_velocity = Vector3.ZERO
	await frames(40)
	check(player._carry.candidate == item, "La vara del suelo se ofrece para recoger")
	tap(KEY_E)
	await frames(3)
	check(inv.has(&"baton") and not is_instance_valid(player.held_object), "E guarda la vara en el inventario, no en brazos")
	check(not is_instance_valid(item) or item.is_queued_for_deletion(), "La vara deja el escenario")
	tap(KEY_3)
	await frames(10)
	check(w.equipped == &"baton", "La vara recogida se vuelve a equipar")

	# Con el arma ya en el inventario, otra igual se lleva en brazos.
	tap(KEY_0)
	var spare := WeaponPickup.create(&"pistol")
	stage.add_child(spare)
	spare.global_position = player.global_position + (-player.global_basis.z) * 1.0 + Vector3.UP * 0.1
	await frames(40)
	tap(KEY_E)
	await frames(5)
	check(player.held_object == spare and inv.count(&"pistol") == 1, "Una pistola repetida se lleva en brazos")


func _click() -> void:
	mouse(true)
	mouse(false)


func _panel() -> void:
	if stage:
		stage.free()
	stage = preload("res://scenes/movement_test.tscn").instantiate()
	root.add_child(stage)
	player = stage.get_node("Player")
	await frames(5)
	var panel = stage.get_node("Instructions/InventoryPanel")
	check(not panel.expanded, "El panel empieza recogido")
	tap(KEY_TAB)
	await frames(2)
	check(panel.expanded, "Tab despliega el inventario")
	tap(KEY_TAB)
	await frames(2)
	check(not panel.expanded, "Tab lo vuelve a recoger")
