extends SkeletonModifier3D
## Pose procedural de la postura rota, sobre los pasos de la marcha. Primero el golpe
## la abre: el torso cede hacia donde empujan y los brazos salen despedidos. Después el
## cuerpo se desploma sobre sí mismo, jadea con las rodillas flojas y los brazos
## colgando (la mano libre se apoya en el muslo), y se endereza a medida que la postura
## vuelve. Con la mente en blanco solo se queda lacio.
## Va después del tropiezo y antes de armas y equipo: el arma suelta sigue a la mano.

const ArmIK = preload("res://scripts/player/animation/arm_ik.gd")
const PosturePool = preload("res://scripts/stats/posture_pool.gd")

## Tiempo de entrada, y de salida al recomponerse (s).
const ENTER_TIME := 0.06
const EXIT_TIME := 0.32
## La apertura: cuánto tarda en llegar, desde cuándo cede y cuándo termina (s).
const BURST_IN := 0.09
const BURST_HOLD := 0.24
const BURST_END := 0.62
## Cuánto cede el torso al abrirse y cuánto se encorva después (rad, todo el torso).
const FLING := 0.55
const SLUMP := 0.62
## La cabeza cuelga (rad).
const HANG := 0.42
const HEAD_SNAP := 0.35
## Vaivén y jadeo del torso (rad) y su ritmo (rad/s).
const SWAY := 0.08
const SWAY_RATE := 2.6
const BREATH := 0.05
const BREATH_RATE := 8.0
## Cuánto baja la cadera al desplomarse (m); la IK de pies dobla las rodillas.
const DIP := 0.19
## Parte del desplome que conserva la mente en blanco.
const BLANK := 0.35
## Parte del desplome que ya se deshizo cuando la postura está por volver.
const REGAIN := 0.45

var weight := 0.0
## Puede verse: en pie, en el suelo y sin otra maniobra que mande sobre el cuerpo.
var allowed := true
## Hacia dónde empujó el golpe que la rompió (mundo).
var toward := Vector3.ZERO
## Truco mental: sin golpe que la abra.
var blank := false
## Manos que no llevan nada: 0 = izquierda, 1 = derecha.
var free: Array[bool] = [true, true]
## Cuánto cae la punta de lo que lleva cada mano (rad); 0 con la mano vacía.
var droop: Array[float] = [0.0, 0.0]
## Peso del tropiezo, que ya inclina el torso por su cuenta.
var stumbling := 0.0
var elapsed := 0.0
## Peso de cada fase.
var burst := 0.0
var slump := 0.0
var _rest: Array[float] = [0.0, 0.0]
var _posture: PosturePool
var _body: CharacterBody3D
var _rig: Skeleton3D
var _spine: Array[int] = []
var _neck := -1
var _hands: Array[int] = []
var _thighs: Array[int] = []
var _knees: Array[int] = []


func setup(body: CharacterBody3D, rig: Skeleton3D, posture: PosturePool) -> void:
	_body = body
	_rig = rig
	_posture = posture
	name = "GuardBreakPose"
	for bone in ["Spine", "Spine1", "Spine2"]:
		var index := rig.find_bone("mixamorig_" + bone)
		if index >= 0:
			_spine.append(index)
	_neck = rig.find_bone("mixamorig_Neck")
	for side in ["Left", "Right"]:
		_hands.append(rig.find_bone("mixamorig_" + side + "Hand"))
		_thighs.append(rig.find_bone("mixamorig_" + side + "UpLeg"))
		_knees.append(rig.find_bone("mixamorig_" + side + "Leg"))
	posture.posture_broken.connect(func() -> void: elapsed = 0.0)
	rig.add_child(self)


func reset_pose() -> void:
	weight = 0.0
	burst = 0.0
	slump = 0.0
	_rest = [0.0, 0.0]


## Parte del torso que manda esta pose y no el tropiezo.
func torso_share() -> float:
	return slump * weight


## Cuánto baja la cadera este cuadro.
func crouch_dip() -> float:
	return DIP * weight * (slump + burst * 0.35) * (0.3 if blank else 1.0)


func _process_modification_with_delta(delta: float) -> void:
	if _posture == null:
		return
	var broken := allowed and _posture.is_broken
	weight = move_toward(weight, 1.0 if broken else 0.0, delta / (ENTER_TIME if broken else EXIT_TIME))
	if weight <= 0.0:
		_rest = [0.0, 0.0]
		return
	elapsed += delta
	burst = 0.0 if blank else smoothstep(0.0, BURST_IN, elapsed) * (1.0 - smoothstep(BURST_HOLD, BURST_END, elapsed))
	slump = smoothstep(0.0 if blank else BURST_HOLD, BURST_END, elapsed)
	var regained := clampf(_posture.ratio() / maxf(_posture.recover_ratio, 0.01), 0.0, 1.0)
	slump *= 1.0 - REGAIN * smoothstep(0.3, 1.0, regained)
	if blank:
		slump *= BLANK
	var to_rig := _rig.global_transform.affine_inverse()
	var basis := _body.global_basis.orthonormalized()
	_bend_torso(to_rig.basis, basis)
	for i in _hands.size():
		if _hands[i] >= 0:
			_pose_arm(i, delta, to_rig, basis)


func _bend_torso(to_rig: Basis, basis: Basis) -> void:
	var count := maxf(_spine.size(), 1.0)
	var push := toward.slide(basis.y)
	push = basis.z if push.length_squared() < 0.01 else push.normalized()
	var fling_axis := (to_rig * basis.y.cross(push)).normalized()
	var right := (to_rig * basis.x).normalized()
	var front := (to_rig * basis.z).normalized()
	# El tropiezo ya vence el torso: no sumar dos veces lo mismo.
	var share := 1.0 - 0.6 * stumbling
	var fling := FLING * burst * share * weight / count
	var breath := BREATH * sin(elapsed * BREATH_RATE) * (0.0 if blank else 1.0)
	var hunch := (SLUMP + breath) * slump * weight / count
	var roll := SWAY * sin(elapsed * SWAY_RATE) * slump * weight / count
	for bone in _spine:
		_turn(bone, Basis(front, roll) * Basis(right, -hunch) * Basis(fling_axis, fling))
	if _neck >= 0:
		# Latigazo con el golpe; después la cabeza cuelga y se bambolea.
		var hang := HANG * slump * (1.0 if not blank else 0.8)
		_turn(_neck, Basis(front, roll * count * 1.4) * Basis(right, -hang * weight)
			* Basis(fling_axis, HEAD_SNAP * burst * weight))


func _pose_arm(i: int, delta: float, to_rig: Transform3D, basis: Basis) -> void:
	var s := _body.global_basis.y.length()
	var side := -1.0 if i == 0 else 1.0
	var hand := _hands[i]
	var elbow := _rig.get_bone_parent(hand)
	var bones := [_rig.get_bone_parent(elbow), elbow, hand]
	var shoulder := _rig.to_global(_rig.get_bone_global_pose(bones[0]).origin)
	var forward := -basis.z
	var up := Vector3.UP
	var push := toward.slide(basis.y)
	push = basis.z if push.length_squared() < 0.01 else push.normalized()
	# Abiertos: salen hacia fuera, a destiempo, y se quedan atrás respecto del torso.
	var late := smoothstep(0.02 + 0.05 * i, 0.2 + 0.05 * i, elapsed)
	var thrown := shoulder + (basis.x * side * 0.46 - push * 0.16 + up * lerpf(-0.12, 0.16 + 0.08 * side, late)) * s
	# Colgando: el peso del brazo cae a plomo desde el hombro encorvado.
	var swing := sin(elapsed * SWAY_RATE + i * 1.3) * 0.05
	var joint := _rig.to_global(_rig.get_bone_global_pose(elbow).origin)
	var length := shoulder.distance_to(joint) + joint.distance_to(_rig.to_global(_rig.get_bone_global_pose(hand).origin))
	var hung := shoulder + (-up + forward * (0.10 + swing) + basis.x * side * (0.16 + swing * 0.4)).normalized() * length * 0.97
	# Lo que empuña apunta al frente con el brazo a plomo: la muñeca floja deja caer la punta.
	var fingers := (-up).rotated(basis.x, -droop[i]) if droop[i] > 0.0 else (forward * 0.12 - up).normalized()
	var palm := -basis.x * side
	# La mano libre se apoya en el muslo, encima de la rodilla.
	_rest[i] = move_toward(_rest[i], 1.0 if free[i] and not blank and elapsed > BURST_HOLD else 0.0, delta / 0.3)
	var thigh := _rig.to_global(_rig.get_bone_global_pose(_thighs[i]).origin)
	var knee := _rig.to_global(_rig.get_bone_global_pose(_knees[i]).origin)
	var along := thigh.direction_to(knee)
	var top := forward.slide(along).normalized()
	var planted := thigh.lerp(knee, 0.72) + top * 0.11 * s
	var planting := smoothstep(0.0, 1.0, _rest[i])
	var goal := hung.lerp(planted, planting)
	fingers = fingers.slerp((along * 0.7 - basis.x * side * 0.35 + forward * 0.2).normalized(), planting)
	palm = palm.slerp(-top, planting).normalized()
	var fall := smoothstep(BURST_HOLD, BURST_END, elapsed) if not blank else 1.0
	goal = thrown.lerp(goal, fall)
	fingers = (basis.x * side + up * 0.3 - push * 0.3).normalized().slerp(fingers, fall)
	palm = forward.slerp(palm, fall)
	var before := []
	for bone in bones:
		before.append(_rig.get_bone_pose_rotation(bone))
	var pole := to_rig.basis * (basis.x * side * lerpf(0.4, 0.8, planting) - forward * 0.8 - up * 0.3)
	ArmIK.solve(_rig, hand, to_rig * goal, pole, to_rig.basis, fingers.normalized(), palm.normalized())
	var blend := weight * maxf(burst, smoothstep(0.0, 0.2, elapsed))
	for j in bones.size():
		var after := _rig.get_bone_pose_rotation(bones[j])
		_rig.set_bone_pose_rotation(bones[j], (before[j] as Quaternion).slerp(after, blend))


## Girar un hueso sobre un eje dado en el espacio del rig, sin mover su origen.
func _turn(bone: int, rotation: Basis) -> void:
	var pose := _rig.get_bone_global_pose(bone)
	pose.basis = rotation * pose.basis
	_rig.set_bone_global_pose(bone, pose)
