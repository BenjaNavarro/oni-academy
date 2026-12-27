extends "res://tools/test_object_carry.gd"
## godot --headless --fixed-fps 60 --script tools/test_traversal.gd

func map_player(at: Vector3, yaw: float) -> void:
	if stage:
		stage.free()
	stage = preload("res://scenes/movement_test.tscn").instantiate()
	player = stage.get_node("Player")
	player.position = at
	player.rotation.y = yaw
	_unloaded_climbs()
	root.add_child(stage)


func fixture(pos := Vector3.ZERO) -> void:
	super(pos)
	_unloaded_climbs()


## Los tiempos de trepado que se miden aquí son los del personaje sin frenar por carga.
func _unloaded_climbs() -> void:
	player.equipped_climb_time = 1.0
	player.climb_time_per_kg = 0.0

func _run() -> void:
	for cross_over in [false, true]:
		map_player(Vector3(4.55, 1.72, 2), -PI * 0.5)
		await frames(3)
		tap(KEY_E)
		await frames(24)
		check(player.is_ledge_hanging, "Agarre en el muro turquesa de F5")
		if cross_over:
			key(KEY_SHIFT, true)
		tap(KEY_E)
		await frames(5)
		key(KEY_SHIFT, false)
		check(player.is_ledge_climbing and player._ledge.vaulting == cross_over, "Decisión en la segunda E")
		await frames(85)
		if cross_over:
			await frames(60)
			check(player.is_on_floor() and player.position.x > 6.1 and player.position.y < 0.1, "Shift + E libera al otro lado y aterriza")
		else:
			check(player.is_on_floor() and absf(player.position.x - 5.4) < 0.02 and player._beam.active, "Sube y se centra en los 40 cm")
			key(KEY_W, true)
			await frames(18)
			key(KEY_W, false)
			check(player._beam.active and absf(player.position.x - 5.4) < 0.02, "Mantener W hacia el vacío no tira al jugador")
			key(KEY_D, true)
			await frames(64)
			key(KEY_D, false)
			check(player.active_model_animation == "runtime/beam_walk" and player.position.z > 2.9 and absf(player.position.x - 5.4) < 0.02, "Pasos en línea con D")
			await frames(26)
			check(player.active_model_animation == "runtime/beam_idle", "Equilibrio quieto")
			key(KEY_A, true)
			await frames(64)
			key(KEY_A, false)
			check(player.position.z < 2.25 and player._beam.active, "A recorre la viga en sentido contrario")
			await frames(20)
			key(KEY_W, true)
			key(KEY_SPACE, true)
			await frames(21)
			key(KEY_SPACE, false)
			await frames(12)
			check(not player._beam.active and not player.is_on_floor() and player.position.x > 5.5, "Permite saltar hacia fuera de la viga")
			key(KEY_W, false)

	map_player(Vector3(-3.6, 0.01, 9.22), 0.0)
	await frames(10)
	tap(KEY_E)
	await frames(8)
	check(player.active_model_animation == "runtime/vault_low", "E de pie activa el salto de reja")
	await frames(88)
	check(player.is_on_floor() and player.position.z < 7.95 and not player.is_ledge_climbing, "La reja se cruza desde el suelo")
	for high in [false, true]:
		fixture(Vector3(0, 0.01, 1.8))
		var height := 1.36 if high else 0.76
		box(Vector3(0, height * 0.5, -0.18), Vector3(4, height, 0.36))
		await frames(6)
		key(KEY_W, true)
		await frames(44)
		tap(KEY_E)
		await frames(5)
		key(KEY_W, false)
		var clip := "runtime/vault_fence" if high else "runtime/vault_hurdle"
		check(player.active_model_animation == clip, "E contra la valla elige la altura de apoyo")
		await frames(100)
		check(player.is_on_floor() and player.position.z < -0.86, "Cruza desde el contacto con la valla")
	for blocked in [false, true]:
		fixture(Vector3(0, 1.12, 0))
		box(Vector3(0, 1.5, -0.735), Vector3(4, 3, 0.07))
		if blocked:
			box(Vector3(0, 1.5, -1.55), Vector3(3, 3, 0.2))
		await frames(3)
		tap(KEY_E)
		await frames(22)
		check(player.is_ledge_hanging, "Detecta borde más fino que el antiguo sondeo de 10 cm")
		tap(KEY_E)
		await frames(8)
		if blocked:
			check(player.is_ledge_hanging and not player.is_ledge_climbing, "Sin salida, mantiene el agarre")
			tap(KEY_S)
			await frames(6)
			check(not player.is_ledge_hanging and player.velocity.y < 0.0, "Todavía se puede soltar")
		else:
			check(player.active_model_animation == "runtime/vault_hang", "E en reja alta pasa directamente al otro lado")
			await frames(130)
			check(player.is_on_floor() and player.position.z < -1.27, "Cae con gravedad y recupera el control")
	fixture()
	box(Vector3(0, 0.5, -0.65), Vector3(3, 1, 0.1))
	box(Vector3(0, 2.55, -0.6), Vector3(3, 0.2, 4))
	await frames(8)
	tap(KEY_E)
	await frames(10)
	check(not player.is_ledge_climbing and player.is_on_floor(), "El techo bajo bloquea el cruce")
	fixture()
	box(Vector3(0, 1.09, -0.65), Vector3(3, 0.08, 0.08))
	await frames(8)
	tap(KEY_E)
	await frames(8)
	check(player._ledge.vaulting, "Detecta el travesaño aunque debajo esté abierto")
	await frames(90)
	check(player.position.z < -1.2 and player.is_on_floor(), "Libra la baranda abierta")
	check(absf(player.camera_arm.spring_length - 1.8) < 0.01 and absf(player.camera_arm.position.y) < 0.01, "Recupera el encuadre original")
	fixture(Vector3(0, 1.12, 0))
	box(Vector3(0, 1.5, -0.9), Vector3(4, 3, 0.4))
	box(Vector3(0, 4.3, -0.9), Vector3(4, 0.2, 0.4))
	await frames(3)
	tap(KEY_E)
	await frames(24)
	tap(KEY_E)
	await frames(12)
	check(player.is_ledge_hanging and not player.is_ledge_climbing, "Una viga con techo conserva el agarre")
	fixture(Vector3(0, 2.01, 0))
	var beam := box(Vector3(0, 1, 0), Vector3(0.32, 2, 5))
	beam.rotation.y = 0.64
	player.rotation.y = 0.64
	await frames(10)
	key(KEY_W, true)
	await frames(60)
	key(KEY_W, false)
	check(player._beam.active and absf(beam.to_local(player.position).x) < 0.02 and beam.to_local(player.position).z < -0.85, "Detecta una viga girada al caer sobre ella")
	key(KEY_W, true)
	await frames(175)
	key(KEY_W, false)
	check(not player._beam.active and player.position.y < 0.2, "Salir por el extremo devuelve la caída normal")
	stage.free()
	await process_frame
	print("TRAVERSAL ", checks, " pruebas. Fallos: ", failures)
	quit(1 if failures else 0)
