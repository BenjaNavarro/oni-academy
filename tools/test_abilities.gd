extends SceneTree
## godot --headless --fixed-fps 60 --script tools/test_abilities.gd
## Habilidades: la rueda y F, relámpago, truco mental, invisibilidad, empuje y telequinesis. Con
## el nombre de una sección (caidas, movimiento, teclas, cura, aura, rayo, truco, invisible, bots, empuje, esquivas,
## telequinesis, reflejo, barrera, dash) solo se ejecuta esa: godot ... --script tools/test_abilities.gd -- empuje

const PlayerScene = preload("res://scenes/player.tscn")
const Melee = preload("res://scenes/bot_arena.tscn")
const Guns = preload("res://scenes/gun_arena.tscn")
const Keys = preload("res://scripts/bots/bot_input.gd")
const Brain = preload("res://scripts/bots/bot_brain.gd")
const Catalog = preload("res://scripts/player/abilities/ability_catalog.gd")
const Controller = preload("res://scripts/player/abilities/ability_controller.gd")
const HandAura = preload("res://scripts/player/abilities/hand_aura.gd")
const OffHand = preload("res://scripts/player/off_hand.gd")
const Refusal = Controller.Refusal
const Strikes = preload("res://scripts/player/melee/melee_catalog.gd")
const Guard = preload("res://scripts/player/melee/melee_guard.gd")

var failures := 0
var checks := 0
var stage: Node3D
var arena
var player
var refusals: Array[int] = []
## A quién dio lo último que lanzó el jugador.
var landed: Array = []
var pushed: Array = []
## Empujones sin apoyar los pies y sin estar esquivando.
var flying_pushes := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(int(OS.get_environment("BOT_SEED")) if OS.has_environment("BOT_SEED") else 11)
	var sections := {"caidas": _super_jump_landings, "movimiento": _movement, "teclas": _keys, "cura": _heal, "aura": _hand_aura, "rayo": _lightning, "truco": _mind_trick, "invisible": _invisibility,
		"bots": _against_bots, "empuje": _shove, "esquivas": _dashes, "telequinesis": _telekinesis, "reflejo": _reflex, "barrera": _force_shield, "dash": _super_dash}
	var chosen := OS.get_cmdline_user_args()
	for section in sections:
		if chosen.is_empty() or section in chosen:
			await sections[section].call()
	clear()
	await process_frame
	print("Habilidades. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func near(value: float, expected: float, margin: float, message: String) -> void:
	check(absf(value - expected) <= margin, "%s: %.3f (se esperaba %.3f ± %.3f)" % [message, value, expected, margin])


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func until(condition: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func clear() -> void:
	if stage:
		stage.free()
	stage = null
	if arena:
		arena.free()
	arena = null


## Un suelo vacío con el jugador en el centro, mirando a -Z.
func open_floor() -> void:
	clear()
	stage = Node3D.new()
	box(Vector3(0, -0.5, 0), Vector3(90, 1, 90))
	root.add_child(stage)
	player = spawn(Vector3.ZERO)
	listen()
	await frames(8)


func open_arena(scene: PackedScene, count: int) -> void:
	clear()
	arena = scene.instantiate()
	arena.bot_count = count
	player = arena.get_node("Player")
	var keys := Keys.new()
	player.add_child(keys)
	player.movement_input = keys
	root.add_child(arena)
	listen()
	check(await until(func() -> bool: return arena.is_ready, 3.0), "La malla de navegación queda lista")


func listen() -> void:
	refusals.clear()
	landed.clear()
	pushed.clear()
	flying_pushes = 0
	player.abilities.refused.connect(func(why: int) -> void: refusals.append(why))
	player._weapons.shot_landed.connect(func(who: Node3D) -> void: landed.append(who))
	player.abilities.shove.pushed.connect(func(who: CharacterBody3D) -> void:
		pushed.append(who)
		if not player.is_on_floor() and not player.is_dashing:
			flying_pushes += 1)


func box(at: Vector3, size: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	wall.add_child(collider)
	wall.position = at
	stage.add_child(wall)
	return wall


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


## Lleva el centro de la cámara al pecho del otro o, sin vida, a donde quedó su cuerpo.
func aim_at(other: CharacterBody3D, turns := 40) -> void:
	for i in turns:
		var camera: Camera3D = player.player_camera
		var point: Vector3 = player.Telekinesis.mark_point(other) if other.vitality.is_dead() else Controller.chest_of(other)
		var toward := camera.global_position.direction_to(point)
		var view := -camera.global_basis.z.normalized()
		player.rotate_y(wrapf(atan2(-toward.x, -toward.z) - atan2(-view.x, -view.z), -PI, PI) * 0.5)
		player.camera_mount.rotation.x += (asin(toward.y) - asin(view.y)) * 0.5
		await physics_frame


## Elige una habilidad en la mano secundaria, con la concentración llena, y pulsa F.
func cast(id: StringName) -> void:
	player._off_hand.choose(id)
	player.concentration = player.max_concentration
	player.movement_input.tap(&"function")
	await frames(2)


## Le da ese nivel y la deja elegida.
func learn(id: StringName, rank: int) -> void:
	player.abilities.set_rank(id, rank)
	player._off_hand.choose(id)


## Mallas del cuerpo con el material del contorno.
func ghostly(body: Node3D) -> int:
	return body.find_children("*", "MeshInstance3D", true, false).filter(func(mesh: MeshInstance3D) -> bool:
		return mesh.material_override is ShaderMaterial and "rim" in mesh.material_override.shader.code).size()


# =============================================================================
# TECLAS
# =============================================================================

## Mismo impulso, distintas alturas de llegada y umbrales de daño.
func _super_jump_landings() -> void:
	for trial in [[0.0, 10.0], [4.0, 10.0], [16.0, 10.0], [0.0, 7.0]]:
		var drop: float = trial[0]
		await open_floor()
		player.abilities.set_rank(Catalog.SUPER_JUMP, 3)
		player.fall_trauma_min_speed = trial[1]
		var support: StaticBody3D
		if drop > 0.0:
			support = box(Vector3(0, drop - 0.25, 0), Vector3(4, 0.5, 4))
			player.position.y = drop
			await frames(6)
		player.movement_input.set_held(&"jump", true)
		await frames(80)
		player.movement_input.set_held(&"jump", false)
		await frames(1)
		near(player.velocity.y, 8.0, 0.01, "Supersalto al máximo")
		if drop > 0.0:
			support.queue_free()
		check(await until(func() -> bool: return player.is_on_floor(), 4.0), "Vuelve al suelo")
		var speed: float = player.last_fall_speed
		var life = player.vitality
		if drop == 0.0 and trial[1] == 10.0:
			check(life.available() == life.max_vitality, "A igual altura el supersalto actual queda bajo el umbral")
		else:
			check(speed > player.fall_trauma_min_speed and life.available() < life.max_vitality, "Superar el umbral resta vida")
			near(life.trauma, (speed - player.fall_trauma_min_speed) * player.fall_trauma_per_speed, 0.01, "Mismo trauma que una caída normal")
			check((life.wounds > 0.0) == (drop == 16.0), "Las caídas más altas también causan heridas")


func _movement() -> void:
	# Tiempo hasta la carga natural y tramo extra, con y sin concentración.
	for trial in [[0, 90, 100, 5, 0], [3, 40, 100, 5, 0], [3, 58, 100, 6.5, 15],
			[1, 90, 100, 6, 30], [2, 90, 100, 7, 30], [3, 90, 100, 8, 30],
			[3, 90, 0, 5, 0], [3, 90, 12, 6.2, 12]]:
		await open_floor()
		player.abilities.set_rank(Catalog.SUPER_JUMP, trial[0])
		player.concentration = trial[2]
		player._concentration_pool.recovery_left = 5.0
		player.movement_input.set_held(&"jump", true)
		await frames(trial[1])
		near(player.concentration, trial[2], 0.001, "Mantener no cobra")
		player.movement_input.set_held(&"jump", false)
		await frames(1)
		near(player.velocity.y, trial[3], 0.02, "Despegue %s" % [trial])
		near(trial[2] - player.concentration, trial[4], 0.01, "Coste proporcional %s" % [trial])
		check(player.jump_charge == 0.0, "Se limpia la carga")
		if trial[1] == 40:
			check(player._concentration_pool.recovery_left < 5.0 and player._concentration_pool.recovery_left > 4.0, "El salto natural no reinicia la recuperación")
	await open_floor()
	player.abilities.set_rank(Catalog.SUPER_JUMP, 3)
	player.is_charging = true
	player.jump_charge = 2.0
	player.stamina = 0.0
	player.release_jump_charge()
	check(player.velocity.y == 0.0 and player.concentration == player.max_concentration, "Sin estamina no se paga el impulso")

	for rank in 5:
		await open_floor()
		player.abilities.set_rank(Catalog.ACROBATICS, rank)
		check(player._off_hand.learned.is_empty(), "Acrobacias es pasiva")
		player.movement_input.set_held(&"crouch", true)
		await frames(5)
		player.movement_input.set_held(&"sprint", true)
		player.movement_input.move = Vector2.UP
		await frames(3)
		check(player.is_rolling == (rank >= 1), "Rodada al nivel %d" % rank)
		await open_floor()
		player.abilities.set_rank(Catalog.ACROBATICS, rank)
		box(Vector3(0, 2.5, -1.6), Vector3(4, 5, 2))
		player.position.y = 2.0
		await frames(3)
		player.movement_input.tap(&"jump")
		await frames(2)
		check((player.velocity.y > 0.0) == (rank >= 2), "Salto de pared al nivel %d" % rank)
		await open_floor()
		player.abilities.set_rank(Catalog.ACROBATICS, rank)
		player.position.y = 2.0
		await frames(3)
		player._air.flip_takeoff = Vector2.UP
		player.movement_input.set_held(&"crouch", true)
		await frames(2)
		check(player.is_air_flipping == (rank >= 3), "Giro aéreo al nivel %d" % rank)
		await open_floor()
		player.abilities.set_rank(Catalog.ACROBATICS, rank)
		box(Vector3(1.6, 2.5, 0), Vector3(2, 5, 30))
		player.position.y = 2.0
		player.movement_input.set_held(&"sprint", true)
		player.movement_input.move = Vector2.UP
		player.velocity = Vector3(0, 0, -5)
		await frames(4)
		check(player.is_wall_running == (rank >= 4), "Carrera por la pared al nivel %d" % rank)


## Mantiene F `count` pasos con la curación en la mano.
func hold_heal(count: int) -> void:
	player.movement_input.set_held(&"function", true)
	await frames(count)


func let_go() -> void:
	player.movement_input.set_held(&"function", false)
	await frames(2)


func _heal() -> void:
	await open_floor()
	var life = player.vitality
	var abilities = player.abilities
	for rank in [1, 2, 3]:
		life.revive()
		life.take_damage(0.0, 70.0)
		learn(Catalog.HEAL, rank)
		player.concentration = player.max_concentration
		var rate: float = [10.0, 17.5, 25.0][rank - 1]
		await hold_heal(62)
		check(abilities.healing and abilities.aura_active, "Mantener F cura")
		near(70.0 - life.wounds, rate, rate * 0.04, "Vida en un segundo al nivel %d" % rank)
		near(player.max_concentration - player.concentration, Catalog.HEAL_DRAIN, 1.0, "Concentración en un segundo")
		await let_go()
		var wounds: float = life.wounds
		await frames(20)
		check(not abilities.healing and life.wounds == wounds, "Soltar F la corta")
	await cast(Catalog.HEAL)
	await frames(20)
	check(not abilities.healing and player.max_concentration - player.concentration < 2.0, "Un toque apenas gasta")

	# Al sanar del todo para sola y solo gasta lo que curó.
	life.revive()
	life.take_damage(0.0, 5.0)
	player.concentration = player.max_concentration
	await hold_heal(40)
	check(not abilities.healing and life.wounds == 0.0, "Con la vida completa se detiene")
	near(player.max_concentration - player.concentration, 5.0, 0.01, "Y no gasta de más")
	await let_go()
	refusals.clear()
	await cast(Catalog.HEAL)
	check(refusals == [Refusal.FULL_HEALTH] and player.concentration == player.max_concentration, "Con vida completa no gasta")

	refusals.clear()
	life.take_damage(15.0, 60.0)
	player.concentration = 3.0
	await cast_poor()
	check(refusals == [Refusal.CONCENTRATION] and life.wounds == 60.0, "Sin concentración no empieza")
	refusals.clear()
	player.concentration = 10.0
	await hold_heal(60)
	check(refusals == [Refusal.CONCENTRATION] and not abilities.healing, "Al agotarla se corta y avisa: %s" % [refusals])
	near(life.wounds, 50.0, 0.6, "Con 10 de concentración cura 10 al nivel 3")
	await let_go()

	# Lo que la interrumpe, y lo que no.
	var cuts := {
		"Un golpe": func() -> void: player.vitality.take_damage(6.0),
		"Atacar": func() -> void: player.movement_input.tap(&"attack"),
		"Saltar": func() -> void: player.movement_input.tap(&"jump"),
		"Cambiar de poder": func() -> void: player._off_hand.choose(OffHand.FREE),
	}
	for label: String in cuts:
		await open_floor()
		life = player.vitality
		abilities = player.abilities
		life.take_damage(0.0, 60.0, 1.0)
		learn(Catalog.HEAL, 1)
		await hold_heal(30)
		check(abilities.healing, "El sangrado no la corta")
		cuts[label].call()
		await frames(12)
		check(not abilities.healing and not player._off_hand.channeling, "%s la corta" % label)
	await let_go()

	# Curándose se camina más despacio, y se acaba la invisibilidad.
	await open_floor()
	life = player.vitality
	player.movement_input.move = Vector2.UP
	await frames(60)
	var pace := Vector2(player.velocity.x, player.velocity.z).length()
	life.take_damage(0.0, 60.0)
	player.abilities.set_rank(Catalog.INVISIBILITY, 1)
	await cast(Catalog.INVISIBILITY)
	check(player.abilities.invisible, "Invisible antes de curarse")
	await frames(40)
	learn(Catalog.HEAL, 1)
	await hold_heal(40)
	near(Vector2(player.velocity.x, player.velocity.z).length() / pace, player.heal_speed_factor, 0.08, "Paso al curarse")
	check(player.abilities.healing and not player.abilities.invisible, "Curarse te devuelve a la vista")
	await let_go()

	life.revive()
	life.take_damage(15.0, 10.0, 1.0)
	player.concentration = player.max_concentration
	learn(Catalog.HEAL, 3)
	await hold_heal(90)
	check(life.trauma == 0.0 and life.bleed_rate == 1.0 and life.wounds < 0.5, "Cura también el trauma y conserva el sangrado")
	await let_go()
	life.revive()
	life.take_damage(30.0, 12.0)
	life.heal(20.0)
	check(life.wounds == 0.0 and life.trauma == 22.0, "Las heridas se curan primero")
	life.take_damage(0.0, 500.0)
	life.heal(500.0)
	check(life.is_dead() and life.available() == 0.0, "No revive")


## Un toque a F sin tocar la concentración que haya.
func cast_poor() -> void:
	player.movement_input.tap(&"function")
	await frames(2)


## El aura de la mano: qué poder enseña, cuándo se esconde y que se dibuje sin errores.
func _hand_aura() -> void:
	await open_floor()
	var abilities = player.abilities
	var glow := HandAura.new()
	glow.setup(player, player.get_node("visuals/mixamo_base/Armature/Skeleton3D"))
	check(abilities.aura == &"", "Sin poderes no hay aura")
	for id in Catalog.ACTIVE:
		learn(id, 1)
		player.concentration = player.max_concentration
		check(abilities.aura == id and abilities.is_affordable(id), "La mano enseña el poder elegido (%s)" % id)
		await frames(40)
		glow._redraw()
		check(glow._shown == id and is_equal_approx(glow._power, HandAura.CALM) and glow._light.visible, "Y brilla (%s)" % id)
		check(glow._light.light_color.is_equal_approx(HandAura.tint(id)), "De su color (%s)" % id)
		check(glow.mesh.get_surface_count() == 1, "Se dibuja (%s)" % id)
		var hand: Vector3 = player.to_global(player.collision_shape.position)
		check(glow._center.distance_to(hand) < 1.2, "Junto al cuerpo (%s)" % id)
		for i in 12:
			player.concentration = 0.0
			await physics_frame
		check(is_equal_approx(glow._power, HandAura.FAINT), "Sin concentración casi se apaga (%s)" % id)
	player.vitality.take_damage(0.0, 50.0)
	player.concentration = player.max_concentration
	learn(Catalog.HEAL, 1)
	await hold_heal(40)
	check(is_equal_approx(glow._power, HandAura.VIVID), "Al curarse se aviva")
	await let_go()
	player.inventory_open = true
	check(abilities.aura == &"", "Con el inventario abierto se esconde")
	player.inventory_open = false
	learn(Catalog.INVISIBILITY, 1)
	await cast(Catalog.INVISIBILITY)
	check(abilities.aura == &"", "Invisible no hay aura que te delate")
	abilities.reveal()
	player._off_hand.choose(OffHand.FREE)
	await frames(20)
	glow._redraw()
	check(abilities.aura == &"" and not glow._light.visible and glow.mesh.get_surface_count() == 0, "Con la mano libre se apaga")
	learn(Catalog.LIGHTNING, 1)
	player.knock_down(Vector3.BACK * 3.0)
	check(abilities.aura == &"", "Derribado también")


func _keys() -> void:
	await open_floor()
	var rival := spawn(Vector3(0, 0, -6))
	await aim_at(rival)
	for id in player.inventory.items():
		player.inventory.remove(id, player.inventory.count(id))
	var full: float = player.concentration
	var wheel: Array[StringName] = []
	for i in 2:
		player.movement_input.tap(&"offhand_next")
		wheel.append(player._off_hand.item)
	check(wheel == [OffHand.FREE, OffHand.FREE], "Sin habilidades, la rueda deja la mano libre: %s" % [wheel])
	for id in Catalog.ACTIVE:
		player._off_hand.choose(id)
		check(player.abilities.selected == &"", "La que no se tiene no se lanza (%s)" % id)
		player.movement_input.tap(&"function")
		# Con la mano libre F da un puñetazo: dejarlo terminar.
		await frames(40)
		check(player._off_hand.item == OffHand.FREE, "Ni se queda en la mano (%s)" % id)
	check(refusals.is_empty() and landed.is_empty(), "Sin habilidades, F no lanza nada")
	check(player.concentration == full and rival.vitality.trauma == 0.0 and not player.abilities.invisible, "Ni gastan")
	check(player.abilities.aimed_target() == null and player.abilities.owned().is_empty(), "Ni marcan a nadie")
	player.abilities.set_rank(Catalog.SHOVE, 3)
	check(player._off_hand.learned.is_empty(), "El empuje no se elige: actúa solo")
	player.abilities.set_rank(Catalog.TELEKINESIS, 1)
	player.abilities.set_rank(Catalog.INVISIBILITY, 1)
	check(player._off_hand.item == OffHand.FREE, "Comprar no cambia lo que lleva la mano")
	wheel.clear()
	for i in 3:
		player.movement_input.tap(&"offhand_next")
		wheel.append(player._off_hand.item)
	check(wheel == [OffHand.TELEKINESIS, Catalog.INVISIBILITY, OffHand.FREE], "La comprada entra en la rueda: %s" % [wheel])
	player.abilities.set_rank(Catalog.LIGHTNING, 1)
	player.abilities.set_rank(Catalog.MIND_TRICK, 1)
	wheel.clear()
	for i in 5:
		player.movement_input.tap(&"offhand_next")
		wheel.append(player._off_hand.item)
	check(wheel == [OffHand.TELEKINESIS, Catalog.LIGHTNING, Catalog.MIND_TRICK, Catalog.INVISIBILITY, OffHand.FREE], "La rueda las recorre: %s" % [wheel])
	player._off_hand.choose(Catalog.INVISIBILITY)
	player.abilities.set_rank(Catalog.INVISIBILITY, 0)
	check(player.abilities.selected == &"", "Perder la elegida la quita")
	await frames(2)
	check(player._off_hand.item == OffHand.FREE, "Y deja la mano libre")
	await _in_hand(rival)
	player._off_hand.choose(Catalog.LIGHTNING)
	# Motivos por los que no sale. Ninguno gasta.
	player.concentration = 20.0
	player.movement_input.tap(&"function")
	await frames(2)
	check(refusals == [Refusal.CONCENTRATION] and player.concentration >= 20.0, "Sin concentración: %s" % [refusals])
	player.rotate_y(PI)
	await frames(20)
	refusals.clear()
	player.concentration = full
	player.movement_input.tap(&"function")
	await frames(30)
	check(refusals.is_empty() and landed.is_empty(), "De espaldas sale igual, sin dar a nadie: %s" % [refusals])
	check(player.concentration < full - 20.0, "Y se paga")
	# Pedirla al final de una esquiva la lanza al terminar; al principio, no llega.
	player.abilities.set_rank(Catalog.INVISIBILITY, 1)
	player._off_hand.choose(Catalog.INVISIBILITY)
	for early in [false, true]:
		player.abilities.cancel()
		await frames(60)
		refusals.clear()
		player.concentration = full
		player.movement_input.move = Vector2.LEFT
		player.movement_input.tap(&"jump")
		await frames(1)
		player.movement_input.move = Vector2.ZERO
		check(player.is_dashing, "Esquiva")
		await frames(0 if early else 12)
		player.movement_input.tap(&"function")
		await frames(2)
		check(not player.abilities.invisible, "En plena esquiva no sale")
		await frames(26)
		check(player.abilities.invisible != early, "Pedida %s" % ("al empezar, se olvida" if early else "al final, sale al terminar"))
		check(refusals == ([Refusal.BUSY] if early else []), "Y %s" % ("lo dice" if early else "no se queja"))
	# Ocupado de verdad: golpeando, con el inventario abierto, en el suelo, inconsciente.
	player._off_hand.choose(Catalog.LIGHTNING)
	await aim_at(rival)
	player.movement_input.tap(&"attack")
	await frames(3)
	check(player._melee.is_busy, "Lanza un golpe")
	player.movement_input.tap(&"function")
	await frames(3)
	check(landed.is_empty(), "No sale a mitad del golpe")
	await frames(60)
	landed.clear()
	player.vitality.take_damage(500.0)
	await frames(5)
	player.movement_input.tap(&"function")
	await frames(30)
	check(landed.is_empty() and rival.vitality.trauma < 25.0, "Sin conciencia no se lanza nada")


## Elegida no ocupa la mano: convive con un arma larga y con lo que F hace de cerca.
func _in_hand(rival: CharacterBody3D) -> void:
	check(OffHand.CHOICES.filter(func(id: StringName) -> bool: return id in Catalog.ACTIVE) == Catalog.ACTIVE, "Todas están en la rueda, en su orden")
	for id in Catalog.ACTIVE:
		check(not OffHand.occupies(id) and OffHand.display_name(id) == Catalog.NAMES[id], "%s no ocupa la mano y tiene nombre" % id)
	player.inventory.add(&"rifle")
	player._off_hand.choose(Catalog.LIGHTNING)
	player.movement_input.tap(&"rifle")
	await frames(60)
	check(player._weapons.equipped == &"rifle" and player._off_hand.item == Catalog.LIGHTNING, "Convive con el rifle")
	await aim_at(rival)
	await cast(Catalog.LIGHTNING)
	check(landed == [rival], "Y se lanza con él en las manos")
	await frames(40)
	player.movement_input.tap(&"unarmed")
	await frames(60)
	# Elegida pero con otra cosa pedida: solo sale la que se pidió.
	landed.clear()
	player.concentration = player.max_concentration
	player.movement_input.tap(&"function")
	player.movement_input.tap(&"offhand_next")
	await frames(30)
	check(landed.is_empty() and player.concentration == player.max_concentration, "Cambiar de habilidad antes de que salga la anula")
	# Pasar a otra no se salta el gesto de la anterior.
	landed.clear()
	await cast(Catalog.LIGHTNING)
	check(landed == [rival], "Sale el relámpago")
	player.movement_input.tap(&"offhand_next")
	await frames(6)
	player.movement_input.tap(&"function")
	await frames(8)
	check(player._off_hand.item == Catalog.MIND_TRICK and landed.size() == 1, "La siguiente espera a que acabe el gesto")
	await frames(20)
	check(landed == [rival, rival] and rival.is_dazed, "Y sale al terminar")
	await frames(40)
	landed.clear()
	rival.vitality.revive()
	rival.posture.restore()
	player.concentration = player.max_concentration
	# Con algo al alcance, F lo recoge antes que lanzarla, como con la telequinesis.
	var ball := RigidBody3D.new()
	var collider := CollisionShape3D.new()
	collider.shape = SphereShape3D.new()
	collider.shape.radius = 0.15
	ball.add_child(collider)
	ball.mass = 0.6
	ball.add_to_group(&"pickup")
	stage.add_child(ball)
	ball.global_position = player.global_position - player.global_basis.z.normalized() * 0.8 + Vector3.UP * 0.15
	player.camera_mount.rotation.x = -0.4
	await frames(30)
	player._off_hand.choose(Catalog.LIGHTNING)
	player.movement_input.tap(&"function")
	await frames(60)
	check(player.held_object == ball and landed.is_empty(), "F recoge lo que hay al alcance")
	check(player.concentration == player.max_concentration, "Y no gasta la habilidad")
	player.movement_input.tap(&"function")
	await frames(60)
	check(player.held_object == null and landed.is_empty(), "F lo suelta")
	ball.free()
	await aim_at(rival)
	await cast(Catalog.LIGHTNING)
	check(landed == [rival], "Y sin nada cerca vuelve a lanzar")
	await frames(40)
	landed.clear()
	refusals.clear()
	rival.vitality.revive()


# =============================================================================
# RELÁMPAGO
# =============================================================================

func _lightning() -> void:
	await open_floor()
	learn(Catalog.LIGHTNING, 1)
	var row := Catalog.values(Catalog.LIGHTNING, 1)
	var rival := spawn(Vector3(0, 0, -10))
	await aim_at(rival)
	check(player.abilities.aimed_target() == rival, "Marca al que mira")
	await cast(Catalog.LIGHTNING)
	near(rival.vitality.trauma, row.damage, 0.5, "Daño")
	near(rival.posture.max_posture - rival.posture.current, row.posture, 0.5, "Postura")
	near(player.max_concentration - player.concentration, Catalog.COSTS[Catalog.LIGHTNING], 0.01, "Concentración")
	check(landed == [rival] and refusals.is_empty(), "Un acierto y ninguna queja")
	check(rival._melee.reaction.length() > 0.1, "Y se le nota en el cuerpo")
	# La Fuerza no lo cambia.
	await frames(120)
	rival.vitality.revive()
	player.stats.set_level(&"fuerza", 50.0)
	await aim_at(rival)
	await cast(Catalog.LIGHTNING)
	near(rival.vitality.trauma, row.damage, 0.5, "Con Fuerza 50 hace el mismo daño")
	player.stats.set_level(&"fuerza", 0.0)
	# Guardia de frente: no lo para.
	await frames(200)
	rival.vitality.revive()
	rival.posture.restore()
	rival.rotation.y = PI
	rival.movement_input.set_held(&"block-aim", true)
	await frames(30)
	check(rival._melee.guard.active, "Está en guardia")
	await aim_at(rival)
	await cast(Catalog.LIGHTNING)
	near(rival.vitality.trauma, row.damage, 0.5, "La guardia no lo para")
	check(rival.is_dazed and not rival._melee.guard.active, "Y se la baja")
	rival.movement_input.release_all()
	# El blindaje absorbe su parte.
	await frames(200)
	rival.vitality.revive()
	rival.armor = 100.0
	rival.armor_absorb = 0.7
	await aim_at(rival)
	await cast(Catalog.LIGHTNING)
	near(rival.vitality.trauma, row.damage * 0.3, 0.5, "El blindaje absorbe el 70 %")
	rival.armor = 0.0
	# Alcance, desde el pecho.
	for distance in [17.0, 19.0]:
		await frames(60)
		rival.respawn(Vector3(0, 0, -distance), 0.0)
		player.respawn(Vector3.ZERO, 0.0)
		await frames(20)
		await aim_at(rival)
		check((player.abilities.aimed_target() == rival) == (distance < row.range), "A %d m %s" % [distance, "llega" if distance < row.range else "no llega"])
	# Muro de por medio.
	rival.respawn(Vector3(0, 0, -8), 0.0)
	await frames(20)
	await aim_at(rival)
	var wall := box(Vector3(0, 2, -4), Vector3(3, 4, 0.3))
	await frames(2)
	check(player.abilities.aimed_target() == null, "Un muro lo tapa")
	landed.clear()
	await cast(Catalog.LIGHTNING)
	await frames(25)
	check(landed.is_empty() and rival.vitality.trauma == 0.0, "El rayo muere en él")
	near(player.abilities._aim_end(row.range).z, -3.85, 0.1, "Ahí se ve terminar")
	wall.free()
	await frames(2)
	check(player.abilities.aimed_target() == rival, "Sin muro vuelve a marcarlo")
	# Lejos o sin nadie sale igual, y no da a nadie.
	rival.respawn(Vector3(0, 0, -25), 0.0)
	await frames(20)
	await aim_at(rival)
	for turned in [false, true]:
		if turned:
			player.rotate_y(PI)
			await frames(5)
		refusals.clear()
		var casts := []
		var count := func(id: StringName) -> void: casts.append(id)
		player.abilities.cast.connect(count)
		await cast(Catalog.LIGHTNING)
		near(player.max_concentration - player.concentration, Catalog.COSTS[Catalog.LIGHTNING], 0.01, "Al aire también se paga")
		check(casts == [Catalog.LIGHTNING] and refusals.is_empty() and player._off_hand.cast_left > 0.0, "Hace el gesto y no se queja")
		check(landed.is_empty() and rival.vitality.trauma == 0.0, "No alcanza a nadie")
		near(player.abilities._aim_end(row.range).distance_to(Controller.chest_of(player)), row.range, 0.1, "Y se pierde a su alcance")
		player.abilities.cast.disconnect(count)
		await frames(30)
	player.rotate_y(PI)
	rival.respawn(Vector3(0, 0, -8), 0.0)
	await frames(20)
	await aim_at(rival)
	# Otro personaje en medio no tapa, y quien está inconsciente no cuenta.
	rival.take_damage(500.0)
	await frames(40)
	check(player.abilities.aimed_target() == null, "A quien no está consciente no se le lanza")
	await _stun()
	await _finish_rising()
	await _low_cover()
	await _chain()


## Aturde: corta lo que hacía y lo deja quieto lo que dice su nivel, sin encadenarse.
func _stun() -> void:
	for rank in [1, 2, 3]:
		await open_floor()
		learn(Catalog.LIGHTNING, rank)
		var row := Catalog.values(Catalog.LIGHTNING, rank)
		var rival := spawn(Vector3(0, 0, -9), PI)
		await aim_at(rival)
		rival.movement_input.move = Vector2.UP
		rival.movement_input.set_held(&"sprint", true)
		await frames(15)
		await aim_at(rival, 3)
		rival.movement_input.tap(&"attack")
		await frames(3)
		check(rival._melee.strike.is_busy(), "Viene pegando")
		await cast(Catalog.LIGHTNING)
		check(rival.is_dazed and rival.is_exposed and not rival.posture.is_broken, "Queda aturdido, con la postura en pie")
		check(not rival._melee.strike.is_busy(), "Y se le corta el golpe")
		var time := 2.0 / 60.0
		var acted := false
		while rival.is_dazed and time < 4.0:
			if int(time * 60.0) % 10 == 0:
				for action: StringName in [&"attack", &"block-aim", &"jump", &"kick"]:
					rival.movement_input.tap(action)
			await physics_frame
			time += 1.0 / 60.0
			acted = acted or (rival.is_dazed and (rival._melee.strike.is_busy() or rival._melee.guard.active or rival.is_dashing or not rival.is_on_floor()))
		near(time, row.stun, 0.06, "Nivel %d: lo que dura" % rank)
		check(not acted, "Ni pega, ni se cubre, ni salta")
		# Otro rayo enseguida duele, pero no lo vuelve a aturdir.
		rival.movement_input.release_all()
		await frames(20)
		await aim_at(rival, 12)
		var before: float = rival.vitality.available()
		await cast(Catalog.LIGHTNING)
		check(not rival._stun_left > 0.0 and rival.vitality.available() < before - 10.0, "El siguiente hiere sin aturdir")
		await frames(int((float(row.stun) + rival.STUN_REST) * 60.0))
		rival.respawn(Vector3(0, 0, -8), PI)
		await frames(10)
		await aim_at(rival, 12)
		await cast(Catalog.LIGHTNING)
		check(rival.is_dazed, "Pasado un rato, otra vez sí")
	# Derribado o inconsciente ya no está aturdido.
	await open_floor()
	learn(Catalog.LIGHTNING, 3)
	var rival := spawn(Vector3(0, 0, -7), PI)
	await aim_at(rival)
	await cast(Catalog.LIGHTNING)
	rival.take_damage(500.0)
	await frames(3)
	check(not rival.is_dazed, "Inconsciente, tampoco")
	# A quien lo recibe se le acaba la invisibilidad.
	await frames(40)
	learn(Catalog.INVISIBILITY, 3)
	await cast(Catalog.INVISIBILITY)
	check(player.abilities.invisible, "Invisible")
	player.receive_spell(Vector3.FORWARD, 5.0, 5.0, 0.8)
	await frames(2)
	check(player.is_dazed and not player.abilities.invisible, "El aturdido no se sostiene invisible")


## Rematado a medio levantarse, vuelve al suelo: no se queda inconsciente y de pie.
func _finish_rising() -> void:
	await open_floor()
	learn(Catalog.LIGHTNING, 1)
	var rival := spawn(Vector3(0, 0, -8), PI)
	rival.inventory.add(&"baton")
	rival.equip(&"baton")
	await frames(60)
	rival.knock_down(Vector3.ZERO)
	check(await until(func() -> bool: return rival.is_getting_up, 8.0), "Empieza a levantarse")
	await aim_at(rival, 20)
	rival.vitality.take_damage(rival.vitality.max_vitality - 5.0)
	check(rival.is_getting_up and rival.vitality.is_conscious(), "Todavía a medias")
	await cast(Catalog.LIGHTNING)
	await frames(4)
	check(not rival.vitality.is_conscious() and rival.is_knocked_down, "Rematado a medio levantarse, vuelve a caer")
	await frames(150)
	check(rival.is_knocked_down and rival._ragdoll.is_active, "Y ahí se queda")
	rival.vitality.revive()
	check(await until(func() -> bool: return not rival.is_knocked_down and not rival.is_getting_up, 8.0), "Al volver en sí se levanta")
	await frames(60)
	check(rival._weapons.equipped == &"baton", "Con el arma que llevaba (%s)" % rival._weapons.equipped)
	check(not rival.collision_shape.disabled and absf(rival.global_position.y) < 0.1, "Y con los pies en el suelo")


## Se lanza desde el pecho, esté donde esté: tumbado tras un murete no se le pasa por encima.
func _low_cover() -> void:
	await open_floor()
	learn(Catalog.LIGHTNING, 1)
	var rival := spawn(Vector3(0, 0, -7), PI)
	await frames(5)
	await aim_at(rival)
	near(Controller.chest_of(player).y, 1.25, 0.03, "El pecho, de pie")
	player.movement_input.tap(&"prone")
	check(await until(func() -> bool: return player.is_prone and not player.is_rising_from_prone, 2.0), "Se tumba")
	await frames(40)
	await aim_at(rival)
	check(player.abilities.aimed_target() == rival, "Tumbado al descubierto sí lo alcanza")
	box(Vector3(0, 0.55, -1.8), Vector3(4, 1.1, 0.4))
	await frames(3)
	check(player.abilities.aimed_target() == null, "Tras un murete de 1,1 m, no")
	landed.clear()
	await cast(Catalog.LIGHTNING)
	await frames(25)
	check(landed.is_empty() and rival.vitality.trauma == 0.0, "El rayo da en el murete")


## Salta de uno a otro según el nivel.
func _chain() -> void:
	for rank in [1, 2, 3]:
		await open_floor()
		learn(Catalog.LIGHTNING, rank)
		var row := Catalog.values(Catalog.LIGHTNING, rank)
		var first := spawn(Vector3(0, 0, -8))
		var second := spawn(Vector3(4, 0, -9))
		var third := spawn(Vector3(8, 0, -9))
		var far := spawn(Vector3(-8, 0, -14))
		await aim_at(first)
		check(player.abilities.aimed_target() == first, "Marca al del centro")
		await cast(Catalog.LIGHTNING)
		var hits := [first, second, third].slice(0, 1 + int(row.jumps))
		check(landed == hits, "Nivel %d: alcanza a %d" % [rank, hits.size()])
		var force := 1.0
		for other in [first, second, third]:
			near(other.vitality.trauma, row.damage * force if other in hits else 0.0, 0.5, "Nivel %d: daño" % rank)
			force *= Catalog.JUMP_FACTOR
		check(far.vitality.trauma == 0.0, "No salta a más de %d m" % Catalog.JUMP_RADIUS)
	# Tampoco atraviesa paredes.
	await open_floor()
	learn(Catalog.LIGHTNING, 3)
	var near_one := spawn(Vector3(0, 0, -8))
	var hidden := spawn(Vector3(4, 0, -8))
	box(Vector3(2, 2, -8), Vector3(0.3, 4, 4))
	await aim_at(near_one)
	await cast(Catalog.LIGHTNING)
	check(landed == [near_one] and hidden.vitality.trauma == 0.0, "No salta a través de una pared")
	# Tumba a quien le queda poca vida.
	near_one.vitality.revive()
	near_one.vitality.take_damage(90.0)
	await frames(100)
	await aim_at(near_one)
	await cast(Catalog.LIGHTNING)
	await frames(5)
	check(not near_one.vitality.is_conscious() and near_one.is_knocked_down, "Y cae")


# =============================================================================
# TRUCO MENTAL
# =============================================================================

func _mind_trick() -> void:
	for rank in [1, 2, 3]:
		for agility in [0.0, 50.0]:
			await open_floor()
			learn(Catalog.MIND_TRICK, rank)
			var row := Catalog.values(Catalog.MIND_TRICK, rank)
			var rival := spawn(Vector3(0, 0, -9), PI)
			rival.stats.set_level(&"agilidad", agility)
			await aim_at(rival)
			# Viene corriendo y con ganas de pegar.
			rival.movement_input.move = Vector2(0, -1)
			rival.movement_input.set_held(&"sprint", true)
			await frames(15)
			check(rival.get_horizontal_speed() > 3.0, "Viene corriendo")
			await aim_at(rival, 3)
			var from: Vector3 = rival.global_position
			await cast(Catalog.MIND_TRICK)
			check(rival.is_dazed and rival.is_exposed and landed == [rival], "Queda en blanco")
			near(player.max_concentration - player.concentration, Catalog.COSTS[Catalog.MIND_TRICK], 0.01, "Concentración")
			var time := 2.0 / 60.0
			var stopped := 0.0
			var struck := false
			while rival.is_dazed and time < 8.0:
				if int(time * 60.0) % 20 == 0:
					rival.movement_input.tap(&"attack")
					rival.movement_input.tap(&"jump")
				await physics_frame
				time += 1.0 / 60.0
				struck = struck or rival._melee.is_busy or rival.is_dashing or not rival.is_on_floor()
				if stopped == 0.0 and rival.get_horizontal_speed() < 0.05:
					stopped = time
			near(time, row.time, 0.12, "Nivel %d, Agilidad %d: tiempo en blanco" % [rank, agility])
			check(not struck, "No golpea, no salta, no esquiva")
			check(stopped > 0.0 and stopped < 0.6 and from.distance_to(rival.global_position) < 1.6,
				"Se detiene donde está (%.2f s, %.2f m)" % [stopped, from.distance_to(rival.global_position)])
			check(not rival.is_exposed and rival.vitality.trauma == 0.0, "Vuelve en sí, y sin un rasguño")
			await frames(20)
			check(rival.get_horizontal_speed() > 1.0, "Y sigue a lo suyo")
	# A quien está abierto, en el suelo o ya en blanco no se le lanza.
	await open_floor()
	learn(Catalog.MIND_TRICK, 1)
	var rival := spawn(Vector3(0, 0, -7), PI)
	await aim_at(rival)
	await cast(Catalog.MIND_TRICK)
	check(rival.is_dazed, "En blanco")
	await frames(30)
	check(player.abilities.aimed_target() == null, "No se acumula")
	await cast(Catalog.MIND_TRICK)
	await frames(25)
	check(refusals.is_empty() and landed == [rival], "Sale al aire: %s" % [refusals])
	near(rival.posture.recovery_left, 1.0, 1.0, "Y no lo alarga")
	# Un golpe no lo despierta.
	rival.receive_spell(Vector3.FORWARD, 10.0, 10.0)
	await frames(5)
	check(rival.is_dazed and rival.vitality.trauma > 9.0, "Pegarle no lo despierta")
	# Dejarlo inconsciente sí se lo quita.
	rival.take_damage(500.0)
	await frames(5)
	check(not rival.is_dazed, "Inconsciente ya no está en blanco")
	rival.respawn(Vector3(0, 0, -7), PI)
	rival.vitality.revive()
	await frames(10)
	check(not rival.is_dazed and not rival.is_exposed, "Al reaparecer está despierto")
	rival.knock_down(Vector3.ZERO)
	await frames(10)
	await aim_at(rival, 20)
	check(player.abilities.aimed_target() == null, "A quien está en el suelo no le hace nada")
	# Con el alcance del nivel 1 no llega a 12 m.
	await open_floor()
	learn(Catalog.MIND_TRICK, 1)
	rival = spawn(Vector3(0, 0, -12))
	await aim_at(rival)
	check(player.abilities.aimed_target() == null, "Fuera de alcance")
	learn(Catalog.MIND_TRICK, 2)
	check(player.abilities.aimed_target() == rival, "El nivel 2 llega a 14 m")


# =============================================================================
# INVISIBILIDAD
# =============================================================================

func _invisibility() -> void:
	for rank in [1, 2, 3]:
		await open_floor()
		player.abilities.set_rank(Catalog.INVISIBILITY, rank)
		var row := Catalog.values(Catalog.INVISIBILITY, rank)
		var rival := spawn(Vector3(0, 0, -6), PI)
		await cast(Catalog.INVISIBILITY)
		check(player.abilities.invisible and player.is_hidden_from(rival), "No lo ve a 6 m")
		rival.global_position = Vector3(0, 0, -(float(row.notice) - 0.2))
		check(not player.is_hidden_from(rival), "Pegado a él, sí")
		rival.global_position = Vector3(0, 0, -(float(row.notice) + 0.2))
		check(player.is_hidden_from(rival), "A %.1f m ya no" % (float(row.notice) + 0.2))
		var time := 2.0 / 60.0
		while player.abilities.invisible and time < 20.0:
			await physics_frame
			time += 1.0 / 60.0
		near(time, Catalog.invisible_time(row, player.max_concentration), 0.15, "Nivel %d: lo que dura" % rank)
		check(player.concentration < 1.0 and not player.is_hidden_from(rival), "Se acaba con la concentración")
	await open_floor()
	player.abilities.set_rank(Catalog.INVISIBILITY, 3)
	player.abilities.set_rank(Catalog.LIGHTNING, 1)
	player.abilities.set_rank(Catalog.MIND_TRICK, 1)
	player.abilities.set_rank(Catalog.SHOVE, 1)
	# Lo que no la quita.
	var rival := spawn(Vector3(0, 0, -6), PI)
	await cast(Catalog.INVISIBILITY)
	player.movement_input.move = Vector2(1, 0)
	player.movement_input.set_held(&"sprint", true)
	await frames(30)
	player.movement_input.tap(&"jump")
	await frames(40)
	player.movement_input.release_all()
	check(player.abilities.invisible, "Correr y saltar no la quitan")
	player.receive_spell(Vector3.FORWARD, 5.0, 10.0)
	await frames(5)
	check(player.abilities.invisible, "Que te den de refilón, tampoco")
	player.movement_input.tap(&"offhand_next")
	await frames(2)
	check(player.abilities.invisible and player._off_hand.item == OffHand.FREE, "Ni cambiar lo que lleva la mano")
	# Y lo que sí: cada una desde cero.
	var ends := {
		"F otra vez": func() -> void: player.movement_input.tap(&"function"),
		"Un golpe": func() -> void: player.movement_input.tap(&"attack"),
		"Una patada": func() -> void: player.movement_input.tap(&"kick"),
		"Quedarse sin postura": func() -> void: player.posture.lose(500.0, 1.0),
		"Caerse": func() -> void: player.knock_down(Vector3.ZERO),
		"Perder la conciencia": func() -> void: player.take_damage(500.0),
		"Reaparecer": func() -> void: player.respawn(Vector3.ZERO, 0.0),
		"Perder la habilidad": func() -> void: player.abilities.set_rank(Catalog.INVISIBILITY, 0),
	}
	for reason: String in ends:
		await open_floor()
		player.abilities.set_rank(Catalog.INVISIBILITY, 3)
		await cast(Catalog.INVISIBILITY)
		check(player.abilities.invisible, "Invisible")
		ends[reason].call()
		await frames(12)
		check(not player.abilities.invisible and ghostly(player) == 0, "%s la termina" % reason)
	# Lanzar otra habilidad.
	for id in [Catalog.LIGHTNING, Catalog.MIND_TRICK]:
		await open_floor()
		player.abilities.set_rank(Catalog.INVISIBILITY, 3)
		player.abilities.set_rank(id, 1)
		rival = spawn(Vector3(0, 0, -6), PI)
		await aim_at(rival)
		await cast(Catalog.INVISIBILITY)
		check(player.abilities.invisible, "Invisible")
		await frames(30)
		await cast(id)
		check(landed == [rival] and not player.abilities.invisible, "%s la termina" % Catalog.NAMES[id])
	# No se recupera concentración mientras dura.
	await open_floor()
	player.abilities.set_rank(Catalog.INVISIBILITY, 3)
	await cast(Catalog.INVISIBILITY)
	var before: float = player.concentration
	await frames(60)
	near(before - player.concentration, Catalog.values(Catalog.INVISIBILITY, 3).drain, 0.3, "Un segundo gasta lo suyo")
	# Con lo justo para empezar no se enciende y se apaga en el acto: antes hay que tener más.
	await open_floor()
	learn(Catalog.INVISIBILITY, 1)
	player.concentration = Catalog.COSTS[Catalog.INVISIBILITY] + 0.5
	var had: float = player.concentration
	player.movement_input.tap(&"function")
	var seen := 0
	for i in 20:
		await physics_frame
		seen += int(player.abilities.invisible)
	check(seen == 0 or seen == 20, "O no se enciende o dura algo (%d pasos)" % seen)
	check(player.abilities.invisible or player.concentration >= had, "Y si no se enciende, no se paga")
	check(player.abilities.invisible or refusals == [Refusal.CONCENTRATION], "Y dice por qué: %s" % [refusals])
	await open_floor()
	player.abilities.set_rank(Catalog.INVISIBILITY, 3)
	await cast(Catalog.INVISIBILITY)
	# Las mallas que se liberan mientras dura (armas que cambian) no la dejan sin terminar.
	for i in 12:
		var held := MeshInstance3D.new()
		player.add_child(held)
		player.abilities._ghost.cover()
		check(held.material_override != null, "También tapa lo que aparece después")
		held.free()
	player.abilities.reveal()
	check(not player.abilities.invisible and ghostly(player) == 0, "Y vuelve a verse")
	# El aspecto: todo el cuerpo y lo que lleva, y después como estaba.
	await open_arena(Guns, 1)
	arena.brains[0].process_mode = Node.PROCESS_MODE_DISABLED
	player.global_position = Vector3(-4, 0.05, 17.5)
	arena.brains[0].body.global_position = Vector3(14, 0.05, 17.5)
	player.armor = 100.0
	player.armor_absorb = 0.7
	await frames(30)
	var meshes: Array = player.find_children("*", "MeshInstance3D", true, false)
	var looks := {}
	for mesh: MeshInstance3D in meshes:
		looks[mesh] = [mesh.material_override, mesh.cast_shadow]
	var plates: Array = player.find_children("Armor_*", "", false, false)
	check(plates.size() > 0, "Lleva puesto el blindaje")
	player.abilities.set_rank(Catalog.INVISIBILITY, 3)
	await cast(Catalog.INVISIBILITY)
	await frames(5)
	check(ghostly(player) > 3, "Queda el contorno (%d mallas)" % ghostly(player))
	for mesh: MeshInstance3D in player.find_children("*", "MeshInstance3D", true, false):
		if mesh.is_visible_in_tree() and mesh.material_override == null:
			check(false, "Se ve entera: %s" % mesh.get_path())
	player.movement_input.tap(&"unarmed")
	await frames(40)
	check(player.abilities.invisible and player._weapons.equipped == &"unarmed", "Guardar el arma no la quita")
	for mesh: MeshInstance3D in player.find_children("*", "MeshInstance3D", true, false):
		if mesh.is_visible_in_tree() and mesh.material_override == null:
			check(false, "Se ve lo guardado: %s" % mesh.get_path())
	player.movement_input.tap(&"function")
	await frames(3)
	check(ghostly(player) == 0, "Vuelve a verse")
	for mesh in looks:
		if is_instance_valid(mesh):
			check(mesh.material_override == looks[mesh][0] and mesh.cast_shadow == looks[mesh][1], "Como estaba: %s" % mesh.name)


# =============================================================================
# CONTRA LOS BOTS
# =============================================================================

func _against_bots() -> void:
	await open_arena(Melee, 1)
	var brain: Brain = arena.brains[0]
	var bot: CharacterBody3D = brain.body
	for id in Catalog.ACTIVE:
		player.abilities.set_rank(id, 3)
	# Peleando: lo pierde en el acto y lo busca donde lo vio.
	player.respawn(Vector3(0, 0.05, 8), 0.0)
	bot.respawn(Vector3(0, 0.05, 0), PI)
	await frames(3)
	brain._engage(player)
	check(await until(func() -> bool: return brain.state == Brain.State.FIGHT and brain.can_see_target, 1.0), "El bot va a por él")
	player.respawn(Vector3(0, 0.05, 8), 0.0)
	bot.respawn(Vector3(0, 0.05, 0), PI)
	brain._engage(player)
	await cast(Catalog.INVISIBILITY)
	check(player.abilities.invisible and brain.state == Brain.State.SEARCH and brain.target == null, "Lo pierde de vista en el acto")
	near(brain._last_seen.distance_to(player.global_position), 0.0, 1.0, "Y va a donde lo vio")
	# Mientras dura no lo encuentra, aunque esté delante y a la vista.
	player.global_position = Vector3(8, 0.05, 8)
	var found := false
	for i in 240:
		await physics_frame
		found = found or brain.state == Brain.State.FIGHT
	check(player.abilities.invisible and not found, "No lo encuentra a 8 m")
	player.movement_input.tap(&"function")
	await frames(2)
	bot.look_at(Vector3(player.global_position.x, bot.global_position.y, player.global_position.z))
	check(await until(func() -> bool: return brain.state == Brain.State.FIGHT, 4.0), "Al volver a verse, sí")
	# Lo que cuenta el marcador: si desapareces, ya no va a por ti aunque siga en el suelo.
	var hud = arena.get_node("Instructions/BotHud")
	check(hud.is_after_player(brain), "Va a por ti")
	bot.knock_down(Vector3.ZERO)
	await cast(Catalog.INVISIBILITY)
	await frames(5)
	check(bot.is_knocked_down and brain.state == Brain.State.FIGHT and not hud.is_after_player(brain), "Derribado y sin verte, tampoco")
	player.abilities.reveal()
	# El aviso de por qué no salió es de la que se pidió, no de la siguiente.
	player._off_hand.choose(Catalog.MIND_TRICK)
	await frames(30)
	player.concentration = Catalog.COSTS[Catalog.MIND_TRICK] - 20.0
	player.movement_input.tap(&"function")
	await frames(2)
	check(hud._refusal_left > 0.0 and hud._refused == Catalog.MIND_TRICK, "Falta concentración")
	player.movement_input.tap(&"offhand_next")
	check(player.abilities.selected != hud._refused, "Al pasar a otra ya no es suyo")
	bot.respawn(Vector3(0, 0.05, 0), PI)
	# Pegado a él se da cuenta.
	brain._enter(Brain.State.PATROL)
	brain._awareness = 0.0
	player.global_position = bot.global_position + Vector3(0, 0, 1.3)
	bot.velocity = Vector3.ZERO
	await cast(Catalog.INVISIBILITY)
	check(await until(func() -> bool: return brain.state == Brain.State.FIGHT, 3.0), "A 1,3 m lo nota")
	# Aturdido: ni se mueve ni pega.
	player.abilities.cancel()
	player.respawn(Vector3(0, 0.05, 8), 0.0)
	bot.respawn(Vector3(0, 0.05, 0), PI)
	brain._engage(player)
	await aim_at(bot, 12)
	await cast(Catalog.MIND_TRICK)
	check(bot.is_dazed, "El truco mental lo deja en blanco")
	await frames(30)
	var place := bot.global_position
	var acted := false
	for i in 150:
		await physics_frame
		acted = acted or bot._melee.is_busy or bot.is_dashing
	check(not acted and bot.global_position.distance_to(place) < 0.1, "Dos segundos y medio sin mover un dedo")
	check(await until(func() -> bool: return not bot.is_dazed, 2.0), "Vuelve en sí")
	check(await until(func() -> bool: return bot.get_horizontal_speed() > 1.0, 4.0), "Y vuelve a la carga")
	# Las bajas con habilidades cuentan.
	brain.process_mode = Node.PROCESS_MODE_DISABLED
	brain.input.release_all()
	player.respawn(Vector3(0, 0.05, 8), 0.0)
	bot.respawn(Vector3(0, 0.05, 0), PI)
	bot.vitality.revive()
	bot.vitality.take_damage(bot.vitality.max_vitality - 15.0)
	await aim_at(bot)
	var score: int = arena.knockouts[player]
	await cast(Catalog.LIGHTNING)
	await frames(5)
	check(not bot.vitality.is_conscious() and arena.knockouts[player] == score + 1,
		"La baja del relámpago cuenta (%d → %d)" % [score, arena.knockouts[player]])
	await _against_gunners()
	# Con otro rival a la vista, se vuelve hacia ese.
	await open_arena(Guns, 2)
	arena.free_for_all = true
	var first: Brain = arena.brains[0]
	arena.brains[1].process_mode = Node.PROCESS_MODE_DISABLED
	player.abilities.set_rank(Catalog.INVISIBILITY, 3)
	player.respawn(Vector3(6, 0.05, 17.5), PI / 2.0)
	first.body.respawn(Vector3(-4, 0.05, 17.5), -PI / 2.0)
	arena.brains[1].body.respawn(Vector3(8, 0.05, 18.5), PI / 2.0)
	await frames(2)
	first._engage(player)
	await frames(2)
	check(first.target == player, "Va a por el jugador")
	await cast(Catalog.INVISIBILITY)
	check(first.target != player, "Lo suelta en cuanto desaparece")
	check(await until(func() -> bool: return first.target == arena.brains[1].body, 1.5), "Y va a por el otro")


func _against_gunners() -> void:
	await open_arena(Guns, 1)
	var brain: Brain = arena.brains[0]
	var bot: CharacterBody3D = brain.body
	player.abilities.set_rank(Catalog.LIGHTNING, 1)
	player.abilities.set_rank(Catalog.MIND_TRICK, 3)
	# En blanco no cambia de arma, aunque la que lleva ya no le convenga.
	for gun: StringName in [&"launcher", &"shotgun"]:
		bot.inventory.add(gun)
		bot._weapons.ammo[gun] = 5
	player.respawn(Vector3(6, 0.05, 17.5), PI / 2.0)
	bot.respawn(Vector3(-3, 0.05, 17.5), -PI / 2.0)
	for gun: StringName in [&"launcher", &"shotgun"]:
		bot._weapons.ammo[gun] = 5
	brain._engage(player)
	check(await until(func() -> bool: return bot._weapons.equipped == &"launcher" and not bot._weapons.switching, 3.0), "A 9 m saca el lanzagranadas")
	player.respawn(Vector3(6, 0.05, 17.5), PI / 2.0)
	bot.global_position = Vector3(-3, 0.05, 17.5)
	bot.velocity = Vector3.ZERO
	await aim_at(bot, 12)
	await cast(Catalog.MIND_TRICK)
	check(bot.is_dazed, "En blanco")
	player.global_position = bot.global_position + Vector3(2.5, 0, 0)
	await frames(80)
	check(bot.is_dazed and bot._weapons.equipped == &"launcher", "En blanco no cambia de arma (%s)" % bot._weapons.equipped)
	# Muy herido y rematado con el rayo: no se despierta antes de reaparecer.
	brain.process_mode = Node.PROCESS_MODE_DISABLED
	brain.input.release_all()
	player.respawn(Vector3(6, 0.05, 17.5), PI / 2.0)
	bot.respawn(Vector3(-3, 0.05, 17.5), -PI / 2.0)
	bot.take_damage(0.0, bot.vitality.max_vitality - 2.0)
	await aim_at(bot)
	await cast(Catalog.LIGHTNING)
	await frames(3)
	check(not bot.vitality.is_conscious() and arena._waiting.has(bot), "Rematado")
	var woke := false
	while arena._waiting.has(bot):
		await physics_frame
		woke = woke or (arena._waiting.has(bot) and bot.vitality.is_conscious())
	check(not woke, "No se despierta mientras espera")
	check(bot.vitality.is_conscious() and is_equal_approx(bot.vitality.available(), bot.vitality.max_vitality), "Reaparece entero")
	bot.vitality.take_damage(500.0)
	bot.vitality.trauma = 0.0
	bot.vitality.tick(0.02, 0.0)
	check(not bot.vitality.is_conscious() or not arena._waiting.has(bot), "Tampoco a la segunda")


# =============================================================================
# EMPUJE
# =============================================================================

## Corre hacia -Z y pasa por donde está `rival`. Devuelve lo que pasó.
func run_through(rival: CharacterBody3D, sprint := true, seconds := 2.2) -> Dictionary:
	player.movement_input.move = Vector2(0, -1)
	player.movement_input.set_held(&"sprint", sprint)
	var out := {"slowest": INF, "stumbled": false, "top": 0.0, "rival_speed": 0.0, "rival_top": 0.0, "touching": 0, "fell": false}
	var start: Vector3 = rival.global_position
	var met := false
	for i in int(seconds * 60.0):
		await physics_frame
		var speed: float = -player.velocity.z
		out.top = maxf(out.top, speed)
		var gap: Vector3 = (rival.global_position - player.global_position).slide(Vector3.UP)
		if gap.length() < 1.2:
			met = true
		if met and i < 200:
			out.slowest = minf(out.slowest, speed)
		out.stumbled = out.stumbled or player.is_stumbling
		out.fell = out.fell or rival.is_knocked_down
		out.rival_top = maxf(out.rival_top, rival.get_horizontal_speed())
		if rival.is_stumbling and out.rival_speed == 0.0:
			out.rival_speed = rival.get_horizontal_speed()
	player.movement_input.release_all()
	await frames(40)
	out.moved = start.distance_to(rival.global_position)
	out.side = rival.global_position.x - start.x
	return out


func _shove() -> void:
	var distances := {}
	for rank in [1, 2, 3]:
		await open_floor()
		player.abilities.set_rank(Catalog.SHOVE, rank)
		var row := Catalog.values(Catalog.SHOVE, rank)
		var rival := spawn(Vector3(0.15, 0, -6), PI)
		await frames(10)
		var out := await run_through(rival)
		check(pushed == [rival], "Nivel %d: un solo empujón (%d)" % [rank, pushed.size()])
		check(out.slowest > 4.7 and not out.stumbled, "No pierde el paso (%.2f m/s)" % out.slowest)
		check(player.global_position.z < -8.0, "Y sigue de largo")
		check(player.posture.ratio() == 1.0 and player.balance.current == player.balance.max_posture, "No le cuesta postura ni equilibrio")
		near(out.rival_top, 5.0 * float(row.speed), 0.5, "Nivel %d: velocidad del empujón" % rank)
		check(out.side > 0.6, "Lo aparta hacia su lado (%.2f m)" % out.side)
		check(not out.fell and rival.vitality.trauma == 0.0 and rival.vitality.wounds == 0.0, "Sin herirlo ni tumbarlo")
		check(player.get_collision_exceptions().is_empty() and rival.get_collision_exceptions().is_empty(), "Vuelven a chocar entre sí")
		distances[rank] = out.moved
	check(distances[1] < distances[2] and distances[2] < distances[3], "Cada nivel lo manda más lejos: %s" % [distances])
	# Con Fuerza, más.
	await open_floor()
	player.abilities.set_rank(Catalog.SHOVE, 1)
	player.stats.set_level(&"fuerza", 50.0)
	var rival := spawn(Vector3(0.15, 0, -6), PI)
	await frames(10)
	var strong := await run_through(rival)
	near(strong.rival_top, 5.0 * 0.65 * 1.4, 0.5, "Con Fuerza 50, un 40 % más")
	check(strong.moved > distances[1], "Y más lejos (%.2f > %.2f)" % [strong.moved, distances[1]])
	# Sin la habilidad, chocan como siempre.
	await open_floor()
	rival = spawn(Vector3(0.15, 0, -6), PI)
	await frames(10)
	var plain := await run_through(rival)
	check(pushed.is_empty() and plain.slowest < 3.0, "Sin comprarla chocan (%.2f m/s)" % plain.slowest)
	# Caminando no empuja.
	await open_floor()
	player.abilities.set_rank(Catalog.SHOVE, 3)
	rival = spawn(Vector3(0.15, 0, -3), PI)
	await frames(10)
	await run_through(rival, false)
	check(pushed.is_empty(), "Caminando no empuja")
	# Con el equilibrio por los suelos, se cae.
	await open_floor()
	player.abilities.set_rank(Catalog.SHOVE, 1)
	rival = spawn(Vector3(0.15, 0, -6), PI)
	await frames(10)
	rival.balance.lose(rival.balance.max_posture - 20.0, 10.0)
	var down := await run_through(rival)
	check(down.fell and pushed.size() == 1, "Desequilibrado, se cae")
	check(player.global_position.z < -8.0 and player.get_collision_exceptions().is_empty(), "Y pasa por encima")
	# Dos juntos: a los dos.
	await open_floor()
	player.abilities.set_rank(Catalog.SHOVE, 2)
	rival = spawn(Vector3(0.45, 0, -6), PI)
	var other := spawn(Vector3(-0.45, 0, -6), PI)
	await frames(10)
	await run_through(rival)
	check(pushed.size() == 2 and rival in pushed and other in pushed, "Aparta a los dos (%d)" % pushed.size())
	check(rival.global_position.x > 0.8 and other.global_position.x < -0.8, "Cada uno a su lado (%.2f, %.2f)" % [rival.global_position.x, other.global_position.x])
	# Contra una pared: nadie queda dentro de nadie.
	for offset in [0.0, 0.3]:
		await open_floor()
		player.abilities.set_rank(Catalog.SHOVE, 3)
		box(Vector3(0, 2, -7), Vector3(10, 4, 0.5))
		rival = spawn(Vector3(offset, 0, -6.3), PI)
		await frames(10)
		await run_through(rival)
		await frames(90)
		var gap: Vector3 = (rival.global_position - player.global_position).slide(Vector3.UP)
		check(pushed.size() >= 1, "Lo empuja contra la pared")
		check(rival.global_position.z > -6.8 and player.global_position.z > -6.8 and rival.global_position.y > -0.1, "Nadie atraviesa la pared")
		check(gap.length() > 0.6, "Acaban separados (%.2f m)" % gap.length())
		check(player.get_collision_exceptions().is_empty(), "Y vuelven a chocar")
	# En un pasillo estrecho no se quedan pegados.
	await open_floor()
	player.abilities.set_rank(Catalog.SHOVE, 3)
	box(Vector3(-0.75, 2, -6), Vector3(0.3, 4, 12))
	box(Vector3(0.75, 2, -6), Vector3(0.3, 4, 12))
	rival = spawn(Vector3(0, 0, -6), PI)
	await frames(10)
	await run_through(rival, true, 3.0)
	await frames(90)
	check(absf(rival.global_position.x) < 0.6 and absf(player.global_position.x) < 0.6 or player.global_position.z < -12.0, "Pasillo: nadie sale por la pared")
	check(player.get_collision_exceptions().is_empty(), "Pasillo: vuelven a chocar")
	# Saltando en bunny hop, no.
	await _acrobatics()


## Los saltos, las volteretas y el bunny hop no empujan.
func _acrobatics() -> void:
	for flip in [false, true]:
		await open_floor()
		player.abilities.set_rank(Catalog.SHOVE, 3)
		player.movement_input.move = Vector2(0, -1)
		player.movement_input.set_held(&"sprint", true)
		await frames(40)
		# Mantenido un momento: un toque sería la esquiva frontal.
		player.movement_input.set_held(&"jump", true)
		await frames(14)
		player.movement_input.set_held(&"jump", false)
		check(await until(func() -> bool: return not player.is_on_floor(), 0.5) and not player.is_dashing, "Salta")
		if flip:
			player.abilities.set_rank(Catalog.ACROBATICS, 3)
			player.movement_input.set_held(&"crouch", true)
			check(await until(func() -> bool: return player.is_air_flipping, 0.3), "Da una voltereta")
		# Aparece justo delante, a la altura del vuelo.
		var rival := spawn(player.global_position + Vector3(0.1, -0.1, -1.7), PI)
		var met := false
		for i in 40:
			await physics_frame
			if player.is_on_floor():
				break
			check(not Controller.Shove.is_charging(player), "En el aire no carga")
			met = met or (rival.global_position - player.global_position).slide(Vector3.UP).length() < 1.1
		check(met and flying_pushes == 0, "%s: lo toca y no lo empuja" % ("Voltereta" if flip else "Salto"))
	# Los apoyos de un bunny hop, desde el primero.
	await open_floor()
	player.abilities.set_rank(Catalog.SHOVE, 3)
	var input = player.movement_input
	input.move = Vector2(0, -1)
	input.set_held(&"sprint", true)
	await frames(40)
	check(Controller.Shove.is_charging(player), "Corriendo, sí")
	input.set_held(&"jump", true)
	await frames(12)
	input.set_held(&"jump", false)
	await until(func() -> bool: return not player.is_on_floor(), 0.5)
	for hop in 4:
		check(await until(func() -> bool: return player.is_on_floor(), 2.0), "Apoya")
		check(player.bhop_chain_count == hop, "Lleva %d saltos en cadena (%d)" % [hop, player.bhop_chain_count])
		await frames(1)
		input.set_held(&"jump", true)
		var charging := 0
		var supports := 0
		for i in 30:
			if i == 5:
				input.set_held(&"jump", false)
			await physics_frame
			if not player.is_on_floor():
				break
			charging += int(Controller.Shove.is_charging(player))
			supports += 1
		check(not player.is_on_floor() and charging == supports, "En el apoyo %d de un bunny hop, sí (%d de %d pasos)" % [hop, charging, supports])
		check(Controller.Shove.is_charging(player) == (player.bhop_chain_count > 0), "Y en el aire, si ya encadena")
	# Al dejar de saltar vuelve a ser una carrera.
	await until(func() -> bool: return player.is_on_floor(), 2.0)
	check(Controller.Shove.is_charging(player), "Recién caído del último, también")
	await frames(20)
	check(Controller.Shove.is_charging(player), "Y si sigue corriendo, sí")
	# En pleno vuelo de la cadena aparta a quien se cruza, y sigue saltando.
	for in_air in [true, false]:
		await open_floor()
		player.abilities.set_rank(Catalog.SHOVE, 3)
		input = player.movement_input
		input.move = Vector2(0, -1)
		input.set_held(&"sprint", true)
		await frames(40)
		for hop in 3:
			input.set_held(&"jump", true)
			await frames(6)
			input.set_held(&"jump", false)
			await until(func() -> bool: return not player.is_on_floor(), 0.5)
			if hop < 2:
				await until(func() -> bool: return player.is_on_floor(), 2.0)
		check(player.bhop_chain_count > 0, "Encadena (%d)" % player.bhop_chain_count)
		if not in_air:
			await until(func() -> bool: return player.is_on_floor(), 2.0)
			input.set_held(&"jump", true)
		var pace: float = player.get_horizontal_speed()
		var rival := spawn(Vector3(player.global_position.x + 0.1, player.global_position.y - 0.05 if in_air else 0.0, player.global_position.z - 1.3), PI)
		await frames(5)
		input.set_held(&"jump", false)
		await frames(10)
		check(pushed == [rival], "%s de un bunny hop empuja (%d)" % ["En el aire" if in_air else "En el apoyo", pushed.size()])
		check(player.get_horizontal_speed() > pace * 0.85 and not player.is_stumbling, "Y no pierde el paso (%.1f de %.1f m/s)" % [player.get_horizontal_speed(), pace])
	# La esquiva frontal enlaza con el bunny hop, pero al salir de ella se corre.
	await open_floor()
	player.abilities.set_rank(Catalog.SHOVE, 3)
	player.movement_input.move = Vector2(0, -1)
	player.movement_input.set_held(&"sprint", true)
	await frames(40)
	player.movement_input.tap(&"jump")
	check(await until(func() -> bool: return player.is_dashing, 0.3), "Esquiva hacia delante")
	check(await until(func() -> bool: return not player.is_dashing and player.is_on_floor(), 1.0), "Y termina corriendo")
	await frames(2)
	check(player.bhop_chain_count == 1 and Controller.Shove.is_charging(player), "Al salir de la esquiva frontal, sí")
	# Cuesta arriba también se corre.
	await open_floor()
	player.abilities.set_rank(Catalog.SHOVE, 1)
	var slope := box(Vector3.ZERO, Vector3(6, 1, 30))
	slope.rotation.x = deg_to_rad(20)
	slope.position = Vector3(0, -0.5, -4) + Vector3(0, sin(slope.rotation.x), -cos(slope.rotation.x)) * 15.0
	await frames(5)
	var uphill := spawn(Vector3(0, 1.6, -8), PI)
	await frames(30)
	await run_through(uphill)
	check(pushed == [uphill], "Subiendo una rampa también empuja (%d)" % pushed.size())


# =============================================================================
# ESQUIVAS
# =============================================================================

## Todas las esquivas empujan: a cada lado, atrás, la frontal y el paso en guardia.
func _dashes() -> void:
	var cases := {
		"izquierda": [Vector2.LEFT, [], Vector3(-1.3, 0, 0)],
		"derecha": [Vector2.RIGHT, [], Vector3(1.3, 0, 0)],
		"atrás": [Vector2.DOWN, [], Vector3(0, 0, 1.3)],
		"frontal": [Vector2.UP, [&"sprint"], Vector3(0, 0, -1.4)],
		"en guardia": [Vector2.RIGHT, [&"block-aim"], Vector3(1.1, 0, 0)],
		"en guardia, pegados": [Vector2.RIGHT, [&"block-aim"], Vector3(1.0, 0, 0)],
	}
	for rank in [0, 2]:
		for name: String in cases:
			await open_floor()
			player.abilities.set_rank(Catalog.SHOVE, rank)
			var rival := spawn(cases[name][2], PI)
			await frames(20)
			var start := rival.global_position
			for held: StringName in cases[name][1]:
				player.movement_input.set_held(held, true)
			await frames(20 if name.begins_with("en guardia") else 0)
			player.movement_input.move = cases[name][0]
			player.movement_input.tap(&"jump")
			await frames(1)
			player.movement_input.move = Vector2.ZERO
			var dashed: bool = player.is_dashing
			var fastest := 0.0
			var stumbled := false
			var closest := INF
			for i in 40:
				await physics_frame
				dashed = dashed or player.is_dashing
				closest = minf(closest, (rival.global_position - player.global_position).slide(Vector3.UP).length())
				fastest = maxf(fastest, rival.get_horizontal_speed())
				stumbled = stumbled or player.is_stumbling
			player.movement_input.release_all()
			await frames(60)
			var tag := "%s, nivel %d" % [name, rank]
			check(dashed, "Esquiva: %s" % tag)
			if rank == 0:
				check(pushed.is_empty(), "Sin la habilidad no empuja: %s" % tag)
				continue
			check(pushed == [rival], "Empuja una vez: %s (%d)" % [tag, pushed.size()])
			check(not stumbled and player.posture.ratio() == 1.0, "Sin tropezar: %s" % tag)
			check(start.distance_to(rival.global_position) > 0.5, "Lo aparta: %s (%.2f m, %.1f m/s)" % [tag, start.distance_to(rival.global_position), fastest])
			check(player.get_collision_exceptions().is_empty(), "Vuelven a chocar: %s" % tag)
			check(closest > 0.45, "No se mete dentro de él: %s (%.2f m entre centros)" % [tag, closest])
	await _dash_cases()


## Esquivas que antes acababan en choque.
func _dash_cases() -> void:
	# Recién golpeado: la esquiva sale igual, así que también aparta.
	await open_floor()
	player.abilities.set_rank(Catalog.SHOVE, 1)
	var rival := spawn(Vector3(1.4, 0, 0), PI)
	await frames(20)
	player._melee.stagger_left = 0.3
	await _dash(Vector2.RIGHT)
	check(pushed == [rival] and player.posture.ratio() == 1.0, "Esquivar recién golpeado aparta (%d empujones, postura %.2f)" % [pushed.size(), player.posture.ratio()])
	# Dos seguidas contra el mismo: la segunda no se estrella.
	await open_floor()
	player.abilities.set_rank(Catalog.SHOVE, 1)
	rival = spawn(Vector3(1.3, 0, 0), PI)
	await frames(20)
	await _dash(Vector2.RIGHT, 27)
	check(pushed.size() == 1, "Una esquiva, un empujón (%d)" % pushed.size())
	rival.respawn(player.global_position + Vector3(-1.3, 0, 0), PI)
	await _dash(Vector2.LEFT)
	check(pushed.size() == 2 and player.posture.ratio() == 1.0, "La segunda también aparta (%d empujones, postura %.2f)" % [pushed.size(), player.posture.ratio()])
	# Quien se está levantando no se puede empujar, pero tampoco te frena.
	for sprinting in [true, false]:
		await open_floor()
		player.abilities.set_rank(Catalog.SHOVE, 1)
		rival = spawn(Vector3(0, 0, -5) if sprinting else Vector3(1.4, 0, 0), PI)
		await frames(20)
		rival.knock_down(Vector3.ZERO)
		check(await until(func() -> bool: return rival.is_getting_up, 8.0), "Se levanta")
		if sprinting:
			var out := await run_through(rival, true, 1.3)
			check(not out.stumbled and out.slowest > 4.0, "Corriendo pasa junto a quien se levanta (%.1f m/s)" % out.slowest)
		else:
			player.global_position = rival.global_position + Vector3(-1.4, 0, 0)
			await _dash(Vector2.RIGHT)
		check(pushed.is_empty() and player.posture.ratio() == 1.0, "Sin empujarlo ni chocar (postura %.2f)" % player.posture.ratio())
		await frames(120)
		check(player.get_collision_exceptions().is_empty(), "Y luego vuelven a chocar")
	# Con un muro a un lado, lo aparta hacia el otro.
	for offset in [0.0, 0.3]:
		await open_floor()
		player.abilities.set_rank(Catalog.SHOVE, 1)
		box(Vector3(0.3 + 0.5 + 0.03 + 0.25, 1.5, -8), Vector3(0.5, 3, 20))
		player.global_position.x = 0.3 - offset
		rival = spawn(Vector3(0.3, 0, -4), PI)
		await frames(20)
		var out := await run_through(rival)
		check(pushed == [rival] and out.side < -0.5, "Con un muro a la derecha sale por la izquierda (%.2f m)" % out.side)
		check(not out.stumbled, "Y sin tropezar")


## Esquiva hacia `move` y espera `after` pasos.
func _dash(move: Vector2, after := 60) -> void:
	player.movement_input.move = move
	player.movement_input.tap(&"jump")
	await frames(1)
	player.movement_input.move = Vector2.ZERO
	await frames(after)


# =============================================================================
# TELEQUINESIS
# =============================================================================

## Apunta a `other` y pulsa F.
func lift(other: CharacterBody3D) -> void:
	await aim_at(other)
	player.movement_input.tap(&"function")
	await frames(2)


func _telekinesis() -> void:
	var hurt: Array[float] = []
	for rank in [1, 2, 3]:
		var row: Dictionary = Catalog.values(Catalog.TELEKINESIS, rank)
		var tag := "nivel %d" % rank
		await open_floor()
		player.abilities.set_rank(Catalog.TELEKINESIS, rank)
		check(player.abilities.owned() == [Catalog.TELEKINESIS], "Se desbloquea al comprarla (%s)" % tag)
		player._off_hand.choose(OffHand.TELEKINESIS)
		var rival := spawn(Vector3(0, 0, -(float(row.range) + 0.5)), PI)
		await frames(8)
		await lift(rival)
		check(player._tk.held == null and not rival.is_lifted, "No llega más allá de %d m (%s)" % [row.range, tag])
		rival.global_position.z = -(float(row.range) - 0.5)
		await frames(4)
		await lift(rival)
		check(player._tk.character == rival, "Levanta a %.1f m (%s)" % [row.range - 0.5, tag])
		await frames(100)
		var before: float = player.concentration
		await frames(60)
		near(before - player.concentration, 4.0 * (1.0 + rival._ragdoll.total_mass() / 25.0) * float(row.cost), 0.02, "Concentración por segundo (%s)" % tag)
		# Contra un muro, a la vista de frente.
		box(Vector3(0, 3, -10), Vector3(14, 6, 1))
		player.camera_mount.rotation.x = 0.0
		await frames(40)
		before = player.concentration
		player.movement_input.tap(&"throw_object")
		near(before - player.concentration, 16.0 * float(row.cost), 0.001, "Lanzar cuesta (%s)" % tag)
		check(player._tk.held == null, "Sale lanzado (%s)" % tag)
		await frames(1)
		near(rival._ragdoll.center_velocity().length(), 12.0 * float(row.throw), 0.5, "Velocidad al lanzarlo (%s)" % tag)
		await frames(70)
		hurt.append(rival.vitality.max_vitality - rival.vitality.available())
		# Un objeto.
		var crate := RigidBody3D.new()
		var collider := CollisionShape3D.new()
		collider.shape = BoxShape3D.new()
		crate.add_child(collider)
		crate.mass = 10.0
		crate.position = Vector3(3, 1, -3)
		stage.add_child(crate)
		await frames(2)
		player._tk.grab(crate, player._tk_chest())
		near(player._tk.hold_cost(), 4.0 * 1.4 * float(row.cost), 0.001, "Sostener 10 kg (%s)" % tag)
		player._tk.throw(crate.global_position + Vector3(5, 0, -5))
		near(crate.linear_velocity.length(), 17.0 * float(row.throw), 0.01, "Un objeto de 10 kg (%s)" % tag)
	print("  daño al estrellar a alguien, por nivel: ", hurt.map(func(value: float) -> String: return "%.0f" % value))
	for rank in [1, 2]:
		check(hurt[rank] > hurt[rank - 1] + 2.0, "Con más nivel, estrellarlo duele más (%.1f y %.1f)" % [hurt[rank - 1], hurt[rank]])
	check(hurt[0] > 8.0 and hurt[2] < 45.0, "Ni al máximo tumba de un golpe a un bot entero (%.1f)" % hurt[2])
	player.abilities.set_rank(Catalog.TELEKINESIS, 0)
	check(player._tk.upgrade.is_empty() and not player._off_hand.available(OffHand.TELEKINESIS, &"unarmed", player.inventory), "Sin niveles queda bloqueada")
	await _bowling()
	await _over_the_wall()


## Lanzar a uno contra otro: si el segundo cae, la baja es de quien lanzó.
func _bowling() -> void:
	await open_arena(Melee, 3)
	for brain in arena.brains:
		brain.process_mode = Node.PROCESS_MODE_DISABLED
		brain.input.release_all()
	var thrown: CharacterBody3D = arena.brains[0].body
	var hit: CharacterBody3D = arena.brains[1].body
	var third: CharacterBody3D = arena.brains[2].body
	for tag: String in ["entero", "sin vida de antes", "y caen los dos"]:
		var both := tag == "y caen los dos"
		# Si lo primero que llega es un brazo, lo tira sin herirlo: hay que repetir.
		for attempt in 6:
			for body: CharacterBody3D in [thrown, hit, third]:
				arena._revive(body)
			for body in arena.fighters:
				arena.knockouts[body] = 0
				arena.falls[body] = 0
			player.global_position = Vector3(0, 0.1, 6)
			player.rotation.y = 0.0
			player.concentration = player.max_concentration
			thrown.global_position = Vector3(0, 0.1, 2)
			hit.global_position = Vector3(0, 0.1, -1.5)
			third.global_position = Vector3(8, 0.1, 8)
			learn(Catalog.TELEKINESIS, 1)
			await frames(30)
			if tag == "sin vida de antes":
				thrown.take_damage(0.0, 500.0)
				await frames(60)
			await aim_at(thrown)
			player.movement_input.tap(&"function")
			await frames(60)
			check(player._tk.character == thrown, "Lo levanta (%s)" % tag)
			await aim_at(hit)
			await frames(20)
			# Otro lo venía golpeando, pero no es quien lo tumba.
			arena._note_hit(hit, third)
			hit.vitality.trauma = hit.vitality.max_vitality - 5.0
			if both:
				thrown.vitality.trauma = thrown.vitality.max_vitality - 3.0
			player.movement_input.tap(&"throw_object")
			if await until(func() -> bool: return not hit.vitality.is_conscious() and not (both and thrown.vitality.is_conscious()), 1.5):
				break
		await frames(10)
		check(arena.falls[hit] == 1 and (arena.falls[thrown] == 1) == (tag != "entero"), "Cae quien debe (%s): %d y %d" % [tag, arena.falls[hit], arena.falls[thrown]])
		check(arena.knockouts[player] == (2 if both else 1) and arena.knockouts[third] == 0,
			"Las bajas son de quien lanzó, %s: %d suyas y %d del tercero" % [tag, arena.knockouts[player], arena.knockouts[third]])
		check(arena.score_of(player) == arena.knockouts[player], "Y cuentan para mejorar (%s)" % tag)
	# También si el lanzado queda fuera de combate por el camino.
	for body: CharacterBody3D in [thrown, hit]:
		arena._revive(body)
	arena.knockouts[player] = 0
	arena._note_hit(thrown, player)
	thrown.take_damage(500.0)
	await frames(3)
	hit.struck_by.emit(thrown)
	hit.take_damage(500.0)
	await frames(3)
	check(arena.knockouts[player] == 2, "Cuenta aunque el lanzado cayera antes de llegar (%d)" % arena.knockouts[player])
	# Si el cuerpo le cae encima a quien lo lanzó, no se apunta a sí mismo.
	arena._revive(thrown)
	arena._note_hit(player, third)
	arena._note_hit(thrown, player)
	player.struck_by.emit(thrown)
	check(arena.attacker_of(player, 5.0) == third, "Su propio lanzamiento no le quita la baja a otro")


## Desde la galería se puede lanzar a alguien por encima del muro: es un derribo.
func _over_the_wall() -> void:
	await open_arena(Guns, 1)
	var bot: CharacterBody3D = arena.brains[0].body
	arena.brains[0].process_mode = Node.PROCESS_MODE_DISABLED
	arena.brains[0].input.release_all()
	player.global_position = Vector3(-18.85, 2.0, 0)
	player.rotation.y = 0.0
	bot.global_position = Vector3(-18.85, 2.0, -4)
	learn(Catalog.TELEKINESIS, 1)
	await frames(30)
	await lift(bot)
	await frames(18)
	check(player._tk.character == bot, "Lo levanta en la galería")
	player.concentration = player.max_concentration
	for i in 90:
		player.rotation.y = lerp_angle(player.rotation.y, PI / 2, 0.1)
		player.camera_mount.rotation.x = lerpf(player.camera_mount.rotation.x, 0.75, 0.1)
		await physics_frame
	player.movement_input.tap(&"throw_object")
	check(await until(func() -> bool: return arena.falls[bot] == 1, 5.0), "Sale del mapa y cuenta como caída")
	await frames(3)
	check(bot.global_position.y < arena.VOID_HEIGHT and arena.knockouts[player] == 1, "Fuera del muro, y el derribo es de quien lo lanzó")
	check(await until(func() -> bool: return bot.vitality.is_conscious(), arena.bot_respawn_delay + 1.0), "Reaparece")
	await frames(20)
	check(bot.global_position.y > -0.5 and arena.falls[bot] == 1 and arena.knockouts[player] == 1, "En el mapa y contado una sola vez")


# =============================================================================
# SUPERREFLEJO
# =============================================================================

const Rocket = preload("res://scripts/player/weapons/rocket.gd")
const Grenade = preload("res://scripts/player/weapons/grenade.gd")
const Pickup = preload("res://scripts/inventory/item_pickup.gd")
const Impact = preload("res://scripts/inventory/thrown_impact.gd")
const GunData = preload("res://scripts/player/weapons/gun_catalog.gd")
const SHOT_MASK := 1 | 2


## El jugador en guardia y un tirador a `distance` metros, que lo mira.
func _standoff(rank: int, distance := 8.0) -> CharacterBody3D:
	await open_floor()
	var rival := spawn(Vector3(0, 0, -distance), PI)
	player.abilities.set_rank(Catalog.SUPER_REFLEX, rank)
	player.movement_input.set_held(&"block-aim", true)
	await frames(30)
	check(player._melee.guard.active, "En guardia")
	return rival


## Una bala de `gun` desde el pecho de `from` al de `to`.
func _shoot(from: CharacterBody3D, to: CharacterBody3D, gun := &"pistol") -> void:
	var chest := Controller.chest_of(from)
	from._weapons.fire_line(chest, chest, Controller.chest_of(to), GunData.GUNS[gun])


func _hurt(body: CharacterBody3D) -> float:
	return body.vitality.max_vitality - body.vitality.available()


func _reflex() -> void:
	check(Catalog.SUPER_REFLEX not in Catalog.ACTIVE, "Actúa solo: no se elige con la rueda")
	var rival := await _standoff(0)
	_shoot(rival, player)
	await frames(3)
	check(_hurt(player) > 17.0, "Sin la habilidad, la guardia no para una bala")
	for rank in [1, 2, 3]:
		rival = await _standoff(rank)
		_shoot(rival, player)
		await frames(3)
		check(_hurt(player) == 0.0, "Nivel %d: la bala no llega" % rank)
		near(player.max_concentration - player.concentration, [9.0, 6.75, 4.5][rank - 1], 0.01, "Lo que cuesta")
		near(_hurt(rival), [0.0, 9.0, 18.0][rank - 1], 0.4, "Nivel %d: lo que vuelve" % rank)
		check(landed == ([] if rank == 1 else [rival]), "Y cuenta como disparo propio")
	# Sin guardia, por la espalda o sin concentración, entra.
	player.movement_input.set_held(&"block-aim", false)
	await frames(20)
	_shoot(rival, player)
	await frames(3)
	check(_hurt(player) > 17.0, "Con la guardia baja, hiere")
	rival = await _standoff(3)
	# Colgado a la espalda, el escudo pararía la bala.
	player.inventory.remove(&"shield")
	player.rotate_y(PI)
	await frames(2)
	_shoot(rival, player)
	await frames(3)
	near(_hurt(player), 22.5, 0.4, "Por la espalda hiere más")
	check(player.concentration == player.max_concentration, "Y no gasta")
	rival = await _standoff(3)
	player.concentration = 1.0
	_shoot(rival, player)
	await frames(3)
	check(_hurt(player) > 17.0 and _hurt(rival) == 0.0, "Sin concentración, hiere")
	# Entre dos con la habilidad, la bala no va y viene.
	rival = await _standoff(3)
	rival.abilities.set_rank(Catalog.SUPER_REFLEX, 3)
	rival.movement_input.set_held(&"block-aim", true)
	await frames(20)
	_shoot(rival, player)
	await frames(6)
	check(_hurt(player) == 0.0 and _hurt(rival) == 0.0, "Devuelta a otro que desvía, se pierde")
	near(rival.max_concentration - rival.concentration, 4.5, 0.01, "Cada uno paga una vez")
	# De un disparo real: el arma del rival, con su cadencia, y él cae por sus propias balas.
	rival = await _standoff(3)
	rival.inventory.add(&"shotgun")
	rival.equip(&"shotgun")
	rival.vitality.take_damage(0.0, 60.0)
	await frames(60)
	rival.movement_input.tap(&"attack")
	await frames(30)
	check(rival._weapons.ammo[&"shotgun"] == 5 and _hurt(player) == 0.0, "Aparta la perdigonada entera")
	check(rival.vitality.is_dead(), "Y quien disparó cae con ella (%.0f)" % _hurt(rival))
	await _reflex_projectiles()


func _reflex_projectiles() -> void:
	# El cohete es el del redentor. Aquí se mide el desvío, no la explosión: con sus 10 m
	# de radio, devuelto al rival alcanzaría también al jugador.
	var round: Dictionary = GunData.GUNS[&"redeemer"].duplicate()
	round.radius = 4.2
	for rank in [0, 1, 3]:
		var rival := await _standoff(rank, 10.0)
		var rocket := Rocket.new()
		stage.add_child(rocket)
		rocket.launch(rival, Controller.chest_of(rival), Controller.chest_of(player), round, SHOT_MASK, Callable())
		await frames(80)
		if rank == 0:
			check(_hurt(player) > 50.0, "Sin la habilidad, el cohete estalla en la guardia")
		else:
			check(_hurt(player) == 0.0, "Nivel %d: el cohete no estalla encima (%.0f)" % [rank, _hurt(player)])
			near(player.max_concentration - player.concentration, 42.0 if rank == 1 else 21.0, 0.01, "Desviar un cohete")
			check((_hurt(rival) > 50.0) == (rank == 3), "Nivel %d: %s" % [rank, "vuelve a quien lo lanzó" if rank == 3 else "se va a otro lado"])
	for rank in [0, 3]:
		var rival := await _standoff(rank, 10.0)
		var grenade := Grenade.new()
		stage.add_child(grenade)
		grenade.toss(rival, Controller.chest_of(rival), Controller.chest_of(player), SHOT_MASK, Callable())
		await frames(180)
		check((_hurt(player) > 0.0) == (rank == 0), "Granada, nivel %d: al jugador %.0f" % [rank, _hurt(player)])
		check((_hurt(rival) > 0.0) == (rank == 3), "Granada, nivel %d: al rival %.0f" % [rank, _hurt(rival)])
	for rank in [0, 3]:
		var rival := await _standoff(rank, 5.0)
		var item: RigidBody3D = Pickup.create(&"knife")
		stage.add_child(item)
		item.global_position = Controller.chest_of(player) + Vector3(0, 0.1, -2.5)
		item.linear_velocity = Vector3(0, 0.5, 14)
		Impact.arm(item, rival)
		await frames(60)
		check((_hurt(player) > 0.0) == (rank == 0), "Daga lanzada, nivel %d: al jugador %.0f" % [rank, _hurt(player)])
		check((_hurt(rival) > 0.0) == (rank == 3), "Daga lanzada, nivel %d: al rival %.0f" % [rank, _hurt(rival)])
	# La granada propia que vuelve de un rebote se aparta, no se manda hacia uno mismo.
	await _standoff(3)
	var own := Grenade.new()
	stage.add_child(own)
	own.toss(player, Controller.chest_of(player) + Vector3(0, 0, -5), Controller.chest_of(player), SHOT_MASK, Callable())
	own._fuse = 1.6
	await frames(60)
	check(player.concentration < player.max_concentration and own._velocity.dot(Vector3.FORWARD) > 0.0, "La granada propia se aparta")
	own.free()
	# Lo pesado pide más concentración de la que hay.
	await _standoff(3)
	check(player.deflect_projectile(Vector3.BACK, Controller.chest_of(player), 40.0 * 8.0, null) == Vector3.ZERO
		and player.concentration == player.max_concentration, "Una caja de 40 kg no se desvía")
	player.movement_input.set_held(&"block-aim", false)


# =============================================================================
# ESCUDO DE ENERGÍA
# =============================================================================

## Cubre como el escudo de acero, pero lo paga la concentración.
func _force_shield() -> void:
	for rank in [1, 2, 3]:
		await open_floor()
		# Sin el de acero, que a la espalda también para balas.
		player.inventory.remove(&"shield", 1)
		learn(Catalog.FORCE_SHIELD, rank)
		var row := Catalog.values(Catalog.FORCE_SHIELD, rank)
		await frames(5)
		check(not player.abilities.shield_raised and not player._off_hand_pose.force.visible, "Elegido no se ve hasta cubrirse")
		check(player._off_hand.hand_free, "Ni ocupa la mano")
		player.movement_input.set_held(&"block-aim", true)
		await frames(20)
		check(player.abilities.shield_raised and player._melee.guard.shield and player._off_hand_pose.force.visible, "El clic derecho lo levanta")
		var middle: Vector3 = player.to_local(player._off_hand_pose.force.to_global(Vector3(0, 0.06, -0.17)))
		check(middle.z < -0.35 and middle.y > 0.9 and absf(middle.x) < 0.3, "Delante del pecho (%s)" % middle)
		# Mantenerlo gasta concentración, y nada de estamina.
		player.concentration = player.max_concentration
		await frames(60)
		near(player.max_concentration - player.concentration, row.drain, 0.3, "Nivel %d: un segundo en alto" % rank)
		check(player.stamina == player.max_stamina, "La estamina no se toca")
		# Una bala.
		var chest: Vector3 = player.global_position + Vector3(0, 1.2, -0.3)
		var had: float = player.concentration
		check(player.receive_shot(Vector3.BACK, chest, 18.0, 3.0) != null and player.vitality.wounds == 0.0, "Para la bala")
		near(had - player.concentration, 3.0 * Catalog.SHOT_STAMINA * row.cost, 0.3, "Nivel %d: lo que cuesta" % rank)
		check(player.receive_shot(Vector3.FORWARD, chest, 1.0, 0.1) == null, "Por la espalda, no")
		player.movement_input.set_held(&"block-aim", false)
		await frames(20)
		check(not player.abilities.shield_raised and not player._off_hand_pose.force.visible, "Al soltar desaparece")
		check(player.receive_shot(Vector3.BACK, chest, 1.0, 0.1) == null, "Y ya no para nada")
	# Un golpe: sin daño, y desde más de lado que con los brazos.
	await open_floor()
	learn(Catalog.FORCE_SHIELD, 1)
	var rival := spawn(Vector3(0, 0, -1.2), PI)
	await frames(5)
	var results := []
	rival._melee.hit_landed.connect(func(_who: Node3D, result: int) -> void: results.append(result))
	player.movement_input.set_held(&"block-aim", true)
	await frames(30)
	player.concentration = player.max_concentration
	rival.movement_input.tap(&"attack")
	await frames(30)
	check(results == [Guard.Result.BLOCKED] and player.vitality.trauma == 0.0, "Para el puñetazo entero (%s)" % [results])
	check(player.max_concentration - player.concentration > Catalog.RANKS[Catalog.FORCE_SHIELD][0].drain * 0.5 + 2.0, "Y lo paga la concentración")
	check(player.stamina == player.max_stamina, "No la estamina")
	var ahead := Vector3.FORWARD
	check(player._melee.guard.covers(ahead, ahead.rotated(Vector3.UP, deg_to_rad(110.0))), "Cubre el mismo arco que el de acero")
	check(player._melee.back_damage(-ahead) == 1.5, "No pesa: por la espalda, lo normal")
	check(is_inf(player.turn_limit()), "Ni frena el giro")
	# F golpea con él; en guardia, sin bajarla.
	await frames(40)
	var strikes := []
	player._melee.strike_started.connect(func(kind: int, _cut: int) -> void: strikes.append(kind))
	var stood: Vector3 = rival.global_position
	player.concentration = player.max_concentration
	player.movement_input.tap(&"function")
	await frames(30)
	check(strikes == [Strikes.Kind.BASH] and player._melee.guard.active, "F golpea sin bajarlo (%s)" % [strikes])
	check(rival.global_position.distance_to(stood) > 0.1, "Y aparta al rival")
	check(player.max_concentration - player.concentration > Catalog.FORCE_BASH, "También se paga")
	player.movement_input.set_held(&"block-aim", false)
	# Se agota: se deshace, avisa y la guardia queda en la de siempre.
	await open_floor()
	learn(Catalog.FORCE_SHIELD, 1)
	player.concentration = 7.0
	player.movement_input.set_held(&"block-aim", true)
	await frames(20)
	check(player.abilities.shield_raised, "Con poco también se levanta")
	check(await until(func() -> bool: return not player.abilities.shield_raised, 2.0), "Sin concentración se deshace")
	check(refusals == [Refusal.CONCENTRATION] and not player._melee.guard.active, "Y avisa %s" % [refusals])
	player.movement_input.set_held(&"block-aim", false)
	await frames(2)
	player.concentration = 1.0
	player.movement_input.set_held(&"block-aim", true)
	await frames(10)
	check(player._melee.guard.active and not player._melee.shield, "Queda cubrirse con los brazos")
	player.movement_input.set_held(&"block-aim", false)
	await frames(20)
	refusals.clear()
	player.concentration = 1.0
	player.movement_input.tap(&"function")
	await frames(3)
	check(refusals == [Refusal.CONCENTRATION] and not player._melee.strike.is_busy(), "Tampoco se golpea con él")
	# Una bala que no puede pagar lo rompe y entra.
	await open_floor()
	learn(Catalog.FORCE_SHIELD, 1)
	player.movement_input.set_held(&"block-aim", true)
	await frames(20)
	player.concentration = 6.0
	check(player.receive_shot(Vector3.BACK, player.global_position + Vector3(0, 1.2, -0.3), 18.0, 3.0) == null, "La que no puede pagar pasa")
	check(player.vitality.wounds > 0.0 and not player._melee.guard.active, "Hiere y rompe la guardia")
	player.movement_input.set_held(&"block-aim", false)
	# Con un arma de dos manos flota delante; con una de fuego, además, se apunta.
	for weapon: StringName in [&"staff", &"rifle", &"pistol"]:
		await open_floor()
		if not player.inventory.has(weapon):
			player.inventory.add(weapon)
		learn(Catalog.FORCE_SHIELD, 1)
		player.movement_input.tap(weapon)
		await frames(60)
		check(player._weapons.equipped == weapon and player.abilities.selected == Catalog.FORCE_SHIELD, "Convive con %s" % weapon)
		player.movement_input.set_held(&"block-aim", true)
		await frames(20)
		check(player.abilities.shield_raised and player._off_hand_pose.force.visible, "Y lo levanta (%s)" % weapon)
		if weapon == &"staff":
			player.movement_input.tap(&"function")
			await frames(6)
			check(player._melee.strike.is_busy() and player._melee.strike.kind == Strikes.Kind.BASH, "Golpea con él")
			await frames(50)
			check(player._melee.guard.active, "Y sigue cubierto")
		if weapon != &"staff":
			check(player._weapons.pose.aim > 0.9, "Apuntando a la vez (%s)" % weapon)
			var ammo: int = player._weapons.ammo[weapon]
			player.movement_input.tap(&"attack")
			await frames(8)
			check(player._weapons.ammo[weapon] < ammo and player.abilities.shield_raised, "Dispara cubierto (%s)" % weapon)
		player.movement_input.set_held(&"block-aim", false)
		await frames(10)
	# Se ve: no sirve para seguir invisible.
	await open_floor()
	player.abilities.set_rank(Catalog.FORCE_SHIELD, 1)
	player.abilities.set_rank(Catalog.INVISIBILITY, 1)
	await cast(Catalog.INVISIBILITY)
	check(player.abilities.invisible, "Invisible")
	await frames(30)
	player._off_hand.choose(Catalog.FORCE_SHIELD)
	await frames(2)
	check(player.abilities.invisible, "Elegirlo no te delata")
	player.movement_input.set_held(&"block-aim", true)
	await frames(5)
	check(not player.abilities.invisible and ghostly(player) == 0, "Levantarlo, sí")
	player.movement_input.set_held(&"block-aim", false)
	# El de acero a la espalda sigue parando lo que llega por detrás, sin gastar.
	await open_floor()
	player.inventory.add(&"shield")
	learn(Catalog.FORCE_SHIELD, 1)
	player.movement_input.set_held(&"block-aim", true)
	await frames(20)
	if player._gear.pieces.has(&"shield") and player._gear.pieces[&"shield"].visible:
		var left: float = player.concentration
		var back: Vector3 = player.global_position + Vector3(0, 1.2, 0.3)
		check(player.receive_shot(Vector3.FORWARD, back, 18.0, 3.0) != null and player.concentration == left, "El de la espalda, gratis")
	player.movement_input.set_held(&"block-aim", false)


# =============================================================================
# SÚPER DASH
# =============================================================================

## Mantiene F `held` pasos y la suelta. Devuelve lo que recorrió hasta acabar el impulso.
func super_dash(held: int) -> float:
	var from: Vector3 = player.global_position
	player.movement_input.set_held(&"function", true)
	await frames(held)
	player.movement_input.set_held(&"function", false)
	await frames(2)
	await until(func() -> bool: return not player.abilities.dash.active, 2.0)
	return (player.global_position - from).length()


func _super_dash() -> void:
	for rank in [1, 2, 3]:
		await open_floor()
		learn(Catalog.SUPER_DASH, rank)
		var row := Catalog.values(Catalog.SUPER_DASH, rank)
		player.concentration = player.max_concentration
		near(await super_dash(60), row.distance, 0.8, "Alcance cargado al nivel %d" % rank)
		near(player.max_concentration - player.concentration, row.cost, 0.6, "Y lo que gasta")
		check(player.global_position.z < -5.0 and absf(player.global_position.x) < 0.2, "Hacia donde mira")
		check(await until(func() -> bool: return player.get_horizontal_speed() < 0.5, 0.7), "Y frena enseguida")
	# Un toque es corto y barato.
	await open_floor()
	learn(Catalog.SUPER_DASH, 1)
	near(await super_dash(1), 3.6, 0.9, "Un toque")
	check(player.max_concentration - player.concentration < 14.0, "Y gasta poco")
	# Sin concentración para la carga entera, se queda en lo que alcance.
	await open_floor()
	learn(Catalog.SUPER_DASH, 1)
	player.concentration = 20.0
	player._concentration_pool.recovery_left = 9.0
	var short: float = await super_dash(60)
	check(short > 3.0 and short < 7.0 and player.concentration < 3.0, "La carga se para donde llega la concentración: %.1f" % short)
	refusals.clear()
	player.concentration = 5.0
	player._concentration_pool.recovery_left = 9.0
	await cast_poor()
	check(Refusal.CONCENTRATION in refusals, "Sin el mínimo no sale")
	# Cargando no gasta, y un golpe la corta.
	await open_floor()
	learn(Catalog.SUPER_DASH, 1)
	player.movement_input.set_held(&"function", true)
	await frames(20)
	check(player.abilities.dash.charging and player.concentration == player.max_concentration, "Cargar no gasta")
	player._off_hand.choose(OffHand.FREE)
	await frames(2)
	player.movement_input.set_held(&"function", false)
	await frames(4)
	check(not player.abilities.dash.active and player.concentration == player.max_concentration, "Cambiar de mano la anula")
	# Hacia arriba despega, y en el aire también sale.
	await open_floor()
	learn(Catalog.SUPER_DASH, 1)
	player.camera_mount.rotation.x = 0.6
	await frames(4)
	await super_dash(60)
	check(player.global_position.y > 2.5, "Mirando arriba, sube: %.1f m" % player.global_position.y)
	player.concentration = player.max_concentration
	player.camera_mount.rotation.x = 0.0
	var height: float = player.global_position.y
	await super_dash(12)
	check(player.global_position.y > height - 1.2, "Otra vez en el aire, sin caer mientras dura")
	# Contra un muro se estrella.
	await open_floor()
	box(Vector3(0, 2, -6), Vector3(8, 4, 0.5))
	learn(Catalog.SUPER_DASH, 1)
	await super_dash(60)
	check(await until(func() -> bool: return player.is_knocked_down, 0.6), "Contra un muro acaba en el suelo")
	check(player.vitality.available() < player.vitality.max_vitality, "Y duele")
	# De refilón no.
	await open_floor()
	box(Vector3(1.2, 2, -6), Vector3(1.0, 4, 14)).rotation.y = 0.12
	learn(Catalog.SUPER_DASH, 1)
	await super_dash(60)
	await frames(20)
	check(not player.is_knocked_down and player.global_position.z < -7.0, "Rozando la pared sigue")
	# Arrolla a quien pille.
	await open_floor()
	var other := spawn(Vector3(0.1, 0, -4), PI)
	await frames(6)
	learn(Catalog.SUPER_DASH, 1)
	var balance: float = other.balance.ratio()
	await super_dash(60)
	check(other in pushed and player.global_position.z < -7.0, "Pasa por donde estaba")
	check(other.is_stumbling or other.is_knocked_down or other.balance.ratio() < balance - 0.2, "Y lo aparta")
	check(not player.is_knocked_down, "Sin caerse él")
