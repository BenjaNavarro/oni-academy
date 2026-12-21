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
## 0 = agarre con IK; 1 = el arma acompaña la mano animada (rodadas, giros, trepadas).
var loose := 0.0
var loose_target := false
## Segundos para pasar de un modo al otro.
const LOOSE_BLEND_TIME := 0.14
var _body: CharacterBody3D
var _rig: Skeleton3D
var _shoulders: Array[int] = []
var _hands: Array[int] = []
var _fingers := [[], []]
var _strike: Strike
var _swing_from := Transform3D.IDENTITY
var _use_swing_from := false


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
	if drawn and not active:
		# Al desenfundar durante una maniobra, aparecer directamente en la mano.
		loose = 1.0 if loose_target else 0.0
	active = drawn
	model.visible = drawn


## El agarre completo está listo: sin maniobra en curso ni transición.
func gripping() -> bool:
	return active and loose == 0.0


## Transformación del arma (local al personaje) si la mano principal la sostiene
## tal como queda la muñeca, con los mismos ejes que usa el IK.
func _in_hand() -> Transform3D:
	var gun := weapon in [&"pistol", &"rifle"]
	var main := 1 if side > 0 else 0
	var hand := _rig.get_bone_global_pose(_hands[main])
	var to_body := _body.global_transform.affine_inverse() * _rig.global_transform
	var hand_body := to_body * Transform3D(hand.basis.orthonormalized(), hand.origin)
	var fingers := Vector3.FORWARD if gun else Vector3.DOWN
	var palm := Vector3(-side, 0, 0)
	# En este rig +Y apunta a los dedos y +Z a la palma.
	var grip_axes := Basis(fingers.cross(palm), fingers, palm)
	var orientation := hand_body.basis.orthonormalized() * grip_axes.inverse()
	return Transform3D(orientation, hand_body.origin - orientation * _wrist(true))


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


## Si la vara ya estaba visible, el siguiente gesto parte de su posición actual.
func begin_swing(kind: int, _cut: int) -> void:
	_use_swing_from = gripping() and kind in [Catalog.Kind.BATON, Catalog.Kind.STAFF]
	if _use_swing_from:
		_swing_from = model.transform
		_swing_from.origin -= chest()


func rod_grip(strike: Strike, sample := -1.0) -> Transform3D:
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
			Strike.Phase.WINDUP:
				if _use_swing_from:
					grip = _swing_from
				weight = smoothstep(0.0, 1.0, p)
			Strike.Phase.ACTIVE: sweep = p
			Strike.Phase.RECOVER:
				sweep = 1.0
				weight = 1.0 - smoothstep(0.0, 1.0, p)
		if sample >= 0.0:
			sweep = sample
			weight = 1.0
		var vertical := float(Catalog.vertical_sign(strike.cut))
		var t := 2.0 * sweep - 1.0
		var lateral := travel * t
		var extension := sin(PI * sweep)
		var forward := 0.265 + extension * (0.052 if long else 0.19)
		var hand := Vector3(side * 0.046 + lateral * (0.08 if long else 0.205),
			-0.12 + vertical * t * 0.22, -forward)
		var pitch := vertical * t * (1.12 if travel == 0.0 else 0.82)
		if vertical == 0.0:
			pitch = -0.16 * t
		if strike.cut == Catalog.Cut.THRUST:
			hand = Vector3(0.12 * side, -0.18, -lerpf(0.05, 0.53, smoothstep(0.0, 0.76, sweep)))
		var swing := _rod_position(hand, -lateral * 1.19, pitch)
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


func _process_modification_with_delta(delta: float) -> void:
	var gun := weapon in [&"pistol", &"rifle"]
	loose = move_toward(loose, 1.0 if loose_target else 0.0, delta / LOOSE_BLEND_TIME)
	var grip: Transform3D
	if gun:
		grip = firearm_grip()
	else:
		grip = _body.global_transform.affine_inverse() * rod_grip(_strike)
	if loose > 0.0:
		var weight := smoothstep(0.0, 1.0, loose)
		model.transform = grip.interpolate_with(_in_hand(), weight)
	else:
		model.transform = grip
	if loose >= 1.0:
		# La animación manda sobre los brazos; solo cerrar la mano principal.
		_curl(1 if side > 0 else 0, gun, true)
		return
	var to_rig := _rig.global_transform.affine_inverse() * _body.global_transform
	var frame := to_rig.basis * model.basis
	for i in 2:
		var s := -1 if i == 0 else 1
		var main := s == side
		if not main and (weapon in [&"pistol", &"baton"] or loose > 0.5):
			continue
		var palm := Vector3(-s, 0, 0) if main or not gun else Vector3.UP
		var fingers := Vector3.FORWARD if gun else Vector3.DOWN
		var wrist := to_rig * (model.transform * _wrist(main))
		var pole := to_rig.basis * Vector3(0.58 * s, -0.95, 0.32)
		ArmIK.solve(_rig, _hands[i], wrist, pole, frame, fingers, palm)
		_curl(i, gun, main)


func _curl(i: int, gun: bool, main: bool) -> void:
	for j in _fingers[i].size():
		var bone: int = _fingers[i][j]
		var curl: float = [0.18, 1.14, 0.88][j % 3]
		if gun and main and j < 3:
			curl *= 0.42
		var rest := _rig.get_bone_rest(bone).basis.get_rotation_quaternion()
		_rig.set_bone_pose_rotation(bone, rest * Quaternion(Vector3.RIGHT, curl))
