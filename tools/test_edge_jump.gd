extends "res://tools/test_object_carry.gd"
## godot --headless --fixed-fps 60 --script tools/test_edge_jump.gd
## Saltar desde una orilla con el cilindro apoyado a medias y al pasar el borde.

const BotInput = preload("res://tools/test_player_modules.gd").BotInput
## El cilindro del personaje mide 0,5 m de radio: con el centro pasado la orilla
## ningún pie tiene suelo y el borde lo empuja hacia el vacío.
const EDGE := -2.0


func _run() -> void:
	await _from_rim()
	await _charged_from_rim()
	await _running_off()
	await _no_input()
	stage.free()
	await process_frame
	print("Salto en orillas. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


## Salida con techo en 1.0 y orilla en z=-2; destino con techo `target` desde z=-3.5.
func _course(pos: Vector3, target: float) -> BotInput:
	if stage:
		stage.free()
	stage = Node3D.new()
	box(Vector3(0, -0.5, 0), Vector3(90, 1, 90))
	box(Vector3(0, 0.5, 2.0), Vector3(4, 1, 8))
	box(Vector3(0, target * 0.5, -8.5), Vector3(4, target, 10))
	player = PlayerScene.instantiate()
	player.scale = Vector3.ONE
	player.position = pos
	var bot := BotInput.new()
	player.movement_input = bot
	player.add_child(bot)
	stage.add_child(player)
	root.add_child(stage)
	return bot


func _jump(bot: BotInput, hold: int) -> void:
	bot.held.append(&"jump")
	bot.action_pressed.emit(&"jump")
	await frames(hold)
	bot.held.erase(&"jump")
	bot.released.assign([&"jump"])
	bot.action_released.emit(&"jump")
	await frames(1)
	bot.released.clear()


func _peak(steps: int) -> float:
	var peak := -INF
	for i in steps:
		await physics_frame
		peak = maxf(peak, player.global_position.y)
	return peak


func _from_rim() -> void:
	# Con el centro del cilindro pasado la orilla, el borde empuja hacia el vacío.
	for past in [0.05, 0.15, 0.3]:
		var bot := _course(Vector3(0, 1.0, EDGE - past), 1.2)
		await frames(6)
		bot.move = Vector2.UP
		bot.held.assign([&"move_forward"])
		await _jump(bot, 8)
		var peak := await _peak(50)
		check(peak > 1.15, "Salto corto con el centro %.2f m pasado la orilla (pico %.2f)" % [past, peak])
		if past < 0.2:
			check(player.global_position.y > 1.15, "Llega a la plataforma de enfrente desde %.2f m pasado la orilla" % past)


func _charged_from_rim() -> void:
	# Cargar quieto en la orilla: el borde no lo empuja mientras se prepara.
	for past in [0.05, 0.15, 0.3]:
		var bot := _course(Vector3(0, 1.0, EDGE - past), 1.5)
		stage.get_child(2).position.z = -30.0
		await frames(2)
		bot.held.append(&"jump")
		bot.action_pressed.emit(&"jump")
		await frames(40)
		check(player.is_on_floor() and player.is_charging, "Carga en la orilla sin caer, centro %.2f m pasado" % past)
		bot.held.erase(&"jump")
		bot.released.assign([&"jump"])
		bot.action_released.emit(&"jump")
		await frames(1)
		bot.released.clear()
		var peak := await _peak(50)
		check(peak > 2.0, "Salto cargado desde la orilla, centro %.2f m pasado (pico %.2f)" % [past, peak])


func _running_off() -> void:
	# Pulsar justo en la orilla y soltar ya en el aire todavía salta.
	for sprint in [false, true]:
		var bot := _course(Vector3(0, 1.0, 2.5), 1.2)
		await frames(5)
		bot.move = Vector2.UP
		bot.held.assign([&"move_forward"] + ([&"sprint"] if sprint else []))
		for i in 240:
			await physics_frame
			if player.global_position.z <= EDGE - 0.05:
				break
		await _jump(bot, 12)
		await frames(50)
		check(player.global_position.y > 1.15, "Saltar al pasar la orilla %s" % ("esprintando" if sprint else "caminando"))


func _no_input() -> void:
	# Sin saltar, el borde sigue dejando caer al personaje.
	var bot := _course(Vector3(0, 1.0, EDGE - 0.15), 1.2)
	stage.get_child(2).position.z = -30.0
	await frames(60)
	check(player.global_position.y < 0.5, "Sin saltar, la orilla deja caer al personaje")
	# Mantener Espacio más que el margen al caer cancela la carga.
	bot = _course(Vector3(0, 1.0, EDGE - 0.2), 1.2)
	stage.get_child(2).position.z = -30.0
	await frames(5)
	bot.move = Vector2.UP
	bot.held.assign([&"move_forward"])
	bot.held.append(&"jump")
	bot.action_pressed.emit(&"jump")
	for i in 120:
		await physics_frame
		if not player.is_on_floor() and player.global_position.y < 0.8:
			break
	check(not player.is_charging, "Pasado el margen en el aire, la carga se cancela")
	bot.held.erase(&"jump")
	bot.released.assign([&"jump"])
	await frames(1)
	bot.released.clear()
	var peak := await _peak(30)
	check(peak < 0.8, "Soltar tarde no salta desde el aire")
