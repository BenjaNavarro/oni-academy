extends Node3D
## Modelos de prueba. El origen es la empuñadura principal y -Z apunta al blanco.

const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")
const Arrow = preload("res://scripts/player/weapons/arrow.gd")
const STEEL := Color("39495c")
const BLADE := Color("c9d4de")
const DARK := Color("182332")
const BRASS := Color("e4a34c")
const WOOD := Color("955032")
const WRAP := Color("23545c")
const MINT := Color("69f4d9")
## Vibrokatana: hoja negra y filo encendido.
const BLACK := Color("14151b")
const VIOLET := Color("b06bff")
const BORE := 0.071
const SUPPORT := 0.285
## Centro de la boca trasera del redentor y largo de su misil.
const BREECH := Vector3(0, 0.13, 0.25)
const MISSILE_LENGTH := 0.42
## Asa superior de las armas que se llevan a la cadera.
const HIP_HANDLE := Vector3(0, 0.235, -0.225)
## Punto más bajo de su caja de munición.
const HIP_BOX := Vector3(0, -0.125, -0.2)

## Arco: dónde lo sujeta la mano de delante. La cuerda va de `STRING_REST` a `STRING_FULL`.
const BOW_GRIP := -0.46
const STRING_REST := -0.31
const STRING_FULL := 0.03

var muzzle := Vector3.ZERO
var rod_length := 0.0
## Haz de cañones que gira (solo la minigun).
var _barrels: Node3D
## Misil de recarga (solo el redentor).
var missile: Node3D
## Cuerda del arco o de la ballesta: sus dos mitades, las puntas, y dónde está suelta y tensa.
var _string: Array[MeshInstance3D] = []
var _tips: Array[Vector3] = []
var _string_range := Vector2.ZERO
## Punto de la cuerda del que se tira.
var nock := Vector3.ZERO
## La flecha o el virote puestos: solo existen en la mano, al cargar.
var _arrow: Node3D
var _arrow_length := 0.0
var _materials := {}
## Bobinas del riel, de la recámara a la boca, lo cargadas que están y su zumbido.
var _coils: Array[MeshInstance3D] = []
var _charge := 0.0
var _hum: AudioStreamPlayer3D


func build(weapon: StringName) -> void:
	for part in get_children():
		part.queue_free()
	_barrels = null
	missile = null
	_string.clear()
	_arrow = null
	_coils.clear()
	_charge = 0.0
	_hum = null
	match weapon:
		&"pistol", &"rifle":
			_firearm(weapon == &"rifle")
		&"shotgun":
			_shotgun()
		&"smg":
			_smg()
		&"carbine":
			_carbine()
		&"lever":
			_lever()
		&"crossbow":
			_crossbow()
		&"longbow":
			_longbow()
		&"quarterstaff":
			_quarterstaff()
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
		&"vibro":
			_vibrokatana()
		&"longsword":
			_longsword()
		&"luma":
			_luma()
		&"cleaver":
			_cleaver()
		&"hammer":
			_halberd()


func _part(mesh: PrimitiveMesh, color: Color, at: Vector3, angle := 0.0) -> void:
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.48
		if color in [BRASS, STEEL, DARK, BLADE, BLACK]:
			mat.metallic = 0.45
		if color in [MINT, VIOLET]:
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


## Corta, de guardamanos perforado y culata plegable.
func _carbine() -> void:
	_grip()
	_box(Vector3(0.056, 0.08, 0.26), STEEL, 0.056, -0.09)
	_box(Vector3(0.036, 0.15, 0.055), DARK, -0.055, -0.15, 0.16)
	for y in [0.03, 0.075]:
		_box(Vector3(0.018, 0.016, 0.17), DARK, y, 0.12)
	_box(Vector3(0.046, 0.105, 0.022), DARK, 0.03, 0.21, 0.06)
	_box(Vector3(0.056, 0.062, 0.2), WOOD, 0.05, -0.31)
	for z in [-0.25, -0.31, -0.37]:
		_box(Vector3(0.058, 0.018, 0.022), DARK, 0.066, z)
	_tube(0.018, 0.2, DARK, BORE, -0.49)
	_tube(0.024, 0.035, BRASS, BORE, -0.58)
	_box(Vector3(0.024, 0.03, 0.05), DARK, 0.112, -0.05)
	_box(Vector3(0.01, 0.03, 0.012), MINT, 0.11, -0.4)
	muzzle = Vector3(0, BORE, -0.605)


## Cajón de latón, palanca en aro bajo la empuñadura y depósito bajo el cañón.
func _lever() -> void:
	_box(Vector3(0.042, 0.12, 0.056), WOOD, -0.006, 0.012, -0.5)
	_box(Vector3(0.05, 0.09, 0.2), WOOD, 0.008, 0.13, 0.2)
	_box(Vector3(0.056, 0.128, 0.024), BRASS, -0.016, 0.228, 0.1)
	_box(Vector3(0.052, 0.088, 0.21), BRASS, 0.052, -0.075)
	# El aro de la palanca.
	_box(Vector3(0.014, 0.012, 0.11), STEEL, -0.082, -0.005)
	_box(Vector3(0.014, 0.08, 0.012), STEEL, -0.045, -0.062)
	_box(Vector3(0.014, 0.07, 0.012), STEEL, -0.048, 0.05)
	_box(Vector3(0.05, 0.05, 0.24), WOOD, 0.036, -0.31)
	_tube(0.017, 0.5, DARK, BORE, -0.43)
	_tube(0.014, 0.44, DARK, 0.036, -0.42)
	for z in [-0.43, -0.6]:
		_box(Vector3(0.042, 0.072, 0.018), BRASS, 0.055, z)
	_box(Vector3(0.012, 0.026, 0.016), BRASS, 0.1, -0.16)
	_box(Vector3(0.008, 0.026, 0.014), MINT, 0.1, -0.655)
	muzzle = Vector3(0, BORE, -0.69)


func _crossbow() -> void:
	_grip()
	_box(Vector3(0.05, 0.085, 0.22), WOOD, 0.012, 0.12, 0.19)
	_box(Vector3(0.056, 0.125, 0.026), DARK, -0.012, 0.225, 0.08)
	_box(Vector3(0.052, 0.062, 0.5), WOOD, 0.036, -0.24)
	_box(Vector3(0.05, 0.05, 0.13), DARK, 0.012, -SUPPORT)
	_box(Vector3(0.03, 0.012, 0.4), STEEL, BORE + 0.002, -0.28)
	_box(Vector3(0.04, 0.036, 0.05), BRASS, 0.085, -0.03)
	_box(Vector3(0.018, 0.03, 0.03), MINT, 0.115, -0.03)
	# La verga, abierta hacia atrás por las puntas, y el estribo.
	for side in [-1.0, 1.0]:
		var before := Vector3(0, 0.062, -0.47)
		for i in 3:
			var after := Vector3(side * (0.1 + i * 0.1), 0.062, -0.462 + (i + 1) * (i + 1) * 0.0115)
			_rod(before, after, Vector2(0.036 - i * 0.007, 0.02), STEEL)
			before = after
		_tips.append(before)
	_box(Vector3(0.11, 0.012, 0.014), DARK, 0.04, -0.55)
	for x in [-0.05, 0.05]:
		_rod(Vector3(x, 0.04, -0.485), Vector3(x, 0.04, -0.55), Vector2(0.012, 0.012), DARK)
	_strung(_tips, Vector2(-0.33, -0.06), BORE + 0.012)
	_arrow_length = 0.42
	muzzle = Vector3(0, BORE + 0.018, -0.5)


## Arco recurvo. Se sujeta por delante (`BOW_GRIP`) y el origen es la cuerda tensa.
func _longbow() -> void:
	var y := BORE
	_box(Vector3(0.03, 0.15, 0.044), WRAP, y - 0.07, BOW_GRIP)
	_box(Vector3(0.034, 0.07, 0.04), WOOD, y + 0.035, BOW_GRIP - 0.004)
	for ring in [-0.148, 0.008]:
		_box(Vector3(0.036, 0.014, 0.05), BRASS, y + ring, BOW_GRIP)
	var tips: Array[Vector3] = []
	for way in [1.0, -1.0]:
		var before := Vector3(0, y - 0.03 + way * 0.09, BOW_GRIP)
		for step in [Vector2(0.14, -0.022), Vector2(0.15, 0.012), Vector2(0.14, 0.05), Vector2(0.11, 0.07), Vector2(0.06, 0.0)]:
			var after: Vector3 = before + Vector3(0, way * step.x, step.y)
			_rod(before, after, Vector2(0.03 - 0.022 * absf(after.y - y) * 0.9, 0.018), WOOD)
			before = after
		_rod(before, before + Vector3(0, way * 0.02, -0.02), Vector2(0.016, 0.014), BRASS)
		tips.append(before)
	_strung(tips, Vector2(STRING_REST, STRING_FULL), y)
	_arrow_length = 0.72
	muzzle = Vector3(0, y, BOW_GRIP - 0.1)


## Listón entre dos puntos, de sección `size`.
func _rod(from: Vector3, to: Vector3, size: Vector2, color: Color) -> void:
	_box(Vector3(size.x, size.y, from.distance_to(to) + 0.004), color, 0, 0)
	_lay(get_child(-1), from, to)


static func _lay(part: Node3D, from: Vector3, to: Vector3) -> void:
	var way := from.direction_to(to)
	part.transform = Transform3D(Basis.looking_at(way, Vector3.RIGHT if absf(way.x) < 0.9 else Vector3.UP), (from + to) * 0.5)


func _strung(tips: Array[Vector3], span: Vector2, height: float) -> void:
	_tips = tips.duplicate()
	_string_range = span
	nock = Vector3(0, height, span.x)
	for tip in _tips:
		var part := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.004, 0.004, 1.0)
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("eee6d2")
		mesh.material = material
		part.mesh = mesh
		add_child(part)
		_string.append(part)
	pull_string(0.0, false)


func _nock_arrow() -> void:
	_arrow = Arrow.shape(_arrow_length)
	# El culatín en el origen: así va siempre con la cuerda.
	for part: Node3D in _arrow.get_children():
		part.position.z -= _arrow_length * 0.7
	add_child(_arrow)


## Lleva la cuerda atrás (0..1) y enseña lo que va puesto en ella.
func pull_string(amount: float, loaded: bool) -> void:
	if _string.is_empty():
		return
	nock.z = lerpf(_string_range.x, _string_range.y, amount)
	for i in 2:
		_lay(_string[i], _tips[i], nock)
		_string[i].scale.z = _tips[i].distance_to(nock)
	if loaded and _arrow == null:
		_nock_arrow()
	if _arrow:
		_arrow.visible = loaded
		_arrow.position = nock


## Bastón: palo largo con regatones; las manos van repartidas y sobra mango por detrás.
func _quarterstaff() -> void:
	var tip := _reach(&"quarterstaff")
	rod_length = tip
	var heel := 0.42
	_tube(0.018, heel + tip, WOOD, 0, (heel - tip) * 0.5)
	for grip in [0.0, -SUPPORT]:
		_tube(0.021, 0.16, WRAP, 0, grip)
	for z in [heel - 0.04, -tip + 0.05]:
		_tube(0.024, 0.09, STEEL, 0, z)
	for z in [heel - 0.1, -tip + 0.11]:
		_tube(0.026, 0.016, BRASS, 0, z)
	for z in [-0.62, -0.95]:
		_tube(0.0195, 0.012, MINT, 0, z)


func _launcher() -> void:
	_grip()
	_box(Vector3(0.05, 0.07, 0.07), DARK, 0.02, -SUPPORT)
	_tube(0.082, 0.82, Color("5c6b3f"), 0.13, -0.16)
	for z in [-0.55, -0.34, 0.06, 0.23]:
		_tube(0.092, 0.035, BRASS, 0.13, z)
	_tube(0.06, 0.02, DARK, 0.13, -0.575)
	# Boca trasera: por aquí entra el misil.
	_tube(0.064, 0.012, DARK, 0.13, 0.248)
	_missile()
	_box(Vector3(0.03, 0.06, 0.09), MINT, 0.235, -0.08)
	muzzle = Vector3(0, 0.13, -0.62)


## Misil para la recarga. Solo se ve mientras la mano lo lleva (weapon_pose.gd); guardado
## queda dentro del tubo. Centrado en su origen, con la punta hacia -Z.
func _missile() -> void:
	missile = Node3D.new()
	missile.position = BREECH + Vector3(0, 0, -MISSILE_LENGTH * 0.5)
	missile.visible = false
	add_child(missile)
	var first := get_child_count()
	_tube(0.05, 0.27, Color("d8cdb4"), 0, 0.02)
	_tube(0.052, 0.03, Color("ff7a2a"), 0, -0.08)
	var nose := CylinderMesh.new()
	nose.radial_segments = 12
	nose.height = 0.095
	nose.bottom_radius = 0.05
	nose.top_radius = 0.012
	_part(nose, Color("ff7a2a"), Vector3(0, 0, -0.1625), -PI / 2.0)
	_tube(0.036, 0.055, DARK, 0, 0.1825)
	_box(Vector3(0.112, 0.008, 0.07), STEEL, 0, 0.165)
	_box(Vector3(0.008, 0.112, 0.07), STEEL, 0, 0.165)
	for part in get_children().slice(first):
		if not part.is_queued_for_deletion():
			part.reparent(missile, false)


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
	# Asa trasera inclinada, donde está el origen: el brazo le llega desde arriba y atrás.
	_box(Vector3(0.034, 0.15, 0.034), DARK, 0.0, 0.0, -PI / 4.0)
	_box(Vector3(0.03, 0.03, 0.09), DARK, 0.055, -0.085)
	_box(Vector3(0.03, 0.03, 0.17), DARK, -0.055, -0.03)
	_box(Vector3(0.015, 0.03, 0.012), BRASS, 0.03, -0.06)
	# Cuerpo, caja de munición y asa superior, a lo largo, para la otra mano.
	_box(Vector3(0.1, 0.1, 0.06), DARK, 0.06, -0.11)
	_box(Vector3(0.13, 0.13, 0.2), STEEL, 0.07, -0.23)
	_box(Vector3(0.15, 0.13, 0.17), Color("3f4a33"), -0.06, -0.2)
	_box(Vector3(0.152, 0.02, 0.05), BRASS, -0.03, -0.2)
	for z in [-0.14, -0.31]:
		_box(Vector3(0.024, 0.11, 0.024), DARK, 0.18, z)
	_box(Vector3(0.032, 0.03, 0.2), DARK, HIP_HANDLE.y, HIP_HANDLE.z)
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


## Riel: dos carriles largos entre bobinas que se encienden al cargar.
func _rail() -> void:
	_grip()
	_box(Vector3(0.062, 0.10, 0.26), DARK, 0.012, 0.15, 0.17)
	_box(Vector3(0.068, 0.125, 0.03), STEEL, -0.012, 0.29, 0.05)
	_box(Vector3(0.092, 0.14, 0.42), STEEL, 0.062, -0.12)
	# La batería, a la vista por detrás del guardamanos.
	_box(Vector3(0.074, 0.085, 0.13), DARK, -0.04, -0.15)
	_box(Vector3(0.080, 0.022, 0.10), BRASS, -0.035, -0.15)
	for y in [0.022, 0.120]:
		_box(Vector3(0.036, 0.028, 1.06), DARK, y, -0.86)
	for i in 8:
		_box(Vector3(0.070, 0.118, 0.034), MINT, BORE, -0.40 - 0.125 * i)
		_coils.append(get_child(get_child_count() - 1))
	_box(Vector3(0.078, 0.135, 0.06), STEEL, BORE, -1.36)
	_tube(0.036, 0.30, DARK, 0.19, -0.09)
	_tube(0.043, 0.05, BRASS, 0.19, -0.25)
	_box(Vector3(0.02, 0.05, 0.05), STEEL, 0.15, -0.09)
	_box(Vector3(0.058, 0.07, 0.10), DARK, 0.0, -SUPPORT)
	muzzle = Vector3(0, BORE, -1.40)


## Enciende las bobinas del riel, de la primera a la última, y sube el zumbido (0..1).
func charge(amount: float) -> void:
	if _coils.is_empty() or is_equal_approx(amount, _charge):
		return
	var before := _charge
	_charge = amount
	for i in _coils.size():
		var coil := _coils[i]
		if coil.material_override == null:
			# Cada una con el suyo, solo en el arma que se carga.
			coil.material_override = _materials[MINT].duplicate()
		var lit := clampf(amount * _coils.size() - i, 0.0, 1.0)
		var material := coil.material_override as StandardMaterial3D
		material.emission_energy_multiplier = 1.0 + 3.0 * lit
		# A tope, todas blancas.
		material.emission = MINT.lerp(Color.WHITE, 0.6 if amount >= 1.0 else 0.0)
	if _hum == null:
		_hum = AudioStreamPlayer3D.new()
		_hum.stream = _whine()
		_hum.volume_db = -20.0
		add_child(_hum)
	_hum.pitch_scale = lerpf(0.6, 2.0, amount)
	if amount <= 0.0:
		_hum.stop()
	elif before <= 0.0:
		_hum.play()


static var _whine_sound: AudioStreamWAV


## Zumbido sin fin: medio segundo de tonos que cierran justo al repetirse.
static func _whine() -> AudioStreamWAV:
	if _whine_sound == null:
		_whine_sound = AudioStreamWAV.new()
		_whine_sound.format = AudioStreamWAV.FORMAT_16_BITS
		_whine_sound.mix_rate = 22050
		var count := 11025
		var samples := PackedByteArray()
		samples.resize(count * 2)
		for i in count:
			var t := float(i) / 22050.0
			var value := 0.5 * sin(TAU * 220.0 * t) + 0.25 * sin(TAU * 442.0 * t) + 0.15 * sin(TAU * 884.0 * t)
			samples.encode_s16(i * 2, int(value * 26000.0))
		_whine_sound.data = samples
		_whine_sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
		_whine_sound.loop_end = count
	return _whine_sound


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


## Vibrokatana: hoja negra con el filo encendido, y en la empuñadura la batería que la mueve.
func _vibrokatana() -> void:
	var tip := _reach(&"vibro")
	rod_length = tip
	var guard := 0.075
	_tube(0.019, 0.17 + guard, BLACK, 0, (0.17 - guard) * 0.5)
	for z in [-0.03, 0.03, 0.09]:
		_tube(0.021, 0.01, STEEL, 0, z)
	_tube(0.023, 0.03, DARK, 0, 0.175)
	_tube(0.018, 0.008, VIOLET, 0, 0.194)
	# Guarda angulosa y el motor que hace vibrar la hoja.
	_box(Vector3(0.05, 0.085, 0.016), BLACK, 0, -guard)
	_box(Vector3(0.026, 0.05, 0.09), DARK, 0.004, -guard - 0.05)
	for z in [-0.03, -0.05, -0.07]:
		_box(Vector3(0.028, 0.03, 0.006), VIOLET, 0.004, -guard + z)
	var pieces := 5
	var start := guard + 0.085
	var length := (tip - start) / pieces
	var before := 0.0
	for i in pieces:
		var after := 0.045 * pow(float(i + 1) / pieces, 2.0)
		var tall := 0.036 * (0.6 if i == pieces - 1 else 1.0)
		var at := -start - length * (i + 0.5)
		var angle := atan2(after - before, length)
		var middle := (before + after) * 0.5
		_box(Vector3(0.012, tall, length + 0.006), BLACK, middle, at, angle)
		_box(Vector3(0.007, 0.006, length + 0.004), VIOLET, middle - tall * 0.5, at, angle)
		before = after


## Espada de dos manos: empuñadura larga, cruz recta, pomo redondo y hoja con acanaladura.
func _longsword() -> void:
	var tip := _reach(&"longsword")
	rod_length = tip
	var heel := 0.10
	var guard := SUPPORT + 0.075
	_tube(0.017, heel + guard, Color("5a2f2a"), 0, (heel - guard) * 0.5)
	for z in [0.05, -SUPPORT * 0.5]:
		_tube(0.0195, 0.012, BRASS, 0, z)
	_tube(0.036, 0.026, STEEL, 0, heel + 0.012)
	_tube(0.018, 0.034, BRASS, 0, heel + 0.014)
	_box(Vector3(0.022, 0.25, 0.022), STEEL, 0, -guard)
	for y in [-0.125, 0.125]:
		_box(Vector3(0.028, 0.02, 0.03), BRASS, y, -guard)
	var point := 0.11
	var pieces := 4
	var length := (tip - point - guard) / pieces
	for i in pieces:
		_box(Vector3(0.010, lerpf(0.048, 0.036, float(i) / (pieces - 1)), length + 0.002), BLADE, 0, -guard - length * (i + 0.5))
	_box(Vector3(0.0115, 0.008, (tip - guard) * 0.55), STEEL, 0, -guard - (tip - guard) * 0.29)
	_box(Vector3(0.012, 0.006, 0.09), MINT, 0, -guard - 0.06)
	for i in 3:
		_box(Vector3(0.0095 - i * 0.002, 0.029 - i * 0.010, point / 3.0 + 0.001), BLADE, 0, -tip + point * (2.5 - i) / 3.0)


## Luma: bastón corto de madera oscura, torneado, con la correa en el puño.
func _luma() -> void:
	var tip := _reach(&"luma")
	rod_length = tip
	var heel := 0.10
	var wood := Color("6b3a22")
	_tube(0.0185, heel + tip, wood, 0, (heel - tip) * 0.5)
	for z in [-0.06, -0.03, 0.0, 0.03, 0.06]:
		_tube(0.0205, 0.012, Color("4a2616"), 0, z)
	_tube(0.025, 0.022, wood, 0, heel - 0.005)
	_tube(0.025, 0.018, wood, 0, -0.09)
	_tube(0.0215, 0.10, wood, 0, -tip + 0.07)
	_tube(0.022, 0.012, BRASS, 0, -tip + 0.13)
	# Correa.
	for part in [[Vector3(0, -0.02, heel), Vector3(0, -0.10, heel - 0.03)], [Vector3(0, -0.10, heel - 0.03), Vector3(0, -0.02, heel - 0.05)]]:
		_rod(part[0], part[1], Vector2(0.012, 0.004), Color("2a1a12"))


## Cuchilla: hoja ancha y rectangular que cuelga por debajo del mango.
func _cleaver() -> void:
	var tip := _reach(&"cleaver")
	rod_length = tip
	var neck := 0.075
	_box(Vector3(0.026, 0.036, 0.09 + neck), WOOD, 0, (0.09 - neck) * 0.5)
	for z in [-0.045, 0.0, 0.05]:
		_box(Vector3(0.028, 0.01, 0.01), BRASS, 0, z)
	_box(Vector3(0.016, 0.034, 0.03), STEEL, 0, -neck - 0.01)
	var length := tip - neck - 0.02
	var center := -neck - 0.02 - length * 0.5
	_box(Vector3(0.010, 0.018, length), STEEL, 0.014, center)
	_box(Vector3(0.008, 0.078, length), BLADE, -0.030, center)
	# Esquina de la punta matada, filo y ojal.
	_box(Vector3(0.0075, 0.055, 0.05), BLADE, -0.024, -tip + 0.022, 0.35)
	_box(Vector3(0.004, 0.012, length - 0.01), Color("eef4f8"), -0.073, center)
	_box(Vector3(0.011, 0.014, 0.014), DARK, 0.0, -tip + 0.055)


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
