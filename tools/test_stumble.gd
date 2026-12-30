extends "res://tools/test_object_carry.gd"
## godot --headless --fixed-fps 60 --script tools/test_stumble.gd
## Desequilibrio: tropiezos, empujones, tackles y choques, y cuándo terminan en caída.

const BotInput = preload("res://tools/test_player_modules.gd").BotInput
const Obstacle = preload("res://scripts/obstacles/moving_obstacle.gd")
const Corridor = preload("res://scripts/obstacles/wall_corridor.gd")

var bot: BotInput
var trips: Array[float] = []


func _run() -> void:
	await _walking()
	await _running_heights()
	await _dashing()
	await _not_an_obstacle()
	await _while_stumbling()
	await _recovery_roll()
	await _fast_fall()
	await _second_hurdle()
	await _jumping_and_crouching()
	await _shoved()
	await _squeezed()
	await _tackled()
	await _crashes()
	await _hopping_crashes()
	await _sliding_wall()
	await _corridor()
	stage.free()
	await process_frame
	print("Tropiezo. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _stage() -> void:
	if stage:
		stage.free()
	stage = Node3D.new()
	box(Vector3(0, -0.5, 0), Vector3(40, 1, 60))
	player = PlayerScene.instantiate()
	player.scale = Vector3.ONE
	bot = BotInput.new()
	player.movement_input = bot
	player.add_child(bot)
	stage.add_child(player)
	root.add_child(stage)
	trips = []
	player.stumbled.connect(func(speed: float): trips.append(speed))


## Valla delante del personaje (mira a -Z), de `height` metros.
func _hurdle(height: float, z := -4.0, depth := 0.12) -> void:
	box(Vector3(0, height * 0.5, z), Vector3(4, height, depth))


func _go(sprint: bool) -> void:
	await frames(10)
	bot.move = Vector2(0, -1)
	bot.held.assign([&"sprint"] if sprint else [])


## Avanza hasta el primer tropiezo (o el límite de cuadros).
func _until_trip(limit := 180) -> bool:
	for i in limit:
		await physics_frame
		if not trips.is_empty():
			return true
	return false


func _walking() -> void:
	_stage()
	_hurdle(0.25)
	await _go(false)
	await frames(180)
	check(trips.is_empty(), "Caminando contra la valla no se tropieza")
	check(player.global_position.z > -4.0, "Y la valla lo detiene (z=%.2f)" % player.global_position.z)


func _running_heights() -> void:
	for height in [0.12, 0.25, 0.4, 0.48]:
		for depth in [0.06, 0.6]:
			_stage()
			_hurdle(height, -4.0, depth)
			await _go(true)
			var tag := "%.2f m, fondo %.2f" % [height, depth]
			check(await _until_trip(), "Corriendo tropieza (%s)" % tag)
			check(player.is_stumbling and not player.is_knocked_down, "Tropieza sin caerse (%s)" % tag)
			check(player.balance.current < player.balance.max_posture and player.posture.ratio() == 1.0, "Pierde equilibrio, no postura (%s)" % tag)
			var peak := 0.0
			var frames_left := 0
			while player.is_stumbling and frames_left < 120:
				await physics_frame
				frames_left += 1
				peak = maxf(peak, player._stumble_pose.weight)
			bot.move = Vector2.ZERO
			await frames(40)
			check(trips.size() == 1, "Un solo tropiezo por valla (%s: %d)" % [tag, trips.size()])
			check(peak > 0.9, "La pose llega a verse (%.2f)" % peak)
			check(player.global_position.z < -4.0 - depth * 0.5, "Pasa por encima (%s: z=%.2f)" % [tag, player.global_position.z])
			check(player.is_on_floor() and not player.is_stumbling, "Recupera el paso (%s)" % tag)
			check(player._stumble_pose.weight == 0.0, "La pose se retira")


## Esquivar hacia una valla es tropezar, no chocar: cuesta equilibrio y no postura, tanto al
## principio del brinco como al final.
func _dashing() -> void:
	for sprint in [true, false]:
		for height in [0.15, 0.25, 0.45]:
			for lead in [0.8, 3.0]:
				_stage()
				_hurdle(height, -6.0, 0.14)
				await _go(sprint)
				for i in 300:
					await physics_frame
					if player.global_position.z < -5.5 + lead:
						break
				player._start_dodge(&"move_forward", 1.0 / 60.0)
				check(player.is_dodging, "Esquiva")
				var tag := "%.2f m, a %.1f m, %s" % [height, lead, "corriendo" if sprint else "andando"]
				check(await _until_trip(40), "Esquivando contra la valla tropieza (%s)" % tag)
				check(player.is_stumbling and not player.is_knocked_down and not player.is_dashing, "Trastabilla sin caerse (%s)" % tag)
				var lowest := 1.0
				var balance := 1.0
				for i in 80:
					await physics_frame
					lowest = minf(lowest, player.posture.ratio())
					balance = minf(balance, player.balance.ratio())
				check(lowest == 1.0 and balance < 0.6, "Pierde equilibrio, no postura (%s: %.2f y %.2f)" % [tag, balance, lowest])
				check(player.global_position.z < -6.1 and trips.size() == 1, "Pasa por encima con un solo tropiezo (%s)" % tag)

	# Contra un muro sigue siendo un choque.
	_stage()
	box(Vector3(0, 1.5, -3), Vector3(6, 3, 0.4))
	await _go(true)
	await frames(20)
	player._start_dodge(&"move_forward", 1.0 / 60.0)
	await frames(40)
	check(trips.is_empty() and player.posture.ratio() < 1.0, "Esquivar contra un muro sí quita postura")


func _not_an_obstacle() -> void:
	for height in [0.04, 0.6, 1.2]:
		_stage()
		_hurdle(height)
		await _go(true)
		await frames(120)
		check(trips.is_empty(), "No se tropieza con %.2f m (z=%.2f)" % [height, player.global_position.z])
	# Correr por suelo plano tampoco.
	_stage()
	await _go(true)
	await frames(150)
	check(trips.is_empty() and player.global_position.z < -8.0, "En plano corre sin tropezar")


func _while_stumbling() -> void:
	_stage()
	_hurdle(0.3)
	await _go(true)
	check(await _until_trip(), "Tropieza")
	var direction: Vector3 = player._stumble.direction
	bot.move = Vector2(1, 0)
	bot.emit_action(&"jump", true)
	bot.emit_action(&"bow", true)
	bot.emit_action(&"attack", true)
	await frames(8)
	check(not player.is_charging and not player._melee.is_busy, "Sin salto ni golpes mientras tropieza")
	check(not player._hands_free() and not player.set_inventory_open(true), "Sin manos ni inventario")
	var motion := Vector3(player.velocity.x, 0, player.velocity.z)
	check(motion.normalized().dot(direction) > 0.99, "La inercia manda: la tecla lateral no desvía")
	check(player.active_model_animation.begins_with("runtime/running") or player.active_model_animation.begins_with("runtime/walking"),
		"Sigue dando pasos (%s)" % player.active_model_animation)


func _recovery_roll() -> void:
	_stage()
	player.abilities.set_rank(&"acrobatics", 1)
	_hurdle(0.25)
	await _go(true)
	check(await _until_trip(), "Tropieza")
	var before: float = player.balance.current
	var stamina: float = player.stamina
	await frames(5)
	bot.held.assign([&"sprint", &"crouch"])
	bot.emit_action(&"crouch", true)
	var rolled := false
	for i in 60:
		await physics_frame
		rolled = rolled or player.is_rolling
	check(rolled and not player.is_stumbling, "C convierte el tropiezo en rodada")
	check(player.stamina < stamina, "La rodada cuesta estamina")
	check(player.balance.current > before, "Y salva equilibrio (%.0f -> %.0f)" % [before, player.balance.current])


func _fast_fall() -> void:
	_stage()
	player.speed_run = 9.0
	_hurdle(0.3, -9.0)
	await _go(true)
	check(await _until_trip(240), "A toda velocidad tropieza")
	check(trips[0] >= player.trip_fall_speed, "Con velocidad de caída (%.1f m/s)" % trips[0])
	check(player.is_knocked_down and player._ragdoll.is_active, "Y se va al suelo")
	bot.move = Vector2.ZERO
	var top := 0.0
	var n := 0
	while (player.is_knocked_down or player.is_getting_up) and n < 500:
		await physics_frame
		n += 1
		if player._ragdoll.is_active:
			top = maxf(top, player._ragdoll.average_speed())
	check(n < 500 and top < 15.0, "Se levanta y el ragdoll no explota (%.1f m/s)" % top)
	check(player.global_position.z < -8.5, "Cae hacia delante (z=%.2f)" % player.global_position.z)


func _second_hurdle() -> void:
	_stage()
	_hurdle(0.2, -4.0)
	_hurdle(0.45, -5.7)
	await _go(true)
	check(await _until_trip(), "Primer tropiezo")
	for i in 90:
		await physics_frame
		if trips.size() > 1:
			break
	check(trips.size() == 2 and player.is_knocked_down, "Tropezar otra vez sin recuperarse termina en caída (%d)" % trips.size())


func _jumping_and_crouching() -> void:
	# A tiempo y apurado, soltando el salto ya contra la valla.
	for takeoff in [-2.8, -3.4]:
		_stage()
		_hurdle(0.25, -5.0)
		await _go(true)
		for i in 180:
			await physics_frame
			if player.global_position.z < takeoff:
				break
		bot.held.assign([&"sprint", &"jump"])
		bot.emit_action(&"jump", true)
		await frames(12)
		bot.held.assign([&"sprint"])
		bot.released.assign([&"jump"])
		bot.emit_action(&"jump", false)
		await frames(1)
		bot.released.clear()
		await frames(60)
		check(trips.is_empty() and player.global_position.z < -5.5,
			"Saltando la valla desde z=%.1f no se tropieza (z=%.2f)" % [takeoff, player.global_position.z])

	_stage()
	_hurdle(0.25)
	await frames(10)
	bot.emit_action(&"crouch", true)
	bot.held.assign([&"crouch", &"sprint"])
	bot.move = Vector2(0, -1)
	await frames(180)
	check(trips.is_empty(), "Agachado no se tropieza")


func _shoved() -> void:
	_stage()
	await frames(10)
	check(not player.receive_push(Vector3(0.4, 0, 0)), "Un roce lento no desequilibra")
	check(player.receive_push(Vector3(2.0, 0, 0)), "Un empujón sí")
	check(player.is_stumbling and not player.is_knocked_down, "Trastabilla sin caerse")
	var lost: float = player.balance.max_posture - player.balance.current
	player.receive_push(Vector3(2.0, 0, 0))
	check(is_equal_approx(player.balance.max_posture - player.balance.current, lost), "El mismo empujón sostenido no cuesta dos veces")
	await frames(20)
	check(player.global_position.x > 0.35, "Se va hacia donde lo empujan (x=%.2f)" % player.global_position.x)
	check(player._stumble_pose.weight > 0.8, "Con la pose de desequilibrio")
	await frames(70)
	check(not player.is_stumbling and player.is_on_floor(), "Y se recompone")

	_stage()
	await frames(10)
	player.receive_push(Vector3(2.0, 0, 0))
	bot.move = Vector2(0, -1)
	await frames(25)
	check(player.global_position.z < -0.2, "Empujado aún puede avanzar algo (z=%.2f)" % player.global_position.z)


func _squeezed() -> void:
	_stage()
	await frames(10)
	var fell_at := 0
	for i in range(1, 9):
		player.receive_push(Vector3(2.0 if i % 2 else -2.0, 0, 0))
		await frames(14)
		if player.is_knocked_down:
			fell_at = i
			break
	check(fell_at >= 3 and fell_at <= 5, "Rebotando entre ambos lados acaba cayendo (empujón %d)" % fell_at)


## Deja al personaje en el aire lanzándose contra un rival a `distance` metros.
func _rival(distance: float) -> CharacterBody3D:
	var other: CharacterBody3D = PlayerScene.instantiate()
	other.scale = Vector3.ONE
	var input := BotInput.new()
	other.movement_input = input
	other.add_child(input)
	other.position = Vector3(0, 0, -distance)
	other.rotation.y = PI
	stage.add_child(other)
	return other


func _tackled() -> void:
	_stage()
	var other := _rival(2.2)
	await frames(15)
	check(player._start_dive(), "Se lanza")
	bot.emit_action(&"attack", true)
	check(player.is_tackling, "En tackle")
	var fell := false
	for i in 60:
		await physics_frame
		fell = fell or other.is_knocked_down
	check(fell, "El tackle derriba al rival")

	_stage()
	other = _rival(3.0)
	await frames(15)
	other.movement_input.emit_action(&"block-aim", true)
	await frames(20)
	check(other._melee.guard.active, "El rival se cubre")
	check(other.receive_tackle(Vector3(0, 0, -6)), "Recibe el tackle en guardia")
	var from: float = other.position.z
	await frames(60)
	check(other._melee.guard.active and not other.is_knocked_down, "De frente y cubierto, aguanta en pie sin bajar la guardia")
	check(from - other.position.z > 1.0, "Pero el tackle lo arrastra (%.2f m)" % (from - other.position.z))
	check(other.balance.ratio() < 1.0 and other.posture.ratio() == 1.0, "Y le quita equilibrio, no postura")


func _crashes() -> void:
	_stage()
	box(Vector3(0, 1.5, -4), Vector3(6, 3, 0.4))
	await _go(true)
	var reeled := false
	for i in 110:
		await physics_frame
		reeled = reeled or player.is_stumbling
	check(reeled and not player.is_knocked_down, "Chocar corriendo contra un muro lo hace rebotar")

	_stage()
	box(Vector3(0, 1.5, -9), Vector3(6, 3, 0.4))
	player.speed_run = 12.0
	await _go(true)
	var down := false
	for i in 150:
		await physics_frame
		down = down or player.is_knocked_down
	check(down, "Contra un muro a toda velocidad se cae")

	_stage()
	box(Vector3(0, 1.5, -2), Vector3(6, 3, 0.4))
	await _go(false)
	await frames(120)
	check(not player.is_stumbling and not player.is_knocked_down, "Caminar contra un muro no desequilibra")


## Contra un muro en pleno bunny hop se pierden postura y equilibrio; en un salto suelto,
## solo postura.
func _hopping_crashes() -> void:
	for hops in [1, 3]:
		_stage()
		await _go(true)
		await frames(40)
		for hop in hops:
			bot.held.append(&"jump")
			bot.action_pressed.emit(&"jump")
			await frames(12 if hop == 0 else 5)
			bot.held.erase(&"jump")
			bot.released.append(&"jump")
			bot.action_released.emit(&"jump")
			for i in 30:
				if not player.is_on_floor():
					break
				await physics_frame
			if hop < hops - 1:
				for i in 120:
					if player.is_on_floor():
						break
					await physics_frame
		check(not player.is_on_floor() and (player.bhop_chain_count > 0) == (hops > 1), "Lleva %d saltos en cadena" % player.bhop_chain_count)
		box(player.global_position + Vector3(0, 0.5, -1.4), Vector3(6, 6, 0.4))
		var posture := 1.0
		var balance := 1.0
		for i in 30:
			await physics_frame
			posture = minf(posture, player.posture.ratio())
			balance = minf(balance, player.balance.ratio())
			if player.is_on_floor():
				break
		check(posture < 1.0, "Pierde postura (%.2f)" % posture)
		if hops > 1:
			check(balance < 1.0, "Y equilibrio (%.2f)" % balance)
		else:
			check(balance == 1.0, "Un salto suelto no le quita equilibrio (%.2f)" % balance)


func _wall(x: float, amplitude: float, period: float) -> AnimatableBody3D:
	var body := Obstacle.new()
	body.motion = Obstacle.Motion.SLIDE
	body.axis = Vector3.RIGHT
	body.amount = amplitude
	body.period = period
	body.knockdown_speed = 3.5
	body.position = Vector3(x, 0, 0)
	var collider := CollisionShape3D.new()
	collider.shape = BoxShape3D.new()
	collider.shape.size = Vector3(1.0, 1.55, 3.0)
	collider.position = Vector3(0, 0.775, 0)
	body.add_child(collider)
	stage.add_child(body)
	return body


func _sliding_wall() -> void:
	_stage()
	await frames(5)
	# Parte lejos y llega avanzando a 1,9 m/s sobre el jugador, quieto.
	_wall(-1.9, 1.2, 4.0)
	var staggered := false
	var fell := false
	var braced := 0.0
	for i in 100:
		await physics_frame
		staggered = staggered or player.is_stumbling
		fell = fell or player.is_knocked_down
		braced = maxf(braced, player._stumble_pose.brace[0])
	check(staggered and not fell, "Una pared que avanza lo hace trastabillar sin tumbarlo")
	check(braced > 0.9, "Apoya la mano izquierda en la pared (%.2f)" % braced)
	check(player.global_position.x > 0.3, "Y lo empuja (x=%.2f)" % player.global_position.x)


func _corridor() -> void:
	_stage()
	var corridor := Corridor.new()
	corridor.position = Vector3(0, 0, -10)
	stage.add_child(corridor)
	await frames(10)
	bot.move = Vector2(0, -1)
	var staggers := 0
	var falls := 0
	var was_stumbling := false
	var was_down := false
	var lowest := 0.0
	var fastest := 0.0
	for i in 1500:
		await physics_frame
		staggers += int(player.is_stumbling and not was_stumbling)
		falls += int(player.is_knocked_down and not was_down)
		was_stumbling = player.is_stumbling
		was_down = player.is_knocked_down
		lowest = minf(lowest, player.global_position.y)
		if player._ragdoll.is_active:
			fastest = maxf(fastest, player._ragdoll.average_speed())
		if player.global_position.z < -18.5:
			break
	print("Pasillo: trastabilleos=%d caídas=%d z=%.1f ragdoll=%.1f" % [staggers, falls, player.global_position.z, fastest])
	check(staggers >= 2, "En el pasillo se trastabilla varias veces (%d)" % staggers)
	check(player.global_position.z < -18.5, "Y se puede cruzar (z=%.1f)" % player.global_position.z)
	check(lowest > -0.3 and fastest < 15.0, "Nadie atraviesa el suelo ni explota (y=%.2f, %.1f m/s)" % [lowest, fastest])
