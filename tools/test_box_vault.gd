extends "res://tools/test_traversal.gd"
## godot --headless --fixed-fps 60 --script tools/test_box_vault.gd

func _run() -> void:
	# Misma vista que desde el fondo del circuito, hacia el punto de partida.
	for i in range(4):
		var z := 3.0 - 4.0 * i
		map_player(Vector3(0.65, 0.01, z - 1.96), PI)
		await frames(10)
		var step: CSGBox3D = stage.get_node("Map/JumpStep%d" % (i + 1))
		var clip: String = ["step", "hurdle", "mid", "low"][i]
		await climb(step.size.y, "runtime/vault_box_" + clip)
		check(absf(player.position.z - (z - 1.3 + 0.545)) < 0.025, "Se detiene sobre la plataforma %d" % (i + 1))
		check(not player._beam.active and not player.is_hard_landing, "No trata la caja como viga ni caída")
		key(KEY_W, true)
		await frames(16)
		key(KEY_W, false)
		check(player.position.z > z - 0.46 and player.is_on_floor(), "Recupera WASD en la plataforma")

	map_player(Vector3(-4.6, 0.01, 5.45), 0.0)
	await frames(8)
	key(KEY_W, true)
	await frames(22)
	await climb(1.1, "runtime/vault_box_low", true)
	check(absf(player.position.z - 4) < 0.025, "Sube a la caja azul desde el contacto")

	fixture()
	box(Vector3(0, 0.67, -1.62), Vector3(2, 1.34, 2))
	await frames(8)
	await climb(1.34, "runtime/vault_box_fence")
	check(player.position.z < -1.0, "Caja alta con apoyo dentro de la cara superior")

	fixture(Vector3(0, 0.23, 0))
	box(Vector3(0, 0.55, -1.65), Vector3(2, 1.1, 2))
	await frames(2)
	await climb(1.1, "runtime/vault_box_mid")

	fixture()
	box(Vector3(0, 0.4, -2.14), Vector3(3, 0.8, 3))
	await frames(8)
	key(KEY_W, true)
	tap(KEY_E)
	await frames(65)
	key(KEY_W, false)
	check(player.is_on_floor() and absf(player.position.y - 0.8) < 0.01 and player.position.z < -1.5, "Mantener W durante la subida permite seguir caminando")

	for mode in ["techo", "esquina", "alta", "lejos"]:
		fixture()
		var x := 0.94 if mode == "esquina" else 0.0
		var height := 1.65 if mode == "alta" else 1.10
		var z := -2.2 if mode == "lejos" else -1.64
		box(Vector3(x, height * 0.5, z), Vector3(2, height, 2))
		if mode == "techo":
			box(Vector3(0, 2.44, -1.3), Vector3(2, 0.10, 1.8))
		await frames(8)
		tap(KEY_E)
		await frames(15)
		check(not player.is_ledge_climbing and player.is_on_floor() and absf(player.position.z) < 0.01, "Descarta la caja sin apoyo libre " + mode)

	fixture()
	var wall := box(Vector3(0, 0.5, -1.65), Vector3(3, 1, 2))
	await frames(8)
	tap(KEY_E)
	await frames(10)
	wall.queue_free()
	await frames(70)
	check(not player.is_ledge_climbing and not player._ledge.vaulting and player.is_on_floor(), "Se recupera si desaparece la caja")
	check(player.visuals.position.is_zero_approx() and absf(player.camera_arm.position.y) < 0.01, "Restablece el modelo y la cámara")
	stage.free()
	await process_frame
	print("CAJAS ", checks, " pruebas. Fallos: ", failures)
	quit(1 if failures else 0)

func climb(height: float, clip: String, release_forward := false) -> void:
	tap(KEY_E)
	await frames(4)
	if release_forward:
		key(KEY_W, false)
	check(player._ledge.vaulting and player.active_model_animation == clip, "Apoyo en el borde con " + clip)
	var ended := false
	for i in 75:
		await physics_frame
		if not player.is_ledge_climbing:
			ended = true
			break
	check(ended and not player.is_ledge_hanging and player.is_on_floor(), "Acaba sobre suelo firme")
	check(absf(player.position.y - height) < 0.01 and player.velocity.is_zero_approx(), "Aterriza sin impulso de salida a %.2f m" % height)
	await frames(18)
	check(player.is_on_floor() and player.active_model_animation == "runtime/idle", "Permanece de pie al soltar las teclas")
