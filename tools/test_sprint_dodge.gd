extends "res://tools/test_player_actions.gd"
## godot --headless --fixed-fps 60 --script tools/test_sprint_dodge.gd
## Shift + W + toque de Espacio: esquiva hacia delante que enlaza con el bunny hop.
## También, que nadie quede de pie en el aire junto a una orilla.


func _run() -> void:
	await _chain(false)
	await _chain(true)
	await _repeat()
	await _still_jumps()
	await _sides()
	await _edge()
	await _gaps()
	print("Esquiva y sprint. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _start(held: Array[StringName], position := Vector3(0, 0.01, 0)) -> Node3D:
	var world := fixture(position)
	var p = world.get_node("Player")
	for frame in 6:
		await physics_frame
	p.movement_input.move = Vector2.UP
	p.movement_input.held.assign(held)
	for frame in 50:
		await physics_frame
	return world


func _press(p, down: bool) -> void:
	if down:
		p.movement_input.held.append(&"jump")
		p.movement_input.action_pressed.emit(&"jump")
	else:
		p.movement_input.held.erase(&"jump")
		p.movement_input.released.append(&"jump")
		p.movement_input.action_released.emit(&"jump")


func _step(p) -> void:
	await physics_frame
	await process_frame
	p.movement_input.released.clear()


func _tap(p) -> void:
	_press(p, true)
	for frame in 3:
		await _step(p)
	_press(p, false)
	await _step(p)


## Esquivar y saltar a tiempo: justo al aterrizar o un poco antes.
func _chain(early: bool) -> void:
	var world := await _start([&"sprint", &"move_forward"])
	var p = world.get_node("Player")
	var stamina: float = p.stamina
	await _tap(p)
	check(p.is_dodging and p.active_model_animation == "runtime/dodge_forward", "Shift + W + toque esquiva hacia delante")
	check(is_equal_approx(stamina - p.stamina, p.action_cost(p.dodge_stamina_cost, &"dodge")), "Cuesta una esquiva")
	var slowest := INF
	while p.is_dodging and not (early and p.dash_timer <= 0.08):
		await _step(p)
		slowest = minf(slowest, p.get_horizontal_speed())
	check(slowest > p.speed_run + p.sprint_dodge_boost - 0.6, "La esquiva no frena el sprint (%.2f m/s)" % slowest)
	await _tap(p)
	for frame in 12:
		await _step(p)
	check(p.bhop_chain_count == 2 and not p.is_dodging, "El toque %s enlaza con el bunny hop" % ("anticipado" if early else "al aterrizar"))
	check(p.active_model_animation == "runtime/sprint", "Sigue en la animación de sprint")
	check(p.get_horizontal_speed() >= p.speed_run + p.sprint_dodge_boost + 0.9, "Acelera desde la esquiva (%.2f m/s)" % p.get_horizontal_speed())
	await dispose(world)


## De lado y en carrera sale el salto abierto; desde parado, la esquiva corta.
func _sides() -> void:
	for running in [false, true]:
		for side in [Vector2.LEFT, Vector2.RIGHT]:
			var world := fixture(Vector3(0, 0.01, 0))
			var p = world.get_node("Player")
			for frame in 6:
				await physics_frame
			if running:
				p.movement_input.held.assign([&"sprint"])
			p.movement_input.move = side
			for frame in (40 if running else 1):
				await physics_frame
			await _tap(p)
			var clip := "runtime/dodge_%s%s" % ["run_" if running else "", "left" if side.x < 0.0 else "right"]
			check(p.is_dodging and p.active_model_animation == clip, "Esquiva lateral con %s (%s)" % [clip, p.active_model_animation])
			await dispose(world)


## Repetir la esquiva no acumula velocidad: para eso está el timing.
func _repeat() -> void:
	var world := await _start([&"sprint", &"move_forward"])
	var p = world.get_node("Player")
	var dodges := 0
	for i in 4:
		p.stamina = p.max_stamina
		await _tap(p)
		dodges += int(p.is_dodging)
		while p.is_dodging:
			await _step(p)
		# Dejar pasar la ventana del bunny hop.
		for frame in 16:
			await _step(p)
	check(dodges == 4, "Fuera de tiempo, cada toque es una esquiva (%d de 4)" % dodges)
	check(p.bhop_speed_bonus <= p.sprint_dodge_boost, "Repetirla no acumula velocidad (+%.2f)" % p.bhop_speed_bonus)
	await dispose(world)


func _still_jumps() -> void:
	var world := await _start([&"move_forward"])
	var p = world.get_node("Player")
	await _tap(p)
	check(not p.is_dashing and not p.is_on_floor(), "Sin Shift, W + toque sigue siendo un salto")
	await dispose(world)
	world = await _start([&"sprint", &"move_forward"])
	p = world.get_node("Player")
	_press(p, true)
	for frame in 15:
		await _step(p)
	_press(p, false)
	await _step(p)
	check(not p.is_dashing and p.velocity.y > p.jump_base_force, "Mantener Espacio sigue siendo un salto cargado")
	await dispose(world)
	world = await _start([&"sprint", &"move_forward"])
	p = world.get_node("Player")
	box(world, Vector3(-0.9, 2, -10), Vector3(0.4, 4, 40))
	for frame in 3:
		await physics_frame
	await _tap(p)
	check(not p.is_dashing and not p.is_on_floor(), "Junto a un muro sigue siendo el salto de la carrera por la pared")
	await dispose(world)


## Quieto en una orilla con los dos pies fuera, el personaje cae.
func _edge() -> void:
	for past: float in [0.2, 0.3, 0.4]:
		for turn in 4:
			var world := fixture(Vector3(0, 3.01, -past))
			box(world, Vector3(0, 1.5, 2), Vector3(4, 3, 4))
			var p = world.get_node("Player")
			p.rotation.y = turn * PI / 2.0 + PI / 4.0
			for frame in 60:
				await physics_frame
			check(p.global_position.y < 2.5, "No se queda en el aire a %.1f m de la orilla, giro %d" % [past, turn])
			await dispose(world)


## Entre una plataforma y otra más alta: el cilindro no cabe, pero la persona sí.
## Si tampoco cabe la persona, vuelve a la orilla. Nunca se queda flotando.
func _gaps() -> void:
	for gap: float in [1.0, 0.7, 0.4]:
		for turn in 4:
			var world := fixture(Vector3(gap * 0.5, 1.02, 0))
			box(world, Vector3(-2, 0.5, 0), Vector3(4, 1, 5))
			box(world, Vector3(gap + 1.0, 1.0, 0), Vector3(2, 2, 5))
			var p = world.get_node("Player")
			p.rotation.y = turn * PI / 2.0 + PI / 4.0
			for frame in 90:
				await physics_frame
			var where := "hueco de %.1f m, giro %d" % [gap, turn]
			if gap > 0.5:
				check(p.global_position.y < 0.1, "Cae por el %s (y=%.2f)" % [where, p.global_position.y])
			else:
				check(p._foot_ik.supported.has(true), "Vuelve a pisar la orilla, %s" % where)
			# Sale caminando por el extremo del hueco y recupera su ancho.
			if gap > 0.5:
				p.rotation.y = 0.0
				p.movement_input.move = Vector2.UP
				for frame in 150:
					await physics_frame
				check(absf(p.global_position.z) > 3.2, "Sale andando del %s" % where)
			check(is_equal_approx(p.collision_shape.shape.radius, 0.5), "Recupera su ancho, %s" % where)
			await dispose(world)
