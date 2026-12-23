extends "res://tools/test_beam_combat.gd"
## godot --headless --fixed-fps 60 --script tools/test_beam_crouch.gd
## Caminata agachada en plataformas angostas: apoyos, rodillas, postura y combate.

var _rig: Skeleton3D


func _run() -> void:
	for across in [false, true]:
		await _walk(across)
		await _fight(across)
	await _change_stance()
	await _low_ceiling()
	await _exit()
	stage.free()
	await process_frame
	print("Agachado en viga. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _bone(bone: String) -> Vector3:
	return _rig.to_global(_rig.get_bone_global_pose(_rig.find_bone("mixamorig_" + bone)).origin)


func _crouched(across: bool) -> void:
	await _on_beam(across)
	_rig = player._foot_ik.get_parent()
	key(KEY_C, true)
	await _watch(30)
	check(player.is_crouching and player.active_model_animation == "runtime/beam_crouch_idle", "C agacha en equilibrio")


func _walk(across: bool) -> void:
	await _crouched(across)
	var pose := {}
	_rig.skeleton_updated.connect(func():
		for bone in ["LeftFoot", "RightFoot", "LeftLeg", "RightLeg", "LeftUpLeg", "RightUpLeg", "Hips"]:
			pose[bone] = _bone(bone))
	for code in [KEY_D, KEY_A] if across else [KEY_W, KEY_S]:
		var from: float = player.position.z
		key(code, true)
		await _watch(30)
		check(player.active_model_animation == "runtime/beam_crouch_walk", "Camina agachado por la viga")
		var previous := {}
		var slide := 0.0
		var knee_turn := 0.0
		var hips := 0.0
		for i in 100:
			await _watch(1)
			await process_frame
			if not previous.is_empty():
				var foot := "LeftFoot" if pose.LeftFoot.y < pose.RightFoot.y else "RightFoot"
				slide += absf(pose[foot].z - previous[foot].z) * 0.6
				for side in ["Left", "Right"]:
					knee_turn = maxf(knee_turn, rad_to_deg(_bend(pose, side).angle_to(_bend(previous, side))))
			hips = maxf(hips, pose.Hips.y - TOP)
			previous = pose.duplicate()
		check(is_equal_approx(player.get_horizontal_speed(), player.beam_crouch_speed), "Respeta la velocidad agachada")
		key(code, false)
		await _watch(25)
		var label := "Tecla %s" % OS.get_keycode_string(code)
		check(absf(player.position.z - from) > 1.2, label + ": avanza (%.2f m)" % absf(player.position.z - from))
		check(slide < 0.12, label + ": el pie de apoyo no patina (%.3f m/s)" % slide)
		check(knee_turn < 12.0, label + ": las rodillas no saltan (%.1f°)" % knee_turn)
		check(hips < 0.70, label + ": conserva la cadera baja (%.2f m)" % hips)
		check(player.active_model_animation == "runtime/beam_crouch_idle", label + ": se detiene agachado")
	_stayed("Caminata agachada")
	key(KEY_C, false)


func _bend(pose: Dictionary, side: String) -> Vector3:
	var hip: Vector3 = pose[side + "UpLeg"]
	var along := hip.direction_to(pose[side + "Foot"])
	return (pose[side + "Leg"] - hip).slide(along)


func _fight(across: bool) -> void:
	for slot in [KEY_0, KEY_3, KEY_4]:
		await _crouched(across)
		tap(slot)
		await _watch(20)
		var log := _record_strikes()
		key(KEY_W, true)
		mouse(true)
		await _watch(50)
		mouse(false)
		key(KEY_W, false)
		await _watch(25)
		check(log.size() >= 1, "Ataca agachado")
		_button(MOUSE_BUTTON_RIGHT, true)
		await _watch(20)
		check(player._melee.guard.active and player._melee.guard.low, "Bloquea agachado")
		_button(MOUSE_BUTTON_RIGHT, false)
		tap(KEY_V)
		await _watch(60)
		check(log.back()[0] == Catalog.Kind.KICK and player.is_crouching, "Patea agachado")
		_stayed("Combate agachado")
		key(KEY_C, false)


func _change_stance() -> void:
	await _on_beam()
	key(KEY_W, true)
	await _watch(40)
	for crouch in [true, false]:
		key(KEY_C, crouch)
		await _watch(30)
		check(player.active_model_animation == ("runtime/beam_crouch_walk" if crouch else "runtime/beam_walk"),
			"Cambia de postura sin dejar de caminar")
	key(KEY_W, false)
	_stayed("Cambio de postura")


## Donde no cabe de pie se cruza agachado y no se levanta hasta salir.
func _low_ceiling() -> void:
	await _on_beam()
	box(Vector3(0, TOP + 1.7, -2.2), Vector3(3, 0.3, 2.0))
	key(KEY_C, true)
	await _watch(15)
	key(KEY_W, true)
	await _watch(150)
	key(KEY_C, false)
	await _watch(20)
	check(player.is_crouching and player.position.z < -1.2, "Bajo el techo sigue agachado")
	await _watch(160)
	check(not player.is_crouching and player.position.z < -3.2, "Al salir se levanta (%.2f)" % player.position.z)
	key(KEY_W, false)
	_stayed("Paso bajo")


func _exit() -> void:
	await _crouched(true)
	key(KEY_W, true)
	key(KEY_SPACE, true)
	await frames(6)
	key(KEY_SPACE, false)
	await frames(60)
	check(absf(player.position.x) > 0.4 and player.position.y < 0.3, "Saltar permite salir de la viga (%s)" % player.position)
	key(KEY_W, false)
	key(KEY_C, false)
