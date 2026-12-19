extends RefCounted
## Cinemática inversa de hombro, codo y mano compartida entre objetos y armas.

static func solve(_rig: Skeleton3D, wrist: int, goal: Vector3, pole: Vector3, frame: Basis, finger_dir: Vector3, palm_dir: Vector3) -> void:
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
