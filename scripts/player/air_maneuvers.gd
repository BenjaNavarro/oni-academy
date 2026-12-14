extends RefCounted
## Un giro por despegue y paso de carrera sincronizado con la duración física del salto.

var flipping := false
var flip_time_left := 0.0
var flip_takeoff := Vector2.ZERO
var flip_request := Vector2.ZERO
var flip_clip := ""
var running_step := false
var step_clip := "running_jump_right"
var step_elapsed := 0.0
var step_duration := 0.50

func start_flip(direction: Vector2, duration: float) -> void:
	if absf(direction.x) > absf(direction.y):
		flip_clip = "left_flip" if direction.x < 0.0 else "right_flip"
	else:
		flip_clip = "front_flip" if direction.y < 0.0 else "back_flip"
	flipping = true
	flip_time_left = duration
	running_step = false
	flip_takeoff = Vector2.ZERO

func stop_flip() -> void:
	flipping = false
	flip_request = Vector2.ZERO
	flip_takeoff = Vector2.ZERO
	flip_clip = ""
	flip_time_left = 0.0

func update_flip(delta: float, cancelled: bool) -> void:
	if not flipping:
		return
	if cancelled:
		stop_flip()
		return
	flip_time_left -= delta
	if flip_time_left <= 0.0:
		stop_flip()

func start_step(clip: String, vertical_speed: float, gravity: Vector3) -> void:
	running_step = true
	step_clip = clip
	step_elapsed = 0.0
	step_duration = clampf(2.0 * vertical_speed / maxf(-gravity.y, 0.01), 0.35, 0.65)

func advance_step(delta: float, grounded: bool) -> void:
	if running_step and not grounded:
		step_elapsed += delta
		if step_elapsed > step_duration + 0.25:
			running_step = false
