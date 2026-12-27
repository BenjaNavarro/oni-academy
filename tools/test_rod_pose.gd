extends "res://tools/test_melee.gd"
## godot --headless --fixed-fps 60 --script tools/test_rod_pose.gd
## Medir después de aplicar la IK de piernas, el torso y los agarres.

var rig: Skeleton3D


func _run() -> void:
	for slot in [KEY_3, KEY_4]:
		fixture()
		rig = player.get_node("visuals/mixamo_base/Armature/Skeleton3D")
		await frames(12)
		tap(slot)
		await frames(12)
		for move in [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN,
				Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			await _swing(move)
		tap(KEY_Q)
		await frames(24)
		await _swing(Vector2.ZERO)
		await _swing(Vector2.LEFT)
		await _feint_link()
		key(KEY_C, true)
		await frames(34)
		await _swing(Vector2.RIGHT)
		key(KEY_C, false)
		await frames(34)
		# El mapa usa escala doble. El pie plantado se mide en el mundo
		# para detectar también el deslizamiento causado por la cápsula.
		player.scale = Vector3.ONE * 2.0
		player.rotation.y = 1.20
		await frames(22)
		await _swing(Vector2.RIGHT)
		key(KEY_A, true)
		await frames(35)
		await _swing(Vector2.LEFT, true)
		key(KEY_A, false)
		await frames(18)
	stage.free()
	await process_frame
	print("Golpes con vara. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _joint(name: String) -> Transform3D:
	return rig.global_transform * rig.get_bone_global_pose(rig.find_bone("mixamorig_" + name))


func _swing(move: Vector2, moving := false) -> void:
	player.stamina = player.max_stamina
	var start: Transform3D = player.global_transform
	var scale := start.basis.y.length()
	var weapon = player._weapons.pose
	var staff: bool = weapon.weapon == &"staff"
	var low: bool = player.is_crouching
	# Golpes sueltos: sin la vuelta del segundo lateral encadenado (ver test_spin.gd).
	player._melee._break_chain()
	player._weapons.press(&"attack", true, move)
	var strike: Strike = player._melee.strike
	var travel := Catalog.travel_sign(strike.cut)
	var label := "%s %s (%s) " % [weapon.weapon, Catalog.cut_name(strike.cut), move]
	var first := "Right" if player._melee.staff_step.step_side > 0 else "Left"
	var push := "Left" if first == "Right" else "Right"
	var data := {"grip": 0.0, "drift": 0.0, "lift": 0.0, "heel": 0.0, "tip": INF,
		"wind": 0.0, "finish": 0.0, "load": 0.0, "height": 0.0, "knee_step": 0.0,
		"free": [0.0, 0.0], "flex": PI}
	var measure := func() -> void:
		if not strike.is_busy():
			return
		var to_local: Transform3D = player.global_transform.affine_inverse()
		var model = weapon.model
		for side in [-1, 1]:
			var main: bool = side == strike.side
			if not main and not staff:
				continue
			var i := int(side > 0)
			# La mano que suelta el mango al final de un corte lateral no lo sigue.
			data.free[i] = maxf(data.free[i], weapon._free[i])
			if weapon._free[i] > 0.0:
				continue
			var hand_name := "RightHand" if side > 0 else "LeftHand"
			var elbow := _joint(hand_name.replace("Hand", "ForeArm")).origin
			var bent := _joint(hand_name.replace("Hand", "Arm")).origin.direction_to(elbow).angle_to(elbow.direction_to(_joint(hand_name).origin))
			if strike.phase != Strike.Phase.WINDUP:
				data.flex = minf(data.flex, bent)
			# La mano gira alrededor del mango: se mide el punto de la palma que lo sujeta.
			var palm: Vector3 = weapon.palm_point(_joint("RightHand" if side > 0 else "LeftHand"), scale)
			var target: Vector3 = model.to_global(Vector3(0, 0, weapon._wrist(main).z))
			data.grip = maxf(data.grip, palm.distance_to(target) / scale)
		var tip: Vector3 = model.transform * (Vector3.FORWARD * model.rod_length)
		data.tip = minf(data.tip, tip.y)
		var hips := to_local * _joint("Hips")
		var yaw := Vector3.FORWARD.signed_angle_to(hips.basis.z.slide(Vector3.UP), Vector3.UP)
		var knee := (to_local * _joint(push + "Leg")).origin
		if data.has("knee"):
			data.knee_step = maxf(data.knee_step, knee.distance_to(data.knee))
		data.knee = knee
		var foot := (to_local * _joint(first + "Foot")).origin
		data.lift = maxf(data.lift, foot.y)
		if strike.phase == Strike.Phase.WINDUP:
			data.load = hips.origin.y
			data.wind = yaw
		if strike.phase != Strike.Phase.ACTIVE:
			return
		var support := push if strike.progress() < 0.49 else first
		var toe := _joint(support + "ToeBase").origin
		if not data.has(support):
			data[support] = toe
		data.drift = maxf(data.drift, toe.distance_to(data[support]) / scale)
		data.heel = maxf(data.heel, (to_local * _joint(push + "Foot")).origin.y)
		data.finish = yaw
		data.height = hips.origin.y
	rig.skeleton_updated.connect(measure)
	await frames(68)
	rig.skeleton_updated.disconnect(measure)
	player._melee.release(&"attack")
	check(data.has(push) and data.has(first), label + "completa el arco")
	check(data.grip < 0.012, label + "mantiene los agarres (%.3f m)" % data.grip)
	check(data.flex < deg_to_rad(50.0), label + "estira el brazo al cortar (%.0f°)" % rad_to_deg(data.flex))
	if staff and travel != 0:
		var gone := 0 if travel > 0 else 1
		check(data.free[gone] > 0.9 and data.free[1 - gone] == 0.0, label + "suelta la mano contraria al corte %s" % [data.free])
	else:
		check(data.free == [0.0, 0.0], label + "no suelta ninguna mano %s" % [data.free])
	check(data.knee_step < 0.23, label + "rodilla sin saltos (%.3f m)" % data.knee_step)
	check(data.tip >= 0.02, label + "punta fuera del suelo (%.3f m)" % data.tip)
	check(player._melee_pose.rod.weight == 0.0, label + "recupera la guardia")
	if moving:
		check(absf(data.finish) < deg_to_rad(80.0), label + "descuenta el giro de la marcha")
		return
	var motion: Vector3 = start.affine_inverse() * player.global_position
	if not staff or low:
		check(motion.length() < 0.01, label + "no añade desplazamiento físico")
	else:
		var direction := Vector3.FORWARD if move.is_zero_approx() else Vector3(move.x, 0.0, move.y).normalized()
		check(motion.dot(direction) > 0.08 and motion.length() < 0.25, label + "conserva el paso de la larga")
	if low:
		check(absf(data.finish) < 0.31, label + "giro corto de rodillas")
		return
	check(data.drift < 0.025, label + "apoyo estable (%.3f m)" % data.drift)
	check(data.lift > 0.12 and data.heel > 0.109, label + "levanta el pie y pivota sobre el otro")
	if travel != 0:
		var turn: float = (data.wind - data.finish) * travel
		check(turn > (0.74 if staff else 0.52), label + "carga y gira en la dirección del barrido")
	elif move == Vector2.DOWN:
		check(data.height - data.load > 0.04, label + "empuja desde las piernas")
	else:
		check(data.load - data.height > 0.04, label + "baja la cadera al cortar")


func _feint_link() -> void:
	player.stamina = player.max_stamina
	var pose = player._melee_pose.rod
	var start: Vector3 = player.global_position
	player._weapons.press(&"attack", true, Vector2.LEFT)
	await frames(5)
	player._melee.press(&"block-aim", Vector2.ZERO, false)
	player._melee.release(&"block-aim")
	await frames(5)
	check(player._melee.strike.feint and pose.weight > 0.0, "El amague carga la cadera")
	check(player.global_position.distance_to(start) < 0.01, "El amague no desplaza el cuerpo")
	player._weapons.press(&"attack", true, Vector2.RIGHT)
	await frames(22)
	check(player._melee.strike.cut == Catalog.Cut.RIGHT, "El revés recoge el amague")
	player._melee.cancel_strike()
	await frames(12)
	check(pose.weight == 0.0 and pose.hips.is_zero_approx() and pose.heel.is_zero_approx(),
		"Una interrupción libera la cadera y los apoyos")
