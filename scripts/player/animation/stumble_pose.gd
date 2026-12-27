extends SkeletonModifier3D
## Pose procedural del desequilibrio sobre los pasos de la marcha: el torso se va
## hacia donde empujan y los brazos manotean; si hay una pared a mano, la palma
## se apoya en ella. Al tropezar, además, el pie enganchado se queda atrás.
## Va después de la IK de pies y antes de armas y equipo, que así siguen al torso
## (un brazo armado manda sobre el manoteo).

const ArmIK = preload("res://scripts/player/animation/arm_ik.gd")
const Stumble = preload("res://scripts/player/stumble.gd")

## Tiempo de entrada y de salida si se corta el desequilibrio (s).
const BLEND_TIME := 0.08
## Tiempo en llevar la mano a la pared o retirarla (s).
const BRACE_TIME := 0.16
## Inclinación máxima del torso, repartida entre las vértebras (rad).
const LEAN := 0.85
const WOBBLE := 0.14
## Con un golpe el cuerpo además se encorva (rad) y flexiona las rodillas (m).
const HUNCH := 0.55
const DIP := 0.24
## Cuánto se dobla la rodilla de la pierna enganchada (rad) y durante cuánto (s).
const TRAIL_BEND := 1.1
const TRAIL_TIME := 0.32
## Alcance de la mano: altura del sondeo y distancia desde el eje del cuerpo (m).
const BRACE_HEIGHT := 1.3
const BRACE_REACH := 0.9
## Distancia máxima del hombro al apoyo para que el brazo llegue (m).
const ARM_REACH := 0.72

## Parte del torso que ya lleva otra pose (la postura rota): aquí no se inclina.
var yielded := 0.0
var weight := 0.0
## Peso del apoyo de cada mano: 0 = izquierda, 1 = derecha.
var brace: Array[float] = [0.0, 0.0]
var _brace_point: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _brace_normal: Array[Vector3] = [Vector3.UP, Vector3.UP]
var _bracing: Array[bool] = [false, false]
var _toward := Vector3.ZERO
var _stumble: Stumble
var _body: CharacterBody3D
var _rig: Skeleton3D
var _spine: Array[int] = []
var _neck := -1
var _hands: Array[int] = []
var _knees: Array[int] = []
var _feet: Array[int] = []
var _trailing := -1


func setup(body: CharacterBody3D, rig: Skeleton3D, stumble: Stumble) -> void:
	_body = body
	_rig = rig
	_stumble = stumble
	name = "StumblePose"
	for bone in ["Spine", "Spine1", "Spine2"]:
		var index := rig.find_bone("mixamorig_" + bone)
		if index >= 0:
			_spine.append(index)
	_neck = rig.find_bone("mixamorig_Neck")
	for side in ["Left", "Right"]:
		_hands.append(rig.find_bone("mixamorig_" + side + "Hand"))
		_knees.append(rig.find_bone("mixamorig_" + side + "Leg"))
		_feet.append(rig.find_bone("mixamorig_" + side + "Foot"))
	rig.add_child(self)


func reset_pose() -> void:
	weight = 0.0
	yielded = 0.0
	brace = [0.0, 0.0]
	_bracing = [false, false]
	_trailing = -1


## Cuánto baja la cadera este cuadro; la IK de pies dobla las rodillas.
func crouch_dip() -> float:
	if _stumble == null:
		return 0.0
	return DIP * weight * lerpf(0.5, 1.0, _stumble.severity) * (0.4 if _stumble.kind == Stumble.Kind.TRIP else 1.0)


## Una vez por paso de física: busca dónde apoyar cada mano. Una pared que se
## mueve se ataja siempre; una quieta, solo estando desequilibrado.
func probe(enabled: bool, unsteady: bool) -> void:
	_bracing = [false, false]
	if not enabled:
		return
	var s := _body.global_basis.y.length()
	var space := _body.get_world_3d().direct_space_state
	var basis := _body.global_basis.orthonormalized()
	var from := _body.global_position + Vector3.UP * BRACE_HEIGHT * s
	for i in 2:
		var side := basis.x * (-1.0 if i == 0 else 1.0)
		var rays: Array[Vector3] = [side, (side - basis.z).normalized()]
		if unsteady:
			# Contra lo que se viene de frente, cada mano por su lado.
			rays.append((side * 0.4 - basis.z).normalized())
		var closest := INF
		for ray in rays:
			var query := PhysicsRayQueryParameters3D.create(from, from + ray * BRACE_REACH * s, 1, [_body.get_rid()])
			var hit := space.intersect_ray(query)
			if hit.is_empty() or hit.collider is CharacterBody3D or hit.collider is RigidBody3D:
				continue
			if not (unsteady or hit.collider is AnimatableBody3D) or absf(hit.normal.y) > 0.5:
				continue
			var distance := from.distance_to(hit.position)
			if distance < closest:
				closest = distance
				_brace_point[i] = hit.position + hit.normal * 0.05 * s
				_brace_normal[i] = hit.normal
				_bracing[i] = true


## Entrada rápida y recuperación gradual.
func _envelope() -> float:
	if _stumble == null or not _stumble.active:
		return 0.0
	var progress := _stumble.elapsed / _stumble.duration
	return smoothstep(0.0, 0.14, _stumble.elapsed) * (1.0 - smoothstep(0.45, 1.0, progress))


func _process_modification_with_delta(delta: float) -> void:
	weight = move_toward(weight, _envelope(), delta / BLEND_TIME)
	for i in 2:
		brace[i] = move_toward(brace[i], 1.0 if _bracing[i] else 0.0, delta / BRACE_TIME)
	if weight <= 0.0:
		_trailing = -1
		_toward = Vector3.ZERO
		if brace[0] <= 0.0 and brace[1] <= 0.0:
			return
	var to_rig := _rig.global_transform.affine_inverse()
	var basis := _body.global_basis.orthonormalized()
	var time := _stumble.elapsed
	var amount := lerpf(0.55, 1.0, _stumble.severity) * weight

	if weight > 0.0:
		# Un empujón nuevo desde otro lado no voltea el torso de golpe.
		if _toward.is_zero_approx() or _toward.dot(_stumble.direction) < -0.95:
			_toward = _stumble.direction
		else:
			_toward = _toward.slerp(_stumble.direction, 1.0 - exp(-14.0 * delta)).normalized()
		var side_axis := (to_rig.basis * _toward.cross(Vector3.UP)).normalized()
		var front_axis := (to_rig.basis * _toward).normalized()
		if _stumble.kind == Stumble.Kind.TRIP:
			_trail_leg(time, side_axis)

		# Torso: se vence hacia donde va y se balancea mientras lo recupera.
		var bend := amount * (1.0 - yielded)
		var lean := LEAN * bend / maxf(_spine.size(), 1.0)
		if _stumble.kind == Stumble.Kind.RECOIL:
			lean *= 0.6
		var roll := WOBBLE * bend * sin(time * 13.0) / maxf(_spine.size(), 1.0)
		var hunch := 0.0
		if _stumble.kind != Stumble.Kind.TRIP:
			hunch = HUNCH * bend / maxf(_spine.size(), 1.0)
		var right_axis := (to_rig.basis * basis.x).normalized()
		for bone in _spine:
			_turn(bone, Basis(right_axis, -hunch) * Basis(front_axis, roll) * Basis(side_axis, -lean))
		# La cabeza procura quedar nivelada.
		if _neck >= 0:
			_turn(_neck, Basis(right_axis, hunch * _spine.size() * 0.7) * Basis(side_axis, lean * _spine.size() * 0.6))

	var s := _body.global_basis.y.length()
	for i in _hands.size():
		var hand := _hands[i]
		if hand < 0:
			continue
		var side := -1.0 if i == 0 else 1.0
		var elbow := _rig.get_bone_parent(hand)
		var bones := [_rig.get_bone_parent(elbow), elbow, hand]
		var shoulder := _rig.to_global(_rig.get_bone_global_pose(bones[0]).origin)
		var planted: float = brace[i]
		if shoulder.distance_to(_brace_point[i]) > ARM_REACH * s:
			planted = 0.0
		var blend := maxf(amount / maxf(lerpf(0.55, 1.0, _stumble.severity), 0.01), planted)
		if blend <= 0.0:
			continue
		# Molinete: los brazos giran a destiempo, abiertos y hacia donde se va.
		var phase := time * 14.0 + i * PI * 0.8
		var forward := -basis.z
		var reach := forward if _toward.is_zero_approx() else forward.lerp(_toward, 0.4).normalized()
		var goal := shoulder + (reach * (0.22 + 0.16 * sin(phase)) + basis.x * side * 0.34
			+ Vector3.UP * (0.02 + 0.26 * cos(phase))) * s
		var fingers := reach
		var palm := Vector3.DOWN
		if planted > 0.0:
			goal = goal.lerp(_brace_point[i], planted)
			var normal := _brace_normal[i]
			fingers = fingers.slerp((Vector3.UP + forward * 0.6).slide(normal).normalized(), planted)
			palm = palm.slerp(-normal, planted).normalized()
		var before := []
		for bone in bones:
			before.append(_rig.get_bone_pose_rotation(bone))
		var pole := to_rig.basis * (basis.x * side * 0.7 + Vector3.DOWN)
		ArmIK.solve(_rig, hand, to_rig * goal, pole, to_rig.basis, fingers.normalized(), palm)
		for j in bones.size():
			var after := _rig.get_bone_pose_rotation(bones[j])
			_rig.set_bone_pose_rotation(bones[j], (before[j] as Quaternion).slerp(after, blend))


## El pie que iba delante es el que choca: se queda atrás un instante.
func _trail_leg(time: float, side_axis: Vector3) -> void:
	if _trailing < 0:
		var reach: Array[float] = []
		for foot in _feet:
			reach.append(_rig.to_global(_rig.get_bone_global_pose(foot).origin).dot(_stumble.direction))
		_trailing = 0 if reach[0] > reach[1] else 1
	if time >= TRAIL_TIME or _knees[_trailing] < 0:
		return
	_turn(_knees[_trailing], Basis(side_axis, -TRAIL_BEND * sin(PI * time / TRAIL_TIME) * weight))


## Girar un hueso sobre un eje dado en el espacio del rig, sin mover su origen.
func _turn(bone: int, rotation: Basis) -> void:
	var pose := _rig.get_bone_global_pose(bone)
	pose.basis = rotation * pose.basis
	_rig.set_bone_global_pose(bone, pose)
