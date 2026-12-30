extends SceneTree
## godot --headless --fixed-fps 60 --script tools/test_bot_powers.gd [-- seccion ...]
## Bots con poderes y con los movimientos nuevos: cada poder, los ataques de salto, las
## vueltas, el agarre y el empujón desde la guardia, y el sigilo.
## Secciones: poderes, defensa, saltos, tecnicas, sigilo.

const Rules = preload("res://scripts/arena/arena_rules.gd")
const Keys = preload("res://scripts/bots/bot_input.gd")
const Abilities = preload("res://scripts/player/abilities/ability_catalog.gd")
const OffHand = preload("res://scripts/player/off_hand.gd")
const Strikes = preload("res://scripts/player/melee/melee_catalog.gd")
const W = Rules.Weapons
## Un sitio llano y despejado del patio.
const SPOT := Vector3(-3, 0.05, 14)

var failures := 0
var checks := 0
var arena
var player
var brain
var bot


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(int(OS.get_environment("BOT_SEED")) if OS.has_environment("BOT_SEED") else 11)
	var sections := {"poderes": _powers, "defensa": _shields, "saltos": _leaps, "tecnicas": _techniques, "sigilo": _stealth}
	var chosen := OS.get_cmdline_user_args()
	for section in sections:
		if chosen.is_empty() or section in chosen:
			await sections[section].call()
	arena.free()
	await process_frame
	print("Poderes de los bots. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func until(condition: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func open(weapons: int) -> void:
	if arena:
		arena.free()
	Rules.current = Rules.DEFAULTS.duplicate()
	Rules.current.merge({&"weapons": weapons, &"powers": false, &"progression": false, &"bots": 1, &"difficulty": 2}, true)
	arena = load(Rules.scene()).instantiate()
	player = arena.get_node("Player")
	var keys := Keys.new()
	player.add_child(keys)
	player.movement_input = keys
	root.add_child(arena)
	check(await until(func() -> bool: return arena.is_ready, 3.0), "La malla queda lista")
	brain = arena.brains[0]
	bot = brain.body
	# Nada que recoger: aquí solo se pelea.
	for pickup in get_nodes_in_group(&"shooter_pickups"):
		pickup.queue_free()
	brain.level = brain.level.duplicate()


## Los pone frente a frente, enteros y con el bot decidido a pelear. `away`: de espaldas a él.
func face_off(distance: float, away := false) -> void:
	player.movement_input.release_all()
	arena._waiting.clear()
	var place := SPOT + Vector3(distance, 0, 0)
	player.respawn(place, -PI / 2.0 if away else PI / 2.0)
	bot.respawn(SPOT, -PI / 2.0)
	arena._reset_loadout(player)
	brain.reset()
	brain.powers._rest = 0.0
	await frames(3)
	brain._engage(player)


## Solo con ese poder y siempre dispuesto a usarlo.
func only(id: StringName) -> void:
	for other in Abilities.RANKS:
		bot.abilities.set_rank(other, 3 if other == id else 0)
	for habit in ["leap", "grab", "shove", "sneak", "charge", "dodge", "parry"]:
		brain.level[habit] = 0.0
	brain.level.power = 1.0


## Espera a que lo use, a varios metros para que no lo resuelva a golpes.
func uses(id: StringName, seconds := 6.0) -> bool:
	return await until(func() -> bool: return int(brain.powers.used.get(id, 0)) > 0, seconds)


func _powers() -> void:
	await open(W.MELEE)
	only(Abilities.LIGHTNING)
	await face_off(9.0)
	var health: float = player.vitality.available()
	check(await uses(Abilities.LIGHTNING), "Lanza el relámpago")
	check(await until(func() -> bool: return player.vitality.available() < health - 10.0, 0.5), "Y acierta a quien está quieto")
	check(await until(func() -> bool: return not brain.powers.casting, 1.5), "Termina el gesto")
	check(bot._off_hand.item == OffHand.FREE, "Y vuelve a lo que llevaba en la mano")
	check(brain.powers._rest > 0.0, "Descansa antes del siguiente")

	only(Abilities.MIND_TRICK)
	await face_off(7.0)
	check(await uses(Abilities.MIND_TRICK), "Usa el truco mental")
	check(await until(func() -> bool: return player.is_dazed, 0.5), "Y lo deja en blanco")
	health = player.vitality.available()
	check(await until(func() -> bool: return player.vitality.available() < health, 4.0), "Aprovecha para pegarle")

	only(Abilities.HEAL)
	await face_off(12.0)
	bot.vitality.take_damage(bot.vitality.max_vitality * 0.6, 0.0)
	health = bot.vitality.available()
	check(await uses(Abilities.HEAL), "Herido y lejos, se cura")
	check(await until(func() -> bool: return bot.vitality.available() > health + 15.0, 3.0), "Mantiene F mientras le hace falta")
	check(bot.abilities.healing, "Todavía se está curando")
	player.global_position = bot.global_position + Vector3(2.0, 0, 0)
	check(await until(func() -> bool: return not bot.abilities.healing and not brain.powers.casting, 0.6), "Con el rival encima lo deja")

	only(Abilities.TELEKINESIS)
	await face_off(7.0)
	check(await until(func() -> bool: return player.is_lifted, 6.0), "Levanta al rival")
	health = player.vitality.available()
	check(await until(func() -> bool: return bot._tk.held == null, 4.0) and int(brain.powers.used.get(Abilities.TELEKINESIS, 0)) > 0, "Y lo lanza")
	check(arena.attacker_of(player, 2.0) == bot, "Lo que le pase después es cosa suya")

	only(Abilities.INVISIBILITY)
	await face_off(8.0)
	check(await until(func() -> bool: return bot.abilities.invisible, 6.0), "Se hace invisible")
	check(await until(func() -> bool: return bot.global_position.distance_to(player.global_position) < 2.0 or not bot.abilities.invisible, 6.0), "Y va a por su rival")

	only(Abilities.SUPER_DASH)
	await face_off(8.0)
	check(await uses(Abilities.SUPER_DASH), "Se le echa encima con el Súper dash")
	check(await until(func() -> bool: return bot.global_position.distance_to(player.global_position) < 3.5, 0.8), "Y llega hasta él")

	# Sin concentración, no hay poder.
	only(Abilities.LIGHTNING)
	brain.powers.used.clear()
	await face_off(9.0)
	for i in 120:
		bot.concentration = 10.0
		await physics_frame
	check(brain.powers.used.is_empty(), "Sin concentración no lo intenta")
	# En fácil casi nunca, y en difícil casi siempre.
	var levels: Dictionary = brain.Catalog.LEVELS
	check(levels[0].power < levels[1].power and levels[1].power < levels[2].power, "La dificultad decide cuánto los usan")


func _shields() -> void:
	await open(W.MELEE)
	only(Abilities.FORCE_SHIELD)
	brain.level.guard = 1.0
	# Con el turno ocupado solo puede esperar cubierto.
	brain.level.attackers = 0
	await face_off(3.0)
	check(await until(func() -> bool: return bot._off_hand.item == Abilities.FORCE_SHIELD, 2.0), "Pelea con el escudo de energía elegido")
	check(await until(func() -> bool: return bot.abilities.shield_raised, 6.0), "Y se cubre con él")
	bot.concentration = 2.0
	check(await until(func() -> bool: return bot._off_hand.item != Abilities.FORCE_SHIELD, 1.0), "Sin concentración lo deja")

	# Contra quien le apunta: avanza cubierto y las balas no llegan.
	await open(W.ALL)
	only(Abilities.SUPER_REFLEX)
	brain.level.guard = 1.0
	await face_off(12.0)
	bot.inventory.remove(&"pistol")
	bot.equip(&"unarmed")
	await frames(2)
	brain._engage(player)
	check(await until(func() -> bool: return bot._melee.guard.active and bot.global_position.distance_to(player.global_position) > 5.0, 2.0), "Avanza con la guardia alta hacia quien le apunta")
	var health: float = bot.vitality.available()
	var chest: Vector3 = bot.global_position + Vector3.UP * 1.1
	bot.receive_shot(player.global_position.direction_to(bot.global_position), chest, 18.0, 3.0, player)
	check(bot.vitality.available() == health, "Y desvía la bala")
	only(&"")
	await frames(20)
	check(not brain._under_fire(8.0), "Sin con qué pararlas, no")

	# Un tropiezo se arregla rodando si tiene Acrobacias.
	await open(W.FISTS)
	brain.level.roll = 1.0
	await face_off(9.0)
	bot._stumble.start(Vector3.LEFT, 3.0, 1.0, 0.6, 1.0)
	var rolled := await until(func() -> bool: return bot.is_rolling, 1.0)
	check(rolled, "Rueda para salir de un tropiezo")
	await until(func() -> bool: return not bot.is_rolling and not bot.is_stumbling, 3.0)
	bot.abilities.set_rank(Abilities.ACROBATICS, 0)
	bot._stumble.start(Vector3.LEFT, 3.0, 1.0, 0.6, 1.0)
	await frames(30)
	check(not bot.is_rolling, "Sin Acrobacias, no")


func _leaps() -> void:
	await open(W.MELEE)
	for row in [[&"staff", 3.7], [&"hammer", 3.7], [&"baton", 3.5], [&"katana", 2.5], [&"knife", 2.2], [&"unarmed", 2.3]]:
		only(&"")
		var weapon: StringName = row[0]
		var hits := 0
		var leapt := 0
		for i in 3:
			await face_off(row[1])
			# Con una sola arma encima: si no, saca la mejor que tenga.
			arena._reset_loadout(bot)
			if weapon != &"unarmed":
				bot.inventory.add(weapon)
				bot.equip(weapon)
				bot._weapons.finish_switch()
				brain._fight_with(weapon)
			brain._pause_left = 9.0
			await frames(20)
			brain._pause_left = 0.0
			player.global_position = SPOT + Vector3(row[1], 0, 0)
			bot.global_position = SPOT
			brain._was_far = false
			brain._leaping = true
			var health: float = player.vitality.available()
			if not await until(func() -> bool: return brain._leap_time >= 0.0, 1.5):
				continue
			leapt += 1
			var strikes := [false]
			await until(func() -> bool:
				strikes[0] = strikes[0] or bot._melee.strike.tech.get("aerial", false)
				return brain._leap_time < 0.0, 3.0)
			hits += int(player.vitality.available() < health - 3.0 and strikes[0])
			check(brain._leap_time < 0.0 and not brain.input.is_held(&"jump") and not brain.input.is_held(&"attack"), "%s: suelta todo al caer" % weapon)
		print("  %s desde %.1f m: %d saltos, %d aciertan" % [weapon, row[1], leapt, hits])
		check(leapt == 3, "%s: salta sobre su rival" % weapon)
		check(hits >= 2, "%s: y le da" % weapon)


func _techniques() -> void:
	# Vueltas al encadenar con un arma larga y a patadas.
	await open(W.MELEE)
	only(&"")
	brain.level.flow = 1.0
	brain.level.combo = 3
	brain.level.pause = [0.1, 0.2]
	await face_off(2.0)
	bot.inventory.add(&"staff")
	bot.equip(&"staff")
	bot._weapons.finish_switch()
	brain._fight_with(&"staff")
	var turned := [0]
	bot._melee.strike_started.connect(func(_a = null, _b = null, _c = null, _d = null) -> void:
		turned[0] += int(bot._melee.strike.tech.get("spin", false)))
	for i in 60 * 14:
		player.vitality.revive()
		player.posture.restore()
		player.balance.restore()
		bot.stamina = bot.max_stamina
		await physics_frame
		if turned[0] > 0:
			break
	check(turned[0] > 0, "Encadena vueltas con el montante")
	# Agarra a quien se cubre.
	await open(W.FISTS)
	only(&"")
	brain.level.grab = 1.0
	brain.level.guard = 0.0
	await face_off(1.4)
	player.movement_input.set_held(&"block-aim", true)
	var grabbed := [false]
	for i in 60 * 12:
		bot.stamina = bot.max_stamina
		player.stamina = player.max_stamina
		player.posture.restore()
		player.balance.restore()
		await physics_frame
		grabbed[0] = grabbed[0] or bot._takedown.grabbing
		if grabbed[0] and player.is_knocked_down:
			break
	check(grabbed[0], "Agarra desde la guardia a quien se cubre")
	# Empuja a quien se le pega cuando no le toca atacar.
	await open(W.FISTS)
	only(&"")
	brain.level.shove = 1.0
	brain.level.attackers = 0
	var shoved := [false]
	bot._melee.strike_started.connect(func(_a = null, _b = null, _c = null, _d = null) -> void:
		shoved[0] = shoved[0] or bot._melee.strike.kind == Strikes.Kind.SHOVE)
	await face_off(1.0)
	for i in 60 * 8:
		var gap: Vector3 = bot.global_position - player.global_position
		if gap.length() > 1.0:
			player.global_position = bot.global_position - gap.normalized() * 0.95
		await physics_frame
		if shoved[0]:
			break
	check(shoved[0], "Empuja a quien se le pega")


func _stealth() -> void:
	await open(W.FISTS)
	only(&"")
	brain.level.sneak = 1.0
	await face_off(6.0, true)
	var crouched := [false]
	var held := await until(func() -> bool:
		crouched[0] = crouched[0] or bot.is_crouching
		return bot._takedown.victim == player, 9.0)
	check(crouched[0], "Se agacha para acercarse por la espalda")
	check(held, "Y lo agarra del cuello")
	check(await until(func() -> bool: return not player.vitality.is_conscious(), 4.0), "Si nadie lo impide, lo mata")
	await until(func() -> bool: return not bot.is_in_takedown, 2.0)
	# Si se gira, vuelve a pelear de frente.
	await face_off(4.0, true)
	await until(func() -> bool: return bot.is_crouching, 2.0)
	player.rotation.y = PI / 2.0
	check(await until(func() -> bool: return not bot.is_crouching and not brain.input.is_held(&"crouch"), 1.5), "Descubierto, se endereza")
