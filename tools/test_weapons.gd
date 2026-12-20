extends "res://tools/test_melee.gd"
## godot --headless --fixed-fps 60 --script tools/test_weapons.gd

const Target = preload("res://scenes/practice_target.tscn")


func _run() -> void:
	await _range()
	await _guns()
	await _cover()
	await _rods()
	await _grips()
	await _maneuvers()
	await _compatibility()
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
			if slot in [KEY_2, KEY_4]:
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
	tap(KEY_E)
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
