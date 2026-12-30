extends "res://tools/test_object_carry.gd"
## godot --headless --fixed-fps 60 --script tools/test_stealth_heavy.gd
## Peso al girar, escudo frente a daga secundaria, agarre por la espalda y armas pesadas.

const TurnWeight = preload("res://scripts/player/turn_weight.gd")
const Pickup = preload("res://scripts/inventory/item_pickup.gd")
const Grenade = preload("res://scripts/player/weapons/grenade.gd")
const Rocket = preload("res://scripts/player/weapons/rocket.gd")


func _run() -> void:
	await _turn_weight()
	await _block_costs()
	await _off_hand_blade()
	await _takedown()
	await _heavy_in_hands()
	await _new_weapons()
	await _minigun_at_hip()
	await _heavy_with_key()
	await _breech_reload()
	stage.free()
	await process_frame
	print("Sigilo y peso. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


# --- ayudas ------------------------------------------------------------------

## Personaje controlado por código. `yaw` 0 mira a -Z.
func _fighter(pos: Vector3, yaw := 0.0) -> Node:
	var other := PlayerScene.instantiate()
	other.scale = Vector3.ONE
	other.position = pos
	var bot := Bot.new()
	other.add_child(bot)
	other.movement_input = bot
	stage.add_child(other)
	other.rotation.y = yaw
	return other


func _floor() -> void:
	if stage:
		stage.free()
	stage = Node3D.new()
	box(Vector3(0, -0.5, 0), Vector3(90, 1, 90))
	root.add_child(stage)


func _press(who, action: StringName) -> void:
	who.movement_input.held.append(action)
	who.movement_input.action_pressed.emit(action)


func _release(who, action: StringName) -> void:
	who.movement_input.held.erase(action)
	who.movement_input.released.append(action)
	who.movement_input.action_released.emit(action)
	await frames(1)
	who.movement_input.released.erase(action)


func _click(who, action: StringName) -> void:
	_press(who, action)
	await frames(2)
	await _release(who, action)


func _give(who, items: Dictionary, main := &"unarmed", off := &"") -> void:
	for id in who.inventory.items():
		who.inventory.remove(id, who.inventory.count(id))
	for id in items:
		who.inventory.add(id, items[id])
	await frames(2)
	who._weapons.select(main)
	if off != &"":
		who._off_hand.choose(off)
	await frames(30)


# --- giro --------------------------------------------------------------------

func _turn_weight() -> void:
	_floor()
	var p = _fighter(Vector3.ZERO)
	await frames(8)
	await _give(p, {&"staff": 1, &"shield": 1, &"knife": 1})
	check(is_inf(p.turn_limit()), "Con las manos vacías se gira sin límite")
	p._weapons.select(&"knife")
	await frames(30)
	check(is_inf(p.turn_limit()), "La daga no pesa al girar")
	p._weapons.select(&"staff")
	await frames(30)
	check(is_equal_approx(p.turn_limit(), TurnWeight.HEAVY[&"staff"]), "El montante limita el giro (%.2f)" % p.turn_limit())
	# Un tirón de ratón enorme solo gira lo que el arma permite, y el resto se pierde.
	await frames(10)
	var first: float = p._limit_turn(2.0)
	check(first > 0.0 and first <= TurnWeight.HEAVY[&"staff"] * TurnWeight.BURST + 0.001, "El tirón se recorta (%.3f rad)" % first)
	check(is_zero_approx(p._limit_turn(2.0)), "El sobrante no se acumula")
	var turned := 0.0
	for i in 60:
		await physics_frame
		turned += absf(p._limit_turn(-1.0))
	check(absf(turned - TurnWeight.HEAVY[&"staff"]) < 0.3, "En un segundo se gira lo que marca el arma (%.2f rad)" % turned)

	p._weapons.select(&"unarmed")
	p._off_hand.choose(&"shield")
	await frames(30)
	check(is_equal_approx(p.turn_limit(), TurnWeight.SHIELD), "El escudo pesa al girar (%.2f)" % p.turn_limit())
	_press(p, &"block-aim")
	await frames(20)
	check(is_equal_approx(p.turn_limit(), TurnWeight.SHIELD_GUARD), "Con el escudo en alto pesa más (%.2f)" % p.turn_limit())
	await _release(p, &"block-aim")


# --- escudo y daga -----------------------------------------------------------

## Lo que le cuesta al defensor parar un puñetazo: [estamina, postura], en fracción.
func _cost_of_block(items: Dictionary, off: StringName) -> Array:
	_floor()
	var defender = _fighter(Vector3.ZERO)
	var attacker = _fighter(Vector3(0, 0, -1.0), PI)
	await frames(8)
	await _give(defender, items, &"unarmed", off)
	_press(defender, &"block-aim")
	# Pasada la ventana de desvío.
	await frames(50)
	var stamina: float = defender.stamina
	var posture: float = defender.posture.current
	var results := []
	attacker._melee.hit_landed.connect(func(_t: Node3D, result: int) -> void: results.append(result))
	await _click(attacker, &"attack")
	var lost_stamina := 0.0
	var lost_posture := 0.0
	for i in 60:
		await physics_frame
		lost_stamina = maxf(lost_stamina, stamina - defender.stamina)
		lost_posture = maxf(lost_posture, posture - defender.posture.current)
	check(results.size() == 1, "El puñetazo llega a la guardia (%s)" % [results])
	return [lost_stamina / defender.max_stamina, lost_posture / defender.posture.max_posture]


func _block_costs() -> void:
	var shield := await _cost_of_block({&"shield": 1}, &"shield")
	var dagger := await _cost_of_block({&"knife": 1}, &"knife")
	check(shield[0] > shield[1], "Con escudo se gasta antes la estamina (%.3f / %.3f)" % shield)
	check(dagger[1] > dagger[0], "Con la daga secundaria se rompe antes la postura (%.3f / %.3f)" % dagger)
	check(shield[0] > dagger[0] and dagger[1] > shield[1], "El escudo cansa más y la daga aguanta menos")


func _off_hand_blade() -> void:
	_floor()
	var p = _fighter(Vector3.ZERO)
	await frames(8)
	await _give(p, {&"katana": 1, &"knife": 1}, &"katana", &"knife")
	var off := []
	p._melee.strike_started.connect(func(_k: int, _c: int) -> void: off.append(p._melee.strike.tech["off_hand"]))
	for i in 3:
		await _click(p, &"attack")
		await frames(50)
	check(off == [false, false, false], "El clic nunca usa la daga secundaria (%s)" % [off])
	await _click(p, &"function")
	await frames(50)
	check(off.size() == 4 and off[3], "F ataca con la daga secundaria (%s)" % [off])

	_press(p, &"block-aim")
	await frames(30)
	_press(p, &"function")
	await frames(8)
	check(p._melee.strike.is_busy() and p._melee.guard.active, "Ataca con la daga sin bajar la guardia")
	await _release(p, &"function")
	await frames(60)
	await _release(p, &"block-aim")

	# A manos limpias y sin nada en la secundaria, cubrirse sigue impidiendo atacar.
	await _give(p, {})
	_press(p, &"block-aim")
	await frames(30)
	await _click(p, &"attack")
	await frames(6)
	check(not p._melee.strike.is_busy(), "Sin escudo ni daga no se ataca bloqueando")


# --- agarre ------------------------------------------------------------------

## Un agarrador en el origen mirando a -Z y alguien justo delante.
func _pair(victim_yaw := 0.0) -> Array:
	_floor()
	var killer = _fighter(Vector3.ZERO)
	var victim = _fighter(Vector3(0, 0, -0.8), victim_yaw)
	await frames(10)
	return [killer, victim]


func _takedown() -> void:
	var pair := await _pair(PI)
	await _give(pair[0], {&"knife": 1}, &"knife")
	await _click(pair[0], &"reload-grab")
	check(not pair[0].is_in_takedown, "De frente no se puede agarrar")

	for weapon: StringName in [&"knife", &"unarmed"]:
		pair = await _pair()
		var killer = pair[0]
		var victim = pair[1]
		await _give(killer, {&"knife": 1}, weapon)
		var stamina: float = killer.stamina
		await _click(killer, &"reload-grab")
		check(killer.is_in_takedown and victim.is_in_takedown, "Por la espalda se le agarra (%s)" % weapon)
		check(killer.stamina < stamina, "El agarre cuesta estamina")
		check(victim.vitality.is_conscious(), "La muerte no es instantánea")
		_press(victim, &"attack")
		await frames(10)
		check(not victim._melee.strike.is_busy(), "El agarrado no puede atacar")
		await frames(170)
		check(victim.vitality.is_dead(), "El agarre mata (%s)" % weapon)
		check(not killer.is_in_takedown and not victim.is_in_takedown, "Al terminar ambos quedan libres")

	pair = await _pair()
	await _give(pair[0], {&"knife": 1}, &"knife")
	await _click(pair[0], &"reload-grab")
	await frames(10)
	pair[0].take_damage(10.0)
	await frames(10)
	check(not pair[0].is_in_takedown and not pair[1].is_in_takedown, "Un golpe a quien agarra lo suelta")
	await frames(60)
	check(pair[1].vitality.is_conscious(), "Quien se suelta sobrevive")

	# La daga en la secundaria sirve aunque la otra mano lleve un arma de una mano.
	pair = await _pair()
	await _give(pair[0], {&"knife": 1, &"katana": 1}, &"katana", &"knife")
	await _click(pair[0], &"reload-grab")
	check(pair[0].is_in_takedown and pair[0]._takedown.off and pair[0]._takedown.weapon == &"knife", "Mata con la daga secundaria")
	await frames(90)
	check(pair[1].vitality.is_dead(), "La daga secundaria mata")

	for setup: Array in [[{&"shield": 1}, &"unarmed", &"shield"], [{&"staff": 1}, &"staff", &""], [{&"pistol": 1}, &"pistol", &""]]:
		pair = await _pair()
		await _give(pair[0], setup[0], setup[1], setup[2])
		await _click(pair[0], &"reload-grab")
		check(not pair[0].is_in_takedown, "Con %s no se puede agarrar" % setup[0].keys()[0])


# --- armas pesadas -----------------------------------------------------------

func _drop_item(id: StringName) -> Node:
	var item: RigidBody3D = Pickup.create(id)
	item.position = Vector3(0, 0.5, -1.0)
	stage.add_child(item)
	return item


func _on_floor(id: StringName) -> int:
	var count := 0
	for item in get_nodes_in_group(&"inventory_items"):
		if stage.is_ancestor_of(item) and item.item_id == id and not item.is_queued_for_deletion():
			count += 1
	return count


func _heavy_in_hands() -> void:
	for id: StringName in [&"staff", &"hammer", &"redeemer", &"minigun"]:
		_floor()
		var p = _fighter(Vector3.ZERO)
		p.heavy_in_hands_only = true
		await frames(8)
		await _give(p, {&"pistol": 1})
		p.pick_up(_drop_item(id))
		await frames(30)
		check(p._weapons.equipped == id and p.inventory.has(id), "%s se recoge directo en las manos" % id)
		p._weapons.select(&"pistol", true)
		await frames(30)
		check(not p.inventory.has(id) and _on_floor(id) == 1, "Al cambiar de arma %s cae al suelo" % id)
		check(p._weapons.equipped == &"pistol", "La pistola sale igual (%s)" % p._weapons.equipped)

	_floor()
	var p = _fighter(Vector3.ZERO)
	p.heavy_in_hands_only = true
	await frames(8)
	await _give(p, {})
	p.pick_up(_drop_item(&"staff"))
	await frames(30)
	p.set_inventory_open(true)
	await frames(10)
	check(not p.inventory.has(&"staff") and _on_floor(&"staff") == 1, "Abrir el inventario suelta el montante")
	p.set_inventory_open(false)
	p.pick_up(_drop_item(&"hammer"))
	await frames(30)
	p.knock_down(Vector3(0, 0, 6))
	await frames(10)
	check(not p.inventory.has(&"hammer") and _on_floor(&"hammer") == 1, "Un derribo suelta la alabarda")

	# Fuera del mapa de movimiento se guardan como siempre.
	_floor()
	p = _fighter(Vector3.ZERO)
	await frames(8)
	await _give(p, {&"staff": 1, &"pistol": 1}, &"staff")
	p._weapons.select(&"pistol", true)
	await frames(60)
	check(p.inventory.has(&"staff") and _on_floor(&"staff") == 0, "Sin la regla, el montante se guarda")


# --- armas nuevas ------------------------------------------------------------

## La minigun cuelga de las dos manos por debajo de la cintura y su peso frena, también
## con mochila.
func _minigun_at_hip() -> void:
	_floor()
	var p = _fighter(Vector3.ZERO)
	await frames(8)
	await _give(p, {&"rifle": 1}, &"rifle")
	p.movement_input.move = Vector2(0, -1)
	_press(p, &"sprint")
	await frames(90)
	var fast: float = p.get_horizontal_speed()
	var chest: float = p._weapons.pose.model.position.y
	await _give(p, {&"minigun": 1, &"backpack": 1}, &"minigun")
	await frames(90)
	check(p.is_overloaded() and p.load_ratio() > 1.0, "La mochila no alivia la minigun en las manos (%.2f)" % p.load_ratio())
	check(p.get_horizontal_speed() < fast * 0.5, "Con ella no se corre: %.1f frente a %.1f m/s" % [p.get_horizontal_speed(), fast])
	p.movement_input.move = Vector2.ZERO
	await _release(p, &"sprint")
	await frames(40)
	var pose = p._weapons.pose
	var rig: Skeleton3D = p.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	var seen := {}
	rig.skeleton_updated.connect(func() -> void:
		seen.waist = p.to_local(rig.to_global(rig.get_bone_global_pose(rig.find_bone("mixamorig_Spine")).origin)).y
		for main in [true, false]:
			var hand := rig.find_bone("mixamorig_RightHand" if main else "mixamorig_LeftHand")
			seen[main] = rig.to_global(rig.get_bone_global_pose(hand).origin).distance_to(pose.model.to_global(pose._wrist(main))))
	for aiming in [false, true]:
		if aiming:
			_press(p, &"block-aim")
		await frames(30)
		check(pose.model.position.y < seen.waist and pose.model.position.y < chest - 0.25, "La minigun va por debajo de la cintura (%.2f de %.2f, apuntando: %s)" % [pose.model.position.y, seen.waist, aiming])
		check(seen[true] < 0.02 and seen[false] < 0.02, "Las dos manos llegan a sus asas (%.3f, %.3f)" % [seen[true], seen[false]])
	await _release(p, &"block-aim")
	# Guardada a la espalda, la mochila sí ayuda.
	await _give(p, {&"minigun": 1, &"backpack": 1})
	check(p.load_ratio() < 1.0, "En la espalda, la mochila reparte el peso (%.2f)" % p.load_ratio())


## Con la tecla, no llamando a `pick_up`: el límite de peso para cargar cosas en brazos
## no vale para lo que se guarda o se empuña.
func _heavy_with_key() -> void:
	for in_hands in [true, false]:
		for id: StringName in [&"minigun", &"redeemer"]:
			_floor()
			var p = _fighter(Vector3.ZERO)
			p.heavy_in_hands_only = in_hands
			await frames(8)
			await _give(p, {})
			_drop_item(id)
			await frames(40)
			await _click(p, &"function")
			await frames(60)
			check(p.inventory.has(id) and _on_floor(id) == 0, "F recoge %s (solo en las manos: %s)" % [id, in_hands])
			check(not in_hands or p._weapons.equipped == id, "Y queda empuñada (%s)" % p._weapons.equipped)
	# Otra igual no cabe, y tampoco se levanta en brazos: ahí el límite sigue.
	_floor()
	var p = _fighter(Vector3.ZERO)
	await frames(8)
	await _give(p, {&"minigun": 1})
	_drop_item(&"minigun")
	await frames(40)
	await _click(p, &"function")
	await frames(60)
	check(p._carry.held == null and _on_floor(&"minigun") == 1, "Una segunda minigun se queda en el suelo")


## El redentor se carga por detrás: la boca trasera arriba, y la otra mano mete el misil.
func _breech_reload() -> void:
	for side: int in [1, -1]:
		_floor()
		var p = _fighter(Vector3.ZERO)
		p._melee.main_side = side
		await frames(8)
		await _give(p, {&"redeemer": 1}, &"redeemer")
		var w = p._weapons
		var pose = w.pose
		check(pose.side == side, "Empuña con la mano dominante")
		w.ammo[&"redeemer"] = 0
		var rig: Skeleton3D = p.get_node("visuals/mixamo_base/Armature/Skeleton3D")
		var seen := {"gap": 0.0, "main": 0.0, "jump": 0.0}
		rig.skeleton_updated.connect(func() -> void:
			var hands := {}
			for s: int in [1, -1]:
				var bone := rig.find_bone("mixamorig_RightHand" if s > 0 else "mixamorig_LeftHand")
				hands[s] = rig.to_global(rig.get_bone_global_pose(bone).origin)
			var free: Vector3 = p.to_local(hands[-pose.side])
			if seen.has("last"):
				seen.jump = maxf(seen.jump, free.distance_to(seen.last))
			seen.last = free
			seen.main = maxf(seen.main, hands[pose.side].distance_to(pose.model.to_global(pose._wrist(true))))
			if pose.model.missile.visible:
				var goal: Vector3 = p.to_global(pose._breech_wrist(pose.reload_progress).origin)
				seen.gap = maxf(seen.gap, hands[-pose.side].distance_to(goal)))
		await _click(p, &"reload-grab")
		var shown := []
		var upright := false
		var entered := [INF, -INF]
		while w.reload_left > 0.0:
			await frames(1)
			var missile: Node3D = pose.model.missile
			shown.append(missile.visible)
			if missile.visible:
				var rear: Vector3 = pose.model.to_global(pose.model.BREECH)
				upright = upright or rear.y > pose.model.to_global(pose.model.muzzle).y + 0.6
				entered = [minf(entered[0], missile.position.z), maxf(entered[1], missile.position.z)]
		var label := "a la derecha" if side > 0 else "a la izquierda"
		check(shown.has(true) and not shown[0] and not shown[-1], "El misil solo se ve mientras lo cargan (%s)" % label)
		check(upright, "El tubo se vuelve con la boca trasera arriba (%s)" % label)
		check(entered[1] > 0.45 and entered[0] < 0.08, "El misil entra por detrás hasta el fondo: %.2f a %.2f (%s)" % [entered[1], entered[0], label])
		check(seen.gap < 0.03 and seen.main < 0.03, "Las manos siguen al misil y al asa (%.3f, %.3f, %s)" % [seen.gap, seen.main, label])
		check(seen.jump < 0.12, "La mano que carga no da saltos (%.3f por cuadro, %s)" % [seen.jump, label])
		check(w.ammo[&"redeemer"] == 1, "Al terminar hay un cohete dentro")
	# Cortada a medias, el misil desaparece y el tubo vuelve sin cargar.
	_floor()
	var p = _fighter(Vector3.ZERO)
	await frames(8)
	await _give(p, {&"redeemer": 1}, &"redeemer")
	p._weapons.ammo[&"redeemer"] = 0
	await _click(p, &"reload-grab")
	await frames(110)
	check(p._weapons.pose.model.missile.visible, "A media recarga lleva el misil")
	p._weapons.cancel()
	await frames(30)
	var pose = p._weapons.pose
	check(not pose.model.missile.visible and pose._breech == 0.0 and pose._breech_hand == 0.0 and p._weapons.ammo[&"redeemer"] == 0, "Cortar la recarga devuelve el tubo al hombro sin cargarlo")
	# El lanzagranadas se recarga como siempre.
	await _give(p, {&"launcher": 1}, &"launcher")
	p._weapons.ammo[&"launcher"] = 0
	await _click(p, &"reload-grab")
	await frames(40)
	check(p._weapons.reload_left > 0.0 and pose._breech == 0.0 and pose.model.missile == null, "El lanzagranadas no usa la recarga por detrás")


func _projectiles(script: Script) -> Array:
	return stage.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.get_script() == script)


func _new_weapons() -> void:
	for id: StringName in [&"launcher", &"redeemer", &"minigun"]:
		_floor()
		var p = _fighter(Vector3.ZERO)
		await frames(8)
		await _give(p, {id: 1})
		p._weapons.ammo[id] = p._weapons.GUNS[id].capacity
		p._weapons.select(id)
		await frames(40)
		var full: int = p._weapons.ammo[id]
		_press(p, &"attack")
		await frames(6)
		if id == &"minigun":
			check(p._weapons.ammo[id] == full and p._weapons.spin > 0.0, "La minigun gira antes de disparar")
			await frames(60)
			check(p._weapons.ammo[id] < full - 5, "Ya girando, dispara en ráfaga (%d balas)" % (full - p._weapons.ammo[id]))
			await _release(p, &"attack")
			continue
		check(p._weapons.ammo[id] == full - 1, "%s dispara (%d)" % [id, p._weapons.ammo[id]])
		var grenades := _projectiles(Grenade).size()
		var rockets := _projectiles(Rocket).size()
		if id == &"launcher":
			check(grenades == 1 and rockets == 0, "El lanzagranadas tira una granada (%d/%d)" % [grenades, rockets])
		else:
			check(rockets == 1 and grenades == 0, "El redentor lanza un cohete (%d/%d)" % [grenades, rockets])
		await _release(p, &"attack")
