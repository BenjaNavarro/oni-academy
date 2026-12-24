extends RefCounted
## La viga guía el desplazamiento y los apoyos. El ratón conserva el giro del cuerpo.
const TraversalQueries := preload("res://scripts/player/traversal_queries.gd")
const STRIDE := 0.96
const CROUCH_STRIDE := 0.62
const ANKLE_BIAS := 0.045 # Centro de la zancada de pose_beam en el generador.
var active := false
var pace := 0.0
var _axis := Vector3.ZERO
var _normal := Vector3.ZERO
var _center := Vector3.ZERO
var _stride_scale := 1.0
var _walk_blend := 0.0

func update(body: CharacterBody3D, queries: TraversalQueries, enabled: bool, delta: float, stepping := false, crouched := false) -> void:
	var beam: Dictionary = queries.beam_at_feet() if enabled else {}
	active = not beam.is_empty()
	if not active:
		_axis = Vector3.ZERO
		pace = 0.0
		_walk_blend = 0.0
		return
	_normal = beam.normal
	_center = beam.center
	var tangent := Vector3.UP.cross(_normal)
	# Conservar el sentido del ciclo aunque cambie el flanco detectado o el
	# jugador gire en mitad del paso. En reposo se puede elegir un nuevo frente.
	var heading := _axis if _walk_blend > 0.0 else -body.global_basis.z.normalized()
	_axis = tangent if tangent.dot(heading) >= 0.0 else -tangent
	var sideways := _axis.dot(body.global_basis.x.normalized())
	_stride_scale = 1.0 - 0.45 * sideways * sideways
	pace = _axis.dot(body.velocity) / ((CROUCH_STRIDE if crouched else STRIDE) * _stride_scale * body.global_basis.x.length())
	if stepping:
		# El esquive en guardia trae sus propios apoyos.
		pace = 0.0
	_walk_blend = move_toward(_walk_blend, 1.0 if absf(pace) > 0.05 else 0.0, delta / 0.16)

func guide(body: CharacterBody3D, direction: Vector3, speed: float, delta: float) -> Vector3:
	var forward_input := direction.dot(_axis) if leads(direction) else 0.0
	var velocity := body.velocity
	var foot_speed := move_toward(velocity.dot(_axis), speed * forward_input, 8.0 * delta)
	return constrain(body, _axis * foot_speed + Vector3.UP * velocity.y)

## Falso si la dirección apunta casi de lleno al vacío.
func leads(direction: Vector3) -> bool:
	return absf(direction.normalized().dot(_axis)) >= 0.22

## Sentido de la viga más cercano a una dirección.
func along(direction: Vector3) -> Vector3:
	return _axis if direction.dot(_axis) >= 0.0 else -_axis

## Quita el avance hacia el vacío y devuelve el cuerpo al centro.
func constrain(body: CharacterBody3D, velocity: Vector3) -> Vector3:
	var correction := clampf((_center - body.global_position).dot(_normal) * 8.0, -0.8, 0.8)
	return _axis * velocity.dot(_axis) + _normal * correction + Vector3.UP * velocity.y

## Redirigir el paso hacia la viga antes de buscar suelo. Al caminar de lado,
## acortar la zancada y separar los apoyos a lo largo de la barra para no cruzar las piernas.
func foot_target(body: CharacterBody3D, ankle: Vector3, index: int) -> Vector3:
	var s := body.global_basis.x.length()
	if _walk_blend > 0.0:
		var forward := -body.global_basis.z.normalized()
		var step := forward.dot(ankle - body.global_position) + ANKLE_BIAS * s
		var side := body.global_basis.x.dot(_axis) * (-1.0 if index == 0 else 1.0)
		var shift := _axis * (step * _stride_scale + side * 0.13 * s) - forward * step
		ankle += shift * _walk_blend
	var offset := _normal.dot(ankle - _center)
	return ankle + _normal * (clampf(offset, -0.075 * s, 0.075 * s) - offset)
