extends "res://tools/test_melee.gd"
## godot --headless --fixed-fps 60 --script tools/test_combat_flow.gd


func _run() -> void:
	await _free_attacks()
	await _directions_by_weapon()
	await _input_window()
	await _defense()
	await _contact()
	await _rods_and_shots()
	await _practice()
	stage.free()
	await process_frame
	print("Combate. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _click() -> void:
	mouse(true)
	mouse(false)


func _free_attacks() -> void:
	fixture()
	_dummy(Vector3(0, 0, -1.10))
	await frames(10)
	var hits := _record_hits(player)
	var snapshots := []
	var starts := []
	player._melee.strike_started.connect(func(_kind, _cut):
		snapshots.append(player._melee.strike.tech.duplicate())
		starts.append(Engine.get_physics_frames())
	)
	mouse(true)
	for i in 4:
		await frames(12)
		mouse(false)
		mouse(true)
		for frame in 30:
			if starts.size() == i + 2:
				break
			await physics_frame
	await frames(22)
	mouse(false)
	check(hits.size() == 5, "Cinco directos seguidos alcanzan al objetivo (%s)" % [hits])
	check(snapshots.size() == 5 and snapshots.count(snapshots[0]) == 5,
		"Repetir el directo conserva trayectoria, daño, preparación, costo y empuje")
	if starts.size() == 5:
		check(starts[4] - starts[3] <= starts[1] - starts[0] + 1 and starts[3] - starts[2] <= starts[1] - starts[0] + 1,
			"El tercer golpe no obliga a una pausa extra (%s)" % [starts])

	for second in [&"attack", &"kick"]:
		fixture()
		await frames(10)
		var moves := _record_strikes()
		mouse(true)
		await frames(12)
		mouse(false)
		player.movement_input.emit_action(second, true)
		await frames(22)
		player.movement_input.emit_action(second, false)
		tap(KEY_V)
		await frames(36)
		check(moves.size() == 3 and moves.back() == [Catalog.Kind.KICK, Catalog.Cut.STRAIGHT],
			"Una V neutra siempre es frontal (%s)" % [moves])
		check(player._melee.strike.tech.knockback == Catalog.technique(Catalog.Kind.KICK, Catalog.Cut.STRAIGHT).knockback,
			"La patada mantiene su empuje al mezclar botones")


func _directions_by_weapon() -> void:
	var directions := {
		Vector2.LEFT: Catalog.Cut.LEFT, Vector2.RIGHT: Catalog.Cut.RIGHT,
		Vector2.UP: Catalog.Cut.DOWN, Vector2.DOWN: Catalog.Cut.UP,
		Vector2(-1, -1): Catalog.Cut.DOWN_LEFT, Vector2(1, -1): Catalog.Cut.DOWN_RIGHT,
		Vector2(-1, 1): Catalog.Cut.UP_LEFT, Vector2(1, 1): Catalog.Cut.UP_RIGHT,
	}
	for kind in [Catalog.Kind.PUNCH, Catalog.Kind.KICK, Catalog.Kind.BATON, Catalog.Kind.STAFF]:
		fixture()
		var fighter := _dummy(Vector3(0, 0, -5))
		var input: Bot = fighter.movement_input
		await frames(8)
		if kind in [Catalog.Kind.BATON, Catalog.Kind.STAFF]:
			input.emit_action(&"baton" if kind == Catalog.Kind.BATON else &"staff", true)
			fighter._weapons.finish_switch()
		var action := &"kick" if kind == Catalog.Kind.KICK else &"attack"
		var log := []
		fighter._melee.strike_started.connect(func(k, cut): log.append([k, cut]))
		# Medir la animación en el eje local del atacante, que mira hacia el jugador.
		var rig := fighter.get_node("visuals/mixamo_base/Armature/Skeleton3D") as Skeleton3D
		var lateral: Array[float] = []
		var measure := func() -> void:
			var strike: Strike = fighter._melee.strike
			if strike.phase != Strike.Phase.ACTIVE:
				return
			if strike.kind in [Catalog.Kind.BATON, Catalog.Kind.STAFF]:
				var rod: Node3D = fighter._weapons.pose.model
				lateral.append((rod.transform * (Vector3.FORWARD * float(strike.tech.reach))).x)
			else:
				var side := "Left" if strike.side < 0 else "Right"
				var tip := "Hand" if strike.kind == Catalog.Kind.PUNCH else "Foot"
				var bone := rig.find_bone("mixamorig_" + side + tip)
				var point := rig.to_global(rig.get_bone_global_pose(bone).origin)
				lateral.append(fighter.to_local(point).x)
		rig.skeleton_updated.connect(measure)
		var index := 0
		for direction in directions:
			lateral.clear()
			input.move = direction.normalized()
			input.emit_action(action, true)
			input.move = Vector2.ZERO
			index += 1
			check(log.size() == index and log.back() == [kind, directions[direction]],
				"Dirección %s, arma %d (%s)" % [direction, kind, log])
			await frames(59)
			input.emit_action(action, false)
			if direction.x != 0:
				check(lateral.size() >= 2 and lateral.front() * direction.x < 0.0 and lateral.back() * direction.x > 0.0,
					"La animación cruza hacia %s, arma %d (%s)" % [direction, kind, lateral])
		rig.skeleton_updated.disconnect(measure)
	check(Catalog.classify(Vector2(0.48, -0.86), true) == Catalog.Cut.DOWN_RIGHT,
		"La carrera conserva la diagonal cuando hay entrada lateral")


func _input_window() -> void:
	fixture()
	await frames(10)
	var log := _record_strikes()
	mouse(true)
	await frames(8)
	mouse(false)
	key(KEY_A, true)
	mouse(true)
	key(KEY_A, false)
	await frames(24)
	mouse(false)
	check(log.size() == 2 and log[1][1] == Catalog.Cut.LEFT, "Guarda la dirección al pulsar, aunque se suelte")
	fixture()
	await frames(10)
	log = _record_strikes()
	mouse(true)
	await frames(9)
	mouse(false)
	player.stamina = 0.0
	mouse(true)
	await frames(40)
	mouse(false)
	check(log.size() == 1, "Un enlace sin estamina no sale")
	fixture()
	player.position.y = 2.0
	await frames(5)
	log = _record_strikes()
	key(KEY_D, true)
	tap(KEY_V)
	key(KEY_D, false)
	check(log.size() == 1 and log[0][1] == Catalog.Cut.RIGHT, "La patada aérea conserva la dirección")
	await frames(17)
	tap(KEY_V)
	check(log.size() == 1 and player._melee.strike.tech.aerial, "Máximo una patada aérea sin cambiar la gravedad")
	await frames(40)
	check(player.is_on_floor(), "La patada permite aterrizar")


func _defense() -> void:
	for low in [false, true]:
		fixture()
		var target := _dummy(Vector3(0, 0, -1.13))
		await frames(10)
		var results := _record_hits(player)
		target.movement_input.emit_action(&"block-aim", true)
		if low:
			target.movement_input.emit_action(&"crouch", true)
		key(KEY_C, true)
		await frames(26)
		tap(KEY_V)
		await frames(28)
		key(KEY_C, false)
		check(results == [Guard.Result.BLOCKED if low else Guard.Result.HIT], "Barrido contra guardia baja=%s (%s)" % [low, results])
	fixture()
	var other := _dummy(Vector3(0, 0, -1.10))
	await frames(10)
	var moves := _record_strikes()
	other.movement_input.emit_action(&"block-aim", true)
	await frames(20)
	mouse(true)
	await frames(7)
	mouse(false)
	mouse(true)
	await frames(24)
	mouse(false)
	check(moves.size() == 1 and player._melee.strike.blocked, "El bloqueo impide cortar la recuperación")
	fixture()
	other = _dummy(Vector3(0, 0, -1.15))
	await frames(10)
	other.posture.current = 8.0
	mouse(true)
	await frames(16)
	mouse(false)
	check(other.is_knocked_down and other._ragdoll.is_active, "Romper postura con un golpe activa el ragdoll")
	await frames(360)
	check(not other.is_knocked_down and not other.is_getting_up and other.vitality.is_conscious(), "Recuperación tras el derribo")


func _contact() -> void:
	fixture()
	var other := _dummy(Vector3(0, 0, -1.24))
	box(Vector3(0, 1.1, -0.65), Vector3(1.0, 2.2, 0.08))
	await frames(10)
	mouse(true)
	await frames(28)
	mouse(false)
	check(is_zero_approx(other.vitality.trauma), "No atraviesa paredes")
	fixture()
	other = _dummy(Vector3(0.83, 0, -0.65))
	await frames(10)
	mouse(true)
	await frames(36)
	mouse(false)
	check(is_zero_approx(other.vitality.trauma), "El puño recto falla contra un objetivo lateral")
	key(KEY_D, true)
	mouse(true)
	key(KEY_D, false)
	await frames(26)
	mouse(false)
	check(other.vitality.trauma > 0.0, "El gancho sí barre el objetivo lateral")
	for button in [KEY_A, KEY_D]:
		fixture()
		other = _dummy(Vector3(0, 0, -1.10))
		await frames(10)
		key(button, true)
		mouse(true)
		key(button, false)
		await frames(26)
		mouse(false)
		var sign_x := -1 if button == KEY_A else 1
		check(other.position.x * sign_x > 0.001, "El empuje acompaña el sentido del gancho")


func _rods_and_shots() -> void:
	for weapon in [KEY_3, KEY_4]:
		fixture()
		await frames(10)
		tap(weapon)
		var log := _record_strikes()
		mouse(true)
		await frames(24 if weapon == KEY_3 else 37)
		mouse(false)
		mouse(true)
		for frame in 80:
			if not player._melee.is_busy:
				break
			await physics_frame
		mouse(false)
		check(log.size() == 2 and log[0][1] == Catalog.Cut.LEFT and log[1][1] == Catalog.Cut.LEFT, "La vara neutra conserva el sentido del hombro")
		tap(KEY_Q)
		_click()
		check(log.back()[1] == Catalog.Cut.RIGHT, "Cambiar de hombro invierte la vara neutra")
		await frames(60)
		key(KEY_W, true)
		key(KEY_D, true)
		_click()
		key(KEY_W, false)
		key(KEY_D, false)
		check(log.back()[1] == Catalog.Cut.DOWN_RIGHT, "Corte diagonal de vara")
	fixture()
	var other := _dummy(Vector3(0.55, 0, -4))
	await frames(10)
	tap(KEY_1)
	await frames(8)
	_click()
	await frames(4)
	check(other._melee.reaction.length() > 0.1 and other.posture.ratio() < 1.0, "Disparo provoca reacción y pierde postura")
	await frames(7)
	_click()
	await frames(10)
	check(player._weapons.ammo.pistol == 8 and other.vitality.wounds == 36.0, "Clic anticipado dispara solo al terminar la cadencia")


func _practice() -> void:
	stage.free()
	stage = preload("res://scenes/movement_test.tscn").instantiate()
	root.add_child(stage)
	player = stage.get_node("Player")
	var practice = stage.get_node("CombatPractice")
	await frames(10)
	tap(KEY_T)
	await frames(12)
	check(practice.partner != null and practice.mode == 1, "T crea al rival desde la salida")
	if practice.partner == null:
		return
	check(root.get_camera_3d() == player.player_camera, "El rival no se queda con la cámara")
	_click()
	await frames(14)
	check("Amague" in practice._feedback.text and practice.partner.vitality.trauma == 0.0, "La práctica distingue el amague del impacto")
	mouse(true)
	await frames(34)
	mouse(false)
	check("Recto" in practice._feedback.text and "Impacto" in practice._feedback.text, "La práctica informa la trayectoria y el resultado")
	check(practice.partner.vitality.trauma > 0, "Se puede golpear sin moverse")
	tap(KEY_T)
	await frames(26)
	check(practice.partner._melee.guard.active, "La segunda T activa su guardia")
	tap(KEY_T)
	await frames(110)
	check(player.vitality.trauma > 0.0, "El rival contraataca en duelo")
	tap(KEY_T)
	await frames(3)
	check(practice.partner == null and get_nodes_in_group(&"characters").size() == 1, "La cuarta T retira al rival")
