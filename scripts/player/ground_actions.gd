extends RefCounted
## Memoria de sprint, rodada y deslizamiento. Sin ciclo de física propio.

const SPRINT_GRACE_TIME := 0.18
const ROLL_START_WINDOW := 0.10
var sliding := false
var slide_time_left := 0.0
var slide_speed := 0.0
var slide_direction := Vector3.ZERO
var rolling := false
var roll_time_left := 0.0
var roll_duration := 0.0
var sprint_roll_peak := 0.0
var roll_speed := 0.0
var roll_direction := Vector3.ZERO
var roll_clip := ""
var roll_start_window_left := 0.0
var recent_sprint_input := Vector2.ZERO
var recent_sprint_input_time := 0.0
var recent_sprint_time := 0.0
var recent_sprint_velocity := Vector3.ZERO

func update_recent_sprint(delta: float, eligible: bool, input_dir: Vector2, velocity: Vector3, basis: Basis, speed_base: float) -> void:
	recent_sprint_time = maxf(0.0, recent_sprint_time - delta)
	recent_sprint_input_time = maxf(0.0, recent_sprint_input_time - delta)
	if not eligible:
		return
	var along_z := velocity.dot(basis.z.normalized())
	var sprinting_back := input_dir.y > 0.3 and along_z > speed_base * 0.8
	var side_sprinting := absf(input_dir.x) > 0.6 and absf(input_dir.y) < 0.3 and absf(velocity.dot(basis.x.normalized())) > speed_base * 0.8
	if input_dir.y < -0.3 and along_z < -speed_base * 0.8:
		recent_sprint_time = SPRINT_GRACE_TIME
		recent_sprint_velocity = Vector3(velocity.x, 0.0, velocity.z)
	elif not sprinting_back and not side_sprinting:
		return
	recent_sprint_input = input_dir
	recent_sprint_input_time = SPRINT_GRACE_TIME

func start_slide(velocity: Vector3, speed_base: float, duration: float) -> bool:
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	if recent_sprint_time > 0.0 and horizontal.length() < speed_base * 1.3:
		horizontal = recent_sprint_velocity
	if horizontal.length() <= speed_base:
		return false
	sliding = true
	slide_time_left = duration
	slide_speed = horizontal.length()
	slide_direction = horizontal.normalized()
	recent_sprint_time = 0.0
	return true

func slide_expired(delta: float) -> bool:
	slide_time_left -= delta
	return slide_time_left <= 0.0

func stop_slide() -> void:
	sliding = false
	slide_time_left = 0.0
	slide_speed = 0.0

func slide_velocity(velocity: Vector3, delta: float, crouch_speed: float, deceleration: float) -> Vector3:
	slide_speed = move_toward(slide_speed, crouch_speed, deceleration * delta)
	velocity.x = slide_direction.x * slide_speed
	velocity.z = slide_direction.z * slide_speed
	return velocity

func should_start_roll(delta: float, eligible: bool, input_dir: Vector2, h_speed: float, speed_base: float, crouch_sprint: bool) -> bool:
	if not eligible:
		roll_start_window_left = 0.0
		return false
	if input_dir.is_zero_approx():
		roll_start_window_left = ROLL_START_WINDOW if h_speed < 0.1 else 0.0
		return false
	if roll_start_window_left <= 0.0:
		return false
	var longitudinal := absf(input_dir.y) > 0.3 and absf(input_dir.x) < 0.3
	var sideways := absf(input_dir.x) > 0.3 and absf(input_dir.y) < 0.3
	if not (longitudinal or sideways) or h_speed > speed_base:
		roll_start_window_left = 0.0
	elif not crouch_sprint:
		roll_start_window_left = maxf(0.0, roll_start_window_left - delta)
	else:
		return true
	return false

func start_roll(input_dir: Vector2, speed: float, basis: Basis, duration: float, sprint_roll := false) -> void:
	roll_start_window_left = 0.0
	rolling = true
	roll_duration = duration
	roll_time_left = duration
	sprint_roll_peak = speed if sprint_roll else 0.0
	roll_speed = speed
	if absf(input_dir.x) > absf(input_dir.y):
		roll_clip = "roll_left" if input_dir.x < 0.0 else "roll_right"
		roll_direction = basis.x.normalized() * signf(input_dir.x)
	else:
		roll_clip = "roll_forward" if input_dir.y < 0.0 else "roll_back"
		roll_direction = basis.z.normalized() * signf(input_dir.y)

# Contar el primer paso por igual si se inició por entrada, física o aterrizaje.
func advance_roll(delta: float) -> void:
	if rolling:
		roll_time_left = maxf(0.0, roll_time_left - delta)

func stop_roll() -> void:
	rolling = false
	roll_time_left = 0.0
	roll_speed = 0.0
	sprint_roll_peak = 0.0
	roll_clip = ""

func roll_velocity(velocity: Vector3, delta: float, crouch_run: bool, run_speed: float, crouch_speed: float, acceleration: float, deceleration: float) -> Vector3:
	if sprint_roll_peak > 0.0:
		# Impulso inmediato y frenado progresivo al apoyar los pies.
		var weight := smoothstep(0.0, 0.45, roll_time_left / roll_duration)
		roll_speed = lerpf(run_speed if crouch_run else crouch_speed, sprint_roll_peak, weight)
	elif roll_time_left > roll_duration * 0.75 or crouch_run:
		roll_speed = move_toward(roll_speed, run_speed, acceleration * delta)
	else:
		roll_speed = move_toward(roll_speed, crouch_speed, deceleration * delta)
	velocity.x = roll_direction.x * roll_speed
	velocity.z = roll_direction.z * roll_speed
	return velocity
