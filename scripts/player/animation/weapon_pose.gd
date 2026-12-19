extends SkeletonModifier3D
## Los puntos de agarre se calculan en metros locales del personaje.
## Se resuelven después de la locomoción, sin reemplazar las piernas.

const ArmIK = preload("res://scripts/player/animation/arm_ik.gd")
const Model = preload("res://scripts/player/weapons/weapon_model.gd")
const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")
const Strike = preload("res://scripts/player/melee/melee_strike.gd")

var model := Model.new()
var weapon: StringName = &"unarmed"
var side := 1
var aim := 0.0
var recoil := 0.0
var reload_blend := 0.0
var block := 0.0
var aim_point := Vector3.FORWARD * 100
var _body: CharacterBody3D
var _rig: Skeleton3D
var _shoulders: Array[int] = []
var _hands: Array[int] = []
var _fingers := [[], []]
var _strike: Strike


func setup(body: CharacterBody3D, rig: Skeleton3D, strike: Strike) -> void:
	_body = body
	_rig = rig
	_strike = strike
	for i in 2:
		var prefix := "mixamorig_Left" if i == 0 else "mixamorig_Right"
		_shoulders.append(rig.find_bone(prefix + "Arm"))
		_hands.append(rig.find_bone(prefix + "Hand"))
		var fingers: Array = _fingers[i]
		for finger in ["Index", "Middle", "Ring", "Pinky"]:
			for joint in range(1, 4):
				fingers.append(rig.find_bone(prefix + "Hand" + finger + str(joint)))
	model.name = "Weapon"
	body.add_child(model)
	rig.add_child(self)
	set_drawn(false)


func set_drawn(drawn: bool) -> void:
	active = drawn
	model.visible = drawn


func _shoulder(i: int) -> Vector3:
	return _body.to_local(_rig.to_global(_rig.get_bone_global_pose(_shoulders[i]).origin))


func chest() -> Vector3:
	return (_shoulder(0) + _shoulder(1)) * 0.5


func firearm_grip() -> Transform3D:
	var rifle := weapon == &"rifle"
	var pivot := chest()
	var pitch := clampf(atan2(aim_point.y - pivot.y, -aim_point.z), -1.2, 1.2)
	var lift := Basis(Vector3.RIGHT, pitch)
	var offset := Vector3(0.13, -0.075, -0.24) if rifle else Vector3(0.19, -0.14, -0.39)
	var raised := Vector3(0.118, 0.036, -0.248) if rifle else Vector3(0.108, 0.068, -0.608)
	offset = offset.lerp(raised, aim)
	offset.x *= side
	offset.z += recoil * (0.063 if rifle else 0.04) + 0.09 * reload_blend
	offset.y -= 0.11 * reload_blend
	var center := pivot + lift * offset
	var bore := center + lift.y * Model.BORE
	var direction := bore.direction_to(aim_point)
	var orientation := Basis.looking_at(direction, Vector3.UP) if direction.z < -0.01 else lift
	orientation *= Basis(Vector3.RIGHT, recoil * (0.11 if rifle else 0.22) + 0.44 * reload_blend)
	orientation *= Basis(Vector3.BACK, side * 0.55 * reload_blend)
	return _fit(Transform3D(orientation, center))


func _rod_position(offset: Vector3, yaw: float, pitch: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), offset)


func rod_grip(strike: Strike) -> Transform3D:
	var long := weapon == &"staff"
	var rest := _rod_position(Vector3(side * 0.18, -0.28, -0.28),
		side * (0.64 if long else -0.18), 0.70 if long else 0.94)
	var guard := _rod_position(Vector3(side * 0.24, -0.14, -0.39), side * 1.37, 0.53)
	var grip := rest.interpolate_with(guard, block)
	if strike.is_busy() and strike.kind in [Catalog.Kind.BATON, Catalog.Kind.STAFF]:
		var travel := float(Catalog.travel_sign(strike.cut))
		var p := strike.progress()
		var sweep := 0.0
		var weight := 1.0
		match strike.phase:
			Strike.Phase.WINDUP: weight = smoothstep(0.0, 1.0, p)
			Strike.Phase.ACTIVE: sweep = p
			Strike.Phase.RECOVER:
				sweep = 1.0
				weight = 1.0 - smoothstep(0.0, 1.0, p)
		var lateral := travel * (sweep * 2.0 - 1.0)
		var forward := 0.265 + sin(PI * sweep) * (0.052 if long else 0.19)
		var hand := Vector3(side * 0.046 + lateral * (0.08 if long else 0.205),
			-0.057 - 0.135 * sweep, -forward)
		var swing := _rod_position(hand, -lateral * 1.19, lerpf(0.48, -0.42, sweep))
		grip = grip.interpolate_with(swing, weight)
	grip.origin += chest()
	return _body.global_transform * _fit(grip)


func _wrist(main: bool) -> Vector3:
	if weapon in [&"pistol", &"rifle"]:
		return Vector3(side * 0.033, -0.008, 0.077) if main else Vector3(-side * 0.017, -0.028, -Model.SUPPORT + 0.068)
	var grip_z := 0.0 if main else -Model.SUPPORT
	return Vector3((side if main else -side) * 0.032, 0.074, grip_z)


## Si se aleja un hombro al correr, acercar el arma completa conserva los
## dos apoyos sin estirar el esqueleto ni dejar la segunda mano en el aire.
func _fit(grip: Transform3D) -> Transform3D:
	var main := 1 if side > 0 else 0
	for i in [main, 1 - main]:
		if i != main and weapon in [&"pistol", &"baton"]:
			continue
		var reach := grip * _wrist(i == main) - _shoulder(i)
		grip.origin += reach.limit_length(0.556) - reach
	return grip


func _process_modification_with_delta(_delta: float) -> void:
	var gun := weapon in [&"pistol", &"rifle"]
	if gun:
		model.transform = firearm_grip()
	else:
		model.global_transform = rod_grip(_strike)
	var to_rig := _rig.global_transform.affine_inverse() * _body.global_transform
	var frame := to_rig.basis * model.basis
	for i in 2:
		var s := -1 if i == 0 else 1
		var main := s == side
		if not main and weapon in [&"pistol", &"baton"]:
			continue
		var palm := Vector3(-s, 0, 0) if main or not gun else Vector3.UP
		var fingers := Vector3.FORWARD if gun else Vector3.DOWN
		var wrist := to_rig * (model.transform * _wrist(main))
		var pole := to_rig.basis * Vector3(0.58 * s, -0.95, 0.32)
		ArmIK.solve(_rig, _hands[i], wrist, pole, frame, fingers, palm)
		for j in _fingers[i].size():
			var bone: int = _fingers[i][j]
			var curl: float = [0.18, 1.14, 0.88][j % 3]
			if gun and main and j < 3:
				curl *= 0.42
			var rest := _rig.get_bone_rest(bone).basis.get_rotation_quaternion()
			_rig.set_bone_pose_rotation(bone, rest * Quaternion(Vector3.RIGHT, curl))
