extends "res://tools/test_object_carry.gd"
## godot --headless --fixed-fps 60 --script tools/test_tackle.gd

func _run() -> void:
	await _controls()
	for direction in [KEY_W, KEY_A, KEY_D, KEY_S]:
		await _flight(direction)
	await _camera_turn()
	await _contact()
	await _interruptions()
	await _pass()
	stage.free()
	await process_frame
	print("Tackle. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _dive(direction: Key = KEY_W) -> void:
	key(direction, true)
	key(KEY_SPACE, true)
	tap(KEY_Z)
	key(KEY_SPACE, false)
	key(direction, false)


func _attack() -> void:
	mouse(true)
	mouse(false)


func _controls() -> void:
	fixture()
	await frames(8)
	_attack()
	check(not player.is_tackling, "El clic de pie no ejecuta tackle")
	tap(KEY_Z)
	await frames(18)
	_attack()
	check(player.is_prone and not player.is_tackling, "Tumbado no hay tackle")
	fixture()
	await frames(8)
	key(KEY_SPACE, true)
	await frames(7)
	await process_frame
	key(KEY_SPACE, false)
	await frames(6)
	_attack()
	check(not player.is_on_floor() and not player.is_tackling, "Un salto normal no admite tackle")
	tap(KEY_Z)
	await frames(4)
	tap(KEY_G)
	check(player.is_diving and not player.is_tackling, "G no inicia un tackle")
	_attack()
	check(player.is_tackling, "El clic funciona al pulsar Z en el aire")


func _flight(direction: Key) -> void:
	fixture()
	await frames(8)
	_dive(direction)
	await frames(22)
	var position: Vector3 = player.position
	var velocity: Vector3 = player.velocity
	check(not player.is_tackling and not player._tackle_pose.active, "Sin clic se conserva la zambullida")
	fixture()
	await frames(8)
	_dive(direction)
	await frames(9)
	var clip: String = player.active_model_animation
	var rig := player.get_node("visuals/mixamo_base/Armature/Skeleton3D") as Skeleton3D
	var left := rig.find_bone("mixamorig_LeftHand")
	var right := rig.find_bone("mixamorig_RightHand")
	var widths: Array[float] = []
	var heights: Array[float] = []
	var measure := func():
		if player.is_tackling:
			var a := rig.to_global(rig.get_bone_global_pose(left).origin)
			var b := rig.to_global(rig.get_bone_global_pose(right).origin)
			widths.append(a.distance_to(b))
			heights.append(minf(a.y, b.y))
	rig.skeleton_updated.connect(measure)
	_attack()
	await frames(13)
	var label := OS.get_keycode_string(direction)
	check(player.is_tackling and player.active_model_animation == clip, label + " conserva la animación de vuelo")
	check(player.position.distance_to(position) < 0.001 and player.velocity.distance_to(velocity) < 0.001,
		label + " sin impulso ni altura adicionales")
	check(not widths.is_empty() and widths.max() > 0.87, label + " separa las manos")
	_attack()
	await frames(2)
	check(player.is_tackling and player._tackle_pose.influence > 0.99, label + " el segundo clic no reinicia el gesto")
	await frames(36)
	rig.skeleton_updated.disconnect(measure)
	check(not heights.is_empty() and heights.min() > -0.01, label + " muñecas sobre el suelo")
	check(player.is_prone and player.is_on_floor() and not player.is_tackling and not player._tackle_pose.active,
		label + " recupera la postura al aterrizar")


func _camera_turn() -> void:
	fixture()
	await frames(8)
	key(KEY_Z, true)
	tap(KEY_SPACE)
	key(KEY_Z, false)
	await frames(10)
	player.rotation.y = PI * 0.5
	player.movement_input.action_pressed.emit(&"attack")
	await frames(10)
	var facing: Vector3 = -player.visuals.global_basis.z.normalized()
	check(player.is_tackling and facing.dot(Vector3.FORWARD) > 0.99,
		"Girar la vista no desvía el tackle iniciado con Z antes de Espacio")
	await frames(46)
	check(not player.is_tackling and player.is_prone, "El tackle finaliza aunque se mantenga attack")
	player.movement_input.action_released.emit(&"attack")


func _contact() -> void:
	fixture()
	var other := PlayerScene.instantiate() as CharacterBody3D
	other.scale = Vector3.ONE
	var bot := Bot.new()
	other.set("movement_input", bot)
	other.add_child(bot)
	other.position.z = -3.27
	stage.add_child(other)
	var rig := player.get_node("visuals/mixamo_base/Armature/Skeleton3D") as Skeleton3D
	var left := rig.find_bone("mixamorig_LeftHand")
	var right := rig.find_bone("mixamorig_RightHand")
	var widths: Array[float] = []
	var measure := func():
		if player.is_tackling:
			var a := rig.to_global(rig.get_bone_global_pose(left).origin)
			var b := rig.to_global(rig.get_bone_global_pose(right).origin)
			widths.append(a.distance_to(b))
	rig.skeleton_updated.connect(measure)
	var hits: Array[CharacterBody3D] = []
	player.tackle_connected.connect(func(target): hits.append(target))
	await frames(10)
	_dive()
	await frames(8)
	_attack()
	await frames(23)
	rig.skeleton_updated.disconnect(measure)
	check(not widths.is_empty() and widths.max() > 0.87, "Llega con los brazos abiertos")
	check(hits == [other] and other.is_knocked_down, "Contacto frontal único con el otro personaje")
	check(player.is_knocked_down and not player.is_tackling, "Cae con él: sigue su ragdoll, no la zambullida")
	# Lo que se cierra ahora son los brazos de verdad (ver test_body_physics.gd).
	var hands: float = player._ragdoll.body_for("mixamorig_LeftHand").global_position.distance_to(
		player._ragdoll.body_for("mixamorig_RightHand").global_position)
	check(hands < 0.55, "Los brazos se cierran al contactar (%.2f m)" % hands)
	_attack()
	await frames(28)
	check(hits.size() == 1 and not player._dive.tackle_connected, "No repite el impacto y se limpia al aterrizar")
	fixture()
	box(Vector3(0, 1.5, -3), Vector3(5, 3, 0.2))
	player.tackle_connected.connect(func(target): hits.append(target))
	await frames(8)
	_dive()
	_attack()
	await frames(54)
	check(hits.size() == 1, "Una pared no cuenta como oponente")


func _interruptions() -> void:
	fixture()
	await frames(8)
	_dive()
	await frames(5)
	_attack()
	await frames(8)
	player.posture.lose(player.max_posture, 1.0)
	_attack()
	await frames(10)
	check(not player.is_tackling and not player._tackle_pose.active, "Romperse la postura cancela el gesto")
	fixture()
	await frames(8)
	_dive()
	_attack()
	await frames(9)
	player.take_damage(200)
	_attack()
	check(not player.is_tackling and not player._tackle_pose.active, "La inconsciencia interrumpe el tackle")


func _pass() -> void:
	fixture()
	var item := ball()
	await frames(6)
	tap(KEY_F)
	await frames(21)
	_dive()
	await frames(9)
	aim(true)
	mouse(true)
	await frames(14)
	check(not player.is_tackling and player.held_object == item and player._carry.charge > 0,
		"Con balón, el clic prepara el pase")
	mouse(false)
	await _await_pass()
	aim(false)
	check(not player.held_object and not player.is_tackling and item.linear_velocity.z < -7.0,
		"Soltar lanza un único pase en zambullida")
