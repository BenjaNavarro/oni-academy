extends RefCounted
## Aceleración, control aéreo y respuesta a pendientes. No integra colisiones.

class Settings extends RefCounted:
	var speed_base: float
	var ground_acceleration: float
	var sprint_acceleration: float
	var ground_turn_acceleration: float
	var speed_decay_rate: float
	var ground_deceleration_multiplier: float
	var air_control: float
	var air_control_lerp_multiplier: float

var _slope_speed_ratio := 0.0
var _slope_lean_ratio := 0.0

func move(velocity: Vector3, direction: Vector3, speed: float, grounded: bool, delta: float, settings: Settings) -> Vector3:
	var horizontal := Vector2(velocity.x, velocity.z)
	var target := Vector2(direction.x, direction.z) * speed
	if grounded:
		if direction:
			var h_speed := horizontal.length()
			var rate := settings.speed_decay_rate
			if speed >= h_speed:
				rate = settings.ground_acceleration if h_speed < settings.speed_base else settings.sprint_acceleration
			if not horizontal.is_zero_approx():
				# Girar exige cambiar el vector de velocidad, no solo su magnitud.
				# Los giros amplios y las inversiones usan una tracción acotada.
				var alignment := horizontal.normalized().dot(target.normalized())
				var turn_weight := 1.0 - clampf(alignment, 0.0, 1.0)
				rate = lerpf(rate, settings.ground_turn_acceleration, turn_weight)
			horizontal = horizontal.move_toward(target, rate * delta)
		else:
			# Un solo frenado vectorial evita detener diagonales antes que rectas.
			horizontal = horizontal.move_toward(Vector2.ZERO, speed * settings.ground_deceleration_multiplier * delta)
	elif direction:
		var weight := 1.0 - exp(-settings.air_control * settings.air_control_lerp_multiplier * delta)
		horizontal = horizontal.lerp(target, weight)
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	return velocity

func slope_ratio(body: CharacterBody3D, direction: Vector3, minimum_angle: float) -> float:
	if not body.is_on_floor():
		return 0.0
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.0001:
		return 0.0
	# Al tocar una caja y el suelo en el mismo paso puede faltar la normal.
	var normal := body.get_floor_normal()
	if not normal.is_normalized():
		return 0.0
	var tangent := flat.normalized().slide(normal)
	if tangent.length_squared() < 0.0001:
		return 0.0
	var rise := tangent.normalized().y
	var min_rise := sin(deg_to_rad(minimum_angle))
	var max_rise := maxf(sin(body.floor_max_angle), min_rise + 0.01)
	if absf(rise) <= min_rise:
		return 0.0
	return signf(rise) * clampf((absf(rise) - min_rise) / (max_rise - min_rise), 0.0, 1.0)

func update_slope(body: CharacterBody3D, input_dir: Vector2, delta: float, response: float, minimum_angle: float) -> void:
	var move_direction := Vector3(body.velocity.x, 0.0, body.velocity.z)
	if move_direction.length() < 0.1:
		move_direction = body.global_basis * Vector3(input_dir.x, 0.0, input_dir.y)
	var target := slope_ratio(body, move_direction, minimum_angle)
	_slope_speed_ratio = lerpf(_slope_speed_ratio, target, 1.0 - exp(-response * delta))

func slope_multiplier(uphill_factor: float, downhill_bonus: float) -> float:
	if _slope_speed_ratio >= 0.0:
		return lerpf(1.0, uphill_factor, _slope_speed_ratio)
	return 1.0 - _slope_speed_ratio * downhill_bonus

func update_lean(body: CharacterBody3D, visuals: Node3D, can_lean: bool, h_speed: float, delta: float, speed_base: float, response: float, minimum_angle: float, maximum_lean: float) -> void:
	var target := 0.0
	if can_lean:
		target = slope_ratio(body, -body.global_basis.z, minimum_angle) * clampf(h_speed / maxf(speed_base, 0.1), 0.0, 1.0)
	_slope_lean_ratio = lerpf(_slope_lean_ratio, target, 1.0 - exp(-response * delta))
	visuals.rotation.x = -deg_to_rad(maximum_lean) * _slope_lean_ratio
