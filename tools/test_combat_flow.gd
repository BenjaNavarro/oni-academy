extends "res://tools/test_melee.gd"
## godot --headless --fixed-fps 60 --script tools/test_combat_flow.gd

const MeleeController = preload("res://scripts/player/melee/melee_controller.gd")


func _run() -> void:
	await _free_attacks()
	await _directions_by_weapon()
	await _input_window()
	await _defense()
	await _exposed()
	await _trampled()
	await _contact()
	await _rods_and_shots()
	await _practice()
	stage.free()
	await process_frame
	print("Combate. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _click() -> void:
	mouse(true)
	mouse(false)


func _free_attacks() -> void:
	fixture()
	_dummy(Vector3(0, 0, -1.10))
	await frames(10)
	var hits := _record_hits(player)
	var snapshots := []
	var starts := []
	player._melee.strike_started.connect(func(_kind, _cut):
		snapshots.append(player._melee.strike.tech.duplicate())
		starts.append(Engine.get_physics_frames())
	)
	mouse(true)
	for i in 4:
		await frames(12)
		mouse(false)
		mouse(true)
		for frame in 30:
			if starts.size() == i + 2:
				break
			await physics_frame
	await frames(22)
	mouse(false)
	check(hits.size() == 5, "Cinco directos seguidos alcanzan al objetivo (%s)" % [hits])
	check(snapshots.size() == 5 and snapshots.count(snapshots[0]) == 5,
		"Repetir el directo conserva trayectoria, daño, preparación, costo y empuje")
	if starts.size() == 5:
		check(starts[4] - starts[3] <= starts[1] - starts[0] + 1 and starts[3] - starts[2] <= starts[1] - starts[0] + 1,
			"El tercer golpe no obliga a una pausa extra (%s)" % [starts])

	for second in [&"attack", &"kick"]:
		fixture()
		await frames(10)
		var moves := _record_strikes()
		mouse(true)
		await frames(12)
		mouse(false)
		player.movement_input.emit_action(second, true)
		await frames(22)
		player.movement_input.emit_action(second, false)
		tap(KEY_V)
		await frames(36)
		if second == &"kick":
			check(moves.size() == 3 and player._melee.strike.tech.spin, "La patada encadenada da la vuelta (%s)" % [moves])
		else:
			check(moves.size() == 3 and moves.back() == [Catalog.Kind.KICK, Catalog.Cut.STRAIGHT],
				"Una V neutra tras puñetazos es frontal (%s)" % [moves])
			check(player._melee.strike.tech.knockback == Catalog.technique(Catalog.Kind.KICK, Catalog.Cut.STRAIGHT).knockback,
				"La patada mantiene su empuje al mezclar botones")


func _directions_by_weapon() -> void:
	var directions := {
		Vector2.LEFT: Catalog.Cut.LEFT, Vector2.RIGHT: Catalog.Cut.RIGHT,
		Vector2.UP: Catalog.Cut.DOWN, Vector2.DOWN: Catalog.Cut.UP,
		Vector2(-1, -1): Catalog.Cut.DOWN_LEFT, Vector2(1, -1): Catalog.Cut.DOWN_RIGHT,
		Vector2(-1, 1): Catalog.Cut.UP_LEFT, Vector2(1, 1): Catalog.Cut.UP_RIGHT,
	}
	for kind in [Catalog.Kind.PUNCH, Catalog.Kind.KICK, Catalog.Kind.BATON, Catalog.Kind.STAFF]:
		fixture()
		var fighter := _dummy(Vector3(0, 0, -5))
		var input: Bot = fighter.movement_input
		await frames(8)
		if kind in [Catalog.Kind.BATON, Catalog.Kind.STAFF]:
			input.emit_action(&"baton" if kind == Catalog.Kind.BATON else &"staff", true)
			fighter._weapons.finish_switch()
		var action := &"kick" if kind == Catalog.Kind.KICK else &"attack"
		var log := []
		fighter._melee.strike_started.connect(func(k, cut): log.append([k, cut]))
		# Medir la animación en el eje local del atacante, que mira hacia el jugador.
		var rig := fighter.get_node("visuals/mixamo_base/Armature/Skeleton3D") as Skeleton3D
		var lateral: Array[float] = []
		var measure := func() -> void:
			var strike: Strike = fighter._melee.strike
			if strike.phase != Strike.Phase.ACTIVE:
				return
			if strike.kind in [Catalog.Kind.BATON, Catalog.Kind.STAFF]:
				var rod: Node3D = fighter._weapons.pose.model
				lateral.append((rod.transform * (Vector3.FORWARD * float(strike.tech.reach))).x)
			else:
				var side := "Left" if strike.side < 0 else "Right"
				var tip := "Hand" if strike.kind == Catalog.Kind.PUNCH else "Foot"
				var bone := rig.find_bone("mixamorig_" + side + tip)
				var point := rig.to_global(rig.get_bone_global_pose(bone).origin)
				lateral.append(fighter.to_local(point).x)
		rig.skeleton_updated.connect(measure)
		var index := 0
		for direction in directions:
			lateral.clear()
			input.move = direction.normalized()
			# Cada dirección suelta: sin la vuelta de la cadena (ver test_spin.gd).
			fighter._melee._break_chain()
			input.emit_action(action, true)
			input.move = Vector2.ZERO
			index += 1
			check(log.size() == index and log.back() == [kind, directions[direction]],
				"Dirección %s, arma %d (%s)" % [direction, kind, log])
			await frames(66)
			input.emit_action(action, false)
			if direction.x != 0:
				check(lateral.size() >= 2 and lateral.front() * direction.x < 0.0 and lateral.back() * direction.x > 0.0,
					"La animación cruza hacia %s, arma %d (%s)" % [direction, kind, lateral])
		rig.skeleton_updated.disconnect(measure)
	check(Catalog.classify(Vector2(0.48, -0.86), true) == Catalog.Cut.DOWN_RIGHT,
		"La carrera conserva la diagonal cuando hay entrada lateral")


func _input_window() -> void:
	fixture()
	await frames(10)
	var log := _record_strikes()
	mouse(true)
	await frames(8)
	mouse(false)
	key(KEY_A, true)
	mouse(true)
	key(KEY_A, false)
	await frames(24)
	mouse(false)
	check(log.size() == 2 and log[1][1] == Catalog.Cut.LEFT, "Guarda la dirección al pulsar, aunque se suelte")
	fixture()
	await frames(10)
	log = _record_strikes()
	mouse(true)
	await frames(9)
	mouse(false)
	player.stamina = 0.0
	mouse(true)
	await frames(40)
	mouse(false)
	check(log.size() == 1, "Un enlace sin estamina no sale")
	fixture()
	player.position.y = 2.0
	await frames(5)
	log = _record_strikes()
	key(KEY_D, true)
	tap(KEY_V)
	key(KEY_D, false)
	check(log.size() == 1 and log[0][1] == Catalog.Cut.RIGHT, "La patada aérea conserva la dirección")
	await frames(17)
	tap(KEY_V)
	await frames(12)
	check(log.size() == 2 and player._melee.strike.tech.aerial and player._melee.strike.tech.spin,
		"En el aire cabe una segunda patada, con vuelta (%s)" % [log])
	tap(KEY_V)
	check(log.size() == 2, "Máximo dos patadas por salto")
	await frames(90)
	check(player.is_on_floor(), "La patada permite aterrizar")


func _defense() -> void:
	for low in [false, true]:
		fixture()
		var target := _dummy(Vector3(0, 0, -1.13))
		await frames(10)
		var results := _record_hits(player)
		target.movement_input.emit_action(&"block-aim", true)
		if low:
			target.movement_input.emit_action(&"crouch", true)
		key(KEY_C, true)
		await frames(26)
		tap(KEY_V)
		await frames(28)
		key(KEY_C, false)
		check(results == [Guard.Result.BLOCKED if low else Guard.Result.HIT], "Barrido contra guardia baja=%s (%s)" % [low, results])
	fixture()
	var other := _dummy(Vector3(0, 0, -1.10))
	await frames(10)
	var moves := _record_strikes()
	other.movement_input.emit_action(&"block-aim", true)
	await frames(20)
	mouse(true)
	await frames(7)
	mouse(false)
	mouse(true)
	await frames(8)
	check(moves.size() == 1 and player._melee.strike.blocked, "El bloqueo retrasa el siguiente golpe")
	await frames(16)
	mouse(false)
	check(moves.size() == 2, "Y después el intercambio sigue")
	fixture()
	other = _dummy(Vector3(0, 0, -1.15))
	await frames(10)
	other.posture.current = 8.0
	mouse(true)
	await frames(16)
	mouse(false)
	check(other.is_exposed and not other.is_knocked_down, "Romper la postura con un golpe lo deja expuesto, de pie")
	check(other.is_stumbling, "Y trastabilla hacia atrás")


## Un golpe limpio de la técnica dada, sin depender de la distancia.
func _strike_on(target: Node, kind: int, cut := Catalog.Cut.STRAIGHT, aerial := false) -> int:
	return target.receive_melee_hit(_hit(Catalog.technique(kind, cut, false, aerial)))


func _hit(tech: Dictionary) -> MeleeController.Hit:
	var hit := MeleeController.Hit.new()
	hit.attacker = player
	hit.source = player._melee
	hit.kind = tech.kind
	hit.cut = tech.cut
	hit.direction = Vector3.FORWARD
	hit.low = tech.low_attack
	for field in ["trauma", "posture", "topple", "trample", "knockback", "hitstun"]:
		hit.set(field, float(tech[field]))
	return hit


## Un rival que recibe el golpe sin cubrirse, bloqueando o desviando. Devuelve
## [resultado, retroceso en metros, equilibrio perdido, trauma, rival].
func _absorb(tech: Dictionary, defence: StringName) -> Array:
	fixture()
	var other := _dummy(Vector3(0, 0, -1.2))
	await frames(10)
	if defence != &"":
		other.movement_input.emit_action(&"block-aim", true)
		if defence == &"block":
			await frames(30)
	var from: float = other.position.z
	var result: int = other.receive_melee_hit(_hit(tech))
	var lost: float = other.balance.max_posture - other.balance.current
	var trauma: float = other.vitality.trauma
	await frames(75)
	return [result, from - other.position.z, lost, trauma, other]


## Lo que se lanza con todo el cuerpo empuja aunque lo paren.
func _trampled() -> void:
	var kind := Catalog.Kind
	for tech in [Catalog.technique(kind.KICK, Catalog.Cut.STRAIGHT, false, true), Catalog.technique(kind.BASH, Catalog.Cut.THRUST)]:
		var label := "Patada aérea" if tech.aerial else "Carga con escudo"
		var clean := await _absorb(tech, &"")
		var blocked := await _absorb(tech, &"block")
		check(blocked[0] == Guard.Result.BLOCKED and blocked[4]._melee.guard.active, label + ": bloqueada, la guardia sigue arriba")
		check(absf(blocked[1] / clean[1] - Catalog.TRAMPLE) < 0.12, "%s: arrastra parte de lo que haría limpia (%.2f de %.2f m)" % [label, blocked[1], clean[1]])
		check(is_equal_approx(blocked[2], clean[2] * Catalog.TRAMPLE), "%s: y quita equilibrio (%.1f)" % [label, blocked[2]])
		var parried := await _absorb(tech, &"parry")
		check(parried[0] == Guard.Result.PARRIED and parried[3] == 0.0, label + ": desviada no hiere")
		check(parried[1] > 0.1 and parried[1] < blocked[1] * 0.7 and parried[2] < blocked[2] * 0.6, "%s: desviarla deja pasar la mitad (%.2f m, %.1f)" % [label, parried[1], parried[2]])
	for tech in [Catalog.technique(kind.PUNCH, Catalog.Cut.STRAIGHT), Catalog.technique(kind.KICK, Catalog.Cut.STRAIGHT), Catalog.technique(kind.STAFF, Catalog.Cut.LEFT)]:
		var blocked := await _absorb(tech, &"block")
		check(absf(blocked[1]) < 0.05 and blocked[2] == 0.0, "Un golpe normal bloqueado no mueve (%d: %.2f m)" % [tech.kind, blocked[1]])
	# De verdad, en el aire y contra una guardia alta.
	fixture()
	var other := _dummy(Vector3(0, 0, -1.25))
	await frames(10)
	other.movement_input.emit_action(&"block-aim", true)
	await frames(30)
	var results := _record_hits(player)
	player.position.y = 0.9
	await frames(3)
	tap(KEY_V)
	await frames(60)
	check(results == [Guard.Result.BLOCKED] and other.position.z < -1.45, "Una patada en salto hace retroceder a quien la bloquea (%s, z=%.2f)" % [results, other.position.z])
	await _giant()


## Los números de una criatura grande: nada de su golpe se detiene.
func _giant() -> void:
	var blow := Catalog.technique(Catalog.Kind.PUNCH, Catalog.Cut.STRAIGHT)
	blow.merge({"trauma": 40.0, "posture": 60.0, "topple": 110.0, "knockback": 12.0, "trample": 1.0}, true)
	fixture()
	var other := _dummy(Vector3(0, 0, -1.2))
	await frames(10)
	other.movement_input.emit_action(&"block-aim", true)
	await frames(30)
	check(other.receive_melee_hit(_hit(blow)) == Guard.Result.BLOCKED and other.is_knocked_down, "Bloquear a un gigante no evita salir lanzado")
	check(is_equal_approx(other.vitality.trauma, 8.0), "Aunque sí casi todo el daño (%.1f)" % other.vitality.trauma)
	var top := 0.0
	for i in 420:
		await physics_frame
		if other._ragdoll.is_active:
			top = maxf(top, other._ragdoll.average_speed())
		if not (other.is_knocked_down or other.is_getting_up):
			break
	check(other.position.z < -4.0 and top < 20.0, "Vuela varios metros y el ragdoll no explota (z=%.1f, %.1f m/s)" % [other.position.z, top])
	check(not other.is_knocked_down and other.vitality.is_conscious(), "Y se levanta")
	var parried := await _absorb(blow, &"parry")
	check(parried[0] == Guard.Result.PARRIED and parried[3] == 0.0 and not parried[4].is_knocked_down, "Desviarlo salva del daño y de la caída")
	check(parried[1] > 2.0, "Pero arrastra varios metros (%.2f)" % parried[1])
	check(parried[4]._melee.shove == Vector3.ZERO and absf(parried[4].velocity.z) < 0.05, "Y se acaba deteniendo")


func _exposed() -> void:
	# Con la postura entera, una patada cuesta equilibrio pero no tira.
	fixture()
	var other := _dummy(Vector3(0, 0, -1.2))
	await frames(10)
	_strike_on(other, Catalog.Kind.KICK)
	check(not other.is_knocked_down and other.balance.ratio() < 1.0 and other.balance.ratio() > 0.8, "Una patada suelta apenas desequilibra (%.2f)" % other.balance.ratio())
	# Expuesto: sin acciones, unos 2 s, y los golpes no alargan ese tiempo.
	fixture()
	other = _dummy(Vector3(0, 0, -1.2))
	await frames(10)
	other.posture.current = 1.0
	_strike_on(other, Catalog.Kind.PUNCH)
	var trauma: float = other.vitality.trauma
	check(other.is_exposed and is_equal_approx(trauma, 7.0), "El golpe que rompe la postura hace el daño normal (%.1f)" % trauma)
	other.movement_input.emit_action(&"block-aim", true)
	var time := 0
	var guarded := false
	while other.is_exposed and time < 300:
		await physics_frame
		time += 1
		guarded = guarded or other._melee.guard.active
		if time == 30:
			trauma = other.vitality.trauma
			check(_strike_on(other, Catalog.Kind.PUNCH) == Guard.Result.HIT, "Expuesto no se cubre")
			check(is_equal_approx(other.vitality.trauma - trauma, 10.5), "Y el golpe hiere la mitad más (%.1f)" % (other.vitality.trauma - trauma))
	await frames(3)
	check(not other.is_stumbling and other.position.z > -3.2, "El tambaleo acaba con la exposición y no lo aleja (z=%.2f)" % other.position.z)
	check(not guarded and not other.is_knocked_down, "Aguanta de pie los puños, sin guardia")
	check(time > 90 and time < 150, "Queda expuesto unos 2 s (%.2f)" % (time / 60.0))
	# Los golpes pesados rematan.
	for start in [100.0, 55.0]:
		fixture()
		other = _dummy(Vector3(0, 0, -1.2))
		await frames(10)
		other.balance.current = start
		other.posture.lose(1000.0, 1.0)
		await frames(2)
		check(other.is_exposed and not other.is_knocked_down, "Sin postura sigue en pie")
		_strike_on(other, Catalog.Kind.KICK)
		check(other.is_knocked_down == (start < 60.0), "Una patada tira a quien ya se tambalea (equilibrio %.0f)" % start)
		if not other.is_knocked_down:
			await frames(10)
			_strike_on(other, Catalog.Kind.KICK)
			check(other.is_knocked_down and other._ragdoll.is_active, "La segunda patada lo tira")
	for i in 420:
		await physics_frame
		if not (other.is_knocked_down or other.is_getting_up):
			break
	check(not other.is_knocked_down and other.vitality.is_conscious(), "Recuperación tras el derribo")
	check(other.balance.ratio() == 1.0 and other.posture.ratio() == 1.0, "Se levanta con postura y equilibrio llenos")
	# Un desvío también puede romper la postura del atacante.
	fixture()
	await frames(10)
	player.posture.current = 5.0
	player._melee.on_parried()
	check(player.is_exposed and player.is_stumbling and not player.is_knocked_down, "Desviado sin postura, el atacante queda expuesto")


func _contact() -> void:
	fixture()
	var other := _dummy(Vector3(0, 0, -1.24))
	box(Vector3(0, 1.1, -0.65), Vector3(1.0, 2.2, 0.08))
	await frames(10)
	mouse(true)
	await frames(28)
	mouse(false)
	check(is_zero_approx(other.vitality.trauma), "No atraviesa paredes")
	fixture()
	other = _dummy(Vector3(0.83, 0, -0.65))
	await frames(10)
	mouse(true)
	await frames(36)
	mouse(false)
	check(is_zero_approx(other.vitality.trauma), "El puño recto falla contra un objetivo lateral")
	key(KEY_D, true)
	mouse(true)
	key(KEY_D, false)
	await frames(26)
	mouse(false)
	check(other.vitality.trauma > 0.0, "El gancho sí barre el objetivo lateral")
	for button in [KEY_A, KEY_D]:
		fixture()
		other = _dummy(Vector3(0, 0, -1.10))
		await frames(10)
		key(button, true)
		mouse(true)
		key(button, false)
		await frames(26)
		mouse(false)
		var sign_x := -1 if button == KEY_A else 1
		check(other.position.x * sign_x > 0.001, "El empuje acompaña el sentido del gancho")


func _rods_and_shots() -> void:
	for weapon in [KEY_3, KEY_4]:
		fixture()
		await frames(10)
		tap(weapon)
		var log := _record_strikes()
		mouse(true)
		await frames(24 if weapon == KEY_3 else 37)
		mouse(false)
		mouse(true)
		for frame in 80:
			if not player._melee.is_busy:
				break
			await physics_frame
		mouse(false)
		check(log.size() == 2 and log[0][1] == Catalog.Cut.LEFT and log[1][1] == Catalog.Cut.LEFT, "La vara neutra conserva el sentido del hombro")
		tap(KEY_Q)
		_click()
		check(log.back()[1] == Catalog.Cut.LEFT, "Cambiar de hombro no invierte la vara neutra: sigue en su mano")
		await frames(60)
		key(KEY_W, true)
		key(KEY_D, true)
		_click()
		key(KEY_W, false)
		key(KEY_D, false)
		check(log.back()[1] == Catalog.Cut.DOWN_RIGHT, "Corte diagonal de vara")
	fixture()
	var other := _dummy(Vector3(0.55, 0, -4))
	await frames(10)
	tap(KEY_1)
	await frames(8)
	_click()
	await frames(4)
	check(other._melee.reaction.length() > 0.1 and other.posture.ratio() < 1.0, "Disparo provoca reacción y pierde postura")
	await frames(7)
	_click()
	await frames(10)
	check(player._weapons.ammo.pistol == 8 and other.vitality.wounds == 36.0, "Clic anticipado dispara solo al terminar la cadencia")


func _practice() -> void:
	stage.free()
	stage = preload("res://scenes/movement_test.tscn").instantiate()
	root.add_child(stage)
	player = stage.get_node("Player")
	var practice = stage.get_node("CombatPractice")
	await frames(10)
	tap(KEY_T)
	await frames(12)
	check(practice.partner != null and practice.mode == 1, "T crea al rival desde la salida")
	if practice.partner == null:
		return
	check(root.get_camera_3d() == player.player_camera, "El rival no se queda con la cámara")
	_click()
	_button(MOUSE_BUTTON_RIGHT, true)
	_button(MOUSE_BUTTON_RIGHT, false)
	await frames(14)
	check("Amague" in practice._feedback.text and practice.partner.vitality.trauma == 0.0, "La práctica distingue el amague del impacto")
	mouse(true)
	await frames(34)
	mouse(false)
	check("Recto" in practice._feedback.text and "Impacto" in practice._feedback.text, "La práctica informa la trayectoria y el resultado")
	check(practice.partner.vitality.trauma > 0, "Se puede golpear sin moverse")
	tap(KEY_U)
	check(not player.fluid_combat and not practice.partner.fluid_combat and not player._melee.fluid, "U vuelve a las reglas anteriores para los dos")
	tap(KEY_U)
	check(player.fluid_combat and practice.partner._melee.guard.fluid, "Y otra U al combate enlazado")
	tap(KEY_T)
	await frames(26)
	check(practice.partner._melee.guard.active, "La segunda T activa su guardia")
	tap(KEY_T)
	await frames(110)
	check(player.vitality.trauma > 0.0, "El rival contraataca en duelo")
	# Contra una guardia alta mezcla golpes a la altura del clic, y el desvío se anuncia.
	_button(MOUSE_BUTTON_RIGHT, true)
	var lows := []
	practice.partner._melee.strike_started.connect(func(_kind: int, _cut: int) -> void:
		lows.append(bool(practice.partner._melee.strike.tech.low_attack)))
	for i in 420:
		player.vitality.trauma = 0.0
		player.stamina = 100.0
		player.posture.current = 100.0
		player.balance.current = 100.0
		await frames(1)
	check(true in lows and lows.count(false) >= lows.count(true), "El rival no ataca siempre por abajo (%s)" % [lows])
	_button(MOUSE_BUTTON_RIGHT, false)
	practice._show_deflect(true)
	check("Desvío" in practice._feedback.text, "La práctica dice con qué se desvió")
	tap(KEY_T)
	await frames(3)
	check(practice.partner == null and get_nodes_in_group(&"characters").size() == 1, "La cuarta T retira al rival")
