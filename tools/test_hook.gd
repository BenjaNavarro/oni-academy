extends SceneTree
## godot --headless --fixed-fps 60 --script tools/test_hook.gd
## Gancho de balanceo: fuerza, arco, fallos, péndulo, subida al borde y lo que lo interrumpe.

const SwingHook = preload("res://scripts/player/swing_hook.gd")
const ItemPickup = preload("res://scripts/inventory/item_pickup.gd")

var failures := 0
var checks := 0
var world: Node3D
var p: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func tap(code: Key) -> void:
	key(code, true)
	key(code, false)


## Una muesca de la rueda hacia arriba: siguiente objeto de la mano secundaria.
func wheel() -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_WHEEL_UP
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func wait_frames(n: int) -> void:
	for i in n:
		await process_frame


## Espera a que se cumpla, con tope de pasos.
func until(done: Callable, frames: int) -> bool:
	for i in frames:
		if done.call():
			return true
		await process_frame
	return done.call()


func box(at: Vector3, size: Vector3, body: PhysicsBody3D = StaticBody3D.new()) -> PhysicsBody3D:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	body.position = at
	world.add_child(body)
	return body


## Con la cuerda ya en la mano secundaria, salvo que se pida otra cosa.
func start(at := Vector3.ZERO, items := {}, rope := true) -> void:
	world = Node3D.new()
	box(Vector3(0, -0.5, 0), Vector3(80, 1, 80))
	p = preload("res://scenes/player.tscn").instantiate()
	p.scale = Vector3.ONE
	p.position = at
	p.starting_items = items.merged({&"rope": 1}) if rope else items
	world.add_child(p)
	root.add_child(world)
	# Con más cosas en el inventario, la cuerda no es la primera de la rueda.
	for i in 6:
		if rope and not p.has_rope():
			wheel()


func finish() -> void:
	for code in [KEY_F, KEY_W, KEY_A, KEY_S, KEY_D, KEY_C, KEY_SPACE, KEY_SHIFT, KEY_E]:
		key(code, false)
	world.queue_free()
	await wait_frames(2)


## Gira la cámara hasta que el lanzamiento salga en esa dirección.
func face(direction: Vector3) -> void:
	for i in 4:
		var now := SwingHook.launch_direction(p, p.player_camera)
		p.rotate_y(wrapf(atan2(-direction.x, -direction.z) - atan2(-now.x, -now.z), -PI, PI))
		p.camera_mount.rotation.x += asin(clampf(direction.y, -1.0, 1.0)) - asin(clampf(now.y, -1.0, 1.0))


## Dirección con la que el arco pasa por `point`, o cero si no alcanza. `lob`: por arriba.
func arc(point: Vector3, power: float, lob: bool) -> Vector3:
	var to := point - SwingHook.launch_point(p)
	var flat := to.slide(Vector3.UP)
	var d := flat.length()
	var v := SwingHook.launch_speed(power)
	var g: float = p.get_gravity().length()
	var root_of := pow(v, 4) - g * (g * d * d + 2.0 * to.y * v * v)
	if root_of < 0.0:
		return Vector3.ZERO
	var angle := atan2(v * v + sqrt(root_of) * (1.0 if lob else -1.0), g * d)
	return flat.normalized() * cos(angle) + Vector3.UP * sin(angle)


## La fuerza justa para llegar a `point` por arriba.
func power_for(point: Vector3) -> float:
	for i in 101:
		if arc(point, i / 100.0, true) != Vector3.ZERO:
			return minf(1.0, i / 100.0 + 0.04)
	return 1.0


## Lanza como un jugador: mantiene F, corrige la mira mientras carga y la suelta.
func hurl(point: Vector3, power: float, lob := true) -> void:
	face(arc(point, power, lob))
	key(KEY_F, true)
	for i in 200:
		await process_frame
		var way := arc(point, maxf(power, p._hook.charge), lob)
		if way != Vector3.ZERO:
			face(way)
		if p._hook.charge >= power:
			break
	key(KEY_F, false)


## Por encima de un borde, para que la cuerda lo traiga; `point`, donde cae.
func lob(point: Vector3) -> void:
	await hurl(point, power_for(point))


func _run() -> void:
	# Segundos simulados, no de reloj.
	create_timer(300.0).timeout.connect(func() -> void:
		push_error("La prueba no terminó")
		quit(1))
	# Con nombres tras `--` corre solo esas partes, p. ej. `-- item map`.
	var parts := {"item": test_item, "hands": test_hands, "throw": test_throw, "swing": test_swing, "climb": test_climb,
		"rope": test_rope, "interruptions": test_interruptions, "landing": test_landing, "map": test_map}
	var chosen := OS.get_cmdline_user_args()
	for part in parts:
		if chosen.is_empty() or part in chosen:
			await parts[part].call()
	print("Gancho · %d comprobaciones · %d fallos" % [checks, failures])
	quit(1 if failures else 0)


## Detrás del travesaño de casi todas las pruebas: la cuerda cae sobre él.
const OVER := Vector3(0, 9.0, -5.9)


## Sin la cuerda en la mano secundaria no hay gancho.
func test_item() -> void:
	start(Vector3.ZERO, {}, false)
	box(Vector3(0, 9, -5), Vector3(8, 0.4, 0.4))
	await wait_frames(6)
	key(KEY_F, true)
	await wait_frames(6)
	check(not p._hook.aiming, "Sin cuerda, F no apunta")
	key(KEY_F, false)
	await wait_frames(60)
	check(not p._hook.active, "Ni lanza")
	p.inventory.add(&"rope", 1)
	await wait_frames(2)
	check(p._gear.pieces[&"rope"].visible, "Guardada se ve en la cadera")
	key(KEY_F, true)
	await wait_frames(2)
	check(not p._hook.aiming, "Llevarla en el inventario no basta")
	key(KEY_F, false)
	await wait_frames(60)
	wheel()
	await wait_frames(3)
	check(p.has_rope() and p._off_hand_pose.model.visible and not p._gear.pieces[&"rope"].visible, "Elegida pasa a la mano")
	key(KEY_F, true)
	await wait_frames(20)
	check(p._hook.aiming and p._hook.charge > 0.1, "Con ella en la mano, F carga el lanzamiento")
	# Cambiar de objeto apuntando.
	wheel()
	await wait_frames(2)
	check(not p.has_rope() and not p._hook.aiming, "Cambiar la mano secundaria deja de apuntar")
	key(KEY_F, false)
	await wait_frames(3)
	check(not p._hook.active, "Y ya no lanza")
	await wait_frames(60)
	p.toggle_off_hand(&"rope")
	check(p.has_rope(), "El menú de inventario también la elige")
	await lob(OVER)
	check(await until(func() -> bool: return p._hook.latched, 150), "Se clava")
	wheel()
	await wait_frames(2)
	check(not p._hook.active, "Guardarla recoge el gancho")
	p.toggle_off_hand(&"rope")
	await wait_frames(2)
	await lob(OVER)
	await until(func() -> bool: return p._hook.latched, 150)
	p.drop_item(&"rope", 1)
	await wait_frames(3)
	check(not p.has_rope() and not p._hook.active, "Soltarla también")
	await finish()


## La cuerda convive con un arma de una mano; una de dos la guarda.
func test_hands() -> void:
	start(Vector3.ZERO, {&"katana": 1, &"rifle": 1})
	box(Vector3(0, 9, -5), Vector3(8, 0.4, 0.4))
	await wait_frames(6)
	tap(KEY_6)
	await wait_frames(60)
	check(p._weapons.equipped == &"katana" and p.has_rope(), "Va junto a un arma de una mano")
	face(Vector3(0, 0.6, -0.8))
	key(KEY_F, true)
	await wait_frames(25)
	var rig: Skeleton3D = p.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	var side := "Left" if p._off_hand_pose.side < 0 else "Right"
	var shoulder: Vector3 = rig.to_global(rig.get_bone_global_pose(rig.find_bone("mixamorig_" + side + "Arm")).origin)
	# El garfio sale de la pose ya resuelta; los huesos, leídos desde fuera, no.
	var claw: Node3D = rig.get_node("HookPose")._claw
	var along := shoulder.direction_to(claw.global_position).dot(-p.player_camera.global_basis.z)
	check(claw.visible and along > 0.9, "Apunta el brazo secundario (%.2f)" % along)
	tap(KEY_C)
	key(KEY_F, false)
	await until(func() -> bool: return not p._hook.active and not p.is_crouching, 300)
	await lob(OVER)
	check(await until(func() -> bool: return p._hook.latched, 150) and p._weapons.equipped == &"katana", "Lanza con el arma en la otra mano")
	key(KEY_F, true)
	await wait_frames(2)
	check(not p._melee.is_busy, "Con el gancho clavado, F no golpea")
	key(KEY_F, false)
	key(KEY_C, true)
	key(KEY_C, false)
	await until(func() -> bool: return p.is_on_floor() and not p._hook.active, 200)
	await wait_frames(40)
	tap(KEY_2)
	await wait_frames(60)
	check(p._weapons.equipped == &"rifle" and not p.has_rope(), "Un arma de dos manos la guarda")
	key(KEY_F, true)
	await wait_frames(2)
	check(not p._hook.aiming, "Y con ella no hay gancho")
	key(KEY_F, false)
	await finish()


func test_throw() -> void:
	start()
	await wait_frames(6)
	box(Vector3(0, 4, -8), Vector3(6, 8, 4))
	await wait_frames(2)
	var arm: float = p.camera_arm.spring_length
	face(Vector3(0, 0.6, -0.8))
	key(KEY_F, true)
	await wait_frames(20)
	var early: float = p._hook.charge
	check(p._hook.aiming and not p._hook.active, "Mantener F apunta sin lanzar")
	check(p.camera_arm.spring_length < arm - 0.2, "La cámara se acerca")
	await wait_frames(20)
	check(early > 0.1 and p._hook.charge > early + 0.1, "La fuerza sube al mantenerla")
	await wait_frames(60)
	check(is_equal_approx(p._hook.charge, 1.0), "Y se queda en el tope")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	for down in [true, false]:
		click = click.duplicate()
		click.pressed = down
		Input.parse_input_event(click)
		Input.flush_buffered_events()
	check(not p._hook.aiming, "El clic derecho cancela")
	key(KEY_F, false)
	await wait_frames(20)
	check(not p._hook.active and is_equal_approx(p.stamina, p.max_stamina), "Soltar F ya no lanza ni gasta")
	check(is_equal_approx(p.camera_arm.spring_length, arm), "La cámara vuelve")

	# Misma mira, distinta fuerza: más fuerza llega más alto.
	var peaks := []
	for power in [0.0, 0.4, 0.75]:
		face(Vector3(0, 0.9, 0.436).normalized())
		key(KEY_F, true)
		await until(func() -> bool: return p._hook.charge >= power, 100)
		var before: float = p.stamina
		key(KEY_F, false)
		check(p.stamina < before - 1.0, "Lanzar cuesta estamina aunque falle")
		var peak := 0.0
		for i in 300:
			await process_frame
			if not p._hook.active:
				break
			peak = maxf(peak, p._hook.tip.y - p.position.y)
		check(not p._hook.active, "Tras fallar, el gancho vuelve a la mano")
		peaks.append(peak)
	check(peaks[0] < 4.0 and peaks[1] > peaks[0] + 2.0 and peaks[2] > peaks[1] + 4.0, "La fuerza decide la altura (%s)" % [peaks])

	# Contra la torre de 8 m: corto, pared lisa y por encima del borde.
	await hurl(Vector3(0, 4, -6), 0.8, false)
	check(await until(func() -> bool: return p._hook.missed, 150), "En una pared lisa rebota")
	check(await until(func() -> bool: return not p._hook.active, 200), "Y hay que recogerlo")
	face(Vector3(0, 0.7, -0.714))
	key(KEY_F, true)
	await until(func() -> bool: return p._hook.charge >= 0.2, 100)
	key(KEY_F, false)
	check(await until(func() -> bool: return p._hook.missed, 200), "Con poca fuerza se queda corto")
	await until(func() -> bool: return not p._hook.active, 200)
	await lob(Vector3(0, 8, -7.2))
	check(await until(func() -> bool: return p._hook.latched, 200), "Por encima del borde agarra")
	check(p._hook.has_lip and p._hook.anchor().distance_to(Vector3(p._hook.anchor().x, 8, -6)) < 0.05, "La cuerda lo arrastra hasta el borde (%s)" % p._hook.anchor())
	p._hook.release()
	await wait_frames(2)

	# Pasa de lado: no hay puntería asistida.
	await lob(Vector3(4.2, 8, -7.2))
	check(await until(func() -> bool: return p._hook.missed or p._hook.latched, 300) and p._hook.missed, "Pasar de lado es fallar")
	await until(func() -> bool: return not p._hook.active, 200)

	# Un objeto suelto no aguanta, y lo bajo tampoco sirve.
	var crate := box(Vector3(8, 6, 0), Vector3(3, 3, 3), RigidBody3D.new()) as RigidBody3D
	crate.freeze = true
	await wait_frames(2)
	await lob(Vector3(8, 7.5, 0))
	check(await until(func() -> bool: return p._hook.missed or p._hook.latched, 300) and p._hook.missed, "Un objeto suelto no aguanta")
	await until(func() -> bool: return not p._hook.active, 200)
	box(Vector3(-6, 0.75, 0), Vector3(2, 1.5, 3))
	await wait_frames(2)
	await lob(Vector3(-5.6, 1.5, 0))
	check(await until(func() -> bool: return p._hook.missed or p._hook.latched, 300) and p._hook.missed, "Lo bajo no engancha")
	await until(func() -> bool: return not p._hook.active, 200)
	key(KEY_F, true)
	await wait_frames(3)
	p.knock_down(Vector3(2, 0, 0))
	check(not p._hook.aiming, "Un derribo corta la puntería")
	await finish()


## Colgado de un techo, desde un punto a la misma altura que el arco.
func hang(at := Vector3(0, 7, 4)) -> void:
	start(at)
	p.velocity = Vector3.ZERO
	box(Vector3(0, 15.5, 0), Vector3(30, 1, 30))
	var ledge := box(at + Vector3.DOWN * 0.5, Vector3(2, 1, 2))
	await wait_frames(6)
	await hurl(Vector3(0, 15, 0), 0.9, false)
	check(await until(func() -> bool: return p._hook.latched, 90), "Se clava en el techo")
	ledge.queue_free()
	check(await until(func() -> bool: return p.is_swinging, 20), "Sin suelo, cuelga")


func test_swing() -> void:
	await hang()
	check(p.active_model_animation == "runtime/ledge_hang" and not p._hands_free(), "Las manos van a la cuerda")
	check(p._gear.get_index() > p._gear.get_parent().get_node("HookPose").get_index(), "El equipo se coloca después de colgar el cuerpo")
	var length: float = p._hook.length
	var hold: Vector3 = p._hook.pivot()
	var start_height: float = p.position.y
	var top_speed := 0.0
	var error := 0.0
	var far_side := -INF
	var side: float = signf(SwingHook.grip(p).z - hold.z)
	var returned := -INF
	for i in 420:
		await process_frame
		top_speed = maxf(top_speed, p.velocity.length())
		error = maxf(error, p._hook.distance(p) - length)
		if signf(SwingHook.grip(p).z - hold.z) != side:
			far_side = maxf(far_side, p.position.y)
		elif far_side > -INF:
			returned = maxf(returned, p.position.y)
	check(p.is_swinging, "Sigue colgado")
	check(error < 0.02, "La cuerda no se estira (%.3f m)" % error)
	check(top_speed > 3.0, "Coge velocidad abajo (%.1f m/s)" % top_speed)
	check(far_side <= start_height + 0.02 and far_side > start_height - 0.5, "Sube casi lo mismo al otro lado (%.2f de %.2f)" % [far_side, start_height])
	check(returned <= start_height + 0.02, "Sin empujar no gana altura")

	# Con impulso a favor del vaivén, sube más de lo que bajó.
	var pumped := -INF
	for i in 420:
		var along: float = p.velocity.dot(-p.global_basis.z)
		key(KEY_W, along > 0.3)
		key(KEY_S, along < -0.3)
		await process_frame
		pumped = maxf(pumped, p.position.y)
	key(KEY_W, false)
	key(KEY_S, false)
	check(pumped > start_height + 0.8, "Empujar con W y S gana altura (%.2f)" % (pumped - start_height))
	check(p.velocity.length() <= SwingHook.MAX_SPEED + 0.1, "Velocidad con tope")

	# Soltarse al pasar por abajo, hacia delante.
	check(await until(func() -> bool: return p.velocity.length() > 5.0 and p.velocity.y > 0.0 and p.velocity.y < 2.0, 400), "Llega el momento de soltarse")
	var before := p.velocity
	key(KEY_SPACE, true)
	key(KEY_SPACE, false)
	await wait_frames(2)
	check(not p._hook.active and p.velocity.y > before.y + 2.5, "Espacio suelta hacia arriba")
	var flat: float = before.slide(Vector3.UP).length()
	await wait_frames(20)
	check(p.is_on_floor() or p.get_horizontal_speed() > flat - 0.3, "El vuelo conserva la velocidad")
	check(await until(p.is_on_floor, 240), "Cae al suelo")
	await wait_frames(3)
	check(not p._hook.gliding, "Y recupera el control normal")
	await finish()


func test_climb() -> void:
	for height in [5.0, 9.0]:
		start(Vector3(0.4, 0, 0))
		box(Vector3(0, height * 0.5, -6), Vector3(4, height, 4))
		await wait_frames(6)
		var before: float = p.stamina
		await lob(Vector3(0, height, -4.9))
		key(KEY_F, true)
		check(await until(func() -> bool: return p._hook.latched, 200) and p._hook.has_lip and is_equal_approx(p._hook.anchor().y, height), "Engancha en el borde de %d m" % height)
		check(await until(func() -> bool: return p.is_ledge_hanging, 300), "Mantener F lleva hasta el borde de %d m" % height)
		check(not p._hook.active, "Al agarrarse suelta la cuerda")
		check(p.stamina < before - p.hook_stamina_cost, "Subir gasta estamina")
		check(await until(func() -> bool: return p.is_on_floor() and p.position.y > height - 0.1, 240), "Y sigue hasta arriba (%.2f)" % p.position.y)
		await finish()

	# Colgado de un techo delante de una repisa: E la agarra y suelta la cuerda.
	start(Vector3(0, 0, 0))
	box(Vector3(0, 9.5, 0), Vector3(12, 1, 12))
	box(Vector3(0, 2.5, -2.4), Vector3(4, 5, 4))
	await wait_frames(6)
	await hurl(Vector3(0, 9, 0.6), 0.9, false)
	key(KEY_F, true)
	await until(func() -> bool: return p.is_swinging and p.position.y > 3.1, 200)
	key(KEY_F, false)
	# Apuntar justo encima lo dejó de lado.
	p.rotation.y = 0.0
	key(KEY_W, true)
	for i in 60:
		if p.is_ledge_hanging or p.is_ledge_climbing:
			break
		tap(KEY_E)
		await wait_frames(2)
	check((p.is_ledge_hanging or p.is_ledge_climbing) and not p._hook.active, "E pasa de la cuerda a un borde")
	await finish()


func test_rope() -> void:
	await hang(Vector3(0, 7, 1))
	var length: float = p._hook.length
	key(KEY_C, true)
	await wait_frames(30)
	check(p._hook.length > length + 1.5 and not p.is_crouching, "C da cuerda sin agacharse")
	key(KEY_C, false)
	length = p._hook.length
	await wait_frames(30)
	check(is_equal_approx(p._hook.length, length), "Al soltarla se queda")
	key(KEY_F, true)
	check(await until(func() -> bool: return p._hook.at_top(), 240), "F sube hasta el techo")
	await wait_frames(30)
	check(p.is_swinging and p.position.y + p.default_height < 15.05, "Sin atravesarlo")
	key(KEY_F, false)
	p._stamina_pool.current = 0.0
	key(KEY_C, true)
	await wait_frames(20)
	key(KEY_C, false)
	length = p._hook.length
	key(KEY_F, true)
	await wait_frames(6)
	check(p.is_swinging and is_equal_approx(p._hook.length, length), "Sin estamina no sube, pero aguanta")
	await finish()

	# Con los pies en el suelo la cuerda corre libre.
	start()
	box(Vector3(0, 9, -5), Vector3(8, 0.4, 0.4))
	await wait_frames(6)
	await lob(OVER)
	check(await until(func() -> bool: return p._hook.latched, 150), "Se clava desde el suelo")
	key(KEY_S, true)
	await wait_frames(60)
	key(KEY_S, false)
	check(p._hook.latched and not p.is_swinging and p.position.z > 1.0, "Se puede caminar enganchado")
	key(KEY_C, true)
	await wait_frames(3)
	key(KEY_C, false)
	check(not p._hook.active, "Agacharse lo suelta")
	await finish()


func test_interruptions() -> void:
	await hang()
	p.knock_down(Vector3(2, 0, 0))
	check(not p._hook.active, "Un derribo suelta la cuerda")
	await finish()
	await hang()
	p.posture.lose(p.posture.current, 1.0)
	await wait_frames(2)
	check(not p._hook.active, "Perder la postura suelta la cuerda")
	await finish()

	# Lo que sostiene el gancho se mueve o desaparece.
	start(Vector3(0, 0, 0))
	var lift := box(Vector3(0, 9, -5), Vector3(8, 0.4, 0.4), AnimatableBody3D.new())
	await wait_frames(6)
	await lob(OVER)
	key(KEY_F, true)
	await until(func() -> bool: return p.is_swinging and p.position.y > 1.5, 200)
	key(KEY_F, false)
	var before: Vector3 = p._hook.anchor()
	lift.position.x += 0.5
	await wait_frames(2)
	check(absf(p._hook.anchor().x - before.x - 0.5) < 0.01, "Sigue a un soporte móvil")
	lift.queue_free()
	await wait_frames(3)
	check(not p._hook.active, "Sin soporte, cae")
	await finish()

	# El arma se guarda colgado y vuelve a la mano al soltarse.
	start(Vector3.ZERO, {&"pistol": 1})
	box(Vector3(0, 9, -5), Vector3(8, 0.4, 0.4))
	await wait_frames(6)
	tap(KEY_1)
	await wait_frames(50)
	await lob(OVER)
	key(KEY_F, true)
	await until(func() -> bool: return p.is_swinging and p.position.y > 1.0, 200)
	await wait_frames(3)
	check(not p._can_handle_weapons(true) and p._weapons.equipped == &"pistol", "Colgado no se dispara")
	key(KEY_F, false)
	tap(KEY_SPACE)
	check(await until(p.is_on_floor, 200), "Vuelve al suelo")
	await wait_frames(20)
	check(p._weapons.equipped == &"pistol" and p._can_handle_weapons(), "Y recupera el arma")
	await finish()


func test_landing() -> void:
	await hang(Vector3(0, 7, 6))
	key(KEY_C, true)
	check(await until(p.is_on_floor, 400), "Con cuerda de sobra llega al suelo")
	await wait_frames(2)
	check(not p._hook.active and not p.is_knocked_down, "Pisar el suelo suelta la cuerda")
	key(KEY_C, false)
	key(KEY_W, true)
	var from := p.position
	await wait_frames(60)
	check(p.is_on_floor() and p.position.distance_to(from) > 0.5, "Y se puede caminar")
	await finish()


## El recorrido del mapa, con las teclas del jugador.
func test_map() -> void:
	world = preload("res://scenes/movement_test.tscn").instantiate()
	root.add_child(world)
	p = world.get_node("Player")
	var course := world.get_node("Map/HookCourse")
	var origin: Vector3 = course.global_position
	p.global_position = origin + Vector3(0, 0, 11)
	await wait_frames(8)
	check(not p.inventory.has(&"rope"), "En el mapa hay que recoger la cuerda")
	var ropes := world.get_children().filter(func(node: Node) -> bool: return node is ItemPickup and node.item_id == &"rope")
	check(ropes.size() == 2, "Hay una al empezar y otra en la zona de práctica (%d)" % ropes.size())
	ropes.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(origin) < b.global_position.distance_to(origin))
	p.global_position = ropes[0].global_position.slide(Vector3.UP) + Vector3(0, 0, 0.7)
	p.rotation.y = 0.0
	await wait_frames(20)
	tap(KEY_F)
	await until(func() -> bool: return p.inventory.has(&"rope"), 90)
	check(p.inventory.has(&"rope") and not p.has_rope(), "F la recoge del suelo")
	for i in 20:
		if p.has_rope():
			break
		wheel()
	check(p.has_rope(), "La rueda la pone en la mano secundaria")
	p.global_position = origin + Vector3(0, 0, 11)
	await wait_frames(8)
	await lob(origin + Vector3(0, course.FIRST, 5.6))
	key(KEY_F, true)
	check(await until(func() -> bool: return p.is_on_floor() and p.position.y > course.FIRST - 0.1, 500), "Sube a la primera torre")
	key(KEY_F, false)
	await wait_frames(20)
	# Cruzar: carrera, gancho en el travesaño y Espacio al otro lado.
	p.global_position = origin + Vector3(0, course.FIRST, 3.5)
	await wait_frames(4)
	await lob(origin + Vector3(0, course.BEAM, -4.2))
	check(await until(func() -> bool: return p._hook.latched, 200), "Engancha el travesaño")
	key(KEY_SHIFT, true)
	key(KEY_W, true)
	check(await until(func() -> bool: return p.is_swinging, 120), "Corre y se cuelga en la orilla")
	await until(func() -> bool: return p.position.z < origin.z - 4.0, 200)
	key(KEY_F, true)
	await until(func() -> bool: return p.position.y > course.SECOND + 0.3 and p.velocity.z < -1.0, 200)
	key(KEY_F, false)
	await until(func() -> bool: return p.position.z < origin.z - 6.5, 100)
	tap(KEY_SPACE)
	check(await until(func() -> bool: return p.is_on_floor(), 240) and p.position.y > course.SECOND - 0.1, "Cruza el hueco sin caer (%s)" % (p.position - origin))
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	p.global_position = origin + Vector3(0, course.SECOND + 0.05, -9.0)
	p.velocity = Vector3.ZERO
	await wait_frames(40)
	await lob(origin + Vector3(0, course.LOOKOUT, -12.4))
	key(KEY_F, true)
	check(await until(func() -> bool: return p.is_on_floor() and p.position.y > course.LOOKOUT - 0.1, 500), "Llega al mirador")
	await finish()
