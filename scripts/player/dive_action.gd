extends RefCounted
## Zambullida: impulso, combo, vuelo y orientación de la pose tumbada.

const COMBO_WINDOW_MSEC := 180
const CRAWL_TURN_TIME := 0.36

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
var is_tackling := false
var tackle_connected := false
var dive_cooldown: float = 0.0
var _dive_elapsed: float = 0.0
var _dive_lie_active: bool = false
var _prone_locked: bool = false
var _dive_body_yaw: float = 0.0
var _crawl_turn_from := 0.0
var _crawl_turn_left := 0.0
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
	_crawl_turn_left = 0.0
	_dive_body_yaw = atan2(-direction.x, -direction.z)
	_dive_lie_active = true
	_dive_lying_clip = lying_clip_for_view("", body_yaw, settings)
	_dive_flight_clip = {"prone": "dive", "prone_side_left": "dive_side_left", "prone_side_right": "dive_side_right", "prone_supine": "dive_back"}[_dive_lying_clip]
	velocity = direction * launch_speed
	velocity.y = settings.dive_upward_force if grounded else maxf(vertical_speed, settings.dive_air_upward_force)
	return velocity

## Una pulsación basta durante el vuelo. Repetirla no reinicia el gesto.
func start_tackle() -> void:
	if is_diving:
		is_tackling = true

func cancel_tackle() -> void:
	is_tackling = false
	tackle_connected = false

## Solo el primer contacto frontal con otro personaje cierra los brazos.
func tackle_contact(body: CharacterBody3D) -> CharacterBody3D:
	if not is_tackling or tackle_connected:
		return null
	var forward := Vector3.FORWARD.rotated(Vector3.UP, _dive_body_yaw)
	for i in body.get_slide_collision_count():
		var hit := body.get_slide_collision(i)
		var other := hit.get_collider() as CharacterBody3D
		if other and -hit.get_normal().dot(forward) > 0.3:
			tackle_connected = true
			return other
	return null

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
	cancel_tackle()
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

func update_lying_view(body_yaw: float, forward: bool, settings: Settings) -> void:
	_dive_lying_clip = lying_clip_for_view(_dive_lying_clip, body_yaw, settings)
	if is_diving or not forward or _dive_lying_clip not in ["prone_side_left", "prone_side_right"]:
		return
	# Reorientar el eje de reposo una sola vez. La mezcla del esqueleto gira el
	# pecho hacia el suelo mientras el modelo apunta hacia la nueva dirección.
	_crawl_turn_from = _visible_yaw()
	_crawl_turn_left = CRAWL_TURN_TIME
	_dive_body_yaw = body_yaw
	_dive_lying_clip = "prone"

func _visible_yaw() -> float:
	if _crawl_turn_left <= 0.0:
		return _dive_body_yaw
	var weight := smoothstep(0.0, CRAWL_TURN_TIME, _crawl_turn_left)
	return lerp_angle(_dive_body_yaw, _crawl_turn_from, weight)

func update_body_yaw(visuals: Node3D, body_yaw: float, is_prone: bool, grounded: bool, is_crouching: bool, wall_animation_remaining: float, wall_model_yaw: float, delta: float) -> void:
	if not is_diving:
		if not is_prone:
			_dive_lie_active = false
			_crawl_turn_left = 0.0
		elif not _dive_lie_active and grounded:
			_dive_lie_active = true
			_dive_body_yaw = wrapf(body_yaw + visuals.rotation.y, -PI, PI)
			_dive_lying_clip = "prone"
	if _dive_lie_active:
		_crawl_turn_left = maxf(0.0, _crawl_turn_left - delta)
		visuals.rotation.y = wrapf(_visible_yaw() - body_yaw, -PI, PI)
	elif wall_animation_remaining > 0.0 and not is_crouching and not is_prone:
		visuals.rotation.y = wrapf(wall_model_yaw - body_yaw, -PI, PI)
	elif visuals.rotation.y != 0.0:
		visuals.rotation.y = lerp_angle(visuals.rotation.y, 0.0, 1.0 - exp(-10.0 * delta))
		if absf(visuals.rotation.y) < 0.002:
			visuals.rotation.y = 0.0
