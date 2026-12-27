extends "res://tools/test_abilities.gd"
## godot --headless --fixed-fps 60 --script tools/test_air_strikes.gd
## Golpes en el aire: puños, armas, escudo y patada, uno por salto; el siguiente sale al
## caer; hieren más con velocidad, y despegar no corta un golpe de mano ya empezado. Con el
## nombre de una sección (manos, largas, reglas, caida, pesadas, voltereta) solo se ejecuta esa.

const Melee_ = preload("res://scripts/player/melee/melee_catalog.gd")
const Kind = Melee_.Kind
const Cut = Melee_.Cut

var strikes: Array = []


func _run() -> void:
	seed(11)
	var chosen := OS.get_cmdline_user_args()
	if chosen.is_empty() or "manos" in chosen:
		await _every_weapon([&"unarmed", &"knife", &"baton", &"katana"])
	if chosen.is_empty() or "largas" in chosen:
		await _every_weapon([&"staff", &"hammer", &"shield", &"kick"])
	if chosen.is_empty() or "reglas" in chosen:
		_numbers()
		await _one_per_jump()
		await _directions()
		await _rush()
		await _takeoff()
	if chosen.is_empty() or "caida" in chosen:
		await _plunge()
	if chosen.is_empty() or "pesadas" in chosen:
		await _heavies()
	if chosen.is_empty() or "voltereta" in chosen:
		await _flip()
		await _flip_limits()
	clear()
	await process_frame
	print("Golpes aéreos. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


## `weapon` en la mano principal, o &"shield" con las manos libres. Ya en el suelo.
func arm(weapon: StringName) -> void:
	await open_floor()
	strikes.clear()
	player._melee.strike_started.connect(func(kind: int, cut: int) -> void:
		strikes.append([kind, cut, player._melee.strike.tech.aerial]))
	if weapon == &"shield":
		player.inventory.add(&"shield")
		player._off_hand.choose(&"shield")
	else:
		if weapon != &"unarmed":
			player.inventory.add(weapon)
		player._weapons.select(weapon, true)
	await frames(50)


func jump() -> void:
	player.movement_input.tap(&"jump")
	check(await until(func() -> bool: return not player.is_on_floor() and player.velocity.y > 1.0, 1.0), "Despega")


func land() -> void:
	check(await until(func() -> bool: return player.is_on_floor(), 3.0), "Aterriza")


func _numbers() -> void:
	for kind: int in [Kind.PUNCH, Kind.BATON, Kind.STAFF, Kind.BASH, Kind.KICK]:
		var ground := Melee_.technique(kind, Cut.STRAIGHT)
		var air := Melee_.technique(kind, Cut.STRAIGHT, false, true)
		var label: String = Kind.keys()[kind]
		check(air.stamina > ground.stamina and air.topple > ground.topple and air.posture > ground.posture, "%s: en el aire empuja más y cansa más" % label)
		check(air.trample > 0.0 and air.overhead and not air.low_attack, "%s: atraviesa parte de la guardia" % label)
		check(air.trauma >= ground.trauma, "%s: no hiere menos" % label)
	check(Melee_.rush_factor(0.0) == 1.0 and Melee_.rush_factor(4.0) == 1.0 and Melee_.rush_factor(50.0) == 1.5, "La velocidad suma hasta la mitad")


func _every_weapon(weapons: Array[StringName]) -> void:
	for weapon in weapons:
		await arm(&"unarmed" if weapon == &"kick" else weapon)
		var away: float = {&"staff": 1.55, &"hammer": 1.75, &"kick": 1.15}.get(weapon, 1.12)
		var rival := spawn(Vector3(0, 0, -away))
		await frames(10)
		var before: float = rival.vitality.available()
		var stamina: float = player.stamina
		await jump()
		await until(func() -> bool: return player.velocity.y < 0.5, 1.0)
		player.movement_input.tap({&"shield": &"function", &"kick": &"kick"}.get(weapon, &"attack"))
		await frames(1)
		check(strikes.size() == 1 and strikes[0][2], "%s golpea en el aire: %s" % [weapon, strikes])
		check(player.stamina < stamina, "%s cuesta estamina" % weapon)
		if weapon not in [&"shield", &"kick"]:
			check(strikes.size() == 1 and strikes[0][1] == Cut.DOWN, "%s: sin dirección, hacia abajo" % weapon)
		check(player._melee.staff_step.first_side == 0, "%s: sin pasos en el aire" % weapon)
		check(await until(func() -> bool: return player.is_on_floor() and not player._melee.strike.is_busy(), 2.0), "%s: cae y termina" % weapon)
		print("  %s: %.1f de daño" % [weapon, before - rival.vitality.available()])
		check(rival.vitality.available() < before, "%s alcanza al rival" % weapon)


func _one_per_jump() -> void:
	await arm(&"unarmed")
	await jump()
	player.movement_input.tap(&"attack")
	await frames(3)
	player.movement_input.tap(&"kick")
	await frames(2)
	check(strikes.size() == 1, "Un golpe por salto")
	await land()
	await frames(40)
	check(strikes.size() == 2 and strikes[1][0] == Kind.KICK and not strikes[1][2], "El segundo espera a caer: %s" % [strikes])
	await frames(40)
	await jump()
	player.movement_input.tap(&"attack")
	await frames(1)
	check(strikes.size() == 3 and strikes[2][2], "Otro salto, otro golpe")


func _directions() -> void:
	for turn in [[Vector2.LEFT, Cut.LEFT], [Vector2.RIGHT, Cut.RIGHT], [Vector2.DOWN, Cut.UP], [Vector2.UP, Cut.DOWN]]:
		await arm(&"katana")
		await jump()
		player.movement_input.move = turn[0]
		player.movement_input.tap(&"attack")
		await frames(1)
		check(strikes.size() == 1 and strikes[0][1] == turn[1] and strikes[0][2], "Dirección en el aire: %s" % [strikes])


## El mismo golpe, quieto en el salto y cayendo desde alto.
func _rush() -> void:
	var hurt: Array[float] = []
	for height: float in [0.9, 2.6]:
		await arm(&"katana")
		var rival := spawn(Vector3(0, 0, -1.15))
		await frames(10)
		var before: float = rival.vitality.available()
		player.position.y = height
		player.velocity = Vector3.ZERO
		await until(func() -> bool: return player.global_position.y < (0.95 if height < 1.0 else 1.7) and not player.is_on_floor(), 3.0)
		player.movement_input.tap(&"attack")
		await frames(50)
		hurt.append(before - rival.vitality.available())
	print("  katana: %.1f en un salto, %.1f al caer" % hurt)
	check(hurt[0] > 0.0 and hurt[1] > hurt[0] * 1.15, "Cayendo rápido hiere más: %s" % [hurt])


func _takeoff() -> void:
	for weapon: StringName in [&"unarmed", &"staff"]:
		await arm(weapon)
		player.movement_input.tap(&"attack")
		await frames(4)
		player.velocity.y = 4.0
		player.position.y += 0.15
		await frames(4)
		check(not player.is_on_floor() and player._melee.strike.is_busy(), "%s: despegar no corta el golpe" % weapon)
		check(player._melee.staff_step.first_side == 0, "%s: pero sí el paso" % weapon)
	await arm(&"unarmed")
	player.movement_input.tap(&"kick")
	await frames(4)
	player.velocity.y = 4.0
	player.position.y += 0.15
	await frames(4)
	check(not player._melee.strike.is_busy(), "La patada pierde el apoyo")


## Salto cargado hacia delante y clic con W: `charge` pasos con Espacio apretado, y `wait`
## pasos ya en el aire antes de atacar.
func leap(charge := 45, wait := 6, move := Vector2.UP) -> void:
	player.movement_input.set_held(&"jump", true)
	await frames(charge)
	player.movement_input.move = move
	player.movement_input.set_held(&"jump", false)
	check(await until(func() -> bool: return not player.is_on_floor() and player.velocity.y > 1.0, 1.0), "Despega")
	await frames(wait)
	player.movement_input.tap(&"attack")
	await frames(1)


func plunged() -> bool:
	return player._melee.strike.is_busy() and player._melee.strike.tech.plunge


## La caída del montante: cuándo sale, que espera al suelo, lo que hiere y lo que cuesta.
func _plunge() -> void:
	var slams: Array = []
	var watch := func() -> void:
		slams.clear()
		player._melee.slammed.connect(func(point: Vector3, force: float) -> void: slams.append([point, force]))
	await arm(&"staff")
	watch.call()
	await leap()
	var melee = player._melee
	check(plunged() and strikes.back()[1] == Cut.DOWN, "Salto cargado, W y clic: caída")
	check(-player.velocity.z >= Melee_.LEAP_SPEED - 0.01, "Se lanza al frente: %s" % player.velocity)
	player.movement_input.move = Vector2.RIGHT
	var high := 0
	while not player.is_on_floor() and high < 200:
		high += 1
		if player.velocity.y > -2.0:
			check(melee.strike.phase == melee.Strike.Phase.WINDUP, "Con la espada en alto hasta acercarse al suelo")
		await physics_frame
	check(absf(player.velocity.x) < 0.5, "Lanzado, no se cambia de rumbo")
	await frames(8)
	check(slams.size() == 1 and absf(slams[0][0].y) < 0.12 and slams[0][0].z < player.global_position.z - 0.8, "Se clava delante, una vez: %s" % [slams])
	check(melee.strike.phase == melee.Strike.Phase.RECOVER and melee.strike.planted_at >= 0.0 and melee.plunging, "Y se queda clavada")
	check(player.get_horizontal_speed() < 0.5, "Frena en seco")
	player.movement_input.move = Vector2.LEFT
	player.movement_input.tap(&"jump")
	await frames(6)
	check(player.is_on_floor() and not player.is_dashing and plunged(), "Clavada, ni salta ni esquiva")
	player.movement_input.move = Vector2.ZERO
	check(await until(func() -> bool: return not melee.strike.is_busy(), 2.0), "Termina")
	check(not player.is_hard_landing and slams.size() == 1, "Sin aterrizaje forzoso")

	# Lo que no la hace salir.
	for case in [["Un toque de Espacio", &"staff", 3, Vector2.UP], ["Sin W", &"staff", 45, Vector2.ZERO], ["En diagonal", &"staff", 45, Vector2(1, -1)],
			["Con los puños", &"unarmed", 45, Vector2.UP]]:
		await arm(case[1])
		await leap(case[2], 6, case[3])
		check(strikes.size() == 1 and strikes[0][2] and not player._melee.committed, "%s da el golpe aéreo normal" % case[0])

	# No se apunta sola: solo hiere lo que queda bajo la hoja, y más desde más alto.
	var hurt := {}
	for case in [["llano", 0.0, 0.0], ["alto", 3.0, 0.0], ["a un lado", 0.0, 1.6]]:
		await arm(&"staff")
		watch.call()
		if case[1] > 0.0:
			box(Vector3(0, case[1] - 0.25, 0), Vector3(1.5, 0.5, 1.5))
			player.position.y = case[1]
			await frames(10)
		var launch := box(Vector3(60, 0, 0), Vector3.ONE)
		await leap(45, 6)
		var fall := player.velocity.y as float
		var drop: float = player.global_position.y
		var g: float = -player.get_gravity().y
		var flight := (fall + sqrt(fall * fall + 2.0 * g * drop)) / g
		var rival := spawn(player.global_position * Vector3(1, 0, 1) + Vector3(case[2], 0, player.velocity.z * flight - 1.45), PI)
		launch.queue_free()
		await frames(1)
		var before: float = rival.vitality.available()
		check(await until(func() -> bool: return player.is_on_floor(), 3.0), "Cae (%s)" % case[0])
		await frames(10)
		hurt[case[0]] = before - rival.vitality.available()
		if case[0] == "alto":
			check(rival.is_knocked_down, "Desde alto lo tira")
			print("  fuerza al caer desde 3 m: %.2f; daño propio: %.1f" % [slams[0][1] if slams else 0.0, player.max_vitality - player.vitality.available()])
			check(player.max_vitality - player.vitality.available() < 10.0, "Clavar la espada amortigua la caída")
	print("  caída: ", hurt)
	check(hurt["llano"] > 40.0 and hurt["alto"] > hurt["llano"] * 1.15, "Hiere mucho, y más desde alto")
	check(hurt["a un lado"] == 0.0, "No busca al rival")

	# Bloquearla no basta: empuja y desequilibra.
	await arm(&"staff")
	var guard := spawn(Vector3(0, 0, -4.6), PI)
	await frames(5)
	guard.movement_input.set_held(&"block-aim", true)
	await frames(20)
	var balance: float = guard.balance.current
	var life: float = guard.vitality.available()
	await leap()
	await until(func() -> bool: return player.is_on_floor(), 3.0)
	await frames(8)
	print("  bloqueada: %.1f de daño, %.1f de equilibrio, a %.2f m" % [life - guard.vitality.available(), balance - guard.balance.current, player.global_position.distance_to(guard.global_position)])
	check(guard.balance.current < balance, "Bloqueada, arrolla")
	check(life - guard.vitality.available() < 25.0, "Pero la guardia para casi todo el daño")

	# Desviarla sí la corta: la espada no llega a clavarse y no queda en la caída.
	await arm(&"staff")
	watch.call()
	guard = spawn(Vector3(0, 0, -4.6), PI)
	await frames(5)
	await leap()
	var swing = player._melee.strike
	await until(func() -> bool: return swing.phase == swing.Phase.ACTIVE, 3.0)
	guard.movement_input.set_held(&"block-aim", true)
	life = guard.vitality.available()
	await until(func() -> bool: return player._melee.stagger_left > 0.0, 0.5)
	check(player._melee.stagger_left > 0.0 and not player._melee.plunging, "Desviarla la corta")
	check(guard.vitality.available() == life, "Y no hiere")


## Alabarda y maza caen igual que el montante, cada una con su peso.
func _heavies() -> void:
	var hurt := {}
	var stuck := {}
	for weapon: StringName in [&"hammer", &"staff", &"baton"]:
		await arm(weapon)
		var slams: Array = []
		player._melee.slammed.connect(func(point: Vector3, _force: float) -> void: slams.append(point))
		# Donde caerá la punta: la alabarda llega más lejos que la maza.
		var rival := spawn(Vector3(0, 0, player.global_position.z - {&"hammer": 6.2, &"staff": 5.9, &"baton": 5.3}[weapon]), PI)
		await frames(10)
		var before: float = rival.vitality.available()
		await leap()
		check(plunged() and not player._melee.flipping, "%s: caída" % weapon)
		check(await until(func() -> bool: return player.is_on_floor(), 3.0), "%s: cae" % weapon)
		await frames(10)
		check(slams.size() == 1 and absf(slams[0].y) < 0.15 and slams[0].z < player.global_position.z - 0.4, "%s: golpea el suelo delante, una vez: %s" % [weapon, slams])
		hurt[weapon] = before - rival.vitality.available()
		var held := 0
		while player._melee.plunging and held < 200:
			held += 1
			await physics_frame
		stuck[weapon] = held
		check(await until(func() -> bool: return not player._melee.strike.is_busy(), 2.0), "%s: termina" % weapon)
	print("  caídas: ", hurt, "; clavadas (pasos): ", stuck)
	check(hurt[&"hammer"] > hurt[&"baton"] and hurt[&"baton"] > 20.0, "Todas hieren, y más la más pesada: %s" % [hurt])
	check(stuck[&"hammer"] > stuck[&"staff"] and stuck[&"staff"] > stuck[&"baton"], "Cuanto más pesa, más tarda en salir: %s" % [stuck])


## La voltereta de las ligeras: pasa por encima, corta una vez y cae a su espalda.
func _flip() -> void:
	for weapon: StringName in [&"katana", &"knife"]:
		await arm(weapon)
		var melee = player._melee
		var rival := spawn(Vector3(0, 0, player.global_position.z - 2.4), PI)
		var other := spawn(Vector3(0.55, 0, player.global_position.z - 2.4), PI)
		await frames(10)
		var hits: Array = []
		melee.hit_landed.connect(func(target: Node3D, _result: int) -> void: hits.append(target))
		var before: float = rival.vitality.available() + other.vitality.available()
		await leap()
		check(melee.flipping and not plunged() and strikes.back()[1] == Cut.DOWN, "%s: salto cargado, W y clic: voltereta" % weapon)
		var heading := player.velocity.normalized() as Vector3
		player.movement_input.move = Vector2.RIGHT
		var upside := false
		var top := 0.0
		var over := INF
		var turned := 0
		while not player.is_on_floor() and turned < 200:
			turned += 1
			if melee.flipping:
				check(absf(player.velocity.x) < 0.5 and heading.z < 0.0, "%s: girando no se cambia de rumbo" % weapon)
				check(player._hands_free(), "%s: la voltereta no suelta el arma" % weapon)
				var up: Vector3 = player._weapons.pose.tumble * Vector3.UP
				upside = upside or up.y < -0.8
				if absf(player.global_position.z - rival.global_position.z) < 0.3:
					over = minf(over, player.global_position.y)
			top = maxf(top, player.global_position.y)
			await physics_frame
		var dealt: float = before - rival.vitality.available() - other.vitality.available()
		print("  voltereta con %s: %.1f de daño, pies a %.2f m sobre el rival, cae a %.2f m detrás" % [weapon, dealt, over, rival.global_position.z - player.global_position.z])
		check(upside, "%s: da la vuelta entera" % weapon)
		check(over > 1.4 and over < 10.0 and top < 2.6, "%s: lo pasa por encima: %.2f" % [weapon, over])
		check(hits.size() == 1 and dealt > 10.0, "%s: corta a uno solo: %d" % [weapon, hits.size()])
		check(rival.global_position.z - player.global_position.z > 1.0, "%s: cae a su espalda" % weapon)
		check(not rival.is_knocked_down and not player.is_knocked_down, "%s: nadie acaba en el suelo" % weapon)
		await frames(4)
		check(not player.is_hard_landing and not melee.committed, "%s: cae listo para seguir" % weapon)
		player.movement_input.move = Vector2.ZERO
		await frames(60)
		check(player.get_collision_exceptions().is_empty() and rival.get_collision_exceptions().is_empty(), "%s: después vuelven a chocar" % weapon)


## Sin sitio para girar, con dos armas, contra una guardia o desviada.
func _flip_limits() -> void:
	# Cayendo deprisa junto al suelo no da tiempo: golpe aéreo de siempre, y no frena la caída.
	await arm(&"katana")
	player.position.y = 6.0
	player.velocity = Vector3.ZERO
	await until(func() -> bool: return player.global_position.y < 1.2, 3.0)
	player._charged_leap = true
	player.movement_input.move = Vector2.UP
	await frames(1)
	var falling: float = player.velocity.y
	player.movement_input.tap(&"attack")
	await frames(1)
	check(strikes.size() == 1 and not player._melee.committed and player.velocity.y <= falling, "Sin tiempo, golpe aéreo normal: %s" % [strikes])
	# Con altura sí, pero sin recuperar impulso.
	await arm(&"katana")
	player.position.y = 9.0
	player.velocity = Vector3.ZERO
	await until(func() -> bool: return player.velocity.y < -5.0, 3.0)
	player._charged_leap = true
	player.movement_input.move = Vector2.UP
	await frames(1)
	falling = player.velocity.y
	player.movement_input.tap(&"attack")
	await frames(1)
	check(player._melee.flipping and player.velocity.y <= falling, "Cayendo desde alto gira, sin frenar la caída")

	# Con un arma en cada mano salta la principal, le toque a quien le toque.
	await arm(&"katana")
	player.inventory.add(&"knife")
	player._off_hand.choose(&"knife")
	await frames(40)
	player._melee._alternate = 1
	player._melee._combat_time = 3.0
	await leap()
	check(player._melee.flipping and not player._melee.strike.tech.off_hand, "Con dos armas, salta la principal")

	# Bloqueada no hiere apenas, pero se pasa igual al otro lado.
	for parry in [false, true]:
		await arm(&"katana")
		var guard := spawn(Vector3(0, 0, player.global_position.z - 2.4), PI)
		await frames(5)
		if not parry:
			guard.movement_input.set_held(&"block-aim", true)
			await frames(20)
		var life: float = guard.vitality.available()
		await leap()
		if parry:
			await until(func() -> bool: return player._melee.strike.phase == player._melee.strike.Phase.ACTIVE, 1.0)
			guard.movement_input.set_held(&"block-aim", true)
		await until(func() -> bool: return player._melee.stagger_left > 0.0 or player.is_on_floor(), 2.0)
		if parry:
			check(player._melee.stagger_left > 0.0 and not player._melee.flipping, "Desviada, la voltereta se corta")
			check(guard.vitality.available() == life, "Y no hiere")
		else:
			check(life - guard.vitality.available() < 8.0, "La guardia para casi todo: %.1f" % (life - guard.vitality.available()))
		await until(func() -> bool: return player.is_on_floor(), 2.0)
		check(guard.global_position.z - player.global_position.z > 0.5, "Cae al otro lado")
		player.movement_input.move = Vector2.ZERO
		await frames(80)
		check(player.global_position.y < 0.1 and guard.global_position.y < 0.1 and player.get_collision_exceptions().is_empty(), "Y nadie se queda encima de nadie")
