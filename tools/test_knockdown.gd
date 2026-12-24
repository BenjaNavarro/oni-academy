extends "res://tools/test_object_carry.gd"
## godot --headless --fixed-fps 60 --script tools/test_knockdown.gd
## Derribo con ragdoll activo: caída, levantarse y obstáculos de la pista.

const BotInput = preload("res://tools/test_player_modules.gd").BotInput
const Obstacle = preload("res://scripts/obstacles/moving_obstacle.gd")
const Course = preload("res://scripts/obstacles/knockdown_course.gd")


func _run() -> void:
	await _direct_knockdown()
	await _gear_follows_body()
	await _many_hits()
	await _pusher(4.0, true)
	await _pusher(100.0, false)
	await _near_miss()
	await _course_builds()
	stage.free()
	await process_frame
	print("Derribo. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _stage() -> BotInput:
	if stage:
		stage.free()
	stage = Node3D.new()
	box(Vector3(0, -0.5, 0), Vector3(40, 1, 40))
	player = PlayerScene.instantiate()
	player.scale = Vector3.ONE
	var bot := BotInput.new()
	player.movement_input = bot
	player.add_child(bot)
	stage.add_child(player)
	root.add_child(stage)
	return bot


func _direct_knockdown() -> void:
	_stage()
	await frames(10)
	var start: Vector3 = player.global_position
	var events := []
	player.knocked_down.connect(func(): events.append("down"))
	player.got_up.connect(func(): events.append("up"))
	check(player.knock_down(Vector3(5, 2, 0)), "El jugador se puede derribar")
	check(not player.knock_down(Vector3(5, 2, 0)), "No se derriba dos veces seguidas")
	await frames(3)
	check(player.is_knocked_down and player._ragdoll.is_active, "En el suelo, el cuerpo es un ragdoll")
	check(player.collision_shape.disabled, "Sin colisión de cápsula mientras está tirado")
	check(player._ragdoll.muscle_strength > 0.0, "El ragdoll tiene músculos (%.2f)" % player._ragdoll.muscle_strength)
	var top_speed := 0.0
	var frames_down := 0
	while player.is_knocked_down and frames_down < 400:
		await physics_frame
		frames_down += 1
		top_speed = maxf(top_speed, player._ragdoll.average_speed())
	var down_time := frames_down / 60.0
	check(not player.is_knocked_down, "Se levanta solo (%.2f s en el suelo)" % down_time)
	check(down_time >= player.knockdown_min_time - 0.05 and down_time <= player.knockdown_max_time + 0.05, "Tiempo en el suelo entre mínimo y máximo")
	check(top_speed < 12.0, "El ragdoll no explota (velocidad máx. %.1f m/s)" % top_speed)
	check(player.global_position.x > start.x + 0.5, "El golpe lo desplaza (%.2f m)" % (player.global_position.x - start.x))
	check(player.is_getting_up and not player._ragdoll.is_active, "Levantándose: vuelve a la animación")
	await frames(int(player.knockdown_get_up_time * 60.0) + 5)
	check(not player.is_getting_up, "Termina de levantarse")
	check(not player.collision_shape.disabled, "Vuelve a tener colisión")
	check(player.is_on_floor() and not player.is_prone and not player.is_crouching, "Queda de pie en el suelo")
	check(absf(player.global_position.y) < 0.1, "A la altura del suelo (%.2f)" % player.global_position.y)
	check(events == ["down", "up"], "Señales knocked_down y got_up (%s)" % [events])


## El equipo del cuerpo y el escudo de la mano siguen a la pose que se dibuja, tanto
## con el ragdoll como al incorporarse.
func _gear_follows_body() -> void:
	_stage()
	await frames(10)
	player.toggle_shield()
	await frames(30)
	var rig: Skeleton3D = player.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	var gear = player._gear
	var at_bone := func(piece: Node3D, bone: int) -> float:
		return piece.global_position.distance_to((rig.global_transform * rig.get_bone_global_pose(bone)).origin)
	var rest := {}
	for id in gear.pieces:
		if gear.pieces[id].visible:
			rest[id] = 0.0
	var item: Node3D = player._off_hand_pose.model
	var hand := rig.find_bone("mixamorig_LeftHand" if player._off_hand_pose.side < 0 else "mixamorig_RightHand")
	var worst := {"gear": 0.0, "hand": 0.0}
	# Dentro de skeleton_updated los huesos tienen la pose final, la que se ve.
	var measure := func() -> void:
		for id in rest:
			var d: float = at_bone.call(gear.pieces[id], gear._bones[id])
			if player.is_knocked_down or player.is_getting_up:
				worst.gear = maxf(worst.gear, absf(d - rest[id]))
			else:
				rest[id] = d
		if player.is_knocked_down or player.is_getting_up:
			worst.hand = maxf(worst.hand, at_bone.call(item, hand))
	rig.skeleton_updated.connect(measure)
	await frames(2)
	check(rest.size() >= 4 and item.visible, "Lleva equipo encima y el escudo en la mano (%s)" % [rest.keys()])
	player.knock_down(Vector3(3.5, 2, 0))
	var n := 0
	while (player.is_knocked_down or player.is_getting_up) and n < 500:
		await physics_frame
		n += 1
	rig.skeleton_updated.disconnect(measure)
	check(worst.gear < 0.02, "El equipo sigue al cuerpo derribado (se separa %.2f m)" % worst.gear)
	check(worst.hand < 0.08, "El escudo sigue a la mano (se separa %.2f m)" % worst.hand)


## Golpes en varias direcciones: ninguno debe hacer explotar el ragdoll.
func _many_hits() -> void:
	var hits := [Vector3(9, 2, 0), Vector3(0, 1.5, -6), Vector3(-5, 4, 3), Vector3(0, 6, 0), Vector3(2, 3, 9), Vector3(-3, 2, -8)]
	var bad := []
	for hit in hits:
		_stage()
		await frames(5)
		player.knock_down(hit)
		var top := 0.0
		var n := 0
		while (player.is_knocked_down or player.is_getting_up) and n < 500:
			await physics_frame
			n += 1
			if player._ragdoll.is_active:
				top = maxf(top, player._ragdoll.average_speed())
		if top > 15.0 or absf(player.global_position.y) > 0.2 or n >= 500:
			bad.append("%s→%.0f m/s" % [hit, top])
	check(bad.is_empty(), "Seis golpes distintos: el ragdoll no explota y se levanta %s" % [bad])


## Un empujador rápido derriba; uno con umbral inalcanzable solo empuja.
func _pusher(threshold: float, should_knock: bool) -> void:
	_stage()
	var body := Obstacle.new()
	body.motion = Obstacle.Motion.PUSH
	body.axis = Vector3.BACK
	body.amount = 3.0
	body.period = 2.0
	body.knockdown_speed = threshold
	body.position = Vector3(0, 0, -1.6)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(1.6, 1.6, 0.8)
	shape.position = Vector3(0, 0.9, 0)
	body.add_child(shape)
	stage.add_child(body)
	var knocked := false
	for f in 90:
		await physics_frame
		knocked = knocked or player.is_knocked_down
	if should_knock:
		check(knocked, "Un empujador rápido derriba al jugador")
		check(player.global_position.z > 0.5, "Y lo lanza en su dirección (z=%.2f)" % player.global_position.z)
	else:
		check(not knocked, "Por debajo del umbral, el obstáculo no derriba")


## Un golpe rápido que roza la cápsula (más ancha que el cuerpo) sin tocar ningún
## hueso no derriba: cuenta lo que se ve, no la colisión.
func _near_miss() -> void:
	_stage()
	await frames(5)
	var body := Obstacle.new()
	body.motion = Obstacle.Motion.PUSH
	body.axis = Vector3.BACK
	# El frente del bloque se detiene a 0,42 m del centro del jugador.
	body.amount = 1.18
	body.period = 2.0
	body.position = Vector3(0, 0, -2.0)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(1.6, 1.6, 0.8)
	shape.position = Vector3(0, 0.9, 0)
	body.add_child(shape)
	stage.add_child(body)
	var knocked := false
	var touched := false
	for f in 90:
		await physics_frame
		knocked = knocked or player.is_knocked_down
		touched = touched or body.get_node("HitDetector").overlaps_body(player)
	check(touched, "El bloque llega a entrar en el detector")
	check(not knocked, "Rozar la cápsula sin tocar el cuerpo no derriba")


func _course_builds() -> void:
	_stage()
	var course := Course.new()
	stage.add_child(course)
	await frames(2)
	var obstacles := course.find_children("*", "AnimatableBody3D", true, false)
	check(obstacles.size() == 9, "La pista crea 9 obstáculos (%d)" % obstacles.size())
	var detectors := 0
	for o in obstacles:
		var detector: Area3D = o.get_node_or_null("HitDetector")
		if detector and detector.get_child_count() > 0:
			detectors += 1
	check(detectors == obstacles.size(), "Cada obstáculo tiene su detector de golpes")
