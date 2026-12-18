extends "res://tools/test_traversal.gd"
## godot --headless --fixed-fps 60 --script tools/test_traversal_camera.gd

func look(yaw: float, pitch := 0.0) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = -Vector2(yaw, pitch) / player.mouse_sensitivity
	player._input(event)

func flat_forward(node: Node3D) -> Vector3:
	return -node.global_basis.z.slide(Vector3.UP).normalized()

func check_view(direction: Vector3, label: String) -> void:
	check(not player.orbit_camera_active and is_zero_approx(player.camera_mount.rotation.y), label + " sin órbita residual")
	check(flat_forward(player).dot(direction) > 0.9999, label + " conserva el rumbo físico")
	check(flat_forward(player.visuals).dot(direction) > 0.9999, label + " el modelo sigue al ratón")
	check(flat_forward(player.player_camera).dot(direction) > 0.9999, label + " la cámara acompaña al cuerpo")

func check_vault(from_hang: bool) -> void:
	if from_hang:
		map_player(Vector3(4.55, 1.72, 2), -PI * 0.5)
		await frames(3)
		tap(KEY_E)
		await frames(24)
		key(KEY_SHIFT, true)
	else:
		map_player(Vector3(-3.6, 0.01, 9.22), 0.0)
		await frames(12)
	var arm: SpringArm3D = player.camera_arm
	var distance := arm.spring_length
	var tilt := arm.rotation.x
	var fov: float = player.player_camera.fov
	look(0, -0.13)
	tap(KEY_E)
	var crossed := false
	var stable := true
	var longest := 0.0
	for i in 130:
		await physics_frame
		if i == 6:
			key(KEY_SHIFT, false)
		if i == 20:
			look(0, 0.05)
		crossed = crossed or player._ledge.vaulting
		longest = maxf(longest, arm.spring_length)
		stable = stable and is_equal_approx(arm.spring_length, distance) and is_equal_approx(arm.rotation.x, tilt) \
			and is_equal_approx(player.player_camera.fov, fov)
	check(crossed and player.is_on_floor() and not player._ledge.vaulting, "Completa el cruce de la valla")
	check(stable and is_equal_approx(player.camera_mount.rotation.x, -0.08), "Distancia, inclinación y FOV durante todo el salto")
	check(is_zero_approx(arm.position.y), "Recupera la altura tras el apoyo de manos")
	print("VAULT desde agarre=", from_hang, " inicial=", distance, " máxima=", longest)

func jump_to_rail() -> void:
	fixture(Vector3(0, 0.01, 0.86))
	# En ejecución acelerada dos pulsaciones separadas pueden caer en la misma ventana de tiempo real.
	player.double_tap_window = 0.0
	box(Vector3(0, 0.2, 0), Vector3(8, 0.4, 0.32))
	await frames(12)
	key(KEY_SPACE, true)
	await frames(30)
	await process_frame
	key(KEY_SPACE, false)
	await frames(2)
	key(KEY_W, true)
	await frames(23)
	check(not player.is_on_floor() and player.position.y > 0.75, "Salto desde el suelo hacia la baranda")
	await frames(45)
	key(KEY_W, false)
	await frames(20)
	check(player._beam.active and absf(player.position.z) < 0.01, "Aterriza en el centro de la baranda de 32 cm")
	check(is_equal_approx(player.camera_arm.spring_length, 1.8), "Al pisar la baranda tampoco se aleja la cámara")
	check_view(Vector3.FORWARD, "Al aterrizar de frente")
	var at: Vector3 = player.position
	for i in 15:
		look(PI / 30.0, -0.01)
		await physics_frame
	check(player._turn_in_place.active, "Da pasos de giro sin bajar los brazos")
	await frames(70)
	check_view(Vector3.LEFT, "Tras girar 90 grados")
	check(player.position.distance_to(at) < 0.01 and is_equal_approx(player.camera_mount.rotation.x, -0.15), "Giro sin desplazar al personaje ni bloquear la vista vertical")
	key(KEY_W, true)
	await frames(35)
	key(KEY_W, false)
	await frames(16)
	check(player.position.x < -0.5 and player._beam.active, "W avanza en el nuevo rumbo")
	look(PI)
	await frames(65)
	check_view(Vector3.RIGHT, "Tras media vuelta")
	var x: float = player.position.x
	key(KEY_W, true)
	await frames(34)
	key(KEY_W, false)
	check(player.position.x > x + 0.45 and player._beam.active, "W invierte el avance tras media vuelta")
	await frames(16)
	look(PI * 0.5)
	await frames(65)
	key(KEY_A, true)
	var supported := true
	for i in 50:
		await physics_frame
		if i > 12:
			for foot in 2:
				supported = supported and player._foot_ik.supported[foot] and absf(player._foot_ik._target_offset[foot]) < 0.01
	key(KEY_A, false)
	check_view(Vector3.FORWARD, "Al desplazarse de lado")
	check(supported and player._beam.active and absf(player.position.z) < 0.01, "Conserva apoyo y centrado al caminar de lado")

func turn_while_walking() -> void:
	fixture(Vector3(0, 2.05, 0))
	box(Vector3(0, 1, 0), Vector3(0.26, 2, 9))
	await frames(22)
	key(KEY_W, true)
	await frames(30)
	key(KEY_D, true)
	var centered := true
	for i in 45:
		look(PI / 90.0)
		await physics_frame
		centered = centered and player._beam.active and absf(player.position.x) < 0.02
	key(KEY_W, false)
	await frames(20)
	key(KEY_D, false)
	check_view(Vector3.LEFT, "Giro durante la marcha")
	check(centered and player.position.z < -1.3, "W y luego D permiten seguir avanzando por la viga al girar")
	check(player._foot_ik.supported[0] and player._foot_ik.supported[1], "Ambos tobillos siguen sobre la viga de 26 cm")

func land_with_orbit() -> void:
	fixture(Vector3(0, 2.55, 0))
	var beam := box(Vector3(0, 1, 0), Vector3(0.28, 2, 6))
	beam.rotation.y = 0.64
	await frames(3)
	player._toggle_orbit_camera()
	look(0.64, -0.11)
	await frames(4)
	check(player.orbit_camera_active and is_zero_approx(player.rotation.y), "La órbita manual sigue disponible en el aire")
	var before := flat_forward(player.player_camera)
	await frames(44)
	check(player._beam.active, "Reconoce la viga oblicua")
	check_view(before, "Al salir de órbita sobre una viga girada")
	look(-0.37)
	await frames(45)
	check_view(before.rotated(Vector3.UP, -0.37), "El primer giro controla al personaje")
	check(is_equal_approx(player.camera_mount.rotation.x, -0.11), "Conserva la inclinación elegida en el aire")

func _run() -> void:
	await check_vault(false)
	await check_vault(true)
	await jump_to_rail()
	await turn_while_walking()
	await land_with_orbit()
	stage.free()
	await process_frame
	print("CÁMARA ", checks, " pruebas. Fallos: ", failures)
	quit(1 if failures else 0)
