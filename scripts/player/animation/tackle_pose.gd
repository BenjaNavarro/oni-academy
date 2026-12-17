extends SkeletonModifier3D
## Superpone el gesto al vuelo actual sin reiniciar la zambullida ni mover la raíz.

const OPEN_TIME := 0.11
const RECOVER_TIME := 0.12
const LANDING_WINDOW := 0.24

var _visuals: Node3D
var _rig: Skeleton3D
var _shoulders: Array[int] = []
var _elbows: Array[int] = []
var _wrists: Array[int] = []
var _open := 0.0
var _wrap := 0.0
var _brace := 0.0


func setup(visuals: Node3D, rig: Skeleton3D) -> void:
	_visuals = visuals
	_rig = rig
	for side in ["Left", "Right"]:
		_shoulders.append(rig.find_bone("mixamorig_" + side + "Arm"))
		_elbows.append(rig.find_bone("mixamorig_" + side + "ForeArm"))
		_wrists.append(rig.find_bone("mixamorig_" + side + "Hand"))
	active = false
	influence = 0.0
	rig.add_child(self)


func reset_pose() -> void:
	_open = 0.0
	_wrap = 0.0
	active = false
	influence = 0.0


func update_pose(delta: float, tackling: bool, connected: bool, landing_time: float) -> void:
	_brace = 1.0 - smoothstep(0.07, LANDING_WINDOW, landing_time)
	if tackling:
		_open = minf(1.0, _open + delta / OPEN_TIME)
		if connected:
			_wrap = minf(1.0, _wrap + delta / 0.09)
	else:
		_open = maxf(0.0, _open - delta / RECOVER_TIME)
		if _open == 0.0:
			_wrap = 0.0
	influence = smoothstep(0.0, 1.0, _open)
	active = _open > 0.0


func _process_modification_with_delta(_delta: float) -> void:
	# El eje del modelo sigue al salto incluso si la cámara mira a otro lado.
	var to_rig := _rig.global_basis.orthonormalized().transposed()
	var forward := to_rig * -_visuals.global_basis.z.normalized()
	var span := _rig.get_bone_global_pose(_shoulders[1]).origin - _rig.get_bone_global_pose(_shoulders[0]).origin
	var right := span.slide(forward).normalized()
	if right.is_zero_approx():
		return
	var chest := forward.cross(right)
	var up := to_rig * Vector3.UP
	for i in 2:
		var outward := right if i == 1 else -right
		# En las zambullidas de costado dirigir el brazo inferior hacia el
		# frente del pecho para no hundirlo en el piso al caer.
		var low := smoothstep(0.32, 0.92, -outward.dot(up))
		if low > 0.0:
			var horizontal := chest.slide(up).normalized()
			outward = outward.lerp(horizontal, low * _brace).normalized()
		var upper := outward * lerpf(1.0, 0.42, _wrap) + forward * lerpf(0.44, 1.0, _wrap) + chest * 0.09
		var reach := (forward + outward * lerpf(0.51, -0.27, _wrap)).normalized()
		_direct(_shoulders[i], _elbows[i], upper.normalized())
		_direct(_elbows[i], _wrists[i], reach)

		# En el rig, +Y sigue los dedos y +Z apunta desde la palma.
		var hand := _rig.get_bone_global_pose(_wrists[i])
		var fingers := (forward - outward * lerpf(0.16, 0.65, _wrap)).normalized()
		var palm := (-outward).slide(fingers).normalized()
		hand.basis = Basis(fingers.cross(palm), fingers, palm).scaled(hand.basis.get_scale())
		_rig.set_bone_global_pose(_wrists[i], hand)


## Rotar únicamente el hueso padre conserva el largo de cada segmento.
func _direct(bone: int, child: int, direction: Vector3) -> void:
	var pose := _rig.get_bone_global_pose(bone)
	var axis := pose.origin.direction_to(_rig.get_bone_global_pose(child).origin)
	pose.basis = Basis(Quaternion(axis, direction)) * pose.basis
	_rig.set_bone_global_pose(bone, pose)
