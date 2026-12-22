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
	await _force_push()
	stage.free()
	await process_frame
	print("Dos manos. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _setup(items := {}) -> void:
	fixture()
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
	check(seen == [OffHand.FREE, &"pistol", &"medkit", OffHand.FORCE_PUSH, OffHand.FREE], "La rueda hacia arriba recorre la mano secundaria y salta lo que no hay (%s)" % [seen])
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
	player._off_hand.choose(OffHand.FORCE_PUSH)
	tap(KEY_2)
	await frames(3)
	check(player._weapons.equipped == &"rifle" and player._off_hand.item == OffHand.FORCE_PUSH, "La habilidad no ocupa la mano: convive con el rifle")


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
	player._off_hand.choose(OffHand.FORCE_PUSH)
	var stamina: float = player.stamina
	await frames(30)
	tap(KEY_F)
	await frames(20)
	check(player.held_object == item and player._off_hand.cooldown == 0.0, "Con la habilidad, F recoge antes que lanzarla")
	check(player.stamina >= stamina - 0.01, "Recoger no gasta la habilidad")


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


func _force_push() -> void:
	await _setup()
	var crate := RigidBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	crate.add_child(shape)
	crate.mass = 5.0
	crate.position = Vector3(0, 0.5, -2.5)
	stage.add_child(crate)
	var behind := RigidBody3D.new()
	var shape2 := CollisionShape3D.new()
	shape2.shape = BoxShape3D.new()
	behind.add_child(shape2)
	behind.mass = 5.0
	behind.position = Vector3(0, 0.5, 2.5)
	stage.add_child(behind)
	player._off_hand.choose(OffHand.FORCE_PUSH)
	await frames(30)
	var stamina: float = player.stamina
	tap(KEY_F)
	await frames(4)
	check(crate.linear_velocity.z < -1.0, "El empujón aparta lo que está delante (%.2f m/s)" % crate.linear_velocity.z)
	check(behind.linear_velocity.length() < 0.1, "No afecta lo que está detrás")
	check(player.stamina < stamina - 5.0, "Gasta estamina (%.1f → %.1f)" % [stamina, player.stamina])
	var cooldown: float = player._off_hand.cooldown
	tap(KEY_F)
	await frames(2)
	check(player._off_hand.cooldown < cooldown and player._off_hand.cooldown > 0.5, "No se repite durante el enfriamiento")
	# Derriba a otro personaje en el cono.
	var other = PlayerScene.instantiate()
	other.movement_input = preload("res://scripts/movement_input.gd").new()
	other.add_child(other.movement_input)
	other.position = Vector3(0, 0, -2.0)
	stage.add_child(other)
	await frames(int(OffHand.PUSH_COOLDOWN * 60.0) + 10)
	tap(KEY_F)
	await frames(4)
	check(other.is_knocked_down, "Derriba a un personaje delante")
