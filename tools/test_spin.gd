extends "res://tools/test_abilities.gd"
## godot --headless --fixed-fps 60 --script tools/test_spin.gd
## Vueltas al encadenar (montante, alabarda y patadas, en suelo y aire), patada aérea
## con impulso y frenada de la patada en carrera.

const Melee_ = preload("res://scripts/player/melee/melee_catalog.gd")
const Kind = Melee_.Kind
const Cut = Melee_.Cut

var strikes: Array = []


func _run() -> void:
	seed(5)
	await _long_weapons()
	await _surrounded()
	await _kicks()
	await _air_kicks()
	await _running_kick()
	clear()
	await process_frame
	print("Vueltas. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _ready_with(weapon: StringName) -> void:
	await open_floor()
	strikes.clear()
	player._melee.strike_started.connect(func(_kind: int, _cut: int) -> void:
		var strike = player._melee.strike
		strikes.append({"cut": strike.cut, "spin": strike.tech.spin, "aerial": strike.tech.aerial}))
	if weapon != &"unarmed":
		player.inventory.add(weapon)
		player._weapons.select(weapon, true)
	await frames(50)


## Pulsa con esa dirección mantenida y espera a que el golpe empiece.
func _hit(action: StringName, move: Vector2) -> bool:
	var before := strikes.size()
	player.stamina = player.max_stamina
	player.movement_input.move = move
	player.movement_input.tap(action)
	var started: bool = await until(func() -> bool: return strikes.size() > before, 2.0)
	player.movement_input.move = Vector2.ZERO
	return started


func _idle() -> void:
	await until(func() -> bool: return not player._melee.strike.is_busy() and player.is_on_floor(), 4.0)
	await frames(30)


func _long_weapons() -> void:
	for weapon: StringName in [&"staff", &"hammer"]:
		await _ready_with(weapon)
		await _hit(&"attack", Vector2.LEFT)
		check(not strikes[0].spin, "%s: el primer lateral no gira" % weapon)
		await _hit(&"attack", Vector2.LEFT)
		check(strikes[1].spin and strikes[1].cut == Cut.LEFT, "%s: el segundo con A gira" % weapon)
		var most := 0.0
		while player._melee.strike.is_busy():
			most = maxf(most, player._melee.strike.spin_angle())
			await frames(1)
		check(most > PI * 1.8, "%s: hacia la izquierda, una vuelta entera (%.2f rad)" % [weapon, most])
		await _idle()
		await _hit(&"attack", Vector2.RIGHT)
		check(not strikes[2].spin, "%s: pasada la cadena vuelve a empezar" % weapon)
		await _hit(&"attack", Vector2.RIGHT)
		check(strikes[3].spin and player._melee.strike.spin_angle(1.0) < 0.0, "%s: con D gira a la derecha" % weapon)
		await _idle()
		for move: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2(-1, -1), Vector2(1, 1), Vector2.ZERO]:
			strikes.clear()
			await _hit(&"attack", Vector2.LEFT)
			await _hit(&"attack", move)
			check(not strikes[1].spin, "%s: con %s no gira" % [weapon, move])
			await _idle()


func _surrounded() -> void:
	await _ready_with(&"staff")
	var behind := spawn(Vector3(0, 0, 1.6))
	await frames(20)
	var before: float = behind.vitality.available()
	await _hit(&"attack", Vector2.LEFT)
	await until(func() -> bool: return player._melee.strike.progress() > 0.9 and player._melee.strike.phase == 3, 2.0)
	check(behind.vitality.available() == before, "Un lateral normal no alcanza a quien está detrás")
	await _hit(&"attack", Vector2.LEFT)
	await _idle()
	check(behind.vitality.available() < before, "La vuelta alcanza a quien está detrás")


func _kicks() -> void:
	await _ready_with(&"unarmed")
	await _hit(&"kick", Vector2.ZERO)
	check(not strikes[0].spin, "La primera patada no gira")
	await _hit(&"kick", Vector2.ZERO)
	check(strikes[1].spin and Melee_.travel_sign(strikes[1].cut) != 0, "La encadenada gira: %s" % [strikes[1]])
	await _idle()
	await _hit(&"kick", Vector2.ZERO)
	check(not strikes[2].spin, "Tras una pausa vuelve a ser normal")
	await _idle()


func _air_kicks() -> void:
	await _ready_with(&"unarmed")
	player.movement_input.tap(&"jump")
	check(await until(func() -> bool: return not player.is_on_floor(), 1.0), "Despega")
	var from: Vector3 = player.global_position
	await _hit(&"kick", Vector2.ZERO)
	check(strikes[0].aerial and not strikes[0].spin, "Patada en salto")
	await frames(3)
	check(player.get_horizontal_speed() > 3.5, "Se lanza al frente (%.1f m/s)" % player.get_horizontal_speed())
	await _hit(&"kick", Vector2.ZERO)
	check(strikes[1].aerial and strikes[1].spin, "La segunda, aún en el aire, gira: %s" % [strikes])
	await _idle()
	print("  dos patadas avanzan %.2f m" % from.distance_to(player.global_position))
	strikes.clear()
	await _hit(&"kick", Vector2.ZERO)
	player.movement_input.tap(&"jump")
	check(await until(func() -> bool: return not player.is_on_floor(), 1.0), "Salta desde la patada")
	await frames(3)
	await _hit(&"kick", Vector2.ZERO)
	check(strikes.size() == 2 and strikes[1].aerial and strikes[1].spin, "Patada, salto y patada: vuelta en el aire: %s" % [strikes])
	await _idle()


func _running_kick() -> void:
	await _ready_with(&"unarmed")
	player.movement_input.move = Vector2.UP
	player.movement_input.set_held(&"sprint", true)
	await frames(60)
	var running: float = player.get_horizontal_speed()
	player.movement_input.tap(&"kick")
	await frames(1)
	check(player._melee.strike.cut == Cut.THRUST, "Corriendo sale la patada en carrera")
	var start: Vector3 = player.global_position
	check(await until(func() -> bool: return player._melee.braking, 1.0), "Planta el pie")
	await frames(24)
	check(player.get_horizontal_speed() < 0.5, "Frena aunque siga corriendo (%.1f -> %.2f m/s)" % [running, player.get_horizontal_speed()])
	print("  recorre %.2f m desde que la lanza" % start.distance_to(player.global_position))
	await until(func() -> bool: return not player._melee.strike.is_busy(), 2.0)
	await frames(40)
	check(player.get_horizontal_speed() > 3.0, "Después vuelve a correr")
	player.movement_input.set_held(&"sprint", false)
	player.movement_input.move = Vector2.ZERO
