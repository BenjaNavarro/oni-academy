extends Node3D
## Modelos de prueba. El origen es la empuñadura principal y -Z apunta al blanco.

const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")
const STEEL := Color("39495c")
const DARK := Color("182332")
const BRASS := Color("e4a34c")
const WOOD := Color("955032")
const WRAP := Color("23545c")
const MINT := Color("69f4d9")
const BORE := 0.071
const SUPPORT := 0.285

var muzzle := Vector3.ZERO
var rod_length := 0.0
var _materials := {}


func build(weapon: StringName) -> void:
	for part in get_children():
		part.queue_free()
	match weapon:
		&"pistol", &"rifle":
			_firearm(weapon == &"rifle")
		&"baton", &"staff":
			_rod(weapon == &"staff")


func _part(mesh: PrimitiveMesh, color: Color, at: Vector3, angle := 0.0) -> void:
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.48
		if color in [BRASS, STEEL, DARK]:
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


func _rod(long: bool) -> void:
	var kind := Catalog.Kind.STAFF if long else Catalog.Kind.BATON
	var tip := float(Catalog.technique(kind, Catalog.Cut.LEFT).reach)
	rod_length = tip
	var heel := 0.214 if long else 0.122
	_tube(0.025, heel + tip, WOOD, 0, (heel - tip) * 0.5)
	for grip in ([0.0, -SUPPORT] if long else [0.0]):
		_tube(0.029, 0.19, WRAP, 0, grip)
		for end in [-0.097, 0.097]:
			_tube(0.031, 0.014, BRASS, 0, grip + end)
	for end in [heel, -tip]:
		var inward := -signf(end)
		_tube(0.035, 0.11, STEEL, 0, end + inward * 0.055)
		_tube(0.037, 0.022, BRASS, 0, end + inward * 0.011)
		_tube(0.036, 0.014, MINT, 0, end + inward * 0.078)
