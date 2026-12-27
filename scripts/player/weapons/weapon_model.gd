extends Node3D
## Modelos de prueba. El origen es la empuñadura principal y -Z apunta al blanco.

const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")
const STEEL := Color("39495c")
const BLADE := Color("c9d4de")
const DARK := Color("182332")
const BRASS := Color("e4a34c")
const WOOD := Color("955032")
const WRAP := Color("23545c")
const MINT := Color("69f4d9")
const BORE := 0.071
const SUPPORT := 0.285

var muzzle := Vector3.ZERO
var rod_length := 0.0
## Haz de cañones que gira (solo la minigun).
var _barrels: Node3D
var _materials := {}


func build(weapon: StringName) -> void:
	for part in get_children():
		part.queue_free()
	_barrels = null
	match weapon:
		&"pistol", &"rifle":
			_firearm(weapon == &"rifle")
		&"shotgun":
			_shotgun()
		&"smg":
			_smg()
		&"launcher":
			_grenade_launcher()
		&"redeemer":
			_launcher()
		&"minigun":
			_minigun()
		&"rail":
			_rail()
		&"baton":
			_mace()
		&"staff":
			_greatsword()
		&"knife":
			_blade(weapon, 0.075, 0.034, 0.0)
		&"katana":
			_blade(weapon, 0.17, 0.032, 0.05)
		&"hammer":
			_halberd()


func _part(mesh: PrimitiveMesh, color: Color, at: Vector3, angle := 0.0) -> void:
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.48
		if color in [BRASS, STEEL, DARK, BLADE]:
			mat.metallic = 0.45
		if color == MINT:
			mat.emission_enabled = true
			mat.emission = color
		_materials[color] = mat
	mesh.material = _materials[color]
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.rotation.x = angle
	add_child(part)


func _box(size: Vector3, color: Color, y: float, z: float, angle := 0.0) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_part(mesh, color, Vector3(0, y, z), angle)


func _tube(radius: float, length: float, color: Color, y: float, z: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 12
	mesh.rings = 1
	mesh.height = length
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	_part(mesh, color, Vector3(0, y, z), PI / 2.0)


func _firearm(rifle: bool) -> void:
	_box(Vector3(0.043, 0.147, 0.058), WOOD, -0.012, 0, -0.23)
	_box(Vector3(0.048, 0.016, 0.067), BRASS, -0.084, 0.018, -0.23)
	_box(Vector3(0.052, 0.04, 0.17), DARK, 0.038, -0.043)
	_box(Vector3(0.015, 0.044, 0.012), BRASS, 0.013, -0.056, 0.32)
	_box(Vector3(0.02, 0.012, 0.08), STEEL, -0.009, -0.06)
	_box(Vector3(0.02, 0.04, 0.012), STEEL, 0.01, -0.097)
	if not rifle:
		_box(Vector3(0.054, 0.054, 0.228), STEEL, BORE, -0.066)
		for i in 3:
			_box(Vector3(0.057, 0.048, 0.006), DARK, BORE, 0.017 - i * 0.014, 0.2)
		_box(Vector3(0.056, 0.056, 0.026), BRASS, BORE, -0.16)
		_box(Vector3(0.012, 0.012, 0.02), MINT, 0.105, -0.165)
		_tube(0.018, 0.025, DARK, BORE, -0.19)
		muzzle = Vector3(0, BORE, -0.203)
		return
	# Culata, cajón, cargador y guardamanos de madera.
	_box(Vector3(0.056, 0.083, 0.196), WOOD, 0.015, 0.118, 0.19)
	_box(Vector3(0.063, 0.141, 0.031), DARK, -0.02, 0.215, 0.08)
	_box(Vector3(0.065, 0.086, 0.278), STEEL, 0.058, -0.085)
	_box(Vector3(0.054, 0.115, 0.082), DARK, -0.032, -0.161, 0.12)
	_box(Vector3(0.057, 0.018, 0.085), BRASS, -0.087, -0.168, 0.12)
	_box(Vector3(0.067, 0.072, 0.26), WOOD, 0.046, -0.344)
	_tube(0.022, 0.52, DARK, BORE, -0.473)
	for z in [-0.232, -0.423]:
		_box(Vector3(0.071, 0.08, 0.022), BRASS, 0.049, z)
	_box(Vector3(0.026, 0.05, 0.115), DARK, 0.119, -0.07)
	_tube(0.028, 0.209, DARK, 0.149, -0.07)
	_tube(0.035, 0.055, BRASS, 0.149, -0.166)
	_tube(0.022, 0.012, MINT, 0.149, 0.036)
	_tube(0.032, 0.091, STEEL, BORE, -0.72)
	_tube(0.033, 0.012, BRASS, BORE, -0.734)
	muzzle = Vector3(0, BORE, -0.766)


## Las largas comparten empuñadura y el apoyo de la segunda mano (SUPPORT).
func _grip() -> void:
	_box(Vector3(0.043, 0.147, 0.058), DARK, -0.012, 0, -0.23)
	_box(Vector3(0.015, 0.044, 0.012), BRASS, 0.013, -0.056, 0.32)


func _shotgun() -> void:
	_grip()
	_box(Vector3(0.058, 0.09, 0.2), WOOD, 0.015, 0.12, 0.19)
	_box(Vector3(0.078, 0.09, 0.22), STEEL, 0.055, -0.07)
	for x in [-0.024, 0.024]:
		var mesh := CylinderMesh.new()
		mesh.height = 0.5
		mesh.top_radius = 0.025
		mesh.bottom_radius = 0.025
		_part(mesh, DARK, Vector3(x, BORE, -0.43), PI / 2.0)
	_box(Vector3(0.09, 0.062, 0.18), WOOD, 0.025, -SUPPORT)
	_box(Vector3(0.108, 0.064, 0.03), BRASS, BORE, -0.66)
	muzzle = Vector3(0, BORE, -0.69)


func _smg() -> void:
	_grip()
	_box(Vector3(0.062, 0.092, 0.3), STEEL, 0.055, -0.1)
	_box(Vector3(0.038, 0.2, 0.06), DARK, -0.09, -0.13, 0.1)
	_box(Vector3(0.02, 0.03, 0.18), DARK, 0.07, 0.13)
	_box(Vector3(0.05, 0.1, 0.025), DARK, 0.03, 0.22)
	_box(Vector3(0.064, 0.026, 0.2), MINT, 0.075, -0.12)
	_box(Vector3(0.048, 0.06, 0.08), DARK, 0.01, -SUPPORT)
	_tube(0.032, 0.2, DARK, BORE, -0.35)
	muzzle = Vector3(0, BORE, -0.46)


func _launcher() -> void:
	_grip()
	_box(Vector3(0.05, 0.07, 0.07), DARK, 0.02, -SUPPORT)
	_tube(0.082, 0.82, Color("5c6b3f"), 0.13, -0.16)
	for z in [-0.55, -0.34, 0.06, 0.23]:
		_tube(0.092, 0.035, BRASS, 0.13, z)
	_tube(0.06, 0.02, DARK, 0.13, -0.575)
	_box(Vector3(0.03, 0.06, 0.09), MINT, 0.235, -0.08)
	muzzle = Vector3(0, 0.13, -0.62)


## Tambor giratorio y caño corto y grueso.
func _grenade_launcher() -> void:
	_grip()
	_box(Vector3(0.056, 0.08, 0.2), DARK, 0.02, 0.12, 0.19)
	_box(Vector3(0.062, 0.14, 0.03), DARK, -0.01, 0.22, 0.08)
	_box(Vector3(0.07, 0.07, 0.3), STEEL, 0.085, -0.08)
	_tube(0.098, 0.15, Color("3f5a34"), 0.055, -0.12)
	for z in [-0.05, -0.19]:
		_tube(0.104, 0.014, BRASS, 0.055, z)
	_tube(0.05, 0.24, DARK, BORE + 0.03, -0.34)
	_tube(0.062, 0.035, BRASS, BORE + 0.03, -0.45)
	# Boca abierta.
	_tube(0.044, 0.006, DARK, BORE + 0.03, -0.468)
	_box(Vector3(0.048, 0.07, 0.08), DARK, 0.01, -SUPPORT)
	_box(Vector3(0.02, 0.045, 0.02), MINT, 0.15, -0.2)
	muzzle = Vector3(0, BORE + 0.03, -0.48)


## Seis cañones que giran, motor, asa superior y caja de munición debajo.
func _minigun() -> void:
	_grip()
	_box(Vector3(0.13, 0.13, 0.22), STEEL, 0.07, -0.02)
	_box(Vector3(0.09, 0.09, 0.09), DARK, 0.07, 0.13)
	_box(Vector3(0.02, 0.05, 0.02), DARK, 0.155, 0.04)
	_box(Vector3(0.02, 0.05, 0.02), DARK, 0.155, -0.11)
	_box(Vector3(0.026, 0.022, 0.19), DARK, 0.19, -0.035)
	_box(Vector3(0.12, 0.1, 0.14), Color("3f4a33"), -0.055, -0.1)
	_box(Vector3(0.122, 0.02, 0.05), BRASS, -0.04, -0.1)
	_box(Vector3(0.048, 0.07, 0.08), DARK, 0.01, -SUPPORT)
	_barrels = Node3D.new()
	_barrels.position = Vector3(0, BORE, -0.42)
	add_child(_barrels)
	var first := get_child_count()
	_tube(0.026, 0.62, DARK, 0, 0)
	for i in 6:
		var angle := i * TAU / 6.0
		_tube(0.017, 0.6, STEEL, 0, 0)
		(get_child(-1) as Node3D).position = Vector3(cos(angle) * 0.047, sin(angle) * 0.047, -0.01)
	for z in [-0.28, -0.04, 0.22]:
		_tube(0.07, 0.022, BRASS if z < -0.2 else DARK, 0, z)
	_tube(0.02, 0.008, MINT, 0, -0.315)
	for part in get_children().slice(first):
		if not part.is_queued_for_deletion():
			part.reparent(_barrels, false)
	muzzle = Vector3(0, BORE, -0.74)


func turn_barrels(amount: float) -> void:
	if is_instance_valid(_barrels):
		_barrels.rotate_z(amount * 34.0)


func _rail() -> void:
	_grip()
	_box(Vector3(0.056, 0.083, 0.2), DARK, 0.015, 0.118, 0.19)
	_box(Vector3(0.07, 0.11, 0.34), STEEL, 0.055, -0.11)
	for y in [0.04, 0.102]:
		_box(Vector3(0.026, 0.02, 0.6), DARK, y, -0.57)
	for z in [-0.34, -0.47, -0.6, -0.73]:
		_box(Vector3(0.05, 0.082, 0.028), MINT, BORE, z)
	_tube(0.03, 0.24, DARK, 0.165, -0.08)
	_tube(0.036, 0.04, BRASS, 0.165, -0.21)
	_box(Vector3(0.048, 0.06, 0.08), DARK, 0.01, -SUPPORT)
	muzzle = Vector3(0, BORE, -0.89)


## Distancia de la empuñadura a la punta: la misma que usa la zona de daño.
func _reach(weapon: StringName) -> float:
	var kind: int = Catalog.WEAPONS[weapon].kind
	return float(Catalog.technique(kind, Catalog.Cut.LEFT, false, false, null, weapon).reach)


## Hoja con el filo hacia abajo. `pommel`: largo del mango por detrás de la mano.
## `curve`: cuánto sube la punta, repartido en tramos.
func _blade(weapon: StringName, pommel: float, width: float, curve: float) -> void:
	var tip := _reach(weapon)
	rod_length = tip
	var guard := 0.075
	_tube(0.018, pommel + guard, WRAP, 0, (pommel - guard) * 0.5)
	_tube(0.022, 0.02, BRASS, 0, pommel)
	_tube(0.045 if curve > 0.0 else 0.032, 0.014, BRASS, 0, -guard)
	var pieces := 5
	var length := (tip - guard) / pieces
	var before := 0.0
	for i in pieces:
		var after := curve * pow(float(i + 1) / pieces, 2.0)
		var tall := width * (0.55 if i == pieces - 1 else 1.0)
		var at := -guard - length * (i + 0.5)
		var angle := atan2(after - before, length)
		_box(Vector3(0.011, tall, length + 0.006), BLADE, (before + after) * 0.5, at, angle)
		_box(Vector3(0.013, 0.005, length + 0.004), MINT, (before + after) * 0.5 + tall * 0.5, at, angle)
		before = after


## Montante: empuñadura para las dos manos, guarda ancha, recazo con dos garfios y hoja
## recta de dos filos.
func _greatsword() -> void:
	var tip := _reach(&"staff")
	rod_length = tip
	var heel := 0.17
	var guard := SUPPORT + 0.115
	_tube(0.018, heel + guard, WRAP, 0, (heel - guard) * 0.5)
	for ring in [0.1, -SUPPORT * 0.5]:
		_tube(0.021, 0.014, BRASS, 0, ring)
	_tube(0.032, 0.05, STEEL, 0, heel + 0.015)
	_tube(0.02, 0.014, BRASS, 0, heel + 0.045)
	_box(Vector3(0.026, 0.42, 0.026), STEEL, 0, -guard)
	for y in [-0.21, 0.21]:
		_box(Vector3(0.032, 0.026, 0.036), BRASS, y, -guard)
	var hooks := guard + 0.14
	_box(Vector3(0.018, 0.034, 0.14), DARK, 0, -(guard + hooks) * 0.5)
	for side in [-1.0, 1.0]:
		_box(Vector3(0.012, 0.045, 0.018), STEEL, side * 0.036, -hooks - 0.008, side * 0.5)
	# La hoja se estrecha un poco hacia la punta y termina en pico.
	var point := 0.13
	var pieces := 4
	var length := (tip - point - hooks) / pieces
	for i in pieces:
		_box(Vector3(0.011, lerpf(0.054, 0.042, float(i) / (pieces - 1)), length + 0.002), BLADE, 0, -hooks - length * (i + 0.5))
	_box(Vector3(0.0125, 0.007, (tip - hooks) * 0.6), MINT, 0, -hooks - (tip - hooks) * 0.3)
	for i in 3:
		_box(Vector3(0.0105 - i * 0.002, 0.034 - i * 0.012, point / 3.0 + 0.001), BLADE, 0, -tip + point * (2.5 - i) / 3.0)


## Alabarda: asta larga con pica, hoja de hacha y pico trasero en el extremo.
func _halberd() -> void:
	var tip := _reach(&"hammer")
	rod_length = tip
	var heel := 0.35
	var neck := tip - 0.34
	_tube(0.018, heel + neck, WOOD, 0, (heel - neck) * 0.5)
	for grip in [0.0, -SUPPORT]:
		_tube(0.022, 0.17, WRAP, 0, grip)
		for end in [-0.087, 0.087]:
			_tube(0.024, 0.012, BRASS, 0, grip + end)
	_tube(0.022, 0.06, STEEL, 0, heel - 0.02)
	# Barretas que sujetan el hierro al asta, y el cubo.
	_box(Vector3(0.04, 0.014, 0.34), STEEL, 0, -neck + 0.27)
	_tube(0.027, 0.24, STEEL, 0, -neck + 0.02)
	for z in [-neck + 0.13, -neck - 0.1]:
		_tube(0.031, 0.016, BRASS, 0, z)
	# Hacha hacia abajo, donde está el filo de todas las hojas.
	var axe := -neck + 0.015
	_box(Vector3(0.016, 0.07, 0.10), STEEL, -0.05, axe)
	_box(Vector3(0.013, 0.06, 0.17), STEEL, -0.105, axe)
	_box(Vector3(0.009, 0.045, 0.25), BLADE, -0.152, axe)
	_box(Vector3(0.006, 0.02, 0.30), BLADE, -0.182, axe)
	_box(Vector3(0.0145, 0.007, 0.13), MINT, -0.122, axe)
	# Pico trasero, algo caído.
	_box(Vector3(0.016, 0.07, 0.045), STEEL, 0.05, axe)
	_box(Vector3(0.011, 0.07, 0.026), BLADE, 0.112, axe + 0.008, -0.22)
	# Pica.
	var spike := neck + 0.11
	for i in 3:
		var part := (tip - spike) / 3.0
		_box(Vector3(0.02 - i * 0.005, 0.034 - i * 0.011, part + 0.001), BLADE, 0, -spike - part * (i + 0.5))


## Maza de una mano: mango corto y cabeza de acero con aletas.
func _mace() -> void:
	var tip := _reach(&"baton")
	rod_length = tip
	var heel := 0.11
	var head := tip - 0.19
	_tube(0.017, heel + head, WOOD, 0, (heel - head) * 0.5)
	_tube(0.022, 0.18, WRAP, 0, 0)
	for z in [-0.095, 0.095]:
		_tube(0.026, 0.013, BRASS, 0, z)
	_tube(0.026, 0.026, STEEL, 0, heel)
	_tube(0.026, 0.06, STEEL, 0, -head + 0.01)
	_tube(0.031, 0.013, BRASS, 0, -head + 0.035)
	var center := -(head + 0.085)
	_tube(0.036, 0.15, STEEL, 0, center)
	for i in 4:
		# Cada pieza cruza el eje: cuatro forman ocho aletas.
		var turn := i * PI / 4.0
		_box(Vector3(0.011, 0.128, 0.075), STEEL, 0, center)
		(get_child(-1) as Node3D).rotation.z = turn
		_box(Vector3(0.010, 0.10, 0.125), BLADE, 0, center)
		(get_child(-1) as Node3D).rotation.z = turn
	_tube(0.039, 0.012, MINT, 0, center - 0.068)
	_tube(0.02, 0.03, BRASS, 0, -tip + 0.015)
