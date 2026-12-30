extends RefCounted
## La persona que se ve: cuerpo, ropa, zapatos, ojos y pelo sobre el esqueleto del personaje,
## en lugar del maniquí del que salen las animaciones. Pocos polígonos, texturas pequeñas y luz
## por vértice, como en una PS2. Los modelos los hace tools/people/build_people.py.

const Skins = preload("res://scripts/character/skin_catalog.gd")
const PARTS: Array[StringName] = [&"Body", &"Clothes", &"Shoes", &"Eyes", &"Hair"]
const MODELS := {&"female": "res://assets/models/people/female.glb", &"male": "res://assets/models/people/male.glb"}
const TEXTURES := "res://assets/textures/people/%s.png"
const MANNEQUIN := [^"Beta_Surface", ^"Beta_Joints"]
const BALD := &"none"

const TONES := {&"light": "Claro", &"medium": "Trigueño", &"tan": "Moreno", &"dark": "Oscuro"}
const HAIRS := {
	&"short01": "Corto", &"short02": "Peinado", &"short04": "Revuelto", &"short03": "Garzón", &"afro01": "Afro",
	&"bob01": "Melena", &"ponytail01": "Coleta", &"braid01": "Trenza", BALD: "Rapado",
}
const HAIR_COLORS := {
	&"black": ["Negro", Color("2b2624")], &"brown": ["Castaño", Color("6b442b")], &"blond": ["Rubio", Color("e0b86a")],
	&"red": ["Pelirrojo", Color("b0502a")], &"gray": ["Cano", Color("b9bcc0")], &"blue": ["Azul", Color("2f5fae")], &"pink": ["Rosa", Color("d9658f")],
}
## Ropa -> [textura de hombre, de mujer, zapatos].
const WEAR := {
	&"training": ["male_casualsuit04", "female_casualsuit01", "shoes06"],
	&"sport": ["male_casualsuit06", "female_sportsuit01", "shoes05"],
	&"street": ["male_casualsuit05", "male_casualsuit05", "shoes02"],
	&"work": ["male_worksuit01", "male_worksuit01", "shoes03"],
	&"suit": ["male_elegantsuit01", "male_elegantsuit01", "shoes04"],
}
## Colores para la ropa. Vacío: el de la skin o, en un bot, el suyo.
const CLOTHS := {
	&"": ["El de siempre", Color.TRANSPARENT], &"white": ["Blanco", Color("eef0f2")], &"black": ["Negro", Color("2c2f36")],
	&"blue": ["Azul", Color("2f62ad")], &"red": ["Rojo", Color("b5303a")], &"green": ["Verde", Color("2f8f5b")],
	&"yellow": ["Amarillo", Color("e3c53a")], &"purple": ["Morado", Color("7a4fbf")], &"orange": ["Naranja", Color("d9822b")],
}
## Color medio de la piel clara, para llegar desde ella al de un oni o un ogro.
const FLESH := Color(0.88, 0.68, 0.55)
## Lo que abulta el pantalón: ensancha la armadura de las piernas.
const LEGS := {&"male": 1.22, &"female": 1.10}
## Lo que lleva un ogro, que no se elige.
const OGRE := {&"sex": &"male", &"skin": &"ogre", &"tone": &"light", &"hair": BALD, &"hair_color": &"black", &"cloth": &""}

## Sexo -> {pieza: [malla, piel]}.
static var _models := {}
## Los materiales iguales se comparten entre personajes.
static var _materials := {}


## Pone las mallas. El cuerpo se mide después (body_shape.gd).
static func dress(rig: Skeleton3D, look: Dictionary) -> void:
	for part in MANNEQUIN:
		(rig.get_node(part) as MeshInstance3D).visible = false
	var model := _model(look.sex)
	var outfit := _outfit(look)
	for part in PARTS:
		var piece := String(part)
		match part:
			&"Body", &"Clothes", &"Shoes":
				piece += "_" + outfit
			&"Hair":
				piece += "_" + _hair(look)
		var mesh := rig.get_node_or_null(NodePath(part)) as MeshInstance3D
		if mesh == null:
			mesh = MeshInstance3D.new()
			mesh.name = part
			rig.add_child(mesh)
			mesh.skeleton = ^".."
		# Rapado no tiene malla.
		var source: Array = model.get(StringName(piece), [null, null])
		mesh.mesh = source[0]
		mesh.skin = source[1]


## Las piezas que lleva puestas.
static func pieces(rig: Skeleton3D) -> Array[MeshInstance3D]:
	var list: Array[MeshInstance3D] = []
	for part in PARTS:
		var mesh := rig.get_node_or_null(NodePath(part)) as MeshInstance3D
		if mesh and mesh.mesh:
			list.append(mesh)
	return list


## Le da color. `usual`: el de quien no ha elegido ropa de otro (los bots, el suyo).
static func paint(rig: Skeleton3D, look: Dictionary, usual := Color.TRANSPARENT) -> void:
	var data: Dictionary = Skins.SKINS[look.skin]
	var male: bool = look.sex == &"male"
	var wear: Array = WEAR[_outfit(look)]
	var base: Color = data.get("base", Color.WHITE)
	var looks := {
		&"Body": ["skin_%s_%s" % [look.sex, look.tone], Color.WHITE],
		&"Clothes": ["cloth_" + String(wear[0 if male else 1]), base],
		&"Shoes": ["cloth_" + String(wear[2]), base],
		&"Eyes": ["eyes", Color.WHITE],
		&"Hair": ["hair_" + String(look.hair), HAIR_COLORS[look.hair_color][1]],
	}
	if data.has("flesh"):
		var flesh: Color = data.flesh if data.flesh.a > 0.0 else usual
		looks[&"Body"] = ["skin_%s_light" % look.sex, Color(flesh.r / FLESH.r, flesh.g / FLESH.g, flesh.b / FLESH.b)]
	for mesh in pieces(rig):
		var glow: Color = data.get("glow", {}).get(mesh.name, Color.TRANSPARENT)
		for i in mesh.mesh.get_surface_count():
			var row: Array = looks[mesh.name]
			var tint: Color = row[1]
			if mesh.mesh.surface_get_material(i).resource_name == "Dye":
				tint = color(look, usual)
			var texture: String = row[0]
			if data.has("solid"):
				texture = "" if mesh.name != &"Hair" else texture
				tint = data.solid
			mesh.set_surface_override_material(i, _material(texture, tint, glow, data.get("metal", 0.0), data.get("rough", 1.0), mesh.name == &"Hair"))


## Color de su ropa, con el que se lo reconoce.
static func color(look: Dictionary, usual := Color.TRANSPARENT) -> Color:
	if look.cloth != &"" and not Skins.SKINS[look.skin].has("solid"):
		return CLOTHS[look.cloth][1]
	var data: Dictionary = Skins.SKINS[look.skin]
	for own in ["cloth", "solid"]:
		if data.has(own):
			return data[own]
	return usual if usual.a > 0.0 else data.plain


static func padding(look: Dictionary, bone: StringName) -> float:
	return LEGS[look.sex] if String(bone).ends_with("Leg") else 1.0


static func _outfit(look: Dictionary) -> StringName:
	return Skins.SKINS[look.skin].outfit


## Bajo la capucha no asoma el pelo.
static func _hair(look: Dictionary) -> StringName:
	return BALD if Skins.covers_hair(look.skin) else look.hair


static func _model(sex: StringName) -> Dictionary:
	if not _models.has(sex):
		var pieces := {}
		var scene: Node = (load(MODELS[sex]) as PackedScene).instantiate()
		for mesh: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			pieces[StringName(mesh.name)] = [mesh.mesh, mesh.skin]
		scene.free()
		_models[sex] = pieces
	return _models[sex]


static func _material(texture: String, tint: Color, glow: Color, metal: float, rough: float, hair: bool) -> StandardMaterial3D:
	var key := [texture, tint, glow, metal, rough]
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = tint
		if texture != "":
			material.albedo_texture = load(TEXTURES % texture)
		material.metallic = metal
		material.roughness = rough
		if metal == 0.0 and rough == 1.0:
			material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
			material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		if hair:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
		if glow.a > 0.0:
			material.emission_enabled = true
			material.emission = glow
			material.emission_energy_multiplier = 0.9
		_materials[key] = material
	return _materials[key]
