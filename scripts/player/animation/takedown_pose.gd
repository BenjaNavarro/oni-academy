extends SkeletonModifier3D
## Brazos de los agarres (ver takedown.gd). Por la espalda, quien agarra rodea el cuello con
## un brazo y clava con el otro; el agarrado echa la cabeza atrás y tira de ese brazo. De
## frente, lo toma del pecho (con un arma larga, con ella atravesada), tira y lo lanza.

const ArmIK = preload("res://scripts/player/animation/arm_ik.gd")
const Takedown = preload("res://scripts/player/melee/takedown.gd")
const Melee = preload("res://scripts/player/melee/melee_catalog.gd")

const BLEND_TIME := 0.12
## Lo que se echa atrás la cabeza del agarrado (rad).
const HEAD_BACK := 0.45

var _body: CharacterBody3D
var _rig: Skeleton3D
var _takedown: Takedown
var _weight := 0.0
var _holding := false
var _neck := Vector3.ZERO
## El agarre de frente que se está dibujando, para soltarlo poco a poco al terminar.
var _front := false
var _front_time := 0.0
var _front_caught := false


func setup(body: CharacterBody3D, rig: Skeleton3D, takedown: Takedown) -> void:
	_body = body
	_rig = rig
	_takedown = takedown
	rig.add_child(self)


func _bone(rig: Skeleton3D, bone: String) -> Vector3:
	return _body.to_local(rig.to_global(rig.get_bone_global_pose(rig.find_bone("mixamorig_" + bone)).origin))


func _process_modification_with_delta(delta: float) -> void:
	if _body == null:
		return
	var holds := is_instance_valid(_takedown.victim) or _takedown.killed or _takedown.grabbing
	var held := is_instance_valid(_takedown.holder)
	var pose = _body._weapons.pose
	if _body.is_knocked_down or _body.vitality.is_dead():
		_weight = 0.0
		pose.hold_weight = 0.0
		return
	if holds or held:
		_holding = holds
		_front = _takedown.grabbing
	_weight = move_toward(_weight, 1.0 if holds or held else 0.0, delta / BLEND_TIME)
	if _takedown.grabbing:
		_front_time = _takedown.time
		_front_caught = _takedown.caught
	pose.hold_weight = 0.0
	if _weight <= 0.0:
		return
	if not _holding:
		_held()
	elif _front:
		_grab()
	else:
		_hold()


func _hold() -> void:
	# Muerta la víctima, el brazo se queda donde estaba su cuello.
	if is_instance_valid(_takedown.victim):
		_neck = _bone(_takedown.victim._rig(), "Neck")
	var main: int = _body._weapons.pose.side
	var armed := _takedown.weapon != &"unarmed"
	var stab: int = -main if _takedown.off else main
	var choke := -stab
	var w := smoothstep(0.0, 1.0, _weight)
	# El antebrazo cruza por delante del cuello, con la mano pasada al otro lado.
	_arm(choke, _neck + Vector3(-choke * 0.07, -0.02, -0.10), Vector3(choke * 1.0, -0.5, 0.3),
		Basis(), Vector3(-choke, 0.2, 0.0), Vector3.BACK, w)
	if _takedown.off and _body._weapons.equipped != &"unarmed":
		_body._weapons.pose.model.visible = false
	if not armed:
		# A manos limpias: la otra cierra la llave por detrás de la cabeza.
		_arm(stab, _neck + Vector3(stab * 0.02, 0.09, 0.09), Vector3(stab * 1.0, -0.4, 0.4),
			Basis(), Vector3(-stab, 0.3, -0.3), Vector3.FORWARD, w)
		return
	# Armar el golpe, clavar y sacar.
	var p := clampf(_takedown.time / _takedown.duration, 0.0, 1.0)
	var draw := smoothstep(0.0, Takedown.KILL_AT - 0.2, p)
	var thrust := smoothstep(Takedown.KILL_AT - 0.14, Takedown.KILL_AT, p) \
		* (1.0 - 0.7 * smoothstep(Takedown.KILL_AT + 0.12, 1.0, p))
	var at := _neck + Vector3(stab * lerpf(0.22, 0.38, draw), -0.04, 0.02)
	at = at.lerp(_neck + Vector3(stab * 0.13, -0.03, -0.02), thrust)
	var grip := Transform3D(Basis.looking_at(Vector3(-stab, 0.05, -0.15).normalized(), Vector3.UP), at)
	var pose = _body._weapons.pose
	var hold := Transform3D.IDENTITY
	if _takedown.off and pose.off_reversed:
		# Con la daga invertida apuñala de arriba abajo, desde el hombro.
		grip = Transform3D(Basis.looking_at(Vector3(-stab * 0.55, -0.80, -0.12).normalized(), Vector3(stab, 0.2, 0.6)),
			at + Vector3(0.0, lerpf(0.26, 0.17, thrust), 0.0))
		hold = pose.REVERSED
	var offset: Vector3
	var model: Node3D
	if _takedown.off:
		offset = Vector3(-stab * pose.GRIP_OFFSET.x, pose.GRIP_OFFSET.y, 0.0)
		model = _body._off_hand_pose.model
	else:
		offset = pose._wrist(true)
		model = pose.model
		model.transform = model.transform.interpolate_with(grip, w)
	var held := grip * hold
	_arm(stab, held * offset, Vector3(stab * 1.0, -0.6 if hold == Transform3D.IDENTITY else 0.3, 0.5), held.basis, Vector3.DOWN, Vector3(-stab, 0, 0), w, held)
	if _takedown.off:
		model.global_transform = model.global_transform.interpolate_with(_body.global_transform * grip, w)
	elif w >= 1.0:
		model.transform = grip


## Agarre de frente: alargar las manos, tirar hacia sí cargando el cuerpo hacia el lado al
## que va y soltarlo hacia allí.
func _grab() -> void:
	var w := smoothstep(0.0, 1.0, _weight)
	var time := _front_time
	var reach := smoothstep(0.0, Takedown.GRAB_CATCH, time)
	var caught := _front_caught
	var pull := smoothstep(Takedown.GRAB_CATCH, Takedown.GRAB_THROW - 0.12, time) if caught else 0.0
	var toss := smoothstep(Takedown.GRAB_THROW - 0.12, Takedown.GRAB_THROW + 0.08, time) if caught else 0.0
	var way := _takedown.way
	# Giro y vaivén del tronco: se carga hacia atrás al tirar y se vuelca al lanzar.
	var over := smoothstep(0.3, 1.0, way.z)
	var yaw: float = -atan2(way.x, maxf(-way.z, 0.35)) if over < 0.5 else 1.25 * _body._weapons.pose.side
	_bend(yaw * (0.45 * pull + 0.45 * toss) * w, (0.12 * pull - lerpf(0.42, -0.34, over) * toss - 0.10 * reach * (1.0 - pull)) * w)
	var chest: Vector3 = _body._weapons.pose.chest()
	var target := Vector3(0.0, chest.y - 0.02, -0.56)
	if is_instance_valid(_takedown.victim):
		target = _bone(_takedown.victim._rig(), "Neck") + Vector3(0.0, -0.14, 0.12)
	var drawn := target.lerp(chest + Vector3(way.x * 0.16, -0.08, -0.32), pull)
	var release := chest + Vector3(way.x * 0.46, lerpf(-0.34, 0.34, over), way.z * 0.34 - 0.20 * (1.0 - over))
	var at := drawn.lerp(release, toss)
	var main: int = _body._weapons.pose.side
	var pose = _body._weapons.pose
	if Melee.is_long(_takedown.weapon):
		# El arma atravesada ante su pecho; la punta baja hacia el lado del lanzamiento.
		var hands: float = pose.half_sword()
		var along := Vector3(-main, 0.06 - 0.55 * toss, -0.2 * toss).normalized()
		along = Basis(Vector3.UP, yaw * 0.7 * toss) * along
		var middle := chest.lerp(at, reach) - chest
		pose.hold_grip = pose._between(middle - along * hands * 0.5, middle + along * hands * 0.5)
		pose.hold_weight = w * reach
		return
	var both: bool = _takedown.weapon == &"unarmed" and _body._off_hand.hand_free
	var free: int = -main if _body._off_hand.hand_free else main
	for side: int in [-1, 1]:
		if not both and side != free:
			continue
		var rest := chest + Vector3(side * 0.20, -0.14, -0.26)
		var wrist := rest.lerp(at + Vector3(side * 0.11, 0.0, 0.0), reach)
		_arm(side, wrist, Vector3(side * 0.9, -0.75, 0.3), Basis(), Vector3(-side * 0.25, 0.35, -1.0), Vector3(-side, 0.0, -0.15), w)


## Gira e inclina el tronco (ejes del personaje): `lean` positivo, hacia atrás.
func _bend(yaw: float, lean: float) -> void:
	var to_rig := _rig.global_basis.orthonormalized().inverse()
	var up := (to_rig * Vector3.UP).normalized()
	var right := (to_rig * _body.global_basis.x).normalized()
	for bone_name in ["mixamorig_Spine", "mixamorig_Spine1", "mixamorig_Spine2"]:
		var bone := _rig.find_bone(bone_name)
		var pose := _rig.get_bone_global_pose(bone)
		pose.basis = Basis(up, yaw / 3.0) * Basis(right, lean / 3.0) * pose.basis
		_rig.set_bone_global_pose(bone, pose)


## Las dos manos al brazo que le aprieta el cuello, con la cabeza echada atrás.
func _held() -> void:
	var w := smoothstep(0.0, 1.0, _weight)
	var head := HEAD_BACK
	var holder: CharacterBody3D = _takedown.holder
	if is_instance_valid(holder) and holder._takedown.grabbing:
		# De frente: se le desequilibra hacia donde lo van a lanzar.
		var pull := smoothstep(Takedown.GRAB_CATCH, Takedown.GRAB_THROW, holder._takedown.time)
		var push: Vector3 = _body.global_basis.orthonormalized().inverse() * holder.global_basis.orthonormalized() * holder._takedown.way
		_bend(-push.x * 0.30 * pull * w, (0.10 + 0.40 * push.z) * pull * w)
		head = 0.18
	var neck := _bone(_rig, "Neck")
	for side in [-1, 1]:
		_arm(side, neck + Vector3(side * 0.09, -0.04, -0.14), Vector3(side * 0.8, -1.0, -0.2),
			Basis(), Vector3(-side, 0.4, 0.2), Vector3.BACK, w)
	for bone_name in ["mixamorig_Neck", "mixamorig_Head"]:
		var bone := _rig.find_bone(bone_name)
		_rig.set_bone_pose_rotation(bone, _rig.get_bone_pose_rotation(bone) * Quaternion(Vector3.RIGHT, -head * 0.5 * w))
	# Sus armas no siguen a las manos: no se dibujan mientras está sujeto.
	_body._weapons.pose.model.visible = false
	_body._off_hand_pose.model.visible = false


## `side`: -1 brazo izquierdo, +1 derecho. Todo en ejes del personaje. Con `grip` (el
## arma que empuña) la mano gira alrededor del mango para no doblar la muñeca.
func _arm(side: int, wrist: Vector3, pole: Vector3, frame: Basis, fingers: Vector3, palm: Vector3, w: float, grip: Variant = null) -> void:
	var hand := _rig.find_bone("mixamorig_LeftHand" if side < 0 else "mixamorig_RightHand")
	var elbow := _rig.get_bone_parent(hand)
	var bones := [_rig.get_bone_parent(elbow), elbow, hand]
	var before := []
	for bone in bones:
		before.append(_rig.get_bone_pose_rotation(bone))
	var to_rig := _rig.global_transform.affine_inverse() * _body.global_transform
	var goal := to_rig * wrist
	var bend := to_rig.basis * pole
	var axes := to_rig.basis.orthonormalized() * frame
	if grip == null:
		ArmIK.solve(_rig, hand, goal, bend, axes, fingers.normalized(), palm)
	else:
		var handle: Transform3D = to_rig * (grip as Transform3D)
		ArmIK.solve_grip(_rig, hand, goal, bend, axes, fingers.normalized(), palm, handle.origin, -handle.basis.z, to_rig.basis, side)
	if w >= 1.0:
		return
	for i in bones.size():
		var after := _rig.get_bone_pose_rotation(bones[i])
		_rig.set_bone_pose_rotation(bones[i], (before[i] as Quaternion).slerp(after, w))
