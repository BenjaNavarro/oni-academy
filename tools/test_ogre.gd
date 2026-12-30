extends SceneTree
## godot --headless --fixed-fps 60 --script tools/test_ogre.gd [-- cuerpo | pose | golpes | agarre | canon | bandos | arena]
## Modo ogro: tamaño, giro lento, lo que no sabe hacer, sus pisadas y sus poses, zarpazo, mazazo y su onda, y las arenas
## con el ogro en cada bando.

const PlayerScene = preload("res://scenes/player.tscn")
const Keys = preload("res://scripts/bots/bot_input.gd")
const Ogre = preload("res://scripts/player/ogre/ogre_catalog.gd")
const Melee = preload("res://scripts/player/melee/melee_catalog.gd")
const Abilities = preload("res://scripts/player/abilities/ability_catalog.gd")
const Rules = preload("res://scripts/arena/arena_rules.gd")
const Pickup = preload("res://scripts/shooter/shooter_pickup.gd")
const Upgrades = preload("res://scripts/progression/progression_catalog.gd")

var failures := 0
var checks := 0
var stage: Node3D
var ogre
var arena


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(7)
	var only := OS.get_cmdline_user_args()
	for section in [["cuerpo", _body], ["pose", _poses], ["golpes", _strikes], ["agarre", _grabs], ["canon", _guns], ["salto", _leaps], ["bandos", _sides], ["arena", _arenas]]:
		if only.is_empty() or section[0] in only:
			await section[1].call()
	print("Ogro. Comprobaciones: ", checks, ". Fallos: ", failures)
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


func spawn(at: Vector3, yaw := 0.0, big := false, guns := false) -> CharacterBody3D:
	var body: CharacterBody3D = PlayerScene.instantiate()
	var keys := Keys.new()
	body.add_child(keys)
	body.movement_input = keys
	body.position = at
	body.rotation.y = yaw
	# La escena viene al doble; todos los mapas la ponen a escala 1.
	body.scale = Vector3.ONE
	body.starting_items = {}
	body.is_ogre = big
	body.is_juggernaut = guns
	stage.add_child(body)
	return body


func open(guns := false) -> void:
	if stage:
		stage.free()
	stage = Node3D.new()
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	shape.shape = box
	ground.add_child(shape)
	ground.position.y = -0.5
	stage.add_child(ground)
	root.add_child(stage)
	ogre = spawn(Vector3.ZERO, 0.0, true, guns)
	await frames(20)


# =============================================================================

func _body() -> void:
	await open()
	var human = spawn(Vector3(6, 0, 0))
	await frames(20)
	check(ogre.scale.is_equal_approx(Vector3.ONE * Ogre.SIZE), "Es más grande")
	check(is_equal_approx(ogre.vitality.max_vitality, human.vitality.max_vitality * Ogre.VITALITY), "Aguanta más")
	check(ogre.posture.max_posture > human.posture.max_posture * 2.0 and ogre.balance.max_posture > human.balance.max_posture * 2.0, "Cuesta más romperlo y tirarlo")
	check(is_inf(human.turn_limit()) and is_equal_approx(ogre.turn_limit(), Ogre.TURN), "Solo el ogro gira despacio con las manos vacías")
	# El ratón pide media vuelta en un cuadro: gira lo que puede y lo que sobra se pierde.
	var turned := 0.0
	for i in 60:
		turned += absf(ogre._limit_turn(PI))
		await physics_frame
	check(turned > Ogre.TURN * 0.8 and turned < Ogre.TURN * 1.2, "En un segundo gira unos 86°: %.0f°" % rad_to_deg(turned))

	ogre.movement_input.move = Vector2.UP
	human.movement_input.move = Vector2.UP
	ogre.movement_input.set_held(&"sprint", true)
	human.movement_input.set_held(&"sprint", true)
	await frames(90)
	check(ogre.get_horizontal_speed() < human.get_horizontal_speed() * 0.85, "Corre menos: %.1f frente a %.1f" % [ogre.get_horizontal_speed(), human.get_horizontal_speed()])
	# Lo que no sabe hacer.
	ogre.movement_input.tap(&"jump")
	await frames(3)
	check(not ogre.is_dodging and not ogre.is_dashing, "No esquiva")
	await until(func() -> bool: return ogre.is_on_floor(), 2.0)
	ogre.movement_input.release_all()
	await frames(20)
	ogre.movement_input.tap(&"prone")
	await frames(10)
	check(not ogre.is_prone and not ogre.is_diving, "Ni se tumba ni se lanza")
	ogre.movement_input.set_held(&"block-aim", true)
	await frames(10)
	check(not ogre._melee.guard.active, "No se cubre")
	ogre.movement_input.set_held(&"block-aim", false)
	ogre.inventory.add(&"katana")
	ogre.equip(&"katana")
	await frames(10)
	check(ogre._weapons.equipped == &"unarmed", "No empuña armas")
	ogre.abilities.set_rank(Abilities.LIGHTNING, 1)
	check(ogre.abilities.owned().is_empty() and not ogre.abilities.can_perform(Abilities.Acrobatics.ROLL), "Ni aprende poderes ni acrobacias")
	check(not human._takedown._can_be_taken(ogre), "No se lo agarra por la espalda")
	# Derribado cae como cualquiera, se levanta y sigue siendo grande.
	ogre.lose_balance(ogre.balance.max_posture * 2.0)
	ogre.knock_down(Vector3(0, 2, 3))
	await frames(30)
	check(ogre.is_knocked_down, "Sin equilibrio, cae")
	check(await until(func() -> bool: return not ogre.is_knocked_down and not ogre.is_getting_up, 9.0), "Y se levanta")
	check(ogre.scale.is_equal_approx(Vector3.ONE * Ogre.SIZE) and absf(ogre.global_position.y) < 0.2, "Del mismo tamaño y en el suelo")


# =============================================================================

## Lo que se ve: el esqueleto solo enseña la pose terminada al avisar de que se actualizó.
var seen := {}


func _watch_bones() -> void:
	var rig: Skeleton3D = ogre._rig()
	rig.skeleton_updated.connect(func() -> void:
		for bone in ["LeftToeBase", "RightToeBase", "LeftHandMiddle1", "RightHandMiddle1", "Head", "Hips"]:
			seen[bone] = rig.to_global(rig.get_bone_global_pose(rig.find_bone("mixamorig_" + bone)).origin))


## Anda así tres segundos. Devuelve los pasos que da, lo que patina el pie que pisa y lo más bajo
## que llega una punta.
func _gait(move: Vector2, run: bool) -> Array:
	var feet: Array = ogre._ogre_pose.feet.feet
	ogre.movement_input.move = move
	ogre.movement_input.set_held(&"sprint", run)
	await frames(60)
	var steps := 0
	var slip := 0.0
	var low := INF
	var before := [seen.LeftToeBase, seen.RightToeBase]
	var up := [feet[0].swinging, feet[1].swinging]
	for f in 180:
		await process_frame
		for i in 2:
			var toe: Vector3 = seen[["LeftToeBase", "RightToeBase"][i]]
			if not up[i] and not feet[i].swinging:
				slip += (toe - before[i]).slide(Vector3.UP).length()
			steps += int(up[i] and not feet[i].swinging)
			low = minf(low, toe.y)
			before[i] = toe
			up[i] = feet[i].swinging
	ogre.movement_input.release_all()
	await frames(60)
	return [steps, slip, low]


func _poses() -> void:
	await open()
	_watch_bones()
	await frames(5)
	var pose = ogre._ogre_pose
	check(pose.weight == 1.0, "Su cuerpo sustituye al clip")
	check(seen.Head.y < 1.57 * Ogre.SIZE, "Va encorvado: la cabeza a %.2f m" % seen.Head.y)
	check(ogre.head_position().distance_to(seen.Head) < 0.25, "Los tiros a la cabeza buscan la que se ve: a %.2f m" % ogre.head_position().distance_to(seen.Head))
	for gait in [["Andando", Vector2.UP, false], ["Corriendo", Vector2.UP, true], ["De lado", Vector2.RIGHT, false], ["Hacia atrás", Vector2.DOWN, false]]:
		var result: Array = await _gait(gait[1], gait[2])
		check(result[0] >= 5 and result[0] <= 12, "%s da pasos lentos: %d en 3 s" % [gait[0], result[0]])
		check(result[1] < 0.3, "%s no patina: %.2f m en 3 s" % [gait[0], result[1]])
		check(result[2] > -0.03, "%s no hunde los pies: %.3f" % [gait[0], result[2]])
	# Parado, los pies no se mueven; al girar, los recoloca de uno en uno.
	await frames(60)
	var feet: Array = pose.feet.feet
	var still := true
	for i in 60:
		still = still and not (feet[0].swinging or feet[1].swinging)
		await physics_frame
	check(still, "Quieto no da pasos")
	var steps := 0
	var both := false
	var was := [false, false]
	for i in 90:
		ogre.rotate_y(Ogre.TURN / 60.0)
		await physics_frame
		both = both or feet[0].swinging and feet[1].swinging
		for j in 2:
			steps += int(feet[j].swinging and not was[j])
			was[j] = feet[j].swinging
	check(steps >= 3 and not both, "Gira paso a paso: %d" % steps)
	await frames(60)

	# Los golpes se dibujan por donde hieren.
	for action in [&"attack", &"kick"]:
		ogre.movement_input.tap(action)
		await frames(3)
		var strike = ogre._melee.strike
		var worst := 0.0
		var lowest := INF
		while strike.is_busy():
			await process_frame
			if strike.phase == 2:
				var path := Melee.limb_path(strike.tech, strike.side, strike.active_sweep())
				var fist: Vector3 = seen.RightHandMiddle1 if strike.side > 0 else seen.LeftHandMiddle1
				if action == &"kick":
					fist = (seen.LeftHandMiddle1 + seen.RightHandMiddle1) * 0.5
				worst = maxf(worst, ogre.to_local(fist).distance_to(Vector3(path.x, path.y, -path.z)))
			lowest = minf(lowest, seen.RightHandMiddle1.y)
		check(worst < 0.45, "La mano sigue el golpe: se aparta %.2f" % worst)
		if action == &"kick":
			check(lowest < 0.45, "Los puños llegan al suelo: %.2f m" % lowest)
		await frames(40)

	# En el aire encoge las piernas, y al caer se hunde.
	var standing: float = seen.Hips.y
	ogre.movement_input.set_held(&"jump", true)
	await frames(45)
	check(seen.Hips.y < standing - 0.1, "Se agacha para saltar")
	ogre.movement_input.set_held(&"jump", false)
	check(await until(func() -> bool: return ogre.position.y > 0.7, 1.0), "Salta")
	check(minf(seen.LeftToeBase.y, seen.RightToeBase.y) > ogre.position.y + 0.02, "Encoge los pies")
	await until(func() -> bool: return ogre.is_on_floor(), 2.0)
	var sunk := INF
	for i in 25:
		await physics_frame
		sunk = minf(sunk, seen.Hips.y)
	check(sunk < standing - 0.12, "Al caer se hunde: %.2f m" % (standing - sunk))
	await frames(60)
	ogre._melee.on_parried()
	await frames(20)
	check(pose._daze > 0.9, "Desviado, se tambalea")
	# Derribado manda el cuerpo suelto, y al levantarse vuelve a lo suyo.
	ogre.lose_balance(ogre.balance.max_posture * 2.0)
	ogre.knock_down(Vector3(0, 2, 3))
	check(await until(func() -> bool: return ogre.is_getting_up, 9.0), "Cae y empieza a levantarse")
	await frames(3)
	check(pose.weight == 0.0, "Levantándose no se dibuja de pie")
	await until(func() -> bool: return not ogre.is_knocked_down and not ogre.is_getting_up, 9.0)
	await frames(30)
	check(pose.weight == 1.0, "En pie, recupera su postura")


## Mantiene el salto `seconds` y devuelve lo que sube. `spare`: la estamina con la que despega.
func _jump_height(seconds: float, spare := 100.0) -> float:
	var ground: float = ogre.position.y
	ogre.movement_input.set_held(&"jump", true)
	await frames(int(seconds * 60.0))
	ogre.movement_input.set_held(&"jump", false)
	ogre.stamina = spare
	await until(func() -> bool: return not ogre.is_on_floor(), 0.5)
	_paid = spare - ogre.stamina
	var top := 0.0
	for i in 240:
		await physics_frame
		top = maxf(top, ogre.position.y - ground)
		if ogre.is_on_floor():
			break
	return top


## Estamina que costó el último salto.
var _paid := 0.0


## El salto alto: se mide, cansa y no se hace daño al caer; el bot lo usa para echarse encima.
func _leaps() -> void:
	await open()
	var life: float = ogre.vitality.available()
	var low: float = await _jump_height(0.67)
	await frames(90)
	var mid: float = await _jump_height(0.97)
	await frames(90)
	var high: float = await _jump_height(1.35)
	check(_paid > Ogre.LEAP_STAMINA, "Cansa: %.0f" % _paid)
	check(low < 1.3 and mid > low + 0.8 and high > mid + 0.8 and high > 4.5, "Cuanto más carga, más alto: %.1f, %.1f, %.1f m" % [low, mid, high])
	await frames(30)
	check(ogre.vitality.available() == life and not ogre.is_knocked_down and not ogre.is_stumbling, "Cae sin hacerse daño")
	var tired: float = await _jump_height(1.35, 12.0)
	check(tired < 2.0, "Sin estamina no llega: %.1f m" % tired)
	print("  saltos del ogro: %.1f, %.1f y %.1f m; cansado, %.1f" % [low, mid, high, tired])
	stage.free()
	stage = null
	# El bot: con un rival quieto a 7 m, salta y cae a su lado.
	await _open_arena({&"weapons": Rules.Weapons.MELEE, &"ogre": Rules.Ogres.BOT, &"bots": 1, &"progression": false})
	var prey = arena.get_node("Player")
	var brain = arena.brains[0]
	var beast = brain.body
	check(beast.is_ogre, "El bot es el ogro")
	var landed := INF
	var peak := 0.0
	for attempt in 6:
		prey.vitality.revive()
		prey.global_position = Vector3(0, 0.05, 3.5)
		prey.velocity = Vector3.ZERO
		beast.global_position = Vector3(0, 0.05, -3.5)
		beast.rotation.y = PI
		brain.reset()
		brain.target = prey
		brain.can_see_target = true
		brain._last_seen = prey.global_position
		brain._enter(brain.State.FIGHT)
		brain._vault_left = 0.0
		if not await until(func() -> bool: return brain._vault_time >= 0.0, 1.0):
			continue
		for i in 300:
			await physics_frame
			peak = maxf(peak, beast.global_position.y)
			if brain._vault_time < 0.0:
				break
		landed = Vector2(beast.global_position.x - prey.global_position.x, beast.global_position.z - prey.global_position.z).length()
		break
	print("  salto del bot: sube %.1f m y cae a %.1f m" % [peak, landed])
	check(peak > 3.5 and landed < 3.2, "El bot ogro salta hasta su rival: sube %.1f m y cae a %.1f" % [peak, landed])
	arena.free()
	arena = null


## Un golpe del ogro contra `rivals`, hasta que acaba. Devuelve lo que duró la preparación.
func _swing(action: StringName, move := Vector2.ZERO) -> float:
	ogre.movement_input.move = move
	ogre.movement_input.tap(action)
	await frames(2)
	ogre.movement_input.move = Vector2.ZERO
	var time := 0.0
	while ogre._melee.strike.phase == 1:
		time += 1.0 / 60.0
		await physics_frame
	await until(func() -> bool: return not ogre._melee.strike.is_busy(), 4.0)
	return time


func _strikes() -> void:
	# El zarpazo barre a los dos que tiene delante.
	await open()
	var left = spawn(Vector3(-0.8, 0, -1.6), PI)
	var right = spawn(Vector3(0.8, 0, -1.6), PI)
	await frames(20)
	var kinds := []
	ogre._melee.strike_started.connect(func(kind: int, cut: int) -> void: kinds.append([kind, cut]))
	var wind: float = await _swing(&"attack")
	check(wind > 0.5, "Se ve venir: %.2f s" % wind)
	check(kinds.size() == 1 and kinds[0][0] == Melee.Kind.MAUL, "No son los puños de una persona")
	check(left.vitality.trauma > 15.0 and right.vitality.trauma > 15.0, "Alcanza a los dos: %.0f y %.0f" % [left.vitality.trauma, right.vitality.trauma])
	await _swing(&"attack")
	check(kinds[1][1] == Melee.mirrored(kinds[0][1]), "El siguiente sale de la otra mano")
	await _swing(&"attack", Vector2.RIGHT)
	check(kinds[2][1] == Melee.Cut.RIGHT, "D manda el zarpazo a la derecha")

	# Quien se agacha a tiempo lo ve pasar por encima.
	await open()
	var low = spawn(Vector3(0, 0, -1.7), PI)
	await frames(10)
	low.movement_input.set_held(&"crouch", true)
	await frames(20)
	check(low.is_crouching, "Está agachado")
	await _swing(&"attack")
	check(low.vitality.trauma == 0.0, "El zarpazo pasa por encima: %.1f" % low.vitality.trauma)

	# Mientras golpea casi no corrige el giro.
	ogre.movement_input.tap(&"attack")
	await frames(10)
	check(is_equal_approx(ogre.turn_limit(), Ogre.TURN_STRIKING), "Golpeando gira aún menos")
	await until(func() -> bool: return not ogre._melee.strike.is_busy(), 3.0)

	# El mazazo: directo, a través de la guardia, y la onda en el suelo.
	await open()
	var struck = spawn(Vector3(0, 0, -1.4), PI)
	var beside = spawn(Vector3(1.9, 0, -1.6), PI)
	var far = spawn(Vector3(0, 0, -7), PI)
	await frames(20)
	var slams := []
	ogre._melee.slammed.connect(func(point: Vector3, _force: float) -> void: slams.append(point))
	struck.movement_input.set_held(&"block-aim", true)
	var stumbled := [false, false]
	var watch := func() -> void:
		stumbled[0] = stumbled[0] or beside.is_stumbling or beside.is_knocked_down
		stumbled[1] = stumbled[1] or far.is_stumbling or far.is_knocked_down
	physics_frame.connect(watch)
	await _swing(&"kick")
	await frames(10)
	physics_frame.disconnect(watch)
	check(slams.size() == 1 and absf(slams[0].y) < 0.1, "Golpea el suelo una vez")
	check(struck.vitality.trauma > 0.0 or struck.balance.ratio() < 0.9, "La guardia no lo para del todo")
	check(stumbled[0] and beside.vitality.trauma == 0.0, "La onda aparta a quien está al lado, sin herirlo")
	check(not stumbled[1], "Y no llega más lejos")

	# En el aire no llega.
	await open()
	var jumper = spawn(Vector3(1.6, 0, -1.8), PI)
	await frames(20)
	var shaken := [false]
	var look := func() -> void: shaken[0] = shaken[0] or jumper.is_stumbling or jumper.is_knocked_down
	ogre.movement_input.tap(&"kick")
	await until(func() -> bool: return ogre._melee.strike.phase == 2, 3.0)
	jumper.velocity.y = 4.0
	physics_frame.connect(look)
	await until(func() -> bool: return ogre._melee.strike.phase == 3, 2.0)
	await frames(5)
	physics_frame.disconnect(look)
	check(not jumper.is_on_floor() and not shaken[0], "Saltando a tiempo no afecta")

	# Los puñetazos no le cortan el golpe; un desvío lo deja vendido.
	await open()
	var pest = spawn(Vector3(0, 0, 1.0))
	await frames(20)
	ogre.movement_input.tap(&"attack")
	await frames(4)
	pest.movement_input.tap(&"attack")
	await until(func() -> bool: return ogre.vitality.trauma > 0.0 or ogre._melee.strike.phase == 3, 1.5)
	check(ogre.vitality.trauma > 0.0, "Por la espalda se le pega")
	check(ogre._melee.strike.is_busy() and ogre._melee.stagger_left <= 0.0, "Pero no se lo interrumpe")
	await until(func() -> bool: return not ogre._melee.strike.is_busy(), 3.0)
	pest.queue_free()
	var guard = spawn(Vector3(0, 0, -1.6), PI)
	await frames(20)
	ogre.movement_input.tap(&"attack")
	await until(func() -> bool: return ogre._melee.strike.phase == 2, 3.0)
	guard.movement_input.set_held(&"block-aim", true)
	await until(func() -> bool: return ogre._melee.stagger_left > 0.0 or not ogre._melee.strike.is_busy(), 2.0)
	check(ogre._melee.stagger_left > 0.3, "Un desvío a tiempo lo deja abierto")
	stage.free()
	stage = null


# =============================================================================

## Agarra a quien tenga delante y espera a tenerlo en la mano.
func _seize() -> bool:
	ogre.movement_input.tap(&"reload-grab")
	return await until(func() -> bool: return ogre._ogre_grab.holding, 0.8)


## Carga `seconds` y lanza. Devuelve lo lejos que cae respecto de donde salió.
func _hurl(foe: CharacterBody3D, seconds: float) -> float:
	ogre.movement_input.set_held(&"attack", true)
	await frames(int(seconds * 60.0))
	ogre.movement_input.set_held(&"attack", false)
	await until(func() -> bool: return ogre._ogre_grab.victim == null, 0.6)
	var from: Vector3 = foe._ragdoll.body_for("mixamorig_Spine2").global_position
	await frames(75)
	var gap: Vector3 = foe._ragdoll.body_for("mixamorig_Spine2").global_position - from
	gap.y = 0.0
	return gap.dot(-ogre.global_basis.z.normalized())


func _grabs() -> void:
	# Lo pilla, lo levanta del suelo y no lo golpea al hacerlo.
	await open()
	_watch_bones()
	var foe = spawn(Vector3(0, 0, -1.7), PI)
	await frames(20)
	check(await _seize(), "Agarra a quien tiene delante")
	await frames(35)
	var chest: Vector3 = foe._ragdoll.body_for("mixamorig_Spine2").global_position
	var hand: Vector3 = ogre.to_global(ogre._ogre_grab.hand())
	check(foe.is_lifted and chest.y > 1.6, "Lo levanta: %.2f m" % chest.y)
	check(chest.distance_to(hand) < 0.45, "Va en la mano: %.2f m" % chest.distance_to(hand))
	check(foe.vitality.trauma == 0.0, "Agarrar no hiere")
	var wrist: Vector3 = seen["LeftHandMiddle1" if ogre._ogre_grab.side() < 0 else "RightHandMiddle1"]
	check(wrist.distance_to(hand) < 0.35, "El brazo llega a la mano: %.2f m" % wrist.distance_to(hand))
	var far := await _hurl(foe, 0.9)
	check(far > 6.0, "Con toda la fuerza lo manda lejos: %.1f m" % far)
	check(not foe.is_lifted and not ogre._ogre_grab.busy, "Y queda suelto")
	check(ogre.vitality.trauma == 0.0 and not ogre.is_knocked_down, "Sin tropezar con él")

	# Un toque apenas lo aparta.
	await open()
	foe = spawn(Vector3(0, 0, -1.7), PI)
	await frames(20)
	await _seize()
	await frames(30)
	var near := await _hurl(foe, 0.05)
	check(near < far * 0.6, "Con un toque cae más cerca: %.1f m" % near)

	# Falla si no hay nadie, si está detrás o si se aparta a tiempo.
	await open()
	foe = spawn(Vector3(0, 0, 1.7))
	await frames(20)
	check(not await _seize(), "A la espalda no llega")
	await until(func() -> bool: return not ogre._ogre_grab.busy, 2.0)
	foe.global_position = Vector3(0, 0, -1.8)
	await frames(10)
	ogre.movement_input.tap(&"reload-grab")
	await frames(8)
	foe.global_position = Vector3(0, 0, -4.0)
	check(not await until(func() -> bool: return ogre._ogre_grab.holding, 0.8), "Quien se aparta se libra")

	# El clic derecho lo suelta; pasado el tiempo, se le escapa; roto, también.
	await open()
	foe = spawn(Vector3(0, 0, -1.7), PI)
	await frames(20)
	await _seize()
	ogre.movement_input.tap(&"block-aim")
	await frames(3)
	check(not ogre._ogre_grab.busy and not foe.is_lifted, "El clic derecho lo suelta")
	await until(func() -> bool: return not foe.is_knocked_down and not foe.is_getting_up, 8.0)
	foe.global_position = ogre.global_position + Vector3(0, 0, -1.7)
	await frames(20)
	check(await _seize(), "Se le puede volver a agarrar")
	check(await until(func() -> bool: return not foe.is_lifted, 4.0), "No lo sostiene para siempre")
	await until(func() -> bool: return not foe.is_knocked_down and not foe.is_getting_up, 8.0)
	foe.global_position = ogre.global_position + Vector3(0, 0, -1.7)
	await frames(20)
	await _seize()
	ogre._melee.stagger_left = 0.5
	await frames(2)
	check(not foe.is_lifted, "Si lo aturden, lo suelta")

	# El medidor de fuerza, en la pantalla de quien juega: dibujarlo no da errores.
	await open()
	foe = spawn(Vector3(0, 0, -1.7), PI)
	ogre.name = "Player"
	ogre.movement_input.uses_device_input = true
	var screen := Control.new()
	screen.name = "Instructions"
	var controls := Control.new()
	controls.name = "Controls"
	screen.add_child(controls)
	var hint: Control = load("res://scripts/throw_hint.gd").new()
	hint.size = Vector2(1152, 648)
	screen.add_child(hint)
	stage.add_child(screen)
	await frames(20)
	var drawn := [0]
	hint.draw.connect(func() -> void: drawn[0] += int(ogre._ogre_grab.charge > 0.0))
	var log := ErrorLog.new()
	OS.add_logger(log)
	await _seize()
	await frames(20)
	ogre.movement_input.set_held(&"attack", true)
	await frames(30)
	OS.remove_logger(log)
	check(drawn[0] > 10, "Se ve el medidor al cargar: %d" % drawn[0])
	check(log.errors.is_empty(), "Sin errores al dibujarlo: %s" % [log.errors.slice(0, 1)])
	stage.free()
	stage = null


## Los errores de script no hacen fallar una prueba por sí solos.
class ErrorLog extends Logger:
	var errors: Array[String] = []

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String, _notify: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			errors.append(rationale if rationale else code)


## El juggernaut: su ametralladora no se acaba ni se tira, y aún agarra y pisa.
func _guns() -> void:
	await open(true)
	ogre.equip(Ogre.GUN)
	await frames(60)
	check(ogre._weapons.equipped == Ogre.GUN, "Lleva la ametralladora")
	ogre.movement_input.tap(&"throw_object")
	await frames(20)
	check(ogre._weapons.equipped == Ogre.GUN, "No la suelta")
	ogre.equip(&"rifle")
	await frames(20)
	check(ogre._weapons.equipped == Ogre.GUN, "Ni la cambia por otra")
	var foe = spawn(Vector3(0, 0, -7), PI)
	await frames(20)
	var before: int = ogre._weapons.magazine(Ogre.GUN) if ogre._weapons.has_method(&"magazine") else 0
	var ammo: int = ogre._weapons.ammo[Ogre.GUN]
	ogre.movement_input.set_held(&"attack", true)
	await frames(120)
	check(ogre._weapons.ammo[Ogre.GUN] < ammo, "Dispara: %d de %d" % [ogre._weapons.ammo[Ogre.GUN], before])
	check(is_equal_approx(ogre.turn_limit(), Ogre.TURN_FIRING), "Disparando gira más despacio")
	ogre.movement_input.set_held(&"attack", false)
	await until(func() -> bool: return ogre._weapons.spin <= 0.0, 4.0)
	ammo = ogre._weapons.ammo[Ogre.GUN]
	ogre.movement_input.tap(&"reload-grab")
	check(await until(func() -> bool: return ogre._weapons.ammo[Ogre.GUN] > ammo, 9.0), "Con nadie cerca, R recarga")
	foe.queue_free()
	foe = spawn(ogre.global_position - ogre.global_basis.z.normalized() * 1.7, PI)
	await frames(20)
	check(await _seize(), "Con alguien delante, R agarra")
	await frames(20)
	check(await _hurl(foe, 0.9) > 5.0, "Y lo lanza sin soltar el arma")
	check(ogre._weapons.equipped == Ogre.GUN, "Que sigue en la otra mano")
	stage.free()
	stage = null


func _open_arena(changes: Dictionary) -> void:
	if arena:
		arena.free()
	Rules.path = "user://prueba_ogro.cfg"
	Rules.current = Rules.DEFAULTS.duplicate()
	Rules.current.merge(changes, true)
	arena = load(Rules.scene()).instantiate()
	var keys := Keys.new()
	arena.get_node("Player").add_child(keys)
	arena.get_node("Player").movement_input = keys
	root.add_child(arena)
	check(await until(func() -> bool: return arena.is_ready, 4.0), "La arena se abre")


## Tumba a `body` como si se lo hubiera hecho `by`.
func _fell(body: CharacterBody3D, by: CharacterBody3D) -> void:
	arena._note_hit(body, by)
	body.take_damage(0.0, body.vitality.max_vitality)
	await frames(3)


## Todos los que no son el ogro van juntos contra él, sea quien sea.
func _sides() -> void:
	if stage:
		stage.free()
		stage = null
	for who in [Rules.Ogres.PLAYER, Rules.Ogres.BOT]:
		# Aunque lo guardado diga «todos contra todos».
		await _open_arena({&"ogre": who, &"bots": 4, &"frags": 5, &"free_for_all": true})
		var player = arena.get_node("Player")
		var ogre_body: CharacterBody3D = arena.ogre
		var name := "Ogro: %s" % ("tú" if who == Rules.Ogres.PLAYER else "un bot")
		check(ogre_body.is_ogre and (ogre_body == player) == (who == Rules.Ogres.PLAYER), "%s: la arena sabe quién es" % name)
		var hunters: Array = arena.fighters.filter(func(body) -> bool: return body != ogre_body)
		check(arena.rivals_of(ogre_body).size() == hunters.size(), "%s: el ogro va contra los demás" % name)
		check(hunters.all(func(body) -> bool: return arena.rivals_of(body) == [ogre_body]), "%s: y los demás, solo contra él" % name)

		# Tumbar a uno de los suyos no puntúa; al ogro, puntúa para todos.
		await _fell(hunters[1], hunters[2])
		check(arena.tally(hunters[2]) == 0, "%s: derribar a un aliado no cuenta" % name)
		await _fell(ogre_body, hunters[2])
		check(hunters.all(func(body) -> bool: return arena.tally(body) == 1) and arena.tally(ogre_body) == 0, "%s: el derribo es de todo el bando" % name)
		check(arena.score_of(hunters[0]) == 1 and arena.score_of(hunters[1]) == 0, "%s: y vale para mejorar" % name)
		await _fell(hunters[3], ogre_body)
		check(arena.tally(ogre_body) == 1, "%s: el ogro suma los suyos" % name)
		var hud: Control = arena.get_node("Instructions").get_children().filter(func(node) -> bool: return node.has_method(&"verdict"))[0]
		arena.knockouts[hunters[0]] = 1
		arena.knockouts[hunters[1]] = 2
		check(await until(func() -> bool: return ogre_body.vitality.is_conscious(), 9.0), "%s: el ogro vuelve" % name)
		await _fell(ogre_body, hunters[3])
		check(arena.winner in hunters, "%s: ganan entre todos al llegar a la meta" % name)
		check(hud.verdict() == ("El ogro ha caído" if who == Rules.Ogres.PLAYER else "¡Ganaron al ogro!"), "%s: %s" % [name, hud.verdict()])
		arena.restart()
		await frames(5)
		check(arena.tally(hunters[0]) == 0 and arena.winner == null, "%s: de cero otra vez" % name)
		arena.knockouts[ogre_body] = 4
		await _fell(hunters[1], ogre_body)
		check(arena.winner == ogre_body and hud.verdict() == ("¡Ganaste!" if who == Rules.Ogres.PLAYER else "Ganó el ogro"), "%s: o gana él" % name)

	# Peleando de verdad, los bots no van nunca unos a por otros ni a por ti.
	await _open_arena({&"ogre": Rules.Ogres.BOT, &"bots": 5})
	var watched := [0, 0, 0]
	for i in 40 * 60:
		await physics_frame
		var on_ogre := 0
		for brain in arena.brains:
			if brain.body == arena.ogre or brain.target == null:
				continue
			on_ogre += 1
			watched[0] += int(brain.target != arena.ogre)
		watched[1] = maxi(watched[1], on_ogre)
	print("  Bandos: hasta %d bots a la vez; ogro %d, los demás %d" % [watched[1], arena.tally(arena.ogre), arena.tally(arena.get_node("Player"))])
	check(watched[0] == 0 and watched[1] >= 3, "Van todos a por el ogro")

	# Con una sola vida: se acaba al caer el ogro, o cuando no queda ningún otro.
	for ogre_falls in [true, false]:
		await _open_arena({&"mode": Rules.Mode.LAST, &"ogre": Rules.Ogres.BOT, &"bots": 3, &"progression": false})
		var others: Array = arena.fighters.filter(func(body) -> bool: return body != arena.ogre)
		if ogre_falls:
			await _fell(arena.get_node("Player"), arena.ogre)
			await frames(60)
			check(arena.winner == null, "Si caes tú, los demás siguen")
			await _fell(arena.ogre, others[1])
		else:
			for body in others:
				check(arena.winner == null, "Mientras quede alguien, sigue")
				await _fell(body, arena.ogre)
		check(await until(func() -> bool: return arena.winner != null, 2.0), "Último en pie: se decide")
		check((arena.winner != arena.ogre) == ogre_falls, "Último en pie: gana el bando que queda")
	arena.free()
	arena = null

	Rules.current = Rules.DEFAULTS.duplicate()
	check(Rules.applies(&"free_for_all"), "Sin ogro se eligen los rivales")
	Rules.current.ogre = Rules.Ogres.BOT
	check(not Rules.applies(&"free_for_all"), "Con ogro, los bandos ya están hechos")
	Rules.current = Rules.DEFAULTS.duplicate()


func _arenas() -> void:
	if stage:
		stage.free()
		stage = null
	await _open_arena({&"ogre": Rules.Ogres.PLAYER, &"weapons": Rules.Weapons.ALL, &"bots": 2})
	var player = arena.get_node("Player")
	check(player.is_ogre and arena.brains.all(func(brain) -> bool: return not brain.body.is_ogre), "El ogro eres tú")
	check(player.is_juggernaut and player._weapons.equipped == Ogre.GUN, "Con armas de fuego, de juggernaut")
	check(player.body_armor.total() > 0.0, "Y blindado: %.0f" % player.body_armor.total())
	check(is_equal_approx(player.vitality.max_vitality, Upgrades.BASE.max_vitality * Ogre.VITALITY * Ogre.grit(2, true)), "Con progresión, también aguanta más que nadie")
	check(arena.offers_for(player).all(func(id: StringName) -> bool: return not Upgrades.is_ability(id)) and &"armas_de_fuego" in arena.offers_for(player), "Mejora atributos y combate, no habilidades")
	for pickup: Pickup in get_nodes_in_group(Pickup.GROUP):
		if pickup.data.kind != Pickup.Catalog.Kind.HEALTH:
			check(pickup.worth(player) == 0.0, "No recoge %s" % pickup.item)

	for rules in [{&"weapons": Rules.Weapons.MELEE}, {&"weapons": Rules.Weapons.ALL, &"progression": false}]:
		rules.merge({&"ogre": Rules.Ogres.BOT, &"bots": 4})
		await _open_arena(rules)
		player = arena.get_node("Player")
		var beasts: Array = arena.brains.filter(func(brain) -> bool: return brain.body.is_ogre)
		check(not player.is_ogre and beasts.size() == 1 and beasts[0].label == ("Ogro" if rules[&"weapons"] == Rules.Weapons.MELEE else "Juggernaut"), "Un rival es un ogro")
		if beasts.is_empty():
			continue
		player.global_position = Vector3(0, -3, 0)
		arena._leave_map(player)
		var beast = beasts[0].body
		var swings := [0, 0]
		beast._melee.strike_started.connect(func(kind: int, cut: int) -> void:
			check(kind == Melee.Kind.MAUL, "El bot ogro solo da los suyos")
			swings[1 if cut == Melee.Cut.DOWN else 0] += 1)
		var hits := [0]
		var leaps := [0, false]
		var tally := {"grabs": 0, "shots": 0, "throws": 0, "last": 0}
		beast._weapons.fired.connect(func(_id = null, _b = null, _c = null) -> void: tally.shots += 1)
		beast._melee.hit_landed.connect(func(target: Node3D, _result: int) -> void: hits[0] += int(target is CharacterBody3D))
		var still := 0.0
		var stuck := 0.0
		for i in 40 * 60:
			await physics_frame
			var phase: int = beast._ogre_grab.phase
			if phase != tally.last:
				tally.grabs += int(phase == beast._ogre_grab.Phase.HOLD)
				tally.throws += int(phase == beast._ogre_grab.Phase.THROW)
				tally.last = phase
			var vaulting: bool = arena.brains.filter(func(b) -> bool: return b.body == beast)[0]._vault_time >= 0.0
			leaps[0] += int(vaulting and not leaps[1])
			leaps[1] = vaulting
			var walking: bool = beast.movement_input.move != Vector2.ZERO and beast.vitality.is_conscious() and not beast.is_knocked_down
			still = still + 1.0 / 60.0 if walking and beast.get_horizontal_speed() < 0.15 else 0.0
			stuck = maxf(stuck, still)
		print("  ogro bot: %d disparos, %d agarres, %d lanzados, %d saltos altos" % [tally.shots, tally.grabs, tally.throws, leaps[0]])
		print("  ogro bot: %d zarpazos, %d mazazos, %d impactos, %d derribos, %d caídas, atascado %.1f s" % [
			swings[0], swings[1], hits[0], arena.knockouts[beast], arena.falls[beast], stuck])
		check(hits[0] > 0 or tally.shots > 0, "Pelea y acierta")
		check((tally.shots > 0) == beast.is_juggernaut, "Dispara solo el juggernaut: %d" % tally.shots)
		check(stuck < 4.0, "No se queda atascado: %.1f s" % stuck)
	arena.free()
	arena = null
