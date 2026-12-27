extends "res://tools/test_melee.gd"
## godot --headless --fixed-fps 60 --script tools/test_kick_pose.gd
## Tomar la pose final en skeleton_updated, antes de que el rig restaure el clip.

func _run() -> void:
	fixture()
	await frames(12)
	for move in [Vector2.ZERO, Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT,
			Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		await _measure_kick(move)
	tap(KEY_Q)
	await frames(24)
	await _measure_kick(Vector2.ZERO)
	key(KEY_C, true)
	await frames(32)
	for move in [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT]:
		await _measure_kick(move)
	key(KEY_C, false)
	await frames(32)
	key(KEY_SHIFT, true)
	key(KEY_W, true)
	await frames(30)
	await _measure_kick(Vector2.UP, true)
	key(KEY_SHIFT, false)
	key(KEY_W, false)
	await frames(30)
	player.jump_charge = 0.60
	player.release_jump_charge()
	await frames(6)
	check(not player.is_on_floor(), "El personaje despegó antes de la patada")
	await _measure_kick(Vector2.RIGHT)
	# El mapa principal usa escala doble. Las distancias se miden en el
	# marco del personaje incluso al girar y seguir caminando en diagonal.
	fixture()
	player.scale = Vector3.ONE * 2.0
	player.rotation.y = 1.2
	await frames(16)
	key(KEY_D, true)
	key(KEY_S, true)
	await frames(35)
	await _measure_kick(Vector2(1, 1))
	key(KEY_D, false)
	key(KEY_S, false)
	await frames(18)
	tap(KEY_V)
	await frames(15)
	check(player._melee.strike.phase == Strike.Phase.ACTIVE, "Interrupción durante la extensión")
	player._melee.cancel_strike()
	await frames(10)
	for leg in player._melee_pose.kicks:
		check(leg.weight == 0.0 and leg.plant == 0.0, "Interrumpir libera ambas piernas")
	stage.free()
	await process_frame
	print("Poses de patada. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _measure_kick(move: Vector2, running := false) -> void:
	player.stamina = player.max_stamina
	var air: bool = not player.is_on_floor()
	# Patadas sueltas: sin la vuelta de la encadenada (ver test_spin.gd).
	player._melee._break_chain()
	player._melee.press(&"kick", move, running)
	var strike: Strike = player._melee.strike
	var label := Catalog.cut_name(strike.cut)
	if air:
		label += " aérea"
	elif player.is_crouching:
		label += " agachado"
	check(strike.is_busy() and strike.tech.aerial == air, label + " comienza")
	var rig := player.get_node("visuals/mixamo_base/Armature/Skeleton3D") as Skeleton3D
	var side := "Right" if strike.side > 0 else "Left"
	var support := "Left" if strike.side > 0 else "Right"
	var ids: Array[int] = []
	for name in [side + "UpLeg", side + "Leg", side + "Foot", side + "ToeBase", support + "Leg", support + "ToeBase"]:
		ids.append(rig.find_bone("mixamorig_" + name))
	var data := {"knee_step": 0.0, "contact": 0.0, "support": 0.0, "span": 0.0, "gap": INF,
		"chamber": 0.0, "cross": 0.0, "ankle_step": 0.0, "phase": Strike.Phase.IDLE}
	var measure := func() -> void:
		if not strike.is_busy():
			return
		var at: Array[Vector3] = []
		for id in ids:
			var local: Vector3 = player.to_local(rig.to_global(rig.get_bone_global_pose(id).origin))
			at.append(Vector3(local.x, local.y, -local.z))
		if data.has("knee"):
			data.knee_step = maxf(data.knee_step, at[1].distance_to(data.knee))
		if strike.phase == Strike.Phase.WINDUP:
			data.chamber = at[1].y
		if strike.phase == Strike.Phase.ACTIVE:
			if data.phase == Strike.Phase.WINDUP:
				data.ankle_step = at[2].distance_to(data.ankle)
			data.gap = minf(data.gap, at[1].distance_to(at[4]))
			data.span = maxf(data.span, at[0].distance_to(at[2]))
			data.support = maxf(data.support, absf(at[5].y))
			data.cross = maxf(data.cross, -strike.side * at[2].x)
			var sweep := strike.active_sweep()
			if sweep >= 0.2:
				var hit := Catalog.limb_path(strike.tech, strike.side, sweep)
				var foot := Geometry3D.get_closest_point_to_segment(hit, at[2], at[3])
				data.contact = maxf(data.contact, hit.distance_to(foot))
		data.knee = at[1]
		data.ankle = at[2]
		data.phase = strike.phase
	rig.skeleton_updated.connect(measure)
	await frames(60)
	rig.skeleton_updated.disconnect(measure)
	check(data.span > 0.79, label + " extiende la pierna")
	check(data.contact < strike.tech.radius, "%s mantiene el pie dentro del contacto (%.3f m)" % [label, data.contact])
	check(data.knee_step < 0.30, "%s sin invertir la rodilla (%.3f m)" % [label, data.knee_step])
	if air:
		check(data.support > 0.10, "La patada aérea deja libre la otra pierna")
	else:
		check(data.support < 0.035, "%s mantiene el apoyo en el piso (%.3f m)" % [label, data.support])
	if Catalog.travel_sign(strike.cut) != 0 or strike.tech.crouched:
		check(data.cross > 0.45 and data.gap > 0.13, label + " cruza sin juntar las rodillas")
		check(data.ankle_step < 0.20, "%s enlaza la preparación y el arco (%.3f m)" % [label, data.ankle_step])
	elif strike.cut == Catalog.Cut.STRAIGHT:
		check(data.chamber > 1.0, "La frontal sube la rodilla antes de extender")
	check(not strike.is_busy() and player._melee_pose.kicks[0].weight == 0.0
		and player._melee_pose.kicks[1].weight == 0.0, label + " vuelve a la locomoción")
