extends SceneTree
## godot --headless --fixed-fps 60 --script tools/test_new_weapons.gd
## Arco, ballesta, carabinas y bastón; el subfusil en una mano, y las armas iguales por pares.

const PlayerScene = preload("res://scenes/player.tscn")
const Keys = preload("res://scripts/bots/bot_input.gd")
const Guns = preload("res://scripts/player/weapons/gun_catalog.gd")
const Items = preload("res://scripts/inventory/item_catalog.gd")
const ItemModels = preload("res://scripts/inventory/item_models.gd")
const Floor = preload("res://scripts/shooter/shooter_catalog.gd")
const Arrow = preload("res://scripts/player/weapons/arrow.gd")
const OffHand = preload("res://scripts/player/off_hand.gd")
const Melee = preload("res://scripts/player/melee/melee_catalog.gd")
const NEW: Array[StringName] = [&"carbine", &"lever", &"crossbow", &"longbow", &"quarterstaff"]

var failures := 0
var checks := 0
var stage: Node3D
var player
var hits := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_data()
	await _carbines()
	await _bow()
	await _crossbow()
	await _rail()
	await _covered()
	await _staff()
	await _one_hand()
	await _twin_pistols()
	await _twin_blades()
	stage.free()
	await process_frame
	print("Armas nuevas. Comprobaciones: ", checks, ". Fallos: ", failures)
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
	body.starting_items = {}
	stage.add_child(body)
	return body


## Suelo vacío y, a `gap` m, una pared (o un rival, con `rival`).
func open(weapon: StringName, gap := 0.0, rival := false) -> Node3D:
	if stage:
		stage.free()
	stage = Node3D.new()
	root.add_child(stage)
	_box(Vector3(90, 1, 200), Vector3(0, -0.5, 0))
	hits.clear()
	player = spawn(Vector3.ZERO)
	var target: Node3D = null
	if gap > 0.0:
		target = spawn(Vector3(0, 0, -gap), PI) if rival else _box(Vector3(20, 14, 1), Vector3(0, 7, -gap))
	player._weapons.shot_landed.connect(func(who: Node3D) -> void: hits.append(who))
	await frames(10)
	hold(weapon)
	await frames(20)
	return target


func _box(size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	body.position = at
	stage.add_child(body)
	return body


func hold(weapon: StringName) -> void:
	if weapon != &"unarmed":
		player.inventory.add(weapon)
	player._weapons.select(weapon, false)


func arrows() -> Array:
	return stage.find_children("*", "", true, false).filter(func(node: Node) -> bool: return node is Arrow)


func _data() -> void:
	for id in NEW:
		check(Items.has(id) and Floor.ITEMS.has(id) and InputMap.has_action(id), "%s: catálogos y tecla" % id)
		var model := ItemModels.build(id)
		var box := ItemModels.bounds(model)
		check(box.size.length() > 0.6 and box.size.length() < 2.4, "%s: modelo de %s" % [id, box.size])
		check(OffHand.two_handed(id), "%s: a dos manos" % id)
		model.free()
	check(Guns.PRIORITY.size() == Guns.GUNS.size(), "Todas las de fuego tienen prioridad")


func _carbines() -> void:
	var damage := {}
	for id: StringName in [&"carbine", &"lever"]:
		var rival = await open(id, 8.0, true)
		var life: float = rival.vitality.available()
		player.movement_input.set_held(&"block-aim", true)
		await frames(20)
		player.movement_input.tap(&"attack")
		await frames(3)
		check(hits == [rival], "%s: acierta" % id)
		damage[id] = life - rival.vitality.available()
		var shots := 1
		for i in 60:
			if player._weapons.cooldown <= 0.0 and not player._weapons._fire_requested:
				player.movement_input.tap(&"attack")
				shots += 1
			await physics_frame
		check(shots == ceili(1.0 / float(Guns.GUNS[id].interval)) or shots == floori(1.0 / float(Guns.GUNS[id].interval)) + 1, "%s: %d tiros en un segundo" % [id, shots])
	check(damage[&"lever"] > damage[&"carbine"] * 1.3, "La de palanca pega más: %s" % damage)


func _bow() -> void:
	await open(&"longbow", 30.0)
	player.camera_mount.rotation.x = 0.06
	await frames(5)
	var weapons = player._weapons
	var input = player.movement_input
	# Un toque no dispara.
	input.set_held(&"attack", true)
	await frames(4)
	check(weapons.bend > 0.0 and weapons.pose.pull == weapons.bend, "Al mantener, la cuerda va atrás")
	input.set_held(&"attack", false)
	await frames(12)
	check(arrows().is_empty() and weapons.bend == 0.0 and weapons.ammo[&"longbow"] == 12, "Soltar pronto solo destensa")
	# A media fuerza y a tope.
	var heights := []
	var paces := []
	for time in [24, 60]:
		input.set_held(&"attack", true)
		await frames(time)
		check(arrows().size() == heights.size(), "No sale hasta soltar")
		var want := minf(1.0, time / 60.0 / float(Guns.GUNS[&"longbow"].draw))
		check(absf(weapons.bend - want) < 0.05, "Tensado %.2f a los %d pasos" % [weapons.bend, time])
		input.set_held(&"attack", false)
		await frames(2)
		var arrow = arrows()[-1]
		paces.append(arrow._velocity.length())
		check(await until(func() -> bool: return arrow._velocity == Vector3.ZERO, 3.0), "Se clava")
		heights.append(arrow.global_position.y)
		await until(func() -> bool: return weapons.cooldown <= 0.0, 1.0)
	check(paces[1] > paces[0] * 1.3 and heights[1] > heights[0] + 0.15, "Más tensa llega más rápida y más alta: %s, %s" % [paces, heights])
	check(weapons.ammo[&"longbow"] == 10, "Dos flechas menos")
	# Cansa: pasado un rato tiembla.
	input.set_held(&"attack", true)
	await frames(60 + int(60 * (weapons.STEADY + 1.2)))
	check(weapons.strain > weapons.STEADY, "Aguantarla tensa cansa")
	player.movement_input.tap(&"kick")
	player._melee.stagger_left = 0.3
	await frames(2)
	check(weapons.bend == 0.0 and arrows().size() == 2, "Un golpe la destensa sin disparar")
	input.release_all()
	# Contra alguien: queda clavada en él y duele según la fuerza.
	var harm := []
	for time in [24, 60]:
		var rival = await open(&"longbow", 7.0, true)
		var life: float = rival.vitality.available()
		player.movement_input.set_held(&"attack", true)
		await frames(time)
		player.movement_input.set_held(&"attack", false)
		check(await until(func() -> bool: return not hits.is_empty(), 1.0), "Alcanza a 7 m")
		harm.append(life - rival.vitality.available())
		check(arrows().size() == 1 and rival.is_ancestor_of(arrows()[0]), "Se queda clavada en él")
		if time == 60:
			rival.free()
			await frames(2)
			check(arrows().is_empty(), "Y se va con él")
	check(harm[1] > harm[0] * 1.6, "A tope hiere mucho más: %s" % [harm])


## El riel: se carga manteniendo y sale al soltar; a media carga hiere mucho menos.
func _rail() -> void:
	var gun: Dictionary = Guns.GUNS[&"rail"]
	var harm := []
	for power in [0.5, 1.0]:
		var rival = await open(&"rail", 8.0, true)
		var weapons = player._weapons
		var input = player.movement_input
		var coils: Array = weapons.pose.model._coils
		check(coils.size() == 8 and weapons.pose.model.muzzle.z < -1.3, "Largo y con sus bobinas")
		input.set_held(&"block-aim", true)
		await frames(30)
		var life: float = rival.vitality.available()
		# Un toque no dispara ni gasta.
		input.tap(&"attack")
		await frames(12)
		check(hits.is_empty() and weapons.bend == 0.0 and weapons.ammo[&"rail"] == gun.capacity, "Un toque no dispara")
		input.set_held(&"attack", true)
		await frames(int(float(gun.charge) * power * 60.0) + 2)
		check(absf(weapons.bend - power) < 0.05 and hits.is_empty(), "Carga %.2f y no sale hasta soltar" % weapons.bend)
		var glow: float = coils[0].material_override.emission_energy_multiplier
		check(glow > 3.0 and (coils[7].material_override.emission_energy_multiplier > 3.0) == (power == 1.0), "Las bobinas se encienden por orden")
		input.set_held(&"attack", false)
		await frames(3)
		check(hits == [rival] and weapons.bend == 0.0 and weapons.ammo[&"rail"] == gun.capacity - 1, "Sale al soltar y gasta una")
		check(coils[0].material_override.emission_energy_multiplier < 1.1, "Y se apagan")
		harm.append(life - rival.vitality.available())
	check(harm[1] > harm[0] * 2.0, "A tope hiere mucho más: %s" % [harm])
	# Un golpe, o cambiar de arma, la pierde.
	for way in 2:
		await open(&"rail", 30.0)
		var weapons = player._weapons
		player.movement_input.set_held(&"attack", true)
		await frames(50)
		check(weapons.bend > 0.6, "Cargando")
		if way == 0:
			player._melee.stagger_left = 0.3
		else:
			player.inventory.add(&"pistol")
			weapons.select(&"pistol")
		await frames(3)
		check(weapons.bend == 0.0 and weapons.ammo[&"rail"] == gun.capacity, "Interrumpido, no dispara (%d)" % way)
		player.movement_input.release_all()
		await frames(30)
		check(weapons.ammo[&"rail"] == gun.capacity, "Ni al soltar (%d)" % way)


func _crossbow() -> void:
	var rival = await open(&"crossbow", 9.0, true)
	var weapons = player._weapons
	player.movement_input.set_held(&"block-aim", true)
	await frames(20)
	check(weapons.pose.loaded and weapons.pose.pull == 1.0, "Montada y con virote")
	var life: float = rival.vitality.available()
	player.movement_input.tap(&"attack")
	await frames(3)
	check(not weapons.pose.loaded and weapons.pose.pull == 0.0, "Al disparar la cuerda salta")
	check(await until(func() -> bool: return hits == [rival], 0.6), "Llega a 9 m")
	check(life - rival.vitality.available() > 40.0, "Y duele: %.0f" % (life - rival.vitality.available()))
	player.movement_input.tap(&"attack")
	await frames(6)
	check(weapons.ammo[&"crossbow"] == 5, "Hay que volver a montarla")
	check(await until(func() -> bool: return weapons.pose.loaded, 1.6), "Y queda lista")
	player.movement_input.set_held(&"block-aim", false)


## El escudo para la flecha, y no queda flotando.
func _covered() -> void:
	var rival = await open(&"longbow", 7.0, true)
	rival.inventory.add(&"shield")
	rival.toggle_shield()
	rival.movement_input.set_held(&"block-aim", true)
	await frames(30)
	var life: float = rival.vitality.available()
	player.movement_input.set_held(&"attack", true)
	await frames(56)
	player.movement_input.set_held(&"attack", false)
	check(await until(func() -> bool: return not hits.is_empty(), 1.0), "Llega al escudo")
	await frames(3)
	check(rival.vitality.available() == life and arrows().is_empty(), "El escudo la para")


func _staff() -> void:
	var rival = await open(&"quarterstaff", 1.5, true)
	var tech := Melee.technique(Melee.Kind.STAFF, Melee.Cut.LEFT, false, false, null, &"quarterstaff")
	var sword := Melee.technique(Melee.Kind.STAFF, Melee.Cut.LEFT, false, false, null, &"staff")
	check(tech.windup + tech.active + tech.recover < 0.85 * (sword.windup + sword.active + sword.recover), "Más rápido que el montante")
	check(tech.trauma < sword.trauma and tech.topple > sword.topple, "Hiere menos y tira más")
	check(player.turn_limit() == INF, "No frena el giro")
	var before: float = rival.balance.current
	player.movement_input.tap(&"attack")
	await until(func() -> bool: return player._melee.strike.is_busy(), 0.3)
	await until(func() -> bool: return not player._melee.strike.is_busy(), 1.5)
	check(rival.vitality.trauma > 0.0 and rival.balance.current < before, "Alcanza y desequilibra")


## Con algo en la otra mano, el subfusil va en una y se abre.
func _one_hand() -> void:
	var spread := {}
	for busy in [false, true]:
		await open(&"smg", 20.0)
		if busy:
			player.inventory.add(&"grenade")
			check(player.choose_off_hand(&"grenade"), "La granada cabe con el subfusil")
			await frames(20)
		check(player._weapons.equipped == &"smg", "El subfusil sigue en la mano")
		check(player._weapons.pose._one_handed() == busy, "En %s" % ("una mano" if busy else "las dos"))
		player.movement_input.set_held(&"block-aim", true)
		await frames(20)
		check(player._weapons.pose.recoil == 0.0, "Quieto antes de disparar")
		seed(4)
		var widest := 0.0
		var muzzle := Vector3.ZERO
		var gun: Dictionary = Guns.GUNS[&"smg"]
		var kick := 0.0
		player.movement_input.set_held(&"attack", true)
		for i in 30:
			await physics_frame
			kick = maxf(kick, player._weapons.pose.recoil)
		player.movement_input.set_held(&"attack", false)
		spread[busy] = kick
		check(player._weapons.pose.single == (1.0 if busy else 0.0), "La pose acompaña")
	check(spread[true] > spread[false] * 1.4, "En una mano salta más: %s" % spread)
	check(not player.choose_off_hand(&"grenade") or player._off_hand.item == &"grenade", "Y la granada sigue ahí")
	# Las demás largas no caben con algo en la otra.
	hold(&"rifle")
	await frames(5)
	check(not player._weapons.pose._one_handed(), "El rifle no va en una mano")


func _twin_pistols() -> void:
	var rival = await open(&"pistol", 6.0, true)
	check(player.off_hand_blocker(&"pistol") != "", "Con una sola no hay pareja")
	player.inventory.add(&"pistol")
	check(player._gear._on_body(&"pistol"), "La segunda se ve en la funda")
	check(player.choose_off_hand(&"pistol"), "Con dos, sí")
	await frames(20)
	check(not player._gear._on_body(&"pistol"), "Y al sacarla ya no")
	var input = player.movement_input
	input.set_held(&"block-aim", true)
	await frames(20)
	var shots := [player._weapons.ammo[&"pistol"], player._off_hand.ammo]
	for i in 60:
		if i % 8 == 0:
			input.tap(&"attack")
		await physics_frame
	var fired := [shots[0] - player._weapons.ammo[&"pistol"], shots[1] - player._off_hand.ammo]
	check(fired[0] >= 3 and fired[1] >= 3, "El clic las alterna: %s" % [fired])
	check(fired[0] + fired[1] >= 7, "Y dispara casi el doble que una")
	check(not hits.is_empty() and rival.vitality.available() < rival.vitality.max_vitality, "Las dos aciertan de cerca")
	input.tap(&"reload-grab")
	await frames(2)
	check(player._weapons.reload_left > 0.0 and player._off_hand.reload_left > 0.0, "R recarga las dos")
	# Lo soltado se queda en el suelo, también el arco, que es alto y fino.
	for id in NEW:
		player.inventory.add(id)
		var left: RigidBody3D = player.drop_item(id)
		await frames(50)
		check(left.global_position.y > -0.2, "%s: soltado, no atraviesa el suelo (%.2f)" % [id, left.global_position.y])
		left.queue_free()
	player.inventory.remove(&"pistol")
	await frames(3)
	check(player._off_hand.item == OffHand.FREE and player._weapons.equipped == &"pistol", "Al soltar una queda la otra")


func _twin_blades() -> void:
	for id: StringName in [&"katana", &"knife", &"baton"]:
		var rival = await open(id, 1.1, true)
		player.inventory.add(id)
		check(player.choose_off_hand(id), "%s: una en cada mano" % id)
		await frames(20)
		check(player._melee.off_weapon == id and player._off_hand_pose.model.visible, "%s: la segunda se ve y cuenta" % id)
		check(player._weapons.pose.off_reversed == (id == &"knife"), "%s: solo la daga va invertida" % id)
		var sides := []
		player._melee.strike_started.connect(func(_kind: int, _cut: int) -> void: sides.append(player._melee.strike.tech.off_hand))
		for i in 3:
			player.movement_input.tap(&"attack" if i % 2 == 0 else &"function")
			await frames(4)
			await until(func() -> bool: return player._melee.strike.phase == 3 or not player._melee.strike.is_busy(), 1.2)
			await frames(6)
		await frames(40)
		check(sides.size() >= 2 and true in sides and false in sides, "%s: clic y F enlazan las dos manos: %s" % [id, sides])
		check(rival.vitality.trauma > 0.0, "%s: y hieren" % id)
	# La katana no va con otra cosa.
	await open(&"baton", 0.0)
	player.inventory.add(&"katana")
	check(not player.choose_off_hand(&"katana"), "La segunda katana solo con otra katana")
