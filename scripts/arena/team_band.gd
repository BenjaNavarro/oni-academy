extends SkeletonModifier3D
## Brazaletes del color del equipo, para reconocer a los tuyos lleven la skin que lleven.

const RADIUS := 0.062
const HEIGHT := 0.05

var _body: Node3D
var _rig: Skeleton3D
## [nodo, hueso, colocación respecto del hueso en reposo].
var _parts: Array[Array] = []


func setup(body: Node3D, rig: Skeleton3D, color: Color) -> void:
	_body = body
	_rig = rig
	name = "TeamBand"
	set_meta(&"keep_with_ragdoll", true)
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 0.6
	var ring := CylinderMesh.new()
	ring.top_radius = RADIUS
	ring.bottom_radius = RADIUS
	ring.height = HEIGHT
	ring.radial_segments = 16
	ring.rings = 1
	ring.material = material
	var to_body := body.global_transform.affine_inverse() * rig.global_transform
	for side in ["Left", "Right"]:
		var bone := rig.find_bone("mixamorig_%sArm" % side)
		var elbow := rig.find_bone("mixamorig_%sForeArm" % side)
		var rest := to_body * rig.get_bone_global_rest(bone)
		var tip := (to_body * rig.get_bone_global_rest(elbow)).origin
		var up := rest.origin.direction_to(tip)
		var across := up.cross(Vector3.BACK).normalized()
		var at := Transform3D(Basis(across, up, across.cross(up)), rest.origin.lerp(tip, 0.45))
		var node := MeshInstance3D.new()
		node.name = "TeamBand" + side
		node.mesh = ring
		body.add_child(node)
		_parts.append([node, bone, rest.affine_inverse() * at])
	rig.add_child(self)


func _process_modification_with_delta(_delta: float) -> void:
	var to_body := _body.global_transform.affine_inverse() * _rig.global_transform
	for part in _parts:
		part[0].transform = to_body * _rig.get_bone_global_pose(part[1]) * part[2]
