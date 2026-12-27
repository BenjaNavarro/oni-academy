extends SceneTree
## godot --headless --fixed-fps 60 --script tools/test_object_carry.gd
const Ball = preload("res://scenes/arena_ball.tscn")
const BALL_LAYER := preload("res://scripts/arena_ball.gd").LAYER
const PlayerScene = preload("res://scenes/player.tscn")
const Bot = preload("res://tools/test_player_modules.gd").BotInput
const Keys = preload("res://scripts/bots/bot_input.gd")
var failures := 0
var checks := 0
var stage: Node3D
var player


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


## Recoge el equipo que el mapa de movimiento deja en el suelo.
func gear_up() -> void:
	for item in get_nodes_in_group(&"inventory_items"):
		if preload("res://scripts/inventory/item_catalog.gd").is_equipment(item.item_id):
			player.pick_up(item)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func tap(code: Key) -> void:
	key(code, true)
	key(code, false)
	# Las pruebas de armas miden el arma ya en la mano: el gesto de sacarla y
	# guardarla se prueba aparte (test_weapons.gd, _draw_animation).
	if code in [KEY_0, KEY_1, KEY_2, KEY_3, KEY_4] and is_instance_valid(player) and player.is_inside_tree():
		player._weapons.finish_switch()


func mouse(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func aim(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func box(pos: Vector3, size: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	wall.add_child(collider)
	wall.position = pos
	stage.add_child(wall)
	return wall


func fixture(pos := Vector3.ZERO) -> void:
	if stage:
		stage.free()
	stage = Node3D.new()
	box(Vector3(0, -0.5, 0), Vector3(90, 1, 90))
	player = PlayerScene.instantiate()
	player.scale = Vector3.ONE
	player.position = pos
	stage.add_child(player)
	root.add_child(stage)


func ball(pos := Vector3(0, 0.17, -1.0)) -> RigidBody3D:
	var item := Ball.instantiate() as RigidBody3D
	item.position = pos
	stage.add_child(item)
	return item


func _run() -> void:
	stage = preload("res://scenes/movement_test.tscn").instantiate()
	root.add_child(stage)
	player = stage.get_node("Player")
	var item := stage.get_node("ThrowPractice/Ball") as RigidBody3D
	await frames(8)
	check(player._carry.candidate == item, "F5 ofrece el balón al aparecer")
	tap(KEY_F)
	await frames(22)
	check(player.held_object == item and item.position.y > 1.0, "F levanta el balón en el mapa real")
	await frames(8)
	check(player._carry._pose.active and player._carry._pose.influence > 0.95, "Pose de transporte")
	key(KEY_G, true)
	await frames(49)
	check(player.held_object == item and player._carry.charge == 1.0, "Cargar no arroja antes de soltar")
	mouse(true)
	mouse(false)
	await frames(1)
	check(player.held_object == item, "Solo suelta el botón que empezó la carga")
	key(KEY_G, false)
	await _await_pass()
	check(player.held_object == null and item.linear_velocity.z < -16, "G cargada lanza hacia adelante")
	check(player.stamina < player.max_stamina, "La carga consume estamina")
	check(item.gravity_scale == 1 and item.collision_layer == BALL_LAYER and not item.lock_rotation, "Restaura el cuerpo")
	await frames(18)
	check(player not in item.get_collision_exceptions(), "El balón vuelve a chocar con su portador")
	check(not player._carry._pose.active, "Vuelve a la locomoción normal")
	player.position.x += 1.50
	await frames(2)
	tap(KEY_F)
	await frames(20)
	var cube := stage.get_node("ThrowPractice/SmallBox") as RigidBody3D
	check(player.held_object == cube, "Se pueden recoger las cajas existentes")
	tap(KEY_Q)
	await frames(24)
	check(player.held_object == cube and absf(player.to_local(cube.global_position).x) < 0.10, "Q mantiene la caja centrada")
	mouse(true)
	mouse(false)
	await frames(2)
	check(player.held_object == cube, "Clic reservado al balón")
	tap(KEY_G)
	await frames(2)
	check(not player.held_object and cube.linear_velocity.z < -4.5, "Toque de G arroja una caja")
	await _test_ball_arm()
	await _test_ball_handoff()
	await _test_throw()
	await _test_click()
	await _test_pickup()
	await _test_ledge()
	await _test_lifecycle()
	await _test_jump_over()
	await _test_turns()
	await _test_gestures()
	stage.free()
	await process_frame
	print("Agarre y lanzamiento. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


## Esperar el instante de salida para comprobar velocidades sin contar el
## recorrido del brazo como vuelo ni regalarle potencia a un toque corto.
func _await_pass() -> void:
	for i in 13:
		await physics_frame
		if not player.held_object:
			return
	check(false, "El pase debe salir en un máximo de 0,2 s")


func _test_ball_arm() -> void:
	fixture()
	var item := ball()
	var rig := player.get_node("visuals/mixamo_base/Armature/Skeleton3D") as Skeleton3D
	var right := rig.find_bone("mixamorig_RightHand")
	var left := rig.find_bone("mixamorig_LeftHand")
	var shoulder := rig.find_bone("mixamorig_RightArm")
	var grip: Array[float] = []
	var free_hand: Array[float] = []
	var measure := func():
		if player.held_object == item:
			grip.append(rig.to_global(rig.get_bone_global_pose(right).origin).distance_to(item.position))
			free_hand.append(rig.to_global(rig.get_bone_global_pose(left).origin).distance_to(item.position))
	await frames(6)
	tap(KEY_F)
	await frames(24)
	var tucked := item.position
	var arm := rig.to_global(rig.get_bone_global_pose(shoulder).origin)
	# Al recoger da un paso hacia el balón: la profundidad se mide desde el cuerpo.
	check(tucked.x > arm.x and tucked.y < arm.y - 0.12 and absf(tucked.z - player.global_position.z) < 0.26,
		"F recoge el balón debajo del brazo derecho")
	rig.skeleton_updated.connect(measure)
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	await frames(40)
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	await frames(24)
	check(not grip.is_empty() and grip.max() < 0.26 and free_hand.min() > 0.31,
		"Solo la mano derecha sujeta el balón al correr")
	grip.clear()
	free_hand.clear()
	aim(true)
	mouse(true)
	await frames(19)
	var prepared := item.position
	arm = rig.to_global(rig.get_bone_global_pose(shoulder).origin)
	check(prepared.y > arm.y + 0.18 and prepared.x > arm.x and player._carry.charge < 0.65,
		"El clic arma el pase por encima del hombro antes de completar la carga")
	check(not grip.is_empty() and grip.max() < 0.26 and free_hand.min() > 0.31,
		"La mano derecha acompaña la subida y la izquierda queda libre")
	rig.skeleton_updated.disconnect(measure)
	mouse(false)
	await _await_pass()
	aim(false)
	check(item.position.z < prepared.z - 0.12 and item.linear_velocity.z < -8.0,
		"La pelota avanza en la mano antes de salir hacia la mira")
	await frames(25)
	check(not player._carry._pose.active, "El brazo vuelve a la animación de movimiento")

	fixture()
	item = ball()
	await frames(6)
	tap(KEY_F)
	await frames(24)
	key(KEY_G, true)
	await frames(19)
	check(item.position.y > 1.50 and player.held_object == item, "G prepara el mismo pase por arriba")
	player._carry.cancel_charge()
	key(KEY_G, false)
	await frames(25)
	check(player.held_object == item and item.position.distance_to(tucked) < 0.08,
		"Cancelar la carga vuelve a proteger la pelota")
	tap(KEY_G)
	await frames(3)
	check(player.held_object == item and is_zero_approx(player._carry.charge),
		"El gesto de un pase corto no acumula potencia")
	tap(KEY_F)
	await frames(14)
	check(not player.held_object and absf(item.linear_velocity.z) < 1.5,
		"F todavía puede soltar el balón antes de que salga de la mano")


func _test_ball_handoff() -> void:
	fixture()
	var item := ball()
	var rig := player.get_node("visuals/mixamo_base/Armature/Skeleton3D") as Skeleton3D
	var left := rig.find_bone("mixamorig_LeftHand")
	var right := rig.find_bone("mixamorig_RightHand")
	await frames(6)
	tap(KEY_F)
	await frames(24)
	var tucked := item.position
	key(KEY_Q, true)
	await frames(11)
	check(player.held_object == item and absf(item.position.x) < 0.18 and item.position.z < tucked.z - 0.12,
		"Q cruza el balón por delante del pecho")
	await frames(29)
	key(KEY_Q, false)
	check(player.held_object == item and item.position.x < -0.20, "Mantener Q solo cambia una vez de mano")
	var grip: Array[float] = []
	var free_hand: Array[float] = []
	var measure := func():
		grip.append(rig.to_global(rig.get_bone_global_pose(left).origin).distance_to(item.position))
		free_hand.append(rig.to_global(rig.get_bone_global_pose(right).origin).distance_to(item.position))
	rig.skeleton_updated.connect(measure)
	await frames(6)
	rig.skeleton_updated.disconnect(measure)
	check(not grip.is_empty() and grip.max() < 0.28 and free_hand.min() > 0.31,
		"La izquierda sostiene el balón y la derecha queda libre")
	tap(KEY_Q)
	await frames(26)
	check(item.position.distance_to(tucked) < 0.09, "Otra Q devuelve el balón al brazo derecho")

	key(KEY_G, true)
	await frames(20)
	tap(KEY_Q)
	await frames(26)
	check(player.held_object == item and item.position.x < -0.20 and item.position.y > 1.50,
		"Se puede pasar la carga al hombro izquierdo")
	key(KEY_G, false)
	await _await_pass()
	check(item.position.x < -0.10 and item.linear_velocity.z < -12.0, "G lanza desde la izquierda hacia la mira")

	fixture()
	item = ball()
	await frames(6)
	tap(KEY_F)
	await frames(24)
	tap(KEY_Q)
	await frames(5)
	mouse(true)
	await frames(12)
	mouse(false)
	check(player.held_object == item and is_zero_approx(player._carry.charge), "El cruce no añade potencia al pase")
	for i in 24:
		await physics_frame
		if not player.held_object:
			break
	check(not player.held_object and item.position.x < -0.10 and item.linear_velocity.z < -6.0,
		"Al soltar el clic durante el cambio, completa el pase desde la nueva mano")


func _test_throw() -> void:
	fixture()
	var item := ball()
	await frames(6)
	tap(KEY_F)
	await frames(20)
	key(KEY_G, true)
	await frames(12)
	tap(KEY_F)
	key(KEY_G, false)
	await _await_pass()
	check(not player.held_object and item.linear_velocity.length() < 1.5, "F cancela la carga y deja caer")
	await frames(52)
	tap(KEY_F)
	await frames(20)
	check(player.held_object == item, "El mismo balón se puede recuperar")
	player.camera_mount.rotation.x = 0.42
	await frames(3)
	tap(KEY_G)
	await _await_pass()
	check(not player.held_object and item.linear_velocity.y > 2.0, "Toque de G y elevación de la cámara")
	check(item.linear_velocity.length() > 6.0 and item.linear_velocity.length() < 9.0, "Pase corto")
	fixture()
	item = ball()
	await frames(6)
	tap(KEY_F)
	await frames(18)
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	await frames(42)
	check(player.held_object == item and item.global_position.distance_to(player.global_position) < 1.6, "Sigue al corredor")
	tap(KEY_G)
	await _await_pass()
	check(item.linear_velocity.z < -11.0, "Hereda velocidad de carrera")
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	fixture()
	item = ball()
	await frames(6)
	tap(KEY_F)
	await frames(20)
	key(KEY_G, true)
	await frames(45)
	player.stamina = 0.0
	key(KEY_G, false)
	await _await_pass()
	check(not player.held_object and item.linear_velocity.length() < 9.0, "Sin estamina queda el pase corto")


## Prepara un personaje con el balón ya en la mano.
func _with_ball() -> RigidBody3D:
	fixture()
	var item := ball()
	await frames(6)
	tap(KEY_F)
	await frames(30)
	check(player.held_object == item, "Prepara la prueba: el balón está en las manos")
	return item


## Mantiene el clic hasta que el balón sale (o `limit` cuadros), lo suelta y devuelve la rapidez.
func _hold_click(item: RigidBody3D, limit: int) -> float:
	mouse(true)
	for i in limit:
		await physics_frame
		if not player.held_object:
			break
	mouse(false)
	if player.held_object:
		await _await_pass()
	return item.linear_velocity.length()


## Clic izquierdo: un toque amaga y mantenido lanza. La potencia solo se elige apuntando.
func _test_click() -> void:
	var item := await _with_ball()
	var carry = player._carry
	var tucked := item.position

	# Amague sin apuntar.
	var stamina: float = player.stamina
	mouse(true)
	await frames(5)
	mouse(false)
	var highest := -INF
	var cocked := -INF
	var swing := 0.0
	for i in 50:
		await physics_frame
		highest = maxf(highest, item.position.y)
		# Recorrido hacia delante desde que el brazo queda armado atrás.
		cocked = maxf(cocked, item.position.z)
		if item.position.y > tucked.y + 0.35:
			swing = maxf(swing, cocked - item.position.z)
	check(player.held_object == item, "Un toque de clic no suelta el balón")
	check(highest > tucked.y + 0.35 and swing > 0.2, "El amague sube el balón y extiende el brazo")
	check(item.position.distance_to(tucked) < 0.08, "Tras el amague el balón vuelve bajo el brazo")
	check(player.stamina >= stamina, "Amagar no cuesta estamina")

	# Sin apuntar sale solo y siempre con la misma potencia.
	mouse(true)
	await frames(8)
	check(player.held_object == item and carry.charge == 0.0, "Sin apuntar el clic no carga")
	await frames(12)
	check(not player.held_object, "Mantener el clic sin apuntar lanza sin esperar a soltarlo")
	mouse(false)
	var speeds: Array[float] = []
	for hold in [11, 90]:
		item = await _with_ball()
		speeds.append(await _hold_click(item, hold))
	check(absf(speeds[0] - speeds[1]) < 0.3, "Mantener más el clic no cambia la potencia (%.1f y %.1f m/s)" % speeds)
	check(speeds[0] > 10.0 and speeds[0] < 14.0, "El pase sin apuntar tiene potencia media (%.1f m/s)" % speeds[0])

	# Apuntar: levanta el balón, acerca la cámara y no sube la guardia.
	item = await _with_ball()
	carry = player._carry
	aim(true)
	await frames(30)
	check(carry.aiming and carry.aim_blend == 1.0 and player.camera_arm.spring_length < 1.4, "El clic derecho apunta y acerca la cámara")
	check(item.position.y > tucked.y + 0.35 and player.held_object == item and carry.charge == 0.0, "Apuntar prepara el brazo sin cargar")
	check(not player._melee.guard.active and not player._melee.guard.held, "Con el balón no se levanta la guardia")
	mouse(true)
	await frames(5)
	mouse(false)
	await frames(40)
	check(player.held_object == item and item.position.y > tucked.y + 0.35, "También se amaga apuntando y se sigue en la mira")
	mouse(true)
	await frames(30)
	check(carry.charge > 0.2 and player.held_object == item, "Apuntando, mantener el clic carga")
	aim(false)
	mouse(false)
	await frames(40)
	check(player.held_object == item and carry.charge == 0.0 and item.position.distance_to(tucked) < 0.08, "Dejar de apuntar cancela la carga sin lanzar")
	check(is_equal_approx(player.camera_arm.spring_length, 1.8), "La cámara vuelve a su distancia")

	# Apuntando la potencia depende del tiempo.
	speeds.clear()
	for hold in [14, 60]:
		item = await _with_ball()
		aim(true)
		await frames(6)
		speeds.append(await _hold_click(item, hold))
		check(not player._carry.aiming, "Al lanzar termina la mira")
		await frames(20)
		check(not player._melee.guard.active and is_equal_approx(player.camera_arm.spring_length, 1.8), "Tras lanzar no queda ni guardia ni acercamiento")
		aim(false)
	check(speeds[0] < 10.0 and speeds[1] > 16.0, "Apuntando se controla la potencia (%.1f y %.1f m/s)" % speeds)

	# Perder la conciencia apuntando devuelve la cámara.
	item = await _with_ball()
	aim(true)
	await frames(20)
	player.take_damage(player.max_vitality)
	await frames(2)
	check(not player.held_object and is_equal_approx(player.camera_arm.spring_length, 1.8), "Caer inconsciente apuntando libera balón y cámara")
	aim(false)


func _test_pickup() -> void:
	fixture()
	var item := ball(Vector3(0.0, 0.17, -4.0))
	await frames(6)
	tap(KEY_F)
	await frames(2)
	check(not player.held_object, "Fuera de alcance")
	# El alcance es horizontal: a 1,5 m en el suelo ya no se recoge.
	item.position = Vector3(0, 0.17, -1.5)
	await frames(3)
	tap(KEY_F)
	await frames(2)
	check(not player.held_object, "Hay que acercarse: a 1,5 m no lo alcanza")
	item.position = Vector3(0, 0.17, -1.05)
	var wall := box(Vector3(0, 1.5, -0.7), Vector3(4, 3, 0.1))
	await frames(4)
	tap(KEY_F)
	await frames(2)
	check(not player.held_object, "No recoge a través de una pared")
	wall.free()
	item.mass = 40
	await frames(3)
	tap(KEY_F)
	await frames(2)
	check(not player.held_object, "Respeta el límite de masa")
	item.mass = 0.55
	item.remove_from_group(&"pickup")
	tap(KEY_F)
	await frames(2)
	check(not player.held_object, "Ignora cuerpos no habilitados")
	item.add_to_group(&"pickup")
	tap(KEY_F)
	await frames(20)
	check(player.held_object == item, "Objeto habilitado")
	var bot = PlayerScene.instantiate()
	bot.scale = Vector3.ONE
	bot.position = Vector3(1.1, 0, -0.6)
	bot.rotation.y = PI * 0.5
	bot.movement_input = Bot.new()
	bot.add_child(bot.movement_input)
	stage.add_child(bot)
	await frames(6)
	bot.movement_input.action_pressed.emit(&"function")
	await frames(2)
	check(player.held_object == item and not bot.held_object, "Un solo portador por objeto")
	bot.free()
	player.posture.lose(500, 1.0)
	await frames(2)
	check(not player.held_object and item.gravity_scale == 1.0, "Perder el equilibrio suelta el cuerpo")
	fixture()
	item = ball()
	await frames(8)
	tap(KEY_F)
	await frames(20)
	item.queue_free()
	await frames(3)
	check(player.held_object == null, "Eliminar el objeto no bloquea el agarre")
	item = ball()
	await frames(4)
	tap(KEY_F)
	await frames(20)
	player.take_damage(200)
	await frames(1)
	check(not player.held_object and not item.has_meta(&"_carried_by"), "La inconsciencia libera el objeto")
	fixture()
	item = ball()
	await frames(6)
	tap(KEY_F)
	await frames(20)
	box(Vector3(0, 1.5, -1.25), Vector3(5, 3, 0.1))
	key(KEY_W, true)
	await frames(45)
	key(KEY_W, false)
	check(item.position.z > -1.23, "Un cuerpo llevado no atraviesa la pared")


func _test_ledge() -> void:
	fixture(Vector3(0, 1.12, 0))
	box(Vector3(0, 1.5, -1.7), Vector3(3, 3, 2))
	var item := ball(Vector3(0.93, 2, -0.25))
	await frames(2)
	tap(KEY_E)
	await frames(6)
	check(player.is_ledge_hanging and not player.held_object, "E en el aire se agarra a la cornisa sin tomar el balón")
	tap(KEY_E)
	await frames(3)
	check(player.is_ledge_climbing and not player.held_object, "Colgado, E sigue subiendo")
	fixture(Vector3(0, 1.12, 0))
	item = ball(Vector3(0.15, 2.25, -0.95))
	await frames(2)
	tap(KEY_F)
	await frames(3)
	check(player.held_object == item and not player.is_ledge_hanging, "En vuelo, F recibe el balón")
	tap(KEY_G)
	await _await_pass()
	check(not player.held_object and item.linear_velocity.z < -6, "Se puede pasar en el aire")

	fixture(Vector3(0, 1.12, 0))
	item = ball(Vector3(0.25, 2.25, -0.95))
	await frames(2)
	tap(KEY_F)
	await frames(6)
	check(player.held_object == item, "Prepara una recepción antes del borde")
	box(Vector3(0, 1.5, -1.7), Vector3(3, 3, 2))
	await frames(1)
	tap(KEY_E)
	await frames(2)
	check(player.is_ledge_hanging and not player.held_object and item.gravity_scale > 0, "Suelta el balón al colgarse")
	tap(KEY_E)
	await frames(2)
	check(player.is_ledge_climbing, "Puede subir después de soltar el balón")


## Saltar un obstáculo, incluso apretándose contra él, no suelta lo que se lleva.
func _test_jump_over() -> void:
	for height in [0.3, 0.9]:
		for running in [false, true]:
			fixture()
			box(Vector3(0, height * 0.5, -6), Vector3(8, height, 0.4))
			# Otro jugador, con entrada de bot puesta antes de prepararse.
			player.free()
			player = PlayerScene.instantiate()
			player.scale = Vector3.ONE
			var keys := Keys.new()
			player.add_child(keys)
			player.movement_input = keys
			stage.add_child(player)
			var item := preload("res://scenes/purple_physics_box.tscn").instantiate() as RigidBody3D
			item.position = Vector3(0, 0.4, -0.9)
			stage.add_child(item)
			await frames(10)
			keys.tap(&"function")
			await frames(60)
			check(player.held_object == item, "Lleva la caja antes de saltar")
			keys.move = Vector2.UP
			keys.set_held(&"sprint", running)
			var press := -1
			for i in 400:
				var z: float = player.global_position.z
				if press < 0 and player.is_on_floor() and z < -4.5 and z > -6.0:
					press = i
					keys.set_held(&"jump", true)
				if press >= 0 and i - press >= 45:
					keys.set_held(&"jump", false)
					if i - press > 90:
						press = -1
				await physics_frame
			check(player.held_object == item, "Conserva la caja al saltar %.1f m%s" % [height, " corriendo" if running else ""])
			check(item.collision_mask & 1, "Y la caja vuelve a chocar con el escenario")


func _test_lifecycle() -> void:
	fixture()
	var item := ball()
	item.lock_rotation = true
	item.continuous_cd = false
	item.gravity_scale = 0.72
	await frames(6)
	tap(KEY_F)
	await frames(18)
	key(KEY_G, true)
	await frames(24)
	paused = true
	key(KEY_G, false)
	await process_frame
	paused = false
	await frames(4)
	check(player.held_object == item and is_zero_approx(player._carry.charge), "Pausa cancela una carga sin arrojar")
	player.free()
	await frames(2)
	check(is_equal_approx(item.gravity_scale, 0.72) and item.lock_rotation and not item.continuous_cd, "Restaura propiedades originales al salir el jugador")
	check(not item.has_meta(&"_carried_by") and item.collision_layer == BALL_LAYER, "Ningún objeto queda reservado")
	fixture()
	item = ball()
	await frames(6)
	tap(KEY_F)
	await frames(20)
	key(KEY_C, true)
	await frames(14)
	check(player.held_object == item and item.position.y < 1.0, "La altura se ajusta al agacharse")
	key(KEY_C, false)
	await frames(22)
	var before_turn: Vector3 = player.to_local(item.position)
	player.rotation.y = PI * 0.5
	await frames(18)
	check(player.to_local(item.position).distance_to(before_turn) < 0.09, "El balón sigue al hombro al girar")
	tap(KEY_G)
	await _await_pass()
	check(item.linear_velocity.x < -6.0, "Apunta hacia la nueva vista")


func _start_flip(direction: Key) -> RigidBody3D:
	fixture()
	player.abilities.set_rank(&"acrobatics", 3)
	var item := ball()
	await frames(6)
	tap(KEY_F)
	await frames(18)
	key(KEY_SHIFT, true)
	key(direction, true)
	await frames(22)
	await process_frame
	key(KEY_SPACE, true)
	await frames(12)
	await process_frame
	key(KEY_SPACE, false)
	await frames(4)
	key(KEY_C, true)
	await frames(6)
	key(KEY_C, false)
	key(direction, false)
	key(KEY_SHIFT, false)
	return item


func _start_roll(direction: Key, sprinting: bool) -> RigidBody3D:
	fixture()
	player.abilities.set_rank(&"acrobatics", 1)
	var item := ball()
	await frames(6)
	tap(KEY_F)
	await frames(22)
	if not sprinting:
		key(KEY_C, true)
		await frames(10)
	key(KEY_SHIFT, true)
	key(direction, true)
	if sprinting:
		await frames(26)
		key(KEY_C, true)
	await frames(3)
	key(direction, false)
	key(KEY_C, false)
	key(KEY_SHIFT, false)
	return item


func _check_turn(item: RigidBody3D, label: String, ground: bool) -> void:
	var visual := item.get_node("Visual") as Node3D
	var rig := player.get_node("visuals/mixamo_base/Armature/Skeleton3D") as Skeleton3D
	var wrist := rig.find_bone("mixamorig_RightHand")
	var distances: Array[float] = []
	# Medir la muñeca de agarre después de resolver la IK.
	var measure := func():
		if player.is_air_flipping or player.is_rolling:
			var hand := rig.to_global(rig.get_bone_global_pose(wrist).origin)
			distances.append(hand.distance_to(visual.global_position))
	rig.skeleton_updated.connect(measure)
	var inverted := false
	var min_height := INF
	for i in 56:
		await physics_frame
		if (ground and player.is_rolling) or (not ground and player.is_air_flipping):
			inverted = inverted or visual.global_basis.y.dot(Vector3.DOWN) > 0.85
			min_height = minf(min_height, minf(item.global_position.y, visual.global_position.y))
	rig.skeleton_updated.disconnect(measure)
	check(inverted, label + " gira el balón con el personaje")
	check(not distances.is_empty() and distances.max() < 0.28, label + " mantiene la mano derecha en el balón")
	if ground:
		check(min_height >= item.get_node("CollisionShape3D").shape.radius, label + " mantiene el balón sobre el piso")
	check(player.held_object == item and not player.is_air_flipping and not player.is_rolling
		and not item.freeze and visual.transform.is_equal_approx(Transform3D.IDENTITY), label + " recupera el agarre")


func _test_turns() -> void:
	for direction in [KEY_W, KEY_S, KEY_A, KEY_D]:
		var label := OS.get_keycode_string(direction)
		await _check_turn(await _start_flip(direction), "Giro aéreo " + label, false)
		await _check_turn(await _start_roll(direction, false), "Rodada " + label, true)
		if direction in [KEY_A, KEY_D]:
			await _check_turn(await _start_roll(direction, true), "Rodada en carrera " + label, true)

	for release in [KEY_G, KEY_F]:
		var item := await _start_flip(KEY_W)
		await frames(10)
		check(player.is_air_flipping and player.held_object == item, "Hay balón al soltar en pleno giro")
		tap(release)
		if release == KEY_G:
			await _await_pass()
		else:
			await frames(2)
		check(not player.held_object and not item.freeze and not item.lock_rotation
			and item.gravity_scale == 1.0 and item.collision_layer == BALL_LAYER, "Recupera la física al soltar en el aire")
		if release == KEY_G:
			check(item.linear_velocity.z < -7.0, "El pase en pleno giro sale hacia la mira")
			await frames(13)
			check(absf(player.velocity.x) < 0.05 and player.velocity.z < -3.0,
				"El pase desde la posición invertida no empuja al portador")
			check(player not in item.get_collision_exceptions(), "El pase vuelve a colisionar al salir del jugador")

		var rolling_ball := await _start_roll(KEY_W, false)
		await frames(17)
		check(player.is_rolling and player.held_object == rolling_ball, "Hay balón al soltar en plena rodada")
		tap(release)
		if release == KEY_G:
			await _await_pass()
		else:
			await frames(2)
		check(not player.held_object and not rolling_ball.freeze and rolling_ball.gravity_scale > 0.0
			and rolling_ball.collision_layer == BALL_LAYER, "Soltar en la rodada restaura la física")
		if release == KEY_G:
			check(rolling_ball.linear_velocity.z < -6.0, "El pase en la rodada sale hacia la mira")
		await frames(40)
		check(player.is_on_floor() and player.position.y < 0.02 and rolling_ball.position.y > 0.1,
			"Soltar durante la rodada no lanza al jugador ni hunde el balón")


## Recoger del suelo agacha al personaje y la mano llega al objeto; F lo deja en el
## suelo delante, quieto.
func _test_gestures() -> void:
	fixture()
	var item := ball(Vector3(0, 0.17, -1.0))
	await frames(8)
	var rig: Skeleton3D = player._carry._gesture_pose._rig
	var hand_bone := rig.find_bone("mixamorig_RightHand")
	var feet := [rig.find_bone("mixamorig_LeftFoot"), rig.find_bone("mixamorig_RightFoot")]
	var lowest := [INF]
	var feet_high := [0.0]
	var reach_gap := [INF]
	var sample := func():
		var hand: Vector3 = rig.to_global(rig.get_bone_global_pose(hand_bone).origin)
		lowest[0] = minf(lowest[0], hand.y)
		reach_gap[0] = minf(reach_gap[0], hand.distance_to(item.global_position))
		for foot in feet:
			feet_high[0] = maxf(feet_high[0], rig.to_global(rig.get_bone_global_pose(foot).origin).y)
	rig.skeleton_updated.connect(sample)
	var start_z: float = player.global_position.z
	tap(KEY_F)
	await frames(6)
	check(player._carry.gesture == player._carry.Gesture.PICK and player.held_object == null, "F en el suelo empieza a agacharse antes de tomarlo")
	var deepest := 0.0
	for f in 30:
		await physics_frame
		deepest = maxf(deepest, player._foot_ik.pickup_dip)
	rig.skeleton_updated.disconnect(sample)
	check(player.held_object == item, "Lo toma al llegar la mano")
	check(deepest > 0.25, "La cadera baja para recoger del suelo (%.2f m)" % deepest)
	check(reach_gap[0] < 0.25, "La mano llega al balón (%.2f m)" % reach_gap[0])
	check(feet_high[0] < 0.2, "Los pies siguen en el suelo (%.2f m)" % feet_high[0])
	check(start_z - player.global_position.z > 0.2, "Da un paso hacia el objeto (%.2f m)" % (start_z - player.global_position.z))
	await frames(20)
	check(player._foot_ik.pickup_dip < 0.01 and player._carry._gesture_pose.amount < 0.01, "Se incorpora al terminar")
	# Dejarlo en el suelo.
	var front: Vector3 = player.global_position - player.global_basis.z.normalized() * 0.7
	tap(KEY_F)
	await frames(8)
	check(player.held_object == item and player._carry.gesture == player._carry.Gesture.SET, "F empieza a dejarlo: lo baja antes de soltarlo")
	await frames(40)
	check(player.held_object == null and player._carry.gesture == player._carry.Gesture.NONE, "Lo suelta y se incorpora")
	var flat := Vector2(item.global_position.x - front.x, item.global_position.z - front.z).length()
	check(flat < 0.2 and item.global_position.y < 0.25, "Queda en el suelo delante (%.2f m del sitio, y=%.2f)" % [flat, item.global_position.y])
	check(item.linear_velocity.length() < 0.3, "Queda quieto (%.2f m/s)" % item.linear_velocity.length())
	# Guardar un objeto del inventario también tiene el gesto.
	item.free()
	var kit: RigidBody3D = preload("res://scripts/inventory/item_pickup.gd").create(&"medkit")
	stage.add_child(kit)
	kit.global_position = player.global_position - player.global_basis.z.normalized() * 0.8 + Vector3.UP * 0.1
	await frames(20)
	var kits: int = player.inventory.count(&"medkit")
	tap(KEY_F)
	await frames(4)
	check(player.inventory.count(&"medkit") == kits and player._carry.gesture == player._carry.Gesture.PICK, "Guardar también se agacha antes")
	await frames(30)
	check(player.inventory.count(&"medkit") == kits + 1, "Al llegar la mano, lo guarda")
	# Si el objeto se aleja durante el gesto, se cancela.
	var far := ball(player.global_position - player.global_basis.z.normalized() * 1.0 + Vector3.UP * 0.17)
	await frames(10)
	tap(KEY_F)
	await frames(3)
	far.global_position += Vector3(0, 0, -4.0)
	await frames(30)
	check(player.held_object == null and player._carry.gesture == player._carry.Gesture.NONE, "Si el objeto se aleja, el gesto se cancela")
