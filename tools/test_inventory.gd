extends "res://tools/test_object_carry.gd"
## godot --headless --fixed-fps 60 --script tools/test_inventory.gd

const ThrowPose = preload("res://scripts/player/animation/throw_pose.gd")
const OffHand = preload("res://scripts/player/off_hand.gd")
const Inventory = preload("res://scripts/inventory/inventory.gd")
const ItemCatalog = preload("res://scripts/inventory/item_catalog.gd")
const Stats = preload("res://scripts/stats/character_stats.gd")
const ItemPickup = preload("res://scripts/inventory/item_pickup.gd")


func _run() -> void:
	await _land_on_items()
	_rules()
	await _player()
	await _throwing()
	await _gear()
	await _panel()
	await _step_on_items()
	await _encumbrance()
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
	check(inv.add(&"rifle") == 0 and inv.count(&"rifle") == 1, "Un arma no se apila")
	check(inv.add(&"granada_inventada") == 0, "Un id fuera del catálogo se rechaza")
	check(signals[0] == 0, "Sin cambios no se emite la señal")
	check(inv.remove(&"rifle") == 1 and not inv.has(&"rifle") and signals[0] == 1, "Quitar avisa del cambio")
	check(inv.remove(&"rifle") == 0, "No se quita lo que no está")
	check(inv.items() == [&"pistol"], "La lista sigue el orden del catálogo")

	inv.capacity = 2.0
	check(near(inv.load_ratio(), 0.45) and inv.load_level() == ItemCatalog.Load.MEDIUM, "La carga se mide contra la capacidad")
	inv.add(&"staff")
	check(inv.load_level() == ItemCatalog.Load.OVERLOADED and inv.load_ratio() > 1.0, "Se puede exceder la capacidad")
	inv.add(&"backpack")
	check(near(inv.total_capacity(), 17.0) and inv.load_level() == ItemCatalog.Load.LIGHT, "La mochila amplía la capacidad")
	inv.remove(&"backpack")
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
	check(inv.items().size() == 6 and inv.has(&"backpack"), "El jugador empieza con las armas de prueba, el escudo y la mochila")
	check(near(inv.total_weight(), 13.1), "Peso inicial de las armas, el escudo y la mochila")
	check(near(inv.total_capacity(), inv.capacity + 15.0), "La mochila suma capacidad")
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
	return stage.get_children().filter(func(n: Node) -> bool: return n is ItemPickup)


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
	check(_pickups().is_empty() and w.equipped == &"baton", "Al soltar G, primero va el gesto")
	await frames(ceili(ThrowPose.RELEASE * 60.0) + 2)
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
	item.global_position = player.global_position + (-player.global_basis.z) * 0.65 + Vector3.UP * 0.1
	item.global_rotation = Vector3.ZERO
	item.linear_velocity = Vector3.ZERO
	item.angular_velocity = Vector3.ZERO
	await frames(40)
	check(player._carry.candidate == item, "La vara del suelo se ofrece para recoger")
	tap(KEY_F)
	await frames(25)
	check(inv.has(&"baton") and not is_instance_valid(player.held_object), "F guarda la vara en el inventario, no en brazos")
	check(not is_instance_valid(item) or item.is_queued_for_deletion(), "La vara deja el escenario")
	tap(KEY_3)
	await frames(10)
	check(w.equipped == &"baton", "La vara recogida se vuelve a equipar")

	# Caben dos pistolas, una para cada mano; la tercera se lleva en brazos.
	tap(KEY_0)
	var spare := ItemPickup.create(&"pistol")
	stage.add_child(spare)
	spare.global_position = player.global_position + (-player.global_basis.z) * 1.0 + Vector3.UP * 0.1
	await frames(40)
	tap(KEY_F)
	await frames(25)
	check(player.held_object == null and inv.count(&"pistol") == 2, "La segunda pistola se guarda")
	spare = ItemPickup.create(&"pistol")
	stage.add_child(spare)
	spare.global_position = player.global_position + (-player.global_basis.z) * 1.0 + Vector3.UP * 0.1
	await frames(40)
	tap(KEY_F)
	await frames(25)
	check(player.held_object == spare and inv.count(&"pistol") == 2, "La tercera se lleva en brazos")
	inv.remove(&"pistol")


func _gear() -> void:
	fixture()
	await frames(10)
	var gear = player._gear
	var inv = player.inventory
	var shown := func() -> Array:
		var ids := []
		for id in gear.pieces:
			if gear.pieces[id].visible:
				ids.append(String(id))
		ids.sort()
		return ids
	check(shown.call() == ["backpack", "baton", "pistol", "rifle", "shield", "staff"], "Sin arma en la mano, todo se ve sobre el cuerpo")
	var hips: Vector3 = player.to_local(player.get_node("visuals/mixamo_base/Armature/Skeleton3D").global_transform
		* player.get_node("visuals/mixamo_base/Armature/Skeleton3D").get_bone_global_pose(
		player.get_node("visuals/mixamo_base/Armature/Skeleton3D").find_bone("mixamorig_Hips")).origin)
	var pack: Vector3 = gear.pieces[&"backpack"].position
	check(pack.z > 0.1 and pack.y > hips.y, "La mochila va en la espalda, por encima de la cadera")
	check(gear.pieces[&"pistol"].position.x > 0.1 and gear.pieces[&"baton"].position.x < -0.1, "Pistola a la derecha y vara corta a la izquierda")
	tap(KEY_2)
	await frames(10)
	check(not gear.pieces[&"rifle"].visible and player._weapons.pose.model.visible, "El rifle en la mano deja la espalda")
	tap(KEY_0)
	await frames(4)
	check(gear.pieces[&"rifle"].visible, "Guardar el rifle lo devuelve a la espalda")
	inv.remove(&"backpack")
	await frames(2)
	check(not gear.pieces[&"backpack"].visible, "Sin mochila no se dibuja")
	# El equipo sigue al cuerpo al correr.
	var before: Vector3 = gear.pieces[&"pistol"].position
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	await frames(30)
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	check(gear.pieces[&"pistol"].position.distance_to(before) > 0.005, "La funda acompaña la animación de la cadera")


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
	var menu = stage.get_node("Instructions/InventoryMenu")
	var gear = player._gear
	var inv = player.inventory
	check(panel.visible and not menu.visible, "Empieza con la barra de carga y el menú cerrado")
	check(get_nodes_in_group_count(ItemPickup.ITEMS) >= 4, "El mapa deja suministros sueltos cerca de la salida")
	await _bare_start()

	# Abrir: se agacha, guarda el arma y la mochila baja al suelo.
	tap(KEY_2)
	await frames(10)
	var start: Vector3 = player.global_position
	tap(KEY_TAB)
	await frames(2)
	check(menu.is_open and menu.visible and player.inventory_open, "Tab abre el menú de inventario")
	check(not panel.visible, "La barra de carga se oculta con el menú abierto")
	check(player.is_crouching, "Al revisar el inventario se agacha")
	check(player._weapons.equipped == &"unarmed" and player.chosen_weapon() == &"rifle", "Enfunda el arma y recuerda cuál era")
	await frames(40)
	var pack: Node3D = gear.pieces[&"backpack"]
	check(near(gear.pack_out, 1.0) and pack.visible, "La mochila sale de la espalda")
	check(pack.position.distance_to(gear.PACK_GROUND.origin) < 0.01 and pack.position.z < -0.2 and pack.position.y < 0.3, "La mochila queda en el suelo, por delante")
	check(near(pack.get_node("Flap").rotation.x, preload("res://scripts/inventory/item_models.gd").FLAP_OPEN), "La tapa queda abierta")
	key(KEY_W, true)
	await frames(20)
	key(KEY_W, false)
	var moved := Vector2(player.global_position.x - start.x, player.global_position.z - start.z).length()
	check(moved < 0.05, "Con el menú abierto no camina (%.3f m)" % moved)

	# Recoger del suelo: la pila parcial queda en el suelo.
	var loose: RigidBody3D = ItemPickup.create(&"bandage", 25)
	stage.add_child(loose)
	loose.global_position = player.global_position + player.global_basis * Vector3(0.4, 0.3, -0.9)
	await frames(20)
	check(loose in player.nearby_items(), "El objeto al alcance aparece en CERCA")
	check(_rows(menu, menu.Zone.NEARBY).any(func(row) -> bool: return row.item == loose), "La columna CERCA lista el objeto")
	check(menu.take(loose) == 20 and inv.count(&"bandage") == 20 and loose.count == 5, "Recoge hasta llenar la pila y deja el resto")
	await frames(2)
	check(_rows(menu, menu.Zone.PACK).any(func(row) -> bool: return row.id == &"bandage"), "La venda pasa a MOCHILA")
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	var row = _rows(menu, menu.Zone.PACK).filter(func(r) -> bool: return r.id == &"bandage")[0]
	row._gui_input(right)
	await frames(2)
	var dropped := get_tree_items().filter(func(item) -> bool: return item.item_id == &"bandage" and item.count == 20)
	check(not inv.has(&"bandage") and dropped.size() == 1, "Clic derecho suelta la pila entera")
	menu.move_to(menu.Zone.PACK, {"zone": menu.Zone.NEARBY, "id": &"bandage", "item": dropped[0]})
	await frames(2)
	check(inv.count(&"bandage") == 20, "Arrastrar de CERCA a MOCHILA la recoge")

	# Equipo: elegir arma y soltar otra.
	menu.equip(&"pistol")
	await frames(2)
	check(player.chosen_weapon() == &"pistol" and player._weapons.equipped == &"unarmed", "Equipar con el menú abierto espera al cierre")
	menu.drop(&"staff")
	await frames(2)
	check(not inv.has(&"staff") and get_tree_items().any(func(item) -> bool: return item.item_id == &"staff"), "Soltar la vara larga la deja en el suelo")
	check(_rows(menu, menu.Zone.GEAR).size() == 5, "La ranura vacía sigue en EQUIPO")

	# Cerrar: vuelve el arma elegida, se levanta y la mochila vuelve a la espalda.
	tap(KEY_TAB)
	await frames(45)
	check(not menu.visible and not player.inventory_open and panel.visible, "Tab cierra el menú")
	check(player._weapons.equipped == &"pistol", "Al cerrar saca el arma elegida")
	check(not player.is_crouching, "Al cerrar se levanta")
	check(near(gear.pack_out, 0.0) and gear.pieces[&"backpack"].position.z > 0.1, "La mochila vuelve a la espalda")

	# Esc cierra el menú antes de pausar.
	tap(KEY_TAB)
	await frames(2)
	tap(KEY_ESCAPE)
	await frames(2)
	check(not player.inventory_open and not paused, "Esc cierra el menú sin pausar")

	# En el aire no se abre.
	player.velocity.y = 6.0
	await frames(3)
	check(not player.set_inventory_open(true), "En el aire no se puede abrir")


## En el mapa de movimiento se aparece sin nada: el equipo espera en el suelo.
func _bare_start() -> void:
	check(player.inventory.items().is_empty() and player._weapons.equipped == &"unarmed", "En el mapa se aparece sin objetos")
	await frames(60)
	var gear := get_tree_items().filter(func(item) -> bool: return ItemCatalog.is_equipment(item.item_id))
	var twins := gear.filter(func(item) -> bool: return item.item_id in OffHand.TWINS).size()
	check(gear.size() - twins / 2 == ItemCatalog.EQUIPMENT.size(), "Cada pieza del equipo está en el suelo, y de las que van por pares, dos")
	check(gear.all(func(item) -> bool: return item.global_position.y > 0.0 and item.global_position.y < 0.3 and item.linear_velocity.length() < 0.05), "El equipo reposa sobre el suelo")
	# F recoge lo que está en el centro de la vista: mirar cada pieza, como un jugador.
	var start: Vector3 = player.global_position
	var arm: SpringArm3D = player.camera_arm
	var view := Vector2(arm.rotation.x, player.rotation.y)
	for item in gear:
		var id: StringName = item.item_id
		await _collect_with_f(item)
		check(player.inventory.has(id), "F recoge del suelo: %s" % id)
	check(player.inventory.items().size() == ItemCatalog.EQUIPMENT.size(), "Queda con todo el equipo y nada más")
	player.global_position = start
	player.velocity = Vector3.ZERO
	arm.rotation.x = view.x
	player.rotation.y = view.y
	await frames(5)


func _collect_with_f(item: RigidBody3D) -> void:
	var arm: SpringArm3D = player.camera_arm
	player.global_position = Vector3(item.global_position.x, 0.0, item.global_position.z + 0.8)
	player.velocity = Vector3.ZERO
	await frames(5)
	for i in 4:
		var aim: Vector3 = player.player_camera.global_position.direction_to(item.global_position)
		var facing: Vector3 = -player.player_camera.global_basis.z
		player.rotation.y += wrapf(atan2(-aim.x, -aim.z) - atan2(-facing.x, -facing.z), -PI, PI)
		arm.rotation.x += asin(aim.y) - asin(facing.y)
		await frames(2)
	tap(KEY_F)
	await frames(45)


## El cilindro del personaje no debe hundir objetos en el suelo fino de la escena.
func _land_on_items() -> void:
	stage = preload("res://scenes/movement_test.tscn").instantiate()
	root.add_child(stage)
	player = stage.get_node("Player")
	await frames(100)
	for id in [&"pistol", &"katana", &"knife", &"bandage"]:
		var item: RigidBody3D = get_tree_items().filter(func(it): return it.item_id == id)[0]
		var shape: CollisionShape3D = item.get_node("CollisionShape3D")
		var start := shape.global_position
		player.global_position = Vector3(start.x, 2.0, start.z)
		player.velocity = Vector3.ZERO
		var lowest := start.y
		for i in 100:
			await physics_frame
			lowest = minf(lowest, shape.global_position.y)
		check(player.is_on_floor() and absf(player.position.y) < 0.02, "Aterriza sobre el suelo al pisar %s" % id)
		check(lowest > 0.0, "%s no atraviesa el piso (%.3f m)" % [id, lowest])
		player.global_position += Vector3.RIGHT * 3.0 + Vector3.UP
		await frames(3)
		check(item not in player.get_collision_exceptions(), "Se restaura el contacto con %s" % id)
		await _collect_with_f(item)
		check(player.inventory.has(id), "F recoge %s tras pisarlo" % id)
	stage.free()
	stage = null


## Pisar objetos sueltos no lanza al personaje: no son suelo ni escalón.
func _step_on_items() -> void:
	if stage:
		stage.free()
	stage = preload("res://scenes/movement_test.tscn").instantiate()
	root.add_child(stage)
	player = stage.get_node("Player")
	await frames(10)
	var forward: Vector3 = -player.global_basis.z.normalized()
	var placed := []
	for i in 4:
		var id: StringName = [&"medkit", &"rifle_ammo", &"bandage", &"pistol_ammo"][i]
		var item: RigidBody3D = ItemPickup.create(id, 5 if id != &"medkit" else 1)
		stage.add_child(item)
		item.global_position = player.global_position + forward * (1.2 + i * 0.5) + Vector3.UP * 0.1
		placed.append(item)
	await frames(30)
	check(placed.all(func(item) -> bool: return item.collision_layer == ItemPickup.LAYER), "Los objetos sueltos usan su propia capa")
	var floor_y: float = player.global_position.y
	var run_start: Vector3 = player.global_position
	var highest := floor_y
	var fastest := 0.0
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	for n in 70:
		await physics_frame
		highest = maxf(highest, player.global_position.y)
		fastest = maxf(fastest, player.velocity.y)
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	check(highest - floor_y < 0.05 and fastest < 0.5, "Correr sobre objetos sueltos no lo levanta (sube %.2f m, %.2f m/s)" % [highest - floor_y, fastest])
	var ran := Vector2(player.global_position.x - run_start.x, player.global_position.z - run_start.z).length()
	check(ran > 3.0, "Los objetos no frenan al personaje como una caja (%.2f m)" % ran)
	await frames(30)
	check(player.is_on_floor(), "Sigue en el suelo tras pisar los objetos")
	# F sigue guardando un objeto delante aunque no sea sólido para el personaje.
	for item in placed:
		if is_instance_valid(item):
			item.queue_free()
	# Y los que el spawner dejó cerca: la carrera los empuja y podrían ganar a E.
	for item in stage.find_children("*", "RigidBody3D", true, false):
		if item is ItemPickup and item.global_position.distance_to(Vector3(1.2, 0.0, 9.0)) < 3.0:
			item.queue_free()
	# Lejos de los escalones del mapa, que tapan la vista al final de la carrera.
	player.global_position = Vector3(1.2, 0.0, 9.0)
	player.velocity = Vector3.ZERO
	await frames(20)
	var medkits: int = player.inventory.count(&"medkit")
	var kit: RigidBody3D = ItemPickup.create(&"medkit")
	stage.add_child(kit)
	kit.global_position = player.global_position + (-player.global_basis.z.normalized()) * 0.9 + Vector3.UP * 0.1
	await frames(30)
	tap(KEY_F)
	await frames(25)
	check(player.inventory.count(&"medkit") == medkits + 1, "F guarda un objeto suelto")


## La carga frena, acorta los saltos y encarece la estamina; con sobrecarga no se esprinta.
func _encumbrance() -> void:
	check(near(ItemCatalog.load_effect(0.3, ItemCatalog.Effect.SPEED), 1.0), "Carga ligera: sin efecto")
	check(near(ItemCatalog.load_effect(0.7, ItemCatalog.Effect.SPEED), 0.92), "Carga media: −8 % de velocidad")
	var mid := ItemCatalog.load_effect(0.85, ItemCatalog.Effect.STAMINA_COST)
	check(mid > 1.15 and mid < 1.35, "Entre niveles el efecto se interpola (%.3f)" % mid)
	check(near(ItemCatalog.load_effect(3.0, ItemCatalog.Effect.JUMP), 0.6), "Más allá de la tabla se mantiene el último valor")
	check(preload("res://scripts/inventory_menu.gd").effects_text(0.2) == "Sin penalización por peso", "El menú indica cuando no hay penalización")
	check("sin esprint" in preload("res://scripts/inventory_menu.gd").effects_text(1.2), "El menú avisa que la sobrecarga impide esprintar")

	var light := await _measure(0)
	var heavy := await _measure(3)
	var over := await _measure(3, true)
	check(near(light.cost, 10.0) and heavy.cost > 11.5, "La carga encarece la estamina (%.2f → %.2f)" % [light.cost, heavy.cost])
	check(heavy.ratio > 0.7 and heavy.ratio <= 1.0, "Tres sacos dejan la carga pesada (%.2f)" % heavy.ratio)
	check(heavy.walk < light.walk * 0.95 and heavy.walk > light.walk * 0.75, "Caminar es más lento con carga (%.2f → %.2f)" % [light.walk, heavy.walk])
	check(heavy.run < light.run * 0.95, "Correr es más lento con carga (%.2f → %.2f)" % [light.run, heavy.run])
	check(heavy.jump < light.jump * 0.97, "El salto pierde fuerza con carga (%.2f → %.2f)" % [light.jump, heavy.jump])
	check(over.ratio > 1.0 and over.run < over.walk * 1.1, "Con sobrecarga, Shift no hace correr (%.2f / %.2f)" % [over.run, over.walk])
	check(light.hopped and not over.hopped, "Con sobrecarga no se permite el bunny hop (ligera: %s, sobrecarga: %s)" % [light.hopped, over.hopped])

	# Lo que lleva en brazos también pesa.
	fixture()
	await frames(10)
	var inv = player.inventory
	inv.add(&"sandbag", 3)
	var before: float = player.load_ratio()
	var crate := preload("res://scenes/purple_physics_box.tscn").instantiate() as RigidBody3D
	crate.position = Vector3(0, 0.3, -1.0)
	crate.mass = 6.0
	stage.add_child(crate)
	await frames(20)
	tap(KEY_F)
	await frames(20)
	check(player.held_object == crate, "Agarra la caja")
	check(near(player.held_weight(), crate.mass) and near(player.carried_weight(), inv.total_weight() + crate.mass), "El peso en brazos se suma a la carga (%.2f kg)" % crate.mass)
	check(player.load_ratio() > before + 0.1, "La caja sube la carga (%.2f → %.2f)" % [before, player.load_ratio()])
	check(player.load_effect(ItemCatalog.Effect.SPEED) < ItemCatalog.load_effect(before, ItemCatalog.Effect.SPEED), "La caja en brazos frena más")
	check(player.is_overloaded(), "Tres sacos y la caja dejan la carga en sobrecarga (%.2f)" % player.load_ratio())
	tap(KEY_F)
	await frames(30)
	check(player.held_object == null and near(player.load_ratio(), before), "Al soltarla, la carga vuelve a la del inventario")


## Mide velocidades, salto y costo con `sandbags` sacos; `drop_pack` quita la mochila.
func _measure(sandbags: int, drop_pack := false) -> Dictionary:
	fixture()
	await frames(10)
	var inv = player.inventory
	if sandbags:
		inv.add(&"sandbag", sandbags)
	if drop_pack:
		inv.remove(&"backpack")
	var result := {"ratio": inv.load_ratio(), "cost": player.action_cost(10.0)}
	key(KEY_W, true)
	await frames(60)
	result.walk = player.get_horizontal_speed()
	key(KEY_SHIFT, true)
	await frames(60)
	result.run = player.get_horizontal_speed()
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	await frames(40)
	player.execute_bunny_hop("perfect")
	result.jump = player.velocity.y
	await frames(60)
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	await frames(5)
	player.stamina = player.max_stamina
	result.hopped = player._can_bunny_hop()
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	return result


func get_nodes_in_group_count(group: StringName) -> int:
	return get_nodes_in_group(group).size()


func get_tree_items() -> Array:
	return get_nodes_in_group(ItemPickup.ITEMS).filter(func(item) -> bool: return not item.is_queued_for_deletion())


func _rows(menu, zone) -> Array:
	return menu._zones[zone].get_children().filter(func(row) -> bool: return row is PanelContainer)
