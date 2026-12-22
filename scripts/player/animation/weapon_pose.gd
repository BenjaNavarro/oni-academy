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
var rod_plane := Plane()
var aim_point := Vector3.FORWARD * 100
## 0 = agarre con IK; 1 = el arma acompaña la mano animada (rodadas, giros, trepadas).
var loose := 0.0
var loose_target := false
## La mano secundaria está libre: la pistola (versátil) se toma con las dos manos.
var support_free := false
## Segundos para pasar de un modo al otro.
const LOOSE_BLEND_TIME := 0.14
## Sacar o guardar: 0 = el arma en su sitio del cuerpo, 1 = en la mano. Lo avanza
## el controlador de armas.
var draw := 1.0
## Callable(id) -> Transform3D o null: el sitio del arma sobre el cuerpo, en ejes
## del personaje (ver body_gear.gd). Sin él, el arma aparece directamente en la mano.
var mount_of := Callable()
## Primer tramo de `draw`: la mano va hasta el arma. En el resto, la lleva.
const REACH_PART := 0.35
## La segunda mano se suma al final del gesto.
const SUPPORT_FROM := 0.85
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


func _rod_position(offset: Vector3, yaw: float, pitch: float, roll := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, roll), offset)


## Si la vara ya estaba visible, el siguiente gesto parte de su posición actual.
func begin_swing(kind: int, _cut: int) -> void:
	_use_swing_from = gripping() and kind in [Catalog.Kind.BATON, Catalog.Kind.STAFF]
	if _use_swing_from:
		_swing_from = model.transform
		_swing_from.origin -= chest()


func rod_grip(strike: Strike, sample := -1.0) -> Transform3D:
	var long := weapon == &"staff"
	var idle_breath := sin(Time.get_ticks_msec() * 0.0032) * (1.0 - block)
	var rest := _rod_position(Vector3(side * 0.18, -0.28 + idle_breath * 0.012, -0.28),
		side * (0.64 if long else -0.18), (0.70 if long else 0.94) + idle_breath * 0.022)
	var guard := _rod_position(Vector3(side * 0.24, -0.14, -0.39), side * 1.37, 0.53)
	var grip := rest.interpolate_with(guard, block)
	if strike.is_busy() and strike.kind in [Catalog.Kind.BATON, Catalog.Kind.STAFF]:
		var travel := float(Catalog.travel_sign(strike.cut))
		var p := strike.progress()
		var sweep := 0.0
		var weight := 1.0
		var recover_dip := 0.0
		match strike.phase:
			Strike.Phase.WINDUP:
				if _use_swing_from:
					grip = _swing_from
				weight = smoothstep(0.0, 1.0, p)
			Strike.Phase.ACTIVE:
				sweep = smoothstep(0.0, 0.90, p) if travel != 0.0 else 1.0 - pow(1.0 - p, 1.45)
			Strike.Phase.RECOVER:
				if strike.rebound_from >= 0.0:
					sweep = strike.rebound_sweep()
					weight = 1.0 - smoothstep(0.24, 1.0, p)
				else:
					sweep = 1.0 + 0.07 * sin(minf(p * 1.6, 1.0) * PI)
					weight = 1.0 - smoothstep(0.05, 0.96, p)
					recover_dip = sin(p * PI)
		if sample >= 0.0:
			sweep = sample
			weight = 1.0
			recover_dip = 0.0
		var vertical := float(Catalog.vertical_sign(strike.cut))
		var t := 2.0 * sweep - 1.0
		var lateral := travel * t
		var clamped_sweep := clampf(sweep, 0.0, 1.0)
		var extension := sin(PI * clamped_sweep)
		var forward := 0.265 + extension * (0.052 if long else 0.19)
		var hand := Vector3(side * 0.046 + lateral * (0.08 if long else 0.205),
			-0.12 + vertical * t * 0.22 - recover_dip * 0.06, -forward)
		var pitch := vertical * t * (1.12 if travel == 0.0 else 0.82)
		if vertical == 0.0:
			pitch = -0.16 * t
		if strike.cut == Catalog.Cut.THRUST:
			hand = Vector3(0.12 * side, -0.18 - recover_dip * 0.05, -lerpf(0.05, 0.53, smoothstep(0.0, 0.76, clamped_sweep)))
		if strike.rebound_from >= 0.0 and sample < 0.0:
			var recoil_weight := strike.recoil_weight()
			hand += strike.rebound_normal * 0.10 * recoil_weight
			if strike.cut == Catalog.Cut.THRUST:
				pitch += 0.26 * recoil_weight
		var roll := (travel * 0.34 if travel != 0.0 else side * 0.16) * extension
		var swing := _rod_position(hand, -lateral * 1.19, pitch, roll)
		grip = grip.interpolate_with(swing, weight)
	grip.origin += chest()
	return _body.global_transform * _fit(grip)


## Primero recoger las manos. Si todavía falta espacio, girar la vara hacia
## la tangente de la superficie conservando su largo y los dos agarres.
func _clear_rod(grip: Transform3D) -> Transform3D:
	var normal := rod_plane.normal
	if normal.is_zero_approx():
		return grip
	var axis := -grip.basis.z.normalized()
	var depth := 0.04 - rod_plane.distance_to(grip.origin + axis * model.rod_length)
	if depth <= 0.0:
		return grip
	grip.origin += normal * minf(depth, 0.08)
	if depth > 0.08:
		var tangent := axis.slide(normal)
		if tangent.is_zero_approx():
			tangent = (Vector3.UP if absf(normal.y) < 0.95 else Vector3.FORWARD).slide(normal)
		var dot := clampf((0.04 - rod_plane.distance_to(grip.origin)) / model.rod_length, -1.0, 1.0)
		var goal := normal * dot + tangent.normalized() * sqrt(1.0 - dot * dot)
		grip.basis = Basis(Quaternion(axis, goal)) * grip.basis
	return _fit(grip)


## Una sola mano: la vara corta siempre; la pistola si la otra mano lleva algo.
func _one_handed() -> bool:
	return weapon == &"baton" or (weapon == &"pistol" and not support_free)


func _wrist(main: bool) -> Vector3:
	if weapon == &"pistol" and not main:
		# Agarre a dos manos: la segunda mano envuelve la empuñadura por debajo.
		return Vector3(-side * 0.040, -0.045, 0.070)
	if weapon in [&"pistol", &"rifle"]:
		return Vector3(side * 0.033, -0.008, 0.077) if main else Vector3(-side * 0.017, -0.028, -Model.SUPPORT + 0.068)
	var grip_z := 0.0 if main else -Model.SUPPORT
	return Vector3((side if main else -side) * 0.032, 0.074, grip_z)


## Si se aleja un hombro al correr, acercar el arma completa conserva los
## dos apoyos sin estirar el esqueleto ni dejar la segunda mano en el aire.
func _fit(grip: Transform3D) -> Transform3D:
	var main := 1 if side > 0 else 0
	for i in [main, 1 - main]:
		if i != main and _one_handed():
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
		grip = _clear_rod(_body.global_transform.affine_inverse() * rod_grip(_strike))
	if loose > 0.0:
		var weight := smoothstep(0.0, 1.0, loose)
		model.transform = grip.interpolate_with(_in_hand(), weight)
	else:
		model.transform = grip
	var mount: Variant = mount_of.call(weapon) if draw < 1.0 and mount_of.is_valid() else null
	if mount != null and loose < 1.0:
		_draw_motion(mount, gun)
		return
	if loose >= 1.0:
		# La animación manda sobre los brazos; solo cerrar la mano principal.
		_curl(1 if side > 0 else 0, gun, true)
		return
	var to_rig := _rig.global_transform.affine_inverse() * _body.global_transform
	var frame := to_rig.basis * model.basis
	for i in 2:
		var s := -1 if i == 0 else 1
		var main := s == side
		if not main and (_one_handed() or loose > 0.5):
			continue
		var palm := Vector3(-s, 0, 0) if main or not gun else Vector3.UP
		var fingers := Vector3.FORWARD if gun else Vector3.DOWN
		var wrist := to_rig * (model.transform * _wrist(main))
		var pole := to_rig.basis * Vector3(0.58 * s, -0.95, 0.32)
		ArmIK.solve(_rig, _hands[i], wrist, pole, frame, fingers, palm)
		_curl(i, gun, main)


## Sacar o guardar: la mano principal va al sitio del arma en el cuerpo y la lleva
## hasta el agarre (o al revés). La segunda mano solo se suma al final.
func _draw_motion(mount: Transform3D, gun: bool) -> void:
	var reach := smoothstep(0.0, REACH_PART, draw)
	var carry := smoothstep(REACH_PART, 1.0, draw)
	var grip := model.transform
	var moving := mount.interpolate_with(grip, carry)
	# Un pequeño arco hacia fuera y arriba, para no atravesar el costado.
	var arc := sin(PI * carry)
	moving.origin += Vector3(0.12 * side, 0.08, -0.06) * arc
	model.transform = moving
	var to_rig := _rig.global_transform.affine_inverse() * _body.global_transform
	var frame := to_rig.basis * model.basis
	var fingers := Vector3.FORWARD if gun else Vector3.DOWN
	for i in 2:
		var s := -1 if i == 0 else 1
		var main := s == side
		var weight := reach if main else smoothstep(SUPPORT_FROM, 1.0, draw)
		if weight <= 0.0 or (not main and _one_handed()):
			continue
		var palm := Vector3(-s, 0, 0) if main or not gun else Vector3.UP
		var wrist := to_rig * (model.transform * _wrist(main))
		var pole := to_rig.basis * Vector3(0.58 * s, -0.95, 0.32)
		_solve_weighted(i, wrist, pole, frame, fingers, palm, weight)
		if weight > 0.5:
			_curl(i, gun, main)


## IK de un brazo mezclada con la animación: con `weight` < 1 el brazo queda entre
## la pose animada y la resuelta, sin saltos al empezar ni al terminar.
func _solve_weighted(i: int, wrist: Vector3, pole: Vector3, frame: Basis, fingers: Vector3, palm: Vector3, weight: float) -> void:
	var hand := _hands[i]
	var elbow := _rig.get_bone_parent(hand)
	var bones := [_rig.get_bone_parent(elbow), elbow, hand]
	var before := []
	for bone in bones:
		before.append(_rig.get_bone_pose_rotation(bone))
	ArmIK.solve(_rig, hand, wrist, pole, frame, fingers, palm)
	if weight >= 1.0:
		return
	for j in bones.size():
		var after := _rig.get_bone_pose_rotation(bones[j])
		_rig.set_bone_pose_rotation(bones[j], (before[j] as Quaternion).slerp(after, weight))


func _curl(i: int, gun: bool, main: bool) -> void:
	for j in _fingers[i].size():
		var bone: int = _fingers[i][j]
		var curl: float = [0.18, 1.14, 0.88][j % 3]
		if gun and main and j < 3:
			curl *= 0.42
		var rest := _rig.get_bone_rest(bone).basis.get_rotation_quaternion()
		_rig.set_bone_pose_rotation(bone, rest * Quaternion(Vector3.RIGHT, curl))
