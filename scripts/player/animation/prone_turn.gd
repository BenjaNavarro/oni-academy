extends RefCounted
## Transición entre posturas tumbadas. Mezclar contra la pose de reposo del rig
## puede convertir un cuarto de vuelta entre el costado y la espalda en tres.

const TURN_TIME := 0.22

var _elapsed := 0.0
var _previous_time := 0.0
var _player: AnimationPlayer
var _rig: Skeleton3D
var _from_positions := PackedVector3Array()
var _from_rotations: Array[Quaternion] = []
var _joints: Array[int] = []
var _start: Array[Vector3] = []
var _target: Array[Vector3] = []

func setup(player: AnimationPlayer, rig: Skeleton3D) -> void:
	_player = player
	_rig = rig
	_from_positions.resize(rig.get_bone_count())
	_from_rotations.resize(rig.get_bone_count())
	# Corregir de proximal a distal, primero codo/rodilla y después muñeca/tobillo.
	for side in ["Left", "Right"]:
		for joint in ["ForeArm", "Hand", "Leg", "Foot"]:
			var index := rig.find_bone("mixamorig_" + side + joint)
			if index >= 0:
				_joints.append(index)
	_start.resize(_joints.size())
	_target.resize(_joints.size())

func begin(previous: String, next: String) -> bool:
	# Si se suelta W a mitad del giro, el clip de arrastre aún no representa
	# la postura visible. Retomar desde los huesos antes de pasar al reposo.
	var turning := _player != null and _player.mixer_applied.is_connected(_apply)
	_cancel()
	# El último cuadro de tumbarse es la pose boca abajo.
	if previous.begins_with("prone_get_down"):
		previous = "prone"
	if not previous.begins_with("prone") or not next.begins_with("prone"):
		return false
	if previous.begins_with("prone_get_") or next.begins_with("prone_get_") or "prone_spring_up" in [previous, next]:
		return false
	if not turning and previous in ["prone", "prone_crawl"] and next in ["prone", "prone_crawl"]:
		return false
	# Capturar lo que se ve, incluso si se invirtió la mirada a mitad del giro.
	for i in _from_rotations.size():
		_from_positions[i] = _rig.get_bone_pose_position(i)
		_from_rotations[i] = _rig.get_bone_pose_rotation(i).normalized()
	for i in _joints.size():
		_start[i] = _rig.get_bone_global_pose(_joints[i]).origin
	_elapsed = 0.0
	_previous_time = 0.0
	_player.mixer_applied.connect(_apply)
	return true

func _cancel() -> void:
	if _player and _player.mixer_applied.is_connected(_apply):
		_player.mixer_applied.disconnect(_apply)

func _apply() -> void:
	var time := _player.current_animation_position
	# El arrastre puede empezar en reversa o invertir su sentido a mitad de giro.
	var half := _player.current_animation_length * 0.5
	_elapsed += absf(wrapf(time - _previous_time, -half, half))
	_previous_time = time
	if _elapsed >= TURN_TIME:
		_cancel()
		return
	var weight := smoothstep(0.0, TURN_TIME, _elapsed)
	for i in _joints.size():
		_target[i] = _rig.get_bone_global_pose(_joints[i]).origin
	# Estos clips solo animan posición y rotación. Descomponer la transformación
	# completa en cada cuadro acumulaba errores de escala al girar varias veces.
	for i in _from_rotations.size():
		var position := _from_positions[i].lerp(_rig.get_bone_pose_position(i), weight)
		var rotation := _from_rotations[i].slerp(_rig.get_bone_pose_rotation(i).normalized(), weight)
		_rig.set_bone_pose_position(i, position)
		_rig.set_bone_pose_rotation(i, rotation.normalized())
	# El giro del torso arrastraría las extremidades bajo el suelo. Guiar cada
	# segmento hacia su trayectoria en el espacio del rig, sin cambiar su largo.
	for i in _joints.size():
		var joint := _joints[i]
		var parent := _rig.get_bone_parent(joint)
		var target := _start[i].lerp(_target[i], weight)
		var local := _rig.get_bone_global_pose(parent).affine_inverse() * target
		if local.is_zero_approx():
			continue
		var axis := _rig.get_bone_pose_position(joint).normalized()
		var turn := Quaternion(axis, local.normalized())
		_rig.set_bone_pose_rotation(parent, (_rig.get_bone_pose_rotation(parent) * turn).normalized())
