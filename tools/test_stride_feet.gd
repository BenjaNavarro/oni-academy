extends "res://tools/test_player_actions.gd"
## godot --headless --fixed-fps 60 --script tools/test_stride_feet.gd
## Al encadenar saltos en carrera o bunny hops, la pierna adelantada en el aire
## alterna de un salto al siguiente. En ambos sprints se comprueba también
## el pie que recibe el peso en cada aterrizaje de la cadena.


func _run() -> void:
	await _steps([3], 12.0)
	# Desde el primer cuadro hasta el final de la ventana de encadenamiento.
	await _steps([1, 6, 11, 3, 13], 12.0)
	# Cruzar el umbral sobrehumano durante un salto y seguir alternando.
	await _steps([3], 13.0)
	var leads: Array = await _chain(true, false)
	check(_alternates(leads), "Bunny hop con Shift alterna la pierna: %s" % " ".join(leads))
	leads = await _chain(false, false)
	check(_alternates(leads.slice(1)), "Bunny hop sin Shift alterna la pierna: %s" % " ".join(leads))
	check(leads[1] != "L", "Tras el salto genérico (pierna izquierda) sigue la derecha: %s" % " ".join(leads))
	leads = await _chain(true, true)
	check(_alternates(leads), "Saltos en carrera encadenados alternan la pierna: %s" % " ".join(leads))
	print("Pies al saltar. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _alternates(leads: Array) -> bool:
	if leads.size() < 4 or leads.has("="):
		return false
	for i in range(1, leads.size()):
		if leads[i] == leads[i - 1]:
			return false
	return true


## Un apoyo alterno por salto. Medir las puntas reales después de resolver la IK.
func _steps(delays: Array[int], max_speed: float) -> void:
	var world := fixture(Vector3(0, 0.01, 30))
	var p = world.get_node("Player")
	p.bhop_max_speed = max_speed
	var rig: Skeleton3D = p.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	var toes := [rig.find_bone("mixamorig_LeftToeBase"), rig.find_bone("mixamorig_RightToeBase")]
	var pose := [Vector3.ZERO, Vector3.ZERO]
	# Fuera de esta señal, la pose todavía no incluye la IK.
	rig.skeleton_updated.connect(func() -> void:
		for i in 2:
			pose[i] = rig.global_transform * rig.get_bone_global_pose(toes[i]).origin)
	for frame in 6:
		await physics_frame
	p.movement_input.move = Vector2.UP
	p.movement_input.held.assign([&"sprint", &"move_forward"])
	for frame in 70:
		await physics_frame
	p.execute_bunny_hop("perfect")
	var steps := []
	var landings := []
	# Al entrar en el sprint aún se está soltando el apoyo del salto inicial.
	# Contar cada nueva llegada solo después de ver ese pie en vuelo.
	var lifted := [false, false]
	var last := [Vector3.ZERO, Vector3.ZERO]
	var planted := [0, 0]
	var grounded := 0
	var slides := 0
	var stance := 0
	var lowest := INF
	const HOPS := 10
	for frame in 360:
		p.stamina = p.max_stamina
		await physics_frame
		await process_frame
		var sprinting: bool = p.active_model_animation == "runtime/sprint"
		grounded = grounded + 1 if p.is_on_floor() else 0
		if grounded == 1 and sprinting and p.bhop_chain_count >= 2:
			landings.append(frame)
		if landings.size() == HOPS and grounded == 5:
			break
		if landings.size() < HOPS and grounded == delays[landings.size() % delays.size()]:
			var timing: String = p.get_bhop_timing()
			check(timing != "miss", "La pulsación en el cuadro %d entra en la ventana" % grounded)
			p.execute_bunny_hop(timing)
		for i in 2:
			var height: float = pose[i].y
			if sprinting and p.bhop_chain_count >= 2:
				if height > 0.12:
					lifted[i] = true
					planted[i] = 0
				elif height < 0.06 and (lifted[i] or planted[i] > 0):
					planted[i] += 1
					if lifted[i]:
						lifted[i] = false
						steps.append([frame, "LR"[i]])
					# Los dos primeros cuadros son la llegada del pie.
					if planted[i] > 2:
						stance += 1
						if (pose[i] - last[i]).slide(Vector3.UP).length() * 60.0 > p.get_horizontal_speed() * 0.35:
							slides += 1
				lowest = minf(lowest, height)
			last[i] = pose[i]
	var feet: Array = steps.map(func(step: Array) -> String: return step[1])
	check(_alternates(feet), "El sprint alterna los pies: %s" % " ".join(feet))
	var hops := landings.size()
	check(hops == HOPS and feet.size() == hops, "Un apoyo por salto (%d apoyos, %d saltos)" % [feet.size(), hops])
	var off := 0
	for i in mini(hops, steps.size()):
		off = maxi(off, absi(steps[i][0] - landings[i]))
	check(off <= 1, "Un pie llega al suelo con cada aterrizaje (%d cuadros)" % off)
	check(stance > 20 and slides * 10 <= stance, "El pie de apoyo no patina (%d de %d cuadros)" % [slides, stance])
	check(lowest > -0.01, "Las puntas no atraviesan el suelo (%.3f m)" % lowest)
	await dispose(world)


## La pierna más adelantada a mitad de vuelo de cada salto. Con `steps_only`, la
## cadena se reinicia antes de cada salto para que todos sean saltos en carrera.
func _chain(sprint: bool, steps_only: bool) -> Array:
	var world := fixture()
	var p = world.get_node("Player")
	p.superhuman_speed = 5.0
	for frame in 6:
		await physics_frame
	p.movement_input.move = Vector2.UP
	p.movement_input.held.assign([&"sprint", &"move_forward"] if sprint else [&"move_forward"])
	for frame in 70:
		await physics_frame
	var leads := []
	var hops := 1
	var air := 0
	var was_floor := true
	p.execute_bunny_hop("perfect")
	for frame in 260:
		await physics_frame
		await process_frame
		if not p.is_on_floor():
			air += 1
			if air == 12:
				leads.append(_lead(p))
		elif not was_floor:
			air = 0
			if hops < 6:
				hops += 1
				if steps_only:
					p.bhop_chain_count = 0
				p.execute_bunny_hop("perfect")
		was_floor = p.is_on_floor()
	await dispose(world)
	return leads


func _lead(p) -> String:
	var rig: Skeleton3D = p.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	var left: Vector3 = p.to_local(rig.global_transform * rig.get_bone_global_pose(rig.find_bone("mixamorig_LeftFoot")).origin)
	var right: Vector3 = p.to_local(rig.global_transform * rig.get_bone_global_pose(rig.find_bone("mixamorig_RightFoot")).origin)
	# El personaje mira hacia -Z.
	if left.z < right.z - 0.05:
		return "L"
	if right.z < left.z - 0.05:
		return "R"
	return "="
