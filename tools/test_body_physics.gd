extends "res://tools/test_melee.gd"
## godot --headless --fixed-fps 60 --script tools/test_body_physics.gd
## Cuerpos que pesan: objetos que aplastan y tackles pieza contra pieza. Con el nombre
## de una sección (aplasta, mapa, telequinesis, peso, caido, lanzado, golpe, tackle,
## guardia, turnos) solo se ejecuta esa; así se pueden lanzar en paralelo:
## godot ... --script tools/test_body_physics.gd -- tackle

const PushContainer = preload("res://scenes/push_container.tscn")
const Crate = preload("res://scenes/orange_physics_box.tscn")
const HIPS := "mixamorig_Hips"
const HEAD := "mixamorig_Head"

var other


func _run() -> void:
	var sections := {"aplasta": _crushes, "telequinesis": _lowered, "peso": _weight, "caido": _on_the_ground, "lanzado": _thrown, "golpe": _strikes, "tackle": _tackle, "guardia": _guarded, "turnos": _turns, "mapa": _real_map}
	var chosen := OS.get_cmdline_user_args()
	for section in sections:
		if chosen.is_empty() or section in chosen:
			await sections[section].call()
	stage.free()
	await process_frame
	print("Física de cuerpos. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


## El personaje de prueba en el origen y el jugador lejos, para que no estorbe.
func _victim() -> void:
	fixture(Vector3(30, 0, 0))
	other = _dummy(Vector3.ZERO)
	await frames(8)


func _drop(scene: PackedScene, at: Vector3) -> RigidBody3D:
	var body: RigidBody3D = scene.instantiate()
	body.position = at
	stage.add_child(body)
	return body


func _until(condition: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func _standing(who) -> bool:
	return not who.is_knocked_down and not who.is_getting_up


# =============================================================================

## Un contenedor que cae sobre alguien lo tira, le hace daño y llega al suelo.
func _crushes() -> void:
	await _victim()
	var crate := _drop(PushContainer, Vector3(0, 3.2, 0))
	check(await _until(func() -> bool: return other.is_knocked_down, 2.0), "El contenedor lo tira")
	check(crate.linear_velocity.y < -3.0, "Y sigue cayendo: la cápsula no lo sostiene (%.1f m/s)" % crate.linear_velocity.y)
	var top := 0.0
	var pinned := false
	for i in 60:
		await physics_frame
		pinned = pinned or other.is_pinned
		if other._ragdoll.is_active:
			top = maxf(top, other._ragdoll.average_speed())
	check(top < 10.0, "El ragdoll no explota (%.1f m/s)" % top)
	check(pinned, "Queda atrapado debajo")
	check(other.vitality.trauma > 15.0 and other.vitality.trauma < 60.0, "Le hace daño (%.0f)" % other.vitality.trauma)
	check(await _until(_standing.bind(other), 12.0), "Sale y se levanta")
	await frames(60)
	check(crate.global_position.y < 0.05 and crate.global_basis.y.y > 0.99 and crate.rolling, "El contenedor acaba sobre sus ruedas (y=%.2f)" % crate.global_position.y)
	check(absf(other.global_position.y) < 0.05, "Y él, de pie en el suelo")


## En el mapa de movimiento el suelo es CSG, no un StaticBody3D.
func _real_map() -> void:
	if stage:
		stage.free()
	stage = preload("res://scenes/movement_test.tscn").instantiate()
	root.add_child(stage)
	player = stage.get_node("Player")
	var crate: RigidBody3D = stage.get_node("PushContainer1")
	await frames(40)
	check(crate.rolling, "En el mapa, el contenedor está sobre sus ruedas")
	crate.global_position = player.global_position + Vector3(0, 3, 0)
	crate.sleeping = false
	check(await _until(func() -> bool: return player.is_knocked_down, 2.0), "También aplasta al jugador")
	check(await _until(_standing.bind(player), 14.0), "Que después se levanta")
	await frames(60)
	check(crate.rolling and absf(crate.global_position.y - player.global_position.y) < 0.1, "Y el contenedor vuelve a rodar en el suelo")


## Con telequinesis: bajarlo sobre alguien o soltarlo encima.
func _lowered() -> void:
	for lets_go in [false, true]:
		fixture()
		await frames(8)
		player.max_concentration = 1000.0
		player.concentration = 1000.0
		player.abilities.set_rank(player._off_hand.TELEKINESIS, 1)
		player._off_hand.choose(player._off_hand.TELEKINESIS)
		var crate := _drop(PushContainer, Vector3(player.player_camera.global_position.x, 0, -4))
		await frames(8)
		tap(KEY_F)
		await frames(10)
		check(player._tk.held == crate, "Levanta el contenedor")
		player.camera_mount.rotation.x = 0.5
		await frames(90)
		check(crate.global_basis.y.y > 0.99, "Flota derecho")
		other = _dummy(Vector3(crate.global_position.x, 0, crate.global_position.z))
		await frames(20)
		check(crate.global_position.y > 2.2 and not other.is_knocked_down, "Suspendido sobre la cabeza no hace nada (y=%.2f)" % crate.global_position.y)
		if lets_go:
			tap(KEY_F)
		else:
			player.camera_mount.rotation.x = -0.2
		var label := "Soltarlo encima" if lets_go else "Bajarlo encima"
		check(await _until(func() -> bool: return other.is_knocked_down, 2.0), label + " lo aplasta")
		await frames(40)
		check(crate.global_position.y < 0.9, label + ": llega abajo (y=%.2f)" % crate.global_position.y)
		player._tk.release()
		check(await _until(_standing.bind(other), 14.0), label + ": después se levanta")


## Apoyar algo sobre la cabeza, sin golpe.
func _weight() -> void:
	await _victim()
	var crate := _drop(PushContainer, Vector3(0, 2.02, 0))
	check(await _until(func() -> bool: return other.is_knocked_down, 1.5), "Bajo 90 kg ceden las piernas")
	check(await _until(func() -> bool: return crate.global_position.y < 0.4, 2.0), "El contenedor baja con él")
	check(other.vitality.trauma < 15.0, "Sin caída casi no hace daño (%.0f)" % other.vitality.trauma)
	await _victim()
	crate = _drop(Crate, Vector3(0, 2.52, 0))
	await frames(150)
	check(not other.is_knocked_down and crate.global_position.y > 2.3, "Una caja de 10 kg se sostiene")
	other.movement_input.move = Vector2(0, -1)
	await frames(120)
	other.movement_input.move = Vector2.ZERO
	var aside: float = (crate.global_position - other.global_position).slide(Vector3.UP).length()
	check(crate.global_position.y < 1.0 or aside < 1.1, "Al caminar va sobre la cabeza o cae, nunca se queda flotando (y=%.2f, a %.2f m)" % [crate.global_position.y, aside])


## Ya en el suelo: atrapado hasta que lo aparta, también si está inconsciente.
func _on_the_ground() -> void:
	await _victim()
	other.knock_down(Vector3(0, 1, 0))
	await frames(50)
	var hips: RigidBody3D = other._ragdoll.body_for(HIPS)
	var crate := _drop(PushContainer, Vector3(hips.global_position.x, 2.5, hips.global_position.z))
	check(await _until(func() -> bool: return other.is_pinned, 2.0), "Lo que cae sobre un caído lo atrapa")
	check(await _until(func() -> bool: return other.vitality.trauma > 10.0, 1.0), "Y le hace daño (%.0f)" % other.vitality.trauma)
	check(await _until(_standing.bind(other), 14.0), "Lo aparta y se levanta")
	# Sujeto encima, ni el tiempo máximo en el suelo lo levanta.
	await _victim()
	other.knock_down(Vector3(0, 1, 0))
	await frames(50)
	hips = other._ragdoll.body_for(HIPS)
	crate = _drop(PushContainer, Vector3(hips.global_position.x, 0.4, hips.global_position.z))
	other.vitality.take_damage(other.max_vitality * 1.01)
	check(not other.vitality.is_conscious(), "Inconsciente")
	await frames(420)
	check(other.is_knocked_down, "Inconsciente no aparta nada ni se levanta")
	check(crate.global_position.distance_to(other.global_position) < 2.5, "El contenedor sigue ahí")


## De lado: empuja en su dirección. Empujar uno no hace daño a quien empuja.
func _thrown() -> void:
	await _victim()
	var crate := _drop(PushContainer, Vector3(0, 0.6, 2.6))
	await physics_frame
	crate._set_rolling(false)
	crate.linear_velocity = Vector3(0, 1, -6)
	check(await _until(func() -> bool: return other.is_knocked_down, 1.0), "Lanzado de lado, lo derriba")
	await frames(40)
	check(other.global_position.z < -0.6, "Y se lo lleva por delante (%.2f m)" % other.global_position.z)
	# Diez kilos a la misma velocidad solo empujan.
	await _victim()
	var small := _drop(Crate, Vector3(0, 1.2, 2.4))
	await physics_frame
	small.linear_velocity = Vector3(0, 1, -7)
	check(await _until(func() -> bool: return other.is_stumbling, 1.0), "Una caja ligera hace trastabillar")
	await frames(30)
	check(not other.is_knocked_down and other.vitality.trauma == 0.0, "Sin tirarlo ni hacerle daño")
	await _body_against_body()
	fixture()
	crate = _drop(PushContainer, Vector3(0, 0, -1.4))
	await frames(10)
	var balance: float = player.balance.current
	key(KEY_W, true)
	await frames(120)
	key(KEY_W, false)
	await frames(30)
	check(crate.global_position.z < -2.0 and player.balance.current == balance and _standing(player), "Empujar un contenedor no cuenta como golpe")


## Una persona lanzada contra otra la tira.
func _body_against_body() -> void:
	await _victim()
	var thrown := _dummy(Vector3(0, 0, 4))
	await frames(8)
	thrown.knock_down(Vector3(0, 2, -9))
	check(await _until(func() -> bool: return other.is_knocked_down, 1.5), "Un cuerpo lanzado derriba a quien encuentra")
	check(await _until(func() -> bool: return _standing(other) and _standing(thrown), 14.0), "Y los dos se levantan")


## Un golpe localizado mueve el centro de masas lo mismo, pero gira según dónde entra.
func _strikes() -> void:
	var tilt := {}
	for place in ["pecho", "piernas"]:
		await _victim()
		var height := 1.45 if place == "pecho" else 0.35
		other.knock_down(Vector3(0, 0, 3.0), Vector3(0, height, 0))
		var speed: Vector3 = other._ragdoll.center_velocity()
		check(absf(speed.z - 3.0) < 0.4, "En %s: el conjunto sale a la velocidad pedida (%.1f m/s)" % [place, speed.z])
		await frames(10)
		var head: Vector3 = other._ragdoll.body_for(HEAD).global_position
		var foot: Vector3 = other._ragdoll.body_for("mixamorig_LeftFoot").global_position
		tilt[place] = head.z - foot.z
	check(tilt["pecho"] > 0.15 and tilt["piernas"] < -0.15, "En el pecho lo vuelca hacia atrás; en las piernas se las barre (%.2f, %.2f m)" % [tilt["pecho"], tilt["piernas"]])


func _launch_tackle() -> void:
	key(KEY_W, true)
	key(KEY_SPACE, true)
	tap(KEY_Z)
	key(KEY_SPACE, false)
	key(KEY_W, false)
	await frames(8)
	mouse(true)
	mouse(false)


## Los dos cuerpos chocan: entra por la cintura, conserva el impulso y caen agarrados.
func _tackle() -> void:
	fixture()
	other = _dummy(Vector3(0, 0, -3.27))
	await frames(10)
	var downs := []
	player.knocked_down.connect(func() -> void: downs.append("atacante"))
	other.knocked_down.connect(func() -> void: downs.append("rival"))
	await _launch_tackle()
	var speed := 0.0
	for i in 40:
		if other.is_knocked_down:
			break
		speed = -player.velocity.z
		await physics_frame
	check(other.is_knocked_down and player.is_knocked_down, "Caen los dos")
	check(downs == ["rival"], "Solo cuenta como derribo el de quien lo recibe (%s)" % [downs])
	var mine = player._ragdoll
	var theirs = other._ragdoll
	await frames(3)
	var hips: float = -theirs.body_for(HIPS).linear_velocity.z
	var head: float = -theirs.body_for(HEAD).linear_velocity.z
	check(hips > 1.5 and hips > head + 1.0, "La cadera sale antes que la cabeza (%.1f y %.1f m/s)" % [hips, head])
	await frames(5)
	var before: float = speed * mine.total_mass()
	var after: float = -(mine.center_velocity().z * mine.total_mass() + theirs.center_velocity().z * theirs.total_mass())
	check(after > before * 0.6 and after < before * 1.1, "El impulso se reparte, no se inventa (%.0f de %.0f kg·m/s)" % [after, before])
	check(-theirs.center_velocity().z < speed * 0.75, "Nadie sale disparado (%.1f m/s)" % -theirs.center_velocity().z)
	check(player._grapple.active, "Los brazos lo agarran")
	var waist: Vector3 = theirs.body_for(HIPS).global_position
	var hold := 0.0
	for side in ["Left", "Right"]:
		hold = maxf(hold, mine.body_for("mixamorig_%sHand" % side).global_position.distance_to(waist))
	check(hold < 0.6, "Las manos rodean la cintura (%.2f m)" % hold)
	await frames(50)
	check(not player._grapple.active, "En el suelo lo suelta")
	check(mine.center_of_mass().y < 0.5 and theirs.center_of_mass().y < 0.6, "Los dos terminan en el suelo")
	var gap: float = mine.center_of_mass().distance_to(theirs.center_of_mass())
	check(gap < 1.4, "Uno junto al otro (%.2f m)" % gap)
	check(other.global_position.z < -4.0, "El tackle lo desplaza (%.2f m)" % (-3.27 - other.global_position.z))


## Contra una guardia: llega a tocarla, no se queda en el aire, y cae a sus pies.
func _guarded() -> void:
	fixture()
	other = _dummy(Vector3(0, 0, -3.27))
	other.movement_input.held = [&"block-aim"] as Array[StringName]
	other.movement_input.action_pressed.emit(&"block-aim")
	await frames(10)
	var downs := [0]
	player.knocked_down.connect(func() -> void: downs[0] += 1)
	await _launch_tackle()
	check(await _until(func() -> bool: return player.is_knocked_down, 1.0), "Se estrella contra la guardia")
	check(_standing(other), "Que aguanta de pie")
	var nearest := INF
	for i in 45:
		for piece in player._ragdoll.bodies():
			nearest = minf(nearest, (piece.global_position - other.global_position).slide(Vector3.UP).length())
		await physics_frame
	check(nearest < 0.45, "El cuerpo llega a tocar al otro (%.2f m)" % nearest)
	check(player._ragdoll.center_of_mass().y < 0.5 and downs[0] == 0, "Y cae al suelo, sin contar como derribo")
	check(not other.is_stumbling and other.balance.ratio() > 0.6, "El cuerpo no se cobra como un segundo golpe (%.0f)" % other.balance.current)
	check(other.global_position.z < -3.8 and _standing(other), "El otro retrocede sin caer (%.2f m)" % (-3.27 - other.global_position.z))
	check(await _until(_standing.bind(player), 8.0), "Después se levanta")


## Quien se lanza se levanta antes, y ninguno acaba encima del otro.
func _turns() -> void:
	fixture()
	other = _dummy(Vector3(0, 0, -3.27))
	await frames(10)
	player.balance.lose(30.0, 60.0)
	var left: float = player.balance.current
	await _launch_tackle()
	check(await _until(func() -> bool: return player.is_knocked_down, 1.0), "Conecta")
	var first := [""]
	player.got_up.connect(func() -> void: first[0] = first[0] if first[0] else "atacante")
	other.got_up.connect(func() -> void: first[0] = first[0] if first[0] else "rival")
	check(await _until(func() -> bool: return _standing(player) and _standing(other), 12.0), "Se levantan los dos")
	check(first[0] == "atacante", "Primero quien se lanzó")
	check(player.balance.current <= left + 1.0, "Lanzarse no devuelve el equilibrio gastado")
	await frames(30)
	check(absf(player.global_position.y) < 0.05 and absf(other.global_position.y) < 0.05, "Los dos con los pies en el suelo")
	check(player.global_position.distance_to(other.global_position) > 0.95, "Sin quedar uno dentro del otro (%.2f m)" % player.global_position.distance_to(other.global_position))
