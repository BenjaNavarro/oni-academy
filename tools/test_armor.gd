extends SceneTree
## godot --headless --fixed-fps 60 --script tools/test_armor.gd
## Armadura por piezas: cada una cubre su zona, se gasta, se rompe, se cambia y se ve puesta.

const PlayerScene = preload("res://scenes/player.tscn")
const Keys = preload("res://scripts/bots/bot_input.gd")
const Armor = preload("res://scripts/player/armor/armor_catalog.gd")
const BodyArmor = preload("res://scripts/player/armor/body_armor.gd")
const HitZone = preload("res://scripts/player/armor/hit_zone.gd")
const Items = preload("res://scripts/inventory/item_catalog.gd")
const Floor = preload("res://scripts/shooter/shooter_catalog.gd")
const Slot = Armor.Slot

var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_pieces()
	await _on_body()
	print("Armaduras. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _pieces() -> void:
	for slot in Armor.SLOT_NAMES:
		check(Armor.PIECES.values().filter(func(row: Dictionary) -> bool: return row.slot == slot).size() >= 2, "%s: hay de dónde elegir" % Armor.SLOT_NAMES[slot])
	for id: StringName in Armor.PIECES:
		check(Items.ITEMS.has(id) and Items.weight(id) > 0.0, "%s pesa" % id)
		check(Floor.ITEMS.has(id) and Floor.ITEMS[id].kind == Floor.Kind.ARMOR, "%s se puede encontrar" % id)
	var worn := BodyArmor.new()
	var broken := []
	worn.broken.connect(func(id: StringName) -> void: broken.append(id))
	worn.wear(&"helm")
	worn.wear(&"vest")
	check(worn.pieces().size() == 2 and is_equal_approx(worn.total(), 100.0), "Se combinan piezas de dos clases")
	check(is_equal_approx(worn.absorb(10.0, Slot.HEAD), 3.0) and is_equal_approx(worn.points(Slot.HEAD), 43.0), "El yelmo para el 70 % y se gasta")
	check(is_equal_approx(worn.points(Slot.CHEST), 50.0), "Lo que da en la cabeza no toca el chaleco")
	check(is_equal_approx(worn.absorb(10.0, Slot.LEGS), 10.0), "Sin pieza en las piernas pasa todo")
	var before := worn.wear(&"plate")
	check(before.id == &"vest" and worn.wears(&"plate") and not worn.wears(&"vest"), "Una pieza por zona: la coraza releva al chaleco")
	check(worn.gain(&"vest") == 0.0 and worn.gain(&"greaves") == 1.0, "Solo mejora lo que vale más o cubre algo nuevo")
	worn.absorb(500.0, Slot.HEAD)
	check(broken == [&"helm"] and worn.points(Slot.HEAD) == 0.0, "Sin puntos, se rompe")


func _shoot(body: CharacterBody3D, bone: String) -> void:
	var rig: Skeleton3D = body._rig()
	var at := HitZone._bone(rig, bone)
	# De lado para los brazos y las piernas: de frente los tapa el torso.
	body.receive_shot(Vector3.FORWARD, at, 10.0, 0.5)


func _mend(body: CharacterBody3D) -> void:
	body.vitality.heal(500.0)
	body.vitality.wounds = 0.0
	body.vitality.trauma = 0.0


func _on_body() -> void:
	var stage := Node3D.new()
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	shape.shape = box
	ground.add_child(shape)
	ground.position.y = -0.5
	stage.add_child(ground)
	root.add_child(stage)
	var body: CharacterBody3D = PlayerScene.instantiate()
	var keys := Keys.new()
	body.add_child(keys)
	body.movement_input = keys
	body.scale = Vector3.ONE
	body.starting_items = {}
	stage.add_child(body)
	await frames(20)
	for row in [["Head", &"helm", Slot.HEAD], ["Spine1", &"plate", Slot.CHEST], ["LeftLeg", &"greaves", Slot.LEGS]]:
		body.body_armor.clear()
		_mend(body)
		await frames(2)
		_shoot(body, row[0])
		var bare: float = body.vitality.wounds
		_mend(body)
		body.body_armor.wear(row[1])
		await frames(2)
		_shoot(body, row[0])
		check(bare > 0.0 and body.vitality.wounds < bare * 0.5, "%s protege de una bala ahí: %.1f en vez de %.1f" % [row[1], body.vitality.wounds, bare])
		check(body.body_armor.points(row[2]) < float(Armor.PIECES[row[1]].armor), "Y se gasta")
	# Con todo lo demás puesto, la cabeza descubierta sigue siendo un punto débil.
	body.body_armor.clear()
	for id in [&"plate", &"pauldrons", &"greaves"]:
		body.body_armor.wear(id)
	_mend(body)
	await frames(2)
	_shoot(body, "Head")
	check(body.last_headshot and body.vitality.wounds > 15.0, "Sin casco, el tiro a la cabeza entra entero")
	check(is_equal_approx(body.body_armor.total(), 200.0), "Y no gasta lo demás")
	stage.free()
	await process_frame
