extends SkeletonModifier3D
## Lo que una skin lleva puesto (cuernos, cintas, fajín), pegado a su hueso también en el
## ragdoll. Las piezas miran a -Z con +Y hacia arriba cuando el cuerpo está de pie.

const Skins = preload("res://scripts/character/skin_catalog.gd")
const Shape = preload("res://scripts/character/body_shape.gd")

var _host: Node3D
## [nodo, hueso, colocación respecto del hueso en reposo, ensanche].
var _parts: Array[Array] = []


## `host`: el nodo del que cuelgan, mirando a -Z.
func setup(host: Node3D, rig: Skeleton3D, id: StringName, look: Dictionary) -> void:
	_host = host
	name = "SkinProps"
	set_meta(&"keep_with_ragdoll", true)
	rig.add_child(self)
	var to_host := host.global_transform.affine_inverse() * rig.global_transform
	for row in Skins.props(id):
		var bone := rig.find_bone(row[0])
		var rest := to_host * rig.get_bone_global_rest(bone)
		var node: Node3D = row[1]
		host.add_child(node)
		_parts.append([node, bone, rest.affine_inverse() * Transform3D(Basis.IDENTITY, rest.origin), Shape.fit(look, row[0])])
	_follow()


func pieces() -> Array[Node3D]:
	var nodes: Array[Node3D] = []
	for part in _parts:
		nodes.append(part[0])
	return nodes


func _exit_tree() -> void:
	for part in _parts:
		if is_instance_valid(part[0]):
			part[0].queue_free()
	_parts.clear()


func _process_modification_with_delta(_delta: float) -> void:
	_follow()


func _follow() -> void:
	var rig := get_skeleton()
	if rig == null:
		return
	var to_host := _host.global_transform.affine_inverse() * rig.global_transform
	for part in _parts:
		var bone := rig.get_bone_global_pose(part[1])
		var placed: Transform3D = to_host * bone * part[2]
		var grown := pow(absf(bone.basis.determinant()), 1.0 / 3.0)
		placed.basis = placed.basis.orthonormalized() * Basis.from_scale(part[3] * grown)
		(part[0] as Node3D).transform = placed
