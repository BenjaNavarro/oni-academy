extends "res://tools/test_player_actions.gd"
## godot --headless --fixed-fps 60 --script tools/test_stride_feet.gd
## Al encadenar saltos en carrera o bunny hops, la pierna adelantada en el aire
## alterna de un salto al siguiente.


func _run() -> void:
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


## La pierna más adelantada a mitad de vuelo de cada salto. Con `steps_only`, la
## cadena se reinicia antes de cada salto para que todos sean saltos en carrera.
func _chain(sprint: bool, steps_only: bool) -> Array:
	var world := fixture()
	var p = world.get_node("Player")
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
