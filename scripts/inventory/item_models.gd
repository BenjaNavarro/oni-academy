extends RefCounted
## Modelos de los objetos del inventario, construidos con primitivas. Las armas
## usan weapon_model.gd; el resto se arma aquí. Sirven para los objetos sueltos,
## el equipo sobre el cuerpo y la mochila abierta en el suelo.

const WeaponModel = preload("res://scripts/player/weapons/weapon_model.gd")
const AmmoModels = preload("res://scripts/inventory/ammo_models.gd")
const Shields = preload("res://scripts/player/shield_catalog.gd")

const CANVAS := Color("4d5a3c")
const CANVAS_DARK := Color("38432b")
const LEATHER := Color("5a3524")
const GAUZE := Color("eeeae0")
const MED_RED := Color("c23b3b")
const AMMO_GREEN := Color("3f4a33")
const AMMO_DARK := Color("2b2f36")
const HEMP := Color("e8dcc0")
const HEMP_DARK := Color("8a6a44")
const STEEL_CLAW := Color("9fb0bd")
const STEEL_BLUE := Color("4a5a70")
const STEEL_DARK := Color("2a3442")
## Ángulo de la tapa de la mochila abierta.
const FLAP_OPEN := deg_to_rad(105.0)

static var _materials := {}


static func build(id: StringName) -> Node3D:
	match id:
		&"pistol", &"rifle", &"baton", &"staff", &"knife", &"katana", &"hammer", &"shotgun", &"smg", &"launcher", &"rail", &"redeemer", &"minigun", \
		&"carbine", &"lever", &"crossbow", &"longbow", &"quarterstaff", &"longsword", &"luma", &"cleaver", &"vibro":
			var model := WeaponModel.new()
			model.build(id)
			return model
		&"cap", &"vest", &"bracers", &"kneepads", &"helm", &"plate", &"pauldrons", &"greaves", &"barrier":
			# load: los modelos de armadura usan estas mismas primitivas.
			return load("res://scripts/player/armor/armor_models.gd").build(id)
		&"backpack":
			return backpack()
		&"shield":
			return shield()
		&"riot_shield":
			return riot_shield()
		&"rope":
			return rope()
		&"bandage":
			var roll := Node3D.new()
			tube(roll, 0.035, 0.075, GAUZE, Vector3.ZERO, Vector3.RIGHT)
			tube(roll, 0.0355, 0.012, Color("c9b48a"), Vector3(0.02, 0, 0), Vector3.RIGHT)
			return roll
		&"medkit":
			var kit := Node3D.new()
			box(kit, Vector3(0.24, 0.1, 0.17), MED_RED, Vector3.ZERO)
			box(kit, Vector3(0.12, 0.012, 0.035), GAUZE, Vector3(0, 0.051, 0))
			box(kit, Vector3(0.035, 0.012, 0.12), GAUZE, Vector3(0, 0.051, 0))
			box(kit, Vector3(0.08, 0.02, 0.02), AMMO_DARK, Vector3(0, 0.06, -0.07))
			return kit
		&"grenade":
			var bomb := Node3D.new()
			tube(bomb, 0.055, 0.1, Color("3f5a34"), Vector3.ZERO, Vector3.UP)
			tube(bomb, 0.03, 0.04, WeaponModel.BRASS, Vector3(0, 0.068, 0), Vector3.UP)
			box(bomb, Vector3(0.016, 0.09, 0.02), STEEL_DARK, Vector3(0.05, 0.04, 0))
			return bomb
		&"sandbag":
			var sack := Node3D.new()
			box(sack, Vector3(0.42, 0.16, 0.28), Color("b79c6a"), Vector3.ZERO)
			box(sack, Vector3(0.36, 0.06, 0.22), Color("a68b5b"), Vector3(0, 0.1, 0))
			box(sack, Vector3(0.05, 0.05, 0.12), Color("6e5a3a"), Vector3(0.235, 0.04, 0))
			return sack
		&"pistol_ammo", &"rifle_ammo", &"shells", &"bolts", &"arrows", &"cells", &"bombs", &"belt", &"missiles":
			return AmmoModels.build(id)
	var unknown := Node3D.new()
	box(unknown, Vector3.ONE * 0.12, Color.MAGENTA, Vector3.ZERO)
	return unknown


## Plano de la plancha, en el eje Z del modelo.
const SHIELD_PLATE := -0.07


## Punto donde el tramo `from`-`to` atraviesa la plancha del escudo `id` colocado en
## `placed`, o null si pasa por fuera de su silueta.
static func shield_crossing(placed: Transform3D, from: Vector3, to: Vector3, id: StringName = &"shield") -> Variant:
	var to_model := placed.affine_inverse()
	var a: Vector3 = to_model * from
	var b: Vector3 = to_model * to
	if is_equal_approx(a.z, b.z):
		return null
	var t := (SHIELD_PLATE - a.z) / (b.z - a.z)
	if t < 0.0 or t > 1.0:
		return null
	var at := a.lerp(b, t)
	for row in Shields.SHIELDS[id].rows:
		if absf(at.x) <= row[0] * 0.5 and absf(at.y - row[2]) <= row[1] * 0.5:
			return placed * at
	return null


## Escudo antidisturbios: lámina transparente algo curva, con marco negro, franja y mirilla
## despejada. Mismo origen y ejes que el de acero.
static func riot_shield() -> Node3D:
	var model := Node3D.new()
	var glass := Color(0.72, 0.88, 0.96, 0.28)
	var rim := Color("20262e")
	box(model, Vector3(0.36, 1.0, 0.010), glass, Vector3(0, 0.01, SHIELD_PLATE))
	for side in [-1.0, 1.0]:
		var wing := box(model, Vector3(0.115, 1.0, 0.010), glass, Vector3(side * 0.232, 0.01, SHIELD_PLATE + 0.018))
		wing.rotation.y = -side * 0.32
		box(model, Vector3(0.018, 1.02, 0.026), rim, Vector3(side * 0.287, 0.01, SHIELD_PLATE + 0.036))
		for y in [0.52, -0.50]:
			var corner := box(model, Vector3(0.125, 0.024, 0.026), rim, Vector3(side * 0.232, y, SHIELD_PLATE + 0.018))
			corner.rotation.y = -side * 0.32
	for y in [0.52, -0.50]:
		box(model, Vector3(0.36, 0.024, 0.026), rim, Vector3(0, y, SHIELD_PLATE))
	# Franja con el rótulo, y placa donde se atornilla el agarre.
	box(model, Vector3(0.35, 0.11, 0.004), rim, Vector3(0, 0.19, SHIELD_PLATE - 0.008))
	box(model, Vector3(0.27, 0.02, 0.004), WeaponModel.MINT, Vector3(0, 0.19, SHIELD_PLATE - 0.011))
	box(model, Vector3(0.10, 0.30, 0.012), rim, Vector3(0, 0.0, SHIELD_PLATE + 0.012))
	for y in [-0.12, 0.12]:
		for side in [-1.0, 1.0]:
			tube(model, 0.010, 0.012, STEEL_CLAW, Vector3(side * 0.034, y, SHIELD_PLATE - 0.008), Vector3.BACK)
	# Empuñadura vertical y brazal acolchado.
	box(model, Vector3(0.030, 0.15, 0.028), rim, Vector3(0, 0, -0.012))
	for y in [-0.07, 0.07]:
		box(model, Vector3(0.034, 0.022, 0.05), rim, Vector3(0, y, -0.035))
	box(model, Vector3(0.24, 0.05, 0.014), STEEL_DARK, Vector3(0, 0.13, -0.046))
	return model


## Escudo de acero. Origen en la empuñadura, +Y hacia arriba y -Z hacia fuera (el frente).
## Ancho 0,52 m y alto 0,90 m, con la punta abajo.
static func shield() -> Node3D:
	var model := Node3D.new()
	for row in Shields.SHIELDS[&"shield"].rows:
		box(model, Vector3(row[0], row[1], 0.032), STEEL_BLUE, Vector3(0, row[2], -0.07))
		# Cantos de latón a los lados de cada franja.
		for side in [-1.0, 1.0]:
			box(model, Vector3(0.022, row[1], 0.044), WeaponModel.BRASS, Vector3(side * (row[0] * 0.5 - 0.008), row[2], -0.07))
	box(model, Vector3(0.42, 0.022, 0.044), WeaponModel.BRASS, Vector3(0, 0.455, -0.07))
	box(model, Vector3(0.12, 0.022, 0.044), WeaponModel.BRASS, Vector3(0, -0.405, -0.07))
	box(model, Vector3(0.05, 0.62, 0.008), STEEL_DARK, Vector3(0, 0.07, -0.09))
	tube(model, 0.095, 0.03, WeaponModel.BRASS, Vector3(0, 0.08, -0.098), Vector3.BACK)
	tube(model, 0.05, 0.05, STEEL_DARK, Vector3(0, 0.08, -0.108), Vector3.BACK)
	box(model, Vector3(0.3, 0.012, 0.006), WeaponModel.MINT, Vector3(0, 0.3, -0.089))
	# Correas y empuñadura por detrás.
	box(model, Vector3(0.032, 0.16, 0.028), LEATHER, Vector3(0, 0, -0.012))
	for y in [-0.075, 0.075]:
		box(model, Vector3(0.036, 0.024, 0.05), LEATHER, Vector3(0, y, -0.035))
	box(model, Vector3(0.3, 0.045, 0.012), LEATHER, Vector3(0, 0.15, -0.048))
	return model


## Mochila de lona. Origen en el centro, +Z hacia arriba y +Y hacia fuera de la
## espalda. La tapa cuelga de un nodo "Flap" con bisagra en el borde trasero
## superior: rotarlo en X hasta FLAP_OPEN la abre.
static func backpack() -> Node3D:
	var pack := Node3D.new()
	box(pack, Vector3(0.34, 0.15, 0.42), CANVAS, Vector3(0, 0, 0))
	box(pack, Vector3(0.24, 0.05, 0.17), CANVAS_DARK, Vector3(0, 0.095, -0.07))
	for x in [-0.185, 0.185]:
		box(pack, Vector3(0.05, 0.11, 0.2), CANVAS_DARK, Vector3(x, 0.0, -0.06))
	box(pack, Vector3(0.06, 0.008, 0.008), WeaponModel.MINT, Vector3(0, 0.122, -0.07))
	# Interior oscuro, visible con la tapa abierta.
	box(pack, Vector3(0.3, 0.11, 0.004), Color("1f2419"), Vector3(0, 0.0, 0.211))
	var hinge := Vector3(0, -0.0765, 0.232)
	var flap := Node3D.new()
	flap.name = "Flap"
	flap.position = hinge
	pack.add_child(flap)
	box(flap, Vector3(0.355, 0.165, 0.12), CANVAS_DARK, Vector3(0, 0.006, 0.17) - hinge)
	for x in [-0.085, 0.085]:
		box(flap, Vector3(0.035, 0.172, 0.2), LEATHER, Vector3(x, 0.004, 0.1) - hinge)
		box(flap, Vector3(0.045, 0.012, 0.03), WeaponModel.BRASS, Vector3(x, 0.094, 0.02) - hinge)
	box(flap, Vector3(0.12, 0.025, 0.025), LEATHER, Vector3(0, -0.03, 0.235) - hinge)
	return pack


## Caja que envuelve todas las mallas del modelo, en sus coordenadas.
static func bounds(root: Node3D) -> AABB:
	var result := [AABB(), true]
	_merge(root, Transform3D.IDENTITY, result)
	return result[0]


static func _merge(node: Node3D, xform: Transform3D, result: Array) -> void:
	for child in node.get_children():
		if not child is Node3D:
			continue
		var t: Transform3D = xform * child.transform
		if child is MeshInstance3D and child.mesh:
			var box_aabb: AABB = t * child.mesh.get_aabb()
			result[0] = box_aabb if result[1] else result[0].merge(box_aabb)
			result[1] = false
		_merge(child, t, result)


static func material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.4 if color == WeaponModel.BRASS else 0.8
		if color == WeaponModel.BRASS:
			mat.metallic = 0.45
		if color == WeaponModel.MINT:
			mat.emission_enabled = true
			mat.emission = color
		if color.a < 1.0:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.roughness = 0.08
		_materials[color] = mat
	return _materials[color]


static func box(parent: Node3D, size: Vector3, color: Color, at: Vector3) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material(color)
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	parent.add_child(part)
	return part


## Rollo de cuerda tumbado, con el gancho sujeto dentro. Origen en el centro.
static func rope() -> Node3D:
	var coil := Node3D.new()
	# Vueltas algo descentradas, para que se vea enrollada a mano.
	for turn in [[0.105, Vector3(0.0, -0.022, 0.004)], [0.112, Vector3(0.005, 0.0, 0.0)], [0.103, Vector3(-0.004, 0.022, -0.003)]]:
		var loop := TorusMesh.new()
		loop.inner_radius = turn[0] - 0.013
		loop.outer_radius = turn[0] + 0.013
		loop.rings = 24
		loop.ring_segments = 8
		loop.material = material(HEMP)
		var part := MeshInstance3D.new()
		part.mesh = loop
		part.position = turn[1]
		coil.add_child(part)
	# Atadura en dos lados del rollo.
	for side in [-1.0, 1.0]:
		box(coil, Vector3(0.05, 0.085, 0.022), HEMP_DARK, Vector3(side * 0.108, 0, 0))
	# El gancho cruza el rollo de lado a lado, con las uñas hacia +Z.
	tube(coil, 0.012, 0.17, STEEL_CLAW, Vector3(0, 0.02, 0.0), Vector3.BACK)
	for i in 3:
		var prong := box(coil, Vector3(0.016, 0.016, 0.085), STEEL_CLAW, Vector3.ZERO)
		var turn := Basis(Vector3.BACK, TAU * i / 3.0)
		prong.transform = Transform3D(turn * Basis(Vector3.RIGHT, 0.75), Vector3(0, 0.02, 0.058) + turn * Vector3(0, 0.03, 0))
	return coil


## Cilindro con el eje a lo largo de `axis`.
static func tube(parent: Node3D, radius: float, length: float, color: Color, at: Vector3, axis := Vector3.UP) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 14
	mesh.rings = 1
	mesh.height = length
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.material = material(color)
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	if axis != Vector3.UP:
		part.basis = Basis(Quaternion(Vector3.UP, axis.normalized()))
	parent.add_child(part)
	return part
