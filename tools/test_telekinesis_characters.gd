extends "res://tools/test_melee.gd"
## godot --headless --fixed-fps 60 --script tools/test_telekinesis_characters.gd
## Telequinesis sobre otros personajes: levantar, sostener, soltar y lanzar.

const OffHand = preload("res://scripts/player/off_hand.gd")


func _run() -> void:
	await _lift_and_drop()
	await _throw_at_wall()
	await _far()
	await _downed_and_dead()
	await _interruptions()
	stage.free()
	await process_frame
	print("Telequinesis con personajes. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _face(distance: float) -> Node:
	fixture()
	await frames(8)
	player.abilities.set_rank(OffHand.TELEKINESIS, 1)
	player._off_hand.choose(OffHand.TELEKINESIS)
	# Justo bajo el punto de mira, que queda a un lado del personaje.
	var other := _dummy(Vector3(player.player_camera.global_position.x, 0, -distance))
	await frames(8)
	return other


func _hips(other) -> Vector3:
	return other._ragdoll.body_for("mixamorig_Hips").global_position


func _lift_and_drop() -> void:
	var other = await _face(5.0)
	var events := []
	other.got_up.connect(func(): events.append("up"))
	check(player.Telekinesis.find(player, player.player_camera) == other, "La mira reconoce al personaje")
	var stamina: float = player.stamina
	var concentration: float = player.concentration
	tap(KEY_F)
	await frames(60)
	check(player._tk.character == other and other.is_lifted and other.is_knocked_down, "F lo levanta")
	var goal: Vector3 = player._tk.hold_point(player._tk_chest(), -player.player_camera.global_basis.z.normalized())
	check(_hips(other).distance_to(goal) < 0.5, "Flota en su punto (%.2f m)" % _hips(other).distance_to(goal))
	check(player.concentration < concentration - 4.0, "Sostenerlo cuesta más que una caja (%.1f)" % (concentration - player.concentration))
	check(player.stamina >= stamina, "Y no gasta estamina")
	# Más que el tiempo máximo de un derribo.
	player.max_concentration = 1000.0
	player.concentration = 1000.0
	await frames(330)
	check(other.is_lifted and other.is_knocked_down, "Suspendido no se levanta solo")
	check(other._ragdoll.average_speed() < 1.0, "Queda quieto en el aire (%.2f m/s)" % other._ragdoll.average_speed())
	var spread := 0.0
	for body in other._ragdoll.bodies():
		spread = maxf(spread, body.global_position.distance_to(_hips(other)))
	check(spread < 1.2, "El cuerpo sigue entero (%.2f m)" % spread)
	# Girar la vista lo arrastra.
	player.rotate_y(PI / 3)
	await frames(60)
	goal = player._tk.hold_point(player._tk_chest(), -player.player_camera.global_basis.z.normalized())
	check(other.is_lifted and _hips(other).distance_to(goal) < 0.6, "Sigue a la mirada (%.2f m)" % _hips(other).distance_to(goal))
	tap(KEY_F)
	await frames(2)
	check(player._tk.held == null and player._tk.character == null and not other.is_lifted, "F lo suelta")
	for body in other._ragdoll.bodies():
		if body.gravity_scale != 1.0:
			check(false, "Todas las piezas recuperan la gravedad")
	await frames(420)
	check(events == ["up"] and not other.is_knocked_down and other.is_on_floor(), "Cae y se levanta")
	check(other.vitality.trauma == 0.0 and other.vitality.wounds == 0.0, "Soltarlo a poca altura no lo daña")
	check(not other.collision_shape.disabled and absf(other.position.y) < 0.1, "Vuelve a su estado normal")


func _throw_at_wall() -> void:
	var other = await _face(4.0)
	box(Vector3(0, 2, -9), Vector3(12, 4, 1))
	await frames(2)
	tap(KEY_F)
	await frames(40)
	tap(KEY_G)
	await frames(2)
	var speed: Vector3 = other._ragdoll.center_velocity()
	check(player._tk.held == null and speed.z < -9.0, "G lo lanza hacia la mira (%.1f m/s)" % speed.length())
	var top := 0.0
	for i in 60:
		await physics_frame
		if other._ragdoll.is_active:
			top = maxf(top, other._ragdoll.average_speed())
	check(top < 16.0, "El ragdoll no explota (%.1f m/s)" % top)
	check(other.vitality.trauma > 0.0, "Estrellarse contra la pared hace daño (%.1f)" % other.vitality.trauma)
	var trauma: float = other.vitality.trauma
	await frames(60)
	check(other.vitality.trauma <= trauma, "El daño se aplica una sola vez")
	await frames(420)
	check(not other.is_knocked_down and other.is_on_floor(), "Después se levanta")
	print("lanzado a ", snappedf(speed.length(), 0.1), " m/s, trauma ", snappedf(trauma, 0.1))


func _far() -> void:
	var other = await _face(12.0)
	tap(KEY_F)
	await frames(100)
	check(player._tk.character == other and _hips(other).distance_to(player._tk_chest()) < 5.5, "Lo trae desde 12 m")
	other = await _face(17.0)
	tap(KEY_F)
	await frames(4)
	check(player._tk.held == null and not other.is_knocked_down, "No alcanza más allá de 14 m")


func _aim_at(point: Vector3) -> void:
	for i in 6:
		var camera: Camera3D = player.player_camera
		var to := camera.global_position.direction_to(point)
		var view := -camera.global_basis.z
		player.rotation.y += Vector3(view.x, 0, view.z).signed_angle_to(Vector3(to.x, 0, to.z), Vector3.UP)
		player.camera_mount.rotation.x += asin(to.y) - asin(view.y)
		await frames(3)


func _downed_and_dead() -> void:
	var other = await _face(4.0)
	other.knock_down(Vector3(0, 1, 0))
	await frames(50)
	await _aim_at(_hips(other))
	tap(KEY_F)
	await frames(4)
	player.camera_mount.rotation.x = 0.0
	await frames(50)
	check(player._tk.character == other and _hips(other).y > 0.8, "También levanta a un derribado")
	other.vitality.take_damage(0.0, 1000.0)
	await frames(30)
	check(player._tk.character == other and other.vitality.is_dead(), "Si muere en el aire sigue sostenido")
	tap(KEY_F)
	await frames(90)
	check(_hips(other).y < 0.5, "Al soltarlo cae inerte")
	await _aim_at(_hips(other))
	tap(KEY_F)
	await frames(4)
	player.camera_mount.rotation.x = 0.0
	await frames(50)
	check(player._tk.character == other and _hips(other).y > 0.8, "Y se puede volver a levantar")


func _interruptions() -> void:
	var other = await _face(4.0)
	tap(KEY_F)
	await frames(20)
	player.stamina = 0.0
	await frames(3)
	check(player._tk.character == other and other.is_lifted, "Sin estamina lo sigue sosteniendo")
	player.concentration = 0.0
	await frames(3)
	check(player._tk.held == null and not other.is_lifted, "Sin concentración se suelta")
	await frames(120)
	check(player.concentration > 0.0 and player.concentration < player.max_concentration, "La concentración se recupera tras la espera (%.1f)" % player.concentration)
	other = await _face(4.0)
	tap(KEY_F)
	await frames(20)
	player.knock_down(Vector3(0, 1, 2))
	await frames(3)
	check(player._tk.held == null and not other.is_lifted, "Si te derriban, lo sueltas")
	other = await _face(4.0)
	tap(KEY_F)
	await frames(20)
	other.queue_free()
	await frames(5)
	check(player._tk.held == null and player._tk.character == null, "Si desaparece, la mano queda libre")
