extends SceneTree
## godot --headless --fixed-fps 60 --script tools/test_tackle_run.gd
## Carrera de tackles: reparto de las oleadas, rivales, obstáculos, puntos, vidas y
## récord. Con el nombre de una sección (reparto, rivales, maniobras, carga, obstaculos,
## puntos, ciclo, caidas) solo se ejecuta esa; así se pueden lanzar en paralelo:
## godot ... --script tools/test_tackle_run.gd -- rivales

const Run = preload("res://scenes/tackle_run.tscn")
const PlayerScene = preload("res://scenes/player.tscn")
const Keys = preload("res://scripts/bots/bot_input.gd")
const Catalog = preload("res://scripts/tackle_run/wave_catalog.gd")
const Technique = preload("res://scripts/tackle_run/technique.gd")
const Brain = preload("res://scripts/tackle_run/tackler_brain.gd")
const Abilities = preload("res://scripts/player/abilities/ability_catalog.gd")
const PATIENT := 0.999
## Esperas antes de salir (s) con las que se prueban los obstáculos móviles.
const WAITS := [0.0, 0.5, 1.0, 1.5, 2.0]

var failures := 0
var checks := 0
var run
var player
var keys: Keys
## Cada proceso guarda el suyo: nunca el récord de verdad.
var record_path := "user://test_tackle_run_%d.cfg" % OS.get_process_id()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(11)
	var sections := {"reparto": _layout, "rivales": _tacklers, "maniobras": _moves, "carga": _rams, "obstaculos": _obstacles, "puntos": _points, "ciclo": _cycle, "caidas": _single_fall}
	var chosen := OS.get_cmdline_user_args()
	for section in sections:
		if chosen.is_empty() or section in chosen:
			await sections[section].call()
	if is_instance_valid(run):
		run.free()
	check(Engine.time_scale == 1.0, "Al salir, el juego vuelve a su velocidad")
	if FileAccess.file_exists(record_path):
		DirAccess.remove_absolute(record_path)
	await process_frame
	print("Carrera de tackles. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


## Espera a que se cumpla la condición. Devuelve false si se agota el tiempo (s).
func until(condition: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


## Partida nueva en esa oleada, con el corredor manejado desde la prueba.
func open(wave := 1, lives := 3) -> void:
	if is_instance_valid(run):
		run.free()
	run = Run.instantiate()
	run.record_path = record_path
	run.starting_wave = wave
	run.starting_lives = lives
	player = run.get_node("Player")
	keys = Keys.new()
	player.add_child(keys)
	player.movement_input = keys
	root.add_child(run)


## Sin rivales que estorben: fuera de la pista y de la simulación.
func clear_tacklers() -> void:
	for brain: Brain in run.brains:
		brain.body.process_mode = Node.PROCESS_MODE_DISABLED
		brain.body.position = Vector3(0, 80, 0)


## Un solo rival de ese tipo en `z`, con la pista despejada y el corredor en z = 20.
func duel(kind: Catalog.Tackler, z := 0.0, sharpness := 0.0) -> Brain:
	open()
	clear_tacklers()
	run._course.build([])
	var brain: Brain = run.brains[0]
	brain.body.process_mode = Node.PROCESS_MODE_INHERIT
	var tackler := {"kind": kind, "place": Vector3(0, 0, z), "zone": Vector2(-34, 26)}
	brain.body.respawn(tackler.place, PI)
	brain.reset(tackler, sharpness)
	player.respawn(Vector3(0, 0, 20), 0.0)
	return brain


func sprint() -> void:
	keys.move = Vector2.UP
	keys.set_held(&"sprint", true)


# =============================================================================

func _layout() -> void:
	for number in range(1, 41):
		var wave := Catalog.wave(number)
		var label := "Oleada %d: " % number
		check(str(wave) == str(Catalog.wave(number)), label + "repetirla da la misma pista")
		check(not wave.tacklers.is_empty() and wave.tacklers.size() <= Catalog.MAX_TACKLERS, label + "número de rivales")
		for tackler in wave.tacklers:
			var place: Vector3 = tackler.place
			check(absf(place.x) < Catalog.HALF_WIDTH - 1.0, label + "el rival cabe entre los muros")
			check(place.z >= tackler.zone.x and place.z <= tackler.zone.y, label + "el rival empieza en su tramo")
			check(place.z < Catalog.START_Z - 8.0 and place.z > Catalog.GOAL_Z, label + "hay sitio para arrancar")
			for obstacle in wave.obstacles:
				check(absf(place.z - obstacle.z) >= float(Catalog.CLEARANCE[obstacle.kind]) - 0.01, label + "nadie espera dentro de un obstáculo")
		for obstacle in wave.obstacles:
			var reach: float = Catalog.CLEARANCE[obstacle.kind]
			check(obstacle.z + reach < Catalog.START_Z and obstacle.z - reach > Catalog.GOAL_Z, label + "los obstáculos quedan entre la salida y la meta")
	check(Catalog.wave(1).tacklers.size() < Catalog.wave(8).tacklers.size() and Catalog.wave(8).tacklers.size() < Catalog.wave(16).tacklers.size(), "Cada vez hay más rivales")
	check(Catalog.wave(1).sharpness == 0.0 and Catalog.wave(30).sharpness == 1.0, "Y afinan más, con un tope")


func _tacklers() -> void:
	open()
	check(run.brains.size() == 2 and player.inventory.items().is_empty(), "La primera oleada trae dos rivales y las manos vacías")
	for brain: Brain in run.brains:
		check(not brain.body.is_processing_input(), "El teclado del jugador no llega a los rivales")
	await frames(60)
	check(player.global_position.distance_to(run.SPAWN) < 0.2 and run.brains.all(func(b: Brain) -> bool: return b.state == Brain.State.WAIT), "Nadie sale a por ti hasta que te acercas")
	for kind in Catalog.KINDS:
		var brain := duel(kind)
		var warned := [0]
		sprint()
		var fell := await until(func() -> bool:
			if brain.state == Brain.State.WINDUP:
				warned[0] += 1
			return run.state != run.State.RUNNING, 9.0)
		check(fell and run.state == run.State.FALLEN and run.lives == 2, "%s: ir recto termina en tackle y cuesta una vida" % brain.kind.name)
		check(warned[0] >= 12, "%s: avisa antes de lanzarse (%d cuadros)" % [brain.kind.name, warned[0]])
	# El tope de lanzamientos a la vez.
	open(1)
	run.brains[0].state = Brain.State.WINDUP
	check(not run.may_commit(run.brains[1]) and run.may_commit(run.brains[0]), "Al principio se lanzan de uno en uno")
	run.wave.attackers = 2
	check(run.may_commit(run.brains[1]), "Más adelante, de dos en dos")
	# Un muro en medio.
	open(3)
	check(not run.clear_way(Vector3(-5, 1, 4), Vector3(-5, 1, -6)) and run.clear_way(Vector3(run.wave.obstacles[0].x, 1, 4), Vector3(run.wave.obstacles[0].x, 1, -6)), "El muro tapa y el hueco no")


## Cada maniobra, `delay` segundos después del aviso, contra un guardián de frente.
func _moves() -> void:
	open()
	for move in [Abilities.Acrobatics.ROLL, Abilities.Acrobatics.WALL_JUMP, Abilities.Acrobatics.AIR_FLIP, Abilities.Acrobatics.WALL_RUN]:
		check(player.abilities.can_perform(move), "La carrera trae la acrobacia %d" % move)
	for move in [&"dodge", &"slide", &"roll"]:
		var brain := duel(Catalog.Tackler.GUARD)
		var got: Array[StringName] = []
		brain.dodged.connect(func(technique: StringName) -> void: got.append(technique))
		sprint()
		check(await until(func() -> bool: return brain.state == Brain.State.WINDUP, 6.0), "El guardián avisa")
		match move:
			&"dodge":
				await frames(12)
				keys.move = Vector2.RIGHT
				keys.tap(&"jump")
				await frames(5)
				sprint()
			&"slide":
				await frames(12)
				player.bhop_speed_bonus = 3.0
				keys.set_held(&"sprint", false)
				keys.set_held(&"crouch", true)
			&"roll":
				keys.move = Vector2.RIGHT
				await until(func() -> bool: return player.velocity.x > 2.7, 1.0)
				keys.set_held(&"crouch", true)
		await until(func() -> bool: return not got.is_empty() or run.state != run.State.RUNNING, 3.0)
		check(run.state == run.State.RUNNING and got == [move], "%s libra el tackle y puntúa como tal (%s)" % [Technique.MOVES[move].name, got])
		check(run.score == Technique.MOVES[move].points, "%s vale lo suyo" % Technique.MOVES[move].name)
	# En guardia y de frente se aguanta en pie, sin puntos.
	var guard := duel(Catalog.Tackler.GUARD)
	keys.set_held(&"block-aim", true)
	var touched := [false]
	guard.body.tackle_connected.connect(func(_other: CharacterBody3D) -> void: touched[0] = true)
	keys.move = Vector2.UP
	await until(func() -> bool: return touched[0], 12.0)
	await frames(30)
	check(touched[0] and run.state == run.State.RUNNING and run.score == 0, "En guardia se aguanta el tackle, pero no puntúa")
	# Los rivales duros no pican con quien se desliza pronto.
	var hard := duel(Catalog.Tackler.GUARD, 0.0, PATIENT)
	sprint()
	await until(func() -> bool: return hard.state == Brain.State.WINDUP, 6.0)
	hard._patient = true
	player.bhop_speed_bonus = 3.0
	keys.set_held(&"sprint", false)
	keys.set_held(&"crouch", true)
	var early := [false]
	await until(func() -> bool:
		if player.is_sliding and hard.state == Brain.State.FLYING:
			early[0] = true
		return hard.state == Brain.State.FLYING or run.state != run.State.RUNNING, 3.0)
	check(not early[0] and hard.state == Brain.State.FLYING, "El rival paciente espera a que termines de deslizarte")


## Corre agachado contra ese rival con `balance` de equilibrio. Devuelve cuántos aguantó.
func ram(kind: Catalog.Tackler, balance: float) -> int:
	var brain := duel(kind)
	var resisted := [0]
	player.tackle_resisted.connect(func(other: CharacterBody3D) -> void:
		check(other == brain.body, "Se sabe a quién aguantó")
		resisted[0] += 1)
	sprint()
	await frames(20)
	keys.set_held(&"crouch", true)
	await until(func() -> bool: return brain.state == Brain.State.FLYING, 9.0)
	player.balance.current = balance
	await until(func() -> bool: return resisted[0] > 0 or run.state != run.State.RUNNING, 2.0)
	return resisted[0]


func _rams() -> void:
	for kind in Catalog.KINDS:
		var label: String = Catalog.KINDS[kind].name
		var held: int = await ram(kind, 100.0)
		var rival: CharacterBody3D = run.brains[0].body
		check(held == 1 and run.state == run.State.RUNNING and not player.is_knocked_down, "%s: corriendo agachado se aguanta" % label)
		check(player.balance.current > 30.0 and player.balance.current < 60.0, "%s: a cambio de equilibrio (%.0f)" % [label, player.balance.current])
		check(rival.is_knocked_down and player.is_stumbling, "%s: el rival sale despedido y tú trastabillas" % label)
		check(run.score == Technique.MOVES[&"ram"].points, "%s: puntúa una sola vez" % label)
		var from: float = player.global_position.z
		var fastest := [0.0]
		await until(func() -> bool:
			fastest[0] = maxf(fastest[0], player.get_horizontal_speed())
			return player.global_position.z < from - 3.0, 2.0)
		check(player.global_position.z < from - 3.0 and run.state == run.State.RUNNING, "%s: y sigues adelante" % label)
		check(fastest[0] < player.speed_run * player.crouch_run_speed_factor + 0.3, "%s: el golpe no acelera (%.1f m/s)" % [label, fastest[0]])
	check(await ram(Catalog.Tackler.GUARD, 30.0) == 0 and run.state == run.State.FALLEN, "Sin equilibrio suficiente, tumba")
	# De lado, por la espalda, trastabillando o solo agachado no se aguanta.
	for case in ["de lado", "por la espalda", "trastabillando", "quieto y agachado"]:
		var brain := duel(Catalog.Tackler.GUARD)
		sprint()
		await frames(20)
		keys.set_held(&"crouch", true)
		await frames(20)
		var motion := Vector3(0, 0, 7)
		match case:
			"de lado": motion = Vector3(7, 0, 0)
			"por la espalda": motion = Vector3(0, 0, -7)
			"trastabillando": player.receive_push(Vector3(1.5, 0, 0))
			"quieto y agachado": keys.move = Vector2.ZERO
		player.receive_tackle(motion, brain.body)
		check(player.is_knocked_down and not brain.body.is_knocked_down, "El tackle tumba %s" % case)


func _obstacles() -> void:
	# Con la maniobra correcta se pasa siempre. Las piezas móviles piden además elegir el
	# momento: basta con que alguno de los probados sirva.
	for data in [[Catalog.Obstacle.HURDLE, 0.0, [0.0]], [Catalog.Obstacle.BEAM, 0.0, [0.0]], [Catalog.Obstacle.GATE, 3.0, [0.0]],
			[Catalog.Obstacle.SWEEPER, -3.0, WAITS], [Catalog.Obstacle.PENDULUMS, 3.0, WAITS], [Catalog.Obstacle.PUSHERS, 0.0, WAITS]]:
		var crossed := false
		for delay: float in data[2]:
			crossed = await _cross(data[0], data[1], delay, true)
			if crossed:
				break
		check(crossed, "%s se puede cruzar" % Catalog.Obstacle.keys()[data[0]])
	check(not await _cross(Catalog.Obstacle.BEAM, 0.0, 0.0, false), "De pie no se pasa bajo la viga")
	var trips := [0]
	check(await _cross(Catalog.Obstacle.HURDLE, 0.0, 0.0, false, func(_speed: float) -> void: trips[0] += 1), "La valla sin saltar no detiene")
	check(trips[0] == 1 and run.lives == 3, "Pero hace tropezar, sin costar una vida")


## Corre recto por `x` contra un solo obstáculo en z = 10. Verdadero si llega al otro lado.
func _cross(kind: Catalog.Obstacle, x: float, delay: float, skilled: bool, on_trip := Callable()) -> bool:
	open()
	clear_tacklers()
	run._course.build([{"kind": kind, "z": 10.0, "x": x}])
	player.position = Vector3(x, 0, 24)
	if on_trip.is_valid():
		player.stumbled.connect(on_trip)
	await frames(int(delay * 60))
	return await until(func() -> bool:
		var left: float = player.position.z - 10.0
		var low := skilled and kind == Catalog.Obstacle.BEAM and left < 3.0 and left > -1.5
		keys.move = Vector2.UP
		keys.set_held(&"sprint", not low)
		keys.set_held(&"crouch", low)
		keys.set_held(&"jump", skilled and kind in [Catalog.Obstacle.HURDLE, Catalog.Obstacle.SWEEPER] and left < 3.4 and left > 1.5)
		return player.position.z < 0.0 or run.state != run.State.RUNNING, 8.0) and run.state == run.State.RUNNING and player.position.z < 0.0


func _points() -> void:
	open()
	clear_tacklers()
	run._on_dodged(&"dodge")
	check(run.score == 150 and run.chain == 1, "La primera esquiva vale lo suyo")
	run._on_dodged(&"dodge")
	check(run.score == 300 and run.chain == 1, "Repetir la maniobra no sube la cadena")
	run._on_dodged(&"slide")
	check(run.score == 800 and run.chain == 2, "Variar sí, y multiplica")
	for i in 8:
		run._on_dodged(&"dodge" if i % 2 == 0 else &"slide")
	check(run.chain == run.MAX_CHAIN, "La cadena tiene tope")
	var before: int = run.score
	run._on_dodged(&"")
	check(run.score == before, "Un tackle que no pasó cerca no puntúa")
	run.brains[0].body.position = player.position + Vector3(2, 0, 0)
	run._on_clashed(null, run.brains[0])
	check(run.score == before + run.CLASH_POINTS, "Que choquen entre ellos a tu lado puntúa")
	run.brains[0].body.position = player.position + Vector3(20, 0, 0)
	run._on_clashed(null, run.brains[0])
	check(run.score == before + run.CLASH_POINTS, "Lejos de ti, no")
	check(Technique.best(&"cut", &"slide") == &"slide" and Technique.best(&"slide", &"cut") == &"slide" and Technique.best(&"", &"cut") == &"cut", "Cuenta la mejor maniobra del tackle")


func _cycle() -> void:
	open(1, 2)
	clear_tacklers()
	check(run.best_score == 0 and run.best_wave == 0, "Sin récord al empezar")
	# Meta: puntos, récord y oleada siguiente.
	run.score = 1000
	player.position = Vector3(0, 0, Catalog.GOAL_Z + 1.0)
	sprint()
	check(await until(func() -> bool: return run.state == run.State.CLEARED, 2.0), "Cruzar el torii supera la oleada")
	var total: int = run.score
	check(total == 1000 + run.GOAL_POINTS + run.GOAL_POINTS_PER_WAVE + run.time_bonus() and run.time_bonus() > 0, "La meta suma por oleada y por tiempo")
	keys.release_all()
	player.knock_down(Vector3.ZERO)
	check(run.lives == 2, "Caerse después de la meta no cuesta vida")
	check(await until(func() -> bool: return run.state == run.State.RUNNING, 4.0), "Empieza la siguiente")
	await frames(2)
	check(run.wave_number == 2 and player.global_position.distance_to(run.SPAWN) < 0.3 and not player.is_knocked_down, "El corredor vuelve entero a la salida")
	check(run.brains.size() == 3 and run.brains.all(func(b: Brain) -> bool: return b.body.visible and b.body.can_process()), "Están todos los rivales de la oleada")
	# Caída: misma oleada, sin lo sumado en el intento.
	run._on_dodged(&"slide")
	check(run.score > total, "Una esquiva suma")
	player.knock_down(Vector3.ZERO)
	check(run.state == run.State.FALLEN and run.lives == 1 and run.score == total and run.chain == 0, "Caer cuesta una vida, la cadena y los puntos del intento")
	check(Engine.time_scale < 1.0, "Con cámara lenta")
	check(await until(func() -> bool: return run.state == run.State.RUNNING, 12.0) and run.wave_number == 2, "Y se repite la oleada")
	check(Engine.time_scale == 1.0, "Ya a velocidad normal")
	# Sin vidas: fin y partida nueva con Enter.
	await frames(3)
	player.knock_down(Vector3.ZERO)
	check(run.state == run.State.OVER and run.lives == 0, "Sin vidas se acaba la carrera")
	press_enter()
	check(run.state == run.State.OVER, "Un Enter apurado no la repite")
	await until(func() -> bool: return run._state_time > run.RESTART_DELAY + 0.1, 8.0)
	press_enter()
	await frames(2)
	check(run.state == run.State.RUNNING and run.wave_number == 1 and run.lives == 2 and run.score == 0, "Enter empieza otra desde cero")
	check(run.brains[2].body.visible == false and not run.brains[2].body.can_process(), "Los rivales que sobran quedan fuera de la simulación")
	check(run.best_score == total and run.best_wave == 1, "Queda el récord")
	open()
	check(run.best_score == total and run.best_wave == 1, "Y se lee al volver a abrir")
	# Cada cinco oleadas se recupera una vida, sin pasar de las iniciales.
	run.wave_number = 5
	run.lives = 1
	run._clear_wave()
	check(run.lives == 2, "La quinta oleada devuelve una vida")
	run.lives = 3
	run._clear_wave()
	check(run.lives == 3, "Sin pasar del máximo")


func press_enter() -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ENTER
		event.physical_keycode = KEY_ENTER
		event.pressed = down
		root.push_input(event)


## Un tackle de frente contra quien corre tira una sola vez: el choque no se vuelve a
## cobrar al levantarse ni al reaparecer.
func _single_fall() -> void:
	for respawns in [true, false]:
		var brain := duel(Catalog.Tackler.HUNTER)
		var falls := [0]
		player.knocked_down.connect(func() -> void: falls[0] += 1)
		sprint()
		check(await until(func() -> bool: return falls[0] > 0, 8.0), "El cazador lo derriba")
		keys.release_all()
		run.set_physics_process(false)
		Engine.time_scale = 1.0
		brain.body.process_mode = Node.PROCESS_MODE_DISABLED
		brain.body.position = Vector3(0, 80, 0)
		if respawns:
			await frames(60)
			player.respawn(Vector3(0, 0, 20), 0.0)
		else:
			check(await until(func() -> bool: return not player.is_knocked_down and not player.is_getting_up, 9.0), "Se levanta solo")
		await frames(60)
		check(falls[0] == 1 and not player.is_knocked_down, "%s no vuelve a caer" % ("Al reaparecer" if respawns else "Al levantarse"))
