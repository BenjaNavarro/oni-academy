extends RefCounted
## Skins: la ropa, sus colores y, algunas, algo en la cabeza o el cinto. Solo se ven; las viste
## y las pinta person.gd.

const DEFAULT := &"default"

enum Prop { HORNS, BAND, VISOR, SASH, HOOD, CREST }

## `outfit`: prendas (Person.WEAR). `plain`: su color si nadie pone otro; los bots le ponen el
## suyo. `cloth`: color que no cambia por eso. `base`: tiñe lo demás (pantalón, zapatos).
## `flesh`: color de la piel (transparente: el de quien la lleva). `solid`: todo de un material,
## con `metal` y `rough`. `glow`: pieza -> brillo propio. `props`: [pieza, color].
const SKINS := {
	DEFAULT: {"name": "Entrenamiento", "hint": "Camiseta de la academia y vaqueros. Los bots, cada uno con su color.",
		"outfit": &"training", "plain": Color("2f62ad")},
	&"sport": {"name": "Deportiva", "hint": "Ligera, para no parar.", "outfit": &"sport", "plain": Color("e9edf2")},
	&"street": {"name": "De calle", "hint": "Chaleco sobre una camisa a rayas.", "outfit": &"street", "plain": Color("5d6657")},
	&"work": {"name": "De taller", "hint": "Mono de trabajo y botas.", "outfit": &"work", "plain": Color("4f7fc4")},
	&"suit": {"name": "Traje", "hint": "Con corbata, aunque acabe en el suelo.", "outfit": &"suit", "plain": Color("363a44")},
	&"student": {"name": "Aprendiz", "hint": "Blanco y azul, con la cinta de la academia.", "outfit": &"training",
		"cloth": Color("e6e9ee"), "base": Color("7f93b8"), "props": [[Prop.BAND, Color("2f62ad")], [Prop.SASH, Color("2f62ad")]]},
	&"shinobi": {"name": "Shinobi", "hint": "Negro de noche y capucha.", "outfit": &"training",
		"cloth": Color("23262e"), "base": Color("3a3c46"), "props": [[Prop.HOOD, Color("1a1c22")], [Prop.SASH, Color("8e2331")]]},
	&"oni": {"name": "Oni", "hint": "Piel roja y cuernos.", "outfit": &"street",
		"flesh": Color("a3221f"), "cloth": Color("3a2c2c"), "base": Color("7a6460"), "props": [[Prop.HORNS, Color("e9ddc0")], [Prop.SASH, Color("d8a13a")]]},
	&"blue_oni": {"name": "Oni azul", "hint": "El otro demonio, igual de cornudo.", "outfit": &"street",
		"flesh": Color("2b5f9e"), "cloth": Color("2a3348"), "base": Color("6a7488"), "props": [[Prop.HORNS, Color("dfe6ee")], [Prop.SASH, Color("b9c6d6")]]},
	&"jade": {"name": "Jade", "hint": "Piedra pulida con cresta dorada.", "outfit": &"training",
		"solid": Color("3f9c78"), "rough": 0.22, "props": [[Prop.CREST, Color("d9b354")]]},
	&"bronze": {"name": "Estatua", "hint": "Bronce macizo.", "outfit": &"suit",
		"solid": Color("a9713a"), "metal": 0.85, "rough": 0.35},
	&"machine": {"name": "Autómata", "hint": "Acero, visor y botas encendidas.", "outfit": &"work",
		"solid": Color("8b949e"), "metal": 0.7, "rough": 0.4, "glow": {&"Eyes": Color("36e0d0"), &"Shoes": Color("1c8f86")}, "props": [[Prop.VISOR, Color("36e0d0")]]},
	&"ember": {"name": "Brasa", "hint": "Carbón con el pelo en llamas.", "outfit": &"training",
		"solid": Color("2a2423"), "rough": 0.9, "glow": {&"Eyes": Color("ffb03a"), &"Hair": Color("ff6a1f")}, "props": [[Prop.HORNS, Color("3a3230")]]},
	&"ogre": {"name": "Ogro", "hint": "", "outfit": &"work", "hidden": true, "flesh": Color.TRANSPARENT, "cloth": Color("6b5236"), "base": Color("8a7a66")},
}


## Las que se pueden elegir.
static func choices() -> Array[StringName]:
	var list: Array[StringName] = []
	for id: StringName in SKINS:
		if not SKINS[id].get("hidden", false):
			list.append(id)
	return list


static func covers_hair(id: StringName) -> bool:
	return SKINS[id].get("props", []).any(func(row: Array) -> bool: return row[0] == Prop.HOOD)


## Lo que lleva puesto: [hueso, pieza]. Cada pieza va en metros, en los ejes de
## skin_props.gd, con el origen en su hueso.
static func props(id: StringName) -> Array:
	var list := []
	for row in SKINS[id].get("props", []):
		list.append([&"mixamorig_Hips" if row[0] == Prop.SASH else &"mixamorig_Head", _build(row[0], row[1])])
	return list


static func _build(prop: Prop, tint: Color) -> Node3D:
	var root := Node3D.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.6
	match prop:
		Prop.HORNS:
			for side: float in [-1.0, 1.0]:
				# Tres tramos cada vez más finos, curvados hacia arriba.
				var at := Vector3(side * 0.050, 0.165, -0.070)
				var way := Vector3(side * 0.55, 0.75, -0.42).normalized()
				for i in 3:
					var length := 0.044 - i * 0.004
					_cone(root, material, at, way, length, [0.017, 0.012, 0.007][i], [0.012, 0.007, 0.0][i])
					at += way * length * 0.94
					way = (way + Vector3(-side * 0.20, 0.45, 0.10)).normalized()
		Prop.BAND:
			_ring(root, material, Vector3(-0.002, 0.140, -0.019), Vector3(0.1035, 0.028, 0.131), 0.09)
			for side: float in [-1.0, 1.0]:
				_box(root, material, Vector3(side * 0.020, 0.100, 0.124), Vector3(0.026, 0.11, 0.006), Vector3(0.25, 0.0, side * 0.22))
		Prop.VISOR:
			material.emission_enabled = true
			material.emission = tint
			material.emission_energy_multiplier = 1.4
			_ring(root, material, Vector3(-0.002, 0.088, -0.020), Vector3(0.0935, 0.030, 0.1285), 0.0, PI * 1.05)
		Prop.HOOD:
			var cloth := SphereMesh.new()
			cloth.radius = 0.5
			cloth.height = 1.0
			cloth.radial_segments = 24
			cloth.rings = 12
			_mesh(root, material, cloth, Transform3D(Basis.from_scale(Vector3(0.208, 0.262, 0.240)), Vector3(-0.002, 0.088, 0.010)))
			_ring(root, material, Vector3(0.0, -0.030, -0.014), Vector3(0.096, 0.090, 0.112), 0.05)
		Prop.CREST:
			material.metallic = 0.8
			material.roughness = 0.3
			_ring(root, material, Vector3(-0.002, 0.150, -0.020), Vector3(0.0925, 0.022, 0.114), 0.05)
			_box(root, material, Vector3(-0.002, 0.190, -0.130), Vector3(0.018, 0.085, 0.010), Vector3(-0.12, 0.0, 0.0))
			for side: float in [-1.0, 1.0]:
				_box(root, material, Vector3(side * 0.030, 0.180, -0.125), Vector3(0.013, 0.062, 0.008), Vector3(-0.12, 0.0, -side * 0.45))
		Prop.SASH:
			_ring(root, material, Vector3(0.0, 0.035, 0.010), Vector3(0.198, 0.052, 0.158), 0.0)
			_box(root, material, Vector3(0.085, -0.070, -0.142), Vector3(0.042, 0.21, 0.008), Vector3(0.06, -0.35, 0.06))
			_box(root, material, Vector3(0.055, -0.050, -0.152), Vector3(0.038, 0.17, 0.008), Vector3(0.04, -0.2, -0.08))
	return root


static func _mesh(root: Node3D, material: Material, mesh: Mesh, place: Transform3D) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.transform = place
	root.add_child(part)


static func _box(root: Node3D, material: Material, at: Vector3, size: Vector3, turn: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_mesh(root, material, mesh, Transform3D(Basis.from_euler(turn), at))


## De `at` hacia `way`, con esos radios en la base y en la punta.
static func _cone(root: Node3D, material: Material, at: Vector3, way: Vector3, length: float, base: float, tip: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = base
	mesh.top_radius = tip
	mesh.height = length
	mesh.radial_segments = 12
	mesh.rings = 1
	var across := way.cross(Vector3.FORWARD).normalized()
	_mesh(root, material, mesh, Transform3D(Basis(across, way, across.cross(way)), at + way * length * 0.5))


## Banda ovalada de radios `size.x` y `size.z` y alto `size.y`, algo más alta por detrás
## (`tilt`) y, con `arc`, solo por delante.
static func _ring(root: Node3D, material: StandardMaterial3D, at: Vector3, size: Vector3, tilt: float, arc := TAU) -> void:
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STEPS := 28
	for i in STEPS:
		var corners: Array[Vector3] = []
		for j in [i, i + 1]:
			var angle := -PI * 0.5 + (float(j) / STEPS - 0.5) * arc
			var rim := Vector3(cos(angle) * size.x, 0.0, sin(angle) * size.z)
			rim.y = rim.z * tilt
			corners.append(rim - Vector3.UP * size.y * 0.5)
			corners.append(rim + Vector3.UP * size.y * 0.5)
		for k in [0, 1, 2, 2, 1, 3]:
			tool.set_normal(Vector3(corners[k].x / size.x, 0.0, corners[k].z / size.z).normalized())
			tool.add_vertex(corners[k])
	_mesh(root, material, tool.commit(), Transform3D(Basis.IDENTITY, at))
