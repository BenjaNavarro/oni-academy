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
	await _linked_inputs()
	await _guard_from_recovery()
	await _links_edge_cases()
	await _momentum()
	await _previous_rules()
	await _directions()
	await _thrust()
	await _guard()
	_click_window()
	await _click_deflect()
	await _alternate_attack()
	await _cover_direction()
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


## Dirección + toque de Espacio.
func _dodge(code: Key) -> void:
	key(code, true)
	tap(KEY_SPACE)
	key(code, false)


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
	check(guard.lockout_left == 0.0, "Un desvío logrado permite intentar el siguiente")
	guard.release()
	guard.press(true)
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
	guard.release()
	guard.tick(0.05, true)
	check(guard.resolve(facing, Vector3.FORWARD) == Guard.Result.PARRIED, "Un toque corto desvía aunque ya se haya soltado")
	guard.press(true)
	guard.release()
	guard.tick(Guard.PARRY_WINDOW, true)
	check(not guard.active, "Pasada la ventana, un toque no deja la guardia arriba")
	guard.tick(Guard.PARRY_LOCKOUT, true)
	guard.press(true)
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
	check(player._melee.strike.is_busy() and not player._melee.strike.feint, "Un toque del ataque es un golpe, aunque se suelte al instante")
	_button(MOUSE_BUTTON_RIGHT, true)
	_button(MOUSE_BUTTON_RIGHT, false)
	check(player._melee.strike.feint, "La guardia durante la preparación amaga incluso entre dos pasos de física")
	check(log.size() == 1 and log[0][1] == Catalog.Cut.STRAIGHT, "Sin dirección el amague es recto")
	check(player.stamina > player.max_stamina - 2.0 and player.stamina < player.max_stamina, "El amague devuelve casi toda la estamina")
	await frames(40)
	check(target.vitality.trauma == 0.0 and results.is_empty(), "El amague no golpea")

	await frames(40)
	var before: float = player.stamina
	mouse(true)
	mouse(false)
	await frames(3)
	check(player._melee.strike.phase == Strike.Phase.WINDUP and not player._melee.strike.feint, "Un clic prepara el golpe")
	var cost: float = before - player.stamina
	await frames(9)
	check(results == [Guard.Result.HIT] and is_equal_approx(player.stamina, before - cost * 0.5), "Acertar devuelve la mitad de la estamina")
	await frames(41)
	check(target.vitality.trauma > 0.0 and results == [Guard.Result.HIT], "Un clic golpea")
	check(target.posture.current < target.posture.max_posture, "El golpe resta postura")
	check(cost > 3.0, "El golpe cuesta estamina")
	check(not player._melee.strike.is_busy(), "El golpe termina")
	var trauma: float = target.vitality.trauma
	await frames(30)
	check(results.size() == 1, "Un golpe alcanza una sola vez")
	check(is_equal_approx(trauma, 7.0) or trauma > 6.0, "El puñetazo recto causa el trauma base")


func _feint_controls() -> void:
	for held in [false, true]:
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
		if not held:
			mouse(false)
			check(not player._melee.strike.feint, "Soltar el ataque no lo cancela")
		_button(MOUSE_BUTTON_RIGHT, true)
		check(player._melee.strike.feint, "La guardia amaga, con el ataque pulsado o suelto")
		_button(MOUSE_BUTTON_RIGHT, false)
		mouse(false)
		check(hand.is_equal_approx(player._melee_pose._arm_strike_goal(strike, strike.side)),
			"La mano conserva su posición al iniciar el amague")
		check(feints == [Catalog.Cut.LEFT] and player._melee.strike.feint_from > 0.0,
			"El amague conserva la dirección y parte de la preparación actual")
		check(cost > 0.0 and is_equal_approx(player.stamina, before - cost * 0.30),
			"El amague devuelve el 70 % una sola vez")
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
	mouse(true)
	mouse(false)
	await frames(25)
	check(log.size() == 2, "Un toque anticipado queda guardado y golpea")


## Nada se pierde: lo que se pulsa esquivando sale lanzado, y aturdido, en cuanto se puede.
func _linked_inputs() -> void:
	for early in [4, 12]:
		fixture()
		await frames(10)
		var log := _record_strikes()
		_dodge(KEY_A)
		await frames(early)
		check(player.is_dodging, "Prepara la prueba: está esquivando")
		mouse(true)
		mouse(false)
		await frames(1)
		check(log.size() == 1 and player.is_dashing and player._melee.charging, "El clic a los %d pasos de la esquiva sale lanzado" % early)

	fixture()
	await frames(10)
	var log := _record_strikes()
	player._melee.stagger_left = 0.2
	mouse(true)
	mouse(false)
	await frames(6)
	check(log.is_empty(), "Aturdido no golpea")
	await frames(10)
	check(log.size() == 1, "El clic durante el aturdimiento sale al recuperarse")

	# La guardia pedida al final del aturdimiento desvía; pedida mucho antes, no.
	for remaining in [0.08, 0.3]:
		fixture()
		await frames(10)
		player._melee.stagger_left = remaining
		_button(MOUSE_BUTTON_RIGHT, true)
		_button(MOUSE_BUTTON_RIGHT, false)
		var parries := false
		for i in 24:
			await physics_frame
			parries = parries or player._melee.guard.active and player._melee.guard.parry_left > 0.0
		check(parries == (remaining < 0.1), "Guardia con %.2f s de aturdimiento por delante" % remaining)

	# Cambiar de arma olvida el golpe guardado.
	fixture()
	player.inventory.add(&"baton")
	await frames(10)
	tap(KEY_3)
	await frames(10)
	log = _record_strikes()
	# En el paso en guardia el golpe sí espera.
	_button(MOUSE_BUTTON_RIGHT, true)
	_dodge(KEY_A)
	await frames(4)
	mouse(true)
	mouse(false)
	check(log.is_empty() and player.is_dodging, "Desde la guardia, el golpe espera al final del paso")
	key(KEY_0, true)
	key(KEY_0, false)
	_button(MOUSE_BUTTON_RIGHT, false)
	await frames(60)
	check(log.is_empty(), "No golpea con un arma que se está guardando")


## Tras golpear se puede desviar enseguida, pero cubrirse no adelanta el siguiente ataque.
func _guard_from_recovery() -> void:
	for near in [true, false]:
		fixture()
		if near:
			_dummy(Vector3(0, 0, -1.05))
		await frames(10)
		var strike: Strike = player._melee.strike
		mouse(true)
		mouse(false)
		while strike.phase != Strike.Phase.RECOVER:
			await physics_frame
		_button(MOUSE_BUTTON_RIGHT, true)
		_button(MOUSE_BUTTON_RIGHT, false)
		var waited := 0
		while not player._melee.guard.active and waited < 30:
			await physics_frame
			waited += 1
		check(waited <= (4 if near else 7) and player._melee.guard.parry_left > 0.1,
			"La guardia sale de la recuperación y desvía (acierto=%s, %d pasos)" % [near, waited])

	for near in [true, false]:
		var pace := []
		for covered in [false, true]:
			fixture()
			if near:
				_dummy(Vector3(0, 0, -1.05))
			await frames(10)
			var log := _record_strikes()
			var strike: Strike = player._melee.strike
			mouse(true)
			mouse(false)
			var steps := 0
			var tapped := false
			var raised := false
			while log.size() < 2 and steps < 60:
				await physics_frame
				steps += 1
				raised = raised or player._melee.guard.active
				if covered and not tapped and strike.phase == Strike.Phase.RECOVER:
					tapped = true
					_button(MOUSE_BUTTON_RIGHT, true)
					_button(MOUSE_BUTTON_RIGHT, false)
				if raised or (not covered and steps > 10):
					mouse(true)
					mouse(false)
			check(raised == covered, "Prepara la prueba: la guardia sale solo si se pide")
			pace.append(steps)
		check(pace[1] >= pace[0], "Cubrirse no adelanta el siguiente golpe (acierto=%s, %s)" % [near, pace])

	# Un bloqueo quita la iniciativa, pero se puede seguir.
	fixture()
	var target := _dummy(Vector3(0, 0, -1.05))
	await frames(10)
	var log := _record_strikes()
	target.movement_input.action_pressed.emit(&"block-aim")
	await frames(20)
	mouse(true)
	mouse(false)
	var steps := 0
	while log.size() < 2 and steps < 60:
		await physics_frame
		steps += 1
		if steps % 6 == 0:
			mouse(true)
			mouse(false)
	check(steps > 20 and steps < 32, "Tras un bloqueo se enlaza, más tarde que tras un acierto (%d pasos)" % steps)


## Fallos que aparecieron al revisar el combate enlazado.
func _links_edge_cases() -> void:
	# Un toque de guardia no acorta la esquiva que viene detrás.
	fixture()
	await frames(10)
	_button(MOUSE_BUTTON_RIGHT, true)
	_button(MOUSE_BUTTON_RIGHT, false)
	await frames(3)
	check(player._melee.guard.active, "Prepara la prueba: la ventana de desvío sigue abierta")
	_dodge(KEY_A)
	await frames(3)
	check(player.is_dodging and not player._dash.stepping, "Tras un toque de guardia la esquiva es completa")

	# El golpe con escudo también espera al final de la esquiva.
	fixture()
	player.inventory.add(&"shield")
	player.toggle_shield()
	await frames(30)
	var log := _record_strikes()
	_dodge(KEY_A)
	await frames(8)
	tap(KEY_F)
	await frames(30)
	check(log.size() == 1 and log[0][0] == Catalog.Kind.BASH, "El golpe de escudo pedido al esquivar sale después (%s)" % [log])

	# La esquiva pedida justo después no corta el golpe lanzado.
	fixture()
	await frames(10)
	log = _record_strikes()
	_dodge(KEY_A)
	await frames(14)
	mouse(true)
	mouse(false)
	_dodge(KEY_D)
	await frames(1)
	for i in 14:
		check(log.size() == 1 and player._melee.strike.is_busy(), "Un solo golpe, y entero")
		await physics_frame

	# Un segundo clic temprano no se pierde con golpes lentos.
	fixture()
	await frames(10)
	log = _record_strikes()
	tap(KEY_V)
	await frames(4)
	tap(KEY_V)
	await frames(50)
	check(log.size() == 2, "La segunda patada pedida al principio de la primera sale")

	# La cabeza gira con el golpe lateral, y por la espalda no se dobla de más.
	fixture()
	var target := _dummy(Vector3(0, 0, -1.05), false)
	await frames(10)
	key(KEY_W, true)
	mouse(true)
	mouse(false)
	key(KEY_W, false)
	var fold := 0.0
	for i in 24:
		await physics_frame
		fold = minf(fold, target._melee.reaction.z)
	check(fold < -0.2 and fold > -1.0, "Un golpe hacia abajo por la espalda no lo pliega (%.2f)" % fold)
	fixture()
	target = _dummy(Vector3(0, 0, -1.05))
	await frames(10)
	key(KEY_D, true)
	mouse(true)
	mouse(false)
	key(KEY_D, false)
	var snap := 0.0
	for i in 20:
		await physics_frame
		if absf(target._melee.head_snap.y) > absf(snap):
			snap = target._melee.head_snap.y
	check(snap > 0.2, "Un golpe hacia la derecha del atacante gira la cabeza del rival a su izquierda (%.2f)" % snap)

	# El pulso de cámara vuelve a su sitio.
	var fov: float = player.player_camera.fov
	player._camera_controller.pulse(1.5)
	check(player.player_camera.fov < fov, "Conectar cierra el campo de visión")
	await frames(20)
	check(is_equal_approx(player.player_camera.fov, fov), "Y lo devuelve")


func _momentum() -> void:
	fixture()
	await frames(6)
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	await frames(45)
	var speed: float = player.get_horizontal_speed()
	mouse(true)
	mouse(false)
	var slowest := INF
	for i in 21:
		await physics_frame
		slowest = minf(slowest, player.get_horizontal_speed())
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	check(slowest > speed * 0.8, "El puñetazo en carrera no frena (%.2f de %.2f m/s)" % [slowest, speed])


## Con el interruptor apagado vuelven las reglas de antes, para poder comparar.
func _previous_rules() -> void:
	fixture()
	player.fluid_combat = false
	await frames(10)
	mouse(true)
	mouse(false)
	check(player._melee.strike.feint, "Sin combate enlazado, soltar amaga")
	await frames(40)
	_button(MOUSE_BUTTON_RIGHT, true)
	_button(MOUSE_BUTTON_RIGHT, false)
	check(not player._melee.guard.active and player._melee.guard.parry_left == 0.0, "Sin combate enlazado, soltar baja la guardia")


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
	check(results == [Guard.Result.PARRIED], "Pulsar la guardia a tiempo es un parry")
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
	await frames(12)
	check(not player._melee.guard.held and not player._melee.guard.active, "Soltar baja la guardia")


## Reglas del desvío con clic, sin escena.
func _click_window() -> void:
	var facing := Vector3.FORWARD
	var guard := Guard.new()
	guard.open_click()
	check(guard.resolve(facing, facing.rotated(Vector3.UP, deg_to_rad(50))) == Guard.Result.PARRIED and guard.clicked, "El clic desvía aunque la guardia ya haya bajado")
	guard.open_click()
	check(guard.resolve(facing, facing) == Guard.Result.PARRIED, "Acertar permite repetir enseguida")
	guard.open_click()
	check(guard.resolve(facing, facing.rotated(Vector3.UP, deg_to_rad(75))) == Guard.Result.HIT, "El clic pide mirar al atacante")
	guard.tick(guard.click_window + 0.01, false)
	check(guard.resolve(facing, facing) == Guard.Result.HIT, "La ventana del clic se cierra")
	guard.open_click()
	check(guard.click_left == 0.0, "Machacar el clic no abre otra ventana")
	guard.tick(Guard.PARRY_LOCKOUT, false)
	guard.open_click()
	check(guard.click_left > 0.0, "Tras la espera se puede volver a intentar")
	check(guard.resolve(facing, facing, true) == Guard.Result.HIT, "De pie, el clic no desvía los golpes a las piernas")
	guard.low = true
	check(guard.resolve(facing, facing, false, true) == Guard.Result.HIT, "Agachado, no desvía los que vienen de arriba")
	check(guard.resolve(facing, facing, true) == Guard.Result.PARRIED, "Agachado, sí los de las piernas")
	guard = Guard.new()
	guard.press(true)
	guard.open_click()
	check(guard.click_left > 0.0, "Levantar la guardia no gasta el intento del clic")
	guard.break_guard()
	check(guard.click_left == 0.0, "Romper la guardia cierra la ventana")


## El rival ataca y el jugador, con la guardia puesta, pulsa el clic `lead` cuadros antes de
## que llegue. Devuelve los resultados que vio el rival y él mismo.
func _exchange(lead: int, options := {}) -> Array:
	fixture()
	player.click_deflect = options.get("enabled", true)
	var other := _dummy(Vector3(0, 0, -1.05))
	await frames(10)
	for id in options.get("weapons", []):
		player.inventory.add(id)
		player.equip(id)
	var kick: bool = options.get("kick", false)
	if options.get("guard", true):
		_button(MOUSE_BUTTON_RIGHT, true)
	await frames(45)
	player.stamina = options.get("stamina", player.stamina)
	var side: Key = options.get("side", KEY_NONE)
	if side != KEY_NONE:
		key(side, true)
		await frames(1)
	var results := _record_hits(other)
	var deflects := []
	player._melee.deflected.connect(func(clicked: bool) -> void: deflects.append(clicked))
	var mine := _record_strikes()
	# Lo que tarda en llegar el golpe del rival, medido contra la guardia quieta.
	var contact := 14 if kick else 9
	for i in contact + 8:
		if i == 0:
			other.movement_input.move = Vector2.UP if kick and not options.get("high_kick", false) else Vector2.ZERO
			other.movement_input.action_pressed.emit(&"kick" if kick else &"attack")
			other.movement_input.move = Vector2.ZERO
		if i == contact - lead:
			mouse(true)
			mouse(false)
		await frames(1)
	if side == KEY_NONE:
		_button(MOUSE_BUTTON_RIGHT, false)
	return [other, results, deflects, mine]


func until(done: Callable, limit: int) -> bool:
	for i in limit:
		if done.call():
			return true
		await physics_frame
	return done.call()


## Ángulo (grados) entre el frente del rival y la posición del jugador.
func _around(other: Node3D) -> float:
	var offset: Vector3 = (player.global_position - other.global_position).slide(Vector3.UP)
	return rad_to_deg((-other.global_basis.z).slide(Vector3.UP).signed_angle_to(offset, Vector3.UP))


func _click_deflect() -> void:
	var Result := Guard.Result
	var parry_loss: float = player._melee.PARRY_POSTURE_LOSS
	var deflect_loss: float = player._melee.DEFLECT_POSTURE_LOSS
	check(deflect_loss < parry_loss, "El desvío quita menos postura que el parry")
	# A tiempo desvía: no ataca, no hiere y el rival pierde postura.
	var r: Array = await _exchange(5)
	check(r[1] == [Result.PARRIED] and r[2] == [true], "Con la guardia puesta, el clic a tiempo desvía")
	check(r[3].is_empty() and r[0].vitality.trauma == 0.0, "Bloqueando no se ataca: el clic no lanza ningún golpe")
	check(player.vitality.trauma == 0.0 and player._melee.riposte_left == 0.0, "No hiere ni abre réplica")
	check(r[0].posture.current < 100.0 and r[0].posture.current > 100.0 - parry_loss, "El rival pierde la postura del desvío")
	r = await _exchange(0)
	check(r[1] == [Result.BLOCKED] and r[2].is_empty(), "Tarde, la guardia todavía bloquea")
	# Con un arma lenta, adelantarse demasiado solo bloquea.
	r = await _exchange(13, {"weapons": [&"staff"], "kick": true, "high_kick": true})
	check(r[1] == [Result.BLOCKED] and r[2].is_empty(), "Pronto, el golpe se bloquea")
	for id in [&"baton", &"katana", &"staff", &"hammer"]:
		r = await _exchange(4, {"weapons": [id]})
		await frames(25)
		check(r[1] == [Result.PARRIED] and r[2] == [true] and r[0].vitality.trauma == 0.0, "Desvía sin golpear con %s" % id)
	# Lo que no vale.
	r = await _exchange(5, {"enabled": false})
	check(r[1] == [Result.BLOCKED] and r[3].is_empty(), "Apagado, atacar bloqueando no hace nada")
	r = await _exchange(5, {"guard": false})
	check(r[1] == [Result.HIT] and r[2].is_empty(), "Sin la guardia puesta, el clic solo ataca")
	r = await _exchange(5, {"kick": true})
	check(r[1] == [Result.HIT] and r[2].is_empty(), "De pie no desvía una patada a las piernas")
	r = await _exchange(5, {"stamina": 0.5})
	check(r[2] == [true], "Desviar no pide estamina para golpear")

	# Con A o D el desvío rodea hacia la espalda.
	for side in [KEY_A, KEY_D]:
		r = await _exchange(5, {"side": side})
		key(side, false)
		await frames(20)
		var angle := _around(r[0])
		var way := -1.0 if side == KEY_A else 1.0
		var label := "A" if side == KEY_A else "D"
		check(r[2] == [true] and angle * way > 95.0, "Con %s rodea hacia ese lado (%.0f°)" % [label, angle])
		var distance: float = player.global_position.distance_to(r[0].global_position)
		check(distance > 0.9 and distance < 1.5, "Sin separarse ni chocar (%.2f m)" % distance)
		var toward: Vector3 = (r[0].global_position - player.global_position).normalized()
		check((-player.global_basis.z).dot(toward) > 0.9, "Y queda mirándolo")
		check(not player._deflect_step.active and player.vitality.trauma == 0.0, "El paso termina y no cuesta daño")
		_button(MOUSE_BUTTON_RIGHT, false)
	r = await _exchange(5)
	await frames(20)
	check(absf(_around(r[0])) < 25.0, "Sin dirección se queda de frente")

	# Bloqueando no se golpea con las manos; V patea y F empuja sin soltar la guardia.
	fixture()
	await frames(10)
	var mine := _record_strikes()
	_button(MOUSE_BUTTON_RIGHT, true)
	await frames(10)
	mouse(true)
	mouse(false)
	await frames(10)
	check(mine.is_empty(), "Con la guardia puesta el clic no golpea (%s)" % [mine])
	for case in [[KEY_V, Catalog.Kind.KICK], [KEY_F, Catalog.Kind.SHOVE]]:
		mine.clear()
		tap(case[0])
		await frames(60)
		check(mine.size() == 1 and mine[0][0] == case[1], "Desde la guardia sale %s (%s)" % [OS.get_keycode_string(case[0]), mine])
		check(player._melee.guard.active, "Y la guardia vuelve sola")
	mine.clear()
	_button(MOUSE_BUTTON_RIGHT, false)
	await frames(15)
	mouse(true)
	mouse(false)
	await frames(3)
	check(mine.size() == 1, "Al soltarla se vuelve a atacar")

	# Serie: bloquea el primero y desvía el segundo sin soltar la guardia.
	fixture()
	var other := _dummy(Vector3(0, 0, -1.05))
	await frames(10)
	_button(MOUSE_BUTTON_RIGHT, true)
	await frames(45)
	var results := _record_hits(other)
	other.movement_input.action_pressed.emit(&"attack")
	var second := await until(func() -> bool:
		if results.size() == 1 and other._melee._buffered_kind < 0 and not other._melee.strike.phase == Strike.Phase.WINDUP:
			other.movement_input.action_pressed.emit(&"attack")
		return results.size() == 1 and other._melee.strike.phase == Strike.Phase.WINDUP, 90)
	await frames(4)
	mouse(true)
	mouse(false)
	await frames(14)
	check(second and results == [Result.BLOCKED, Result.PARRIED], "Bloquea un golpe y desvía el siguiente sin soltar (%s)" % [results])
	_button(MOUSE_BUTTON_RIGHT, false)

	# El toque de guardia es un parry: castiga más y abre réplica.
	fixture()
	other = _dummy(Vector3(0, 0, -1.05))
	await frames(10)
	results = _record_hits(other)
	other.movement_input.action_pressed.emit(&"attack")
	await frames(3)
	_button(MOUSE_BUTTON_RIGHT, true)
	_button(MOUSE_BUTTON_RIGHT, false)
	await until(func() -> bool: return not results.is_empty(), 30)
	check(results == [Result.PARRIED] and not player._melee.guard.clicked, "El toque de guardia es un parry")
	check(player._melee.riposte_left > 0.0, "El parry abre réplica")
	check(other.posture.current <= 100.0 - parry_loss + 0.01 and other._melee.stagger_left > player._melee.DEFLECT_STAGGER, "Y castiga más que el desvío")

	# Solo para quien juega.
	check(other.click_deflect and not other._melee.click_deflect, "Los bots no desvían con el clic")
	player.click_deflect = true
	player.fluid_combat = false
	_button(MOUSE_BUTTON_RIGHT, true)
	await frames(20)
	mouse(true)
	check(player._melee.guard.click_left == 0.0, "Las reglas anteriores tampoco lo tienen")
	mouse(false)
	_button(MOUSE_BUTTON_RIGHT, false)
	player.click_deflect_window = 0.2
	check(player._melee.guard.click_window == 0.2, "La ventana se ajusta en el Player")


## F golpea cuando no hay nada que recoger ni nada en la secundaria.
func _alternate_attack() -> void:
	var Kind := Catalog.Kind
	# Sin armas y con la maza: puño con la mano que no lleva el arma.
	for id in [&"", &"baton", &"katana", &"pistol"]:
		fixture()
		var other := _dummy(Vector3(0, 0, -1.0))
		await frames(10)
		if id != &"":
			player.inventory.add(id)
			player.equip(id)
		await frames(45)
		var mine := _record_strikes()
		tap(KEY_F)
		await frames(4)
		var strike: Strike = player._melee.strike
		var name := "sin arma" if id == &"" else String(id)
		check(mine.size() == 1 and mine[0][0] == Kind.PUNCH and strike.side == -player._melee.lead_side,
			"F da un puñetazo con la mano libre (%s: %s)" % [name, mine])
		await frames(25)
		check(other.vitality.trauma > 0.0, "Y conecta (%s)" % name)
	# Los ganchos de la mano libre entran hacia dentro.
	fixture()
	await frames(10)
	for code in [KEY_A, KEY_D]:
		key(code, true)
		tap(KEY_F)
		await frames(3)
		key(code, false)
		var hook: Strike = player._melee.strike
		check(Catalog.travel_sign(hook.cut) == -hook.side, "El gancho de F cruza hacia dentro")
		await frames(50)
	# Las dos manos en el arma: empujón.
	for id in [&"staff", &"hammer", &"rifle"]:
		fixture()
		var other := _dummy(Vector3(0, 0, -1.1))
		await frames(10)
		player.inventory.add(id)
		player.equip(id)
		await frames(45)
		var mine := _record_strikes()
		var from: float = other.global_position.z
		tap(KEY_F)
		await frames(40)
		check(mine.size() == 1 and mine[0][0] == Kind.SHOVE, "F empuja con %s (%s)" % [id, mine])
		check(other.global_position.z < from - 0.15 and other.balance.current < other.balance.max_posture,
			"El empujón con %s aparta y desequilibra" % id)


## La guardia se mueve hacia el lado del golpe antes de que llegue.
func _cover_direction() -> void:
	var cases := [[Vector2.LEFT, Vector2(-1, 0)], [Vector2.RIGHT, Vector2(1, 0)], [Vector2.UP, Vector2(0, 1)], [Vector2.DOWN, Vector2(0, -1)]]
	for case in cases:
		fixture()
		var other := _dummy(Vector3(0, 0, -1.05))
		await frames(10)
		_button(MOUSE_BUTTON_RIGHT, true)
		await frames(45)
		other.movement_input.move = case[0]
		other.movement_input.action_pressed.emit(&"attack")
		other.movement_input.move = Vector2.ZERO
		await frames(7)
		var cover: Vector2 = player._melee.cover
		check(cover.dot(case[1]) > 0.5, "La guardia anticipa el golpe (%s: %s)" % [case[0], cover])
		await frames(80)
		check(player._melee.cover.length() < 0.05, "Y vuelve al centro")
		_button(MOUSE_BUTTON_RIGHT, false)
	fixture()
	var idle := _dummy(Vector3(0, 0, -1.05))
	await frames(10)
	idle.movement_input.action_pressed.emit(&"attack")
	await frames(7)
	check(player._melee.cover == Vector2.ZERO, "Sin guardia no se mueve")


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

	# En el aire se golpea una vez, con un golpe propio.
	fixture()
	await frames(8)
	player.position.y = 3.0
	await frames(4)
	mouse(true)
	mouse(false)
	check(player._melee.strike.is_busy() and player._melee.strike.tech.aerial, "En el aire el puño da un golpe aéreo")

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
