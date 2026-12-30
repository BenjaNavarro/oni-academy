extends "res://tools/test_melee.gd"
## godot --headless --fixed-fps 60 --script tools/test_weapons.gd

const Target = preload("res://scenes/practice_target.tscn")


func _run() -> void:
	await _range()
	await _guns()
	await _cover()
	for slot in [KEY_3, KEY_4]:
		await _guard_cut(slot)
	await _rods()
	for slot in [KEY_3, KEY_4]:
		await _rod_thrust(slot)
		await _thrust_stride(slot)
	for slot in [KEY_0, KEY_3, KEY_4]:
		await _guard_steps(slot)
	await _lateral_gait()
	for slot in [KEY_0, KEY_3, KEY_4, KEY_1, KEY_2]:
		await _defensive_step(slot)
	await _defensive_inputs()
	await _held_diagonals()
	await _rebound()
	await _guard_bounce()
	await _solid_objects()
	await _grips()
	await _guard_wrists()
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
	gear_up()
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
	check(player._melee.lead_side == -1 and w.pose.side == 1, "Q cambia de hombro, no de mano")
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
		check(player._melee.strike.is_busy() and not player._melee.strike.feint, "El toque con vara es un golpe")
		_guard_tap()
		check(player._melee.strike.feint, "La guardia al preparar la vara amaga")
		tap(KEY_1)
		check(player._weapons.equipped in [&"baton", &"staff"], "No cambia de arma durante un golpe")
		mouse(true)
		await frames(60)
		mouse(false)
		check(target.hits == 1 and player.stamina < initial, "La vara golpea una vez y consume estamina")
		target.position.z = -1.57
		await frames(8)
		mouse(true)
		await frames(62)
		mouse(false)
		check(target.hits == (2 if slot == KEY_4 else 1), "Solo la vara a dos manos alcanza a 1,57 m")
		var before_guard: float = player.stamina
		_button(MOUSE_BUTTON_RIGHT, true)
		check(player.stamina == before_guard, "Levantar la guardia con la vara %d es gratis" % slot)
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
	mouse(true)
	await frames(30)
	mouse(false)
	check(other.vitality.trauma > 0.0, "La vara larga inflige trauma al otro personaje")


## Cubrirse al recuperarse lleva el arma a la guardia sin saltos, y la estela sigue a la punta.
func _guard_cut(slot: Key) -> void:
	fixture()
	await frames(10)
	tap(slot)
	await frames(12)
	var strike: Strike = player._melee.strike
	var rig: Skeleton3D = player._foot_ik.get_parent()
	var model = player._weapons.pose.model
	var trail := preload("res://scripts/player/animation/strike_trail.gd").new()
	trail.setup(player, rig, player._melee, player._weapons.pose.rod_grip)
	var data := {"tip": Vector3.INF, "jump": 0.0, "gap": 0.0, "cut": false}
	rig.skeleton_updated.connect(func():
		var tip: Vector3 = model.transform * (Vector3.FORWARD * float(strike.tech.get("reach", 1.0)))
		if data.tip != Vector3.INF and (data.cut or strike.phase == Strike.Phase.RECOVER):
			data.jump = maxf(data.jump, tip.distance_to(data.tip))
		data.tip = tip
		if strike.phase == Strike.Phase.ACTIVE:
			data.gap = maxf(data.gap, player.to_local(trail._edge(strike, true, strike.active_sweep())[1]).distance_to(tip))
	)
	_click()
	while strike.phase != Strike.Phase.RECOVER:
		await physics_frame
	_button(MOUSE_BUTTON_RIGHT, true)
	for i in 24:
		await physics_frame
		data.cut = data.cut or not strike.is_busy()
	check(player._melee.guard.active and data.cut, "La vara %d se cubre al recuperarse" % slot)
	check(data.jump < 0.45, "El arma %d va a la guardia sin saltar (%.2f m por paso)" % [slot, data.jump])
	check(data.gap < 0.05, "La estela sale de la punta del arma %d (%.3f m)" % [slot, data.gap])
	_button(MOUSE_BUTTON_RIGHT, false)


func _guard_tap() -> void:
	_button(MOUSE_BUTTON_RIGHT, true)
	_button(MOUSE_BUTTON_RIGHT, false)


## Pulsar al arrancar y retomar antes de alcanzar la velocidad de carrera.
## Medir el brazo después del IK para detectar una estocada que salga del pecho.
func _rod_thrust(slot: Key) -> void:
	fixture()
	await frames(10)
	tap(slot)
	# El montante, con un zurdo.
	if slot == KEY_4:
		player._melee.main_side = -1
	await frames(12)
	var strike: Strike = player._melee.strike
	var rig: Skeleton3D = player._foot_ik.get_parent()
	var model = player._weapons.pose.model
	var prefix := "mixamorig_Right" if slot == KEY_3 else "mixamorig_Left"
	var joints := {}
	rig.skeleton_updated.connect(func():
		for joint in ["Arm", "ForeArm", "Hand"]:
			var bone := rig.find_bone(prefix + joint)
			joints[joint] = player.to_local(rig.to_global(rig.get_bone_global_pose(bone).origin))
	)
	key(KEY_SHIFT, true)
	key(KEY_W, true)
	_click()
	_guard_tap()
	check(strike.feint and strike.cut == Catalog.Cut.THRUST, "Shift + W + clic y guardia amaga la estocada desde el primer paso")
	var sequence := strike.sequence
	var drawn := -INF
	var advanced := INF
	var aimed := false
	for step in 40:
		await physics_frame
		if step == 5:
			mouse(true)
		if strike.feint:
			if joints.ForeArm.z > joints.Arm.z + 0.12 and joints.ForeArm.z > joints.Hand.z + 0.10:
				drawn = maxf(drawn, joints.ForeArm.z)
		elif strike.phase == Strike.Phase.ACTIVE:
			advanced = minf(advanced, joints.ForeArm.z)
			var tip: Vector3 = model.transform * (Vector3.FORWARD * model.rod_length)
			aimed = aimed or (model.position.z < -0.25 and absf(tip.x) < 0.15 and absf(tip.y - model.position.y) < 0.10)
	mouse(false)
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	check(strike.sequence == sequence + 1 and strike.cut == Catalog.Cut.THRUST and strike.entry_sweep > 0.0,
		"El segundo clic retoma la estocada de la vara %d desde el amague" % slot)
	check(drawn - advanced > 0.28 and aimed, "El codo sale desde atrás y la punta avanza de frente con la vara %d" % slot)

	# Soltar también la dirección aísla el paso propio del ataque.
	fixture()
	var target := _dummy(Vector3(0, 0, -1.15))
	var hits := _record_hits(player)
	await frames(10)
	tap(slot)
	key(KEY_SHIFT, true)
	key(KEY_W, true)
	_click()
	_guard_tap()
	key(KEY_W, false)
	await frames(30)
	check(hits.is_empty() and target.vitality.trauma == 0.0 and absf(player.position.z) < 0.01,
		"El amague de estocada no golpea ni añade impulso con la vara %d" % slot)
	key(KEY_W, true)
	mouse(true)
	await frames(38)
	mouse(false)
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	check(hits.size() == 1 and target.vitality.trauma > 0.0, "La estocada completa impacta una sola vez con la vara %d" % slot)


## Al correr, el pie que cae con la extensión se queda en el mismo sitio
## del mundo mientras la cadera lo alcanza. No se suma velocidad a la carrera.
func _thrust_stride(slot: Key) -> void:
	fixture()
	await frames(10)
	tap(slot)
	key(KEY_SHIFT, true)
	key(KEY_W, true)
	await frames(46)
	var rig: Skeleton3D = player._foot_ik.get_parent()
	var strike: Strike = player._melee.strike
	var feet := {}
	rig.skeleton_updated.connect(func():
		for side in ["Right", "Left"]:
			var bone := rig.find_bone("mixamorig_" + side + "Foot")
			feet[side] = rig.to_global(rig.get_bone_global_pose(bone).origin)
	)
	mouse(true)
	var support: Array[float] = []
	var planted := false
	var follows_gait := true
	var ticks := Engine.physics_ticks_per_second
	for i in 42:
		await physics_frame
		if strike.phase != Strike.Phase.ACTIVE:
			continue
		var speed: float = -player.velocity.z
		follows_gait = follows_gait and speed > player.speed_base and speed <= player.speed_run + 0.01 \
			and absf(-player.get_position_delta().z * ticks - speed) < 0.01
		if strike.active_sweep() < Strike.THRUST_REACH:
			continue
		var front: Vector3 = feet.Right if feet.Right.z < feet.Left.z else feet.Left
		var rear: Vector3 = feet.Left if feet.Right.z < feet.Left.z else feet.Right
		if support.is_empty():
			planted = front.y < 0.11 and rear.y > front.y + 0.025 and rear.z - front.z > 0.55
		support.append(front.z)
	mouse(false)
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	check(follows_gait and planted, "La vara %d abre la zancada al extender el brazo sin acelerar ni frenar de golpe" % slot)
	check(support.size() >= 3 and support.max() - support.min() < 0.025, "El pie que recibe el peso no patina con la vara %d" % slot)

	fixture()
	await frames(10)
	tap(slot)
	key(KEY_SHIFT, true)
	key(KEY_W, true)
	mouse(true)
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	var peak := 0.0
	for i in 42:
		await physics_frame
		peak = maxf(peak, -player.get_position_delta().z * ticks)
	mouse(false)
	check(-player.position.z > 0.15 and -player.position.z <= 0.31 and peak < player.speed_base and is_zero_approx(player.velocity.z),
		"Si se suelta W, la vara %d aporta solo un paso y no deja velocidad residual" % slot)


## Medir los apoyos finales en el rig, incluida la rotación de los dedos.
func _track_feet() -> Dictionary:
	var rig: Skeleton3D = player._foot_ik.get_parent()
	var joints := {}
	rig.skeleton_updated.connect(func():
		for joint in ["LeftFoot", "RightFoot", "LeftToeBase", "RightToeBase"]:
			var bone := rig.find_bone("mixamorig_" + joint)
			joints[joint] = player.to_local(rig.to_global(rig.get_bone_global_pose(bone).origin))
	)
	return joints


func _guard_steps(slot: Key) -> void:
	fixture()
	await frames(10)
	tap(slot)
	# Empezar con el pie izquierdo delante en las tres guardias. Tras Q queda delante el derecho.
	if slot != KEY_4:
		tap(KEY_Q)
	_button(MOUSE_BUTTON_RIGHT, true)
	var joints := _track_feet()
	await frames(22)
	var rest: Vector3 = joints.LeftFoot
	var rear: Vector3 = joints.RightFoot
	var origin_z: float = player.position.z
	key(KEY_W, true)
	await frames(4)
	var travel: float = origin_z - player.position.z
	check(rest.z + travel - joints.LeftFoot.z > 0.01 and absf(rear.z + travel - joints.RightFoot.z) < 0.005,
		"Abre el pie delantero y el trasero sigue apoyado")
	var walk: float = player.get_horizontal_speed()
	for quick in [false, true]:
		if quick:
			key(KEY_SHIFT, true)
		await frames(10)
		var min_gap := INF
		var max_gap := 0.0
		var max_width := 0.0
		var together := 0
		var last_front: float = player.position.z + joints.LeftToeBase.z
		var last_rear: float = player.position.z + joints.RightToeBase.z
		var max_ground := 0.0
		var min_heel := INF
		for i in 60:
			await physics_frame
			var gap: float = joints.RightFoot.z - joints.LeftFoot.z
			min_gap = minf(min_gap, gap)
			max_gap = maxf(max_gap, gap)
			max_width = maxf(max_width, absf(joints.RightFoot.x - joints.LeftFoot.x))
			var front_z: float = player.position.z + joints.LeftToeBase.z
			var rear_z: float = player.position.z + joints.RightToeBase.z
			if last_front - front_z > 0.003 and last_rear - rear_z > 0.003:
				together += 1
			last_front = front_z
			last_rear = rear_z
			max_ground = maxf(max_ground, minf(joints.LeftToeBase.y, joints.RightToeBase.y))
			min_heel = minf(min_heel, minf(joints.LeftFoot.y, joints.RightFoot.y))
		check(min_gap > 0.25 and max_gap < 0.58 and max_gap - min_gap > 0.08, "Paso corto sin invertir la guardia")
		check(max_width < 0.20, "Los tobillos se mantienen cerca del eje de avance")
		check(together >= 20, "Los pies avanzan juntos en el tramo central del paso")
		check(max_ground < 0.015, "Siempre hay un antepié en el suelo")
		check((min_heel > rest.y + 0.01) == quick, "Solo Shift mantiene elevados los talones")
	check(player._melee.guard.active and walk < player.get_horizontal_speed() and player.get_horizontal_speed() < player.speed_base,
		"Shift acelera el arrastre manteniendo el bloqueo")
	key(KEY_W, false)
	await frames(20)
	check(player.get_horizontal_speed() < 0.01 and joints.LeftFoot.distance_to(rest) < 0.01, "Al parar vuelve al apoyo de guardia")
	tap(KEY_Q)
	await frames(24)
	origin_z = player.position.z
	rear = joints.LeftFoot
	key(KEY_S, true)
	await frames(4)
	check(joints.RightFoot.z < -0.1 and player.position.z - origin_z + joints.LeftFoot.z - rear.z > 0.02,
		"Tras cambiar de hombro abre el pie trasero al retroceder")
	_button(MOUSE_BUTTON_RIGHT, false)
	await frames(35)
	check(player.get_horizontal_speed() > player.speed_base, "Soltar la guardia recupera la carrera")
	key(KEY_S, false)
	key(KEY_SHIFT, false)


## De lado y en diagonal el pie de apoyo queda plantado, también en guardia y al apuntar.
func _lateral_gait() -> void:
	for mode in [[KEY_0, false], [KEY_1, true], [KEY_0, true], [KEY_4, true]]:
		for keys in [[KEY_A], [KEY_D], [KEY_W, KEY_A], [KEY_S, KEY_D]]:
			fixture()
			await frames(10)
			tap(mode[0])
			if mode[1]:
				_button(MOUSE_BUTTON_RIGHT, true)
			var joints := _track_feet()
			await frames(20)
			for code in keys:
				key(code, true)
			await frames(45)
			var slide := 0.0
			var last := {}
			for i in 60:
				await physics_frame
				var low := "LeftToeBase" if joints.LeftToeBase.y < joints.RightToeBase.y else "RightToeBase"
				var world := {}
				for joint in ["LeftToeBase", "RightToeBase"]:
					world[joint] = player.to_global(joints[joint])
				if not last.is_empty():
					slide += Vector2(world[low].x - last[low].x, world[low].z - last[low].z).length()
				last = world
			check(slide < 0.25 * player.get_horizontal_speed(), "El pie de apoyo patina al andar de lado %s / %s (%.2f m)" % [mode, keys, slide])
			for code in keys:
				key(code, false)
			_button(MOUSE_BUTTON_RIGHT, false)


## Dirección + toque de Espacio.
func _step(code: Key) -> void:
	key(code, true)
	tap(KEY_SPACE)
	key(code, false)


## La esquiva conserva la protección real o la mira durante todo el paso.
func _defensive_step(slot: Key) -> void:
	fixture()
	await frames(10)
	tap(slot)
	_button(MOUSE_BUTTON_RIGHT, true)
	var joints := _track_feet()
	await frames(20)
	var gun := slot in [KEY_1, KEY_2]
	var pose = player._weapons.pose
	var zoom: float = player.camera_arm.spring_length
	var ticks := Engine.physics_ticks_per_second
	var duration := ceili(player.defensive_step_duration * ticks)
	# Una o dos teclas y un toque de Espacio.
	var moves := {[KEY_A]: Vector3.LEFT, [KEY_D]: Vector3.RIGHT, [KEY_W]: Vector3.FORWARD, [KEY_S]: Vector3.BACK,
		[KEY_S, KEY_A]: Vector3(-1, 0, 1), [KEY_S, KEY_D]: Vector3(1, 0, 1),
		[KEY_W, KEY_A]: Vector3(-1, 0, -1), [KEY_W, KEY_D]: Vector3(1, 0, -1)}
	for keys in moves:
		var code := "+".join(keys.map(OS.get_keycode_string))
		var start: Vector3 = player.position
		var initial: float = player.stamina
		for part in keys:
			key(part, true)
		tap(KEY_SPACE)
		for part in keys:
			key(part, false)
		var defended := true
		var grounded := true
		var lift := 0.0
		for step in duration:
			await physics_frame
			grounded = grounded and player.is_on_floor() and player.active_model_animation == "runtime/idle"
			grounded = grounded and minf(joints.LeftToeBase.y, joints.RightToeBase.y) < 0.015
			lift = maxf(lift, maxf(joints.LeftToeBase.y, joints.RightToeBase.y))
			if gun:
				defended = defended and pose.aim == 1.0 and is_equal_approx(zoom, player.camera_arm.spring_length)
			else:
				defended = defended and player._melee.guard.active and (slot == KEY_0 or pose.block == 1.0)
			if slot != KEY_0:
				defended = defended and pose.gripping()
		var moved: Vector3 = player.position - start
		var expected: Vector3 = moves[keys].normalized() * player.defensive_step_distance
		check(lift > 0.04, "Los pies acompañan el paso %d / %s" % [slot, code])
		check(grounded and moved.distance_to(expected) < 0.01, "Paso corto a ras del suelo %d / %s" % [slot, code])
		check(defended, "Conserva el bloqueo o la mira en el paso %d / %s" % [slot, code])
		var cost: float = player.action_cost(player.defensive_step_stamina_cost, &"dodge")
		check(is_equal_approx(initial - player.stamina, cost), "Un solo cobro por paso %d / %s" % [slot, code])
		await frames(ceili(player.dodge_recovery * ticks) + 2)
		check(not player.is_dashing and player.get_horizontal_speed() < 0.01, "Sin impulso residual %d / %s" % [slot, code])
	_button(MOUSE_BUTTON_RIGHT, false)
	await frames(12)
	_step(KEY_D)
	await physics_frame
	check(player.active_model_animation == "runtime/dodge_right" and player.velocity.y > 0.0,
		"Al soltar el botón derecho vuelve la esquiva normal %d" % slot)


func _defensive_inputs() -> void:
	fixture()
	var attacker := _dummy(Vector3(0, 0, -1.4))
	await frames(10)
	_button(MOUSE_BUTTON_RIGHT, true)
	await frames(20)
	key(KEY_A, true)
	tap(KEY_SPACE)
	key(KEY_A, false)
	await frames(6)
	var hit := preload("res://scripts/player/melee/melee_controller.gd").Hit.new()
	hit.attacker = attacker
	hit.source = attacker._melee
	hit.trauma = 10.0
	check(player._dash.stepping and player.receive_melee_hit(hit) == Guard.Result.BLOCKED,
		"A + Espacio conserva el bloqueo sin renovar el desvío")
	_button(MOUSE_BUTTON_RIGHT, false)
	await frames(18)
	check(not player._melee.guard.active and absf(player.position.x + player.defensive_step_distance) < 0.01,
		"Soltar el bloqueo durante el paso no lo convierte en una esquiva larga")
	tap(KEY_2)
	_button(MOUSE_BUTTON_RIGHT, true)
	_step(KEY_S)
	await frames(12)
	check(player._dash.stepping and player._weapons.pose.aim == 1.0, "Apuntar y esquivar en el mismo cuadro")
	await frames(10)
	var start: Vector3 = player.position
	player.start_dash()
	await frames(7)
	check(player._dash.stepping and player._weapons.pose.aim == 1.0, "El dash directo también respeta la mira")
	_step(KEY_D)
	_button(MOUSE_BUTTON_RIGHT, false)
	await frames(32)
	var expected: Vector3 = start + (Vector3.FORWARD + Vector3.RIGHT) * player.defensive_step_distance
	check(player.position.distance_to(expected) < 0.01 and player._weapons.pose.aim == 0.0,
		"Soltar la mira no alarga el paso encadenado")
	_button(MOUSE_BUTTON_RIGHT, true)
	await frames(12)
	player.stamina = 0.0
	_step(KEY_W)
	await physics_frame
	check(not player.is_dashing and player._weapons.pose.aim == 1.0, "Sin estamina mantiene la mira en el sitio")
	_button(MOUSE_BUTTON_RIGHT, false)


## Mantener las teclas y soltar una antes que Espacio, como al jugar.
func _held_diagonals() -> void:
	for early in [false, true]:
		fixture()
		await frames(10)
		_button(MOUSE_BUTTON_RIGHT, true)
		await frames(20)
		key(KEY_S, true)
		key(KEY_A, true)
		await frames(6)
		key(KEY_SPACE, true)
		await frames(3)
		if early:
			key(KEY_S, false)
		await frames(2)
		var start: Vector3 = player.position
		key(KEY_SPACE, false)
		await frames(3)
		check(player._dash.stepping and player.is_on_floor(), "S + A + Espacio esquiva en guardia, sin saltar")
		key(KEY_S, false)
		key(KEY_A, false)
		await frames(25)
		var moved: Vector3 = player.position - start
		check(absf(moved.length() - player.defensive_step_distance) < 0.05 and absf(moved.x + moved.z) < 0.05,
			"El paso sale a 45 grados (%s)" % moved)
		_button(MOUSE_BUTTON_RIGHT, false)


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
		mouse(true)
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
		mouse(false)
		check(contact.z < -0.85 and retreat > 0.15, "La punta toca y rebota con la vara %d (%.2f m)" % [slot, retreat])
		check(farthest <= 1.01, "La vara %d respeta la pared al volver a guardia (%.2f m)" % [slot, farthest])
		check(not strike.is_busy() and strike.rebound_from < 0.0, "Termina la recuperación de la vara %d" % slot)

	fixture()
	box(Vector3(0, 1, -1.95), Vector3(5, 3, 0.04))
	await frames(10)
	tap(KEY_4)
	player._weapons.press(&"attack", true, Vector2.UP, true)
	# El avance lo hace el paso de la vara. La velocidad de marcha puede
	# ser cero incluso antes del contacto y el tiempo depende del arma.
	for i in 45:
		await physics_frame
		if player._melee.strike.rebound_from >= 0.0:
			break
	var stopped_z: float = player.position.z
	check(stopped_z < -0.1 and player._melee.strike.rebound_from >= 0.0, "La estocada avanza hasta tocar la pared")
	await frames(7)
	check(not player._melee.is_lunging and absf(player.velocity.z) < 0.05 and is_equal_approx(player.position.z, stopped_z),
		"La pared detiene el paso de la estocada")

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


## Una guardia rechaza el arma como una pared, sin cambiar los tiempos del golpe.
func _guard_bounce() -> void:
	for id in [&"baton", &"katana", &"staff", &"hammer"]:
		for parry in [false, true]:
			for move in [Vector2.LEFT, Vector2.RIGHT]:
				await _bounce_case(id, parry, move)

	# Quien se cubre protege a quien tiene detrás.
	fixture()
	var other := _dummy(Vector3(0, 0, -1.15))
	var behind := _dummy(Vector3(-0.75, 0, -0.95))
	await _arm(&"staff", other)
	player._weapons.press(&"attack", true, Vector2.LEFT)
	await frames(50)
	check(player._melee.strike.sequence == 1 and behind.vitality.trauma == 0.0 and other.vitality.trauma > 0.0,
		"El arma bloqueada no sigue hasta el siguiente (%.1f)" % behind.vitality.trauma)

	# La estocada se detiene en la guardia.
	fixture()
	other = _dummy(Vector3(0, 0, -1.6))
	await _arm(&"katana", other)
	player._weapons.press(&"attack", true, Vector2.UP, true)
	var bounced := false
	for i in 60:
		await physics_frame
		if player._melee.bounce.is_busy():
			bounced = true
			break
	check(bounced and not player._melee.is_lunging, "La estocada bloqueada pierde el impulso")

	# Enlazar otro golpe toma el arma donde quedó.
	fixture()
	other = _dummy(Vector3(0, 0, -1.15))
	await _arm(&"katana", other)
	player._weapons.press(&"attack", true, Vector2.LEFT)
	await frames(6)
	player._weapons.press(&"attack", true, Vector2.RIGHT)
	var model = player._weapons.pose.model
	var last: Vector3 = model.to_global(Vector3.FORWARD * model.rod_length)
	var jump := 0.0
	for i in 130:
		await physics_frame
		var tip: Vector3 = model.to_global(Vector3.FORWARD * model.rod_length)
		jump = maxf(jump, tip.distance_to(last))
		last = tip
	check(player._melee.strike.sequence == 2, "Tras el rebote sale el golpe guardado")
	check(jump < 0.6, "Y el arma no salta entre los dos (%.2f m)" % jump)
	check(not player._melee.bounce.is_busy(), "El rebote termina")


func _arm(id: StringName, other: Node) -> void:
	await frames(8)
	player.inventory.add(id)
	player.equip(id)
	other.movement_input.emit_action(&"block-aim", true)
	await frames(36)


func _bounce_case(id: StringName, parry: bool, move: Vector2) -> void:
	fixture()
	var long := id in [&"staff", &"hammer"]
	var other := _dummy(Vector3(0, 0, -1.4 if long else -1.15))
	await _arm(id, other)
	var melee = player._melee
	var model = player._weapons.pose.model
	var results := _record_hits(player)
	player._weapons.press(&"attack", true, move)
	var tech: Dictionary = melee.strike.tech
	var full := float(tech.windup) + float(tech.active) + float(tech.recover)
	var label := "%s %s %s" % [id, "desviada" if parry else "bloqueada", move]
	var near := INF
	var jump := 0.0
	var before := Vector3.ZERO
	var paused := 0.0
	var stun := 0.0
	var busy := 0
	var loose := false
	for i in 110:
		if parry and results.is_empty():
			other._melee.guard.lockout_left = 0.0
			other._melee.guard.press(true)
		await physics_frame
		await process_frame
		if melee.is_busy:
			busy = i + 1
		if results.is_empty():
			continue
		var tip: Vector3 = model.to_global(Vector3.FORWARD * model.rod_length)
		if before == Vector3.ZERO:
			check(melee.bounce.rebound_from >= 0.0 and melee.bounce.phase == Strike.Phase.RECOVER, "Rebota: " + label)
			paused = melee.impact_left
			stun = melee.stagger_left
		else:
			jump = maxf(jump, tip.distance_to(before))
		before = tip
		if melee.stagger_left > 0.0:
			loose = loose or player._weapons.pose.loose_target
		# Después ya vuelve al reposo, que con la vara larga llega hasta el rival.
		if melee.bounce.progress() > 0.5 or not melee.bounce.is_busy():
			continue
		var axis: Vector3 = other.global_position
		var pair := Geometry3D.get_closest_points_between_segments(model.global_position, tip, axis + Vector3.UP * 0.5, axis + Vector3.UP * 1.6)
		near = minf(near, pair[0].distance_to(pair[1]))
	check(results == [Guard.Result.PARRIED if parry else Guard.Result.BLOCKED], "Un solo contacto: " + label)
	check(near > 0.15, "No atraviesa al defensor: %s (%.2f m)" % [label, near])
	check(jump < 0.45, "El arma vuelve sin saltos: %s (%.2f m)" % [label, jump])
	if parry:
		check(stun > 0.3 and not loose, "Aturdido, el arma sigue en las manos: " + label)
	else:
		var expected: float = (full + melee.BLOCK_RECOIL + paused) * 60.0
		check(absf(busy - expected) <= 4.0, "Rebotar no cambia la recuperación: %s (%d de %.0f cuadros)" % [label, busy, expected])


func _solid_objects() -> void:
	fixture()
	# El poste interrumpe el barrido aunque haya línea de visión hasta el rival.
	box(Vector3(0.70, 1.2, -0.78), Vector3(0.05, 2, 0.14))
	var other := _dummy(Vector3(0, 0, -1.22))
	await frames(10)
	tap(KEY_4)
	mouse(true)
	await frames(30)
	mouse(false)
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
	mouse(true)
	await frames(22)
	mouse(false)
	check(player._melee.strike.rebound_from >= 0.0 and hits.size() == 1 and absf(crate.position.x) > 0.01,
		"La caja recibe un único impulso y la vara rebota")

	fixture()
	var item := ball(Vector3(0, 1.22, -1.05))
	item.gravity_scale = 0.0
	await frames(10)
	tap(KEY_3)
	hits = _record_hits(player)
	mouse(true)
	await frames(19)
	mouse(false)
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
			var bone := rig.global_transform * rig.get_bone_global_pose(hand)
			if pose.Guns.is_gun(pose.weapon):
				errors[i] = bone.origin.distance_to(pose.model.to_global(pose._wrist(main)))
			else:
				# La mano gira alrededor del mango para no doblar la muñeca: lo que no puede
				# moverse es el punto de la palma que lo sujeta.
				errors[i] = pose.palm_point(bone).distance_to(pose.model.to_global(Vector3(0, 0, pose._wrist(main).z)))
	)
	for slot in [KEY_1, KEY_2, KEY_3, KEY_4]:
		tap(slot)
		_button(MOUSE_BUTTON_RIGHT, true)
		for side in [1, -1]:
			player._melee.main_side = side
			await frames(24)
			var main := 1 if side > 0 else 0
			check(errors[main] < 0.012, "La muñeca principal sigue el arma %d, lado %d" % [slot, side])
			# La pistola es versátil: con la mano secundaria libre se toma con las dos.
			if slot in [KEY_1, KEY_2, KEY_4]:
				check(errors[1 - main] < 0.012, "El apoyo de la segunda mano sigue al arma %d" % slot)
			else:
				check(errors[1 - main] > 0.12, "La mano libre conserva su animación con el arma %d" % slot)
		player._melee.main_side = 1
		_button(MOUSE_BUTTON_RIGHT, false)
		await frames(12)


## El eje +Y de la mano va de la muñeca a los nudillos. En guardia debe
## prolongar la línea del antebrazo sin sacar la palma de la empuñadura.
func _guard_wrists() -> void:
	fixture()
	await frames(10)
	player.inventory.add(&"katana")
	player._make_room_for(&"katana")
	player.equip(&"katana")
	var pose = player._weapons.pose
	var rig: Skeleton3D = player.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	var bends := [INF, INF]
	var gaps := [INF, INF]
	var elbows := [0.0, 0.0]
	rig.skeleton_updated.connect(func():
		for i in 2:
			var hand := rig.find_bone("mixamorig_RightHand" if i else "mixamorig_LeftHand")
			var wrist := rig.get_bone_global_pose(hand)
			var elbow := rig.get_bone_global_pose(rig.get_bone_parent(hand)).origin
			var main: bool = (i == 1) == (pose.side == 1)
			bends[i] = rad_to_deg(elbow.direction_to(wrist.origin).angle_to(wrist.basis.y))
			elbows[i] = player.to_local(rig.to_global(elbow)).x * (1 if i else -1)
			var grip: Vector3 = pose.model.to_global(pose._wrist(main))
			if not main and pose.both == 0.0:
				grip = player._off_hand_pose.model.global_transform * (player._off_hand_pose._blade_turn() * pose.off_wrist())
			gaps[i] = rig.to_global(wrist.origin).distance_to(grip)
	)
	await frames(30)
	for item in [&"free", &"grip", &"knife"]:
		if item == &"knife":
			player.inventory.add(item)
		player._off_hand.choose(item)
		_button(MOUSE_BUTTON_RIGHT, true)
		# Diestro, zurdo y diestro con la cámara al otro lado: ahí la muñeca cede algo más.
		for stance in [[1, 1], [-1, -1], [1, -1]]:
			var side: int = stance[0]
			player._melee.main_side = side
			if player._melee.lead_side != stance[1]:
				tap(KEY_Q)
			for low in [false, true]:
				key(KEY_C, low)
				await frames(24)
				var label := "%s, mano %d, hombro %d, baja=%s" % [item, side, stance[1], low]
				check(player._melee.lead_side == stance[1], "Hombro adelantado en " + label)
				check(pose.block == 1.0 and pose.side == side and player._melee.guard.low == low and player._off_hand.item == item, "Guardia de katana " + label)
				for i in 2:
					if item == &"free" and (i == 1) != (side == 1):
						continue
					check(bends[i] < ((10.0 if side == stance[1] else 30.0) if item == &"grip" else 1.0), "Muñeca %d alineada en %s (%.1f°)" % [i, label, bends[i]])
					check(gaps[i] < 0.012, "Agarre %d en %s (%.3f m)" % [i, label, gaps[i]])
					check(elbows[i] > 0.10, "Codo %d fuera del torso en %s" % [i, label])
			key(KEY_C, false)
		player._melee.main_side = 1
		tap(KEY_Q)
		_button(MOUSE_BUTTON_RIGHT, false)
		await frames(20)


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
		player.abilities.set_rank(&"acrobatics", 3)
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
		# Slide con el impulso de un bunny hop.
		key(KEY_SHIFT, true)
		key(KEY_W, true)
		await frames(40)
		key(KEY_SHIFT, false)
		player.bhop_speed_bonus = 4.0
		tap(KEY_C)
		# El arma de fuego sigue empuñada para disparar; la vara acompaña a la mano.
		var held: float = 0.0 if slot == KEY_2 else 1.0
		await _follow("Slide %d" % slot, func(): return player.is_sliding and is_equal_approx(w.pose.loose, held), 40)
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
	mouse(true)
	await frames(20)
	mouse(false)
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
