extends SkeletonModifier3D
## Ajusta solo los brazos tras la animación normal. Las piernas siguen el clip actual.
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
	for side in ["Left", "Right"]:
		_arms.append(rig.find_bone("mixamorig_" + side + "Hand"))
	active = false
	influence = 0.0
	rig.add_child(self)


func place(center: Vector3, size: Vector3, ball: bool, lift: float) -> void:
	_local_center = _body.to_local(center)
	_size = size
	_ball = ball
	_lift = lift
	_holding = true
	# El primer llamado del modificador puede recibir delta cero.
	influence = maxf(influence, 0.001)
	_follow = 0.0
	active = true


## La cadera contiene la vuelta completa, incluso al acortar el clip en saltos bajos.
## Mantener el balón por delante de las rodillas mientras se recoge el tronco.
func flip_grip(lift: float) -> Transform3D:
	var hips := _body.global_transform.affine_inverse() * _rig.global_transform * _rig.get_bone_global_pose(_hips)
	var turn := hips.basis.orthonormalized() * _rest_inverse
	var offset := Vector3(0.12 + lift * 0.08, 0.14 + lift * 0.03, -0.69)
	return Transform3D(turn, hips.origin + turn * offset)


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
		var grip := flip_grip(_lift)
		center = grip.origin
		frame = grip.basis
		_skin.global_transform = Transform3D(_body.global_basis.orthonormalized() * frame * _spin_basis, _body.to_global(center))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var half := _size * 0.5
		var grip := Vector3(side * minf(half.x + 0.02, 0.33), -0.035, maxf(0.11, half.z + 0.045))
		if _ball:
			grip = Vector3(side * 0.165, -0.04, 0.145)
			if i == 1:
				grip += Vector3(-0.05, -0.02, 0.06) * _lift
		var hand := center + frame * grip
		if extending:
			var reach := smoothstep(0.0, 0.11, 0.24 - _follow)
			var end := Vector3(0.19 * side, 1.34, 0) + _aim * 0.59
			hand = hand.lerp(end, reach)
		var pole := Vector3(0.58 * side, -0.96, 0.32)
		_solve(_arms[i], to_rig * hand, to_rig.basis * frame * pole, to_rig.basis * frame, side)


func _solve(wrist: int, goal: Vector3, pole: Vector3, frame: Basis, side: float) -> void:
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
	var fingers := (frame * Vector3(-0.13 * side, 0.20, -1.0)).normalized()
	var palm := (frame * Vector3(-side, 0.24, 0.0)).slide(fingers).normalized()
	hand.basis = Basis(fingers.cross(palm), fingers, palm).scaled(hand.basis.get_scale())
	_rig.set_bone_global_pose(wrist, hand)
