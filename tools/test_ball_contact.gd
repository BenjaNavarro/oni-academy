extends "res://tools/test_object_carry.gd"
## godot --headless --fixed-fps 60 --script tools/test_ball_contact.gd


func _run() -> void:
	await _land_on_ball(false)
	await _land_on_ball(true)
	await _land_running()
	await _roll_over_ball(false)
	await _roll_over_ball(true)
	await _loose_ball()
	await _interrupted_flip()
	await _corner()
	await _torso()
	stage.free()
	await process_frame
	print("Contactos con el balón. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _land_on_ball(rolling: bool) -> void:
	fixture(Vector3(0, 2, 0))
	var item := ball(Vector3(0, 0.166, -0.36 if rolling else 0.0))
	check((item.collision_layer & player.collision_mask) == 0, "El balón queda fuera del suelo y las plataformas")
	await frames(33)
	if rolling:
		# El borde del cilindro toca una esfera en rotación justo al aterrizar.
		item.linear_velocity = Vector3(0, 0, -6)
		item.angular_velocity = Vector3(-36, 0, 0)
	else:
		item.sleeping = true
	var peak := 0.0
	var min_y := INF
	var platform := 0.0
	for i in 40:
		await physics_frame
		peak = maxf(peak, player.velocity.y)
		platform = maxf(platform, player.get_platform_velocity().length())
		min_y = minf(min_y, item.position.y)
	check(peak < 0.1 and platform < 0.1, "El jugador no hereda la velocidad de la pelota")
	check(player.is_on_floor() and player.position.length() < 0.02, "Cae en el mismo punto del suelo")
	check(min_y > 0.1 and item.position.z < -0.68, "El balón sale rodando sin atravesar el piso")
	check(item not in player.get_collision_exceptions(), "Las excepciones se retiran al separarse")
	if not rolling:
		# El balón rodó: hay que acercarse para recogerlo.
		player.global_position = Vector3(item.global_position.x, player.global_position.y, item.global_position.z + 0.75)
		await frames(3)
		tap(KEY_F)
		await frames(16)
		check(player.held_object == item, "Se puede recuperar la pelota después de pisarla")


func _land_running() -> void:
	fixture(Vector3(0, 2, 2.91))
	var item := ball(Vector3(0.32, 0.166, 0))
	player.velocity.z = -5
	key(KEY_SHIFT, true)
	key(KEY_W, true)
	var min_y := INF
	for i in 70:
		await physics_frame
		min_y = minf(min_y, item.position.y)
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	check(player.is_on_floor() and absf(player.position.x) < 0.02 and player.position.z < -1, "Conserva la carrera")
	check(min_y > 0.1 and item.position.x > 0.7, "El contacto oblicuo aparta el balón")


func _loose_ball() -> void:
	fixture()
	var item := ball()
	await frames(6)
	tap(KEY_F)
	await frames(20)
	key(KEY_G, true)
	await frames(10)
	check(player.held_object == item and player._carry.charge > 0.0, "El portador prepara el pase")
	player.posture.lose(player.max_posture, 1.0)
	key(KEY_G, false)
	check(not player.held_object and not item.has_meta(&"_carried_by") and item.gravity_scale > 0.0,
		"Perder el equilibrio libera el balón y cancela el pase")
	player.position.z += 3.0
	await frames(80)
	var other = PlayerScene.instantiate()
	other.scale = Vector3.ONE
	other.movement_input = Bot.new()
	other.add_child(other.movement_input)
	other.position = Vector3(item.position.x, 1.6, item.position.z)
	stage.add_child(other)
	await frames(68)
	check(other.is_on_floor() and other.position.y < 0.02 and other.velocity.is_zero_approx(),
		"Otro personaje aterriza sobre el balón suelto sin salir despedido")
	# Al caer encima, el balón puede rodar a un lado: se gira hacia él, como un jugador.
	var to_ball: Vector3 = item.global_position - other.global_position
	to_ball.y = 0.0
	if to_ball.length() > 0.8:
		# Se acerca hasta tenerlo a mano.
		other.global_position += to_ball - to_ball.normalized() * 0.75
		to_ball = to_ball.normalized() * 0.75
	other.rotation.y = atan2(-to_ball.x, -to_ball.z)
	await frames(3)
	other.movement_input.action_pressed.emit(&"function")
	await frames(25)
	check(other.held_object == item, "Otro personaje puede recuperar la posesión")


func _interrupted_flip() -> void:
	var item := await _start_flip(KEY_W)
	await frames(6)
	check(player.is_air_flipping and player.held_object == item, "El jugador gira con el balón")
	player.velocity = Vector3.ZERO
	player.posture.lose(player.max_posture, 1.0)
	await frames(80)
	check(not player.held_object and player.is_on_floor() and not item.freeze, "Interrumpir el giro libera la pelota")
	check(item.position.distance_to(player.position) > 0.7 and item.position.y > 0.1
		and player not in item.get_collision_exceptions() and item not in player.get_collision_exceptions(),
		"El balón sale de debajo del portador incluso si queda inmóvil")


func _corner() -> void:
	fixture(Vector3(0, 2, 0))
	box(Vector3(0.75, 1.5, 0), Vector3(0.2, 3, 6))
	var item := ball(Vector3(0.32, 0.166, 0))
	await frames(90)
	check(player.is_on_floor() and player.position.length() < 0.02, "El balón contra una pared no levanta al jugador")
	check(item.position.y > 0.1 and item.position.x < 0.55 and item.linear_velocity.length() < 1.0,
		"No acumula impulso contra una pared")
	item.queue_free()
	await frames(2)
	check(player.get_collision_exceptions().is_empty(), "Eliminar el balón libera sus contactos")


func _torso() -> void:
	fixture()
	var item := ball(Vector3(0, 1.35, -2))
	item.linear_velocity.z = 8.0
	await frames(17)
	check(item.position.z < -0.5 and item.linear_velocity.z < 0.0, "Un pase todavía rebota contra el torso")
	check(player.position.length() < 0.02, "El pase no arrastra al receptor")


func _roll_over_ball(landing: bool) -> void:
	fixture(Vector3.UP * 5.0 if landing else Vector3.ZERO)
	player.abilities.set_rank(&"acrobatics", 1)
	var item := ball(Vector3(0, 0.166, -0.25 if landing else -1.26))
	await frames(49 if landing else 8)
	if landing:
		tap(KEY_C)
	else:
		key(KEY_C, true)
		key(KEY_SHIFT, true)
		key(KEY_W, true)
		item.linear_velocity.z = 1.5
		item.angular_velocity.x = 1.5 / 0.165
	var rolled := false
	var peak := 0.0
	var platform := 0.0
	var min_y := INF
	for i in 70:
		await physics_frame
		rolled = rolled or player.is_rolling
		peak = maxf(peak, player.velocity.y)
		platform = maxf(platform, player.get_platform_velocity().length())
		min_y = minf(min_y, item.position.y)
	key(KEY_C, false)
	key(KEY_SHIFT, false)
	key(KEY_W, false)
	var label := "Amortiguación" if landing else "Rodada desde reposo"
	check(rolled and player.is_on_floor() and peak < 0.05 and platform < 0.05, label + " sin impulso vertical")
	check(min_y > 0.1 and absf(item.position.x) > 0.65 and item not in player.get_collision_exceptions(),
		label + " desvía la pelota suelta sin atraparla")
