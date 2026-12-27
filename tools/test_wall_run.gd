extends SceneTree
## godot --headless --fixed-fps 60 --script tools/test_wall_run.gd

var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func wait_frames(n: int) -> void:
	for i in n:
		await process_frame

func tap(code: Key) -> void:
	key(code, true)
	key(code, false)

func _run() -> void:
	# Entrada real, desde las marcas turquesa de la escena de F5.
	for side in [1, -1]:
		var scene := preload("res://scenes/movement_test.tscn").instantiate()
		root.add_child(scene)
		var p = scene.get_node("Player")
		var hud = p.get_node("BhopDebugger")
		var line := "WallRunLeftLine" if side == 1 else "WallRunRightLine"
		p.position.x = scene.get_node("Map/" + line).position.x
		await wait_frames(6)
		tap(KEY_F3)
		key(KEY_SHIFT, true)
		key(KEY_W, true)
		await wait_frames(78)
		check(p.is_on_floor() and not p.is_wall_running, "No se activa en el suelo")
		key(KEY_SPACE, true)
		await wait_frames(4)
		key(KEY_SPACE, false)
		await process_frame
		var before: float = p.stamina
		var clip := "wall_run_right" if side == 1 else "wall_run_left"
		var period := roundi(p.wall_run_step_time * Engine.physics_ticks_per_second)
		await wait_frames(period - 3)
		check(p.is_wall_running and p.active_model_animation == "runtime/" + clip, "Primer apoyo " + clip)
		check((5.4 - p.player_camera.global_position.x) * side > 0.2, "La cámara queda fuera del muro")
		check(is_equal_approx(p.stamina, before - p.wall_run_step_cost), "Costo inicial")
		check(hud.visible and hud.timing_label.text.contains("ESPACIO"), "Ventana de apoyo en F3")
		check(p.get_wall_run_timing() == "perfect", "Perfecto anticipado")
		var phase: float = p.animation_player.current_animation_position
		# Dos pulsaciones en la misma ventana pagan y ejecutan solo un paso.
		tap(KEY_SPACE)
		tap(KEY_SPACE)
		await wait_frames(3)
		check(p.wall_run_debug().queued and is_equal_approx(p.stamina, before - p.wall_run_step_cost), "Reservado sin cobro anticipado")
		await process_frame
		check(p.wall_run_debug().steps == 2 and p.wall_run_debug().last == "perfect", "Segundo apoyo perfecto")
		check(is_equal_approx(-p.velocity.z, 7.5), "Aceleración perfecta")
		check(is_equal_approx(p.stamina, before - 2.0 * p.wall_run_step_cost), "Sin doble cobro")
		check(p.bhop_chain_count == 0 and p.bhop_speed_bonus == 0.0, "La cadena no duplica el bonus del suelo")
		await wait_frames(10)
		check(absf(p.animation_player.current_animation_position - phase) > 0.05, "Avanza el ciclo de pies")
		if side == 1:
			var height: float = p.position.y
			# Cada apoyo perfecto suma 1,5 m/s hasta el tope del bunny hop.
			for expected in [9.0, minf(10.5, p.bhop_max_speed)]:
				await wait_frames(period - 11)
				tap(KEY_SPACE)
				await wait_frames(11)
				check(p.is_wall_running and is_equal_approx(-p.velocity.z, expected), "Aceleración hasta el tope")
				check(absf(p.position.y - height) < 0.01, "Los pasos no escalan la pared")
			await wait_frames(22)
			check(not p.is_wall_running and p.position.z < -7.0, "Fin físico del muro")
			await wait_frames(22)
			check(p.is_on_floor(), "Recupera el suelo")
		else:
			# Toque tardío, aún dentro de la ventana buena.
			await wait_frames(period - 11 + 10)
			check(p.get_wall_run_timing() == "good", "Acepta tocar tras el apoyo")
			tap(KEY_SPACE)
			await process_frame
			check(p.wall_run_debug().last == "good" and is_equal_approx(-p.velocity.z, 8.5), "El toque bueno añade menos impulso")
			var balance: float = p.stamina
			key(KEY_D, true)
			tap(KEY_SPACE)
			await process_frame
			key(KEY_D, false)
			check(not p.is_wall_running and p.velocity.x > 5.0 and p.velocity.y > 4.0 and p.velocity.z < 0.0, "Salto hacia fuera con inercia")
			check(is_equal_approx(p.stamina, balance - p.jump_stamina_cost), "Salto sin doble cobro")
		key(KEY_W, false)
		key(KEY_SHIFT, false)
		scene.queue_free()
		await process_frame

	for mode in ["sin sprint", "sin avance", "lento", "agotado", "caída", "frontal", "móvil", "rampa", "sin pared", "soltar", "agacharse", "alejarse", "fin", "gasto", "obstáculo", "oblicuo", "mantener", "anticipado"]:
		await test_surface(mode)
	await test_stats()
	print("Wall run · %d comprobaciones · %d fallos" % [checks, failures])
	quit(1 if failures else 0)

func box(parent: Node3D, body: PhysicsBody3D, pos: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	body.position = pos
	parent.add_child(body)

func test_surface(mode: String) -> void:
	var world := Node3D.new()
	var wall := AnimatableBody3D.new() if mode == "móvil" else StaticBody3D.new()
	box(world, wall, Vector3(1.1, 2, 0), Vector3(1, 8, 20))
	match mode:
		"frontal":
			wall.position = Vector3(0, 2, -1.1)
			wall.rotation.y = PI * 0.5
		"rampa": wall.rotation.z = 0.4
		"sin pared": wall.position.x = 3.0
		"obstáculo": box(world, StaticBody3D.new(), Vector3(0, 2, -2), Vector3(6, 6, 1))
	var p = preload("res://scenes/player.tscn").instantiate()
	p.scale = Vector3.ONE
	p.position = Vector3(0, 1.0, 0)
	p.velocity = Vector3(0, 0.5, -5.0)
	if mode == "lento": p.velocity.z = -2.0
	if mode == "caída": p.velocity.y = -6.0
	if mode == "oblicuo": p.rotation.y = -0.35
	world.add_child(p)
	root.add_child(world)
	p.abilities.set_rank(&"acrobatics", 4)
	if mode in ["agotado", "gasto"]:
		p._spend_stamina(p.stamina if mode == "agotado" else p.stamina - p.wall_run_step_cost - 0.41)
	if mode != "sin sprint": key(KEY_SHIFT, true)
	if mode != "sin avance": key(KEY_W, true)
	await process_frame
	if mode in ["soltar", "agacharse", "alejarse", "fin", "gasto", "obstáculo", "oblicuo", "mantener", "anticipado"]:
		check(p.is_wall_running, "Entrada antes de " + mode)
		match mode:
			"soltar": key(KEY_SHIFT, false)
			"agacharse": key(KEY_C, true)
			"alejarse": key(KEY_A, true)
			"fin": wall.position.x = 4.0
			"obstáculo": await wait_frames(14)
			"gasto":
				await wait_frames(20)
				tap(KEY_SPACE)
				await wait_frames(4)
			"mantener", "anticipado":
				key(KEY_SPACE, true)
				if mode == "anticipado": key(KEY_SPACE, false)
				await wait_frames(38)
				key(KEY_SPACE, false)
				check(is_equal_approx(p.stamina, p.max_stamina - p.wall_run_step_cost), "Mantener o anticiparse demasiado no encadena")
			"oblicuo":
				check((-p.visuals.global_basis.z).dot(Vector3.FORWARD) > 0.99, "El torso sigue el muro")
				p.rotation.y = -PI * 0.5
		await process_frame
		check(not p.is_wall_running, "Se interrumpe al " + mode)
		if mode == "soltar":
			key(KEY_SHIFT, true)
			await wait_frames(4)
			check(not p.is_wall_running, "No reinicia en la misma cara")
		if mode == "gasto":
			check(p.stamina >= 0.0 and p.stamina < 0.42, "Sin sobregiro ni recarga en carrera")
	else:
		check(not p.is_wall_running, "Rechazo de entrada " + mode)
		check(p.stamina == (0.0 if mode == "agotado" else p.max_stamina), "Sin gasto al fallar " + mode)
	for code in [KEY_SHIFT, KEY_W, KEY_C, KEY_A]:
		key(code, false)
	world.queue_free()
	await process_frame


func test_stats() -> void:
	var world := Node3D.new()
	box(world, StaticBody3D.new(), Vector3(1.1, 2, 0), Vector3(1, 8, 20))
	var p = preload("res://scenes/player.tscn").instantiate()
	p.scale = Vector3.ONE
	p.position.y = 1.0
	p.velocity = Vector3(0, 0.5, -5.0)
	p.profile = CharacterProfile.new()
	p.profile.attribute_levels = {&"parkour": 60.0, &"agilidad": 50.0}
	world.add_child(p)
	root.add_child(world)
	p.abilities.set_rank(&"acrobatics", 4)
	key(KEY_SHIFT, true)
	key(KEY_W, true)
	await process_frame
	var cost: float = p.action_cost(p.wall_run_step_cost, &"wall_run")
	check(p.is_wall_running and cost < p.wall_run_step_cost, "Parkour y agilidad reducen el costo")
	check(is_equal_approx(p.stamina, p.max_stamina - cost), "Costo modificado por atributos")
	p.posture.lose(p.posture.current, 1.0)
	await process_frame
	check(not p.is_wall_running, "Perder el equilibrio interrumpe la carrera")
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	world.queue_free()
	await process_frame
