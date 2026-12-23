extends "res://tools/test_weapons.gd"
## godot --headless --fixed-fps 60 --script tools/test_beam_combat.gd
## En plataformas angostas se puede golpear, bloquear, apuntar y esquivar sin salirse.

const MeleeController = preload("res://scripts/player/melee/melee_controller.gd")
const TOP := 1.0
const WIDTH := 0.40
var _off_center := 0.0
var _left_beam := false
var _feet_out := 0.0


func _run() -> void:
	for across in [false, true]:
		await _strikes(across)
		await _guards(across)
		await _steps(across)
	await _shots()
	await _hits()
	await _lunge()
	stage.free()
	await process_frame
	print("Combate en viga. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


## La viga corre a lo largo de Z. `across`: el personaje mira hacia el vacío.
func _on_beam(across := false) -> void:
	fixture(Vector3(0, TOP + 0.01, 0))
	box(Vector3(0, TOP * 0.5, 0), Vector3(WIDTH, TOP, 12))
	player.rotation.y = -PI * 0.5 if across else 0.0
	await frames(20)
	check(player._beam.active, "Empieza en equilibrio sobre la viga")
	_off_center = 0.0
	_feet_out = 0.0
	_left_beam = false


func _watch(count: int) -> void:
	for i in count:
		await physics_frame
		_off_center = maxf(_off_center, absf(player.position.x))
		_left_beam = _left_beam or not player._beam.active or player.position.y < TOP - 0.05
		if not player._melee.strike.is_busy():
			for ankle in player._foot_ik._anim_ankle:
				_feet_out = maxf(_feet_out, absf(ankle.x))


func _stayed(label: String) -> void:
	check(not _left_beam and _off_center < 0.03, "%s sin salirse de la viga (%.3f m)" % [label, _off_center])
	check(_feet_out < WIDTH * 0.5, "%s con los pies sobre la viga (%.3f m)" % [label, _feet_out])


func _strikes(across: bool) -> void:
	for slot in [KEY_0, KEY_3, KEY_4]:
		for move in [0, KEY_W, KEY_A, KEY_S, KEY_D]:
			await _on_beam(across)
			tap(slot)
			await frames(20)
			var log := _record_strikes()
			if move:
				key(move, true)
			mouse(true)
			await _watch(50)
			mouse(false)
			if move:
				key(move, false)
			await _watch(20)
			var label := "Arma %s, tecla %s, de lado %s" % [OS.get_keycode_string(slot), OS.get_keycode_string(move), across]
			check(not log.is_empty(), label + ": golpea")
			_stayed(label)
	await _on_beam(across)
	var log := _record_strikes()
	tap(KEY_V)
	await _watch(60)
	check(log.size() == 1 and log[0][0] == Catalog.Kind.KICK, "Patea sobre la viga")
	_stayed("Patada")


func _guards(across: bool) -> void:
	for slot in [KEY_0, KEY_3, KEY_4]:
		await _on_beam(across)
		tap(slot)
		await frames(20)
		_button(MOUSE_BUTTON_RIGHT, true)
		await _watch(25)
		check(player._melee.guard.active, "Bloquea sobre la viga")
		var walk := KEY_D if across else KEY_W
		var from: Vector3 = player.position
		key(walk, true)
		await _watch(60)
		key(walk, false)
		check(player._melee.guard.active and absf(player.position.z - from.z) > 0.5, "Camina con la guardia alta")
		_stayed("Guardia")
		_button(MOUSE_BUTTON_RIGHT, false)
		await frames(3)
		check(not player._melee.guard.active, "Soltar baja la guardia")


func _double(code: Key) -> void:
	tap(code)
	await frames(3)
	tap(code)


func _steps(across: bool) -> void:
	await _on_beam(across)
	_button(MOUSE_BUTTON_RIGHT, true)
	await _watch(25)
	var along := KEY_D if across else KEY_W
	var outward := KEY_W if across else KEY_D
	var from: Vector3 = player.position
	await _double(along)
	await _watch(35)
	check(absf(absf(player.position.z - from.z) - player.defensive_step_distance) < 0.15,
		"El esquive en guardia recorre la viga (%.2f m)" % absf(player.position.z - from.z))
	var before: float = player.stamina
	from = player.position
	await _double(outward)
	await _watch(35)
	check(player.position.distance_to(from) < 0.05 and player.stamina >= before, "Hacia el vacío no esquiva ni gasta estamina")
	for keys in [[outward], [KEY_S, KEY_A], [KEY_W, KEY_D]]:
		from = player.position
		for code in keys:
			key(code, true)
		await _watch(2)
		key(KEY_SPACE, true)
		await _watch(4)
		key(KEY_SPACE, false)
		for code in keys:
			key(code, false)
		await _watch(35)
		var moved := absf(player.position.z - from.z)
		if keys.size() == 2:
			check(absf(moved - player.defensive_step_distance) < 0.2, "La diagonal con Espacio sigue la viga (%.2f m)" % moved)
		elif across:
			pass # W + Espacio sigue siendo un salto; se comprueba en test_dodge.
		else:
			check(moved < 0.1, "Un lado con Espacio no sale de la viga")
		if across and keys.size() == 1:
			await _on_beam(across)
			_button(MOUSE_BUTTON_RIGHT, false)
			_button(MOUSE_BUTTON_RIGHT, true)
			await _watch(25)
	check(player._melee.guard.active, "Conserva la guardia")
	_stayed("Esquive")
	_button(MOUSE_BUTTON_RIGHT, false)


func _shots() -> void:
	await _on_beam()
	tap(KEY_1)
	_button(MOUSE_BUTTON_RIGHT, true)
	await _watch(20)
	check(player._weapons.pose.aim == 1.0, "Apunta sobre la viga")
	var ammo: int = player._weapons.ammo.pistol
	_click()
	await _watch(10)
	check(player._weapons.ammo.pistol == ammo - 1, "Dispara sobre la viga")
	_stayed("Disparo")
	_button(MOUSE_BUTTON_RIGHT, false)


## Un golpe recibido sí puede sacar de la viga: la guía no absorbe el empuje.
func _hits() -> void:
	for blocked in [false, true]:
		await _on_beam()
		if blocked:
			_button(MOUSE_BUTTON_RIGHT, true)
			await frames(30)
		var attacker := Node3D.new()
		stage.add_child(attacker)
		attacker.position = player.position + (Vector3.FORWARD if blocked else Vector3.LEFT)
		var hit := MeleeController.Hit.new()
		hit.attacker = attacker
		hit.source = _dummy(Vector3(20, 0, 20))._melee
		hit.direction = Vector3.RIGHT if not blocked else Vector3.BACK
		hit.trauma = 4.0
		hit.posture = 5.0
		hit.knockback = 3.0
		hit.hitstun = 0.35
		var result: int = player.receive_melee_hit(hit)
		var pushed := 0.0
		for i in 30:
			await physics_frame
			pushed = maxf(pushed, absf(player.position.x))
		if blocked:
			check(result != Guard.Result.HIT and pushed < 0.05, "Bloquear evita que el golpe lo saque (%d, %.2f)" % [result, pushed])
			_button(MOUSE_BUTTON_RIGHT, false)
		else:
			check(result == Guard.Result.HIT and pushed > 0.10, "Sin bloquear el golpe lo empuja de lado (%.2f)" % pushed)


## La embestida de carrera no arrastra al vacío si se mira hacia fuera.
func _lunge() -> void:
	await _on_beam(true)
	player._melee.press(&"attack", Vector2.UP, true)
	await _watch(60)
	_stayed("Embestida hacia el vacío")
