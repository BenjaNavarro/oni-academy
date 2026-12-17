extends RefCounted
## Desplazamiento de pie sobre una viga. La cámara y los saltos siguen libres.
const TraversalQueries := preload("res://scripts/player/traversal_queries.gd")
const STRIDE := 0.96
var active := false
var facing := Vector3.ZERO
var _normal := Vector3.ZERO
var _center := Vector3.ZERO
var pace := 0.0

func update(body: CharacterBody3D, queries: TraversalQueries, enabled: bool) -> void:
	var beam: Dictionary = queries.beam_at_feet() if enabled else {}
	active = not beam.is_empty()
	if not active:
		facing = Vector3.ZERO
		pace = 0.0
		return
	_normal = beam.normal
	_center = beam.center
	var axis := Vector3.UP.cross(_normal)
	# Mantener el sentido al parar, retroceder o girar la cámara.
	var reference := facing if not facing.is_zero_approx() else -body.global_basis.z
	if absf(reference.dot(axis)) < 0.1:
		reference = body.global_basis.x
	facing = axis if reference.dot(axis) >= 0.0 else -axis
	pace = facing.dot(body.velocity) / (STRIDE * body.global_basis.x.length())

func guide(body: CharacterBody3D, direction: Vector3, speed: float, delta: float) -> Vector3:
	var along := direction.dot(facing)
	if absf(along) < 0.22:
		along = 0.0
	var velocity := body.velocity
	var foot_speed := move_toward(velocity.dot(facing), speed * along, 8.0 * delta)
	var correction := clampf((_center - body.global_position).dot(_normal) * 8.0, -0.8, 0.8)
	return facing * foot_speed + _normal * correction + Vector3.UP * velocity.y

func turn(visuals: Node3D, body_basis: Basis, delta: float) -> void:
	var local := body_basis.inverse() * facing
	var yaw := atan2(-local.x, -local.z)
	visuals.rotation.y = lerp_angle(visuals.rotation.y, yaw, 1.0 - exp(-12.0 * delta))
