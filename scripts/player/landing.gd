extends RefCounted
## Predicción de contacto y temporizadores. Player conserva move_and_slide y la
## velocidad previa al impacto; este módulo no tiene un ciclo físico propio.

var recovery_left := 0.0
var roll_time_left := 0.0
var recovering: bool:
	get:
		return recovery_left > 0.0

func advance_recovery(delta: float, grounded: bool) -> bool:
	recovery_left = maxf(recovery_left - delta, 0.0)
	if not recovering or not grounded:
		recovery_left = 0.0
	return recovering

func advance_roll_window(delta: float, grounded: bool) -> void:
	roll_time_left = 0.0 if grounded else maxf(0.0, roll_time_left - delta)

func anticipates(body: CharacterBody3D, window: float, minimum_speed: float) -> bool:
	if window <= 0.0:
		return false
	var time_to_land := time_until(body, window)
	if time_to_land > window:
		return false
	var impact_speed := -body.velocity.y - body.get_gravity().y * (time_to_land + body.get_physics_process_delta_time())
	return impact_speed >= minimum_speed

func roll_direction(input_dir: Vector2, basis: Basis, velocity: Vector3) -> Vector2:
	if input_dir.length() > 0.3:
		return input_dir
	if Vector3(velocity.x, 0, velocity.z).length() > 0.1:
		var local_velocity := basis.orthonormalized().inverse() * velocity
		return Vector2(local_velocity.x, local_velocity.z)
	return Vector2.UP

func time_until(body: CharacterBody3D, window: float, include_ascent: bool = false) -> float:
	if body.is_on_floor() or (body.velocity.y >= 0.0 and not include_ascent):
		return INF
	var gravity_strength := -body.get_gravity().y
	if gravity_strength <= 0.0:
		return INF
	var fall_distance := -body.velocity.y * window + 0.5 * gravity_strength * window * window
	if fall_distance <= 0.0:
		return INF
	var landing_offset := Vector3(body.velocity.x, 0.0, body.velocity.z) * window
	var from := body.global_position + landing_offset + Vector3.UP * 0.1
	var to := body.global_position + landing_offset + Vector3.DOWN * (fall_distance + 0.1)
	var query := PhysicsRayQueryParameters3D.create(from, to, body.collision_mask)
	query.exclude = [body.get_rid()]
	var hit := body.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or hit.normal.dot(Vector3.UP) < cos(body.floor_max_angle):
		return INF
	var height: float = body.global_position.y - float(hit.position.y)
	if height < -0.03:
		return INF
	return (body.velocity.y + sqrt(body.velocity.y * body.velocity.y + 2.0 * gravity_strength * maxf(height, 0.0))) / gravity_strength
