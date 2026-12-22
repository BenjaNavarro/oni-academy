extends "res://tools/test_traversal.gd"
## godot --headless --fixed-fps 60 --script tools/test_beam_knees.gd
## En la viga las rodillas no cambian de golpe el lado hacia el que se doblan (de frente ni de lado).

var rig: Skeleton3D
var recording := false
var bends := {"Left": [], "Right": []}


func _bone(bone: String) -> Vector3:
	return rig.global_transform * rig.get_bone_global_pose(rig.find_bone("mixamorig_" + bone)).origin


## Dirección del doblez: la rodilla respecto de la recta cadera-tobillo, tras el IK de pies.
func _sample() -> void:
	if not recording:
		return
	for side in bends:
		var hip := _bone(side + "UpLeg")
		var ankle := _bone(side + "Foot")
		var knee := _bone(side + "Leg") - hip
		var along := (ankle - hip).normalized()
		bends[side].append(knee - along * knee.dot(along))


func _worst_jump() -> float:
	var worst := 0.0
	for side in bends:
		var list: Array = bends[side]
		for i in range(1, list.size()):
			if list[i].length() > 0.02 and list[i - 1].length() > 0.02:
				worst = maxf(worst, rad_to_deg(list[i - 1].angle_to(list[i])))
	return worst


func _run() -> void:
	for facing in ["de lado", "de frente"]:
		map_player(Vector3(4.55, 1.72, 2), -PI * 0.5)
		rig = player.get_node("visuals/mixamo_base/Armature/Skeleton3D")
		var last: SkeletonModifier3D
		for child in rig.get_children():
			if child is SkeletonModifier3D:
				last = child
		last.modification_processed.connect(_sample)
		await frames(3)
		tap(KEY_E)
		await frames(24)
		tap(KEY_E)
		await frames(90)
		check(player._beam.active, "Sobre la viga (%s)" % facing)
		var walk_key := KEY_D
		if facing == "de frente":
			player.rotation.y = PI
			walk_key = KEY_W
			await frames(20)
		bends = {"Left": [], "Right": []}
		var start_z: float = player.position.z
		recording = true
		key(walk_key, true)
		await frames(120)
		key(walk_key, false)
		await frames(40)
		recording = false
		check(absf(player.position.z - start_z) > 1.0, "Camina por la viga %s (%.2f m)" % [facing, player.position.z - start_z])
		var worst := _worst_jump()
		check(worst < 12.0, "Las rodillas no saltan caminando %s (máx. %.1f° por cuadro)" % [facing, worst])
	stage.free()
	await process_frame
	print("Rodillas en la viga. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)
