extends SceneTree
## godot --headless --fixed-fps 60 --script tools/test_teams.gd [-- seccion ...]
## Los modos por equipos: bandos, tropa y capitán, las órdenes de la escuadra, lo que
## aprende un bot de sus rivales, las banderas y partidas enteras entre bots.
## Secciones: menu, bandos, ordenes, memoria, bandera, partida, captura.

const Rules = preload("res://scripts/arena/arena_rules.gd")
const Teams = preload("res://scripts/arena/teams.gd")
const Squad = preload("res://scripts/arena/squad.gd")
const Memory = preload("res://scripts/bots/bot_memory.gd")
const TeamBrain = preload("res://scripts/arena/team_brain.gd")
const SoldierBrain = preload("res://scripts/arena/soldier_brain.gd")
const Keys = preload("res://scripts/bots/bot_input.gd")
const Task = Squad.Task

var failures := 0
var checks := 0
var arena
var player
var teams


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(int(OS.get_environment("BOT_SEED")) if OS.has_environment("BOT_SEED") else 11)
	Rules.path = "user://teams_test_%d.cfg" % OS.get_process_id()
	var only := OS.get_cmdline_user_args()
	for section in [["menu", _menu], ["bandos", _sides], ["ordenes", _orders], ["memoria", _memory], ["bandera", _flag], ["partida", _match], ["captura", _raid]]:
		if only.is_empty() or section[0] in only:
			await section[1].call()
	if arena:
		arena.free()
	if FileAccess.file_exists(Rules.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Rules.path))
	await process_frame
	print("Equipos. Comprobaciones: ", checks, ". Fallos: ", failures)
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


func open(mode: int, changes := {}, quiet := true) -> void:
	if arena:
		arena.free()
	Rules.current = Rules.MODE_DEFAULTS[mode].duplicate()
	Rules.current.merge(changes, true)
	arena = load(Rules.scene()).instantiate()
	player = arena.get_node("Player")
	var keys := Keys.new()
	player.add_child(keys)
	player.movement_input = keys
	root.add_child(arena)
	teams = arena.teams
	check(await until(func() -> bool: return arena.is_ready, 5.0), "La malla queda lista")
	await frames(3)
	if quiet:
		for brain in arena.brains:
			brain.process_mode = Node.PROCESS_MODE_DISABLED
			brain.input.release_all()


func kill(body: CharacterBody3D, by: CharacterBody3D = null) -> void:
	if by:
		arena._note_hit(body, by)
	body.take_damage(0.0, 1000.0)
	await frames(3)


func place(body: CharacterBody3D, at: Vector3) -> void:
	body.global_position = at + Vector3.UP * 0.05
	body.velocity = Vector3.ZERO
	await frames(2)


# =============================================================================

func _menu() -> void:
	for mode in [Rules.Mode.TEAMS, Rules.Mode.FLAG]:
		Rules.use_mode(mode)
		check(Rules.current == Rules.MODE_DEFAULTS[mode] and Rules.preset() == 0, "El modo %d tiene sus propias reglas" % mode)
		check(Rules.applies(&"size") and Rules.applies(&"command") and not Rules.applies(&"bots") and not Rules.applies(&"free_for_all"),
			"Se elige el tamaño del equipo, no cuántos bots")
		check(Rules.applies(&"captures") == (mode == Rules.Mode.FLAG) and Rules.applies(&"frags") == (mode == Rules.Mode.TEAMS), "Y su propia meta")
		for i in Rules.presets().size():
			check(Rules.preset() == i, "Combinación %d" % i)
			Rules.step_preset(1)


func _sides() -> void:
	for place_id in Rules.SCENES:
		await open(Rules.Mode.TEAMS, {&"place": place_id, &"size": 4})
		var apart: float = teams.bases[0].distance_to(teams.bases[1])
		check(apart > 15.0, "Las bases quedan lejos en el mapa %s (%.0f m)" % [place_id, apart])
		check(not arena.find_path(teams.bases[0], teams.bases[1]).is_empty(), "Y hay camino entre ellas")
		for body in arena.fighters:
			var own: Vector3 = teams.bases[teams.side(body)]
			var other: Vector3 = teams.bases[1 - teams.side(body)]
			check(body.global_position.distance_to(own) < body.global_position.distance_to(other), "%s empieza en su mitad" % body.name)
	await open(Rules.Mode.TEAMS, {&"size": 3})
	check(arena.fighters.size() == 6 and teams.members(0).size() == 3 and teams.members(1).size() == 3, "Tres contra tres")
	check(teams.side(player) == 0, "Tú vas con el azul")
	var kinds := {}
	for brain in arena.brains:
		kinds[brain.get_script()] = kinds.get(brain.get_script(), 0) + 1
	check(kinds.get(TeamBrain) == 2 and kinds.get(SoldierBrain) == 3, "Un bot por equipo y los demás, tropa")
	for brain in arena.brains:
		if brain is SoldierBrain:
			check(brain.level.learn == 0.0 and brain.level.power == 0.0, "La tropa ni aprende ni usa poderes")
			check(brain.body._weapons.equipped != &"unarmed", "Pero viene armada (%s)" % brain.label)
			check(arena.progress.total(brain.body) == 0, "Y sin mejoras")
	var mate: CharacterBody3D = teams.members(0)[1]
	var foes: Array[CharacterBody3D] = teams.members(1)
	check(not arena.are_rivals(player, mate) and arena.are_rivals(player, foes[0]) and not arena.are_rivals(foes[0], foes[1]), "Los del mismo equipo no son rivales")
	await kill(foes[0], player)
	await kill(foes[1], mate)
	check(arena.tally(player) == 2 and arena.tally(mate) == 2 and arena.tally(foes[2]) == 0, "Los derribos se suman por equipo")
	await kill(mate, player)
	check(arena.tally(player) == 2, "Tumbar a un compañero no puntúa")
	check(await until(func() -> bool: return foes[0].vitality.is_conscious() and mate.vitality.is_conscious(), 12.0), "Reaparecen")
	check(foes[0].global_position.distance_to(teams.bases[1]) < foes[0].global_position.distance_to(teams.bases[0]), "En su mitad")
	var troop: CharacterBody3D = teams.members(1)[1]
	check(await until(func() -> bool: return troop.vitality.is_conscious(), 12.0) and troop._weapons.equipped != &"unarmed", "La tropa vuelve con su equipo")
	await open(Rules.Mode.TEAMS, {&"size": 3, &"command": false})
	check(arena.brains.all(func(brain) -> bool: return brain is TeamBrain and not brain is SoldierBrain), "Sin tropa, todos son bots")


func _orders() -> void:
	await open(Rules.Mode.TEAMS, {&"size": 4, &"difficulty": 2})
	var squad = teams.squads[1]
	check(squad.members.size() == 4 and squad.captain == arena.brains[3], "El rojo tiene su capitán y tres de tropa")
	check(teams.squads[0].members.size() == 3, "En el tuyo, tú aparte")
	await frames(40)
	check(squad.members.all(func(brain) -> bool: return squad.order_for(brain).task == Task.ADVANCE or squad.plan == Squad.Plan.HOLD), "Todos tienen orden")
	# Uno de los suyos te ve: lo sabe toda la escuadra.
	squad.plan = Squad.Plan.TOGETHER
	squad._plan_left = 60.0
	var scout = squad.members[1]
	scout.target = player
	scout.can_see_target = true
	await frames(40)
	scout.can_see_target = false
	check(squad.members.all(func(brain) -> bool: return squad.order_for(brain).foe == player), "Lo que ve uno lo saben todos")
	squad.plan = Squad.Plan.HOLD
	await frames(40)
	check(squad.members.all(func(brain) -> bool: return squad.order_for(brain).task == Task.HOLD), "Aguantar deja a todos en su mitad")
	# Sin capitán, no hay órdenes nuevas.
	await kill(squad.captain.body, player)
	check(not squad.is_led(), "Sin capitán no hay quien mande")
	squad.plan = Squad.Plan.TOGETHER
	await frames(40)
	check(squad.members.all(func(brain) -> bool: return squad.order_for(brain).task == Task.HOLD), "La tropa sigue con la última orden")
	check(await until(squad.is_led, 12.0), "El capitán vuelve")
	await frames(40)
	check(squad.order_for(squad.members[1]).task != Task.NONE, "Y vuelve a mandar")
	# Aprende qué plan le funciona.
	var chosen := {}
	squad.worth = {Squad.Plan.TOGETHER: -3.0, Squad.Plan.PINCER: 3.0, Squad.Plan.HOLD: -2.0}
	for i in 200:
		var plan: int = squad._best_plan()
		chosen[plan] = chosen.get(plan, 0) + 1
	check(chosen.get(Squad.Plan.PINCER, 0) > 150, "Repite el plan que le rinde (%s)" % chosen)
	squad.captain.level = squad.captain.level.duplicate()
	squad.captain.level.learn = 0.0
	chosen.clear()
	for i in 300:
		var plan: int = squad._best_plan()
		chosen[plan] = chosen.get(plan, 0) + 1
	check(chosen.get(Squad.Plan.PINCER, 0) < 150, "Uno que no aprende, no")


func _memory() -> void:
	var memory := Memory.new()
	var foe := Node.new()
	var first := memory.see_strike(foe, 1, 0)
	for i in 10:
		memory.see_strike(foe, 1, 0)
	var same := memory.see_strike(foe, 1, 0)
	var other := memory.see_strike(foe, 2, 0)
	check(first == 0.0 and same > 0.25 and other == 0.0, "Se espera el golpe que siempre repite (%.2f), no uno nuevo (%.2f)" % [same, other])
	var varied := Node.new()
	var guessed := 0.0
	for i in 40:
		guessed = maxf(guessed, memory.see_strike(varied, i % 3, 0))
	varied.free()
	check(guessed == 0.0, "Y a quien varía no le adivina nada (%.2f)" % guessed)
	for i in 60:
		memory.see_guard(foe, true)
	check(memory.about(foe).guards > 0.8, "Se da cuenta de quién vive cubierto")
	for i in 3:
		memory.add_result(foe, false)
	check(memory.trouble(foe) == 1.0, "Y de quién lo tumba siempre")
	for i in 3:
		memory.add_result(foe, true)
	check(memory.trouble(foe) == 0.0, "Hasta que le da la vuelta")
	foe.free()
	await open(Rules.Mode.TEAMS, {&"size": 2})
	var brain = arena.brains[1]
	await kill(brain.body, player)
	check(brain.memory.about(player).losses == 1, "Recuerda quién lo tumbó")
	check(await until(func() -> bool: return brain.body.vitality.is_conscious(), 12.0), "Reaparece")
	check(brain.memory.about(player).losses == 1, "Y no se le olvida al volver")
	arena.restart()
	check(brain.memory.about(player).losses == 0, "Otra partida, de cero")


func _flag() -> void:
	await open(Rules.Mode.FLAG, {&"size": 3, &"captures": 2, &"command": true})
	var flags = arena.flags
	var thief: CharacterBody3D = teams.members(1)[0]
	var mate: CharacterBody3D = teams.members(0)[1]
	var home: Vector3 = teams.bases[0]
	var away: Vector3 = teams.bases[1]
	check(flags.is_home(0) and flags.is_home(1), "Las dos en su sitio")
	await place(player, home)
	check(flags.carriers[0] == null, "La tuya no la coges estando en su sitio")
	await place(player, away)
	check(flags.carriers[1] == player and flags.carried_by(player) == 1, "Tocar la suya la roba")
	check(flags.place_of(1).distance_to(player.global_position) < 0.1, "Y va contigo")
	await frames(35)
	check(teams.squads[1].order_for(arena.brains[2]).task == Task.CHASE, "Los suyos salen a por ti")
	check(teams.squads[0].order_for(arena.brains[0]).task == Task.ESCORT, "Los tuyos te cubren")
	# Con la tuya robada no puntúas.
	await place(thief, home)
	check(flags.carriers[0] == thief, "El rival roba la tuya")
	await place(thief, home + (away - home) * 0.4 + Vector3.UP * 0.2)
	await place(player, home)
	check(flags.captures[0] == 0 and flags.carriers[1] == player, "Sin la tuya en casa no se puntúa")
	await kill(thief, mate)
	check(flags.carriers[0] == null and not flags.is_home(0) or flags.is_home(0), "Al caer la suelta")
	if not flags.is_home(0):
		await place(mate, flags.place_of(0))
	check(flags.is_home(0), "Un compañero la devuelve")
	await place(player, home)
	check(flags.captures[0] == 1 and flags.is_home(1), "Y ahora sí puntúas")
	check(arena.score_of(player) >= 2, "Capturar da puntos para mejoras")
	# Suelta, vuelve sola.
	await place(player, away)
	check(flags.carriers[1] == player, "Otra vez")
	await place(player, home.lerp(away, 0.5) + Vector3.UP * 0.2)
	player.knock_down(Vector3.ZERO)
	await frames(3)
	check(flags.carriers[1] == null, "Derribarte te la quita")
	# Que nadie la toque por el camino.
	for body: CharacterBody3D in teams.members(1):
		await place(body, away + Vector3(0, 0.2, 0))
	await place(mate, home)
	await place(player, home)
	if not flags.is_home(1):
		check(await until(func() -> bool: return flags.is_home(1), flags.RETURN_TIME + 1.0), "Sola, vuelve al cabo de un rato")
	check(await until(func() -> bool: return not player.is_knocked_down, 8.0), "Te levantas")
	await place(player, away)
	await place(player, home)
	check(flags.captures[0] == 2 and arena.winner == player, "A la segunda, partida")
	arena.restart()
	check(flags.captures[0] + flags.captures[1] == 0 and flags.is_home(0) and flags.is_home(1), "Y otra empieza de cero")


## Los dos equipos solos: que peleen, que se mezclen y que nadie se quede parado.
func _match() -> void:
	await open(Rules.Mode.TEAMS, {&"size": 4, &"frags": 99}, false)
	player.add_child(_absent())
	var travelled := {}
	var last := {}
	for i in 60 * 50:
		await physics_frame
		if i % 30 == 0:
			for brain in arena.brains:
				var at: Vector3 = brain.body.global_position
				travelled[brain] = travelled.get(brain, 0.0) + minf(at.distance_to(last.get(brain, at)), 6.0)
				last[brain] = at
	var total := 0
	for body in arena.fighters:
		total += arena.knockouts[body]
	print("  derribos: %d, azul %d, rojo %d, planes %s / %s" % [total, arena.tally(player), arena.tally(teams.members(1)[0]), teams.squads[0].worth, teams.squads[1].worth])
	check(total >= 4, "Los equipos se pelean (%d derribos)" % total)
	for brain in arena.brains:
		check(travelled[brain] > 25.0, "%s se mueve (%.0f m)" % [brain.label, travelled[brain]])


func _raid() -> void:
	await open(Rules.Mode.FLAG, {&"size": 4, &"captures": 7}, false)
	player.add_child(_absent())
	var taken := 0
	# Lo más que ha avanzado una bandera robada hacia la base de quien la lleva (m).
	var carried := 0.0
	var was := [null, null]
	for i in 60 * 120:
		await physics_frame
		if taken >= 2 and carried > 25.0:
			break
		for side in 2:
			if arena.flags.carriers[side] and was[side] == null:
				taken += 1
			was[side] = arena.flags.carriers[side]
			if was[side]:
				carried = maxf(carried, was[side].global_position.distance_to(teams.bases[side]))
	print("  robos: %d, capturas: %s, la más lejos a %.0f m" % [taken, arena.flags.captures, carried])
	check(taken >= 2, "Los bots van a por las banderas (%d robos)" % taken)
	check(carried > 25.0, "Y se la llevan hacia su base (%.0f m)" % carried)


func _absent() -> Node:
	return Node.new()
