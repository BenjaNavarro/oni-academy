extends "res://tools/test_object_carry.gd"
## godot --headless --fixed-fps 60 --script tools/test_push.gd
## Contenedor empujable: se empuja caminando contra él, no se recoge con E.

const PushContainer = preload("res://scenes/push_container.tscn")
const PushAction = preload("res://scripts/player/push_action.gd")

var crate: RigidBody3D


func _run() -> void:
	await _straight_push()
	await _cannot_pick_up()
	await _off_center_turns()
	await _heavier_is_slower()
	await _holsters_weapon()
	await _map_ground()
	await _climb_on_top()
	await _hands_sides()
	await _grab_and_pull()
	await _grab_push_and_turn()
	await _grab_needs_reach()
	stage.free()
	await process_frame
	print("Empuje. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


## Jugador en el origen mirando a -Z; el contenedor delante, con su cara larga hacia él.
func _setup(offset_x := 0.0, mass := 90.0) -> void:
	fixture()
	crate = PushContainer.instantiate()
	crate.mass = mass
	crate.position = Vector3(offset_x, 0, -1.25)
	stage.add_child(crate)
	await frames(15)


func _straight_push() -> void:
	await _setup()
	var start_z := crate.global_position.z
	var stamina_before: float = player.stamina
	key(KEY_W, true)
	var top_speed := 0.0
	var pushing_frames := 0
	var slowest := INF
	var drift := 0.0
	var last_z: float = player.global_position.z
	for f in 120:
		await physics_frame
		top_speed = maxf(top_speed, Vector2(crate.linear_velocity.x, crate.linear_velocity.z).length())
		if player.is_pushing:
			pushing_frames += 1
		if f >= 40:
			# Paso del personaje en este cuadro: antes caía a cero cada pocos cuadros.
			slowest = minf(slowest, (last_z - player.global_position.z) * 60.0)
			var face_z: float = crate.global_position.z + crate.size.z * 0.5
			drift = maxf(drift, absf(player._push.contact.z - face_z))
		last_z = player.global_position.z
	check(slowest > 1.2, "Empuja sin tartamudear (paso mínimo %.2f m/s)" % slowest)
	check(drift < 0.05, "El apoyo de las manos sigue a la cara (%.3f m)" % drift)
	var moved := start_z - crate.global_position.z
	check(pushing_frames > 90, "Caminar contra el contenedor lo empuja (%d cuadros)" % pushing_frames)
	check(moved > 1.5, "El contenedor avanza (%.2f m en 2 s)" % moved)
	var limit := PushAction.speed_for(90.0, player.stats.efficiency(&"fuerza"))
	check(top_speed <= limit + 0.1, "Va al paso del empuje, no más rápido (%.2f ≤ %.2f m/s)" % [top_speed, limit])
	check(player.get_horizontal_speed() <= limit + 0.05, "El jugador camina despacio al empujar (%.2f m/s)" % player.get_horizontal_speed())
	check(absf(crate.rotation.y) < 0.05, "Empujado por el centro va recto (%.3f rad)" % crate.rotation.y)
	check(player._push_pose.weight > 0.9, "Apoya las manos en el contenedor")
	check(player.stamina < stamina_before, "Empujar gasta estamina (%.1f → %.1f)" % [stamina_before, player.stamina])
	var hand: Vector3 = player._push_pose.hand_target(1)
	check(absf((hand - player._push.contact).dot(player._push.normal)) < 0.05, "Las manos van sobre la cara empujada")
	key(KEY_W, false)
	await frames(75)
	var resting := Vector2(crate.linear_velocity.x, crate.linear_velocity.z).length()
	check(resting < 0.1, "Al soltar, el contenedor frena solo (%.2f m/s)" % resting)
	check(not player.is_pushing and player._push_pose.weight < 0.01, "Suelta las manos al dejar de empujar")
	check(absf(crate.rotation.x) < 0.01 and absf(crate.rotation.z) < 0.01, "No vuelca")


func _cannot_pick_up() -> void:
	await _setup()
	tap(KEY_F)
	await frames(20)
	check(player.held_object == null, "F no recoge el contenedor")


## Empujar cerca de una esquina lo hace girar.
func _off_center_turns() -> void:
	await _setup(0.7)
	var yaw := crate.rotation.y
	key(KEY_W, true)
	await frames(90)
	key(KEY_W, false)
	check(absf(crate.rotation.y - yaw) > 0.1, "Empujar por un lado lo hace girar (%.2f rad)" % absf(crate.rotation.y - yaw))


func _heavier_is_slower() -> void:
	var distances := []
	for mass in [90.0, 250.0]:
		await _setup(0.0, mass)
		var start := crate.global_position.z
		key(KEY_W, true)
		await frames(120)
		key(KEY_W, false)
		distances.append(start - crate.global_position.z)
	check(distances[1] < distances[0] * 0.6, "Uno más pesado avanza menos (%.2f vs %.2f m)" % [distances[1], distances[0]])


## Con un arma en la mano, primero la guarda y después apoya las manos.
func _holsters_weapon() -> void:
	await _setup()
	tap(KEY_1)
	await frames(5)
	key(KEY_W, true)
	await frames(10)
	check(player._weapons.switching or player._weapons.equipped == &"unarmed", "Al llegar al contenedor guarda el arma")
	await frames(60)
	key(KEY_W, false)
	check(player._weapons.equipped == &"unarmed", "Empuja sin arma en la mano")


## En el mapa el suelo es una malla de triángulos: sigue yendo recto.
func _map_ground() -> void:
	if stage:
		stage.free()
	stage = preload("res://scenes/movement_test.tscn").instantiate()
	root.add_child(stage)
	player = stage.get_node("Player")
	await frames(10)
	crate = stage.get_node("PushContainer1")
	player.global_position = crate.global_position + Vector3(0, 0, 1.6)
	player.rotation.y = 0.0
	await frames(20)
	var start := crate.global_position.z
	key(KEY_W, true)
	await frames(150)
	key(KEY_W, false)
	check(player.is_pushing and start - crate.global_position.z > 2.5, "En el mapa empuja 2,5 s seguidos (%.2f m)" % (start - crate.global_position.z))
	check(absf(crate.rotation.y) < 0.05, "En el mapa va recto (%.3f rad)" % crate.rotation.y)


## E sube encima del contenedor, como a una caja fija.
func _climb_on_top() -> void:
	await _setup()
	var start := crate.global_position
	tap(KEY_E)
	await frames(120)
	check(player.global_position.y > 1.25 and player.is_on_floor(), "E sube encima del contenedor (y=%.2f)" % player.global_position.y)
	check(crate.global_position.distance_to(start) < 0.1, "Subir no lo desplaza (%.2f m)" % crate.global_position.distance_to(start))


## Cada mano en su lado: la izquierda a la izquierda del personaje.
func _hands_sides() -> void:
	await _setup()
	key(KEY_W, true)
	await frames(40)
	var rig: Skeleton3D = player._push_pose._rig
	var hands: Array = player._push_pose._hands
	var sides := []
	# La IK se aplica en el paso del esqueleto: se mide justo después.
	var sample := func():
		for i in 2:
			var at: Vector3 = player.to_local(rig.to_global(rig.get_bone_global_pose(hands[i]).origin))
			sides.append(at.x)
	player._push_pose.modification_processed.connect(sample, CONNECT_ONE_SHOT)
	await frames(2)
	key(KEY_W, false)
	check(sides.size() == 2 and sides[0] < -0.1 and sides[1] > 0.1, "Las manos no se cruzan (izq. %.2f, der. %.2f m)" % [sides[0], sides[1]])
	var hand: Vector3 = player._push_pose.hand_target(1)
	check(player.to_local(hand).x > 0.1, "La mano derecha apunta al lado derecho de la cara")


## Mano en el hueso de cada mano, medida en el paso del esqueleto.
func _hands_on_grip() -> float:
	var rig: Skeleton3D = player._push_pose._rig
	var worst := [INF]
	var sample := func():
		worst[0] = 0.0
		for i in 2:
			var at: Vector3 = rig.to_global(rig.get_bone_global_pose(player._push_pose._hands[i]).origin)
			worst[0] = maxf(worst[0], at.distance_to(player._push.grip_points[i]))
	player._push_pose.modification_processed.connect(sample, CONNECT_ONE_SHOT)
	await frames(2)
	return worst[0]


## F frente a la barra la agarra; S tira del contenedor hacia atrás; F suelta.
func _grab_and_pull() -> void:
	await _setup()
	tap(KEY_1)
	await frames(5)
	var start := crate.global_position
	var stamina_before: float = player.stamina
	tap(KEY_F)
	await frames(20)
	check(player._push.grabbing, "F frente a la barra la agarra")
	check(player._weapons.equipped == &"unarmed" or player._weapons.switching, "Agarrar guarda el arma")
	check(player.held_object == null, "Agarrar no recoge el contenedor")
	var gap := await _hands_on_grip()
	check(gap < 0.08, "Las manos rodean la barra (%.3f m)" % gap)
	key(KEY_S, true)
	await frames(120)
	var pulled := crate.global_position.z - start.z
	check(player._push.grabbing, "Sigue agarrado al tirar")
	check(pulled > 1.2, "S tira del contenedor (%.2f m en 2 s)" % pulled)
	check(absf(crate.rotation.y) < 0.05, "Tirando por el centro va recto (%.3f rad)" % crate.rotation.y)
	var to_bar: Vector3 = player._push.contact - player.global_position
	to_bar.y = 0.0
	check(absf(to_bar.length() - player._push._grip_length) < 0.1, "Mantiene la distancia a la barra (%.2f m)" % to_bar.length())
	check(player._push_pose._lean < 0.0, "Al tirar se inclina hacia atrás (%.2f)" % player._push_pose._lean)
	check(player.stamina < stamina_before, "Tirar gasta estamina")
	gap = await _hands_on_grip()
	check(gap < 0.08, "Las manos siguen en la barra al tirar (%.3f m)" % gap)
	key(KEY_S, false)
	tap(KEY_F)
	await frames(90)
	check(not player._push.active and player._push_pose.weight < 0.01, "F suelta la barra")
	var rest := crate.global_position
	key(KEY_S, true)
	await frames(30)
	key(KEY_S, false)
	check(crate.global_position.distance_to(rest) < 0.05, "Suelto, alejarse no lo arrastra")


## Agarrado, W lo empuja y caminar de lado lo hace girar.
func _grab_push_and_turn() -> void:
	await _setup()
	tap(KEY_F)
	await frames(10)
	var start := crate.global_position.z
	key(KEY_W, true)
	var slowest := INF
	var last: float = player.global_position.z
	for f in 60:
		await physics_frame
		if f >= 20:
			slowest = minf(slowest, (last - player.global_position.z) * 60.0)
		last = player.global_position.z
	key(KEY_W, false)
	check(player._push.grabbing and start - crate.global_position.z > 0.5, "Agarrado, W lo empuja (%.2f m)" % (start - crate.global_position.z))
	check(slowest > 1.2, "Agarrado, empuja sin tartamudear (paso mínimo %.2f m/s)" % slowest)
	var yaw := crate.rotation.y
	key(KEY_D, true)
	await frames(60)
	key(KEY_D, false)
	check(player._push.grabbing, "Sigue agarrado al ir de lado")
	check(absf(crate.rotation.y - yaw) > 0.1, "De lado lo hace girar (%.2f rad)" % absf(crate.rotation.y - yaw))
	# Saltar suelta el asa.
	key(KEY_SPACE, true)
	await frames(8)
	key(KEY_SPACE, false)
	check(not player._push.grabbing, "Saltar suelta el asa")


func _grab_needs_reach() -> void:
	await _setup()
	player.global_position.z += 1.0
	await frames(5)
	tap(KEY_F)
	await frames(10)
	check(not player._push.grabbing, "Lejos de la barra, F no agarra")
	# De espaldas tampoco.
	player.global_position.z -= 1.0
	player.rotation.y = PI
	await frames(5)
	tap(KEY_F)
	await frames(10)
	check(not player._push.grabbing, "De espaldas a la barra, F no agarra")
