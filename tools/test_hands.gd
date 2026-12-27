extends "res://tools/test_object_carry.gd"
## godot --headless --fixed-fps 60 --script tools/test_hands.gd
## Dos manos: la rueda cambia la secundaria (arriba) y el arma (abajo); F recoge con la mano
## libre o usa lo que lleva la secundaria. Rifle y vara larga ocupan las dos manos.

const OffHand = preload("res://scripts/player/off_hand.gd")


func _run() -> void:
	await _wheel_cycles()
	await _two_handed_rules()
	await _pistol_grip()
	await _pickup_moves_to_f()
	await _medkit()
	await _off_hand_pistol()
	await _telekinesis()
	await _telekinesis_limits()
	await _telekinesis_sight()
	stage.free()
	await process_frame
	print("Dos manos. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _setup(items := {}) -> void:
	fixture()
	player.abilities.set_rank(OffHand.TELEKINESIS, 1)
	await frames(8)
	var inv = player.inventory
	for id in inv.items():
		inv.remove(id, inv.count(id))
	for id in items:
		inv.add(id, items[id])
	await frames(2)


func _wheel(up: bool) -> void:
	player.movement_input.action_pressed.emit(&"offhand_next" if up else &"mainhand_next")
	player.movement_input.action_released.emit(&"offhand_next" if up else &"mainhand_next")
	await frames(2)
	player._weapons.finish_switch()


func _wheel_cycles() -> void:
	await _setup({&"pistol": 1, &"rifle": 1, &"medkit": 2})
	var seen: Array[StringName] = [player._off_hand.item]
	for i in 4:
		await _wheel(true)
		seen.append(player._off_hand.item)
	check(seen == [OffHand.FREE, &"pistol", &"medkit", OffHand.TELEKINESIS, OffHand.FREE], "La rueda hacia arriba recorre la mano secundaria y salta lo que no hay (%s)" % [seen])
	var mains: Array[StringName] = [player._weapons.equipped]
	for i in 3:
		await _wheel(false)
		mains.append(player._weapons.equipped)
	check(mains == [&"unarmed", &"pistol", &"rifle", &"unarmed"], "La rueda hacia abajo recorre las armas de la mano principal (%s)" % [mains])
	# Con la única pistola en la mano principal, la secundaria no la ofrece.
	tap(KEY_1)
	await frames(2)
	await _wheel(true)
	check(player._off_hand.item == &"medkit", "Una sola pistola no va en las dos manos (%s)" % player._off_hand.item)


func _two_handed_rules() -> void:
	await _setup({&"rifle": 1, &"medkit": 1})
	player._off_hand.choose(&"medkit")
	tap(KEY_2)
	await frames(3)
	check(player._weapons.equipped == &"rifle" and player._off_hand.item == OffHand.FREE, "El rifle ocupa las dos manos: la secundaria se vacía")
	await _wheel(true)
	await frames(40)
	check(player._off_hand.item == &"medkit" and player._weapons.equipped == &"unarmed", "Tomar algo en la secundaria guarda el rifle")
	player._off_hand.choose(OffHand.TELEKINESIS)
	tap(KEY_2)
	await frames(3)
	check(player._weapons.equipped == &"rifle" and player._off_hand.item == OffHand.TELEKINESIS, "La habilidad no ocupa la mano: convive con el rifle")


## La pistola es versátil: a dos manos con la secundaria libre, a una si lleva algo.
func _pistol_grip() -> void:
	await _setup({&"pistol": 1, &"medkit": 1})
	var rig: Skeleton3D = player.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	var pose = player._weapons.pose
	var support_error := [INF]
	var item_gap := [INF]
	rig.skeleton_updated.connect(func():
		var hand := rig.find_bone("mixamorig_LeftHand")
		var palm := rig.to_global(rig.get_bone_global_pose(hand).origin)
		item_gap[0] = player._off_hand_pose.model.global_position.distance_to(palm)
		if pose.active:
			support_error[0] = palm.distance_to(pose.model.to_global(pose._wrist(false))))
	tap(KEY_1)
	await frames(30)
	check(support_error[0] < 0.015, "Con la mano libre, la pistola va a dos manos (%.3f m)" % support_error[0])
	player._off_hand.choose(&"medkit")
	await frames(20)
	check(support_error[0] > 0.10, "Con el botiquín en la otra mano, la pistola va a una (%.3f m)" % support_error[0])
	check(player._off_hand_pose.model.visible, "El botiquín se ve en la mano")
	check(item_gap[0] < 0.15, "El botiquín va en la mano izquierda (%.3f m)" % item_gap[0])


func _pickup_moves_to_f() -> void:
	await _setup()
	var item := ball()
	await frames(8)
	tap(KEY_E)
	await frames(20)
	check(player.held_object == null, "E ya no recoge")
	tap(KEY_F)
	await frames(20)
	check(player.held_object == item, "F recoge con la mano libre")
	tap(KEY_F)
	await frames(20)
	check(player.held_object == null, "F suelta lo que lleva")
	# Con la habilidad elegida (cuenta como mano libre), F recoge si hay algo al alcance.
	player._off_hand.choose(OffHand.TELEKINESIS)
	var concentration: float = player.concentration
	await frames(30)
	tap(KEY_F)
	await frames(30)
	check(player.held_object == item and player._off_hand.cooldown == 0.0, "Con la habilidad, F recoge antes que lanzarla")
	check(player.concentration >= concentration - 0.01, "Recoger no gasta la habilidad")


func _medkit() -> void:
	await _setup({&"medkit": 2})
	player.vitality.take_damage(0.0, 50.0, 2.0)
	var wounds: float = player.vitality.wounds
	player._off_hand.choose(&"medkit")
	await frames(10)
	tap(KEY_F)
	await frames(10)
	check(player._off_hand.use_left > 0.0, "F empieza a usar el botiquín")
	check(player.inventory.count(&"medkit") == 2, "No se gasta antes de terminar el gesto")
	await frames(int(OffHand.USE_TIME[&"medkit"] * 60.0))
	check(player.inventory.count(&"medkit") == 1, "Al terminar se gasta un botiquín")
	check(player.vitality.wounds < wounds - 30.0 and player.vitality.bleed_rate == 0.0, "Cura heridas y corta el sangrado (%.1f → %.1f)" % [wounds, player.vitality.wounds])
	tap(KEY_F)
	await frames(int(OffHand.USE_TIME[&"medkit"] * 60.0) + 5)
	check(player.inventory.count(&"medkit") == 0 and player._off_hand.item == OffHand.FREE, "Sin botiquines, la mano queda libre")


func _off_hand_pistol() -> void:
	await _setup({&"pistol": 1, &"baton": 1})
	var target := box(Vector3(0, 1.4, -6), Vector3(2, 2, 0.4))
	var crate := RigidBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	crate.add_child(shape)
	crate.mass = 2.0
	crate.gravity_scale = 0.0
	stage.add_child(crate)
	tap(KEY_3)
	await frames(40)
	player._off_hand.choose(&"pistol")
	await frames(20)
	check(player._weapons.equipped == &"baton", "Vara corta en la mano principal")
	# En la línea de la cámara, a 4 m.
	var camera: Camera3D = player.player_camera
	crate.global_position = camera.global_position - camera.global_basis.z * 4.0
	await frames(2)
	tap(KEY_F)
	await frames(6)
	check(player._off_hand.ammo == OffHand.GUN.capacity - 1, "F dispara la pistola de la mano secundaria")
	check(crate.linear_velocity.length() > 0.2, "El disparo empuja lo que alcanza (%.2f m/s)" % crate.linear_velocity.length())
	check(player._off_hand_pose.weight > 0.9, "El brazo secundario sostiene la pistola")
	target.free()
	# La única pistola está en la secundaria: la rueda de la principal la salta.
	tap(KEY_0)
	await frames(30)
	await _wheel(false)
	check(player._weapons.equipped == &"baton", "La rueda principal salta la pistola de la secundaria (%s)" % player._weapons.equipped)


## Caja de prueba sobre la línea de la cámara, a `ahead` m del personaje.
func _crate_on_sight(ahead: float, mass := 5.0) -> RigidBody3D:
	var crate := RigidBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3.ONE * 0.8
	crate.add_child(shape)
	crate.mass = mass
	stage.add_child(crate)
	var camera: Camera3D = player.player_camera
	var back := camera.global_position.distance_to(player.global_position)
	crate.global_position = camera.global_position - camera.global_basis.z * (back + ahead)
	return crate


func _telekinesis() -> void:
	await _setup()
	player._off_hand.choose(OffHand.TELEKINESIS)
	await frames(10)
	var crate := _crate_on_sight(6.0)
	await frames(1)
	var stamina: float = player.stamina
	var concentration: float = player.concentration
	tap(KEY_F)
	await frames(3)
	check(player._tk.held == crate, "F levanta con telequinesis lo que hay bajo la mira a 6 m")
	check(crate.gravity_scale == 0.0, "Flota sin gravedad")
	await frames(60)
	var chest: Vector3 = player._tk_chest()
	var aim: Vector3 = -player.player_camera.global_basis.z.normalized()
	var goal: Vector3 = player._tk.hold_point(chest, aim)
	check(crate.global_position.distance_to(goal) < 0.4, "Lo trae a su punto delante del personaje (%.2f m)" % crate.global_position.distance_to(goal))
	check(chest.distance_to(crate.global_position) < 5.0, "Queda a distancia de manejo (%.2f m)" % chest.distance_to(crate.global_position))
	check(player._off_hand_pose.weight > 0.9 and player._off_hand_pose.reaching, "La mano secundaria apunta al objeto")
	check(player.concentration < concentration, "Sostenerlo gasta concentración (%.1f → %.1f)" % [concentration, player.concentration])
	check(player.stamina >= stamina, "Sostenerlo no gasta estamina (%.1f → %.1f)" % [stamina, player.stamina])
	check(player.held_object == null, "No cuenta como llevarlo en brazos")
	# F lo suelta y cae.
	tap(KEY_F)
	await frames(2)
	var height := crate.global_position.y
	check(player._tk.held == null and crate.gravity_scale == 1.0, "F lo suelta y recupera la gravedad")
	await frames(40)
	check(crate.global_position.y < height - 0.3, "Al soltarlo cae")
	# G lo lanza hacia la mira.
	crate.free()
	crate = _crate_on_sight(5.0)
	await frames(1)
	tap(KEY_F)
	await frames(30)
	stamina = player.stamina
	concentration = player.concentration
	tap(KEY_G)
	await frames(2)
	var speed := crate.linear_velocity.length()
	check(player._tk.held == null and speed > 8.0, "G lo lanza (%.1f m/s)" % speed)
	check(crate.linear_velocity.normalized().dot(aim) > 0.8, "Sale hacia la mira")
	check(player.concentration < concentration - 3.0, "Lanzar gasta concentración")
	check(player.stamina >= stamina, "Lanzar no gasta estamina")
	check(player._off_hand.cast_left > 0.0, "La mano hace el gesto de lanzar")
	crate.free()


## El punto de mira lo dibuja la ayuda del mapa de pruebas.
func _telekinesis_sight() -> void:
	stage.free()
	stage = preload("res://scenes/movement_test.tscn").instantiate()
	root.add_child(stage)
	player = stage.get_node("Player")
	await frames(8)
	for id in OffHand.Abilities.RANKS:
		check(player.abilities.rank(id) == OffHand.Abilities.max_rank(id), "Poder de práctica al máximo: %s" % id)
	for id in OffHand.Abilities.ACTIVE:
		await _wheel(true)
		check(player._off_hand.item == id, "La rueda permite probar %s" % id)
	await _wheel(true)
	check(player._off_hand.item == OffHand.FREE, "El empuje es pasivo y la rueda vuelve a mano libre")
	var hint = stage.find_children("*", "Control", true, false).filter(func(node: Node) -> bool: return node.has_method(&"telekinesis_sight"))[0]
	check(not hint.telekinesis_sight(), "Con la mano libre no hay punto de mira")
	player._off_hand.choose(OffHand.TELEKINESIS)
	await frames(2)
	check(hint.telekinesis_sight(), "Al elegir la telequinesis aparece el punto de mira")
	tap(KEY_3)
	await frames(10)
	check(hint.telekinesis_sight(), "Sigue con una vara en la mano principal")
	player._off_hand.choose(OffHand.FREE)
	await frames(2)
	check(not hint.telekinesis_sight(), "Al cambiar de mano secundaria desaparece")


func _telekinesis_limits() -> void:
	await _setup({&"rifle": 1})
	tap(KEY_2)
	await frames(20)
	player._off_hand.choose(OffHand.TELEKINESIS)
	await frames(30)
	var heavy := _crate_on_sight(5.0, 200.0)
	await frames(1)
	tap(KEY_F)
	await frames(3)
	check(player._tk.held == null, "No levanta lo que pesa más de %d kg" % int(player.Telekinesis.MAX_MASS))
	heavy.free()
	var far := _crate_on_sight(18.0)
	await frames(1)
	tap(KEY_F)
	await frames(3)
	check(player._tk.held == null, "No alcanza más allá de %d m" % int(player.Telekinesis.RANGE))
	far.free()
	# Fallar cuesta un gesto: la mano tiene que volver antes de probar otra vez.
	await frames(35)
	# Con el rifle en la principal, el clic lanza lo que flota en vez de disparar.
	var crate := _crate_on_sight(5.0)
	await frames(1)
	tap(KEY_F)
	await frames(20)
	check(player._tk.held == crate and player._weapons.equipped == &"rifle", "La telequinesis convive con el rifle")
	var ammo: int = player._weapons.ammo[&"rifle"]
	mouse(true)
	await frames(2)
	mouse(false)
	await frames(2)
	check(player._tk.held == null and player._weapons.ammo[&"rifle"] == ammo, "Con algo flotando, el clic lo lanza y no dispara")
	# Elegir otra cosa en la mano secundaria lo suelta.
	crate.free()
	crate = _crate_on_sight(5.0)
	await frames(1)
	player._off_hand.choose(OffHand.TELEKINESIS)
	tap(KEY_F)
	await frames(10)
	player._off_hand.choose(OffHand.FREE)
	await frames(2)
	check(player._tk.held == null and crate.gravity_scale == 1.0, "Cambiar de mano suelta el objeto")
