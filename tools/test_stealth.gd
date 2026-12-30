extends SceneTree
## godot --headless --fixed-fps 60 --script tools/test_stealth.gd [-- seccion ...]
## Sigilo: cuánto se oye a cada uno, cuánto tardan en reconocerlo, distraer lanzando algo y
## la mejora. Secciones: ruido, vista, oido, distraer, mejora.

const Rules = preload("res://scripts/arena/arena_rules.gd")
const Keys = preload("res://scripts/bots/bot_input.gd")
const Items = preload("res://scripts/inventory/item_pickup.gd")
const Catalog = preload("res://scripts/progression/progression_catalog.gd")

var failures := 0
var checks := 0
var arena
var player
var keys
var brain
var bot


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(11)
	var only := OS.get_cmdline_user_args()
	for section in [["ruido", _noise], ["vista", _sight], ["oido", _hearing], ["distraer", _distraction], ["mejora", _upgrade]]:
		if only.is_empty() or section[0] in only:
			await section[1].call()
	if arena:
		arena.free()
	await process_frame
	print("Sigilo. Comprobaciones: ", checks, ". Fallos: ", failures)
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


## El patio con un solo bot, que no se mueve de su sitio.
func open() -> void:
	if arena:
		arena.free()
	Rules.current = Rules.DEFAULTS.duplicate()
	Rules.current.merge({&"bots": 1, &"weapons": Rules.Weapons.FISTS, &"powers": false, &"progression": false, &"difficulty": 1}, true)
	arena = load(Rules.scene()).instantiate()
	player = arena.get_node("Player")
	keys = Keys.new()
	player.add_child(keys)
	player.movement_input = keys
	root.add_child(arena)
	check(await until(func() -> bool: return arena.is_ready, 5.0), "La malla queda lista")
	brain = arena.brains[0]
	bot = brain.body
	await frames(3)


## El bot mira hacia -Z y tú estás a `distance` en esa dirección (negativa, a su espalda).
func stand(distance: float, freeze := true) -> void:
	keys.release_all()
	keys.move = Vector2.ZERO
	brain.reset()
	brain._enter(0)
	brain._awareness = 0.0
	brain._glimpse = null
	brain.process_mode = Node.PROCESS_MODE_DISABLED if freeze else Node.PROCESS_MODE_INHERIT
	brain.input.release_all()
	bot.global_position = _clear_spot()
	bot.velocity = Vector3.ZERO
	bot.rotation.y = 0.0
	player.global_position = bot.global_position + Vector3(0, 0, -distance)
	player.velocity = Vector3.ZERO
	player.rotation.y = 0.0
	await frames(30)


## Un pasillo despejado de lado a lado del patio.
func _clear_spot() -> Vector3:
	for x in range(-14, 15, 2):
		var from := Vector3(x, 1.0, 13.0)
		if arena.clear_view(from, from + Vector3(0, 0, -26)) and arena.clear_view(from + Vector3(0.7, 0, 0), from + Vector3(0.7, 0, -26)) \
				and arena.clear_view(from - Vector3(0.7, 0, 0), from + Vector3(-0.7, 0, -26)):
			return Vector3(x, 0.05, 0.0)
	return Vector3.ZERO


# =============================================================================

func _noise() -> void:
	await open()
	await stand(6.0)
	check(player.noise.radius == 0.0, "Quieto no se te oye")
	var loud := {}
	for way in ["andar", "correr", "agachado"]:
		await stand(6.0)
		keys.set_held(&"crouch", way == "agachado")
		keys.set_held(&"sprint", way == "correr")
		await frames(20)
		keys.move = Vector2(0, -1)
		await frames(60)
		loud[way] = player.noise.radius
	print("  ", loud)
	check(loud["agachado"] == 0.0 and loud["andar"] > 2.0 and loud["correr"] > loud["andar"] * 1.5, "Agachado, nada; andando, poco; corriendo, mucho")


func _time_to_notice(distance: float, low: bool) -> float:
	await stand(distance)
	keys.set_held(&"crouch", low)
	await frames(40)
	brain.process_mode = Node.PROCESS_MODE_INHERIT
	for i in 60 * 12:
		await physics_frame
		if brain.state == 2:
			return i / 60.0
	return INF


func _sight() -> void:
	await open()
	var standing: float = await _time_to_notice(9.0, false)
	var low: float = await _time_to_notice(9.0, true)
	var near: float = await _time_to_notice(3.5, false)
	print("  de pie %.2f s, agachado %.2f s, cerca %.2f s" % [standing, low, near])
	check(near < standing and standing < 2.0, "De pie te reconoce enseguida")
	check(low > standing * 1.8 and low < 8.0, "Agachado tarda más, pero acaba por verte")
	await stand(9.0)
	keys.set_held(&"crouch", true)
	brain.process_mode = Node.PROCESS_MODE_INHERIT
	check(await until(func() -> bool: return brain.suspicion_of(player) > 0.55, 6.0), "Primero sospecha")
	player.global_position = bot.global_position + Vector3(0, 0, 9.0)
	check(await until(func() -> bool: return brain.state == 1, 1.0), "Si te pierde a medias, va a mirar")


func _hearing() -> void:
	await open()
	await stand(-7.0, false)
	keys.set_held(&"crouch", true)
	await frames(20)
	bot.rotation.y = 0.0
	brain.process_mode = Node.PROCESS_MODE_DISABLED
	brain._enter(0)
	brain.process_mode = Node.PROCESS_MODE_INHERIT
	check(brain._hears(player.global_position, player.noise.radius) == false, "Agachado por la espalda no te oye")
	await stand(-7.0)
	keys.set_held(&"sprint", true)
	keys.move = Vector2(1, 0)
	await frames(30)
	check(brain._hears(player.global_position, player.noise.radius), "Corriendo, sí")
	brain.process_mode = Node.PROCESS_MODE_INHERIT
	check(await until(func() -> bool: return brain.state != 0, 1.0), "Y va a por el ruido")


func _distraction() -> void:
	await open()
	await stand(-8.0)
	keys.set_held(&"crouch", true)
	await frames(20)
	var item: RigidBody3D = Items.create(&"baton")
	arena.add_child(item)
	item.global_position = bot.global_position + Vector3(3.0, 2.5, -6.0)
	item.linear_velocity = Vector3(0, -4, 0)
	player.noise.follow(item)
	brain.process_mode = Node.PROCESS_MODE_INHERIT
	check(await until(func() -> bool: return brain.state == 1, 2.0), "Oye caer lo que lanzaste")
	check(brain._last_seen.distance_to(item.global_position) < 2.5, "Y va adonde cayó (a %.1f m), no hacia ti" % brain._last_seen.distance_to(item.global_position))


func _upgrade() -> void:
	await open()
	check(&"sigilo" in Catalog.useful(false, false), "Se puede mejorar")
	await stand(9.0)
	keys.move = Vector2(0, -1)
	await frames(60)
	var before: float = player.noise.radius
	player.stats.set_level(&"sigilo", 50.0)
	await frames(2)
	check(player.noise.radius < before * 0.7, "Con la mejora se te oye menos (%.1f -> %.1f m)" % [before, player.noise.radius])
	check(player.stats.notice_factor() < 0.8, "Y tardan más en reconocerte")
	check(Catalog.effect(&"sigilo", 5).contains("36 %"), Catalog.effect(&"sigilo", 5))
