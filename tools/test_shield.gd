extends "res://tools/test_melee.gd"
## godot --headless --fixed-fps 60 --script tools/test_shield.gd
## Escudo en la mano secundaria: bloqueo, desvío, golpe, carga y balas.


func _run() -> void:
	_rules()
	await _equip()
	await _block()
	await _arm_block_comparison()
	await _parry()
	await _bash()
	await _charge()
	await _from_behind()
	await _camera()
	await _shots()
	await _pistol_and_shield()
	await _practice_rival()
	stage.free()
	await process_frame
	print("Escudo. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _setup() -> void:
	fixture()
	await frames(8)
	player.toggle_shield()
	await frames(20)


func _guard_button(down: bool) -> void:
	player.movement_input.emit_action(&"block-aim", down)


## Un personaje con escudo levantado frente al jugador.
func _defender(distance := 1.2) -> Node:
	var other := _dummy(player.position + Vector3(0, 0, -distance))
	await frames(8)
	other.toggle_shield()
	await frames(20)
	return other


func _rules() -> void:
	var guard := Guard.new()
	var front := Vector3.FORWARD
	var wide := front.rotated(Vector3.UP, deg_to_rad(110.0))
	guard.held = true
	guard.tick(0.0, true)
	check(guard.resolve(front, wide) == Guard.Result.HIT, "Los brazos no cubren a 110°")
	guard.shield = true
	check(guard.resolve(front, wide) == Guard.Result.BLOCKED, "El escudo cubre a 110°")
	check(guard.resolve(front, -front) == Guard.Result.HIT, "El escudo no cubre la espalda")
	check(guard.resolve(front, front, true) == Guard.Result.HIT, "De pie, un golpe bajo pasa por debajo")
	guard.low = true
	check(guard.resolve(front, front, true) == Guard.Result.BLOCKED, "Agachado, el escudo cubre abajo")
	check(guard.resolve(front, front, false, true) == Guard.Result.BLOCKED, "Agachado, el escudo cubre desde arriba")
	var shield_tech := Catalog.technique(Catalog.Kind.BASH, Catalog.Cut.STRAIGHT)
	check(float(shield_tech.posture) > float(shield_tech.trauma) * 5.0, "El golpe de escudo desarma más que hiere")
	check(Catalog.directed_cut(Catalog.Kind.BASH, Vector2(1, 0), false, 1, false) == Catalog.Cut.STRAIGHT, "El escudo solo golpea de frente")
	check(Catalog.directed_cut(Catalog.Kind.BASH, Vector2(0, -1), true, 1, false) == Catalog.Cut.THRUST, "Corriendo es una carga")


func _equip() -> void:
	await _setup()
	check(player.has_shield() and player._melee.shield, "El escudo pasa a la mano secundaria")
	check(player._off_hand_pose.model.visible and player._off_hand_pose.model.get_child_count() > 0, "Se ve en la mano")
	check(not player._gear.pieces[&"shield"].visible, "No se ve a la vez en la espalda")
	player.equip(&"staff")
	await frames(10)
	check(not player.has_shield() and player._gear.pieces[&"shield"].visible, "La vara larga lo devuelve a la espalda")
	player.toggle_shield()
	await frames(60)
	check(player.has_shield() and player._weapons.equipped == &"unarmed", "Tomar el escudo guarda la vara larga")
	player.drop_item(&"shield")
	await frames(4)
	check(not player.has_shield() and not player._melee.shield, "Soltado, deja de proteger")


func _block() -> void:
	await _setup()
	var other := await _defender()
	other._melee.press(&"block-aim", Vector2.ZERO, false)
	await frames(30)
	check(other._melee.guard.active and other._off_hand_pose.shield_raise > 0.99, "El escudo está levantado")
	var shield_point: Vector3 = other.to_local(other._off_hand_pose.model.global_transform * Vector3(0, 0.08, -0.07))
	check(shield_point.z < -0.25 and shield_point.y > 1.0 and absf(shield_point.x) < 0.25, "Queda delante del pecho (%s)" % shield_point)
	var facing: Vector3 = -other._off_hand_pose.model.global_basis.z.normalized()
	check(facing.dot(-other.global_basis.z.normalized()) > 0.9, "La cara mira al frente")
	var health: float = other.vitality.available()
	var results := _record_hits(player)
	player._melee.press(&"attack", Vector2.ZERO, false)
	await frames(30)
	check(results == [Guard.Result.BLOCKED], "El puñetazo se bloquea (%s)" % [results])
	check(is_equal_approx(other.vitality.available(), health), "El escudo no deja pasar daño")


func _arm_block_comparison() -> void:
	var lost: Array[float] = []
	for shield in [false, true]:
		fixture()
		await frames(8)
		var other := _dummy(player.position + Vector3(0, 0, -1.2))
		await frames(8)
		if shield:
			other.toggle_shield()
		await frames(10)
		other._melee.press(&"block-aim", Vector2.ZERO, false)
		await frames(30)
		var before: float = other.posture.current
		player._melee.press(&"attack", Vector2.ZERO, false)
		await frames(20)
		lost.append(before - other.posture.current)
	check(lost[1] < lost[0] * 0.75, "El escudo conserva más postura que los brazos (%s)" % [lost])


func _parry() -> void:
	await _setup()
	var other := await _defender()
	var results := _record_hits(player)
	player._melee.press(&"attack", Vector2.ZERO, false)
	await frames(4)
	other._melee.press(&"block-aim", Vector2.ZERO, false)
	await frames(20)
	check(results == [Guard.Result.PARRIED], "Levantarlo en el último momento desvía (%s)" % [results])


func _bash() -> void:
	await _setup()
	var other := _dummy(player.position + Vector3(0, 0, -1.1))
	await frames(10)
	var log := _record_strikes()
	var results := _record_hits(player)
	var posture: float = other.posture.current
	var from: Vector3 = other.position
	player.movement_input.emit_action(&"function", true)
	player.movement_input.emit_action(&"function", false)
	await frames(12)
	check(log == [[Catalog.Kind.BASH, Catalog.Cut.STRAIGHT]], "F golpea con el escudo (%s)" % [log])
	check(player._melee.strike.side == -player._melee.lead_side, "Golpea el brazo del escudo")
	await frames(30)
	check(results == [Guard.Result.HIT] and other.posture.current < posture, "Conecta y quita postura")
	check(other.position.z < from.z - 0.1, "Empuja al rival")
	await frames(30)
	log.clear()
	player._melee.press(&"attack", Vector2.ZERO, false)
	await frames(4)
	check(log.size() == 1 and player._melee.strike.side == player._melee.lead_side, "El puñetazo sale de la mano libre")


func _charge() -> void:
	await _setup()
	var log := _record_strikes()
	var start: Vector3 = player.position
	player._melee.press(&"shield_bash", Vector2(0, -1), true)
	await frames(45)
	check(log == [[Catalog.Kind.BASH, Catalog.Cut.THRUST]], "En carrera es una carga (%s)" % [log])
	check(start.z - player.position.z > 0.5, "La carga avanza (%.2f m)" % (start.z - player.position.z))


## El mismo puñetazo de frente, por la espalda y por la espalda con el escudo levantado.
func _from_behind() -> void:
	var trauma: Array[float] = []
	var posture: Array[float] = []
	var balance: Array[float] = []
	var stun: Array[float] = []
	for trial in [[true, false], [false, false], [false, true]]:
		fixture()
		await frames(8)
		var other := _dummy(player.position + Vector3(0, 0, -1.05), trial[0])
		await frames(8)
		if trial[1]:
			other.toggle_shield()
			await frames(20)
			other._melee.press(&"block-aim", Vector2.ZERO, false)
			await frames(20)
		var results := _record_hits(player)
		var before := [other.posture.current, other.balance.current]
		var seen := [0.0]
		player._melee.hit_landed.connect(func(_who: Node3D, _result: int) -> void:
			trauma.append(other.vitality.trauma)
			posture.append(before[0] - other.posture.current)
			balance.append(before[1] - other.balance.current)
			seen[0] = other._melee.stagger_left)
		player._melee.press(&"attack", Vector2.ZERO, false)
		await frames(20)
		check(results == [Guard.Result.HIT], "El golpe entra (%s)" % [results])
		stun.append(seen[0])
	for lost in [trauma, posture, balance]:
		check(lost.size() == 3 and is_equal_approx(lost[1], lost[0] * 1.5) and is_equal_approx(lost[2], lost[0] * 2.0),
			"Por la espalda ×1,5 y con escudo ×2 (%s)" % [lost])
	check(stun[0] < stun[1] and stun[1] < stun[2], "Y aturde más tiempo (%s)" % [stun])
	# De lado no es por la espalda; el escudo colgado no agrava nada.
	await _setup()
	var facing: Vector3 = -player.global_basis.z.normalized()
	check(player._melee.back_damage(facing.rotated(Vector3.UP, deg_to_rad(110.0))) == 1.0, "A 110° no cuenta")
	check(player._melee.back_damage(facing.rotated(Vector3.UP, deg_to_rad(130.0))) == 2.0, "A 130°, sí")
	player.toggle_shield()
	await frames(20)
	check(player._melee.back_damage(-facing) == 1.5, "Con el escudo colgado vale lo normal")


## Cubrirse acerca la cámara lo mismo, y al mismo ritmo, que apuntar con la pistola.
func _camera() -> void:
	var tracks := []
	for slot in [&"pistol", &"unarmed", &"baton", &"staff", &"shield"]:
		fixture()
		await frames(8)
		if slot == &"shield":
			player.toggle_shield()
		elif slot != &"unarmed":
			player.equip(slot)
		await frames(40)
		var far: float = player.camera_arm.spring_length
		_guard_button(true)
		var track := []
		for i in 16:
			await physics_frame
			track.append(snappedf(player.camera_arm.spring_length, 0.001))
		tracks.append(track)
		check(track.back() < far * 0.7, "%s: la cámara se acerca (%.2f → %.2f)" % [slot, far, track.back()])
		if slot in [&"unarmed", &"shield"]:
			player._melee.press(&"attack", Vector2.ZERO, false)
			for i in 40:
				await physics_frame
				track.append(snappedf(player.camera_arm.spring_length, 0.001))
			check(track.max() == track[0] and track.slice(16).max() == track[15], "%s: golpear sin soltar no la mueve" % slot)
			tracks[-1] = track.slice(0, 16)
		_guard_button(false)
		await frames(20)
		check(is_equal_approx(player.camera_arm.spring_length, far), "%s: al soltar vuelve" % slot)
	check(tracks.count(tracks[0]) == tracks.size(), "Todas siguen el recorrido de la pistola (%s)" % [tracks])
	_guard_button(true)
	await frames(20)
	player.knock_down(Vector3.UP)
	check(is_equal_approx(player.camera_arm.spring_length, 1.8), "Caer cubierto devuelve la cámara")
	_guard_button(false)


func _shots() -> void:
	await _setup()
	var toward := Vector3.BACK
	var chest: Vector3 = player.global_position + Vector3(0, 1.2, -0.3)
	var health: float = player.vitality.available()
	check(player.receive_shot(toward, chest, 18.0, 3.0) == null and player.vitality.available() < health, "Con el escudo bajo, la bala hiere")
	await frames(60)
	_guard_button(true)
	await frames(20)
	health = player.vitality.available()
	var stamina: float = player.stamina
	var stopped: Variant = player.receive_shot(toward, chest, 18.0, 3.0)
	check(stopped != null and is_equal_approx(player.vitality.available(), health), "Levantado, detiene la bala")
	check(player.stamina < stamina, "Detenerla cuesta estamina")
	check(player.receive_shot(toward, player.global_position + Vector3(0, 0.3, -0.3), 5.0, 1.0) == null, "A las piernas pasa por debajo")
	health = player.vitality.available()
	check(player.receive_shot(-toward, chest, 18.0, 3.0) == null and player.vitality.available() < health, "Por la espalda hiere")
	_guard_button(false)


func _pistol_and_shield() -> void:
	await _setup()
	player.equip(&"pistol")
	await frames(40)
	check(player.has_shield() and player._weapons.equipped == &"pistol", "Pistola y escudo conviven")
	_guard_button(true)
	await frames(20)
	check(player._melee.guard.active and player._weapons.pose.aim > 0.9, "El clic derecho apunta y cubre")
	for pitch in [-0.6, 0.0, 0.6]:
		player.camera_mount.rotation.x = pitch
		await frames(30)
		var gun: Node3D = player._weapons.pose.model
		check(preload("res://scripts/inventory/item_models.gd").shield_crossing(player._off_hand_pose.model.global_transform,
			gun.global_transform * Vector3(0, 0.03, 0.09), gun.global_transform * gun.muzzle) == null,
			"La pistola no atraviesa el escudo (cámara %.1f)" % pitch)
	player.camera_mount.rotation.x = 0.0
	await frames(30)
	var ammo: int = player._weapons.ammo[&"pistol"]
	player.movement_input.emit_action(&"attack", true)
	player.movement_input.emit_action(&"attack", false)
	await frames(10)
	check(player._weapons.ammo[&"pistol"] == ammo - 1, "Dispara cubierto")
	_guard_button(false)
	await frames(20)
	check(not player._melee.guard.active and player._off_hand_pose.shield_raise < 0.5, "Al soltar lo baja")


func _practice_rival() -> void:
	stage.free()
	stage = preload("res://scenes/movement_test.tscn").instantiate()
	root.add_child(stage)
	player = stage.get_node("Player")
	var practice = stage.get_node("CombatPractice")
	await frames(10)
	tap(KEY_T)
	await frames(12)
	tap(KEY_Y)
	await frames(30)
	check(practice.partner != null and practice.partner.has_shield(), "Y le da un escudo al rival")
	tap(KEY_T)
	await frames(30)
	check(practice.partner._melee.guard.active and practice.partner._off_hand_pose.shield_raise > 0.99, "En guardia lo levanta")
	tap(KEY_Y)
	await frames(20)
	check(not practice.partner.has_shield(), "Y se lo quita")
	tap(KEY_Y)
	tap(KEY_T)
	var bashes := []
	practice.partner._melee.strike_started.connect(func(kind: int, _cut: int) -> void: bashes.append(kind))
	_guard_button(true)
	await frames(240)
	_guard_button(false)
	check(Catalog.Kind.BASH in bashes, "En duelo empuja con el escudo si te cubres (%s)" % [bashes])
