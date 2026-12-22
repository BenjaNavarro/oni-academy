extends "res://tools/test_melee.gd"
## godot --headless --fixed-fps 60 --script tools/test_weapons.gd

const Target = preload("res://scenes/practice_target.tscn")


func _run() -> void:
	await _range()
	await _guns()
	await _cover()
	await _rods()
	await _rebound()
	await _solid_objects()
	await _grips()
	await _maneuvers()
	await _compatibility()
	await _draw_animation()
	stage.free()
	await process_frame
	print("Armas. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _click() -> void:
	mouse(true)
	mouse(false)


func _range() -> void:
	stage = preload("res://scenes/movement_test.tscn").instantiate()
	root.add_child(stage)
	player = stage.get_node("Player")
	await frames(10)
	player.rotation.y = -PI / 2.0
	tap(KEY_1)
	await frames(10)
	_click()
	await frames(5)
	check(stage.get_node("NearTarget").hits == 1, "El blanco a la derecha recibe el disparo desde la salida")
	check(not player._melee.strike.is_busy(), "El disparo no inicia un puñetazo")


func _guns() -> void:
	fixture()
	var target := _dummy(Vector3(0.55, 0, -5))
	await frames(10)
	var w = player._weapons
	tap(KEY_1)
	_button(MOUSE_BUTTON_RIGHT, true)
	await frames(15)
	check(w.equipped == &"pistol" and w.pose.active, "1 equipa la pistola")
	check(w.pose.aim == 1.0 and player.camera_arm.spring_length < 1.4 and not player._melee.guard.active, "Apuntar acerca la cámara sin activar la guardia")
	mouse(true)
	await frames(55)
	check(w.ammo.pistol == 9 and target.vitality.wounds == 18, "Mantener la pistola dispara una sola vez y causa heridas")
	mouse(false)
	_button(MOUSE_BUTTON_RIGHT, false)
	tap(KEY_2)
	await frames(16)
	mouse(true)
	await frames(90)
	check(w.ammo.rifle == 4 and target.vitality.wounds == 56, "El rifle tampoco repite al mantener el botón")
	mouse(false)
	_click()
	await frames(2)
	_click()
	await frames(2)
	check(w.ammo.rifle == 3, "No hay disparo adicional durante la recuperación")
	tap(KEY_R)
	await frames(8)
	check(w.reload_left > 0.0, "R inicia la recarga")
	tap(KEY_1)
	await frames(100)
	check(w.ammo.pistol == 9 and w.ammo.rifle == 3, "Cambiar de arma cancela la recarga y conserva cada cargador")
	tap(KEY_2)
	for j in 4:
		_click()
		await frames(45)
	check(w.ammo.rifle == 0, "Un cargador vacío no puede disparar")
	tap(KEY_R)
	await frames(60)
	_click()
	await frames(3)
	check(w.ammo.rifle == 0 and w.reload_left > 0, "No dispara a mitad de la recarga")
	await frames(38)
	check(w.ammo.rifle == 5, "La recarga completa repone el cargador")
	tap(KEY_Q)
	await frames(22)
	check(w.pose.side == -1 and w.pose.model.position.x < 0.0, "Q cambia hombro y mano principal")
	tap(KEY_0)
	check(w.equipped == &"unarmed" and not w.pose.model.visible, "0 vuelve a puños")


func _cover() -> void:
	fixture()
	var target := _dummy(Vector3(0.55, 0, -4))
	# El centro de la pantalla ve al objetivo pero el cañón sobresale de la pared.
	box(Vector3(0.12, 1.2, -0.63), Vector3(0.47, 2.4, 0.06))
	await frames(8)
	tap(KEY_2)
	await frames(8)
	check(player._weapons.pose.aim_point.z < -3.0, "La cámara tiene visión despejada")
	_click()
	await frames(8)
	check(target.vitality.wounds == 0, "El rifle no atraviesa una pared entre pecho y boca del arma")


func _rods() -> void:
	for slot in [KEY_3, KEY_4]:
		fixture()
		var target := Target.instantiate()
		target.position.z = -1.0
		stage.add_child(target)
		await frames(10)
		tap(slot)
		await frames(10)
		var initial: float = player.stamina
		_click()
		check(player._melee.strike.is_busy() and not player._melee.strike.feint, "El toque con vara completa el golpe")
		tap(KEY_1)
		check(player._weapons.equipped in [&"baton", &"staff"], "No cambia de arma durante un golpe")
		await frames(60)
		check(target.hits == 1 and player.stamina < initial, "La vara golpea una vez y consume estamina")
		target.position.z = -1.57
		await frames(8)
		_click()
		await frames(62)
		check(target.hits == (2 if slot == KEY_4 else 1), "Solo la vara a dos manos alcanza a 1,57 m")
		_button(MOUSE_BUTTON_RIGHT, true)
		await frames(9)
		check(player._melee.guard.active, "Las varas conservan la guardia")
		_button(MOUSE_BUTTON_RIGHT, false)
		player.stamina = 0.0
		_click()
		check(not player._melee.strike.is_busy(), "Sin estamina no se inicia el golpe")
	fixture()
	var other := _dummy(Vector3(0, 0, -1.32))
	await frames(10)
	tap(KEY_4)
	_click()
	await frames(30)
	check(other.vitality.trauma > 0.0, "La vara larga inflige trauma al otro personaje")


func _rebound() -> void:
	for slot in [KEY_3, KEY_4]:
		fixture()
		# El mapa usa muros CSG. La cara más cercana está a un metro.
		var wall := CSGBox3D.new()
		wall.position = Vector3(0, 1, -1.02)
		wall.size = Vector3(5, 3, 0.04)
		wall.use_collision = true
		stage.add_child(wall)
		await frames(10)
		tap(slot)
		await frames(8)
		var strike: Strike = player._melee.strike
		var model = player._weapons.pose.model
		var button := KEY_A if slot == KEY_3 else KEY_D
		key(button, true)
		_click()
		key(button, false)
		var contact := Vector3.ZERO
		var retreat := 0.0
		var farthest := 0.0
		for step in 65:
			await physics_frame
			var tip: Vector3 = model.to_global(Vector3.FORWARD * model.rod_length)
			farthest = maxf(farthest, -tip.z)
			if strike.rebound_from < 0.0:
				continue
			if contact == Vector3.ZERO:
				contact = tip
				check(strike.phase == Strike.Phase.RECOVER and player._melee.impact_left > 0.0,
					"El contacto corta el ataque y pausa la vara %d" % slot)
			if strike.progress() <= 0.4:
				retreat = maxf(retreat, tip.z - contact.z)
		check(contact.z < -0.85 and retreat > 0.15, "La punta toca y rebota con la vara %d (%.2f m)" % [slot, retreat])
		check(farthest <= 1.01, "La vara %d respeta la pared al volver a guardia (%.2f m)" % [slot, farthest])
		check(not strike.is_busy() and strike.rebound_from < 0.0, "Termina la recuperación de la vara %d" % slot)

	fixture()
	box(Vector3(0, 1, -1.95), Vector3(5, 3, 0.04))
	await frames(10)
	tap(KEY_4)
	player._weapons.press(&"attack", true, Vector2.UP, true)
	await frames(23)
	check(player._melee.strike.rebound_from >= 0.0 and not player._melee.is_lunging and absf(player.velocity.z) < 0.05,
		"La pared frena el impulso de la estocada")

	fixture()
	await frames(10)
	tap(KEY_4)
	player._weapons.press(&"attack", true, Vector2.UP)
	await frames(36)
	check(player._melee.strike.rebound_normal.y > 0.9 and player._melee.strike.rebound_from > 0.8,
		"El descendente de la vara larga rebota en el suelo al final del arco")
	await frames(30)
	player._weapons.press(&"attack", true, Vector2.DOWN)
	await frames(27)
	check(player._melee.strike.phase == Strike.Phase.ACTIVE, "El ascendente puede salir del suelo")


func _solid_objects() -> void:
	fixture()
	# El poste interrumpe el barrido aunque haya línea de visión hasta el rival.
	box(Vector3(0.70, 1.2, -0.78), Vector3(0.05, 2, 0.14))
	var other := _dummy(Vector3(0, 0, -1.22))
	await frames(10)
	tap(KEY_4)
	_click()
	await frames(30)
	check(player._melee.strike.rebound_from >= 0.0 and is_zero_approx(other.vitality.trauma),
		"El poste corta el arco antes del rival")

	fixture()
	var crate := preload("res://scenes/PhysicsBox.tscn").instantiate()
	crate.position = Vector3(0, 0.75, -1.13)
	crate.size = Vector3(0.55, 1.5, 0.45)
	stage.add_child(crate)
	await frames(10)
	tap(KEY_3)
	var hits := _record_hits(player)
	_click()
	await frames(22)
	check(player._melee.strike.rebound_from >= 0.0 and hits.size() == 1 and absf(crate.position.x) > 0.01,
		"La caja recibe un único impulso y la vara rebota")

	fixture()
	var item := ball(Vector3(0, 1.22, -1.05))
	item.gravity_scale = 0.0
	await frames(10)
	tap(KEY_3)
	hits = _record_hits(player)
	_click()
	await frames(19)
	check(hits.size() == 1 and item.linear_velocity.length() > 0.5 and player._melee.strike.rebound_from < 0.0,
		"El balón sale despedido y permite continuar el arco")


func _grips() -> void:
	fixture()
	await frames(10)
	var pose = player._weapons.pose
	var rig: Skeleton3D = player.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	# Fuera de skeleton_updated el mezclador ya restauró la pose del clip.
	var errors := [INF, INF]
	rig.skeleton_updated.connect(func():
		if not pose.active:
			return
		for i in 2:
			var main: bool = (i == 1) == (pose.side == 1)
			var hand := rig.find_bone("mixamorig_RightHand" if i == 1 else "mixamorig_LeftHand")
			var actual := rig.to_global(rig.get_bone_global_pose(hand).origin)
			errors[i] = actual.distance_to(pose.model.to_global(pose._wrist(main)))
	)
	for slot in [KEY_1, KEY_2, KEY_3, KEY_4]:
		tap(slot)
		_button(MOUSE_BUTTON_RIGHT, true)
		for side in [1, -1]:
			await frames(18)
			var main := 1 if side > 0 else 0
			check(errors[main] < 0.012, "La muñeca principal sigue el arma %d, lado %d" % [slot, side])
			# La pistola es versátil: con la mano secundaria libre se toma con las dos.
			if slot in [KEY_1, KEY_2, KEY_4]:
				check(errors[1 - main] < 0.012, "El apoyo de la segunda mano sigue al arma %d" % slot)
			else:
				check(errors[1 - main] > 0.12, "La mano libre conserva su animación con el arma %d" % slot)
			tap(KEY_Q)
		_button(MOUSE_BUTTON_RIGHT, false)
		await frames(12)


## Mide la muñeca principal contra el arma mientras dura la maniobra.
func _follow(label: String, during: Callable, steps: int) -> void:
	var pose = player._weapons.pose
	var rig: Skeleton3D = player.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	var errors: Array[float] = []
	var hidden := [false]
	var measure := func():
		if not during.call():
			return
		hidden[0] = hidden[0] or not pose.model.visible
		var hand := rig.find_bone("mixamorig_RightHand" if pose.side == 1 else "mixamorig_LeftHand")
		var actual := rig.to_global(rig.get_bone_global_pose(hand).origin)
		errors.append(actual.distance_to(pose.model.to_global(pose._wrist(true))))
	rig.skeleton_updated.connect(measure)
	for i in steps:
		await physics_frame
	rig.skeleton_updated.disconnect(measure)
	check(not errors.is_empty(), label + " ocurre")
	check(not hidden[0], label + " conserva el arma visible")
	check(not errors.is_empty() and errors.max() < 0.03, label + " mantiene el arma en la mano (%.3f)" % (errors.max() if errors else INF))


func _maneuvers() -> void:
	for slot in [KEY_2, KEY_3]:
		fixture()
		await frames(10)
		tap(slot)
		await frames(12)
		var w = player._weapons
		# Rodada desde reposo.
		key(KEY_C, true)
		await frames(10)
		key(KEY_SHIFT, true)
		key(KEY_W, true)
		await frames(3)
		key(KEY_W, false)
		key(KEY_C, false)
		key(KEY_SHIFT, false)
		await _follow("Rodada %d" % slot, func(): return player.is_rolling and w.pose.loose >= 1.0, 70)
		await frames(30)
		check(w.pose.gripping() and w.pose.model.visible, "Tras la rodada vuelve el agarre %d" % slot)
		# Slide en carrera.
		key(KEY_SHIFT, true)
		key(KEY_W, true)
		await frames(40)
		key(KEY_SHIFT, false)
		tap(KEY_C)
		await _follow("Slide %d" % slot, func(): return player.is_sliding and w.pose.loose >= 1.0, 40)
		key(KEY_W, false)
		await frames(80)
		check(w.equipped != &"unarmed" and w.pose.gripping(), "Tras el slide vuelve el agarre %d" % slot)


func _compatibility() -> void:
	fixture()
	var item := ball()
	await frames(10)
	tap(KEY_2)
	await frames(4)
	tap(KEY_F)
	await frames(20)
	check(player.held_object == item and player._weapons.equipped == &"unarmed", "Recoger el balón guarda el arma")
	tap(KEY_1)
	_click()
	await frames(20)
	check(not player.held_object and player._weapons.ammo.pistol == 10, "El clic con balón sigue siendo el pase")
	tap(KEY_1)
	await frames(8)
	_button(MOUSE_BUTTON_RIGHT, true)
	await frames(12)
	player.take_damage(player.max_vitality)
	check(not player._weapons.pose.active and is_equal_approx(player.camera_arm.spring_length, 1.8), "Al perder la conciencia se liberan manos y cámara")
	_button(MOUSE_BUTTON_RIGHT, false)


## Sacar y guardar: el arma sale de su sitio del cuerpo, llega a la mano y vuelve.
## Usa key() en vez de tap() para no saltarse el gesto.
func _draw_animation() -> void:
	fixture()
	await frames(10)
	var w = player._weapons
	var gear = player._gear
	var hand: int = w.pose._hands[1]
	var rig: Skeleton3D = w.pose._rig
	key(KEY_1, true)
	key(KEY_1, false)
	await frames(1)
	var start: Transform3D = w.pose.model.transform
	var mount: Transform3D = gear.mount_transform(&"pistol")
	check(w.equipped == &"pistol" and w.switching, "1 empieza a sacar la pistola")
	check(start.origin.distance_to(mount.origin) < 0.05, "La pistola parte de la funda (%.3f m)" % start.origin.distance_to(mount.origin))
	check(not gear.pieces[&"pistol"].visible, "La funda no dibuja una segunda pistola")
	# La IK se aplica dentro del paso del esqueleto: se mide justo después.
	var reached := [INF]
	var sample := func():
		if w.switching and absf(w.pose.draw - w.pose.REACH_PART) < 0.04:
			var wrist: Vector3 = w.pose.model.transform * w.pose._wrist(true)
			var palm: Vector3 = player.to_local(rig.to_global(rig.get_bone_global_pose(hand).origin))
			reached[0] = minf(reached[0], wrist.distance_to(palm))
	w.pose.modification_processed.connect(sample)
	var fired := false
	var steps := 0
	while w.switching and steps < 60:
		_click()
		await frames(1)
		steps += 1
		fired = fired or w.ammo[&"pistol"] < w.GUNS[&"pistol"].capacity
	w.pose.modification_processed.disconnect(sample)
	await frames(15)
	check(not fired, "No dispara mientras saca el arma")
	check(reached[0] < 0.03, "La mano llega a la pistola antes de sacarla (%.3f m)" % reached[0])
	check(steps >= 30 and steps <= 36, "Sacar la pistola dura unos 0,55 s (%d cuadros)" % steps)
	check(not w.switching and w.pose.gripping(), "Termina con la pistola en la mano")
	# Cambio a otra arma: primero guarda la pistola en la funda.
	key(KEY_2, true)
	key(KEY_2, false)
	await frames(10)
	check(w.equipped == &"pistol" and w.switching and w.pose.draw < 1.0, "2 primero guarda la pistola")
	steps = 0
	while w.equipped == &"pistol" and steps < 60:
		await frames(1)
		steps += 1
	check(w.equipped == &"rifle" and gear.pieces[&"pistol"].visible, "La pistola vuelve a la funda y sale el rifle (%d cuadros)" % steps)
	await frames(1)
	var rifle_mount: Transform3D = gear.mount_transform(&"rifle")
	check(w.pose.model.transform.origin.distance_to(rifle_mount.origin) < 0.08, "El rifle parte de la espalda")
	await frames(45)
	check(not w.switching and w.pose.gripping(), "Termina con el rifle en la mano")
	# 0 guarda el arma: sigue en la mano hasta llegar a la espalda.
	key(KEY_0, true)
	key(KEY_0, false)
	await frames(5)
	check(w.equipped == &"rifle" and w.pose.model.visible, "0 guarda el rifle con la mano")
	await frames(40)
	check(w.equipped == &"unarmed" and not w.pose.model.visible and gear.pieces[&"rifle"].visible, "El rifle queda en la espalda")
	# Cambiar de idea a medio guardar vuelve a sacar la misma arma.
	key(KEY_3, true)
	key(KEY_3, false)
	await frames(40)
	key(KEY_4, true)
	key(KEY_4, false)
	await frames(8)
	key(KEY_3, true)
	key(KEY_3, false)
	await frames(40)
	check(w.equipped == &"baton" and not w.switching, "Volver a pulsar la misma arma a medio guardar la conserva")
