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
	# Los tiempos de cornisa que se miden aquí son los del personaje sin frenar por carga.
	if not baseline:
		p.equipped_climb_time = 1.0
		p.climb_time_per_kg = 0.0
	var bot := ModuleTests.BotInput.new()
	p.movement_input = bot
	p.add_child(bot)
	world.add_child(p)
	root.add_child(world)
	if not baseline:
		p.abilities.set_rank(&"acrobatics", 3)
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
	# El impulso horizontal entra en 0,1 s.
	for frame in 8:
		await physics_frame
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
			# Solo el impulso del bunny hop desliza.
			p.bhop_speed_bonus = 3.0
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
	# C justo antes de tocar el suelo no empieza un giro acelerado: solo agacha.
	for late in [0.08, 0.18, 0.28]:
		world = fixture()
		p = world.get_node("Player")
		for frame in 6:
			await physics_frame
		p.movement_input.move = Vector2.UP
		p.movement_input.held.assign([&"sprint"])
		p.execute_bunny_hop("perfect")
		var pressed := false
		var late_flip := false
		var fastest := 0.0
		for frame in 80:
			await physics_frame
			if not pressed and p.velocity.y < 0.0 and p._time_until_landing(0.6, true) < late:
				pressed = true
				p.movement_input.held.append(&"crouch")
				p.movement_input.action_pressed.emit(&"crouch")
			await process_frame
			late_flip = late_flip or p.is_air_flipping
			if p.active_model_animation.ends_with("_flip"):
				fastest = maxf(fastest, p.anim_speed_scale)
		check(pressed and not late_flip, "C a %.2f s del suelo no inicia un giro" % late)
		check(fastest == 0.0, "Sin giro, no hay animación acelerada (%.2f)" % fastest)
		await dispose(world)
	# Con vuelo suficiente el giro sigue, sin pasar del límite de velocidad.
	world = fixture()
	p = world.get_node("Player")
	for frame in 6:
		await physics_frame
	p.movement_input.move = Vector2.UP
	p.movement_input.held.assign([&"sprint"])
	p.execute_bunny_hop("perfect")
	var early_flip := false
	var flip_speed := 0.0
	var flip_pressed := false
	var flip_air := 0.0
	for frame in 80:
		await physics_frame
		if not flip_pressed and frame == 1:
			flip_air = p._time_until_landing(0.8, true)
			flip_pressed = true
			p.movement_input.held.append(&"crouch")
			p.movement_input.action_pressed.emit(&"crouch")
		await process_frame
		early_flip = early_flip or p.is_air_flipping
		if p.active_model_animation.ends_with("_flip"):
			flip_speed = maxf(flip_speed, p.anim_speed_scale)
	var flip_limit: float = p.animation_player.get_animation("runtime/front_flip").length / p.air_flip_min_time
	check(early_flip and flip_speed <= flip_limit + 0.01, "Con vuelo suficiente gira sin pasar de %.2fx (%.2fx, %.2f s de vuelo)" % [flip_limit, flip_speed, flip_air])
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
		await test_prone_turn()
		await test_prone_crawl()
		await test_forward_from_side()
		await test_prone_inputs()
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

func _joint_position(rig: Skeleton3D, joint: String) -> Vector3:
	return rig.global_transform * rig.get_bone_global_pose(rig.find_bone("mixamorig_" + joint)).origin

func _hip_angle(rig: Skeleton3D) -> float:
	var axis := _joint_position(rig, "RightUpLeg") - _joint_position(rig, "LeftUpLeg")
	return atan2(axis.y, axis.x)

func test_prone_turn() -> void:
	var world := fixture()
	var p = world.get_node("Player")
	var rig: Skeleton3D = p.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	for frame in 6:
		await physics_frame
	_tap_prone(p)
	# Espera a que termine el gesto de tumbarse.
	for frame in 36 + int(p.prone_get_down_duration * 60.0):
		await physics_frame
	var origin: Vector3 = p.position
	# Probar la trayectoria visible, no solo el nombre de la animación final.
	for direction in [-1, 1]:
		var side := "runtime/prone_side_left" if direction < 0 else "runtime/prone_side_right"
		var clips := [side, "runtime/prone_supine", side, "runtime/prone"]
		for step in 4:
			var degrees: int = [90, 180, 90, 0][step] * direction
			var previous := _hip_angle(rig)
			var travel := 0.0
			var lowest := INF
			p.rotation.y = deg_to_rad(degrees)
			for frame in 22:
				await physics_frame
				var angle := _hip_angle(rig)
				travel += absf(angle_difference(previous, angle))
				previous = angle
				for joint in ["LeftHand", "RightHand", "LeftFoot", "RightFoot", "Head"]:
					lowest = minf(lowest, _joint_position(rig, joint).y - p.global_position.y)
			check(p.active_model_animation == clips[step], "Postura tumbada según la mirada: " + str(degrees))
			check(absf(rad_to_deg(travel) - 90.0) < 8.0, "Giro corto sobre el hombro: " + str(rad_to_deg(travel)))
			check(lowest > 0.0, "Las extremidades no atraviesan el piso: " + str(lowest))
	# Invertir a media vuelta debe continuar desde la pose que ya estaba en pantalla.
	p.rotation.y = -PI * 0.5
	for frame in 7:
		await physics_frame
	var halfway := _hip_angle(rig)
	p.rotation.y = 0.0
	await physics_frame
	check(absf(angle_difference(halfway, _hip_angle(rig))) < deg_to_rad(15.0), "Invertir la mirada sin salto de pose")
	for frame in 20:
		await physics_frame
	check(p.position.is_equal_approx(origin) and p.is_prone and absf(_hip_angle(rig)) < deg_to_rad(5.0), "Vuelve boca abajo sin desplazarse")
	p.movement_input.move = Vector2.UP
	for frame in 12:
		await physics_frame
	check(p.active_model_animation == "runtime/prone_crawl", "Puede arrastrarse después de girar")
	_tap_prone(p)
	p.movement_input.move = Vector2.ZERO
	for frame in 18:
		await physics_frame
	check(not p.is_prone, "Puede levantarse después de girar")
	await dispose(world)

func _tap_prone(p: CharacterBody3D) -> void:
	p.movement_input.action_pressed.emit(&"prone")
	p.movement_input.action_released.emit(&"prone")

func test_prone_crawl() -> void:
	var world := fixture()
	var p = world.get_node("Player")
	var rig: Skeleton3D = p.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	for frame in 6:
		await physics_frame
	_tap_prone(p)
	for frame in 30:
		await physics_frame
	check(p.is_prone and not p.movement_input.is_held(&"prone"), "Un toque de Z mantiene la postura")
	var poses := {0: "prone", 90: "prone_side_right", 180: "prone_supine", -90: "prone_side_left"}
	for degrees in poses:
		p.rotation.y = deg_to_rad(degrees)
		for frame in 20:
			await physics_frame
		var rest := "runtime/" + str(poses[degrees])
		var body_axis: Vector3 = p.visuals.global_basis.z
		var roll := _hip_angle(rig)
		for direction in [Vector2.DOWN, Vector2.UP, Vector2.LEFT, Vector2.RIGHT]:
			if abs(degrees) == 90 and direction == Vector2.UP:
				continue  # W cambia el eje y se prueba en test_forward_from_side.
			var start: Vector3 = p.position
			p.movement_input.move = direction
			var min_gap := INF
			var stable := true
			for frame in 48:
				await physics_frame
				stable = stable and absf(angle_difference(roll, _hip_angle(rig))) < deg_to_rad(12.0)
				if degrees == 180:
					for joint in ["Hand", "HandMiddle3", "Foot"]:
						var across := _joint_position(rig, "Left" + joint) - _joint_position(rig, "Right" + joint)
						min_gap = minf(min_gap, across.x)
			var expected: Vector3 = p.global_basis * Vector3(direction.x, 0, direction.y)
			check((p.position - start).dot(expected) > 0.4, "Desplazamiento relativo a la vista en " + rest)
			check(stable and p.visuals.global_basis.z.dot(body_axis) > 0.999 and p.active_model_animation == rest + "_crawl", "Conserva orientación y postura en " + rest)
			if degrees == 180:
				check(min_gap > 0.18, "Manos, dedos y pies separados boca arriba")
			p.movement_input.move = Vector2.ZERO
			# A velocidad plena, la inercia de suelo tarda medio segundo en disiparse.
			for frame in 48:
				await physics_frame
			check(p.get_horizontal_speed() < 0.01 and p.active_model_animation == rest, "Reposo en la misma postura: " + rest)
	# Girar con el mouse mientras se retrocede tampoco obliga a soltar la dirección.
	p.movement_input.move = Vector2.DOWN
	for frame in 20:
		await physics_frame
	p.rotation.y = PI
	for frame in 32:
		await physics_frame
	check(p.active_model_animation == "runtime/prone_supine_crawl" and absf(_hip_angle(rig)) > 2.9, "Puede girar a la espalda en movimiento")
	p.movement_input.move = Vector2.ZERO
	_tap_prone(p)
	for frame in 18:
		await physics_frame
	check(not p.is_prone and not p.is_crouching, "El segundo toque de Z levanta")
	await dispose(world)
	world = fixture()
	p = world.get_node("Player")
	for frame in 6:
		await physics_frame
	_tap_prone(p)
	for frame in 20:
		await physics_frame
	box(world, Vector3(0, 1.1, 0), Vector3(3, 0.2, 3))
	for frame in 2:
		await physics_frame
	_tap_prone(p)
	check(p.is_prone, "Z no permite atravesar un techo bajo")
	await dispose(world)

func test_forward_from_side() -> void:
	for sign_yaw in [-1.0, 1.0]:
		var world := fixture()
		var p = world.get_node("Player")
		var rig: Skeleton3D = p.get_node("visuals/mixamo_base/Armature/Skeleton3D")
		# Ambos sentidos cruzan el límite entre +180 y -180 grados.
		p.rotation.y = deg_to_rad(150.0 * sign_yaw)
		for frame in 10:
			await physics_frame
		_tap_prone(p)
		for frame in 28:
			await physics_frame
		p.rotate_y(PI * 0.5 * sign_yaw)
		for frame in 24:
			await physics_frame
		var side := "runtime/prone_side_left" if sign_yaw < 0.0 else "runtime/prone_side_right"
		check(p.active_model_animation == side, "Comienza tumbado de costado")
		var start: Vector3 = p.position
		var forward: Vector3 = -p.global_basis.z.normalized()
		var previous: Vector3 = -p.visuals.global_basis.z.normalized()
		var turn := 0.0
		var max_step := 0.0
		var lowest := INF
		p.movement_input.move = Vector2.UP
		for frame in 46:
			await physics_frame
			var facing: Vector3 = -p.visuals.global_basis.z.normalized()
			var step := previous.angle_to(facing)
			turn += step
			max_step = maxf(max_step, step)
			previous = facing
			for joint in ["LeftHand", "RightHand", "LeftFoot", "RightFoot", "Head"]:
				lowest = minf(lowest, _joint_position(rig, joint).y - p.global_position.y)
		check(p.active_model_animation == "runtime/prone_crawl" and p.is_prone, "W pasa del costado al arrastre boca abajo")
		check(absf(rad_to_deg(turn) - 90.0) < 2.0 and max_step < deg_to_rad(12.0), "El cuerpo gira sin saltos por el arco corto")
		check(p.global_basis.z.dot(-forward) > 0.999 and previous.dot(forward) > 0.999 and (p.position - start).dot(forward) > 0.4, "Avanza hacia la mirada sin cambiar la cámara")
		check(lowest > 0.0, "La transición mantiene manos, pies y cabeza sobre el suelo")
		p.movement_input.move = Vector2.ZERO
		for frame in 55:
			await physics_frame
		check(p.active_model_animation == "runtime/prone" and p.visuals.global_basis.z.dot(-forward) > 0.999, "Al soltar W descansa boca abajo")
		# Un solo cuadro de W interrumpe el arrastre antes de completar el giro.
		p.rotate_y(-PI * 0.5 * sign_yaw)
		for frame in 28:
			await physics_frame
		var hips := rig.find_bone("mixamorig_Hips")
		var last_pose := rig.get_bone_pose_rotation(hips)
		var peak := 0.0
		for frame in 44:
			p.movement_input.move = Vector2.UP if frame == 0 else Vector2.ZERO
			await physics_frame
			var pose := rig.get_bone_pose_rotation(hips)
			peak = maxf(peak, last_pose.angle_to(pose))
			last_pose = pose
		check(peak < deg_to_rad(15.0) and p.active_model_animation == "runtime/prone", "Un toque de W termina el giro sin saltos")
		await dispose(world)

func test_prone_inputs() -> void:
	for mode in ["z_first", "jump_first", "air"]:
		var world := fixture(Vector3(0, 1.5, 0) if mode == "air" else Vector3(0, 0.01, 0))
		var p = world.get_node("Player")
		var input = p.movement_input
		for frame in 6:
			await physics_frame
		if mode == "jump_first":
			input.held.assign([&"jump"])
			input.action_pressed.emit(&"jump")
		_tap_prone(p)
		if mode == "z_first":
			input.action_pressed.emit(&"jump")
		input.held.clear()
		check(p.is_diving, "Se conserva la zambullida: " + mode)
		for frame in 115:
			await physics_frame
		check(p.is_prone and not p.is_diving and p.is_on_floor(), "Permanece tumbado al aterrizar: " + mode)
		_tap_prone(p)
		check(not p.is_prone and not p.is_diving, "Z levanta tras la zambullida: " + mode)
		await dispose(world)
