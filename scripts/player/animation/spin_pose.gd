extends SkeletonModifier3D
## La vuelta entera de un golpe: gira el cuerpo ya posado, y el arma con él, sin mover la
## cámara ni el rumbo. Todas las demás poses se calculan mirando al frente; esta va
## después de ellas. El ángulo sale del propio golpe, así que coincide con los impactos.
## Con un arma larga, además, recoge las piernas sobre el pie que hace de eje.

const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")

## Rapidez (rad/s) con la que se deshace un giro cortado a medias.
const SETTLE_RATE := 18.0

var _body: CharacterBody3D
var _rig: Skeleton3D
var _melee: RefCounted
var _limbs: SkeletonModifier3D
## () -> Array[Node3D]: lo que va en las manos y cuelga del cuerpo, no de los huesos.
var _held: Callable
var _angle := 0.0
var _hips := -1
var _legs: Array = []


func setup(body: CharacterBody3D, rig: Skeleton3D, melee: RefCounted, limbs: SkeletonModifier3D, held: Callable) -> void:
	_body = body
	_rig = rig
	_melee = melee
	_limbs = limbs
	_held = held
	_hips = rig.find_bone("mixamorig_Hips")
	for side in ["Left", "Right"]:
		_legs.append([rig.find_bone("mixamorig_" + side + "UpLeg"), rig.find_bone("mixamorig_" + side + "Leg"),
			rig.find_bone("mixamorig_" + side + "Foot")])
	rig.add_child(self)


func _process_modification_with_delta(delta: float) -> void:
	if _body == null or _rig == null or _hips < 0:
		return
	var strike = _melee.shown
	var spinning: bool = strike.is_busy() and strike.tech.spin
	if spinning:
		_angle = strike.spin_angle()
	else:
		_angle = move_toward(wrapf(_angle, -PI, PI), 0.0, SETTLE_RATE * delta)
	# Una vuelta completa deja todo como estaba.
	if absf(wrapf(_angle, -PI, PI)) < 0.001 and not spinning:
		return
	if spinning and strike.kind == Catalog.Kind.STAFF and _body.is_on_floor():
		_pivot(strike)
	var up := _body.global_basis.y.normalized()
	var turn := Basis(up, _angle)
	var around := Transform3D(turn, _body.global_position - turn * _body.global_position)
	var rig_xf := _rig.global_transform
	_rig.set_bone_global_pose(_hips, rig_xf.affine_inverse() * around * rig_xf * _rig.get_bone_global_pose(_hips))
	var local := Transform3D(Basis(Vector3.UP, _angle), Vector3.ZERO)
	for item: Node3D in _held.call():
		if item != null and item.visible:
			item.transform = local * item.transform


## El pie del lado hacia el que se gira hace de eje, casi bajo el cuerpo; el otro lo
## rodea levantado. Se calcula antes de girar, en los ejes del personaje.
func _pivot(strike: RefCounted) -> void:
	var turned := absf(_angle) / TAU
	var weight := smoothstep(0.02, 0.16, turned) * (1.0 - smoothstep(0.82, 1.0, turned))
	if weight <= 0.001:
		return
	var travel := float(Catalog.travel_sign(strike.cut))
	var unit := _body.global_basis.y.length()
	var rig_xf := _rig.global_transform
	var to_rig := rig_xf.affine_inverse()
	var feet: Array[Basis] = []
	for leg: Array in _legs:
		feet.append(_rig.get_bone_global_pose(leg[2]).basis)
	var hips := rig_xf * _rig.get_bone_global_pose(_hips)
	hips.origin += Vector3.DOWN * 0.09 * unit * weight
	_rig.set_bone_global_pose(_hips, to_rig * hips)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var pivots := side == travel
		# +x a la derecha, -z al frente.
		var goal := Vector3(side * 0.09, 0.09, 0.02) if pivots \
			else Vector3(side * 0.27, 0.11 + 0.11 * sin(PI * turned), 0.16)
		var pole := to_rig.basis * (-_body.global_basis.z + _body.global_basis.x * side * 0.35)
		_limbs.solve(_legs[i], to_rig * _body.to_global(goal), pole.normalized(), weight)
		var foot := _rig.get_bone_global_pose(_legs[i][2])
		foot.basis = feet[i]
		_rig.set_bone_global_pose(_legs[i][2], foot)
