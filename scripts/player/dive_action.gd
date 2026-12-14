extends RefCounted
## Zambullida: impulso, combo, vuelo y orientación de la pose tumbada.

const COMBO_WINDOW_MSEC := 180
class Settings extends RefCounted:
	var dive_speed: float
	var dive_upward_force: float
	var dive_duration: float
	var dive_cooldown_max: float
	var dive_air_upward_force: float
	var dive_side_angle: float
	var dive_back_angle: float
	var dive_pose_hysteresis: float
	var speed_base: float
	var bhop_max_speed: float

var is_diving: bool = false
var dive_cooldown: float = 0.0
var _dive_elapsed: float = 0.0
var _dive_lie_active: bool = false
var _prone_locked: bool = false
var _dive_body_yaw: float = 0.0
var _dive_flight_clip: String = "dive"
var _dive_lying_clip: String = "prone"
var _last_jump_press_msec: int = -1000000
var _last_prone_press_msec: int = -1000000

func register_combo(jump: bool, prone: bool, now: int, holds_jump: bool, holds_prone: bool) -> bool:
	if jump:
		_last_jump_press_msec = now
	if prone:
		_last_prone_press_msec = now
	return (jump and (holds_prone or now - _last_prone_press_msec <= COMBO_WINDOW_MSEC)) or (prone and (holds_jump or now - _last_jump_press_msec <= COMBO_WINDOW_MSEC))

func launch(velocity: Vector3, basis: Basis, body_yaw: float, input_dir: Vector2, grounded: bool, dodging: bool, settings: Settings) -> Vector3:
	var vertical_speed := velocity.y
	var horizontal_velocity := Vector3(velocity.x, 0.0, velocity.z)
	var direction := Vector3.ZERO
	if horizontal_velocity.length() > settings.speed_base * 0.5:
		direction = horizontal_velocity.normalized()
	else:
		direction = (basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	if direction == Vector3.ZERO:
		direction = -basis.z.normalized()
	var launch_speed := settings.dive_speed if dodging else clampf(horizontal_velocity.length(), settings.dive_speed, maxf(settings.dive_speed, settings.bhop_max_speed))
	is_diving = true
	dive_cooldown = settings.dive_cooldown_max
	_dive_elapsed = 0.0
	_last_jump_press_msec = -1000000
	_last_prone_press_msec = -1000000
	_dive_body_yaw = atan2(-direction.x, -direction.z)
	_dive_lie_active = true
	_dive_lying_clip = lying_clip_for_view("", body_yaw, settings)
	_dive_flight_clip = {"prone": "dive", "prone_side_left": "dive_side_left", "prone_side_right": "dive_side_right", "prone_supine": "dive_back"}[_dive_lying_clip]
	velocity = direction * launch_speed
	velocity.y = settings.dive_upward_force if grounded else maxf(vertical_speed, settings.dive_air_upward_force)
	return velocity

func tick_cooldown(delta: float) -> void:
	if dive_cooldown > 0.0:
		dive_cooldown -= delta

func advance_flight(velocity: Vector3, delta: float, duration: float, speed: float) -> Vector3:
	if is_diving:
		_dive_elapsed += delta
		if _dive_elapsed > duration:
			velocity.x = move_toward(velocity.x, 0.0, speed * delta)
			velocity.z = move_toward(velocity.z, 0.0, speed * delta)
	return velocity

func finish(velocity: Vector3, prone_speed: float) -> Vector3:
	is_diving = false
	_prone_locked = true
	var horizontal := Vector2(velocity.x, velocity.z).limit_length(prone_speed)
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	return velocity

func lying_clip_for_view(current: String, body_yaw: float, settings: Settings) -> String:
	var angle := rad_to_deg(wrapf(body_yaw - _dive_body_yaw, -PI, PI))
	var magnitude := absf(angle)
	var side_limit := settings.dive_side_angle
	var back_limit := settings.dive_back_angle
	match current:
		"prone":
			side_limit += settings.dive_pose_hysteresis
		"prone_side_left", "prone_side_right":
			side_limit -= settings.dive_pose_hysteresis
			back_limit += settings.dive_pose_hysteresis
		"prone_supine":
			back_limit -= settings.dive_pose_hysteresis
	if magnitude >= back_limit:
		return "prone_supine"
	if magnitude >= side_limit:
		return "prone_side_right" if angle > 0.0 else "prone_side_left"
	return "prone"

# Mantener el modelo en la dirección del lanzamiento aunque el jugador gire la cámara.

func update_body_yaw(visuals: Node3D, body_yaw: float, moving: bool, is_prone: bool, grounded: bool, is_crouching: bool, wall_animation_remaining: float, wall_model_yaw: float, delta: float) -> void:
	if not is_diving:
		# Levantarse o arrastrarse orienta el cuerpo con la cámara.
		if not is_prone or moving:
			_dive_lie_active = false
		elif not _dive_lie_active and grounded:
			# Quieto en prone (con o sin zambullida): el cuerpo queda fijo donde está y
			# mirar alrededor lo hace girar sobre los hombros en vez de rotar todo el cuerpo.
			_dive_lie_active = true
			_dive_body_yaw = wrapf(body_yaw + visuals.rotation.y, -PI, PI)
			_dive_lying_clip = "prone"
	if _dive_lie_active:
		visuals.rotation.y = wrapf(_dive_body_yaw - body_yaw, -PI, PI)
	elif wall_animation_remaining > 0.0 and not is_crouching and not is_prone:
		visuals.rotation.y = wrapf(wall_model_yaw - body_yaw, -PI, PI)
	elif visuals.rotation.y != 0.0:
		visuals.rotation.y = lerp_angle(visuals.rotation.y, 0.0, 1.0 - exp(-10.0 * delta))
		if absf(visuals.rotation.y) < 0.002:
			visuals.rotation.y = 0.0
