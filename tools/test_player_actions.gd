extends SceneTree
## Escenarios aislados de física real. --baseline=<script> permite comparar una
## captura local previa; sin ese argumento siempre prueba el controlador actual.

const ModuleTests = preload("res://tools/test_player_modules.gd")
var failures := 0
var checks := 0
var baseline: Script

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--baseline="):
			baseline = load(argument.trim_prefix("--baseline=")) as Script
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func box(parent: Node3D, position: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	body.position = position
	parent.add_child(body)
	return body

func fixture(position := Vector3(0, 0.01, 0)) -> Node3D:
	var world := Node3D.new()
	box(world, Vector3(0, -0.5, 0), Vector3(100, 1, 100))
	var p = preload("res://scenes/player.tscn").instantiate()
	if baseline:
		p.set_script(baseline)
	# La referencia inicial no separaba el recurso mutable de colisión entre instancias.
	p.get_node("CollisionShape3D").shape = p.get_node("CollisionShape3D").shape.duplicate()
	p.scale = Vector3.ONE
	p.position = position
	var bot := ModuleTests.BotInput.new()
	p.movement_input = bot
	p.add_child(bot)
	world.add_child(p)
	root.add_child(world)
	return world

func sample(scenario: String, frame: int, p: CharacterBody3D) -> void:
	print("ACTION ", scenario, " ", frame, " ", p.position, " ", p.velocity, " ", p.stamina, " ", p.bhop_chain_count, " ", p.bhop_speed_bonus, " ", p.active_model_animation, " ", p.anim_speed_scale, " ", p.visuals.rotation, " ", p.animation_player.current_animation_position, " ", p.player_camera.fov, " ", p.camera_mount.position)

func dispose(world: Node3D) -> void:
	world.queue_free()
	await process_frame
	await physics_frame

func _run() -> void:
	var world := fixture()
	var p = world.get_node("Player")
	for frame in 6:
		await physics_frame
	p.stamina = 7.0
	p.jump_charge = 1.0
	p.is_charging = true
	p.release_jump_charge()
	check(is_equal_approx(p.velocity.y, 3.5) and is_zero_approx(p.stamina), "Carga parcial ajusta fuerza y costo al saldo")
	for frame in 80:
		await process_frame
		sample("partial_jump", frame, p)
	await dispose(world)
	world = fixture()
	p = world.get_node("Player")
	for frame in 6:
		await physics_frame
	p.movement_input.move = Vector2.UP
	p.movement_input.held.assign([&"sprint", &"move_forward"])
	for hop in 10:
		p.execute_bunny_hop("perfect")
	check(p.bhop_chain_count == 10 and is_equal_approx(p.get_horizontal_speed(), p.bhop_max_speed), "Bhop hacia adelante respeta velocidad máxima")
	p.movement_input.move = Vector2.DOWN
	p.execute_bunny_hop("good")
	check(is_zero_approx(p.bhop_speed_bonus), "Bhop hacia atrás elimina bonus")
	await dispose(world)
	world = fixture()
	p = world.get_node("Player")
	for frame in 6:
		await physics_frame
	p.movement_input.move = Vector2.UP
	p.movement_input.held.assign([&"sprint", &"move_forward"])
	var saw_slide := false
	for frame in 120:
		if frame == 40:
			p.movement_input.held.assign([&"crouch"])
			p.movement_input.move = Vector2.ZERO
			p.movement_input.action_pressed.emit(&"crouch")
		if frame == 45:
			p.movement_input.held.clear()
			p.movement_input.action_released.emit(&"crouch")
		await process_frame
		saw_slide = saw_slide or p.is_sliding
		sample("slide", frame, p)
	check(saw_slide and not p.is_sliding and not p.is_crouching, "Slide conserva impulso y libera postura al terminar")
	await dispose(world)
	world = fixture()
	p = world.get_node("Player")
	for frame in 6:
		await physics_frame
	var saw_diagonal := false
	for frame in 220:
		if frame == 0:
			p.movement_input.move = Vector2(-1, -1).normalized()
		if frame == 40:
			p.movement_input.held.assign([&"sprint"])
		if frame == 80:
			p.movement_input.move = Vector2(1, -1).normalized()
		if frame == 120:
			p.movement_input.move = Vector2(1, 1).normalized()
		if frame == 150:
			p.movement_input.move = Vector2.ZERO
			p.movement_input.held.clear()
		await process_frame
		saw_diagonal = saw_diagonal or "diagonal" in p.active_model_animation
		sample("gait_phase", frame, p)
	check(saw_diagonal and p.get_horizontal_speed() < 0.1, "Ciclos diagonales y frenado hasta reposo")
	await dispose(world)
	for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		world = fixture()
		p = world.get_node("Player")
		for frame in 6:
			await physics_frame
		p.movement_input.move = direction
		p.movement_input.held.assign([&"sprint"])
		p.execute_bunny_hop("perfect")
		var saw_flip := false
		for frame in 80:
			if frame == 2:
				p.movement_input.held.append(&"crouch")
				p.movement_input.action_pressed.emit(&"crouch")
			await process_frame
			saw_flip = saw_flip or p.is_air_flipping
			sample("flip_" + str(direction), frame, p)
		check(saw_flip and not p.is_air_flipping, "Giro aéreo inicia y termina " + str(direction))
		await dispose(world)
	world = fixture()
	p = world.get_node("Player")
	for frame in 6:
		await physics_frame
	p.movement_input.held.assign([&"jump", &"prone"])
	p.movement_input.action_pressed.emit(&"jump")
	check(p.is_diving and is_equal_approx(p.velocity.y, p.dive_upward_force), "Combo inicia zambullida")
	p.movement_input.held.clear()
	for frame in 100:
		await process_frame
		sample("dive", frame, p)
	check(not p.is_diving and p.is_prone and p.get_horizontal_speed() <= p.prone_speed, "Zambullida termina tumbado sin impulso residual")
	p.movement_input.action_pressed.emit(&"jump")
	check(not p.is_prone and not p.is_charging and p.velocity.y <= 0.0, "Espacio levanta tras zambullida sin saltar")
	await dispose(world)
	for roll in [false, true]:
		world = fixture(Vector3(0, 8, 0))
		p = world.get_node("Player")
		p.velocity.y = -10.0
		var pressed := false
		var saw_recovery := false
		var saw_roll := false
		for frame in 120:
			if roll and not pressed and p._time_until_landing(p.landing_roll_window) <= p.landing_roll_window:
				p.movement_input.action_pressed.emit(&"crouch")
				pressed = true
			await process_frame
			saw_recovery = saw_recovery or p.is_hard_landing
			saw_roll = saw_roll or p.is_rolling
			sample("landing_roll" if roll else "hard_landing", frame, p)
		check(saw_roll if roll else saw_recovery, "Caída resuelve rodada/recuperación: " + str(roll))
		check(not saw_recovery if roll else not saw_roll, "Prioridad exclusiva de aterrizaje")
		check(p.is_on_floor() and not p.is_hard_landing, "Contacto y recuperación completados")
		await dispose(world)
	for straight_up in [false, true]:
		world = fixture(Vector3(0, 2, 0))
		p = world.get_node("Player")
		box(world, Vector3(0, 2.5, -1.6), Vector3(4, 5, 2))
		for frame in 2:
			await physics_frame
		p.movement_input.move = Vector2.UP if straight_up else Vector2.ZERO
		p.movement_input.action_pressed.emit(&"jump")
		for frame in 60:
			await process_frame
			if frame == 2:
				check(p.velocity.y > 0.0 and p.stamina < p.max_stamina, "Impulso de pared y costo: " + str(straight_up))
				check(p.active_model_animation == ("runtime/wall_jump_up" if straight_up else "runtime/wall_jump_front"), "Clip de salto de pared")
				check(not p._try_wall_jump(), "No repetir impulso de la misma cara")
			sample("wall_up" if straight_up else "wall_away", frame, p)
		await dispose(world)
	for mode in ["climb", "drop", "blocked"]:
		world = fixture(Vector3(0, 1.12, 0))
		p = world.get_node("Player")
		box(world, Vector3(0, 1.5, -1.7), Vector3(4, 3, 2))
		if mode == "blocked":
			box(world, Vector3(0, 4.5, -1.7), Vector3(4, 0.2, 2))
		for frame in 2:
			await physics_frame
		p.movement_input.action_pressed.emit(&"use")
		var saw_hanging := false
		var saw_climbing := false
		for frame in 120:
			if frame == 12:
				p.movement_input.action_pressed.emit(&"move_back" if mode == "drop" else &"use")
			await process_frame
			saw_hanging = saw_hanging or p.is_ledge_hanging
			saw_climbing = saw_climbing or p.is_ledge_climbing
			sample("ledge_" + mode, frame, p)
		check(saw_hanging, "Cornisa acepta agarre: " + mode)
		if mode == "climb":
			check(saw_climbing and not p.is_ledge_hanging and p.is_on_floor() and p.position.y > 2.9, "Subida termina sobre cornisa")
		elif mode == "drop":
			check(not p.is_ledge_hanging and not saw_climbing and p.position.y < 0.1, "Liberación devuelve gravedad")
		else:
			check(p.is_ledge_hanging and not saw_climbing, "Obstáculo bloquea subida sin perder agarre")
		await dispose(world)
	world = fixture(Vector3(0, 0.2, 0))
	p = world.get_node("Player")
	box(world, Vector3(0, 0.4, -1.7), Vector3(4, 0.8, 2))
	for frame in 2:
		await physics_frame
	p.movement_input.action_pressed.emit(&"use")
	var saw_low_climb := false
	for frame in 90:
		await process_frame
		saw_low_climb = saw_low_climb or p.is_ledge_climbing
		sample("low_ledge", frame, p)
	check(saw_low_climb and p.is_on_floor() and p.position.y > 0.7, "Subida directa de escalón bajo")
	await dispose(world)
	if not baseline:
		await test_ledge_shimmy()
	print("Pruebas de acciones. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)

func test_ledge_shimmy() -> void:
	for mode in ["edge", "gap", "obstacle", "height", "seam"]:
		var world := fixture(Vector3(0, 1.12, 0))
		var p = world.get_node("Player")
		box(world, Vector3(0, 1.5, -1.7), Vector3(3, 3, 2))
		if mode == "obstacle":
			box(world, Vector3(1.2, 1.5, -0.2), Vector3(0.2, 3, 0.5))
		if mode == "height":
			box(world, Vector3(3.0, 1.35, -1.7), Vector3(3.0, 2.7, 2.0))
		if mode in ["gap", "seam"]:
			var x := 3.0 if mode == "seam" else 3.18
			box(world, Vector3(x, 1.5, -1.7), Vector3(3, 3, 2))
			world.rotation.y = deg_to_rad(37.0)
		for frame in 2:
			await physics_frame
		p.movement_input.action_pressed.emit(&"use")
		p.movement_input.move = Vector2.RIGHT
		for frame in 10:
			await physics_frame
		check(p.is_ledge_hanging and absf(p.position.x) < 0.001 and p.active_model_animation == "runtime/ledge_grab", "Termina el enganche antes de avanzar")
		var start: Vector3 = p.position
		for frame in 45:
			await physics_frame
		check(p.position.x > 0.25 and p.active_model_animation == "runtime/ledge_shimmy_right", "D avanza con la mano derecha")
		p.movement_input.move = Vector2.ZERO
		var stopped: Vector3 = p.position
		for frame in 12:
			await physics_frame
		check(p.position.is_equal_approx(stopped) and p.active_model_animation == "runtime/ledge_hang", "Soltar dirección mantiene el agarre")
		p.movement_input.move = Vector2.RIGHT
		for frame in 150:
			await physics_frame
		check(p.is_ledge_hanging and absf(p.position.z - start.z) < 0.001 and absf(p.position.y - start.y) < 0.001, "Conserva altura y distancia al muro: " + mode)
		if mode == "seam":
			var target_x: float = p.position.x
			check(target_x > 1.8, "Cruza una junta sin hueco en una pared girada")
			p.movement_input.action_pressed.emit(&"use")
			await physics_frame
			p.movement_input.move = Vector2.ZERO
			for frame in 84:
				await physics_frame
			check(p.is_on_floor() and p.position.y > 2.9 and absf(p.position.x - target_x) < 0.01, "Sube al nuevo bloque en la posición alcanzada")
		else:
			var limit := 0.60 if mode == "obstacle" else 1.09
			check(absf(p.position.x - limit) < 0.03 and p.active_model_animation == "runtime/ledge_hang", "Se detiene sin perder el agarre: " + mode)
			p.movement_input.move = Vector2.LEFT
			for frame in 20:
				await physics_frame
			check(p.position.x < limit - 0.15 and p.active_model_animation == "runtime/ledge_shimmy_left", "A permite retroceder desde el límite")
			var left_x: float = p.position.x
			p.movement_input.move = Vector2.RIGHT
			for frame in 6:
				await physics_frame
			check(p.position.x > left_x and p.active_model_animation == "runtime/ledge_shimmy_right", "Invierte el movimiento sin soltar la cornisa")
			p.movement_input.action_pressed.emit(&"move_back")
			p.movement_input.move = Vector2.ZERO
			for frame in 8:
				await physics_frame
			check(not p.is_ledge_hanging and p.velocity.y < 0.0, "S suelta la cornisa en movimiento")
		await dispose(world)
