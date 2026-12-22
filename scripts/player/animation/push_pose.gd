extends SkeletonModifier3D
## Pose de empuje: el torso se inclina hacia la cara del cuerpo empujado y las dos
## manos se apoyan en ella, a la altura del pecho o un poco bajo el borde de arriba.
## Se mezcla con la animación normal (las piernas siguen caminando).

const ArmIK = preload("res://scripts/player/animation/arm_ik.gd")

## Tiempo de entrar y salir de la pose (s).
const BLEND_TIME := 0.18
## Inclinación del torso hacia delante (rad).
const LEAN := 0.3
## Separación de las manos desde el centro (m).
const HAND_SPREAD := 0.22

var weight := 0.0
var target_weight := 0.0
## Cara empujada, global: un punto, su normal (hacia el personaje) y su borde de arriba.
var face_point := Vector3.ZERO
var face_normal := Vector3.FORWARD
var face_top := 1.0

var _body: Node3D
var _rig: Skeleton3D
var _spine := -1
var _hands: Array[int] = []
var _shoulders: Array[int] = []


func setup(body: Node3D, rig: Skeleton3D) -> void:
	_body = body
	_rig = rig
	name = "PushPose"
	_spine = rig.find_bone("mixamorig_Spine")
	for side in ["Left", "Right"]:
		_hands.append(rig.find_bone("mixamorig_" + side + "Hand"))
		_shoulders.append(rig.find_bone("mixamorig_" + side + "Arm"))
	rig.add_child(self)


## Dónde apoya cada mano (global): 0 = izquierda, 1 = derecha.
func hand_target(i: int) -> Vector3:
	# La derecha del personaje mirando a la cara (la normal apunta hacia él).
	var right := Vector3.UP.cross(face_normal).normalized()
	var shoulders := (_world(_shoulders[0]) + _world(_shoulders[1])) * 0.5
	# El punto de la cara frente al pecho.
	var across := shoulders - face_normal * (shoulders - face_point).dot(face_normal)
	across.y = clampf(shoulders.y - 0.18, face_point.y - 0.5, face_top - 0.08)
	return across + right * (HAND_SPREAD if i == 1 else -HAND_SPREAD) + face_normal * 0.02


func _world(bone: int) -> Vector3:
	return _rig.to_global(_rig.get_bone_global_pose(bone).origin)


func _process_modification_with_delta(delta: float) -> void:
	weight = move_toward(weight, target_weight, delta / BLEND_TIME)
	if weight <= 0.0:
		return
	var w := smoothstep(0.0, 1.0, weight)
	var to_rig := _rig.global_transform.affine_inverse()
	# Inclinar la columna hacia la cara, alrededor del eje lateral.
	if _spine >= 0:
		var right_world := Vector3.UP.cross(face_normal).normalized()
		var pose := _rig.get_bone_global_pose(_spine)
		var axis := (to_rig.basis * right_world).normalized()
		pose.basis = Basis(axis, -LEAN * w) * pose.basis
		_rig.set_bone_global_pose(_spine, pose)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var goal := to_rig * hand_target(i)
		var pole := to_rig.basis * (Vector3.UP.cross(face_normal).normalized() * s * 0.6 + Vector3.DOWN)
		_solve_weighted(i, goal, pole, to_rig.basis, -face_normal, w)


## IK de un brazo mezclada con la animación según `w`. Los dedos apuntan arriba y
## la palma mira a la cara empujada.
func _solve_weighted(i: int, goal: Vector3, pole: Vector3, frame: Basis, palm: Vector3, w: float) -> void:
	var hand := _hands[i]
	var elbow := _rig.get_bone_parent(hand)
	var bones := [_rig.get_bone_parent(elbow), elbow, hand]
	var before := []
	for bone in bones:
		before.append(_rig.get_bone_pose_rotation(bone))
	ArmIK.solve(_rig, hand, goal, pole, frame, Vector3.UP, palm)
	if w >= 1.0:
		return
	for j in bones.size():
		var after := _rig.get_bone_pose_rotation(bones[j])
		_rig.set_bone_pose_rotation(bones[j], (before[j] as Quaternion).slerp(after, w))
