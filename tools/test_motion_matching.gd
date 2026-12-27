extends "res://tools/test_player_actions.gd"
## godot --headless --fixed-fps 60 --script tools/test_motion_matching.gd

const Motion = preload("res://scripts/player/animation/motion_matching.gd")

func _nearest(db: PackedFloat32Array, q: PackedFloat32Array, current := -1) -> int:
	return ClassDB.class_call_static(&"OniMotionSearch", &"nearest", db, q, current)

func _search_tests() -> void:
	var q := PackedFloat32Array()
	q.resize(Motion.WIDTH)
	q[26] = 1.0
	q[27] = 1.0
	var other := q.duplicate()
	other[0] = 1.0
	var db := other + q
	check(_nearest(db, q) == 1, "Elige la trayectoria más próxima")
	check(_nearest(db, other) == 0, "Un cambio de dirección altera la selección")
	db[0] = 0.1
	check(_nearest(db, q, 0) == 0, "Evita avanzar un cuadro si la mejora es mínima")
	var distant := db + db + db + db
	distant[0] = 3.0
	check(_nearest(distant, q, 0) == 7, "Sale del paso si el nuevo rumbo lo exige")
	db[0] = 0.0
	db[12] = 0.4
	check(_nearest(db, q) == 1, "Con igual trayectoria importa la posición del tobillo")
	db[12] = 0.0
	db[18] = 2.0
	check(_nearest(db, q) == 1, "Con igual postura importa la velocidad del tobillo")
	db[55] = 0.0
	check(_nearest(db, q) == 0, "No elige la cola sin trayectoria futura")
	var turn := q.duplicate()
	turn[26] = 3.0
	var gait := q.duplicate()
	check(_nearest(turn + gait, q) == 1, "Con igual encaje prefiere la marcha estable a la transición")
	gait[12] = 0.4
	check(_nearest(turn + gait, q) == 0, "Elige la transición si encaja claramente mejor")
	check(_nearest(db.slice(1), q) == -1 and _nearest(db, q.slice(1)) == -1, "Descarta dimensiones inválidas")
	check(_nearest(db, q, 2) == -1, "Descarta cursores fuera de rango")

## Al frenar, los pies no patinan hasta el reposo: se quedan y se acomodan a pasos.
func _stop_tests() -> void:
	var world := fixture()
	var p = world.get_node("Player")
	var rig: Skeleton3D = p.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	var toes := [rig.find_bone("mixamorig_LeftToeBase"), rig.find_bone("mixamorig_RightToeBase")]
	# Posición final de las puntas, después de la IK.
	var now: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var grab := func() -> void:
		for i in 2:
			now[i] = rig.global_transform * rig.get_bone_global_pose(toes[i]).origin
	rig.skeleton_updated.connect(grab)
	for frame in 40:
		await physics_frame
	var rest := [p.to_local(now[0]), p.to_local(now[1])]
	var bot = p.movement_input
	for sprint in [false, true]:
		bot.held.clear()
		if sprint:
			bot.held.append(&"sprint")
		var slid := 0.0
		# Frenar en distintos momentos del paso.
		for rep in 3:
			bot.move = Vector2.UP
			for frame in 60 + rep * 7:
				p.stamina = 100.0
				await physics_frame
			bot.move = Vector2.ZERO
			for frame in 75:
				var before := now.duplicate()
				await physics_frame
				for i in 2:
					if now[i].y < rest[i].y + p.global_position.y + 0.01:
						slid += Vector2(now[i].x - before[i].x, now[i].z - before[i].z).length()
			for i in 2:
				check(p.to_local(now[i]).distance_to(rest[i]) < 0.06, "Tras frenar, el pie %d llega al reposo" % i)
		print("Frenada · sprint=", sprint, " · deslizamiento ", roundi(slid / 3.0 * 100.0), " cm")
		check(slid / 3.0 < 0.35, "Los pies no patinan al frenar (sprint=%s)" % sprint)
	# Volver a andar a medio acomodo no teletransporta los pies.
	bot.held.clear()
	for wait in [20, 36, 44]:
		bot.move = Vector2.UP
		for frame in 60:
			await physics_frame
		bot.move = Vector2.ZERO
		for frame in wait:
			await physics_frame
		bot.move = Vector2.RIGHT
		var before := now.duplicate()
		await physics_frame
		for i in 2:
			check(now[i].distance_to(before[i]) < 0.1, "Reanudar a los %d cuadros no salta (pie %d)" % [wait, i])
	bot.move = Vector2.ZERO
	await dispose(world)

## Al arrancar corriendo y al invertir la marcha, el pie de apoyo se queda
## en su sitio y el otro cambia de lugar por el aire.
func _drive_tests() -> void:
	var world := fixture()
	var p = world.get_node("Player")
	var rig: Skeleton3D = p.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	var toes := [rig.find_bone("mixamorig_LeftToeBase"), rig.find_bone("mixamorig_RightToeBase")]
	var now: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	rig.skeleton_updated.connect(func() -> void:
		for i in 2:
			now[i] = rig.global_transform * rig.get_bone_global_pose(toes[i]).origin)
	for frame in 40:
		await physics_frame
	var floor_y := minf(now[0].y, now[1].y) + 0.015
	var home: Vector3 = p.global_position
	var bot = p.movement_input
	for test: Array in [["Arrancar corriendo", true, false, 0.25], ["Invertir caminando", false, true, 0.15], ["Invertir corriendo", true, true, 0.15]]:
		var slid := 0.0
		for rep in 4:
			bot.held.clear()
			bot.move = Vector2.ZERO
			p.global_position = home
			p.velocity = Vector3.ZERO
			for frame in 40:
				await physics_frame
			if test[1]:
				bot.held.append(&"sprint")
			if test[2]:
				bot.move = Vector2.UP
				for frame in 50 + rep * 9:
					p.stamina = 100.0
					await physics_frame
			bot.move = Vector2.DOWN if test[2] else Vector2.UP
			for frame in 45:
				var before := now.duplicate()
				p.stamina = 100.0
				await physics_frame
				for i in 2:
					if now[i].y < floor_y and before[i].y < floor_y:
						slid += Vector2(now[i].x - before[i].x, now[i].z - before[i].z).length() / 4.0
		print(test[0], " · deslizamiento ", roundi(slid * 100.0), " cm")
		check(slid < test[3], test[0] + ": los pies no patinan")
	# Con un hueco entre W y S el cuerpo pasa por velocidad cero: no es un reposo.
	var mm: Motion = p._model_animation.motion
	for gap in [4, 6, 8, 10]:
		for sprint in [false, true]:
			bot.held.clear()
			bot.move = Vector2.ZERO
			p.global_position = home
			p.velocity = Vector3.ZERO
			for frame in 40:
				await physics_frame
			if sprint:
				bot.held.append(&"sprint")
			bot.move = Vector2.UP
			for frame in 50:
				await physics_frame
			var idle := 0
			for frame in gap + 40:
				bot.move = Vector2.ZERO if frame < gap else Vector2.DOWN
				await physics_frame
				if frame > gap and mm.take == "ID":
					idle += 1
			check(idle <= 1, "De W a S con hueco %d no se queda en reposo (sprint=%s, %d cuadros)" % [gap, sprint, idle])
	# Contra una pared sí se queda quieto en vez de andar en el sitio.
	bot.held.clear()
	bot.move = Vector2.ZERO
	p.global_position = home
	box(world, home + Vector3(0.0, 1.5, -1.2), Vector3(6.0, 3.0, 0.4))
	bot.move = Vector2.UP
	for frame in 90:
		await physics_frame
	check(p.get_horizontal_speed() < 0.1 and mm.take == "ID", "Empujando una pared se queda en reposo")
	await dispose(world)

## Corriendo de lado los brazos se doblan y balancean; en las demás tomas
## manda la captura.
func _arm_tests() -> void:
	var world := fixture()
	var p = world.get_node("Player")
	var rig: Skeleton3D = p.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	var mm: Motion = p._model_animation.motion
	var names := ["Hips", "LeftArm", "LeftForeArm", "LeftHand"]
	var now := {}
	rig.skeleton_updated.connect(func() -> void:
		for bone in names:
			now[bone] = rig.global_transform * rig.get_bone_global_pose(rig.find_bone("mixamorig_" + bone)).origin)
	for frame in 30:
		await physics_frame
	var bot = p.movement_input
	bot.held.append(&"sprint")
	for dir: Vector2 in [Vector2.RIGHT, Vector2.LEFT]:
		bot.move = dir
		for frame in 50:
			p.stamina = 100.0
			await physics_frame
		var low := Vector3(INF, INF, INF)
		var high := -low
		var bend := 0.0
		for frame in 60:
			p.stamina = 100.0
			await physics_frame
			var hand: Vector3 = p.to_local(now.LeftHand) - p.to_local(now.Hips)
			low = low.min(hand)
			high = high.max(hand)
			bend += rad_to_deg((now.LeftForeArm - now.LeftArm).angle_to(now.LeftHand - now.LeftForeArm)) / 60.0
		check(mm.take == "SR", "Correr de lado usa la toma SR " + str(dir))
		check(bend > 60.0, "El codo va doblado al correr de lado " + str(dir))
		check(high.z - low.z > 0.25, "El brazo se balancea al correr de lado " + str(dir))
	bot.move = Vector2.UP
	for frame in 60:
		p.stamina = 100.0
		await physics_frame
	check(mm.arms.weight == 0.0, "Al correr de frente mandan los brazos de la captura")
	await dispose(world)

func _crouch_tests() -> void:
	var world := fixture()
	var p = world.get_node("Player")
	var bot = p.movement_input
	var mm: Motion = p._model_animation.motion
	var rig: Skeleton3D = p.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	var pose := {}
	var bones := ["Hips", "Head", "LeftToeBase", "RightToeBase", "LeftToe_End", "RightToe_End"]
	rig.skeleton_updated.connect(func() -> void:
		for bone in bones:
			var point := rig.get_bone_global_pose(rig.find_bone("mixamorig_" + bone)).origin
			pose[bone] = p.to_local(rig.to_global(point)))
	for frame in 30:
		await physics_frame
	bot.held.append(&"crouch")
	bot.action_pressed.emit(&"crouch")
	for frame in 30:
		await physics_frame
	check(p.animation_player.current_animation == "runtime/crouch_kneel", "Agachado y quieto conserva la rodilla apoyada")
	for running in [false, true]:
		if running:
			bot.held.append(&"sprint")
		for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.RIGHT, Vector2.LEFT, Vector2(-1, -1).normalized()]:
			bot.move = dir
			var stayed_low := true
			var continuous := true
			var matched := 0
			var lowest_tip := INF
			var left := false
			var right := false
			for frame in 90:
				await physics_frame
				continuous = continuous and mm.active and mm.crouched and p.animation_player.current_animation.begins_with("crouched/")
				if frame < 24:
					continue
				if mm.take.ends_with("R" if running else "W"):
					matched += 1
				lowest_tip = minf(lowest_tip, minf(pose.LeftToe_End.y, pose.RightToe_End.y))
				stayed_low = stayed_low and pose.Hips.y > 0.62 and pose.Hips.y < 0.79 and pose.Head.y < p.crouch_height - 0.16
				left = left or (pose.LeftToeBase.y < 0.035 and pose.RightToeBase.y > 0.05)
				right = right or (pose.RightToeBase.y < 0.035 and pose.LeftToeBase.y > 0.05)
			check(continuous, "Crouched sin pausas al invertir " + str(dir))
			check(stayed_low, "La IK conserva la marcha baja " + str(dir))
			check(lowest_tip > -0.005, "Las puntas quedan sobre el suelo en %s (%.3f m)" % [dir, lowest_tip])
			check(left and right, "Alterna apoyos agachado " + str(dir))
			check(matched >= 60, "Mantiene el ritmo pedido en %s (carrera=%s, %d/66)" % [dir, running, matched])
			var target: float = p.sprint_speed() * p.crouch_run_speed_factor if running else p.crouch_speed
			check(is_equal_approx(p.get_horizontal_speed(), target), "Conserva la velocidad física agachado")
			check(mm.arms.weight == 0.0, "En Crouched se conserva el braceo de la captura")
			if dir.x == 0 or dir.y == 0:
				var expected := "S" if dir.x != 0 else ("F" if dir.y < 0 else "B")
				expected += "R" if running else "W"
				check(mm.take == expected, "Toma agachada " + expected + " para " + str(dir))
	bot.held.erase(&"sprint")
	bot.move = Vector2.ZERO
	# Desde 3,5 m/s tarda 70 cuadros en frenar a 3 m/s², más la mezcla al reposo.
	for frame in 90:
		await physics_frame
	check(not mm.active and p.animation_player.current_animation == "runtime/crouch_kneel", "Al frenar vuelve a arrodillarse")
	bot.move = Vector2.UP
	p.motion_matching_enabled = false
	for frame in 30:
		await physics_frame
	check(not mm.active and p.animation_player.current_animation == "runtime/crouch_walk", "Marcha anterior con MM desactivado")
	p.motion_matching_enabled = true
	await physics_frame
	check(mm.active and mm.crouched, "Recupera la marcha agachada")
	# Medir Shift desde una marcha estable, después del fundido desde el clip anterior.
	for frame in 18:
		await physics_frame
	bot.held.append(&"sprint")
	for frame in 12:
		await physics_frame
	check(mm.active and mm.crouched and mm.take == "FR", "Shift pasa de marcha a carrera sin levantarse")
	p.motion_matching_enabled = false
	await physics_frame
	check(not mm.active and p.animation_player.current_animation == "runtime/crouch_run", "Carrera anterior con MM desactivado")
	p.motion_matching_enabled = true
	for frame in 12:
		await physics_frame
	check(mm.active and mm.take == "FR", "Reanuda la carrera con Motion Matching")
	bot.held.erase(&"sprint")
	for frame in 36:
		await physics_frame
	check(mm.active and mm.crouched and mm.take == "FW", "Soltar Shift recupera la marcha agachada")
	bot.held.clear()
	bot.action_released.emit(&"crouch")
	for frame in 30:
		await physics_frame
	check(mm.active and not mm.crouched and mm.take == "FW", "Al levantarse en marcha vuelve a Neutral")
	bot.held.append(&"crouch")
	bot.action_pressed.emit(&"crouch")
	for frame in 30:
		await physics_frame
	check(mm.active and mm.crouched and mm.take == "FW", "Al agacharse en marcha vuelve a Crouched")
	await dispose(world)

func _run() -> void:
	var world := fixture()
	var p = world.get_node("Player")
	var mm: Motion = p._model_animation.motion
	var rig: Skeleton3D = p.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	var hip := rig.find_bone("mixamorig_Hips")
	var head := rig.find_bone("mixamorig_Head")
	# El eje de la mirada se mide respecto de la malla de referencia.
	var skin: Skin = rig.get_node("Beta_Surface").skin
	var bind := Basis.IDENTITY
	for i in skin.get_bind_count():
		if skin.get_bind_name(i) == &"mixamorig_Head":
			bind = skin.get_bind_pose(i).basis
			break
	for frame in 18:
		await physics_frame
	check(ClassDB.class_exists(&"OniMotionSearch"), "No se cargó la extensión nativa")
	check(mm.active and mm.take == "ID", "Comienza con el reposo de Neutral")
	if not mm.active:
		quit(1)
		return
	_search_tests()
	check(mm._takes.size() == 8 and mm._db.size() == Motion.WIDTH * 19731, "Ocho tomas con recortes de 100STYLE")
	var other := fixture(Vector3(120.0, 0.01, 0.0))
	var other_motion: Motion = other.get_node("Player")._model_animation.motion
	check(other_motion._source == mm._source and other_motion != mm, "Dos jugadores comparten la biblioteca y tienen cursores independientes")
	await dispose(other)
	var times: Array[int] = []
	for i in 105:
		# Consultas distintas de marcha y carrera. Excluir la copia de la consulta.
		var index := 1 + i % 6
		var row := mm._offsets[index] + 10 + (i * 37) % (mm._offsets[index + 1] - mm._offsets[index] - 40)
		var query := mm._db.slice(row * Motion.WIDTH, (row + 1) * Motion.WIDTH)
		var t := Time.get_ticks_usec()
		var nearest := _nearest(mm._db, query)
		var dt := Time.get_ticks_usec() - t
		if i >= 5 and nearest >= 0:
			times.append(dt)
	times.sort()
	if times.size() == 100:
		print("Búsqueda nativa · ", mm._count, " filas · mediana ", times[50], " µs · p95 ", times[94], " µs")
	else:
		check(false, "Búsquedas sin resultado")

	var bot = p.movement_input
	for sprint in [false, true]:
		bot.held.clear()
		if sprint:
			bot.held.append(&"sprint")
		for dir: Vector2 in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2(-1, -1).normalized()]:
			bot.move = dir
			var before := mm.searches
			var jumps := mm.transitions
			var matched := 0
			var peak := 0.0
			var gaze := 0.0
			var tilt := 0.0
			var sway := 0.0
			var clips := {}
			for frame in 96:
				await physics_frame
				if frame < 50:
					continue
				var row := mm._cursor()
				if row < 0:
					continue
				var idx := row * Motion.WIDTH
				var future := Vector2(mm._db[idx+2], mm._db[idx+3])
				if future.dot(dir) > (0.95 if sprint else 0.45) * p._direction_speed_factor(dir):
					matched += 1
				clips[mm.take] = true
				var pos: Vector3 = p.to_local(rig.global_transform * rig.get_bone_global_pose(hip).origin)
				peak = maxf(peak, Vector2(pos.x, pos.z).length())
				var pose: Transform3D = p.global_transform.affine_inverse() * rig.global_transform * rig.get_bone_global_pose(head)
				var axes := (pose.basis * bind).orthonormalized()
				gaze = maxf(gaze, Vector3.FORWARD.angle_to(axes.z))
				tilt = maxf(tilt, absf(axes.x.y))
				sway = maxf(sway, absf(pose.origin.x))
			print("MM ", dir, " sprint=", sprint, " ", clips.keys(), " · alineados ", matched, "/46 · cambios ", mm.transitions - jumps, " · cadera ", peak)
			check(matched >= 36, "La captura sigue el desplazamiento " + str(dir))
			check(mm.searches - before <= 28, "La frecuencia de búsqueda está acotada")
			check(peak < 0.18, "El avance de la captura no arrastra al personaje")
			check(gaze < deg_to_rad(10.0), "La mirada sigue al frente al moverse en %s (%.1f°)" % [dir, rad_to_deg(gaze)])
			check(tilt < sin(deg_to_rad(5.0)) and sway < 0.06, "Cabeza estable al moverse en %s (%.1f°, %.1f cm)" % [dir, rad_to_deg(asin(tilt)), sway * 100.0])
			check(is_equal_approx(p.get_horizontal_speed(), (p.speed_run if sprint else p.speed_base) * p._direction_speed_factor(dir)), "Velocidad física según la dirección")
	bot.move = Vector2.ZERO
	bot.held.clear()
	for frame in 80:
		await physics_frame
	check(mm.take == "ID" and p.get_horizontal_speed() < 0.01, "Frenado y regreso al reposo")
	p.motion_matching_enabled = false
	await physics_frame
	check(not mm.active and p.animation_player.current_animation == "runtime/idle", "Se puede volver al sistema anterior en reposo")
	p.motion_matching_enabled = true
	await physics_frame
	check(mm.active, "Se puede volver a activar sin recargar la escena")
	p.execute_bunny_hop("perfect")
	for frame in 6:
		await physics_frame
	check(not mm.active and not p.is_on_floor(), "En el aire cede el esqueleto al salto")
	for frame in 100:
		await physics_frame
	check(mm.active and p.is_on_floor(), "Se recupera tras el aterrizaje")
	await dispose(world)
	await _crouch_tests()
	await _stop_tests()
	await _drive_tests()
	await _arm_tests()
	print("Motion Matching · ", checks, " comprobaciones · ", failures, " fallos")
	quit(1 if failures else 0)
