extends SkeletonModifier3D
## El brazo principal tras soltar el arma: termina el gesto de lanzar (throw_pose.gd) y vuelve a
## la animación.

const ArmIK = preload("res://scripts/player/animation/arm_ik.gd")
const ThrowPose = preload("res://scripts/player/animation/throw_pose.gd")

var throwing: ThrowPose
var _hands: Array[int] = []
var _weight := 0.0
var _at := 3.0


func setup(source: ThrowPose) -> void:
	throwing = source
	for prefix in ["mixamorig_Left", "mixamorig_Right"]:
		_hands.append(throwing._rig.find_bone(prefix + "Hand"))
	throwing._rig.add_child(self)


func _process_modification_with_delta(delta: float) -> void:
	if throwing.finishing():
		_weight = 1.0
		_at = throwing.at
	else:
		_weight = maxf(0.0, _weight - delta / ThrowPose.BLEND)
	var body: CharacterBody3D = throwing._body
	if _weight <= 0.0 or body.is_knocked_down:
		return
	var rig: Skeleton3D = throwing._rig
	var s: int = throwing.side
	var hand := _hands[0 if s < 0 else 1]
	var bones := [rig.get_bone_parent(rig.get_bone_parent(hand)), rig.get_bone_parent(hand), hand]
	var before := []
	for bone: int in bones:
		before.append(rig.get_bone_pose_rotation(bone))
	var to_rig := rig.global_transform.affine_inverse() * body.global_transform
	var shoulder := body.to_local(rig.to_global(rig.get_bone_global_pose(bones[0]).origin))
	var goal := shoulder + ThrowPose.wrist(_at, s)
	var fingers := Vector3(-s * 0.25, -0.35, -0.9).normalized()
	ArmIK.solve(rig, hand, to_rig * goal, to_rig.basis * ThrowPose.elbow(_at, s), to_rig.basis, fingers, Vector3(-s * 0.5, -0.8, 0.2).slide(fingers).normalized())
	if _weight >= 1.0:
		return
	for i in 3:
		var after := rig.get_bone_pose_rotation(bones[i])
		rig.set_bone_pose_rotation(bones[i], (before[i] as Quaternion).slerp(after, smoothstep(0.0, 1.0, _weight)))
