extends SceneTree
## Ejecutar en la raíz del proyecto con godot --headless --fixed-fps 60 --script tools/test_dodge.gd

var player
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _key(code: Key, pressed: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	event.echo = echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _run() -> void:
	var scene := preload("res://scenes/movement_test.tscn").instantiate()
	root.add_child(scene)
	player = scene.get_node("Player")
	for frame in 6:
		await physics_frame
	_check(player.is_on_floor(), "Se necesita suelo al iniciar la prueba")
	# Los cambios de dirección normales y la repetición del teclado no son pares.
	_tap(KEY_A)
	_tap(KEY_D)
	_key(KEY_A, true)
	_key(KEY_A, true, true)
	await physics_frame
	_check(not player.is_dashing, "Esquiva involuntaria")
	_key(KEY_A, false)
	for frame in ceili(player.double_tap_window * Engine.physics_ticks_per_second) + 1:
		await physics_frame
	_tap(KEY_A)
	await physics_frame
	_check(not player.is_dashing, "Se aceptó un doble toque fuera de plazo")
	_check(player.stamina == player.max_stamina, "Se cobró una esquiva fallida")

	# Completar cada nuevo par durante la esquiva anterior, sin mantener la tecla.
	var keys := [KEY_A, KEY_D, KEY_S, KEY_W, KEY_D]
	var directions := [Vector3.LEFT, Vector3.RIGHT, Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT]
	var clips := ["dodge_left", "dodge_right", "dodge_back", "dodge_forward", "dodge_right"]
	var duration := roundi(player.dodge_duration * Engine.physics_ticks_per_second)
	var recovery := ceili(player.dodge_recovery * Engine.physics_ticks_per_second)
	var cost: float = player.dodge_stamina_cost
	_check(cost > 0.0, "Se esperaba un costo de estamina para la esquiva")
	player.stamina = cost * keys.size()
	player.bhop_chain_count = 3
	player.bhop_speed_bonus = 4.5
	_tap(keys[0])
	var mean: float = player.dodge_distance / player.dodge_duration
	for i in keys.size():
		var start: Vector3 = player.position
		var pace := 0.0
		var peak := 0.0
		for frame in duration:
			if frame in [roundi(duration * 0.45), roundi(duration * 0.8)]:
				# Tras la última esquiva, intentar encadenar otra sin estamina.
				_tap(keys[i + 1] if i + 1 < keys.size() else KEY_A)
			await physics_frame
			_check(is_equal_approx(player.stamina, cost * (keys.size() - i - 1)), "Cobro incorrecto en la esquiva %d" % i)
			var horizontal := Vector3(player.velocity.x, 0, player.velocity.z)
			var speed := horizontal.dot(directions[i])
			_check(horizontal.is_equal_approx(directions[i] * speed), "Dirección incorrecta en la esquiva %d" % i)
			if frame == 0:
				_check(speed > mean * 0.7 and speed < mean, "La esquiva %d arranca con un empujón, no a tope" % i)
			else:
				_check(absf(speed - pace) < 2.0, "Cambio brusco de velocidad en la esquiva %d" % i)
			pace = speed
			peak = maxf(peak, speed)
			_check(player.active_model_animation == "runtime/" + clips[i], "Clip incorrecto en la esquiva %d" % i)
			_check(player.bhop_chain_count == 0 and player.bhop_speed_bonus == 0, "Se heredó el bunny hop")
		var distance: float = (player.position - start).dot(directions[i])
		_check(absf(distance - player.dodge_distance) < 0.01, "Distancia incorrecta")
		_check(peak > mean and peak < player.collision_wound_min_speed, "Velocidad máxima fuera de rango: %.1f" % peak)
		_check(pace < 2.0, "Sin dirección pedida, la esquiva termina casi parada")
		_check(player.is_on_floor(), "El arco no terminó en el suelo")
		for frame in recovery:
			await physics_frame
			_check(player.get_horizontal_speed() < 0.01 and not player.bhop_window_active, "Impulso o bonus residual")
	await physics_frame
	_check(not player.is_dashing and player.stamina == 0.0, "Se encadenó una esquiva sin estamina")
	_check(not player.has_queued_dodge(), "La esquiva rechazada quedó en cola")
	var remaining_delay: float = player.stamina_recover_timer
	_tap(KEY_S)
	_tap(KEY_S)
	await physics_frame
	_check(not player.is_dashing and player.stamina == 0.0, "Se inició una esquiva sin estamina")
	_check(player.stamina_recover_timer < remaining_delay, "El intento fallido retrasó la recarga")
	# Doble W esquiva hacia delante como las demás direcciones. Sin estamina, se rechaza.
	_tap(KEY_W)
	_tap(KEY_W)
	await physics_frame
	_check(not player.is_dashing and player.stamina == 0.0, "Esquiva frontal sin estamina")
	player.stamina = player.action_cost(player.dodge_stamina_cost, &"dodge")
	_tap(KEY_W)
	_key(KEY_W, true)
	await physics_frame
	_check(is_zero_approx(player.stamina), "La esquiva frontal cuesta lo mismo que las demás")
	_check(player.is_dodging and player.active_model_animation == "runtime/dodge_forward", "Doble W hace la esquiva frontal")
	_check(player.get_horizontal_speed() > mean * 0.7 and player.get_horizontal_speed() < mean and player.velocity.y > 0.0, "Mismo impulso y arco que las demás esquivas")
	_key(KEY_W, false)
	for frame in ceili(player.stamina_recover_delay * Engine.physics_ticks_per_second):
		await physics_frame
	_check(player.stamina > 0.0, "La estamina no se recuperó")
	scene.queue_free()
	await process_frame
	await _test_jump_taps()
	await _test_sprint_roll()
	print("Pruebas de esquiva. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)

func _frames(count: int) -> void:
	for frame in count:
		await process_frame

func _test_jump_taps() -> void:
	var scene := preload("res://scenes/movement_test.tscn").instantiate()
	root.add_child(scene)
	player = scene.get_node("Player")
	await _frames(5)
	var origin: Vector3 = player.position
	var fps := Engine.physics_ticks_per_second
	var duration := roundi(player.dodge_duration * fps)
	var recovery := ceili(player.dodge_recovery * fps)
	var limit := roundi(player.sprint_jump_tap_max_time * fps)
	var cost: float = player.dodge_stamina_cost
	var directions := [Vector3.LEFT, Vector3.RIGHT, Vector3.BACK]
	var clips := ["runtime/dodge_left", "runtime/dodge_right", "runtime/dodge_back"]
	var keys := [KEY_A, KEY_D, KEY_S]
	# Desde el reposo, con Shift y en el límite exacto del toque.
	for i in keys.size():
		player.position = origin
		player.velocity = Vector3.ZERO
		if i == 1:
			_key(KEY_SHIFT, true)
			player.bhop_window_active = true
			player.time_since_landed = 0.01
		_key(keys[i], true)
		_key(KEY_SPACE, true)
		await _frames([0, 3, limit][i])
		var start: Vector3 = player.position
		var balance: float = player.stamina
		if i == 2:
			_key(keys[i], false)
		_key(KEY_SPACE, false)
		await process_frame
		_check(player.is_dodging and player.active_model_animation == clips[i], "Animación del toque %d" % i)
		_check(player.velocity.y > 0.0 and not player.is_charging, "Arco de esquiva sin carga")
		_check(is_equal_approx(player.stamina, balance - cost), "Costo único del toque")
		_check(not player.bhop_window_active and player.bhop_chain_count == 0, "La esquiva tiene prioridad sobre el bhop")
		_key(keys[i], false)
		_key(KEY_SHIFT, false)
		await _frames(duration - 1)
		var travel: Vector3 = player.position - start
		_check(travel.distance_to(directions[i] * player.dodge_distance) < 0.01, "Distancia de esquiva %d" % i)
		_check(player.is_on_floor(), "La esquiva aterriza a tiempo")
		await _frames(recovery + 2)

	# Otra pulsación de Espacio durante la ventana final encadena la misma esquiva.
	player.position = origin
	player.stamina = cost * 2.0
	_key(KEY_A, true)
	_tap(KEY_SPACE)
	await _frames(duration - 5)
	_tap(KEY_SPACE)
	await _frames(5 + recovery + 1)
	_check(player.is_dodging and player.active_model_animation == clips[0], "Repetir con la dirección mantenida")
	_check(is_zero_approx(player.stamina) and player.get_horizontal_speed() < player.dodge_distance / player.dodge_duration, "La cadena paga dos esquivas sin acumular velocidad")
	_key(KEY_A, false)
	await _frames(duration + recovery + 2)

	# Si solo alcanza para el salto normal, el toque no gasta ni salta por error.
	player.position = origin
	player.stamina = player.jump_stamina_cost
	_key(KEY_D, true)
	_tap(KEY_SPACE)
	await process_frame
	_check(player.is_on_floor() and not player.is_dashing and not player.is_charging, "Sin estamina para la esquiva")
	_check(player.stamina == player.jump_stamina_cost, "No se cobró un salto alternativo")
	_key(KEY_D, false)

	# Las cuatro diagonales esquivan con su propio clip, aunque una tecla se suelte antes.
	var diagonals := {
		"forward_left": [KEY_W, KEY_A, Vector3(-1, 0, -1)], "forward_right": [KEY_W, KEY_D, Vector3(1, 0, -1)],
		"back_left": [KEY_S, KEY_A, Vector3(-1, 0, 1)], "back_right": [KEY_S, KEY_D, Vector3(1, 0, 1)],
	}
	for kind: String in diagonals:
		var pair: Array = diagonals[kind]
		# Lejos de las cajas de práctica, que cortarían la esquiva hacia la derecha.
		player.position = origin + Vector3.LEFT * 2.5
		player.velocity = Vector3.ZERO
		player.stamina = player.max_stamina
		_key(KEY_SHIFT, kind.ends_with("right"))
		_key(pair[0], true)
		_key(pair[1], true)
		_key(KEY_SPACE, true)
		await _frames(2)
		if kind.begins_with("back"):
			_key(pair[0], false)
		var start: Vector3 = player.position
		_key(KEY_SPACE, false)
		await process_frame
		_check(player.is_dodging and player.active_model_animation == "runtime/dodge_" + kind, "Esquiva diagonal " + kind)
		_check(is_equal_approx(player.stamina, player.max_stamina - cost), "Costo único de la diagonal " + kind)
		_key(pair[0], false)
		_key(pair[1], false)
		_key(KEY_SHIFT, false)
		await _frames(duration - 1)
		var travel: Vector3 = player.position - start
		_check(travel.distance_to(pair[2].normalized() * player.dodge_distance) < 0.01, "Distancia de la diagonal " + kind)
		_check(player.is_on_floor(), "La diagonal aterriza a tiempo")
		await _frames(ceili(player.double_tap_window * fps) + 2)

	# Mantener Espacio conserva el salto cargado, también en diagonal. W y reposo siguen saltando.
	for move in [[KEY_S], [KEY_A], [KEY_W], [KEY_W, KEY_D], []]:
		player.position = origin
		player.velocity = Vector3.ZERO
		player.stamina = player.max_stamina
		for code in move:
			if code != KEY_W or not Input.is_action_pressed(&"move_forward"):
				_key(code, true)
		_key(KEY_SPACE, true)
		var charged: bool = not move.is_empty() and move != [KEY_W]
		await _frames(limit + 1 if charged else 2)
		_key(KEY_SPACE, false)
		await process_frame
		_check(not player.is_dashing and player.velocity.y > player.jump_base_force, "Salto conservado %s" % [move])
		# Mantener W para pasar a W + D sin generar un doble toque de W.
		if move != [KEY_W]:
			for code in move:
				_key(code, false)
		await _frames(45)
	scene.queue_free()
	await process_frame

func _test_sprint_roll() -> void:
	var scene := preload("res://scenes/movement_test.tscn").instantiate()
	root.add_child(scene)
	player = scene.get_node("Player")
	await _frames(6)
	var origin: Vector3 = player.position
	var fps := Engine.physics_ticks_per_second
	var duration := roundi(player.sprint_roll_duration * fps)
	var cost: float = player.dodge_stamina_cost
	for key in [KEY_A, KEY_D]:
		var left: bool = key == KEY_A
		var clip := "runtime/roll_left" if left else "runtime/roll_right"
		var direction := Vector3.LEFT if left else Vector3.RIGHT
		player.position = origin
		player.velocity = Vector3.ZERO
		player.stamina = player.max_stamina
		_key(KEY_SHIFT, true)
		_key(key, true)
		await _frames(30)
		var start: Vector3 = player.position
		var balance: float = player.stamina
		var yaw: float = player.rotation.y
		# Un toque completo entre dos pasos de física o C mantenida.
		if left:
			_tap(KEY_C)
		else:
			_key(KEY_C, true)
		await process_frame
		_check(player.is_rolling and player.active_model_animation == clip, "Rodada en carrera " + clip)
		_check(is_equal_approx(player.get_horizontal_speed(), player.sprint_roll_speed), "Impulso inmediato")
		var length: float = player.animation_player.get_animation(clip).length
		_check(is_equal_approx(length / player.anim_speed_scale, player.sprint_roll_duration), "Giro sincronizado con el impulso")
		await _frames(duration - 1)
		var travel: Vector3 = player.position - start
		_check(player.is_rolling and player.is_on_floor() and is_equal_approx(player.rotation.y, yaw), "Gira de costado en el suelo y conserva el frente")
		_check(travel.dot(direction) > player.speed_run * player.sprint_roll_duration and absf(travel.z) < 0.01, "Desplazamiento lateral más rápido que el sprint")
		_check(player.get_horizontal_speed() < player.speed_run, "Frena antes de salir del giro")
		_check(is_equal_approx(player.stamina, balance - cost), "Costo único de la rodada")
		await process_frame
		_check(not player.is_rolling and player.is_crouching == (not left), "Postura al completar la rodada")
		await _frames(duration)
		_check(not player.is_rolling and player.is_crouching == (not left), "Mantener C no repite la rodada")
		_key(KEY_C, false)
		_key(key, false)
		_key(KEY_SHIFT, false)
		await _frames(30)
		_check(not player.is_crouching, "Recupera la postura de pie")

	# Caminar o correr sin saldo permite agacharse sin iniciar un giro.
	for sprint in [false, true]:
		player.position = origin
		player.velocity = Vector3.ZERO
		_key(KEY_SHIFT, sprint)
		_key(KEY_D, true)
		await _frames(30)
		player.stamina = 0.0 if sprint else player.max_stamina
		player.stamina_recover_rate = 0.0
		var balance: float = player.stamina
		_key(KEY_C, true)
		await process_frame
		_check(player.is_crouching and not player.is_rolling and player.stamina == balance, "Agacharse sin impulso")
		_key(KEY_C, false)
		_key(KEY_D, false)
		_key(KEY_SHIFT, false)
		await _frames(30)

	# El mismo gesto desde reposo conserva la rodada habitual, sin costo.
	player.velocity = Vector3.ZERO
	await _frames(2)
	player.position = origin
	player.stamina = player.max_stamina
	_key(KEY_C, true)
	_key(KEY_SHIFT, true)
	_key(KEY_A, true)
	await _frames(duration + 1)
	_check(player.is_rolling and player.stamina == player.max_stamina, "Rodada normal desde reposo")
	_key(KEY_C, false)
	_key(KEY_A, false)
	_key(KEY_SHIFT, false)
	await _frames(roundi(player.roll_duration * fps))
	_check(not player.is_rolling and not player.is_crouching, "Fin de rodada normal")
	scene.queue_free()
	await process_frame
