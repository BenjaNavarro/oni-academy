extends SceneTree
## godot --headless --fixed-fps 60 --script tools/test_momentum.gd
## Golpes lanzados: atacar en plena esquiva, en Súper dash y en bunny hop. Salen en el acto,
## se llevan el impulso, pegan más cuanto más rápido se va y después hay que frenar.

const PlayerScene = preload("res://scenes/player.tscn")
const Keys = preload("res://scripts/bots/bot_input.gd")
const Powers = preload("res://scripts/player/abilities/ability_catalog.gd")
const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")
const WAYS := {&"move_left": Vector2.LEFT, &"move_right": Vector2.RIGHT, &"move_forward": Vector2.UP, &"move_back": Vector2.DOWN}
const Strike = preload("res://scripts/player/melee/melee_strike.gd")

var failures := 0
var checks := 0
var stage: Node3D
var player
var other
var strikes := []
var hits := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _dodge_strikes()
	await _whiff()
	await _super_dash()
	await _hops()
	stage.free()
	await process_frame
	print("Golpes lanzados. Comprobaciones: ", checks, ". Fallos: ", failures)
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


func spawn(at: Vector3, yaw := 0.0) -> CharacterBody3D:
	var body: CharacterBody3D = PlayerScene.instantiate()
	var keys := Keys.new()
	body.add_child(keys)
	body.movement_input = keys
	body.scale = Vector3.ONE
	body.position = at
	body.rotation.y = yaw
	stage.add_child(body)
	return body


## Un suelo vacío y, si `gap` > 0, un rival a esa distancia, de cara al jugador.
func open(gap := 0.0, weapon: StringName = &"unarmed") -> void:
	if stage:
		stage.free()
	stage = Node3D.new()
	var ground := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(90, 1, 90)
	collider.shape = shape
	ground.add_child(collider)
	ground.position.y = -0.5
	stage.add_child(ground)
	root.add_child(stage)
	player = spawn(Vector3.ZERO)
	other = spawn(Vector3(0, 0, -gap), PI) if gap > 0.0 else null
	strikes.clear()
	hits.clear()
	player._melee.strike_started.connect(func(kind: int, cut: int) -> void:
		strikes.append({"kind": kind, "cut": cut, "charge": player._melee.charging, "speed": player.get_horizontal_speed(), "dashing": player.is_dashing}))
	player._melee.hit_landed.connect(func(who: Node3D, result: int) -> void:
		if who == other:
			hits.append({"result": result, "speed": player.get_horizontal_speed()}))
	await frames(8)
	if weapon != &"unarmed":
		player.inventory.add(weapon)
		player._weapons.select(weapon, true)
		await until(func() -> bool: return player._weapons.equipped == weapon and not player._weapons.switching, 1.5)


## Esquiva hacia `keys` y, `after` pasos después, golpea.
func dodge_and(keys: Array, action: StringName, after := 4) -> void:
	var input = player.movement_input
	for key: StringName in keys:
		if WAYS.has(key):
			input.move = WAYS[key]
		else:
			input.set_held(key, true)
	await frames(2)
	input.tap(&"jump")
	await until(func() -> bool: return player.is_dodging, 0.4)
	await frames(after)
	input.tap(action)
	await frames(2)
	input.move = Vector2.ZERO
	for key: StringName in keys:
		input.set_held(key, false)


func _dodge_strikes() -> void:
	for weapon: StringName in [&"unarmed", &"baton", &"staff", &"knife", &"katana", &"hammer"]:
		await open(0.0, weapon)
		await dodge_and([&"move_left"], &"attack")
		check(strikes.size() == 1 and strikes[0].charge and strikes[0].dashing, "%s: el golpe sale en plena esquiva" % weapon)
		if strikes.size() == 1:
			check(Catalog.travel_sign(strikes[0].cut) == -1, "%s: y barre hacia donde va" % weapon)
		check(player.position.x < -0.3, "%s: sin cortar la esquiva" % weapon)
		check(await until(func() -> bool: return not player._melee.strike.is_busy(), 3.0), "%s: el golpe termina" % weapon)
		check(player.get_horizontal_speed() < 1.0, "%s: y acaba plantado" % weapon)
	# El paso en guardia sigue esperando: es defensa, no impulso.
	await open()
	player.movement_input.set_held(&"block-aim", true)
	await dodge_and([&"move_left"], &"kick")
	check(strikes.is_empty() or not strikes[0].charge, "Desde la guardia no hay golpe lanzado")
	player.movement_input.set_held(&"block-aim", false)

	# De frente alcanza a quien no llegaría quieto, y le pega más que el mismo golpe parado.
	await open(1.5, &"baton")
	var still := await _damage_of(func() -> void:
		player.global_position.z = -0.4
		await frames(2)
		player.movement_input.tap(&"attack"))
	await open(3.4, &"baton")
	var flying := await _damage_of(func() -> void: await dodge_and([&"sprint", &"move_forward"], &"attack", 3))
	check(hits.size() == 1, "La esquiva al frente llega a 3,4 m")
	check(flying > still * 1.15, "Y pega más que parado: %.1f y %.1f" % [flying, still])
	check(not player.is_stumbling and not player.is_knocked_down, "Quien golpea no choca con el otro")
	if not hits.is_empty():
		check(player.global_position.distance_to(other.global_position) > 0.5, "Se queda delante, no dentro")


func _damage_of(act: Callable) -> float:
	var life: float = other.vitality.available()
	await act.call()
	await until(func() -> bool: return not hits.is_empty(), 1.5)
	await frames(20)
	return life - other.vitality.available()


## Fallarlo deja vendido: frena y no se enlaza hasta casi el final.
func _whiff() -> void:
	await open(0.0, &"baton")
	await dodge_and([&"sprint", &"move_forward"], &"attack", 3)
	check(await until(func() -> bool: return player._melee.braking, 1.0), "Al acabar el arco frena")
	var from: float = player.get_horizontal_speed()
	check(from > 3.0, "Llega a la frenada con impulso: %.1f" % from)
	player.movement_input.tap(&"attack")
	await frames(6)
	check(player._melee_pose.skid > 0.4 and player.get_horizontal_speed() < from, "Se ve la frenada")
	check(strikes.size() == 1, "Fallando, el siguiente golpe espera")
	check(await until(func() -> bool: return strikes.size() == 2, 1.5), "Pero no se pierde")
	check(await until(func() -> bool: return player._melee_pose.skid == 0.0, 1.0), "Y vuelve a su postura")


func _super_dash() -> void:
	await open(8.0, &"katana")
	player.abilities.set_rank(Powers.SUPER_DASH, 3)
	player._off_hand.choose(Powers.SUPER_DASH)
	player.movement_input.set_held(&"function", true)
	await frames(30)
	player.movement_input.set_held(&"function", false)
	await until(func() -> bool: return player.abilities.dash.active, 0.3)
	await frames(2)
	player.movement_input.tap(&"attack")
	await frames(2)
	check(strikes.size() == 1 and strikes[0].charge, "También sale en Súper dash")
	check(await until(func() -> bool: return not hits.is_empty(), 0.8), "Y alcanza al que está en su camino")
	check(not player.abilities.dash.active and player.get_horizontal_speed() < 14.0, "Al dar se planta")
	check(other.is_stumbling or other.is_knocked_down or other._melee.stagger_left > 0.0, "Al otro lo descoloca")


func _hops() -> void:
	await open(0.0, &"baton")
	var input = player.movement_input
	player.bhop_chain_count = 2
	player.bhop_speed_bonus = 3.0
	player._bhop._jedi_bound_started = true
	input.set_held(&"sprint", true)
	input.move = Vector2.UP
	player.global_position.y = 0.6
	player.velocity = Vector3(0, 2.5, -10.0)
	await frames(2)
	check(player.is_bunny_hopping(), "En plena cadena de bunny hop")
	input.tap(&"attack")
	await frames(2)
	check(strikes.size() == 1 and strikes[0].charge and player._melee.strike.tech.aerial, "El golpe aéreo se lleva el impulso")
	input.release_all()
	check(await until(func() -> bool: return player.is_on_floor(), 1.5), "Cae")
	var landing: float = player.get_horizontal_speed()
	await frames(14)
	check(player.get_horizontal_speed() < landing - 2.0, "Y frena al caer: %.1f a %.1f" % [landing, player.get_horizontal_speed()])
