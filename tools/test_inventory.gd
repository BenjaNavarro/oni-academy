extends "res://tools/test_object_carry.gd"
## godot --headless --fixed-fps 60 --script tools/test_inventory.gd

const Inventory = preload("res://scripts/inventory/inventory.gd")
const ItemCatalog = preload("res://scripts/inventory/item_catalog.gd")
const Stats = preload("res://scripts/stats/character_stats.gd")


func _run() -> void:
	_rules()
	await _player()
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
