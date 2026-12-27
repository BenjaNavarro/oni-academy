extends "res://tools/test_bot_powers.gd"
## godot --headless --fixed-fps 60 --script tools/test_hurt_feedback.gd [-- seccion ...]
## Lo que se ve al recibir: de dónde viene el daño, la postura rota, y qué mano lleva qué.
## Secciones: avisos, postura, manos.

const WeaponPose = preload("res://scripts/player/animation/weapon_pose.gd")

var _heard: Array = []


func _run() -> void:
	seed(11)
	var sections := {"avisos": _warnings, "postura": _broken, "manos": _dominant}
	var chosen := OS.get_cmdline_user_args()
	Rules.path = "user://arena_test.cfg"
	for section in sections:
		if chosen.is_empty() or section in chosen:
			await _ready_field()
			await sections[section].call()
	arena.free()
	await process_frame
	print("Avisos de daño y postura rota. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _ready_field() -> void:
	await open(W.ALL)
	brain.set_physics_process(false)
	bot.set_physics_process(false)
	bot.global_position = Vector3(0, 60, 0)
	player.respawn(SPOT, 0.0)
	await frames(30)
	_heard.clear()
	player.struck_from.connect(func(toward: Vector3, damage: float) -> void: _heard.append([toward, damage]))


func _heal() -> void:
	player.vitality.revive()
	player.posture.restore()
	player.balance.restore()
	_heard.clear()


func _give(main: StringName, off: StringName = &"") -> void:
	arena._reset_loadout(player)
	for id in [main, off]:
		if id != &"" and not player.inventory.has(id):
			player.inventory.add(id)
	player.equip(main)
	player._weapons.finish_switch()
	if off != &"":
		player._off_hand.choose(off)
	await frames(45)


func _warnings() -> void:
	var indicator: Control = arena.find_child("DamageIndicator", true, false)
	check(indicator != null, "El mapa tiene el aviso de dirección")
	if indicator == null:
		return
	check(indicator.size.is_equal_approx(indicator.get_viewport_rect().size), "Cubre la pantalla: %s" % indicator.size)
	var view: Camera3D = player.player_camera
	var right := view.global_basis.x.slide(Vector3.UP).normalized()
	var ahead := right.cross(Vector3.DOWN).normalized()
	if ahead.dot(-view.global_basis.z) < 0.0:
		ahead = -ahead
	# Lo que empuja hacia un lado viene del contrario.
	for case in [["delante", -ahead, 0.0], ["la derecha", -right, PI / 2.0], ["detrás", ahead, PI], ["la izquierda", right, -PI / 2.0]]:
		_heal()
		indicator.marks.clear()
		player.receive_shot(case[1], player.global_position + Vector3.UP * 1.1, 5.0, 0.2)
		check(indicator.marks.size() == 1, "Una bala de %s deja un aviso" % case[0])
		if indicator.marks.size() == 1:
			var off := absf(angle_difference(indicator.bearing(indicator.marks[0]), case[2]))
			check(off < 0.05, "Y señala a %s (error %.2f)" % [case[0], off])
	# Explosión, relámpago y objeto lanzado.
	for hurt in [func() -> void: player.receive_blast(right, 10.0, 0.5), func() -> void: player.receive_spell(right, 10.0, 1.0),
			func() -> void: player.receive_thrown(right, 1.0, 6.0)]:
		_heal()
		hurt.call()
		check(_heard.size() == 1 and _heard[0][0].is_equal_approx(right) and _heard[0][1] > 0.0, "Todo daño con dirección avisa una vez: %s" % [_heard])
	_heal()
	player.take_damage(5.0, 5.0)
	check(_heard.is_empty(), "Una caída o el sangrado no señalan a ningún lado")
	indicator.marks.clear()
	indicator.add(right, 5.0)
	indicator.add(right.rotated(Vector3.UP, 0.1), 5.0)
	indicator.add(-right, 5.0)
	check(indicator.marks.size() == 2, "Dos golpes del mismo lado refuerzan un solo aviso")
	check(indicator.marks[0].amount > indicator.marks[1].amount, "Y ese pesa más")
	await frames(150)
	check(indicator.marks.is_empty(), "Los avisos se apagan solos")
	# Golpe de verdad, recibido y parado.
	for guarded in [false, true]:
		_heal()
		await _give(&"baton")
		bot.set_physics_process(true)
		if not bot.inventory.has(&"baton"):
			bot.inventory.add(&"baton")
		bot.equip(&"baton")
		bot._weapons.finish_switch()
		bot.respawn(player.global_position - player.global_basis.z * 1.1, player.rotation.y + PI)
		await frames(25)
		player.movement_input.set_held(&"block-aim", guarded)
		await frames(30)
		_heard.clear()
		bot.movement_input.set_held(&"attack", true)
		await frames(3)
		bot.movement_input.set_held(&"attack", false)
		await until(func() -> bool: return not _heard.is_empty(), 1.5)
		player.movement_input.set_held(&"block-aim", false)
		check(not _heard.is_empty() and _heard[0][0].dot(player.global_basis.z) > 0.6, "Un golpe de frente empuja hacia atrás: %s" % [_heard])
		if not _heard.is_empty():
			check((_heard[0][1] <= 0.0) == guarded, "El daño distingue lo parado de lo recibido (guardia: %s): %s" % [guarded, _heard])
	bot.set_physics_process(false)
	bot.global_position = Vector3(0, 60, 0)
	await frames(5)


var _joints := {}

## Los huesos se miden en skeleton_updated, antes de que el rig restaure el clip.
func _track() -> void:
	var rig: Skeleton3D = player.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	rig.skeleton_updated.connect(func() -> void:
		for name in ["Head", "LeftHand", "RightHand"]:
			_joints[name] = player.to_local(rig.to_global(rig.get_bone_global_pose(rig.find_bone("mixamorig_" + name)).origin)))


func _bone(name: String) -> Vector3:
	return _joints[name]


func _broken() -> void:
	var pose = player._break_pose
	_track()
	await _give(&"unarmed")
	_heal()
	await frames(20)
	var tall := _bone("Head").y
	check(pose.weight == 0.0, "Entero, la pose no actúa")
	player.receive_spell(player.global_basis.z, 1.0, 999.0)
	check(player.posture.is_broken, "Se queda sin postura")
	await frames(9)
	var span := _bone("RightHand").x - _bone("LeftHand").x
	check(pose.burst > 0.8 and span > 1.0, "El golpe le abre los brazos: %.2f m" % span)
	await frames(36)
	check(pose.slump > 0.8 and pose.burst == 0.0, "Después se desploma")
	check(_bone("Head").y < tall - 0.15, "Encorvado y con las rodillas flojas: %.2f de %.2f" % [_bone("Head").y, tall])
	check(player.is_exposed and not player.is_knocked_down, "Sigue en pie, expuesto")
	check(await until(func() -> bool: return not player.posture.is_broken, 4.0), "La postura vuelve")
	await frames(40)
	check(pose.weight == 0.0 and _bone("Head").y > tall - 0.06, "Y se endereza: %.2f" % _bone("Head").y)
	# Truco mental: lacio, sin latigazo.
	_heal()
	player.receive_daze(1.5)
	await frames(12)
	check(pose.weight > 0.9 and pose.burst == 0.0 and pose.slump < 0.5, "Con la mente en blanco no hay latigazo")
	# Caer corta la pose.
	_heal()
	await frames(60)
	player.receive_spell(player.global_basis.z, 1.0, 999.0)
	await frames(20)
	player.knock_down(player.global_basis.z * 4.0)
	await frames(2)
	check(pose.weight == 0.0 or player.is_knocked_down and not pose.allowed, "Derribado, manda el ragdoll")
	check(await until(func() -> bool: return not player.is_knocked_down and not player.is_getting_up, 12.0), "Se levanta")
	# También los bots.
	bot.set_physics_process(true)
	bot.respawn(SPOT + Vector3(0, 0, -5), 0.0)
	await frames(20)
	bot.receive_spell(bot.global_basis.z, 1.0, 999.0)
	await frames(12)
	check(bot._break_pose.weight > 0.9, "Un bot también se abre")
	bot.set_physics_process(false)


func _dominant() -> void:
	for case in [[&"katana", &""], [&"staff", &""], [&"rifle", &""], [&"pistol", &"shield"], [&"katana", &"knife"]]:
		await _give(case[0], case[1])
		var lead: int = player._melee.lead_side
		var pose = player._weapons.pose
		check(pose.side == 1 and pose.model.position.x > -0.1, "%s va en la derecha" % case[0])
		player._melee.press(&"bow", Vector2.ZERO, false)
		await frames(40)
		check(player._melee.lead_side == -lead, "Q cambia el hombro adelantado (%s)" % case[0])
		check(pose.side == 1 and player._off_hand_pose.side == -1, "Pero no lo que lleva cada mano (%s)" % case[0])
		player._melee.press(&"bow", Vector2.ZERO, false)
		await frames(20)
	# Un zurdo lo lleva todo al revés.
	player._melee.main_side = -1
	await _give(&"katana")
	check(player._weapons.pose.side == -1 and player._weapons.pose.model.position.x < 0.1, "Un zurdo empuña con la izquierda")
	player._melee.main_side = 1
	# La daga: punta adelante en la dominante, invertida en la otra.
	await _give(&"knife")
	check(not player._weapons.pose.off_reversed, "La daga principal va de frente")
	await _give(&"katana", &"knife")
	check(player._weapons.pose.off_reversed, "La de la secundaria va invertida")
	await _give(&"katana", &"baton")
	check(not player._weapons.pose.off_reversed, "La maza no se invierte")
