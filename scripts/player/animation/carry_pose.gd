extends SkeletonModifier3D
## Ajusta solo los brazos tras la animación normal. Las piernas siguen el clip actual.
var roll_clearance := 0.0
var delivery := 0.0
## 0 = izquierda, 1 = derecha. La física y el esqueleto comparten el mismo avance.
var hand_blend := 1.0
var _rig: Skeleton3D
var _body: Node3D
var _arms: Array[int] = []
var _local_center: Vector3
var _size: Vector3
var _lift := 0.0
var _ball := false
var _holding := false
var _follow := 0.0
var _aim: Vector3
var _chest: int
var _shoulders: Array[int] = []
var _hips: int
var _rest_inverse: Basis
var _grip_frame := Basis.IDENTITY
var _skin: Node3D
var _spin_basis: Basis


func setup(body: Node3D, rig: Skeleton3D) -> void:
	_body = body
	_rig = rig
	_hips = rig.find_bone("mixamorig_Hips")
	var rest := body.global_transform.affine_inverse() * rig.global_transform * rig.get_bone_global_rest(_hips)
	_rest_inverse = rest.basis.orthonormalized().transposed()
	_chest = rig.find_bone("mixamorig_Spine2")
	for side in ["Left", "Right"]:
		_shoulders.append(rig.find_bone("mixamorig_" + side + "Arm"))
		_arms.append(rig.find_bone("mixamorig_" + side + "Hand"))
	active = false
	influence = 0.0
	rig.add_child(self)


func place(center: Vector3, size: Vector3, ball: bool, lift: float) -> void:
	_local_center = _body.to_local(center)
	_size = size
	_ball = ball
	if not ball:
		_grip_frame = Basis.IDENTITY
	_lift = lift
	_holding = true
	# El primer llamado del modificador puede recibir delta cero.
	influence = maxf(influence, 0.001)
	_follow = 0.0
	active = true


## La cadera conserva la vuelta completa en los giros laterales, aunque
## el pecho se incline para recoger el cuerpo.
func turn_basis() -> Basis:
	var hips := _body.global_transform.affine_inverse() * _rig.global_transform * _rig.get_bone_global_pose(_hips)
	return hips.basis.orthonormalized() * _rest_inverse


## El balón describe un arco por delante del pecho, incluso al rodar o girar.
func ball_grip(lift: float) -> Transform3D:
	var to_body := _body.global_transform.affine_inverse() * _rig.global_transform
	var chest := (to_body * _rig.get_bone_global_pose(_chest)).basis.orthonormalized()
	var frame := Basis(-chest.x, chest.y, -chest.z)
	var left := _rig.get_bone_global_pose(_shoulders[0]).origin
	var right := _rig.get_bone_global_pose(_shoulders[1]).origin
	var blend := smoothstep(0.0, 1.0, hand_blend)
	var shoulder := to_body * left.lerp(right, blend)
	# Separar el balón de las costillas antes de levantarlo junto a la oreja.
	var offset := Vector3(0.147, -0.228, -0.15).lerp(Vector3(0.173, 0.315, -0.067), lift)
	offset += Vector3(0.065, 0.0, -0.18) * sin(PI * lift)
	offset += Vector3(-0.07, 0.03, -0.43) * delivery
	offset.y += 0.055 * sin(PI * delivery)
	var side := 2.0 * blend - 1.0
	var arc := 1.0 - side * side
	offset.x *= side
	offset.y = lerpf(offset.y, -0.13, arc)
	offset.z = lerpf(offset.z, -0.40, arc)
	var center := shoulder + frame * offset
	center.y = maxf(center.y, roll_clearance)
	return Transform3D(frame, center)


func align_ball(orientation: Basis, skin: Node3D, spin_basis: Basis) -> void:
	_grip_frame = orientation
	_skin = skin
	_spin_basis = spin_basis


func clear_alignment() -> void:
	if is_instance_valid(_skin):
		_skin.transform = Transform3D.IDENTITY
	_skin = null
	_grip_frame = Basis.IDENTITY


func let_go() -> void:
	_holding = false


func follow_through(aim: Vector3) -> void:
	_aim = _body.global_basis.inverse() * aim
	_follow = 0.24


func _process_modification_with_delta(delta: float) -> void:
	_follow = maxf(0.0, _follow - delta)
	var extending := _follow > 0.0
	var weight := 1.0 if _holding or _follow > 0.14 else 0.0
	influence = move_toward(influence, weight, delta / 0.14)
	if influence <= 0.0:
		active = false
		return
	var to_rig := _rig.global_transform.affine_inverse() * _body.global_transform
	var frame := _grip_frame
	var center := _local_center
	if is_instance_valid(_skin):
		# Entre pasos físicos el mezclador ya avanzó. La malla y la IK usan la
		# misma pose renderizada, sin consultar ni modificar la física aquí.
		var grip := ball_grip(_lift)
		center = grip.origin
		frame = grip.basis
		_skin.global_transform = Transform3D(_body.global_basis.orthonormalized() * turn_basis() * _spin_basis, _body.to_global(center))
	if _ball:
		for i in 2:
			# Las dos manos se apoyan en el centro. El brazo libre recupera su animación.
			var contact := 1.0 - smoothstep(0.52, 0.94, absf(hand_blend - float(i)))
			if contact > 0.0:
				_ball_arm(i, contact, to_rig, frame, center)
		return
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var half := _size * 0.5
		var grip := Vector3(side * minf(half.x + 0.02, 0.33), -0.035, maxf(0.11, half.z + 0.045))
		var hand := center + frame * grip
		if extending:
			var reach := smoothstep(0.0, 0.11, 0.24 - _follow)
			var end := Vector3(0.19 * side, 1.34, 0) + _aim * 0.59
			hand = hand.lerp(end, reach)
		var pole := Vector3(0.58 * side, -0.96, 0.32)
		var fingers := Vector3(-0.13 * side, 0.20, -1.0)
		var palm := Vector3(-side, 0.24, 0.0)
		_solve(_arms[i], to_rig * hand, to_rig.basis * frame * pole, to_rig.basis * frame, fingers, palm)


## Reflejar solo las direcciones del agarre. La orientación de la mano
## se reconstruye en _solve sin aplicar escala negativa al esqueleto.
func _ball_arm(i: int, weight: float, to_rig: Transform3D, chest: Basis, center: Vector3) -> void:
	var frame := Basis(-chest.x, chest.y, chest.z) if i == 0 else chest
	var lift := _lift * smoothstep(0.0, 0.5, absf(hand_blend - 0.5))
	var wrist := Vector3(0.192, -0.061, 0.033).slerp(Vector3(0.045, -0.086, 0.174), lift)
	var pole := Vector3(1.0, -0.21, 0.61).lerp(Vector3(0.9, -0.75, 0.7), lift)
	pole = pole.lerp(Vector3(0.7, -0.55, -0.9), delivery)
	var fingers := Vector3(-0.24, -0.25, -1.0).slerp(Vector3(-0.10, 1.0, 0.0), lift)
	var palm := -wrist
	var hand := center + frame * wrist
	if _follow > 0.0:
		var reach := smoothstep(0.0, 0.105, 0.24 - _follow)
		var shoulder := to_rig.affine_inverse() * _rig.get_bone_global_pose(_shoulders[i]).origin
		hand = hand.lerp(shoulder + _aim * 0.59, reach)
		hand.y += 0.11 * sin(PI * reach)
		fingers = fingers.lerp(Vector3(-0.2, -0.35, -1.0), reach)
		palm = palm.lerp(Vector3(-0.1, -0.2, -0.05), reach)
	var local_frame := to_rig.basis * frame
	var wrist_id := _arms[i]
	if weight >= 1.0:
		_solve(wrist_id, to_rig * hand, local_frame * pole, local_frame, fingers, palm)
		return

	# Mezclar las rotaciones locales para mantener el largo de cada brazo.
	var bones: Array[int] = [_shoulders[i], _rig.get_bone_parent(wrist_id), wrist_id]
	var original: Array[Quaternion] = []
	for bone in bones:
		original.append(_rig.get_bone_pose_rotation(bone))
	_solve(wrist_id, to_rig * hand, local_frame * pole, local_frame, fingers, palm)
	for j in bones.size():
		var target := _rig.get_bone_pose_rotation(bones[j])
		_rig.set_bone_pose_rotation(bones[j], original[j].slerp(target, weight))


func _solve(wrist: int, goal: Vector3, pole: Vector3, frame: Basis, finger_dir: Vector3, palm_dir: Vector3) -> void:
	if wrist < 0:
		return
	var elbow := _rig.get_bone_parent(wrist)
	var shoulder := _rig.get_bone_parent(elbow)
	var arm := _rig.get_bone_global_pose(shoulder)
	var forearm := _rig.get_bone_global_pose(elbow)
	var hand := _rig.get_bone_global_pose(wrist)
	var a := arm.origin.distance_to(forearm.origin)
	var b := forearm.origin.distance_to(hand.origin)
	var axis := arm.origin.direction_to(goal)
	if axis.is_zero_approx():
		return
	var d := clampf(arm.origin.distance_to(goal), absf(a - b) + 0.001, a + b - 0.001)
	var along := (a * a - b * b + d * d) / (2.0 * d)
	var bend := pole.slide(axis).normalized()
	var joint := arm.origin + axis * along + bend * sqrt(maxf(0.0, a * a - along * along))
	arm.basis = Basis(Quaternion(arm.origin.direction_to(forearm.origin), arm.origin.direction_to(joint))) * arm.basis
	_rig.set_bone_global_pose(shoulder, arm)
	forearm = _rig.get_bone_global_pose(elbow)
	hand = _rig.get_bone_global_pose(wrist)
	var desired := forearm.origin.direction_to(arm.origin + axis * d)
	forearm.basis = Basis(Quaternion(forearm.origin.direction_to(hand.origin), desired)) * forearm.basis
	_rig.set_bone_global_pose(elbow, forearm)
	hand = _rig.get_bone_global_pose(wrist)
	# En este rig +Y apunta a los dedos y +Z a la palma.
	var fingers := (frame * finger_dir).normalized()
	var palm := (frame * palm_dir).slide(fingers).normalized()
	hand.basis = Basis(fingers.cross(palm), fingers, palm).scaled(hand.basis.get_scale())
	_rig.set_bone_global_pose(wrist, hand)
