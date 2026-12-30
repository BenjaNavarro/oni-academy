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
const Armor = preload("res://scripts/player/armor/armor_catalog.gd")
const Bake = preload("res://scripts/inventory/model_bake.gd")
const GROUP := &"shooter_pickups"
## Distancia horizontal y vertical (m) a la que se recoge.
const REACH := 0.9
const REACH_HEIGHT := 1.2
## Lo que vale para un bot un arma cuerpo a cuerpo que no mejora la que tiene.
const SPARE_WORTH := 0.5
## Con el inventario realista, un bot no se carga más que esto (parte de su capacidad).
const BOT_LOAD := 0.85
## Cuánto más se desvía un bot a por su arma favorita.
const FAVORITE := 2.0

@export_enum("knife", "baton", "staff", "hammer", "katana", "shotgun", "smg", "rifle", "launcher", "rail", "vest", "plate", "barrier", "cap", "bracers", "kneepads", "helm", "pauldrons", "greaves", "vial", "medkit", "ammo", "grenades", "shield", "backpack", "pistol", "bandage", "carbine", "lever", "crossbow", "longbow", "quarterstaff", "longsword", "luma", "cleaver", "vibro", "riot_shield", "pistol_ammo", "rifle_ammo", "shells", "bolts", "arrows", "cells", "bombs") var item := "shotgun"

## Segundos para volver; 0 = está en el suelo.
var wait := 0.0
## Vuelve a aparecer al rato de recogerlo.
var returns := true
## Lo soltó alguien al caer: no vuelve. Un arma de fuego trae esta munición.
var dropped_ammo := -1
## Unidades que trae, si no son las de siempre.
var amount := -1
## Puntos que le quedan a la pieza de armadura; -1, entera.
var points := -1.0
## Segundos que le quedan en el suelo a lo soltado.
var expires := 0.0
## Tirado en el suelo, a su tamaño, en vez de flotar y girar sobre una base de color.
var lying := false
## Tipos de munición por los que va pasando, uno cada vez que vuelve, y de cuántos en cuántos.
var types: Array[String] = []
var turn_step := 1
var _turn := 0
var _visual := Node3D.new()
## [objeto, si está tirado] -> su modelo ya fundido, que comparten todos los iguales.
static var _baked := {}
static var _pads := {}
var _pad: MeshInstance3D
var _time := randf() * TAU


var data: Dictionary:
	get:
		return Catalog.ITEMS[StringName(item)]


func _ready() -> void:
	add_to_group(GROUP)
	add_child(_visual)
	_build()


## Turna los tipos de munición, desde el `first`.
func rotate_types(all: Array[String], first: int, step: int) -> void:
	types = all
	turn_step = step
	_turn = first
	item = types[first % types.size()]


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
	# A un ogro solo le sirve curarse.
	if body.is_ogre and data.kind != Catalog.Kind.HEALTH:
		return 0.0
	match data.kind:
		Catalog.Kind.WEAPON:
			if not body.inventory.has(id):
				# Descargada solo sirve cuando aparezca munición.
				return value if dropped_ammo != 0 or id == &"pistol" else value * 0.05
			if id == &"pistol":
				return value * 0.6 if body.inventory.count(id) < Items.stack_limit(id) else 0.0
			var room: int = weapons.rounds_limit(id) - weapons.rounds(id)
			return value * 0.4 * room / weapons.rounds_limit(id)
		Catalog.Kind.ARMOR:
			var left := points if points >= 0.0 else float(Armor.PIECES[id].armor)
			return value * body.body_armor.gain(id, left) * minf(left / float(Armor.PIECES[id].armor) + 0.2, 1.0)
		Catalog.Kind.HEALTH:
			if _is_stored(body):
				var kits: int = body.inventory.count(id)
				return value / (1 + kits) if kits < Items.stack_limit(id) else 0.0
			var missing: float = body.vitality.wounds + body.vitality.trauma
			return value * clampf(missing / data.heal, 0.0, 1.5) if missing > 1.0 else 0.0
		Catalog.Kind.AMMO:
			for gun in _fed():
				if body.inventory.has(gun) and weapons.rounds(gun) < weapons.rounds_limit(gun):
					return value
		Catalog.Kind.GRENADE:
			return value * (1.0 - float(body.inventory.count(&"grenade")) / data.limit)
		Catalog.Kind.MELEE:
			if body.inventory.has(id):
				# Otra igual, para la otra mano.
				var pairs: bool = OffHand.pairs(id, id) and body.inventory.count(id) < Items.stack_limit(id)
				return value * 0.5 if pairs and not _shielded(body) else 0.0
			if id in OffHand.BLADES and not _shielded(body) and Melee.is_weapon(body._main_hand()) \
					and body._off_hand.partner_of(body._main_hand(), body.inventory) == &"" and not Melee.is_long(body._main_hand()):
				# Le falta una segunda arma.
				return value * 0.7
			for other in Catalog.ITEMS:
				if Catalog.ITEMS[other].kind == Catalog.Kind.MELEE and body.inventory.has(other) and Catalog.ITEMS[other].value > value:
					return SPARE_WORTH
			return value
		Catalog.Kind.SHIELD:
			return 0.0 if _shielded(body) else value
		Catalog.Kind.PACK:
			return 0.0 if body.inventory.has(id) else value
		Catalog.Kind.SUPPLY:
			return value if body.inventory.count(id) < Items.stack_limit(id) else 0.0
	return 0.0


## Con un escudo de cualquier clase no hace falta otro.
static func _shielded(body: CharacterBody3D) -> bool:
	return OffHand.Shields.carried(body.inventory) != &""


## Armas a las que sirve esta munición. La pistola no gasta en las arenas.
func _fed() -> Array:
	return Guns.GUNS.keys().filter(func(gun: StringName) -> bool:
		return gun != &"pistol" and (item == "ammo" or Guns.ammo_of(gun) == StringName(item)))


## Unidades que da de una vez.
func _units() -> int:
	return amount if amount > 0 else int(data.get("amount", 1))


## Kilos que añadiría a `body` con el inventario realista.
func extra_weight(body: CharacterBody3D) -> float:
	var id := StringName(item)
	match data.kind:
		Catalog.Kind.WEAPON:
			if id == &"pistol":
				return Items.weight(id)
			var rounds: int = dropped_ammo if dropped_ammo >= 0 else Guns.GUNS[id].pickup
			return (0.0 if body.inventory.has(id) else Items.weight(id)) + rounds * float(Guns.GUNS[id].get("round", 0.0))
		Catalog.Kind.MELEE, Catalog.Kind.SHIELD, Catalog.Kind.PACK:
			return Items.weight(id)
		Catalog.Kind.ARMOR:
			var worn: Dictionary = body.body_armor.piece(Armor.slot_of(id))
			return Items.weight(id) - (Items.weight(worn.id) if not worn.is_empty() else 0.0)
		Catalog.Kind.GRENADE:
			return Items.weight(&"grenade") * mini(_units(), data.limit - body.inventory.count(&"grenade"))
		Catalog.Kind.HEALTH:
			return Items.weight(id) if _is_stored(body) else 0.0
		Catalog.Kind.SUPPLY:
			return Items.weight(id) * _units()
	return 0.0


## Parte de la capacidad que ocuparía `body` al llevárselo.
func load_after(body: CharacterBody3D) -> float:
	return (body.carried_weight() + extra_weight(body)) / (body.inventory.total_capacity() + Items.capacity_bonus(StringName(item)))


## Lo que le interesa a un bot: lo que le sirve y, si pesa, lo que le va a frenar.
func appeal(body: CharacterBody3D) -> float:
	var value := worth(body) * (FAVORITE if body.favors(StringName(item)) else 1.0)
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
			if id == &"pistol":
				if body.inventory.add(id) > 0 and body._main_hand() == id:
					body._pair_weapons(id)
				_take_away()
				return true
			var bullets: int = dropped_ammo if dropped_ammo >= 0 else Guns.GUNS[id].pickup
			if body.inventory.has(id):
				weapons.add_rounds(id, bullets)
			else:
				weapons.set_rounds(id, bullets)
			if body.inventory.add(id) > 0 and (weapons.equipped == &"pistol" or body.favors(id)) and bullets > 0:
				# El arma nueva sustituye sola a la pistola; la favorita, a cualquiera.
				body._make_room_for(id)
				weapons.select(id, true)
		Catalog.Kind.MELEE:
			# A puño limpio sale sola a la mano, salvo en mitad de un golpe.
			if body.inventory.add(id) > 0 and not body._melee.is_busy:
				if body._main_hand() == &"unarmed" or body.favors(id):
					body._make_room_for(id)
					weapons.select(id, true)
				else:
					# Si es corta, acompaña en la otra mano a la que ya llevaba.
					body._pair_weapons(body._main_hand())
		Catalog.Kind.GRENADE:
			body.inventory.add(&"grenade", mini(_units(), data.limit - body.inventory.count(&"grenade")))
		Catalog.Kind.SHIELD:
			# Va a la espalda; la rueda hacia arriba lo pasa a la otra mano.
			body.inventory.add(id)
		Catalog.Kind.ARMOR:
			body.body_armor.wear(id, points)
		Catalog.Kind.PACK:
			body.inventory.add(id)
		Catalog.Kind.SUPPLY:
			body.inventory.add(id, _units())
		Catalog.Kind.HEALTH when _is_stored(body):
			body.inventory.add(id)
		Catalog.Kind.HEALTH:
			# Primero las heridas; lo que sobre quita trauma.
			var heal: float = data.heal
			var wounds: float = minf(heal, body.vitality.wounds)
			body.vitality.trauma = maxf(0.0, body.vitality.trauma - (heal - wounds))
			body.vitality.treat(wounds)
		Catalog.Kind.AMMO:
			for gun in _fed():
				if body.inventory.has(gun):
					weapons.add_rounds(gun, Guns.GUNS[gun].pickup)
	_take_away()
	return true


func _take_away() -> void:
	if dropped_ammo >= 0:
		remove_from_group(GROUP)
		queue_free()
	wait = data.respawn if returns else INF
	visible = false


func restore() -> void:
	wait = 0.0
	if not types.is_empty():
		_turn += turn_step
		item = types[_turn % types.size()]
		for part in _visual.get_children():
			part.free()
		_build()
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


## Flotar y girar solo se ve: va por cuadro dibujado, y nada si no está o está tirado.
func _process(delta: float) -> void:
	if lying or not visible:
		return
	_time += delta
	_visual.rotation.y = _time * 1.6
	_visual.position.y = 0.6 + sin(_time * 2.4) * 0.08


func _build() -> void:
	var key := [item, lying]
	if not _baked.has(key):
		_assemble()
		_baked[key] = Bake.bake(_visual)
		for part in _visual.get_children():
			part.free()
	for row in _baked[key]:
		var model := MeshInstance3D.new()
		model.mesh = row[0]
		if not row[1]:
			model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual.add_child(model)
	if lying:
		_lay_down()
		return
	# Base de color en el suelo, para verlo de lejos.
	if _pad == null:
		_pad = MeshInstance3D.new()
		# Plana sobre el suelo: su sombra no se ve.
		_pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pad.position.y = 0.02
		add_child(_pad)
	_pad.mesh = _pad_of(data.color)


func _pad_of(color: Color) -> Mesh:
	if not _pads.has(color):
		var disc := CylinderMesh.new()
		disc.top_radius = 0.45
		disc.bottom_radius = 0.5
		disc.height = 0.04
		disc.material = _material(color, true)
		_pads[color] = disc
	return _pads[color]


## El modelo, pieza a pieza.
func _assemble() -> void:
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
			var piece := ItemModels.build(StringName(item))
			piece.scale = Vector3.ONE * (1.0 if lying else 1.25)
			_visual.add_child(piece)
		Catalog.Kind.HEALTH:
			var size := 0.16 if item == "vial" else 0.34
			_box(Vector3(size, size, size), Color("eeeae0"), Vector3.ZERO)
			_box(Vector3(size + 0.02, size * 0.28, size * 0.28), color, Vector3.ZERO, true)
			_box(Vector3(size * 0.28, size + 0.02, size * 0.28), color, Vector3.ZERO, true)
		Catalog.Kind.SHIELD:
			_visual.add_child(ItemModels.build(StringName(item)))
		Catalog.Kind.SUPPLY:
			var pile := ItemModels.build(StringName(item))
			pile.scale = Vector3.ONE * (1.0 if lying else 2.5)
			_visual.add_child(pile)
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
			# Caja verde y, encima, lo que trae.
			_box(Vector3(0.34, 0.16, 0.22), Color("3f4a33"), Vector3.ZERO)
			_box(Vector3(0.35, 0.04, 0.23), color, Vector3(0, 0.03, 0))
			if item != "ammo":
				var sample := ItemModels.build(StringName(item))
				var span := ItemModels.bounds(sample)
				# A lo largo de la caja, todas del mismo tamaño.
				sample.scale = Vector3.ONE * (0.42 / maxf(span.size.x, span.size.z))
				if span.size.z > span.size.x:
					sample.rotation.y = PI / 2.0
				sample.position.y = 0.08 - span.position.y * sample.scale.y
				_visual.add_child(sample)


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
