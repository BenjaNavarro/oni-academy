extends SkeletonModifier3D
## Gesto de recoger y dejar objetos: el torso se inclina hacia delante y, al recoger,
## una mano se estira hasta el objeto. La cadera baja en foot_ik.gd (`pickup_dip`),
## que mantiene los pies en el suelo y dobla las rodillas. Va después del IK de pies
## y antes de carry_pose.gd, que pone las dos manos en lo que se lleva.
## object_carry.gd decide el avance del gesto; aquí solo se aplica.

const ArmIK = preload("res://scripts/player/animation/arm_ik.gd")

## Inclinación del torso para un objeto a la altura del pecho y para uno en el suelo.
const BEND_HIGH := deg_to_rad(10.0)
const BEND_LOW := deg_to_rad(64.0)
## Reparto de la inclinación entre las vértebras (Spine, Spine1, Spine2).
const SPINE_SHARE := [0.45, 0.3, 0.25]

## 0..1: cuánto está agachado ahora.
var amount := 0.0
## 0 = objeto a la altura del pecho, 1 = en el suelo.
var low := 0.0
## Mano que se estira (0..1) y hacia dónde (global, la parte de arriba del objeto).
var reach_weight := 0.0
var reach_point := Vector3.ZERO
## -1 = mano izquierda, +1 = derecha.
var side := 1

var _body: Node3D
var _rig: Skeleton3D
var _spine: Array[int] = []
var _hands: Array[int] = []


func setup(body: Node3D, rig: Skeleton3D) -> void:
	_body = body
	_rig = rig
	name = "PickupPose"
	for bone in ["mixamorig_Spine", "mixamorig_Spine1", "mixamorig_Spine2"]:
		_spine.append(rig.find_bone(bone))
	for prefix in ["mixamorig_Left", "mixamorig_Right"]:
		_hands.append(rig.find_bone(prefix + "Hand"))
	rig.add_child(self)


func _process_modification_with_delta(_delta: float) -> void:
	if _body == null or (amount <= 0.0 and reach_weight <= 0.0):
		return
	var to_rig := _rig.global_transform.affine_inverse()
	# Inclinar hacia delante alrededor del eje lateral del cuerpo.
	var axis := (to_rig.basis * _body.global_basis.x).normalized()
	var bend := lerpf(BEND_HIGH, BEND_LOW, low) * amount
	for i in _spine.size():
		if _spine[i] < 0:
			continue
		var pose := _rig.get_bone_global_pose(_spine[i])
		pose.basis = Basis(axis, -bend * SPINE_SHARE[i]) * pose.basis
		_rig.set_bone_global_pose(_spine[i], pose)
	if reach_weight > 0.0:
		_reach(to_rig)


## La mano baja por encima del objeto, con la palma hacia él.
func _reach(to_rig: Transform3D) -> void:
	var i := 0 if side < 0 else 1
	var hand := _hands[i]
	if hand < 0:
		return
	var elbow := _rig.get_bone_parent(hand)
	var bones := [_rig.get_bone_parent(elbow), elbow, hand]
	var before := []
	for bone in bones:
		before.append(_rig.get_bone_pose_rotation(bone))
	var frame := to_rig.basis * _body.global_basis.orthonormalized()
	var s := float(side)
	var pole := frame * Vector3(0.7 * s, -0.3, 0.6)
	ArmIK.solve(_rig, hand, to_rig * reach_point, pole, frame,
		Vector3(-0.15 * s, -0.75, -1.0).normalized(), Vector3(-0.3 * s, -1.0, 0.2))
	var w := smoothstep(0.0, 1.0, reach_weight)
	if w >= 1.0:
		return
	for j in bones.size():
		var after := _rig.get_bone_pose_rotation(bones[j])
		_rig.set_bone_pose_rotation(bones[j], (before[j] as Quaternion).slerp(after, w))
