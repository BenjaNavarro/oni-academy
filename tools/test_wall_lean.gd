extends "res://tools/test_object_carry.gd"
## godot --headless --fixed-fps 60 --script tools/test_wall_lean.gd

const WALL_X := -0.6
const PARTS := ["LeftArm", "RightArm", "LeftForeArm", "RightForeArm", "LeftHand", "RightHand", "Head", "Spine2", "Hips", "LeftFoot", "RightFoot"]
var rig: Skeleton3D
## Pose final: fuera del dibujo el rig vuelve a la animación sin modificar.
var _pose := {}
var _gear_gap := INF


func _run() -> void:
	await _side()
	await _back()
	await _turn()
	await _refused()
	await _exits()
	stage.free()
	await process_frame
	print("Apoyo en la pared. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


## Pared a la izquierda; `yaw` gira al personaje.
func _by_wall(yaw := 0.0, height := 4.0) -> void:
	fixture()
	box(Vector3(WALL_X - 0.5, height * 0.5, 0), Vector3(1, height, 12))
	player.rotation.y = yaw
	rig = player.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	rig.skeleton_updated.connect(_snapshot)
	await frames(12)


func _snapshot() -> void:
	for bone in PARTS + ["Neck"]:
		_pose[bone] = rig.to_global(rig.get_bone_global_pose(rig.find_bone("mixamorig_" + bone)).origin)
	_gear_gap = INF
	for point in player._gear.contact_points():
		_gear_gap = minf(_gear_gap, player.to_global(point).x - WALL_X)


func _bone(bone: String) -> Vector3:
	return _pose[bone]


## Hueco entre la pared y lo más cercano: [distancia, nombre].
func _nearest() -> Array:
	var best := [INF, ""]
	for bone in PARTS:
		var gap := _bone(bone).x - WALL_X
		if gap < best[0]:
			best = [gap, bone]
	if _gear_gap < best[0]:
		best = [_gear_gap, "equipo"]
	return best


func _tilt() -> float:
	return rad_to_deg((_bone("Neck") - _bone("Hips")).angle_to(Vector3.UP))


func _side() -> void:
	for weapon: Key in [KEY_0, KEY_1, KEY_2, KEY_3, KEY_4]:
		await _by_wall()
		tap(weapon)
		await frames(20)
		var feet := [_bone("LeftFoot"), _bone("RightFoot")]
		var before := _bone("LeftArm").x
		var position: Vector3 = player.position
		tap(KEY_Q)
		await frames(60)
		var label := OS.get_keycode_string(weapon)
		check(player.is_wall_leaning, "Q apoya el hombro en la pared (arma %s)" % label)
		check(player._melee.lead_side == 1, "La mano del arma queda del lado libre (arma %s)" % label)
		check(_bone("LeftArm").x < before - 0.12, "El hombro se acerca a la pared: %.2f m (arma %s)" % [before - _bone("LeftArm").x, label])
		var nearest := _nearest()
		check(nearest[0] > -0.01, "Nada atraviesa la pared: %.3f %s (arma %s)" % [nearest[0], nearest[1], label])
		check(_bone("LeftFoot").distance_to(feet[0]) < 0.03 and _bone("RightFoot").distance_to(feet[1]) < 0.03,
			"Los pies siguen plantados: %.3f %.3f (arma %s)" % [_bone("LeftFoot").distance_to(feet[0]), _bone("RightFoot").distance_to(feet[1]), label])
		check(player.position.distance_to(position) < 0.01, "La cápsula no se mueve (arma %s)" % label)
		print("arma ", label, ": ", snappedf(_tilt(), 0.1), "°, hueco ", nearest)
	tap(KEY_Q)
	await frames(50)
	check(not player.is_wall_leaning and _tilt() < 8.0, "Otra Q se separa de la pared")
	check(player._melee.lead_side == -1, "Y cambia de hombro")
	tap(KEY_Q)
	await frames(50)
	check(player.is_wall_leaning and player._melee.lead_side == 1, "Al volver a apoyarse recupera el hombro libre")


func _back() -> void:
	# De espaldas a la pared, que está en -X.
	await _by_wall(-PI / 2)
	var before := _bone("Spine2").x
	tap(KEY_Q)
	await frames(60)
	var nearest := _nearest()
	check(player.is_wall_leaning and player._wall_lean.side(player) == 0, "De espaldas también se apoya")
	check(_bone("Spine2").x < before - 0.04, "La espalda se inclina: %.3f m" % (before - _bone("Spine2").x))
	check(nearest[0] > -0.01, "La mochila no atraviesa la pared: %s" % [nearest])
	print("espalda con equipo: ", snappedf(_tilt(), 0.1), "°, hueco ", nearest)
	for id in [&"backpack", &"staff", &"rifle", &"shield"]:
		player.inventory.remove(id)
	await frames(60)
	check(player.is_wall_leaning and _bone("Spine2").x < before - 0.15, "Sin mochila se recuesta más")
	nearest = _nearest()
	check(nearest[0] > -0.01, "La espalda no atraviesa la pared: %s" % [nearest])
	print("espalda sin equipo: ", snappedf(_tilt(), 0.1), "°, hueco ", nearest)


func _turn() -> void:
	await _by_wall()
	tap(KEY_Q)
	await frames(30)
	# Girar por la espalda hasta dejar la pared a la derecha.
	for i in 60:
		player.rotate_y(-PI / 60)
		player._turn_in_place.add_yaw(-PI / 60)
		await physics_frame
	await frames(40)
	check(player.is_wall_leaning and player._melee.lead_side == -1, "Al girar, el arma pasa al nuevo lado libre")
	check(_nearest()[0] > -0.01, "Girado tampoco atraviesa la pared: %s" % [_nearest()])
	player.rotate_y(PI / 2)
	await frames(2)
	check(player.is_wall_leaning, "De espaldas sigue apoyado")
	player.rotate_y(PI)
	await frames(2)
	check(not player.is_wall_leaning, "De frente a la pared se separa")


func _refused() -> void:
	await _by_wall(PI / 2)
	tap(KEY_Q)
	await frames(4)
	check(not player.is_wall_leaning and player._melee.lead_side == -1, "De frente a la pared Q solo cambia de hombro")
	await _by_wall(0.0, 1.0)
	tap(KEY_Q)
	await frames(4)
	check(not player.is_wall_leaning and player._melee.lead_side == -1, "Un muro bajo no sirve de apoyo")
	await _by_wall()
	player.position.x = 1.0
	await frames(4)
	tap(KEY_Q)
	await frames(4)
	check(not player.is_wall_leaning and player._melee.lead_side == -1, "Lejos de la pared Q solo cambia de hombro")


func _exits() -> void:
	for exit: Key in [KEY_D, KEY_C, KEY_SPACE]:
		await _by_wall()
		tap(KEY_Q)
		await frames(40)
		check(player.is_wall_leaning, "Apoyado antes de salir")
		key(exit, true)
		await frames(3)
		check(not player.is_wall_leaning, "%s separa de la pared" % OS.get_keycode_string(exit))
		key(exit, false)
		await frames(60)
		check(player._foot_ik.wall_lean.weight == 0.0 and player._gear.staff_upright == 0.0, "La pose se deshace por completo")
	await _by_wall()
	tap(KEY_1)
	tap(KEY_Q)
	await frames(40)
	var ammo: int = player._weapons.ammo[&"pistol"]
	mouse(true)
	mouse(false)
	await frames(6)
	check(player.is_wall_leaning and player._weapons.ammo[&"pistol"] == ammo - 1, "Se puede disparar apoyado")
	player.knock_down(Vector3.RIGHT)
	await frames(2)
	check(player._foot_ik.wall_lean.weight == 0.0, "Un derribo suelta la pared")
