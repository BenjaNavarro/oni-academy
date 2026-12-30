extends SkeletonModifier3D
## La armadura puesta, sobre el cuerpo. Cada trozo se coloca respecto de su hueso en reposo
## y lo sigue, también en el ragdoll. Solo dibuja.

const Models = preload("res://scripts/player/armor/armor_models.gd")
const BodyArmor = preload("res://scripts/player/armor/body_armor.gd")

var _body: Node3D
var _rig: Skeleton3D
var _armor: BodyArmor
## Trozos puestos: [nodo, hueso, colocación respecto del hueso en reposo].
var _parts: Array[Array] = []
var _shown: Array[StringName] = []
## Lo que ensancha cada hueso el cuerpo de quien la lleva (body_shape.gd): hueso -> factor.
var girth := {}


func setup(body: Node3D, rig: Skeleton3D, armor: BodyArmor) -> void:
	_body = body
	_rig = rig
	_armor = armor
	name = "ArmorGear"
	set_meta(&"keep_with_ragdoll", true)
	rig.add_child(self)
	armor.changed.connect(_rebuild)
	_rebuild()


## Mallas de la armadura puesta.
func pieces() -> Array[Node3D]:
	var nodes: Array[Node3D] = []
	for part in _parts:
		nodes.append(part[0])
	return nodes


func _rebuild() -> void:
	var worn: Array[StringName] = []
	for piece in _armor.pieces():
		worn.append(piece.id)
	if worn == _shown:
		return
	_shown = worn
	for part in _parts:
		part[0].queue_free()
	_parts.clear()
	# El reposo del esqueleto, en ejes del personaje.
	var to_body := _body.global_transform.affine_inverse() * _rig.global_transform
	for id in worn:
		for row in Models.parts(id):
			var bone := _rig.find_bone("mixamorig_" + row[0])
			var rest := to_body * _rig.get_bone_global_rest(bone)
			var basis := _torso_axes(to_body) if row[0] == "Spine2" else Basis.IDENTITY
			if row[1] != "":
				var up := (rest.origin - _rest_of(to_body, row[1])).normalized()
				var back := Vector3.BACK.slide(up).normalized()
				basis = Basis(up.cross(back), up, back)
			elif row[0] == "Head":
				var up := (_rest_of(to_body, "HeadTop_End") - rest.origin).normalized()
				# La coronilla queda algo por delante del cuello: solo cuenta si se ladea.
				up = up.slide(Vector3.BACK).normalized()
				basis = Basis(up.cross(Vector3.BACK), up, Vector3.BACK)
			var node: Node3D = row[2]
			node.name = "Armor_%s_%s" % [id, row[0]]
			_body.add_child(node)
			_parts.append([node, bone, rest.affine_inverse() * Transform3D(basis, rest.origin)])
	_follow()


func _rest_of(to_body: Transform3D, bone: String) -> Vector3:
	return to_body * _rig.get_bone_global_rest(_rig.find_bone("mixamorig_" + bone)).origin


## El reposo está de pie pero ladeado: los ejes del pecho salen de los hombros.
func _torso_axes(to_body: Transform3D) -> Basis:
	var right := (_rest_of(to_body, "RightArm") - _rest_of(to_body, "LeftArm")).normalized()
	var up := (_rest_of(to_body, "Neck") - _rest_of(to_body, "Spine")).slide(right).normalized()
	return Basis(right, up, right.cross(up))


func _process_modification_with_delta(_delta: float) -> void:
	_follow()


func _follow() -> void:
	var to_body := _body.global_transform.affine_inverse() * _rig.global_transform
	for part in _parts:
		var bone: Transform3D = _rig.get_bone_global_pose(part[1])
		var placed: Transform3D = to_body * bone * part[2]
		# Sin deformarse, pero a la medida del hueso: el pecho del ogro es más ancho y su
		# cabeza más pequeña.
		placed.basis = placed.basis.orthonormalized().scaled(Vector3.ONE * float(girth.get(part[1], 1.0)) * pow(absf(bone.basis.determinant()), 1.0 / 3.0))
		(part[0] as Node3D).transform = placed
