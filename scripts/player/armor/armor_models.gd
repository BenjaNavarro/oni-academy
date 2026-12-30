extends RefCounted
## Piezas de armadura hechas con primitivas. Cada una son trozos sueltos que siguen a su
## hueso (armor_gear.gd); juntos forman el objeto que se ve en el suelo.

const Items = preload("res://scripts/inventory/item_models.gd")
const Armor = preload("res://scripts/player/armor/armor_catalog.gd")

const CLOTH := Color("4d5a3c")
const CLOTH_DARK := Color("343d29")
const PAD := Color("6d7d54")
const STRAP := Color("3a2c22")
const STEEL := Color("a9b2bd")
const STEEL_DARK := Color("5d6773")
const GOLD := Color("d8a84a")
const ENERGY := Color("7a8cff")

static var _metals := {}
static var _glow: StandardMaterial3D


## Trozos de la pieza: [hueso, hueso hacia el que apunta o "", modelo]. Los que apuntan a
## otro hueso están en los ejes del miembro: -Y baja hacia él y -Z es el frente. Los demás,
## en los del pecho o la cabeza.
static func parts(id: StringName) -> Array:
	match id:
		&"cap":
			return [["Head", "", _cap()]]
		&"helm":
			return [["Head", "", _helm()]]
		&"vest":
			return [["Spine2", "", _vest()], ["Spine", "", _belly(false)]]
		&"plate":
			return [["Spine2", "", _plate()], ["Spine", "", _belly(true)]]
		&"barrier":
			return [["Spine2", "", _barrier()]]
		&"bracers":
			return _both([["Arm", "ForeArm", _upper_pad], ["ForeArm", "Hand", _bracer.bind(false)]])
		&"pauldrons":
			return _both([["Arm", "ForeArm", _pauldron], ["ForeArm", "Hand", _bracer.bind(true)]])
		&"kneepads":
			return _both([["Leg", "Foot", _kneepad]])
		&"greaves":
			return _both([["UpLeg", "Leg", _thigh], ["Leg", "Foot", _greave]])
	return []


## Todo junto, para verlo suelto. El origen queda en el centro.
static func build(id: StringName) -> Node3D:
	var model := Node3D.new()
	if id == &"barrier":
		# Apagada es solo el generador; la esfera sale al ponérsela.
		_emitter(model, 0.0)
		return model
	var limbs := {}
	for part in parts(id):
		var piece: Node3D = part[2]
		model.add_child(piece)
		var side := -1.0 if String(part[0]).begins_with("Left") else 1.0
		if part[1] != "":
			# Cada lado aparte, y el segundo trozo debajo del primero.
			var row: int = limbs.get(side, 0)
			limbs[side] = row + 1
			piece.position = Vector3(side * 0.11, -0.26 * row, 0.0)
		elif part[0] == "Spine":
			piece.position.y = -0.2
	var center := Items.bounds(model).get_center()
	for piece: Node3D in model.get_children():
		piece.position -= center
	return model


static func _both(rows: Array) -> Array:
	var result := []
	for side in [-1.0, 1.0]:
		var prefix := "Left" if side < 0.0 else "Right"
		for row in rows:
			result.append([prefix + row[0], prefix + row[1], (row[2] as Callable).call(side)])
	return result


# =============================================================================
# CABEZA Y TORSO
# =============================================================================

static func _cap() -> Node3D:
	var model := Node3D.new()
	_dome(model, Vector3(0.118, 0.125, 0.138), CLOTH, Vector3(0, 0.112, -0.035))
	_ring(model, Vector3(0.123, 0.03, 0.143), CLOTH_DARK, Vector3(0, 0.108, -0.035))
	Items.box(model, Vector3(0.14, 0.018, 0.05), CLOTH_DARK, Vector3(0, 0.112, -0.185)).rotation.x = 0.25
	for x in [-0.112, 0.112]:
		Items.box(model, Vector3(0.022, 0.09, 0.06), PAD, Vector3(x, 0.066, -0.03))
		Items.box(model, Vector3(0.008, 0.09, 0.014), STRAP, Vector3(x * 0.86, 0.0, -0.055)).rotation.z = -signf(x) * 0.35
	return model


static func _helm() -> Node3D:
	var model := Node3D.new()
	_metal(_dome(model, Vector3(0.126, 0.145, 0.150), STEEL, Vector3(0, 0.105, -0.035)), STEEL)
	_metal(_ring(model, Vector3(0.131, 0.034, 0.155), STEEL_DARK, Vector3(0, 0.102, -0.035)), STEEL_DARK)
	# Cubrenuca y carrilleras.
	_metal(Items.box(model, Vector3(0.16, 0.15, 0.02), STEEL, Vector3(0, 0.04, 0.102)), STEEL).rotation.x = -0.25
	for x in [-1.0, 1.0]:
		_metal(Items.box(model, Vector3(0.02, 0.15, 0.15), STEEL, Vector3(x * 0.122, 0.03, -0.055)), STEEL)
		_metal(Items.box(model, Vector3(0.02, 0.14, 0.10), STEEL, Vector3(x * 0.102, 0.03, 0.055)), STEEL).rotation.y = x * -0.62
	# Visera con su rendija.
	_metal(Items.box(model, Vector3(0.20, 0.03, 0.02), STEEL, Vector3(0, 0.085, -0.182)), STEEL)
	_metal(Items.box(model, Vector3(0.20, 0.10, 0.02), STEEL, Vector3(0, -0.002, -0.172)), STEEL).rotation.x = 0.16
	Items.box(model, Vector3(0.21, 0.032, 0.012), Color("14181f"), Vector3(0, 0.055, -0.172))
	for x in [-0.045, 0.0, 0.045]:
		Items.box(model, Vector3(0.008, 0.045, 0.006), Color("14181f"), Vector3(x, 0.0, -0.186)).rotation.x = 0.16
	# Cresta.
	_metal(Items.box(model, Vector3(0.016, 0.034, 0.23), GOLD, Vector3(0, 0.252, -0.035)), GOLD)
	return model


static func _vest() -> Node3D:
	var model := Node3D.new()
	_shell(model, Vector3(0.168, 0.25, 0.158), 0.90, CLOTH, Vector3(0, 0.01, 0.002))
	for face in [[-0.150, -1.0], [0.154, 1.0]]:
		Items.box(model, Vector3(0.20, 0.16, 0.024), PAD, Vector3(0, 0.045, face[0]))
	for x in [-1.0, 1.0]:
		# Tirantes por encima del hombro.
		Items.box(model, Vector3(0.050, 0.020, 0.25), CLOTH_DARK, Vector3(x * 0.090, 0.150, 0.003))
		for z in [-0.128, 0.134]:
			Items.box(model, Vector3(0.050, 0.05, 0.022), CLOTH_DARK, Vector3(x * 0.090, 0.128, z)).rotation.x = signf(z) * -0.35
	for x in [-0.075, 0.0, 0.075]:
		Items.box(model, Vector3(0.060, 0.072, 0.034), CLOTH_DARK, Vector3(x, -0.070, -0.158 + absf(x) * 0.16)).rotation.y = -x * 4.0
	return model


static func _plate() -> Node3D:
	var model := Node3D.new()
	_metal(_shell(model, Vector3(0.178, 0.25, 0.184), 0.88, STEEL, Vector3(0, 0.005, -0.016)), STEEL)
	# Cierra por arriba, hacia el gorjal.
	_metal(_shell(model, Vector3(0.112, 0.045, 0.116), 1.58, STEEL, Vector3(0, 0.150, -0.016)), STEEL)
	_metal(_ring(model, Vector3(0.088, 0.050, 0.094), STEEL_DARK, Vector3(0, 0.185, 0.006)), STEEL_DARK)
	# Arista del pecho y espina de la espalda.
	_metal(Items.box(model, Vector3(0.030, 0.235, 0.030), STEEL, Vector3(0, 0.005, -0.186)), STEEL).rotation = Vector3(0.09, PI / 4.0, 0)
	Items.box(model, Vector3(0.022, 0.235, 0.014), STEEL_DARK, Vector3(0, 0.005, 0.156)).rotation.x = -0.09
	_metal(_ring(model, Vector3(0.160, 0.018, 0.166), GOLD, Vector3(0, -0.113, -0.016)), GOLD)
	for x in [-0.085, 0.085]:
		Items.tube(model, 0.012, 0.014, GOLD, Vector3(x, 0.10, -0.176), Vector3.BACK)
	return model


## La parte de la cintura, que se dobla aparte del pecho.
static func _belly(steel: bool) -> Node3D:
	var model := Node3D.new()
	if not steel:
		_ring(model, Vector3(0.150, 0.06, 0.128), CLOTH_DARK, Vector3(0, -0.01, 0.0))
		Items.box(model, Vector3(0.05, 0.05, 0.014), Items.LEATHER, Vector3(0, -0.01, -0.131))
		return model
	for row in 3:
		var girth := 0.150 + 0.010 * row
		_metal(_ring(model, Vector3(girth, 0.052, girth * 0.86), STEEL if row % 2 == 0 else STEEL_DARK, Vector3(0, 0.055 - 0.046 * row, 0.0)), STEEL if row % 2 == 0 else STEEL_DARK)
	return model


static func _barrier() -> Node3D:
	var model := Node3D.new()
	if _glow == null:
		_glow = StandardMaterial3D.new()
		_glow.albedo_color = Color(ENERGY, 0.28)
		_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glow.emission_enabled = true
		_glow.emission = ENERGY
		_glow.emission_energy_multiplier = 0.9
	var shell := _dome(model, Vector3(0.23, 0.30, 0.22), ENERGY, Vector3(0, -0.02, 0.0), false)
	(shell.mesh as SphereMesh).material = _glow
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_emitter(model, -0.15)
	_emitter(model, 0.155)
	return model


static func _emitter(model: Node3D, z: float) -> void:
	Items.box(model, Vector3(0.12, 0.12, 0.035), Items.STEEL_DARK, Vector3(0, 0.03, z)).rotation.z = PI / 4.0
	_ring(model, Vector3(0.045, 0.012, 0.045), GOLD, Vector3(0, 0.03, z)).rotation.x = PI / 2.0
	var core := Items.tube(model, 0.032, 0.046, ENERGY, Vector3(0, 0.03, z), Vector3.BACK)
	(core.mesh as CylinderMesh).material = _shine(ENERGY)


# =============================================================================
# BRAZOS Y PIERNAS
# =============================================================================

static func _upper_pad(side: float) -> Node3D:
	var model := Node3D.new()
	Items.box(model, Vector3(0.026, 0.12, 0.10), PAD, Vector3(side * 0.058, -0.09, 0.0))
	_ring(model, Vector3(0.056, 0.022, 0.056), STRAP, Vector3(0, -0.09, 0))
	return model


static func _bracer(side: float, steel: bool) -> Node3D:
	var model := Node3D.new()
	var tube := _cone(model, 0.050, 0.040, 0.175, STEEL if steel else CLOTH, Vector3(0, -0.145, 0))
	if steel:
		_metal(tube, STEEL)
		for y in [-0.06, -0.232]:
			_metal(_ring(model, Vector3(0.050 if y > -0.1 else 0.044, 0.014, 0.050 if y > -0.1 else 0.044), GOLD, Vector3(0, y, 0)), GOLD)
		# Codal.
		_metal(_dome(model, Vector3(0.052, 0.045, 0.052), STEEL_DARK, Vector3(side * 0.012, 0.002, 0.018)), STEEL_DARK).rotation.x = 1.2
	else:
		Items.box(model, Vector3(0.022, 0.15, 0.062), PAD, Vector3(side * 0.046, -0.145, 0.0))
		for y in [-0.09, -0.20]:
			_ring(model, Vector3(0.050, 0.016, 0.050), STRAP, Vector3(0, y, 0))
	return model


static func _pauldron(side: float) -> Node3D:
	var model := Node3D.new()
	# Un casquete sobre el hombro y dos láminas que bajan por el brazo.
	_metal(_dome(model, Vector3(0.092, 0.075, 0.098), STEEL, Vector3(side * 0.014, 0.012, 0)), STEEL).rotation.z = -side * 0.35
	for row in 2:
		_metal(_cone(model, 0.076 - 0.008 * row, 0.082 - 0.008 * row, 0.05, STEEL_DARK if row == 0 else STEEL, Vector3(side * 0.012, -0.012 - 0.042 * row, 0)), STEEL_DARK if row == 0 else STEEL)
	_metal(_ring(model, Vector3(0.078, 0.012, 0.078), GOLD, Vector3(side * 0.012, -0.082, 0)), GOLD)
	return model


static func _kneepad(_side: float) -> Node3D:
	var model := Node3D.new()
	Items.box(model, Vector3(0.095, 0.13, 0.035), PAD, Vector3(0, -0.01, -0.068))
	_dome(model, Vector3(0.042, 0.03, 0.05), CLOTH_DARK, Vector3(0, -0.008, -0.082)).rotation.x = -PI / 2.0
	Items.box(model, Vector3(0.075, 0.19, 0.025), CLOTH, Vector3(0, -0.18, -0.060))
	for y in [-0.05, -0.15, -0.25]:
		_ring(model, Vector3(0.064, 0.018, 0.066), STRAP, Vector3(0, y, 0.004))
	return model


static func _thigh(side: float) -> Node3D:
	var model := Node3D.new()
	_metal(Items.box(model, Vector3(0.125, 0.23, 0.026), STEEL, Vector3(side * 0.008, -0.21, -0.088)), STEEL)
	_metal(Items.box(model, Vector3(0.026, 0.23, 0.12), STEEL_DARK, Vector3(side * 0.082, -0.21, -0.022)), STEEL_DARK)
	for y in [-0.14, -0.28]:
		_ring(model, Vector3(0.084, 0.02, 0.086), STRAP, Vector3(0, y, 0))
	return model


static func _greave(_side: float) -> Node3D:
	var model := Node3D.new()
	_metal(_cone(model, 0.070, 0.052, 0.30, STEEL, Vector3(0, -0.225, 0.0)), STEEL)
	_metal(Items.box(model, Vector3(0.018, 0.27, 0.016), STEEL_DARK, Vector3(0, -0.225, -0.066)), STEEL_DARK).rotation.x = -0.06
	# Rodillera.
	_metal(_dome(model, Vector3(0.068, 0.045, 0.072), STEEL, Vector3(0, -0.012, -0.045)), STEEL).rotation.x = -PI / 2.0 + 0.2
	for y in [-0.075, -0.365]:
		_metal(_ring(model, Vector3(0.072 if y > -0.1 else 0.055, 0.014, 0.072 if y > -0.1 else 0.055), GOLD, Vector3(0, y, 0)), GOLD)
	return model


# =============================================================================
# FORMAS
# =============================================================================

## Media esfera (o entera) de esos radios.
static func _dome(parent: Node3D, radii: Vector3, color: Color, at: Vector3, half := true) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 1.0 if half else 2.0
	mesh.is_hemisphere = half
	mesh.radial_segments = 20
	mesh.rings = 8
	mesh.material = Items.material(color)
	return _place(parent, mesh, at, radii)


## Banda elíptica: `size` son los dos radios y, en Y, el alto.
static func _ring(parent: Node3D, size: Vector3, color: Color, at: Vector3) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = 1.0
	mesh.radial_segments = 20
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	mesh.material = Items.material(color)
	return _place(parent, mesh, at, size)


## Coraza: banda elíptica que se estrecha por abajo hasta `waist` veces su ancho.
static func _shell(parent: Node3D, size: Vector3, waist: float, color: Color, at: Vector3) -> MeshInstance3D:
	var part := _ring(parent, size, color, at)
	(part.mesh as CylinderMesh).bottom_radius = waist
	return part


static func _cone(parent: Node3D, top: float, bottom: float, length: float, color: Color, at: Vector3) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = length
	mesh.radial_segments = 16
	mesh.rings = 1
	mesh.material = Items.material(color)
	return _place(parent, mesh, at, Vector3.ONE)


static func _place(parent: Node3D, mesh: PrimitiveMesh, at: Vector3, size: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.scale = size
	parent.add_child(part)
	return part


static func _metal(part: MeshInstance3D, color: Color) -> MeshInstance3D:
	if not _metals.has(color):
		var steel := StandardMaterial3D.new()
		steel.albedo_color = color
		steel.metallic = 0.55
		steel.roughness = 0.38
		_metals[color] = steel
	(part.mesh as PrimitiveMesh).material = _metals[color]
	return part


static func _shine(color: Color) -> StandardMaterial3D:
	var light := StandardMaterial3D.new()
	light.albedo_color = color
	light.emission_enabled = true
	light.emission = color
	return light
