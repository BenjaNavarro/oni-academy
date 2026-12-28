extends SceneTree
## godot --headless --fixed-fps 60 --script res://tools/test_landing_roll.gd

const PLAYER := preload("res://scenes/player.tscn")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _crouch(down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_C
	event.physical_keycode = KEY_C
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _platform(stage: Node3D, top: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(12.0, 0.10, 12.0)
	collider.shape = shape
	body.add_child(collider)
	body.position.y = top - 0.05
	stage.add_child(body)
	return body


func _trial(height: float, mode: String, expect_roll: bool) -> void:
	var stage := Node3D.new()
	_platform(stage, 0.0)
	var support := _platform(stage, height)
	var player = PLAYER.instantiate()
	player.scale = Vector3.ONE
	player.position = Vector3.UP * height
	stage.add_child(player)
	root.add_child(stage)
	player.abilities.set_rank(&"acrobatics", 1)
	for i in 10:
		await physics_frame
	_check(player.is_on_floor(), mode + " · sin apoyo inicial")
	if mode == "mantener":
		_crouch(true)
	# Retirar el apoyo permite repetir la caída sin depender de la velocidad horizontal.
	if mode == "mismo nivel" or mode == "salto de escalón":
		player.velocity.y = 3.0
	if mode != "mismo nivel":
		support.free()

	var airborne := false
	var landed := false
	var tapped := false
	for i in 120:
		await physics_frame
		if player.is_on_floor():
			if airborne:
				landed = true
				break
			continue
		if not airborne and mode == "cadena":
			player.bhop_chain_count = 2
		airborne = true
		var floor_y := height if mode == "mismo nivel" else 0.0
		if not tapped and player.velocity.y < 0.0 and player.position.y - floor_y < 0.24:
			if mode == "en cola":
				player._bhop.queue_landing(0.02, player.bhop_prelanding_window)
			if mode != "sin C" and mode != "mantener":
				_crouch(true)
				_crouch(false)
			tapped = true
	# Un escalón menor que `slope_floor_snap` se baja pegado al suelo, sin despegar.
	if mode == "escalón":
		_check(not airborne and player.is_on_floor() and player.position.y < 0.02, mode + " · debe bajar sin despegar")
	else:
		_check(landed, mode + " · no hubo aterrizaje")
	_check(player.is_rolling == expect_roll, mode + " · rodada inesperada o ausente")
	if height < 1.0 and mode != "mismo nivel":
		_check(not player.is_hard_landing, mode + " · una caja baja no debe aturdir")
	if mode == "mantener":
		_crouch(false)
	stage.free()
	await process_frame


func _run() -> void:
	await _trial(0.45, "toque", true)
	await _trial(0.85, "mantener", true)
	await _trial(0.18, "escalón", false)
	# Al saltar no hay adherencia: aquí sí se aterriza y decide `landing_roll_min_drop`.
	await _trial(0.18, "salto de escalón", false)
	await _trial(0.45, "sin C", false)
	await _trial(0.45, "cadena", false)
	await _trial(0.45, "en cola", false)
	await _trial(0.45, "mismo nivel", false)
	await _trial(4.50, "caída alta", true)
	print("Pruebas de rodada al aterrizar. Fallos = ", failures)
	quit(1 if failures else 0)
