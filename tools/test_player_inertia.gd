extends SceneTree
## Regresión del impulso horizontal. Ejecutar con --headless --script tools/test_player_inertia.gd.

const Player = preload("res://scripts/player.gd")
const BunnyHop = preload("res://scripts/player/bunny_hop.gd")
const STEP := 1.0 / 60.0
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	var player := Player.new()
	var locomotion = player._locomotion
	var settings = player._locomotion_settings()
	var run: float = player.speed_run
	var forward := Vector3.FORWARD * run
	var velocity: Vector3 = locomotion.move(Vector3.ZERO, Vector3.FORWARD, run, true, STEP, settings)
	check(velocity.z < -0.4, "El arranque sigue respondiendo desde el primer paso")
	for frame in 60:
		velocity = locomotion.move(velocity, Vector3.FORWARD, run, true, STEP, settings)
	check(velocity.is_equal_approx(forward), "La carrera alcanza su velocidad configurada")

	velocity = locomotion.move(forward, Vector3.BACK, run, true, STEP, settings)
	check(velocity.z < -4.0 and velocity.z > forward.z, "Invertir input frena antes de retroceder")
	var reversal_time := STEP
	while velocity.z < 0.0 and reversal_time < 2.0:
		velocity = locomotion.move(velocity, Vector3.BACK, run, true, STEP, settings)
		reversal_time += STEP
	check(reversal_time > 0.25 and reversal_time < 0.7, "La inversión de carrera tiene un frenado perceptible y acotado")
	for frame in 60:
		velocity = locomotion.move(velocity, Vector3.BACK, run, true, STEP, settings)
	check(velocity.is_equal_approx(Vector3.BACK * run), "Tras frenar se alcanza la carrera hacia atrás")

	velocity = locomotion.move(forward, Vector3.RIGHT, run, true, STEP, settings)
	check(velocity.z < -4.0 and velocity.x > 0.0 and velocity.x < 1.0, "El giro lateral conserva avance y empieza a tomar la nueva dirección")
	var bounded_speed := true
	for frame in 90:
		velocity = locomotion.move(velocity, Vector3.RIGHT, run, true, STEP, settings)
		bounded_speed = bounded_speed and velocity.length() <= run + 0.001
	check(bounded_speed and velocity.is_equal_approx(Vector3.RIGHT * run), "El giro lateral termina sin ganar velocidad extra")

	var fast := Vector3.FORWARD * player.bhop_max_speed
	var fast_reversal_time := 0.0
	while fast.z < 0.0 and fast_reversal_time < 2.0:
		fast = locomotion.move(fast, Vector3.BACK, run, true, STEP, settings)
		fast_reversal_time += STEP
	check(fast_reversal_time > reversal_time + 0.25, "El impulso acumulado necesita más tiempo para invertir el rumbo")
	var diagonal := Vector3(1, 0, -1).normalized() * run
	var straight := forward
	for frame in 15:
		straight = locomotion.move(straight, Vector3.ZERO, run, true, STEP, settings)
		diagonal = locomotion.move(diagonal, Vector3.ZERO, run, true, STEP, settings)
	check(is_equal_approx(straight.length(), diagonal.length()), "Soltar controles frena igual en diagonal y en línea recta")
	check(straight.length() > 0.0 and straight.length() < run, "Soltar controles no detiene al personaje instantáneamente")
	for frame in 60:
		straight = locomotion.move(straight, Vector3.ZERO, run, true, STEP, settings)
	check(straight.is_zero_approx(), "El frenado llega a reposo sin deslizamiento permanente")
	velocity = locomotion.move(forward, Vector3.FORWARD, player.speed_base, true, STEP, settings)
	check(velocity.length() < run and velocity.length() > player.speed_base, "Soltar sprint reduce gradualmente la velocidad")
	settings.ground_turn_acceleration = 4.0
	var heavy: Vector3 = locomotion.move(forward, Vector3.RIGHT, run, true, STEP, settings)
	settings.ground_turn_acceleration = 24.0
	var agile: Vector3 = locomotion.move(forward, Vector3.RIGHT, run, true, STEP, settings)
	check(heavy.distance_to(forward) < agile.distance_to(forward), "El ajuste de tracción permite regular la inercia")
	settings = player._locomotion_settings()

	var air_start := Vector3(0, 3, -run)
	velocity = locomotion.move(air_start, Vector3.BACK, run, false, STEP, settings)
	check(velocity.z < 0.0 and velocity.y == air_start.y, "El control aéreo conserva impulso y velocidad vertical")
	velocity = locomotion.move(air_start, Vector3.ZERO, run, false, STEP, settings)
	check(velocity == air_start, "Sin input aéreo se conserva la trayectoria ordinaria")
	var reference := Vector3.ZERO
	for fps in [30, 60, 120]:
		velocity = air_start
		for frame in fps:
			velocity = locomotion.move(velocity, Vector3.RIGHT, run, false, 1.0 / fps, settings)
		if fps == 30:
			reference = velocity
		else:
			check(velocity.distance_to(reference) < 0.0001, "Control aéreo estable a %d pasos por segundo" % fps)
	velocity = locomotion.move(air_start, Vector3.RIGHT, run, false, 2.0, settings)
	check(velocity.x <= run and velocity.z <= 0.0, "Un paso largo no sobrepasa la velocidad objetivo en el aire")

	var hop_settings = player._bhop_settings()
	for input_dir in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN]:
		var hop := BunnyHop.new()
		var launch = hop.launch("perfect", input_dir, true, Basis.IDENTITY, Vector3(0, -9.8, 0), hop_settings, forward)
		check(is_zero_approx(launch.velocity.x) and launch.velocity.z < 0.0, "Bhop conserva rumbo al despegar con input " + str(input_dir))
		if input_dir == Vector2.UP:
			check(-launch.velocity.z > run, "El bhop alineado conserva su impulso adicional")
		else:
			check(is_equal_approx(-launch.velocity.z, run), "Girar en el despegue no genera velocidad adicional")
		check(launch.velocity.y > 0.0, "El bhop conserva su salto vertical")

	var hop := BunnyHop.new()
	hop.bhop_speed_bonus = player.bhop_max_speed - run
	var boosted := Vector3(0, 3, -player.bhop_max_speed)
	var response: float = player.air_control * player.air_control_lerp_multiplier
	for direction in [Vector3.RIGHT, Vector3.BACK]:
		velocity = hop.air_velocity(boosted, direction, -direction.z, true, STEP, hop_settings, response)
		check(velocity.z < -8.0 and velocity.y == boosted.y, "Bhop aéreo no redirige de golpe el impulso: " + str(direction))
	for fps in [30, 60, 120]:
		velocity = boosted
		for frame in fps:
			velocity = hop.air_velocity(velocity, Vector3.RIGHT, 0.0, true, 1.0 / fps, hop_settings, response)
		if fps == 30:
			reference = velocity
		else:
			check(velocity.distance_to(reference) < 0.0001, "Control de bhop estable a %d pasos por segundo" % fps)
	velocity = hop.air_velocity(boosted, Vector3.BACK, -1.0, true, STEP, hop_settings, response)
	hop.bhop_speed_bonus = 0.0
	velocity = locomotion.move(velocity, Vector3.BACK, player.speed_base, false, STEP, settings)
	check(velocity.z < -8.0, "Perder el bonus bhop no elimina el impulso restante")
	# Este Player se prueba fuera del árbol. No pasa por _ready(), donde
	# los modificadores normalmente quedan como hijos del esqueleto.
	for modifier in [player._push_pose, player._stumble_pose, player._off_hand_pose, player._gear]:
		if is_instance_valid(modifier) and not modifier.get_parent():
			modifier.free()
	player.free()
	print("Pruebas de inercia. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)
