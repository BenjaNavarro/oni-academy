extends SkeletonModifier3D
## Colgado del gancho: el cuerpo se inclina con la cuerda alrededor de las manos, que la
## sujetan una sobre otra. También dibuja la cuerda y el gancho.

const ArmIK = preload("res://scripts/player/animation/arm_ik.gd")
const SwingHook = preload("res://scripts/player/swing_hook.gd")

const BLEND_TIME := 0.14
## Parte de la inclinación de la cuerda que sigue el cuerpo, y su tope (rad).
const TILT := 0.85
const MAX_TILT := 1.0
## Separación entre las dos manos (m).
const HAND_GAP := 0.17
## Parte de la distancia que el pecho se acerca a la vertical de las manos.
const UNDER := 0.75
const ROPE_RADIUS := 0.014
const ROPE_SIDES := 6
const ROPE_SEGMENTS := 18
const ROPE_COLOR := Color("e8dcc0")
const STEEL := Color("9fb0bd")

var weight := 0.0
## Brazo secundario en alto: apunta con el gancho en la mano o sostiene la cuerda.
var aim := 0.0
var _body: CharacterBody3D
var _rig: Skeleton3D
var _hook: SwingHook
var _hips := -1
var _hands: Array[int] = []
var _shoulders: Array[int] = []
var _tilt := Quaternion.IDENTITY
var _rope: MeshInstance3D
var _mesh := ImmediateMesh.new()
var _claw: Node3D
var _latched_for := 0.0


func setup(body: CharacterBody3D, rig: Skeleton3D, hook: SwingHook) -> void:
	_body = body
	_rig = rig
	_hook = hook
	name = "HookPose"
	_hips = rig.find_bone("mixamorig_Hips")
	for side in ["Left", "Right"]:
		_hands.append(rig.find_bone("mixamorig_" + side + "Hand"))
		_shoulders.append(rig.find_bone("mixamorig_" + side + "Arm"))
	rig.add_child(self)
	_rope = MeshInstance3D.new()
	_rope.mesh = _mesh
	_rope.top_level = true
	_rope.visible = false
	var fiber := StandardMaterial3D.new()
	fiber.albedo_color = ROPE_COLOR
	fiber.roughness = 0.9
	_rope.material_override = fiber
	add_child(_rope)
	_claw = _build_claw()
	add_child(_claw)


func _build_claw() -> Node3D:
	var claw := Node3D.new()
	claw.top_level = true
	claw.visible = false
	var steel := StandardMaterial3D.new()
	steel.albedo_color = STEEL
	steel.metallic = 0.6
	steel.roughness = 0.35
	var shank := CylinderMesh.new()
	shank.top_radius = 0.018
	shank.bottom_radius = 0.018
	shank.height = 0.18
	_part(claw, shank, steel, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, 0.09)))
	# Tres uñas que se abren hacia atrás desde la punta (-Z).
	for i in 3:
		var prong := BoxMesh.new()
		prong.size = Vector3(0.022, 0.022, 0.13)
		var turn := Basis(Vector3.BACK, TAU * i / 3.0)
		_part(claw, prong, steel, Transform3D(turn * Basis(Vector3.RIGHT, -0.75), turn * Vector3(0, 0.05, 0.045)))
	return claw


func _part(parent: Node3D, mesh: Mesh, material: Material, at: Transform3D) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.transform = at
	parent.add_child(part)


func _process_modification_with_delta(delta: float) -> void:
	if _body == null:
		return
	var down: bool = _body.is_knocked_down or _body.vitality.is_dead()
	weight = 0.0 if down else move_toward(weight, 1.0 if _hook.swinging else 0.0, delta / BLEND_TIME)
	if weight > 0.0:
		_hang(delta, smoothstep(0.0, 1.0, weight))
	else:
		_tilt = Quaternion.IDENTITY
	var pointing: bool = _hook.aiming or (_hook.active and not _hook.swinging)
	aim = 0.0 if down else move_toward(aim, 1.0 if pointing else 0.0, delta / BLEND_TIME)
	if aim > 0.0 and weight <= 0.0:
		_point(smoothstep(0.0, 1.0, aim))
	_draw_rope(delta)


## Mano que lleva la cuerda: la contraria al arma.
func _side() -> int:
	return 0 if _body._off_hand_pose.side < 0 else 1


## Hacia dónde va el gancho: la mira al apuntar, o su punta ya lanzado.
func _heading() -> Vector3:
	if _hook.active:
		return SwingHook.grip(_body).direction_to(_hook.anchor() if _hook.latched else _hook.tip)
	return -_body.player_camera.global_basis.z.normalized() if _body.player_camera else -_body.global_basis.z.normalized()


## Puño de la mano `i` (global): más allá de la muñeca.
func _fist(i: int, reach: float) -> Vector3:
	var hand := _rig.global_transform * _rig.get_bone_global_pose(_hands[i])
	return hand.origin + hand.basis.y.normalized() * reach * _body.global_basis.y.length()


func _point(w: float) -> void:
	var i := _side()
	var side := -1.0 if i == 0 else 1.0
	var to_rig := _rig.global_transform.affine_inverse()
	var frame := _body.global_basis.orthonormalized()
	# Con el gancho a la espalda el brazo se queda de lado: no cruza el cuerpo.
	var ahead := frame.inverse() * _heading()
	ahead.z = minf(ahead.z, -0.15)
	ahead.x = maxf(ahead.x * side, -0.4) * side
	var look := (frame * ahead).normalized()
	var shoulder := _rig.to_global(_rig.get_bone_global_pose(_shoulders[i]).origin)
	# Al cargar, el brazo se recoge.
	var hold := shoulder + look * (0.5 - (0.2 * _hook.charge if _hook.aiming else 0.0)) * _body.global_basis.y.length()
	_arm(i, to_rig * hold, to_rig.basis * (frame * Vector3(side, -0.8, 0.0)), to_rig.basis, look, frame * Vector3(-side * 0.3, -1.0, 0.0), w)


func _hang(delta: float, w: float) -> void:
	var grip := SwingHook.grip(_body)
	var up := Vector3.UP
	if _hook.swinging:
		var along := grip.direction_to(_hook.pivot())
		# Pegado al gancho la dirección no dice nada: el cuerpo cuelga recto.
		if not along.is_zero_approx():
			up = up.slerp(along, TILT * smoothstep(0.1, 0.8, grip.distance_to(_hook.pivot()))) if along.y > -0.9 else up
	var turn := Quaternion(Vector3.UP, up.normalized())
	if turn.get_angle() > MAX_TILT:
		turn = Quaternion(turn.get_axis(), MAX_TILT)
	_tilt = _tilt.slerp(turn, 1.0 - exp(-14.0 * delta))
	# Girar la cadera alrededor de las manos arrastra a todo el cuerpo.
	var to_rig := _rig.global_transform.affine_inverse()
	var basis := to_rig.basis.orthonormalized()
	var local := Basis(Quaternion.IDENTITY.slerp(_tilt, w))
	local = basis * local * basis.inverse()
	var center := to_rig * grip
	var hips := _rig.get_bone_global_pose(_hips)
	# El clip cuelga de un borde, con el cuerpo por detrás de las manos. Aquí va debajo.
	var chest := (_rig.get_bone_global_pose(_shoulders[0]).origin + _rig.get_bone_global_pose(_shoulders[1]).origin) * 0.5
	hips.origin += (center - chest).slide(basis * Vector3.UP) * UNDER * w
	hips.origin = center + local * (hips.origin - center)
	hips.basis = local * hips.basis
	_rig.set_bone_global_pose(_hips, hips)
	var frame := _body.global_basis.orthonormalized()
	var rope := Basis(_tilt) * Vector3.UP
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var hold := grip - rope * (HAND_GAP if i == 0 else 0.0) + frame * Vector3(side * 0.03, -0.06, 0.04)
		_arm(i, to_rig * hold, to_rig.basis * (frame * Vector3(side, -0.35, -0.25)), to_rig.basis * frame,
			Vector3(-side * 0.35, 0.85, -0.4), Vector3(-side, 0.0, -0.35), w)


func _arm(i: int, goal: Vector3, pole: Vector3, frame: Basis, fingers: Vector3, palm: Vector3, w: float) -> void:
	var hand := _hands[i]
	var elbow := _rig.get_bone_parent(hand)
	var bones := [_rig.get_bone_parent(elbow), elbow, hand]
	var before := bones.map(func(bone: int) -> Quaternion: return _rig.get_bone_pose_rotation(bone))
	ArmIK.solve(_rig, hand, goal, pole, frame, fingers.normalized(), palm)
	for j in bones.size():
		_rig.set_bone_pose_rotation(bones[j], (before[j] as Quaternion).slerp(_rig.get_bone_pose_rotation(bones[j]), w))
	var prefix := "mixamorig_Left" if i == 0 else "mixamorig_Right"
	for finger in ["Index", "Middle", "Ring", "Pinky"]:
		for joint in range(1, 4):
			var bone := _rig.find_bone(prefix + "Hand" + finger + str(joint))
			if bone >= 0:
				var rest := _rig.get_bone_rest(bone).basis.get_rotation_quaternion()
				_rig.set_bone_pose_rotation(bone, _rig.get_bone_pose_rotation(bone).slerp(
					rest * Quaternion(Vector3.RIGHT, [0.9, 1.3, 0.9][joint - 1]), w))


func _draw_rope(delta: float) -> void:
	_rope.visible = _hook.active
	_claw.visible = _hook.active or (_hook.aiming and aim > 0.5)
	_mesh.clear_surfaces()
	if not _hook.active:
		_latched_for = 0.0
		if _claw.visible:
			var ahead := _heading()
			_claw.global_transform = Transform3D(Basis.looking_at(ahead, Vector3.UP if absf(ahead.y) < 0.95 else Vector3.RIGHT),
				_fist(_side(), 0.09) + ahead * 0.14)
		return
	_latched_for = _latched_for + delta if _hook.latched else 0.0
	# De pie sale de la mano secundaria; colgado, de la que va arriba.
	var from := _fist(_side(), 0.07).lerp(_fist(1, 0.07), smoothstep(0.0, 1.0, weight))
	var to := _hook.anchor() if _hook.latched else _hook.tip
	var span := from.distance_to(to)
	if span < 0.05:
		return
	var along := from.direction_to(to)
	var side := along.cross(Vector3.UP if absf(along.y) < 0.95 else Vector3.RIGHT).normalized()
	var over := side.cross(along)
	_claw.global_transform = Transform3D(Basis(side, over, -along), to)
	# Ondas al lanzarlo, que se tensan al clavarse; comba si sobra cuerda.
	var wave := minf(0.16, span * 0.04) * exp(-9.0 * _latched_for)
	var slack := maxf(0.0, _hook.length - _hook.distance(_body)) if _hook.swinging else 0.0
	var sag := minf(sqrt(0.375 * slack * span), 1.5)
	var points: Array[Vector3] = []
	for i in ROPE_SEGMENTS + 1:
		var t := float(i) / ROPE_SEGMENTS
		var bow := sin(PI * t)
		points.append(from + along * span * t + side * sin(t * TAU * 3.0) * wave * bow + Vector3.DOWN * sag * 4.0 * t * (1.0 - t))
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in ROPE_SEGMENTS:
		for j in ROPE_SIDES:
			var a := side.rotated(along, TAU * j / ROPE_SIDES)
			var b := side.rotated(along, TAU * (j + 1) / ROPE_SIDES)
			for corner in [[i, a], [i + 1, a], [i + 1, b], [i, a], [i + 1, b], [i, b]]:
				_mesh.surface_set_normal(corner[1])
				_mesh.surface_add_vertex(points[corner[0]] + corner[1] * ROPE_RADIUS)
	_mesh.surface_end()
