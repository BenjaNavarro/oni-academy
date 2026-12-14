extends SceneTree
## Ejecutar en la raíz del proyecto con godot --headless --fixed-fps 60 --script tools/test_dodge.gd

var player
var failures := 0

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
	var keys := [KEY_A, KEY_D, KEY_S, KEY_D, KEY_D]
	var directions := [Vector3.LEFT, Vector3.RIGHT, Vector3.BACK, Vector3.RIGHT, Vector3.RIGHT]
	var clips := ["dodge_left", "dodge_right", "dodge_back", "dodge_right", "dodge_right"]
	var duration := roundi(player.dodge_duration * Engine.physics_ticks_per_second)
	var recovery := ceili(player.dodge_recovery * Engine.physics_ticks_per_second)
	var cost: float = player.dodge_stamina_cost
	_check(cost > 0.0, "Se esperaba un costo de estamina para la esquiva")
	player.stamina = cost * keys.size()
	player.bhop_chain_count = 3
	player.bhop_speed_bonus = 4.5
	_tap(keys[0])
	for i in keys.size():
		var start: Vector3 = player.position
		for frame in duration:
			if frame in [roundi(duration * 0.45), roundi(duration * 0.8)]:
				# Tras la última esquiva, intentar encadenar otra sin estamina.
				_tap(keys[i + 1] if i + 1 < keys.size() else KEY_A)
			await physics_frame
			_check(is_equal_approx(player.stamina, cost * (keys.size() - i - 1)), "Cobro incorrecto en la esquiva %d" % i)
			var horizontal := Vector3(player.velocity.x, 0, player.velocity.z)
			_check(horizontal.is_equal_approx(directions[i] * player.dodge_speed), "Impulso incorrecto en la esquiva %d" % i)
			_check(player.active_model_animation == "runtime/" + clips[i], "Clip incorrecto en la esquiva %d" % i)
			_check(player.bhop_chain_count == 0 and player.bhop_speed_bonus == 0, "Se heredó el bunny hop")
		var distance: float = (player.position - start).dot(directions[i])
		_check(absf(distance - player.dodge_speed * player.dodge_duration) < 0.01, "Distancia incorrecta")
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
	# El dash de W conserva su velocidad y su enfriamiento independiente.
	_tap(KEY_W)
	_key(KEY_W, true)
	await physics_frame
	_check(player.active_model_animation == "runtime/dash" and player.dash_cooldown > 0.0, "Falló el dash frontal")
	_check(is_equal_approx(player.get_horizontal_speed(), player.dash_speed), "Cambió la velocidad del dash frontal")
	_key(KEY_W, false)
	for frame in ceili(player.stamina_recover_delay * Engine.physics_ticks_per_second):
		await physics_frame
	_check(player.stamina > 0.0, "La estamina no se recuperó")
	print("Pruebas de esquiva. Fallos: ", failures)
	quit(1 if failures else 0)
