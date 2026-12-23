extends "res://tools/test_object_carry.gd"
## godot --headless --fixed-fps 60 --script tools/test_melee.gd

const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")
const Strike = preload("res://scripts/player/melee/melee_strike.gd")
const Guard = preload("res://scripts/player/melee/melee_guard.gd")


func _run() -> void:
	_catalog()
	_strike_and_guard()
	await _shoulder()
	await _feint_and_punch()
	await _feint_controls()
	await _directions()
	await _thrust()
	await _guard()
	await _kick()
	await _gating()
	await _pose()
	stage.free()
	await process_frame
	print("Melee. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


# --- ayudas ------------------------------------------------------------------

func _button(index: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## Otro personaje controlado por código, mirando al atacante o de espaldas.
func _dummy(pos: Vector3, faces_attacker := true) -> Node:
	var other := PlayerScene.instantiate()
	other.scale = Vector3.ONE
	other.position = pos
	var bot := Bot.new()
	other.add_child(bot)
	other.movement_input = bot
	stage.add_child(other)
	other.rotation.y = PI if faces_attacker else 0.0
	return other


func _record_strikes() -> Array:
	var log := []
	player._melee.strike_started.connect(func(kind: int, cut: int) -> void: log.append([kind, cut]))
	return log


func _record_hits(attacker) -> Array:
	var results := []
	attacker._melee.hit_landed.connect(func(_target: Node3D, result: int) -> void: results.append(result))
	return results


# --- lógica pura -------------------------------------------------------------

func _catalog() -> void:
	var cut := Catalog.Cut
	check(Catalog.classify(Vector2.ZERO, false) == cut.STRAIGHT, "Sin dirección el golpe es recto")
	check(Catalog.classify(Vector2(1, 0), false) == cut.RIGHT, "Moverse a la derecha golpea hacia la derecha")
	check(Catalog.classify(Vector2(-1, 0), false) == cut.LEFT, "Moverse a la izquierda golpea hacia la izquierda")
	check(Catalog.classify(Vector2(0, -1), false) == cut.DOWN, "Avanzar golpea hacia abajo")
	check(Catalog.classify(Vector2(0, 1), false) == cut.UP, "Retroceder golpea hacia arriba")
	check(Catalog.classify(Vector2(0, -1), true) == cut.THRUST, "Correr hacia adelante es una estocada")
	check(Catalog.classify(Vector2(1, -1), false) == cut.DOWN_RIGHT, "Diagonal adelante-derecha")
	check(Catalog.classify(Vector2(-1, 1), false) == cut.UP_LEFT, "Diagonal atrás-izquierda")
	check(Catalog.classify(Vector2(0.2, 0.1), false) == cut.STRAIGHT, "La zona muerta no cuenta")
	var punch := Catalog.technique(Catalog.Kind.PUNCH, cut.STRAIGHT)
	var kick := Catalog.technique(Catalog.Kind.KICK, cut.STRAIGHT)
	var thrust := Catalog.technique(Catalog.Kind.PUNCH, cut.THRUST)
	check(float(kick["posture"]) > float(punch["posture"]) and float(kick["reach"]) > float(punch["reach"]), "La patada alcanza más y rompe más postura")
	check(float(thrust["lunge_speed"]) > 0.0 and float(thrust["trauma"]) > float(punch["trauma"]), "La estocada avanza y pega más")
	check(Catalog.limb_side(Catalog.Kind.PUNCH, cut.LEFT, 1, 0) == 1, "El golpe lateral cruza el cuerpo")
	check(Catalog.limb_side(Catalog.Kind.PUNCH, cut.STRAIGHT, 1, 0) == 1 and Catalog.limb_side(Catalog.Kind.PUNCH, cut.STRAIGHT, 1, 1) == -1, "Los golpes rectos alternan de mano")
	check(Catalog.technique(Catalog.Kind.PUNCH, cut.STRAIGHT)["stamina"] == punch["stamina"], "La técnica es una copia")


func _strike_and_guard() -> void:
	var strike := Strike.new()
	var tech := Catalog.technique(Catalog.Kind.PUNCH, Catalog.Cut.STRAIGHT)
	strike.begin(Catalog.Kind.PUNCH, Catalog.Cut.STRAIGHT, 1, tech)
	check(strike.phase == Strike.Phase.WINDUP, "El golpe empieza preparando")
	check(strike.try_feint() and strike.feint and strike.phase == Strike.Phase.RECOVER, "Cancelar al preparar es un amague")
	var events := []
	for i in 30:
		events.append(strike.tick(1.0 / 60.0))
	check(Strike.Event.FINISHED in events and not strike.is_busy() and not strike.feint, "El amague termina solo")
	strike.begin(Catalog.Kind.PUNCH, Catalog.Cut.STRAIGHT, 1, tech)
	events.clear()
	for i in 90:
		events.append(strike.tick(1.0 / 60.0))
	check(events.count(Strike.Event.STARTED_ACTIVE) == 1 and events.count(Strike.Event.FINISHED) == 1 and not strike.is_busy(), "Preparar, golpear y recuperar")
	strike.begin(Catalog.Kind.KICK, Catalog.Cut.STRAIGHT, 1, Catalog.technique(Catalog.Kind.KICK, Catalog.Cut.STRAIGHT))
	check(not strike.try_feint(), "La patada no se amaga")
	strike.interrupt()
	check(not strike.is_busy(), "Interrumpir deja el golpe libre")

	var guard := Guard.new()
	var facing := Vector3.FORWARD
	guard.press(true)
	guard.tick(0.0, true)
	check(guard.resolve(facing, Vector3.FORWARD) == Guard.Result.PARRIED, "Un golpe en la ventana se desvía")
	guard.tick(Guard.PARRY_WINDOW + 0.05, true)
	check(guard.resolve(facing, Vector3.FORWARD) == Guard.Result.BLOCKED, "Fuera de la ventana se bloquea")
	check(guard.resolve(facing, Vector3.BACK) == Guard.Result.HIT, "La guardia no cubre la espalda")
	guard.release()
	guard.press(true)
	check(guard.parry_left == 0.0, "No se encadenan ventanas de desvío")
	guard.tick(Guard.PARRY_LOCKOUT + 0.1, true)
	guard.release()
	guard.press(true)
	check(guard.parry_left > 0.0, "Pasada la espera vuelve el desvío")
	guard.tick(0.0, false)
	check(guard.resolve(facing, Vector3.FORWARD) == Guard.Result.HIT, "Sin poder actuar no protege")


# --- en el juego -------------------------------------------------------------

func _shoulder() -> void:
	fixture()
	await frames(8)
	check(player._melee.lead_side == 1 and player._camera_controller._shoulder > 0.0, "Parte con el hombro derecho y la cámara a ese lado")
	tap(KEY_Q)
	check(player._melee.lead_side == -1 and player._camera_controller._shoulder < 0.0, "Q pasa al hombro izquierdo y la cámara con él")
	await frames(40)
	check(player.camera_arm.position.x < -0.3, "La cámara se desliza al otro lado")
	check(player._melee.lead_blend < -0.9, "El giro del torso sigue al hombro")
	tap(KEY_Q)
	await frames(40)
	check(player._melee.lead_side == 1 and player.camera_arm.position.x > 0.3, "Otra pulsación vuelve al hombro derecho")


func _feint_and_punch() -> void:
	fixture()
	var target := _dummy(Vector3(0, 0, -1.05))
	await frames(10)
	var log := _record_strikes()
	var results := _record_hits(player)
	mouse(true)
	mouse(false)
	check(player._melee.strike.is_busy() and player._melee.strike.feint, "Un toque del ataque amaga incluso entre dos pasos de física")
	check(log.size() == 1 and log[0][1] == Catalog.Cut.STRAIGHT, "Sin dirección el amague es recto")
	await frames(40)
	check(target.vitality.trauma == 0.0 and results.is_empty(), "El amague no golpea")
	check(player.stamina > player.max_stamina - 2.0 and player.stamina < player.max_stamina, "El amague devuelve casi toda la estamina")

	mouse(true)
	await frames(3)
	check(player._melee.strike.phase == Strike.Phase.WINDUP and not player._melee.strike.feint, "Mantener el ataque prepara el golpe")
	await frames(30)
	mouse(false)
	await frames(20)
	check(target.vitality.trauma > 0.0 and results == [Guard.Result.HIT], "Mantener el ataque golpea")
	check(target.posture.current < target.posture.max_posture, "El golpe resta postura")
	check(player.stamina < player.max_stamina - 3.0, "El golpe cuesta estamina")
	check(not player._melee.strike.is_busy(), "El golpe termina")
	var trauma: float = target.vitality.trauma
	await frames(30)
	check(results.size() == 1, "Un golpe alcanza una sola vez")
	check(is_equal_approx(trauma, 7.0) or trauma > 6.0, "El puñetazo recto causa el trauma base")


func _feint_controls() -> void:
	for with_guard in [false, true]:
		fixture()
		var target := _dummy(Vector3(0, 0, -1.05))
		await frames(10)
		var feints := []
		player._melee.feinted.connect(func(): feints.append(player._melee.strike.cut))
		var before: float = player.stamina
		key(KEY_A, true)
		mouse(true)
		key(KEY_A, false)
		await frames(3)
		var cost: float = before - player.stamina
		var strike: Strike = player._melee.strike
		var hand: Vector3 = player._melee_pose._arm_strike_goal(strike, strike.side)
		if with_guard:
			_button(MOUSE_BUTTON_RIGHT, true)
			check(player._melee.strike.feint, "La guardia amaga con el ataque aún pulsado")
			_button(MOUSE_BUTTON_RIGHT, false)
		mouse(false)
		check(hand.is_equal_approx(player._melee_pose._arm_strike_goal(strike, strike.side)),
			"La mano conserva su posición al iniciar el amague")
		check(feints == [Catalog.Cut.LEFT] and player._melee.strike.feint_from > 0.0,
			"El amague conserva la dirección y parte de la preparación actual")
		check(cost > 0.0 and is_equal_approx(player.stamina, before - cost * 0.30),
			"Soltar y usar guardia devuelven el 70 % una sola vez")
		await frames(30)
		check(target.vitality.trauma == 0.0 and target.posture.current == target.posture.max_posture,
			"El amague lateral no quita vida ni postura")

	fixture()
	await frames(10)
	var log := _record_strikes()
	mouse(true)
	await frames(9)
	mouse(false)
	check(player._melee.strike.phase == Strike.Phase.ACTIVE, "Soltar durante el golpe activo no lo cancela")
	await frames(7)
	var stamina: float = player.stamina
	mouse(true)
	mouse(false)
	await frames(25)
	check(log.size() == 1 and is_equal_approx(player.stamina, stamina), "Un toque anticipado no deja un golpe ni cobra estamina")


func _directions() -> void:
	var cases := [
		["sin dirección", [], Catalog.Cut.STRAIGHT],
		["D", [KEY_D], Catalog.Cut.RIGHT],
		["A", [KEY_A], Catalog.Cut.LEFT],
		["W", [KEY_W], Catalog.Cut.DOWN],
		["S", [KEY_S], Catalog.Cut.UP],
		["W+D", [KEY_W, KEY_D], Catalog.Cut.DOWN_RIGHT],
		["S+A", [KEY_S, KEY_A], Catalog.Cut.UP_LEFT],
	]
	for entry in cases:
		fixture()
		await frames(6)
		var log := _record_strikes()
		for code in entry[1]:
			key(code, true)
		await frames(3)
		mouse(true)
		mouse(false)
		for code in entry[1]:
			key(code, false)
		check(log.size() == 1 and log[0][1] == entry[2], "Dirección con %s: %s" % [entry[0], Catalog.cut_name(log[0][1]) if log.size() else "ninguna"])
		await frames(2)


func _thrust() -> void:
	fixture()
	await frames(6)
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	await frames(45)
	check(player.get_horizontal_speed() > player.speed_base * 1.3, "Corre antes de la estocada")
	var target := _dummy(player.global_position + Vector3(0, 0, -1.3))
	await frames(2)
	var log := _record_strikes()
	var results := _record_hits(player)
	mouse(true)
	await frames(2)
	check(log.size() == 1 and log[0][1] == Catalog.Cut.THRUST, "Atacar corriendo hacia adelante es una estocada")
	var lunged := false
	for i in 30:
		await physics_frame
		lunged = lunged or player._melee.is_lunging
	mouse(false)
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	check(lunged, "La estocada empuja al personaje hacia adelante")
	check(not results.is_empty() and target.vitality.trauma > 9.0, "La estocada pega más que el puñetazo recto")


func _guard() -> void:
	# Desvío: el defensor pulsa la guardia justo antes de recibir el golpe.
	fixture()
	var target := _dummy(Vector3(0, 0, -1.05))
	await frames(10)
	var results := _record_hits(player)
	mouse(true)
	await frames(3)
	var before_parry: float = target.stamina
	target.movement_input.action_pressed.emit(&"block-aim")
	check(target.stamina == before_parry, "Abrir la ventana de desvío es gratis")
	await frames(24)
	mouse(false)
	await frames(6)
	check(results == [Guard.Result.PARRIED], "Pulsar la guardia a tiempo desvía el golpe")
	check(target.stamina == before_parry, "El desvío conserva la estamina")
	check(target.vitality.trauma == 0.0, "El desvío no causa daño")
	check(player._melee.stagger_left > 0.0 or player.posture.current < player.posture.max_posture, "El atacante desviado pierde postura y queda aturdido")
	check(target._melee.riposte_left > 0.0, "El desvío abre una réplica")

	# Bloqueo: la guardia se sostuvo y la ventana de desvío ya pasó.
	fixture()
	target = _dummy(Vector3(0, 0, -1.05))
	await frames(10)
	results = _record_hits(player)
	target.movement_input.action_pressed.emit(&"block-aim")
	await frames(40)
	var stamina_before: float = target.stamina
	mouse(true)
	await frames(30)
	mouse(false)
	await frames(6)
	check(results == [Guard.Result.BLOCKED], "La guardia sostenida bloquea")
	check(target.vitality.trauma > 0.0 and target.vitality.trauma < 3.0, "Bloquear deja pasar poco trauma")
	check(target.posture.current < target.posture.max_posture and target.stamina < stamina_before, "Bloquear cuesta postura y estamina")

	# Espalda: la guardia solo cubre el frente.
	fixture()
	target = _dummy(Vector3(0, 0, -1.05), false)
	await frames(10)
	results = _record_hits(player)
	target.movement_input.action_pressed.emit(&"block-aim")
	await frames(40)
	mouse(true)
	await frames(30)
	mouse(false)
	await frames(6)
	check(results == [Guard.Result.HIT] and target.vitality.trauma > 6.0, "La guardia no protege de espaldas")

	# Sin estamina la guardia cede.
	fixture()
	target = _dummy(Vector3(0, 0, -1.05))
	await frames(10)
	results = _record_hits(player)
	target.movement_input.action_pressed.emit(&"block-aim")
	await frames(40)
	target.stamina = 0.0
	mouse(true)
	await frames(30)
	mouse(false)
	await frames(6)
	check(results == [Guard.Result.HIT] and not target._melee.guard.held, "Sin estamina la guardia se rompe")

	# La guardia propia no deja golpear, y al soltarla se vuelve a poder.
	fixture()
	await frames(8)
	player.stamina = 0.0
	_button(MOUSE_BUTTON_RIGHT, true)
	check(player._melee.guard.parry_left > 0.0, "Se puede desviar incluso con estamina agotada")
	await frames(4)
	check(player._melee.guard.active, "El clic derecho levanta la guardia")
	_button(MOUSE_BUTTON_RIGHT, false)
	await frames(2)
	check(not player._melee.guard.held and not player._melee.guard.active, "Soltar baja la guardia")


func _kick() -> void:
	fixture()
	var target := _dummy(Vector3(0, 0, -1.05))
	await frames(10)
	var log := _record_strikes()
	var results := _record_hits(player)
	tap(KEY_V)
	check(log.size() == 1 and log[0][0] == Catalog.Kind.KICK and not player._melee.strike.feint, "V lanza una patada que no se amaga")
	await frames(40)
	check(results == [Guard.Result.HIT] and target.vitality.trauma > 0.0, "La patada golpea")
	check(target.posture.current <= target.posture.max_posture - 20.0, "La patada rompe más postura que un puñetazo")

	# Con A, la pierna derecha cruza hacia la izquierda.
	fixture()
	await frames(6)
	log = _record_strikes()
	key(KEY_A, true)
	await frames(3)
	tap(KEY_V)
	key(KEY_A, false)
	check(log.size() == 1 and log[0][1] == Catalog.Cut.LEFT, "La patada también es direccional")
	check(player._melee.strike.side == 1, "El roundhouse cruza con la pierna contraria")

	# Una patada baja alcanza un balón en el suelo.
	fixture()
	var item := ball(Vector3(0, 0.17, -1.0))
	await frames(10)
	key(KEY_W, true)
	await frames(2)
	tap(KEY_V)
	key(KEY_W, false)
	await frames(30)
	check(item.linear_velocity.length() > 1.0, "La patada baja mueve el balón")


func _gating() -> void:
	# Con un objeto en las manos, attack sigue siendo el pase.
	fixture()
	var item := ball()
	await frames(8)
	tap(KEY_F)
	await frames(22)
	check(player.held_object == item, "Prepara la prueba: el balón está en las manos")
	mouse(true)
	await frames(2)
	check(not player._melee.strike.is_busy(), "Con un objeto en las manos no se golpea")
	mouse(false)
	tap(KEY_V)
	await frames(2)
	check(not player._melee.strike.is_busy(), "Tampoco se patea")

	# En el aire no se golpea.
	fixture()
	await frames(8)
	player.position.y = 3.0
	await frames(4)
	mouse(true)
	mouse(false)
	check(not player._melee.strike.is_busy(), "En el aire no se golpea")

	# Sin equilibrio no se golpea y se pierde el golpe en curso.
	fixture()
	await frames(8)
	mouse(true)
	await frames(3)
	check(player._melee.strike.is_busy(), "Prepara la prueba: hay un golpe en curso")
	player.posture.lose(1000.0, 1.0)
	await frames(2)
	check(not player._melee.strike.is_busy(), "Perder la postura corta el golpe")
	mouse(false)
	mouse(true)
	mouse(false)
	check(not player._melee.strike.is_busy(), "Sin equilibrio no se golpea")

	# La entrada de balón sigue funcionando sin objetos: attack no toca el transporte.
	fixture()
	await frames(8)
	check(player.held_object == null and not player._carry._pose.active, "Sin objeto no hay pose de transporte")


func _pose() -> void:
	fixture()
	await frames(10)
	var rig := player.get_node("visuals/mixamo_base/Armature/Skeleton3D") as Skeleton3D
	var bones := {}
	for name in ["RightArm", "RightForeArm", "RightHand", "LeftArm", "LeftUpLeg", "LeftLeg", "LeftFoot"]:
		bones[name] = rig.find_bone("mixamorig_" + name)
	check(not -1 in bones.values(), "El rig tiene los huesos del melee")
	var stats := {"hand": -9.0, "foot": -9.0, "span": 0.0, "arm_min": 1e9, "arm_max": 0.0, "leg_min": 1e9, "leg_max": 0.0}
	var measure := func() -> void:
		var forward: Vector3 = -player.global_basis.z
		var at := func(name: String) -> Vector3:
			return rig.to_global(rig.get_bone_global_pose(bones[name]).origin)
		stats["hand"] = maxf(stats["hand"], (at.call("RightHand") - player.global_position).dot(forward))
		stats["foot"] = maxf(stats["foot"], (at.call("LeftFoot") - player.global_position).dot(forward))
		var upper: float = at.call("RightArm").distance_to(at.call("RightForeArm"))
		var lower_leg: float = at.call("LeftUpLeg").distance_to(at.call("LeftLeg"))
		stats["arm_min"] = minf(stats["arm_min"], upper)
		stats["arm_max"] = maxf(stats["arm_max"], upper)
		stats["leg_min"] = minf(stats["leg_min"], lower_leg)
		stats["leg_max"] = maxf(stats["leg_max"], lower_leg)
		stats["span"] = (at.call("RightArm") - at.call("LeftArm")).dot(forward)
	rig.skeleton_updated.connect(measure)

	await frames(10)
	var idle_hand: float = stats["hand"]
	var idle_foot: float = stats["foot"]
	stats["hand"] = -9.0
	stats["foot"] = -9.0

	# Puñetazo recto con la mano derecha: el puño sale al frente.
	mouse(true)
	await frames(30)
	mouse(false)
	await frames(20)
	check(stats["hand"] > idle_hand + 0.25 and stats["hand"] > 0.55, "El puño derecho llega al frente (%.2f m, reposo %.2f)" % [stats["hand"], idle_hand])

	# Patada recta con la pierna trasera (izquierda): el pie sale al frente.
	tap(KEY_V)
	await frames(40)
	check(stats["foot"] > idle_foot + 0.25, "El pie sale al frente al patear (%.2f m, reposo %.2f)" % [stats["foot"], idle_foot])
	check(stats["arm_max"] - stats["arm_min"] < stats["arm_max"] * 0.02, "El brazo conserva su largo")
	check(stats["leg_max"] - stats["leg_min"] < stats["leg_max"] * 0.02, "La pierna conserva su largo")

	# Medir en guardia. Durante el directo trasero se adelanta el otro hombro.
	mouse(true)
	mouse(false)
	await frames(36)
	check(not player._melee.strike.is_busy(), "Se recuperó la guardia antes de medir el hombro")
	var right_lead: float = stats["span"]
	tap(KEY_Q)
	await frames(30)
	var left_lead: float = stats["span"]
	check(right_lead > 0.1 and left_lead < -0.1, "El torso gira con el hombro adelantado (%.2f / %.2f)" % [right_lead, left_lead])
	rig.skeleton_updated.disconnect(measure)
