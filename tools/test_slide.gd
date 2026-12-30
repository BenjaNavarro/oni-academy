extends "res://tools/test_momentum.gd"
## godot --headless --fixed-fps 60 --script tools/test_slide.gd
## Correr y agacharse rueda; solo el bunny hop desliza. Y la barrida desde el slide.


func _run() -> void:
	await _running_rolls()
	await _hop_slides()
	await _sweeps()
	stage.free()
	await process_frame
	print("Slide y barrida. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


## Corriendo en esa dirección hasta coger velocidad.
func run_up(way: Vector2) -> void:
	player.movement_input.set_held(&"sprint", true)
	player.movement_input.move = way
	await frames(45)


## Desliza con el impulso de un bunny hop, sin tener que encadenar los saltos.
func slide() -> void:
	player.bhop_chain_count = 2
	player.bhop_speed_bonus = 4.0
	player.velocity = Vector3(0, 0, -9.0)
	player.movement_input.set_held(&"crouch", true)
	await frames(3)


func _running_rolls() -> void:
	for way: Vector2 in [Vector2.UP, Vector2.LEFT, Vector2.RIGHT]:
		await open()
		await run_up(way)
		player.movement_input.set_held(&"crouch", true)
		await frames(3)
		check(player.is_rolling and not player.is_sliding, "Corriendo, C rueda (%s)" % way)
		player.movement_input.release_all()
		check(await until(func() -> bool: return not player.is_rolling and not player.is_crouching, 1.5), "Y se levanta al soltar")
	# Recién soltado Shift, la carrera todavía cuenta.
	await open()
	await run_up(Vector2.UP)
	player.movement_input.set_held(&"sprint", false)
	player.movement_input.move = Vector2.ZERO
	player.movement_input.set_held(&"crouch", true)
	await frames(3)
	check(player.is_rolling and not player.is_sliding, "Al soltar Shift también rueda")


func _hop_slides() -> void:
	await open()
	await run_up(Vector2.UP)
	await slide()
	check(player.is_sliding and not player.is_rolling, "Con impulso de bunny hop, C desliza")
	check(is_zero_approx(player.bhop_speed_bonus), "El slide consume la cadena")
	# C pulsada en el aire: se desliza al caer.
	await open()
	await run_up(Vector2.UP)
	player.bhop_chain_count = 2
	player.bhop_speed_bonus = 4.0
	player.global_position.y = 0.6
	player.velocity = Vector3(0, 1.0, -9.0)
	await frames(2)
	player.movement_input.set_held(&"crouch", true)
	check(await until(func() -> bool: return player.is_sliding, 1.0), "C mantenida en el salto desliza al aterrizar")


func _sweeps() -> void:
	# De pie y en el camino: cae.
	await open(3.0)
	await run_up(Vector2.ZERO)
	await slide()
	var stamina: float = player.stamina
	await until(func() -> bool: return other.global_position.z > player.global_position.z - 2.0, 0.6)
	player.movement_input.tap(&"kick")
	await frames(3)
	check(player._slide_kick.busy and player.stamina < stamina, "La barrida sale y cuesta estamina")
	check(await until(func() -> bool: return other.is_knocked_down, 0.5), "A toda velocidad derriba a quien pilla de pie")
	check(hits.size() == 1, "Y le da una sola vez (%d)" % hits.size())
	check(not player._slide_kick.press(), "Un intento por slide")
	# Demasiado pronto no alcanza.
	await open(7.0)
	await slide()
	player.movement_input.tap(&"attack")
	await frames(30)
	check(hits.is_empty() and not other.is_knocked_down, "Lanzada de lejos, falla")
	# Saltando pasa por debajo.
	await open(2.0)
	await slide()
	other.global_position.y = 0.9
	other.velocity = Vector3(0, 2.0, 0)
	player.movement_input.tap(&"kick")
	await frames(12)
	check(hits.is_empty(), "Quien salta la esquiva")
	# Cubierto agachado se para y el slide pierde el impulso.
	await open(2.2)
	other.movement_input.set_held(&"crouch", true)
	other.movement_input.set_held(&"block-aim", true)
	await frames(30)
	await slide()
	player.movement_input.tap(&"kick")
	await until(func() -> bool: return not hits.is_empty(), 0.5)
	check(not hits.is_empty() and hits[0].result != player._melee.Guard.Result.HIT, "La guardia agachada la para")
	check(not other.is_knocked_down, "Sin caer")
	# Con un arma cuerpo a cuerpo el clic también barre.
	await open(2.2, &"katana")
	await slide()
	player.movement_input.tap(&"attack")
	await frames(3)
	check(player._slide_kick.busy, "Con katana, el clic barre")
	# Con un arma de fuego el clic sigue disparando; V barre.
	await open(0.0, &"pistol")
	await slide()
	player.movement_input.tap(&"attack")
	await frames(2)
	check(not player._slide_kick.busy, "Con pistola, el clic no barre")
	player.movement_input.tap(&"kick")
	await frames(2)
	check(player._slide_kick.busy, "V sí barre")
