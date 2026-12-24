extends RefCounted
## El recorrido y el clip comparten el mismo reloj. Desde la plataforma se
## recorre en sentido inverso hasta que vuelven a apoyarse los dos pies.
const Ladder = preload("res://scripts/obstacles/hand_ladder.gd")
const DISTANCE := 0.61
const LANDING := 0.79
const CLEARANCE := 0.022
const GRIP := 0.40
const STEP := 1.0 / 3.0
const LAST_STEP := Ladder.LAST_STEP
const PULL := GRIP + LAST_STEP * STEP
const CROSS := PULL + 0.59
const FINISH := PULL + 1.25
const SLIDE_ACCEL := 10.0
const SLIDE_BRAKE := 15.0

enum State { ALIGN, CLIMB, UP, DOWN, LEAVE }

var ladder: Ladder
var time := 0.0
var _slide_speed := 0.0
var sliding: bool:
	get:
		return _slide_speed > 0.0
var _state := State.ALIGN
var _from: Vector3
var _yaw := 0.0
var _blend := 0.0
var _from_top := false

func is_climbing() -> bool:
	return is_instance_valid(ladder)

## El cilindro se alza antes de cruzar el borde, la cadera se levanta
## gradualmente al extender las piernas. La cámara acompaña a la cadera.
func camera_drop() -> float:
	var stand := smoothstep(PULL, FINISH, time)
	var rise := smoothstep(PULL - STEP, PULL, time)
	var lift := smoothstep(PULL, CROSS, time)
	return (stand - lift) * 2.0 * Ladder.SPACING - 0.21 * rise * (1.0 - stand)

## Coordenadas locales de la base del cilindro. Antes de cruzar el borde
## debe librarlo por completo, incluso cuando se recorre al revés.
static func root_at(t: float) -> Vector3:
	var steps := clampf((t - GRIP) / STEP, 0.0, LAST_STEP)
	var lift := smoothstep(PULL, CROSS, t)
	var across := smoothstep(CROSS, FINISH, t)
	return Vector3(0.0, lerpf(steps * Ladder.SPACING, Ladder.HEIGHT, lift) + CLEARANCE,
		lerpf(DISTANCE, -LANDING, across))

func try_attach(body: CharacterBody3D) -> bool:
	for node in body.get_tree().get_nodes_in_group(&"ladder"):
		var candidate := node as Ladder
		if not candidate:
			continue
		var entry := candidate.entry_for(body)
		if entry == Ladder.Entry.NONE:
			continue
		var top := entry == Ladder.Entry.PLATFORM
		var height := candidate.to_local(body.global_position).y
		var start := FINISH if top else GRIP + STEP * clampf(height / Ladder.SPACING, 0.0, LAST_STEP)
		var target := candidate.to_global(root_at(start))
		if body.test_move(body.global_transform, target - body.global_position):
			continue
		if top and not _can_cross(body, candidate):
			continue
		ladder = candidate
		_slide_speed = 0.0
		_from = body.global_position
		_yaw = body.global_rotation.y
		_from_top = top
		_blend = 0.0
		_state = State.ALIGN
		time = start if top or height > 0.10 else 0.0
		return true
	return false

func _can_cross(body: CharacterBody3D, rail: Ladder) -> bool:
	var landing := rail.to_global(root_at(FINISH))
	var query := PhysicsRayQueryParameters3D.create(landing, landing + Vector3.DOWN * 0.12,
		body.collision_mask, [body.get_rid()])
	var floor_hit := body.get_world_3d().direct_space_state.intersect_ray(query)
	if floor_hit.is_empty() or floor_hit.normal.y < 0.95:
		return false
	var front := body.global_transform
	front.origin = rail.to_global(root_at(PULL))
	var raised := front
	raised.origin.y = landing.y
	return not body.test_move(front, raised.origin - front.origin) and not body.test_move(raised, landing - raised.origin)

func update(body: CharacterBody3D, delta: float, axis: float, speed: float, slide_speed := 0.0) -> void:
	match _state:
		State.ALIGN:
			_blend = minf(1.0, _blend + delta / (0.45 if _from_top else GRIP))
			var normal := ladder.global_basis.z
			body.global_rotation.y = lerp_angle(_yaw, atan2(normal.x, normal.z), smoothstep(0.0, 1.0, _blend))
			if time < GRIP:
				time = _blend * GRIP
			if _blend >= 1.0:
				_state = State.DOWN if _from_top else State.CLIMB
		State.CLIMB:
			if axis < -0.05 and slide_speed > 0.0 and time > GRIP:
				# La misma altura guía la colisión y las manos. Frenar antes del
				# piso y mantener el agarre lateral durante la recepción (LEAVE).
				var remaining := (time - GRIP) * Ladder.SPACING / STEP
				var limit := sqrt(speed * speed + 2.0 * SLIDE_BRAKE * remaining)
				_slide_speed = minf(limit, move_toward(maxf(speed, _slide_speed), slide_speed, SLIDE_ACCEL * delta))
				speed = _slide_speed
			else:
				_slide_speed = 0.0
			var advance := delta * speed * STEP / Ladder.SPACING
			if absf(axis) > 0.05:
				time = clampf(time + axis * advance, GRIP, PULL)
			else:
				# Terminar de asentar la mano y el pie al parar entre dos apoyos.
				time = move_toward(time, GRIP + snappedf(time - GRIP, STEP), advance)
			if axis > 0.05 and time >= PULL and _can_cross(body, ladder):
				_state = State.UP
			elif axis < -0.05 and time <= GRIP:
				_state = State.LEAVE
		State.UP:
			time = minf(FINISH, time + delta)
		State.DOWN:
			time = maxf(PULL, time - delta)
			if time <= PULL:
				_state = State.CLIMB
		State.LEAVE:
			time = maxf(0.0, time - delta)

	var goal := ladder.to_global(root_at(time))
	if _state == State.ALIGN:
		goal = _from.lerp(goal, smoothstep(0.0, 1.0, _blend))
	# Sin adherencia al suelo durante el ascenso. move_and_slide actualiza
	# también el contacto de los pies que consultan los demás sistemas.
	var mode := body.motion_mode
	body.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	body.velocity = (goal - body.global_position) / delta
	body.move_and_slide()
	body.motion_mode = mode
	body.velocity = Vector3.ZERO
	if body.global_position.distance_to(goal) > 0.025:
		detach()
	elif (_state == State.UP and time >= FINISH) or (_state == State.LEAVE and time <= 0.0):
		detach()

func detach() -> void:
	ladder = null
	_slide_speed = 0.0
