extends Node3D
## Objeto del suelo de las arenas: se recoge al pasar por encima, si sirve de
## algo, y vuelve a aparecer. El origen está a ras de suelo.

const Catalog = preload("res://scripts/shooter/shooter_catalog.gd")
const ItemModels = preload("res://scripts/inventory/item_models.gd")
const Items = preload("res://scripts/inventory/item_catalog.gd")
const Guns = preload("res://scripts/player/weapons/gun_catalog.gd")
const WeaponModel = preload("res://scripts/player/weapons/weapon_model.gd")
const Melee = preload("res://scripts/player/melee/melee_catalog.gd")
const OffHand = preload("res://scripts/player/off_hand.gd")
const GROUP := &"shooter_pickups"
## Distancia horizontal y vertical (m) a la que se recoge.
const REACH := 0.9
const REACH_HEIGHT := 1.2
## Lo que vale para un bot un arma cuerpo a cuerpo que no mejora la que tiene.
const SPARE_WORTH := 0.5
## Con el inventario realista, un bot no se carga más que esto (parte de su capacidad).
const BOT_LOAD := 0.85

@export_enum("knife", "baton", "staff", "hammer", "katana", "shotgun", "smg", "rifle", "launcher", "rail", "vest", "plate", "barrier", "vial", "medkit", "ammo", "grenades", "shield", "backpack") var item := "shotgun"

## Segundos para volver; 0 = está en el suelo.
var wait := 0.0
## Arma que soltó alguien al caer: trae esta munición y no vuelve.
var dropped_ammo := -1
## Segundos que le quedan en el suelo al arma soltada.
var expires := 0.0
## Tirado en el suelo, a su tamaño, en vez de flotar y girar sobre una base de color.
var lying := false
var _visual := Node3D.new()
var _time := randf() * TAU


var data: Dictionary:
	get:
		return Catalog.ITEMS[StringName(item)]


func _ready() -> void:
	add_to_group(GROUP)
	add_child(_visual)
	_build()


func is_available() -> bool:
	return wait <= 0.0


func in_reach(body: Node3D) -> bool:
	var offset := body.global_position - global_position
	return absf(offset.y) < REACH_HEIGHT and Vector2(offset.x, offset.z).length() < REACH


## Cuánto le sirve a `body` ahora mismo, de 0 (no puede cogerlo) en adelante.
func worth(body: CharacterBody3D) -> float:
	var value: float = data.value
	var id := StringName(item)
	var weapons = body._weapons
	match data.kind:
		Catalog.Kind.WEAPON:
			if not body.inventory.has(id):
				return value
			var room: int = weapons.rounds_limit(id) - weapons.rounds(id)
			return value * 0.4 * room / weapons.rounds_limit(id)
		Catalog.Kind.ARMOR:
			var gain: float = data.armor * data.absorb - body.armor * body.armor_absorb
			return value * clampf(gain / (data.armor * data.absorb), 0.0, 1.0)
		Catalog.Kind.HEALTH:
			if _is_stored(body):
				var kits: int = body.inventory.count(id)
				return value / (1 + kits) if kits < Items.stack_limit(id) else 0.0
			var missing: float = body.vitality.wounds + body.vitality.trauma
			return value * clampf(missing / data.heal, 0.0, 1.5) if missing > 1.0 else 0.0
		Catalog.Kind.AMMO:
			for gun in Guns.GUNS:
				if gun != &"pistol" and body.inventory.has(gun) and weapons.rounds(gun) < weapons.rounds_limit(gun):
					return value
		Catalog.Kind.GRENADE:
			return value * (1.0 - float(body.inventory.count(&"grenade")) / data.limit)
		Catalog.Kind.MELEE:
			if body.inventory.has(id):
				return 0.0
			if id in OffHand.BLADES and not body.inventory.has(&"shield") and Melee.is_weapon(body._main_hand()) \
					and body._off_hand.partner_of(body._main_hand(), body.inventory) == &"" and not Melee.is_long(body._main_hand()):
				# Le falta una segunda arma.
				return value * 0.7
			for other in Catalog.ITEMS:
				if Catalog.ITEMS[other].kind == Catalog.Kind.MELEE and body.inventory.has(other) and Catalog.ITEMS[other].value > value:
					return SPARE_WORTH
			return value
		Catalog.Kind.SHIELD:
			return 0.0 if body.inventory.has(&"shield") else value
		Catalog.Kind.PACK:
			return 0.0 if body.inventory.has(id) else value
	return 0.0


## Kilos que añadiría a `body` con el inventario realista.
func extra_weight(body: CharacterBody3D) -> float:
	var id := StringName(item)
	match data.kind:
		Catalog.Kind.WEAPON:
			var rounds: int = dropped_ammo if dropped_ammo >= 0 else Guns.GUNS[id].pickup
			return (0.0 if body.inventory.has(id) else Items.weight(id)) + rounds * float(Guns.GUNS[id].get("round", 0.0))
		Catalog.Kind.MELEE, Catalog.Kind.SHIELD, Catalog.Kind.PACK:
			return Items.weight(id)
		Catalog.Kind.ARMOR:
			return float(data.weight) - body.worn_weight()
		Catalog.Kind.GRENADE:
			return Items.weight(&"grenade") * mini(data.amount, data.limit - body.inventory.count(&"grenade"))
		Catalog.Kind.HEALTH:
			return Items.weight(id) if _is_stored(body) else 0.0
	return 0.0


## Parte de la capacidad que ocuparía `body` al llevárselo.
func load_after(body: CharacterBody3D) -> float:
	return (body.carried_weight() + extra_weight(body)) / (body.inventory.total_capacity() + Items.capacity_bonus(StringName(item)))


## Lo que le interesa a un bot: lo que le sirve y, si pesa, lo que le va a frenar.
func appeal(body: CharacterBody3D) -> float:
	var value := worth(body)
	if value <= 0.0 or not body.realistic_inventory:
		return value
	var after := load_after(body)
	# Lo que no añade carga siempre conviene.
	if after <= body.load_ratio():
		return value
	return 0.0 if after > BOT_LOAD else value * (1.0 - 0.6 * smoothstep(0.4, BOT_LOAD, after))


## Con el inventario realista, el botiquín se guarda para usarlo después.
func _is_stored(body: CharacterBody3D) -> bool:
	return body.realistic_inventory and item == "medkit"


## Se lo da a `body` si le sirve.
func give(body: CharacterBody3D) -> bool:
	if not is_available() or worth(body) <= 0.0:
		return false
	var id := StringName(item)
	var weapons = body._weapons
	match data.kind:
		Catalog.Kind.WEAPON:
			var amount: int = dropped_ammo if dropped_ammo >= 0 else Guns.GUNS[id].pickup
			if body.inventory.has(id):
				weapons.add_rounds(id, amount)
			else:
				weapons.set_rounds(id, amount)
			if body.inventory.add(id) > 0 and weapons.equipped == &"pistol":
				# El arma nueva sustituye sola a la pistola.
				body._make_room_for(id)
				weapons.select(id, true)
		Catalog.Kind.MELEE:
			# A puño limpio sale sola a la mano, salvo en mitad de un golpe.
			if body.inventory.add(id) > 0 and not body._melee.is_busy:
				if body._main_hand() == &"unarmed":
					body._make_room_for(id)
					weapons.select(id, true)
				else:
					# Si es corta, acompaña en la otra mano a la que ya llevaba.
					body._pair_weapons(body._main_hand())
		Catalog.Kind.GRENADE:
			body.inventory.add(&"grenade", mini(data.amount, data.limit - body.inventory.count(&"grenade")))
		Catalog.Kind.SHIELD:
			# Va a la espalda; la rueda hacia arriba lo pasa a la otra mano.
			body.inventory.add(&"shield")
		Catalog.Kind.ARMOR:
			body.armor = data.armor
			body.armor_absorb = data.absorb
			body.armor_weight = data.weight
		Catalog.Kind.PACK:
			body.inventory.add(id)
		Catalog.Kind.HEALTH when _is_stored(body):
			body.inventory.add(id)
		Catalog.Kind.HEALTH:
			# Primero las heridas; lo que sobre quita trauma.
			var heal: float = data.heal
			var wounds: float = minf(heal, body.vitality.wounds)
			body.vitality.trauma = maxf(0.0, body.vitality.trauma - (heal - wounds))
			body.vitality.treat(wounds)
		Catalog.Kind.AMMO:
			for gun in Guns.GUNS:
				if gun != &"pistol" and body.inventory.has(gun):
					weapons.add_rounds(gun, Guns.GUNS[gun].pickup)
	if dropped_ammo >= 0:
		remove_from_group(GROUP)
		queue_free()
	wait = data.respawn
	visible = false
	return true


func restore() -> void:
	wait = 0.0
	visible = true


func _physics_process(delta: float) -> void:
	if expires > 0.0:
		expires -= delta
		if expires <= 0.0:
			queue_free()
			return
	if wait > 0.0:
		wait -= delta
		if wait <= 0.0:
			restore()
		return
	if lying:
		return
	_time += delta
	_visual.rotation.y = _time * 1.6
	_visual.position.y = 0.6 + sin(_time * 2.4) * 0.08


func _build() -> void:
	var color: Color = data.color
	match data.kind:
		Catalog.Kind.WEAPON, Catalog.Kind.MELEE:
			var model := WeaponModel.new()
			model.build(StringName(item))
			model.scale = Vector3.ONE * (1.0 if lying else 1.4)
			# Gira sobre su centro.
			model.position.z = 0.3 if data.kind == Catalog.Kind.WEAPON else -ItemModels.bounds(model).get_center().z * 1.4
			_visual.add_child(model)
		Catalog.Kind.ARMOR:
			var tall := 0.5 if item == "plate" else 0.42
			_box(Vector3(0.46, tall, 0.14), color, Vector3.ZERO, item == "barrier")
			for x in [-0.15, 0.15]:
				_box(Vector3(0.1, 0.14, 0.16), color.darkened(0.3), Vector3(x, tall * 0.5 + 0.05, 0))
		Catalog.Kind.HEALTH:
			var size := 0.16 if item == "vial" else 0.34
			_box(Vector3(size, size, size), Color("eeeae0"), Vector3.ZERO)
			_box(Vector3(size + 0.02, size * 0.28, size * 0.28), color, Vector3.ZERO, true)
			_box(Vector3(size * 0.28, size + 0.02, size * 0.28), color, Vector3.ZERO, true)
		Catalog.Kind.SHIELD:
			_visual.add_child(ItemModels.shield())
		Catalog.Kind.PACK:
			var pack := ItemModels.backpack()
			# De pie: el modelo tiene la parte de arriba hacia +Z.
			pack.rotation.x = -PI / 2.0
			_visual.add_child(pack)
		Catalog.Kind.GRENADE:
			for x in [-0.1, 0.1]:
				_box(Vector3(0.14, 0.2, 0.14), Color("3f5a34"), Vector3(x, 0, 0))
				_box(Vector3(0.07, 0.06, 0.07), color, Vector3(x, 0.13, 0), true)
		Catalog.Kind.AMMO:
			_box(Vector3(0.34, 0.2, 0.22), Color("3f4a33"), Vector3.ZERO)
			_box(Vector3(0.35, 0.05, 0.13), WeaponModel.BRASS, Vector3(0, 0.04, 0))
	if lying:
		_lay_down()
		return
	# Base de color en el suelo, para verlo de lejos.
	var pad := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.45
	disc.bottom_radius = 0.5
	disc.height = 0.04
	disc.material = _material(color, true)
	pad.mesh = disc
	pad.position.y = 0.02
	add_child(pad)


## Apoya el modelo en el suelo por su cara más ancha, girado al azar pero siempre igual en
## el mismo sitio.
func _lay_down() -> void:
	var bounds := ItemModels.bounds(_visual)
	var tip := Basis.IDENTITY
	match bounds.size.min_axis_index():
		Vector3.AXIS_X:
			tip = Basis(Vector3.BACK, PI / 2.0)
		Vector3.AXIS_Z:
			tip = Basis(Vector3.RIGHT, -PI / 2.0)
	var pose := Basis(Vector3.UP, fposmod(position.x * 2.3 + position.z * 3.7, TAU)) * tip
	var placed := Transform3D(pose, Vector3.ZERO) * bounds
	var center := placed.get_center()
	_visual.transform = Transform3D(pose, Vector3(-center.x, 0.01 - placed.position.y, -center.z))


func _box(size: Vector3, color: Color, at: Vector3, glow := false) -> void:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _material(color, glow)
	part.mesh = mesh
	part.position = at
	_visual.add_child(part)


func _material(color: Color, glow: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	if glow:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 0.7
	return material
