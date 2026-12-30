extends SkeletonModifier3D
## Colgado de una mano: el cuerpo pende del hombro que sujeta, gire hacia donde gire, y
## esa mano se queda plantada en el borde. El otro brazo lo coloca weapon_pose.gd.

const ArmIK := preload("res://scripts/player/animation/arm_ik.gd")
const LedgeGun := preload("res://scripts/player/ledge_gun.gd")
const Ledge := preload("res://scripts/player/ledge_traversal.gd")
const Queries := preload("res://scripts/player/traversal_queries.gd")

## Segundos para pasar de dos manos a una y volver.
const BLEND_TIME := 0.18
## Del punto del borde al hombro: separación de la pared y caída (m), estirado y aupado.
const HANG := Vector2(0.21, 0.49)
## Aupado, el hombro queda algo por encima del borde: si no, el canto corta el tiro.
const PEEK := Vector2(0.27, -0.04)
## Separación lateral de la mano respecto del centro del agarre (m).
const HAND_SIDE := 0.17
## Al desplazarse, la mano cambia de sitio cuando se queda así de atrás (m), en STEP_TIME.
const STEP_AT := 0.14
const STEP_TIME := 0.16

var weight := 0.0
## Cuánto siguen las manos un borde inclinado: la animación lo supone horizontal.
var slope_weight := 0.0
## Punto global donde está plantada la mano.
var hand_point := Vector3.ZERO
var _gun: LedgeGun
var _ledge: Ledge
var _body: CharacterBody3D
var _rig: Skeleton3D
var _side := func() -> int: return 1
var _hips := -1
var _shoulders: Array[int] = []
var _hands: Array[int] = []
var _offset := Vector3.ZERO
var _grip := 0
var _planted := false
var _step_from := Vector3.ZERO
var _step := 1.0


func setup(body: CharacterBody3D, rig: Skeleton3D, gun: LedgeGun, ledge: Ledge, main_side: Callable) -> void:
	_body = body
	_rig = rig
	_gun = gun
	_ledge = ledge
	_side = main_side
	_hips = rig.find_bone("mixamorig_Hips")
	for prefix in ["mixamorig_Left", "mixamorig_Right"]:
		_shoulders.append(rig.find_bone(prefix + "Arm"))
		_hands.append(rig.find_bone(prefix + "Hand"))
	rig.add_child(self)
	# Muerto o inconsciente ya no se sostiene, y al morir nadie más actualiza el agarre.
	body.vitality.state_changed.connect(func(_state: int) -> void:
		if not body.vitality.is_conscious():
			gun.update(0.0, false)
			weight = 0.0)


func _process_modification_with_delta(delta: float) -> void:
	_follow_slope(delta)
	weight = move_toward(weight, 1.0 if _gun.active else 0.0, delta / BLEND_TIME)
	if weight <= 0.0:
		_planted = false
		return
	var eased := smoothstep(0.0, 1.0, weight)
	var normal := _ledge._ledge_normal
	var target := hand_point
	if _gun.active:
		var side: int = _side.call()
		_grip = 0 if side > 0 else 1
		var along := Vector3.UP.cross(normal) * -float(side)
		target = _ledge._ledge_edge + along * HAND_SIDE
		target.y += Queries.rise(_ledge._ledge_slope, along * HAND_SIDE)
		var reach := HANG.lerp(PEEK, smoothstep(0.0, 1.0, _gun.peek))
		var wanted := target + normal * reach.x + Vector3.DOWN * reach.y
		var shoulder := _rig.to_global(_rig.get_bone_global_pose(_shoulders[_grip]).origin)
		_offset = _body.global_basis.inverse() * (wanted - shoulder)
		_move_hand(target, delta)
	# Soltando, el desplazamiento acompaña al cuerpo mientras se deshace.
	var hips := _rig.get_bone_global_pose(_hips)
	hips.origin += _rig.global_basis.inverse() * (_body.global_basis * _offset) * eased
	_rig.set_bone_global_pose(_hips, hips)
	if not _gun.active:
		return
	var to_rig := _rig.global_transform.affine_inverse()
	var lift := Vector3.UP * (0.035 + 0.07 * sin(PI * minf(_step, 1.0)))
	var goal := to_rig * (hand_point - normal * 0.02 + lift)
	var along := (target - _ledge._ledge_edge).normalized()
	var pole := to_rig.basis * (normal * 0.55 + along * 0.8 + Vector3.DOWN * 0.45)
	var elbow := _rig.get_bone_parent(_hands[_grip])
	var bones := [_rig.get_bone_parent(elbow), elbow, _hands[_grip]]
	var before := []
	for bone in bones:
		before.append(_rig.get_bone_pose_rotation(bone))
	ArmIK.solve(_rig, _hands[_grip], goal, pole, to_rig.basis.orthonormalized(), -normal, Vector3.DOWN)
	for i in bones.size():
		var after := _rig.get_bone_pose_rotation(bones[i])
		_rig.set_bone_pose_rotation(bones[i], (before[i] as Quaternion).slerp(after, eased))


## Cada mano sube o baja hasta el borde de la rampa, sin cambiar su giro.
func _follow_slope(delta: float) -> void:
	var holding := _ledge.is_ledge_hanging and not _ledge.is_ledge_climbing and _ledge._ledge_slope.y < 0.999
	slope_weight = move_toward(slope_weight, 1.0 if holding else 0.0, delta / BLEND_TIME)
	var amount := smoothstep(0.0, 1.0, slope_weight) * (1.0 - smoothstep(0.0, 1.0, weight))
	if amount <= 0.0:
		return
	var along := Vector3.UP.cross(_ledge._ledge_normal)
	var wrists := _hands.map(func(hand: int) -> Transform3D: return _rig.get_bone_global_pose(hand))
	# El cuerpo sube con la mano alta, que ya tenía el brazo estirado.
	var raise := absf(Queries.rise(_ledge._ledge_slope, along * HAND_SIDE)) * amount
	var hips := _rig.get_bone_global_pose(_hips)
	hips.origin += _rig.global_basis.inverse() * (Vector3.UP * raise)
	_rig.set_bone_global_pose(_hips, hips)
	for i in _hands.size():
		var hand := _hands[i]
		var elbow := _rig.get_bone_parent(hand)
		var wrist: Transform3D = wrists[i]
		var side := along * along.dot(_rig.to_global(wrist.origin) - _ledge._ledge_edge)
		var lift := Vector3.UP * Queries.rise(_ledge._ledge_slope, side) * amount
		var goal := wrist.origin + _rig.global_basis.inverse() * lift
		var shoulder := _rig.get_bone_global_pose(_rig.get_bone_parent(elbow)).origin
		var pole := _rig.get_bone_global_pose(elbow).origin - shoulder.lerp(wrist.origin, 0.5)
		ArmIK.solve(_rig, hand, goal, pole, Basis.IDENTITY, wrist.basis.y, wrist.basis.z)


func _move_hand(target: Vector3, delta: float) -> void:
	if not _planted or hand_point.distance_to(target) > 0.6:
		_planted = true
		_step = 1.0
		hand_point = target
		return
	if _step >= 1.0:
		if hand_point.distance_to(target) < STEP_AT:
			return
		_step = 0.0
		_step_from = hand_point
	_step = minf(1.0, _step + delta / STEP_TIME)
	hand_point = _step_from.lerp(target, smoothstep(0.0, 1.0, _step))
