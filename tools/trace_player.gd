extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)

func _run() -> void:
	var scene := preload("res://scenes/movement_test.tscn").instantiate()
	root.add_child(scene)
	var p = scene.get_node("Player")
	var hud = p.get_node("BhopDebugger")
	hud.visible = true
	var hops := 0
	for frame in 600:
		match frame:
			8, 11: _tap(KEY_A)
			19, 26: _tap(KEY_D)
			41, 47: _tap(KEY_S)
			60, 66: _tap(KEY_S)
			103: _key(KEY_SPACE, true)
			146: _key(KEY_SPACE, false)
			238:
				_key(KEY_SHIFT, true)
				_key(KEY_W, true)
			260: _key(KEY_SPACE, true)
			262: _key(KEY_SPACE, false)
			395:
				_key(KEY_W, false)
				_key(KEY_SHIFT, false)
			407: _key(KEY_S, true)
			409: _key(KEY_SHIFT, true)
			410: _key(KEY_C, true)
			415:
				_key(KEY_C, false)
				_key(KEY_SHIFT, false)
				_key(KEY_S, false)
			483, 486: _tap(KEY_D)
			495, 501: _tap(KEY_A)
			502: _tap(KEY_SPACE)
			553: _tap(KEY_W)
			555: _tap(KEY_W)
		if frame > 263 and frame < 390 and p.bhop_window_active and p.is_on_floor() and not p.is_charging:
			_tap(KEY_SPACE)
			hops += 1
		await process_frame
		print("TRACE ", frame, " ", p.position, " ", p.velocity,
			" ", p.stamina, " ", p.bhop_chain_count, " ", p.bhop_speed_bonus,
			" ", p.active_model_animation, " ", hud.timing_label.text)
	print("Intentos de bunny hop: ", hops)
	quit()
