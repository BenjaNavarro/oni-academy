extends "res://tools/test_object_carry.gd"
## godot --headless --fixed-fps 60 --script tools/test_ledge_gun.gd

class Panel3 extends StaticBody3D:
	var hits := 0

	func take_damage(_trauma: float, _wound := 0.0) -> void:
		hits += 1


func panel(z: float) -> Panel3:
	var target := Panel3.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(30, 9, 0.2)
	collider.shape = shape
	target.add_child(collider)
	target.position = Vector3(0, 4.5, z)
	stage.add_child(target)
	return target


func turn(degrees: float) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = Vector2(deg_to_rad(degrees) / player.mouse_sensitivity, 0)
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func shoot() -> void:
	mouse(true)
	mouse(false)


## Muñeca que sujeta tal como queda posada: fuera de los modificadores no se ve.
var wrist := Vector3.ZERO


func grip_error(pose) -> float:
	return wrist.distance_to(pose.hand_point)


func watch_wrist() -> void:
	var pose = hang_pose()
	pose.modification_processed.connect(func() -> void:
		var rig: Skeleton3D = player.get_node("visuals/mixamo_base/Armature/Skeleton3D")
		var hand := "mixamorig_LeftHand" if player._melee.main_side > 0 else "mixamorig_RightHand"
		wrist = rig.to_global(rig.get_bone_global_pose(rig.find_bone(hand)).origin))


func hang_pose():
	for child in player.get_node("visuals/mixamo_base/Armature/Skeleton3D").get_children():
		if child.get_script() and child.get_script().resource_path.ends_with("hang_pose.gd"):
			return child
	return null


## `thin`: viga suelta de 25 cm. Si no, el canto de una azotea.
func stage_ledge(thin: bool) -> void:
	fixture(Vector3(0, 1.12, 0.55))
	var depth := 0.25 if thin else 1.0
	var tall := 0.25 if thin else 3.0
	box(Vector3(0, 3.0 - tall * 0.5, -depth * 0.5), Vector3(8, tall, depth))
	watch_wrist()


func _run() -> void:
	for thin in [false, true]:
		var where := "viga" if thin else "cornisa"
		stage_ledge(thin)
		var front := panel(-7.0)
		var back := panel(7.0)
		await frames(2)
		tap(KEY_E)
		await frames(40)
		check(player.is_ledge_hanging, where + ": se cuelga")
		check(not player._ledge_gun.active, where + ": sin arma usa las dos manos")
		var low_y: float = player.global_position.y

		tap(KEY_1)
		await frames(30)
		var pose = hang_pose()
		var weapons = player._weapons
		check(weapons.equipped == &"pistol" and player._ledge_gun.active, where + ": saca la pistola colgado")
		check(weapons.pose.gripping(), where + ": la mano del arma la empuña")
		check(grip_error(pose) < 0.12, where + ": la otra mano sigue en el borde (%.2f m)" % grip_error(pose))
		check(weapons.pose.tuck > 0.95, where + ": sin apuntar, baja el arma")

		aim(true)
		await frames(30)
		check(absf(player.global_position.y - low_y - 0.55) < 0.02, where + ": apuntando se aúpa (%.2f)" % (player.global_position.y - low_y))
		check(weapons.pose.tuck < 0.05, where + ": encara el arma")
		check(grip_error(pose) < 0.12, where + ": aupado no suelta el borde (%.2f m)" % grip_error(pose))
		var muzzle: Vector3 = player.to_global(weapons.pose.model.transform * weapons.pose.model.muzzle)
		check(muzzle.y > 3.02, where + ": el cañón asoma sobre el borde (%.2f)" % muzzle.y)
		shoot()
		await frames(8)
		check(front.hits == 1, where + ": dispara por encima del borde")
		aim(false)
		await frames(60)
		check(absf(player.global_position.y - low_y) < 0.02, where + ": al soltar vuelve a descolgarse")

		# Sin apuntar, el clic aúpa primero y dispara cuando el cañón ya asoma.
		await frames(10)
		shoot()
		await frames(30)
		check(front.hits == 2, where + ": el tiro sin apuntar también sale (%d)" % front.hits)
		await frames(50)

		turn(180)
		await frames(20)
		var turned: float = rad_to_deg(player._ledge_gun.turned())
		check(absf(turned + 165.0) < 1.0, where + ": gira hacia atrás hasta el tope del brazo (%.0f)" % turned)
		check(grip_error(pose) < 0.12, where + ": de espaldas no suelta el borde (%.2f m)" % grip_error(pose))
		var height: float = player.global_position.y
		shoot()
		await frames(12)
		check(back.hits == 1, where + ": dispara a su espalda (%d)" % back.hits)
		check(absf(player.global_position.y - height) < 0.01, where + ": de espaldas no necesita auparse")

		var x: float = player.global_position.x
		key(KEY_D, true)
		await frames(60)
		key(KEY_D, false)
		check(player.global_position.x < x - 0.2, where + ": D sigue la pantalla de espaldas (%.2f)" % (player.global_position.x - x))
		await frames(12)
		check(grip_error(pose) < 0.2, where + ": la mano acompaña el desplazamiento (%.2f m)" % grip_error(pose))

		turn(-360)
		await frames(10)
		turned = rad_to_deg(player._ledge_gun.turned())
		check(absf(turned - 80.0) < 1.0, where + ": hacia el lado de la mano que sujeta gira menos (%.0f)" % turned)

		tap(KEY_R)
		await frames(90)
		check(weapons.ammo[&"pistol"] == 10, where + ": recarga colgado")

		tap(KEY_0)
		await frames(30)
		check(not player._ledge_gun.active and player.is_ledge_hanging, where + ": al guardarla vuelve a dos manos")
		check(absf(player._ledge_gun.turned()) < 0.01, where + ": y mira a la pared")

		tap(KEY_1)
		await frames(20)
		turn(150)
		await frames(5)
		tap(KEY_E)
		await frames(5)
		check(player.is_ledge_climbing and absf(player._ledge_gun.turned()) < 0.01, where + ": E sube desde cualquier ángulo")
		await frames(150)
		check(not player.is_ledge_climbing and not player._ledge_gun.active, where + ": termina de subir")
		if not thin:
			check(player.is_on_floor() and absf(player.global_position.y - 3.0) < 0.1, where + ": queda arriba")

		stage_ledge(thin)
		await frames(2)
		tap(KEY_1)
		tap(KEY_E)
		await frames(40)
		check(player._ledge_gun.active, where + ": agarrado con la pistola ya en la mano")
		tap(KEY_S)
		await frames(5)
		check(not player.is_ledge_hanging and not player._ledge_gun.active, where + ": S se suelta")
		await frames(80)
		check(player.is_on_floor() and hang_pose().weight == 0.0, where + ": cae y recupera la pose normal")

	# La cámara se arrima al girarse, recupera su largo al subir y no se va encogiendo.
	stage_ledge(false)
	await frames(2)
	var length: float = player.camera_arm.spring_length
	tap(KEY_1)
	tap(KEY_E)
	await frames(40)
	turn(180)
	await frames(60)
	check(absf(player.camera_arm.spring_length - length * 0.15) < 0.02, "De espaldas la cámara se arrima (%.2f)" % player.camera_arm.spring_length)
	tap(KEY_E)
	await frames(150)
	check(absf(player.camera_arm.spring_length - length) < 0.001, "Arriba recupera su distancia (%.2f)" % player.camera_arm.spring_length)

	# Morir colgado no deja la pose puesta sobre el cuerpo.
	stage_ledge(false)
	await frames(2)
	tap(KEY_1)
	tap(KEY_E)
	await frames(40)
	player.vitality.take_damage(0.0, player.vitality.max_vitality)
	await frames(5)
	check(not player._ledge_gun.active and hang_pose().weight == 0.0, "Muerto colgado, la pose se retira")

	stage_ledge(false)
	await frames(2)
	tap(KEY_E)
	await frames(30)
	tap(KEY_2)
	await frames(30)
	check(player.is_ledge_hanging and not player._ledge_gun.active and player._weapons.equipped != &"rifle",
		"Un arma larga no se saca colgado")
	print("Cornisa armada: %d comprobaciones, %d fallos" % [checks, failures])
	quit(1 if failures else 0)
