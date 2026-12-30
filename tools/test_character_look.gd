extends SceneTree
## godot --headless --fixed-fps 60 --script tools/test_character_look.gd [-- datos | cuerpo | manos | caida | bots | menu]
## Personalización: lo que se elige y se guarda, el cuerpo y la skin, la mano y el arma
## favoritas, el comportamiento de los bots y la pantalla del menú.

const PlayerScene = preload("res://scenes/player.tscn")
const Keys = preload("res://scripts/bots/bot_input.gd")
const Look = preload("res://scripts/character/character_look.gd")
const Bots = preload("res://scripts/bots/bot_catalog.gd")
const Pickup = preload("res://scripts/shooter/shooter_pickup.gd")
const Rules = preload("res://scripts/arena/arena_rules.gd")
const RIG := "visuals/mixamo_base/Armature/Skeleton3D"

var failures := 0
var checks := 0
var stage: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(7)
	# Sin leer ni pisar los personajes de quien juega.
	Look.path = "user://personajes_test_%d.cfg" % OS.get_process_id()
	Rules.path = "user://arena_personajes_%d.cfg" % OS.get_process_id()
	root.size = Vector2i(1152, 648)
	var only := OS.get_cmdline_user_args()
	for section in [["datos", _data], ["cuerpo", _bodies], ["manos", _hands], ["caida", _falls], ["bots", _bots], ["menu", _menu]]:
		if only.is_empty() or section[0] in only:
			Look.forget()
			await section[1].call()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Look.path))
	print("Personajes. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func with(changes: Dictionary) -> Dictionary:
	var look := Look.defaults()
	look.merge(changes, true)
	return look


func spawn(at: Vector3, look: Dictionary, items := {}) -> CharacterBody3D:
	var body: CharacterBody3D = PlayerScene.instantiate()
	var keys := Keys.new()
	body.add_child(keys)
	body.movement_input = keys
	body.position = at
	body.scale = Vector3.ONE
	body.starting_items = items
	body.look = look
	stage.add_child(body)
	return body


func open() -> void:
	if stage:
		# Fuera de la señal del esqueleto con la que se miden los huesos.
		await physics_frame
		stage.free()
	stage = Node3D.new()
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(120, 1, 120)
	shape.shape = box
	ground.add_child(shape)
	ground.position.y = -0.5
	stage.add_child(ground)
	root.add_child(stage)
	await frames(2)


## Dónde está un hueso, visto desde el personaje (m del mundo). Se mide ya posado.
func bone(body: CharacterBody3D, name: String) -> Vector3:
	var rig: Skeleton3D = body.get_node(RIG)
	await rig.skeleton_updated
	return rig.global_transform * rig.get_bone_global_pose(rig.find_bone("mixamorig_" + name)).origin - body.global_position


## Suma de los huesos de una extremidad (m).
func limb(body: CharacterBody3D, names: Array) -> float:
	var rig: Skeleton3D = body.get_node(RIG)
	await rig.skeleton_updated
	var total := 0.0
	for i in names.size() - 1:
		var a := rig.global_transform * rig.get_bone_global_pose(rig.find_bone("mixamorig_" + names[i])).origin
		var b := rig.global_transform * rig.get_bone_global_pose(rig.find_bone("mixamorig_" + names[i + 1])).origin
		total += a.distance_to(b)
	return total


# =============================================================================

func _data() -> void:
	check(Look.of(0) == Look.defaults() and Look.build_of(Look.of(0)) == 0, "De fábrica, el modelo tal cual y de cuerpo medio")
	for row in Look.SLIDERS:
		check(row[6] >= row[3] and row[6] <= row[4] and (row[6] - row[3]) % row[5] == 0, "%s empieza dentro de su barra" % row[1])
		Look.step(1, row[0], -1000)
		check(Look.of(1)[row[0]] == row[3], "%s no baja de su mínimo" % row[1])
		Look.step(1, row[0], 1000)
		check(Look.of(1)[row[0]] == row[4], "%s no pasa de su máximo" % row[1])
	check(Look.of(0) == Look.defaults(), "Cambiar a un bot no te cambia a ti")
	for i in Look.BUILDS.size():
		var look := with({&"height": 190, &"skin": &"oni"})
		Look.use_build(look, i)
		check(Look.build_of(look) == i and look.height == 190 and look.skin == &"oni", "%s: respeta altura y skin" % Look.BUILDS[i][0])
		for row in Look.SLIDERS:
			check(look[row[0]] >= row[3] and look[row[0]] <= row[4] and (look[row[0]] - row[3]) % row[5] == 0, "%s: %s cabe en su barra" % [Look.BUILDS[i][0], row[1]])
	var odd := with({&"waist": 3})
	check(Look.build_of(odd) == -1, "Retocado, a medida")
	const Shape = preload("res://scripts/character/body_shape.gd")
	check(not Shape.changes(with({&"sex": &"male"})) and Look.build_of(with({&"sex": &"male"})) == 0, "Hombre o mujer es otro modelo, no otras medidas")
	var faces := {}
	for who in Look.BOTS + 1:
		faces[Look.FACES[who]] = true
	check(faces.size() == Look.BOTS + 1, "De fábrica, cada uno con su cara")

	# Guardar y volver.
	Look.forget()
	Look.of(0).merge({&"skin": &"jade", &"sex": &"male", &"tone": &"dark", &"hair": &"afro01", &"hair_color": &"pink", &"cloth": &"red", &"left_handed": true, &"weapon": &"katana", &"height": 184}, true)
	Look.of(3).merge({&"style": &"evasive", &"jumpy": true, &"camping": 7}, true)
	var before := [Look.of(0).duplicate(), Look.of(3).duplicate()]
	Look.save()
	Look.forget()
	Look.load_saved()
	check(Look.of(0) == before[0] and Look.of(3) == before[1], "Vuelve lo guardado de cada uno")
	check(Look.of(2) == Look.defaults(2), "Y los demás, como estaban")
	# Un archivo tocado a mano o de otra versión.
	var file := ConfigFile.new()
	for pair in [[&"skin", "ogre"], [&"hair", "no_existe"], [&"tone", 3], [&"cloth", "arcoiris"], [&"weapon", 4], [&"style", "raro"], [&"height", 400], [&"waist", "mucho"], [&"jumpy", 1], [&"calf", 2]]:
		file.set_value("tu", pair[0], pair[1])
	file.save(Look.path)
	Look.forget()
	Look.load_saved()
	check(Look.of(0) == with({&"calf": 2}), "Lo que no vale se ignora y lo que vale se queda")


func _bodies() -> void:
	await open()
	var plain = spawn(Vector3.ZERO, {})
	var same = spawn(Vector3(4, 0, 0), Look.defaults())
	var tall = spawn(Vector3(8, 0, 0), with({&"height": 196}))
	var short = spawn(Vector3(12, 0, 0), with({&"height": 160}))
	var lanky = spawn(Vector3(16, 0, 0), with({&"leg_length": 5, &"arm_length": 5, &"neck_length": 5}))
	var stubby = spawn(Vector3(20, 0, 0), with({&"leg_length": -5, &"arm_length": -5}))
	var fat_look := Look.defaults()
	Look.use_build(fat_look, 5)
	var fat = spawn(Vector3(24, 0, 0), fat_look)
	await frames(60)
	check(same.get_node(RIG).get_node_or_null("BodyShape") == null and same.scale == plain.scale and same.max_balance == plain.max_balance, "De fábrica no cambia nada")
	check(is_equal_approx(tall.scale.y, 196.0 / 178.0) and is_equal_approx(short.scale.y, 160.0 / 178.0), "La altura es la del cuerpo entero")
	var head: float = (await bone(plain, "Head")).y
	check(absf((await bone(tall, "Head")).y / head - 196.0 / 178.0) < 0.03, "La cabeza queda a su altura")
	check(tall.is_on_floor() and short.is_on_floor(), "Todos pisan el suelo")
	const LEG := ["LeftUpLeg", "LeftLeg", "LeftFoot"]
	const ARM := ["LeftArm", "LeftForeArm", "LeftHand"]
	var leg := await limb(plain, LEG)
	var arm := await limb(plain, ARM)
	check(absf(await limb(lanky, LEG) / leg - 1.09) < 0.01 and absf(await limb(stubby, LEG) / leg - 0.91) < 0.01, "El largo de las piernas")
	check(absf(await limb(lanky, ARM) / arm - 1.10) < 0.01 and absf(await limb(stubby, ARM) / arm - 0.90) < 0.01, "Y el de los brazos")
	var foot: float = (await bone(plain, "LeftFoot")).y
	for body in [lanky, stubby, fat]:
		var ankle: float = (await bone(body, "LeftFoot")).y
		check(absf(ankle - foot) < 0.03, "Los pies siguen en el suelo: %.3f y %.3f" % [ankle, foot])
	check((await bone(lanky, "Head")).y > head + 0.06, "Más pierna y más cuello, más alto")
	check(fat.body_mass > plain.body_mass and fat.max_balance > plain.max_balance and fat.ground_acceleration < plain.ground_acceleration, "Más peso: más aguante y menos arranque")
	check(is_equal_approx(fat.collision_shape.shape.radius, plain.collision_shape.shape.radius), "La gordura solo se ve")
	var thin_body: MeshInstance3D = plain.get_node(RIG + "/Clothes")
	check(fat.get_node(RIG + "/Clothes").skin != thin_body.skin and fat.get_node(RIG + "/Clothes").mesh == thin_body.mesh, "La ropa engorda sin tocar la de los demás")

	# Andando, los pies tampoco se hunden ni flotan.
	for body in [plain, lanky, stubby]:
		body.movement_input.move = Vector2.UP
	await frames(40)
	var lowest := [INF, INF, INF]
	for i in 60:
		for n in 3:
			var walker = [plain, lanky, stubby][n]
			lowest[n] = minf(lowest[n], (await bone(walker, "LeftFoot")).y)
	check(absf(lowest[1] - lowest[0]) < 0.05 and absf(lowest[2] - lowest[0]) < 0.05, "Andan pisando el suelo: %s" % [lowest])

	# Skins: todas visten a los dos cuerpos.
	const Person = Look.Person
	await open()
	var at := 0.0
	for id: StringName in Look.Skins.choices():
		for sex: StringName in Look.SEXES:
			var body = spawn(Vector3(at, 0, 0), with({&"skin": id, &"sex": sex}))
			at += 2.0
			await frames(3)
			_check_worn(body, "%s, %s" % [id, sex], Look.Skins.covers_hair(id))
			var worn = body.get_node(RIG).get_node_or_null("SkinProps")
			check((worn != null) == (id != Look.Skins.DEFAULT), "%s: sus piezas" % id)
			if worn:
				check(worn.pieces().size() == Look.Skins.props(id).size(), "%s: todas puestas" % id)
	check(Look.Skins.choices().size() >= 12 and &"ogre" not in Look.Skins.choices(), "Hay donde elegir, y el ogro no se elige")

	await open()
	at = 0.0
	for hair: StringName in Person.HAIRS:
		var body = spawn(Vector3(at, 0, 0), with({&"hair": hair}))
		at += 2.0
		await frames(2)
		_check_worn(body, hair, hair == Person.BALD)
	# El color: el elegido manda; si no, el de la skin, y si es una cualquiera, el que le den.
	var red := Color.RED
	check(Person.color(with({}), red) == red and Person.color(with({&"skin": &"suit"}), red) == red, "Un bot va de su color")
	check(Person.color(with({&"skin": &"shinobi"}), red) == Look.Skins.SKINS[&"shinobi"].cloth, "El shinobi, de negro")
	check(Person.color(with({&"skin": &"shinobi", &"cloth": &"green"}), red) == Person.CLOTHS[&"green"][1], "Salvo que se elija otro")
	var body = spawn(Vector3(at, 0, 0), {})
	body.tint(red)
	var dyed := 0
	var clothes: MeshInstance3D = body.get_node(RIG + "/Clothes")
	for i in clothes.mesh.get_surface_count():
		dyed += int(clothes.get_surface_override_material(i).albedo_color == red)
	check(dyed == 1, "Se tiñe la camiseta y no el pantalón")
	body = PlayerScene.instantiate()
	body.is_ogre = true
	body.position = Vector3(at + 6, 0, 0)
	stage.add_child(body)
	await frames(3)
	_check_worn(body, "ogro", true)


func _check_worn(body: CharacterBody3D, who: String, bald: bool) -> void:
	var rig: Skeleton3D = body.get_node(RIG)
	check(not rig.get_node("Beta_Surface").visible and not rig.get_node("Beta_Joints").visible, "%s: ya no es un maniquí" % who)
	var worn := Look.Person.pieces(rig)
	check(worn.size() == Look.Person.PARTS.size() - int(bald), "%s: lleva %d piezas" % [who, worn.size()])
	var triangles := 0
	for mesh in worn:
		for i in mesh.mesh.get_surface_count():
			triangles += mesh.mesh.surface_get_array_index_len(i) / 3
			check(mesh.get_surface_override_material(i) != null, "%s: %s con su material" % [who, mesh.name])
		for i in mesh.skin.get_bind_count():
			if rig.find_bone(mesh.skin.get_bind_name(i)) < 0:
				check(false, "%s: %s pide el hueso %s" % [who, mesh.name, mesh.skin.get_bind_name(i)])
	check(triangles > 2000 and triangles < 4500, "%s: %d triángulos" % [who, triangles])


func _hands() -> void:
	await open()
	var right = spawn(Vector3.ZERO, Look.defaults(), {&"pistol": 1})
	var left = spawn(Vector3(5, 0, 0), with({&"left_handed": true}), {&"pistol": 1})
	for body in [right, left]:
		body.equip(&"pistol")
	await frames(60)
	check(right._weapons.equipped == &"pistol" and left._weapons.equipped == &"pistol", "Los dos la empuñan")
	check(right._melee.main_side == 1 and left._melee.main_side == -1, "Cada uno con su mano")
	var side := {}
	for body in [right, left]:
		var model: Node3D = body._weapons.pose.model
		var hands := {}
		for hand in ["RightHand", "LeftHand"]:
			hands[hand] = (body.global_position + await bone(body, hand)).distance_to(model.global_position)
		side[body] = "RightHand" if hands.RightHand < hands.LeftHand else "LeftHand"
	check(side[right] == "RightHand" and side[left] == "LeftHand", "La pistola va en la mano favorita: %s" % [side.values()])
	# El zurdo es el reflejo del diestro: guardia, cámara y dónde cuelga cada cosa.
	check(right._melee.lead_side == 1 and left._melee.lead_side == -1, "Cada uno adelanta el hombro de su mano")
	check(right._camera_controller._shoulder > 0.1 and left._camera_controller._shoulder < -0.1, "Y la cámara mira por encima de ese hombro")
	for id: StringName in left._gear.MOUNTS:
		var a: Transform3D = right._gear._placements[id]
		var b: Transform3D = left._gear._placements[id]
		var middle: Vector3 = right._gear._rest[id].origin
		check(absf((a.origin.x - middle.x) + (b.origin.x - middle.x)) < 0.12 and (a.basis.z * Vector3(-1, 1, 1)).distance_to(b.basis.z) < 0.01,
			"%s cuelga del lado contrario: %s y %s" % [id, a.origin, b.origin])

	# El arma favorita pasa sola a la mano aunque ya se lleve otra.
	await open()
	var fan = spawn(Vector3.ZERO, with({&"weapon": &"baton"}), {&"katana": 1})
	var other = spawn(Vector3(8, 0, 0), Look.defaults(), {&"katana": 1})
	await frames(10)
	for body in [fan, other]:
		body.equip(&"katana")
	await frames(40)
	for body in [fan, other]:
		var item := Pickup.new()
		item.item = "baton"
		stage.add_child(item)
		item.global_position = body.global_position
		check(item.give(body), "Recoge la porra")
		if body == fan:
			check(is_equal_approx(item.appeal(body) if item.is_available() else 0.0, 0.0), "Ya no queda en el suelo")
	await frames(60)
	check(fan._weapons.equipped == &"baton", "La favorita pasa a la mano: %s" % fan._weapons.equipped)
	check(other._weapons.equipped == &"katana", "Otra cualquiera, no: %s" % other._weapons.equipped)


func _falls() -> void:
	await open()
	var look := with({&"leg_length": 5, &"arm_length": 5, &"height": 190, &"skin": &"oni", &"fat": 8})
	var body = spawn(Vector3.ZERO, look)
	await frames(40)
	var leg := await limb(body, ["LeftUpLeg", "LeftLeg", "LeftFoot"])
	body.knock_down(Vector3(0, 1, 4))
	await frames(50)
	check(body._ragdoll.is_active, "Cae")
	var fallen := await limb(body, ["LeftUpLeg", "LeftLeg", "LeftFoot"])
	check(absf(fallen / leg - 1.0) < 0.06, "En el suelo mide lo mismo: %.2f" % (fallen / leg))
	check((await bone(body, "Head")).length() < 6.0, "Sin salir despedido")
	var up := false
	for i in 600:
		await physics_frame
		if not body._ragdoll.is_active and body.is_on_floor():
			up = true
			break
	await frames(150)
	check(up, "Se levanta")
	check(absf(await limb(body, ["LeftUpLeg", "LeftLeg", "LeftFoot"]) / leg - 1.0) < 0.02, "Con sus medidas")
	check(absf((await bone(body, "LeftFoot")).y) < 0.2, "Y de pie en el suelo")


func _bots() -> void:
	for i in Bots.LEVELS.size():
		var level: Dictionary = Bots.LEVELS[i]
		var below: Dictionary = Bots.beside(i, -1)
		var above: Dictionary = Bots.beside(i, 1)
		check(Look.temper(level, below, above, Look.defaults()) == level, "%s: de fábrica, su nivel" % level.name)
		var calm := Look.temper(level, below, above, with({&"style": &"defensive"}))
		var wild := Look.temper(level, below, above, with({&"style": &"aggressive"}))
		check(calm.pause[0] > wild.pause[0] and calm.guard > wild.guard, "%s: el agresivo ataca más y se cubre menos" % level.name)
		check(Look.temper(level, below, above, with({&"accuracy": 10})).spread < level.spread, "%s: con puntería falla menos" % level.name)
		check(Look.temper(level, below, above, with({&"alertness": 0})).notice > level.notice, "%s: distraído, tarda más en verte" % level.name)
		var better := Look.temper(level, below, above, with({&"skill": 5}))
		check(better.spread <= level.spread and better.vitality == level.vitality, "%s: más diestro, con la misma vida" % level.name)

	# En una arena: cada bot es quien se configuró.
	Look.of(1).merge({&"skin": &"machine", &"height": 196, &"jumpy": true, &"left_handed": true}, true)
	Look.of(2).merge({&"camping": 10}, true)
	Rules.current = Rules.DEFAULTS.duplicate()
	Rules.current.bots = 2
	var arena = load(Rules.SCENES[Rules.Place.TOWER]).instantiate()
	root.add_child(arena)
	for i in 300:
		await physics_frame
		if arena.is_ready and arena.brains.size() == 2:
			break
	check(arena.brains.size() == 2, "Salen los dos")
	var first = arena.brains[0]
	var second = arena.brains[1]
	check(first.body.look == Look.of(1) and first.manner.jumpy and first.body.scale.y > 1.05, "El primero, con lo suyo")
	check(second.manner.camping == 10 and is_equal_approx(second.body.scale.y, 1.0), "El segundo, con lo suyo")
	var hops := 0
	var was := true
	for i in 1500:
		await physics_frame
		var ground: bool = first.body.is_on_floor()
		if was and not ground:
			hops += 1
		was = ground
	check(first.state != null and hops > 0, "El saltarín salta: %d" % hops)
	arena.free()


func _menu() -> void:
	Look.forget()
	# El menú carga lo guardado: que no sea lo de otra sección.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Look.path))
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	await frames(3)
	menu.looks_button.pressed.emit()
	await frames(3)
	var looks = menu.looks
	check(looks != null and looks.is_visible_in_tree() and not menu._list.is_visible_in_tree(), "Se abre en el sitio de la lista")
	check(looks.rows[&"who"].has_focus(), "El teclado empieza en el personaje")
	for who in [0, 1]:
		while looks.who != who:
			looks.step(&"who", 1)
		check((Look.Page.BEHAVIOR in looks.pages()) == (who > 0), "El comportamiento es de los bots")
		for page in looks.pages():
			while looks.page != page:
				looks.step(&"page", 1)
			await frames(2)
			for control in looks.rows.values() + [looks.back_button, looks.reset_button, looks.preview]:
				check(not control.visible or Rect2(Vector2.ZERO, Vector2(root.size)).encloses(control.get_global_rect()), "Página %d: %s cabe" % [page, control.name])
	# Al volver a quien juega estando en comportamiento, cambia de página.
	looks.step(&"who", -1)
	check(looks.who == 0 and looks.page == Look.Page.LOOK, "Tú no tienes esa página")
	for i in 9:
		check(looks.name_of(i) != "", "Todos tienen nombre")
	looks.step(&"skin", 1)
	looks.step(&"hand", 1)
	looks.step(&"build", 1)
	looks.step(&"sex", 1)
	looks.step(&"profile", 1)
	for id in [&"cloth", &"hair", &"hair_color", &"tone"]:
		var old: StringName = Look.of(0)[id]
		looks.step(id, 1)
		check(Look.of(0)[id] != old and looks.rows[id]._value.text != "", "%s cambia" % id)
	check(Look.of(0).sex == &"male" and Look.of(0).profile == &"warrior", "También sexo y perfil")
	check(Look.of(0).skin != Look.Skins.DEFAULT and Look.of(0).left_handed and Look.build_of(Look.of(0)) == 1, "Las filas cambian lo elegido")
	looks.step(&"waist", 1)
	check(looks.rows[&"build"]._value.text == Look.CUSTOM_BUILD, "Retocado, a medida")
	var chosen := Look.of(0).duplicate()
	var event := InputEventKey.new()
	event.physical_keycode = KEY_ESCAPE
	event.keycode = KEY_ESCAPE
	event.pressed = true
	root.push_input(event)
	await frames(3)
	check(menu.looks == null and menu._list.is_visible_in_tree() and menu.looks_button.has_focus(), "Escape vuelve al menú")
	Look.forget()
	Look.load_saved()
	check(Look.of(0) == chosen, "Y queda guardado")
	menu.show_looks(true)
	await frames(2)
	menu.looks.reset_button.pressed.emit()
	check(Look.of(0) == Look.defaults(), "Como al principio")
	menu.show_looks(false)
	menu.free()
