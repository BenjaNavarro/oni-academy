extends RefCounted
## Agarre, colgado, subida y salida. Player llama update en su orden de física.
const TraversalQueries = preload("res://scripts/player/traversal_queries.gd")
const LEDGE_CLEARANCE = TraversalQueries.LEDGE_CLEARANCE
const LOW_LEDGE_CLIMB_DURATION := 0.43
const LEDGE_HANG_DEPTH := 1.88
var _body: CharacterBody3D
var collision_shape: CollisionShape3D
var animation_player: AnimationPlayer
var _queries: TraversalQueries
var _reset_air: Callable
var _finished: Callable
var is_ledge_hanging: bool = false
var _ledge_use_requested: bool = false
var _ledge_reach_remaining: float = 0.0
var _ledge_drop_requested: bool = false
var _ledge_wall: Node3D
var _ledge_edge: Vector3
var _ledge_normal: Vector3
var _ledge_hang_time: float = 0.0
var is_ledge_climbing: bool = false
var _ledge_climb_elapsed: float = 0.0
var _ledge_climb_duration: float = 1.1
var _ledge_climb_from: Vector3
var _ledge_climb_to: Vector3

func setup(body: CharacterBody3D, shape: CollisionShape3D, animations: AnimationPlayer, queries: TraversalQueries, reset_air: Callable, finished: Callable) -> void:
	_body = body
	collision_shape = shape
	animation_player = animations
	_queries = queries
	_reset_air = reset_air
	_finished = finished

func update(delta: float, can_attempt: bool, reach: float) -> bool:
	_ledge_reach_remaining = maxf(_ledge_reach_remaining - delta, 0.0)
	var use_requested := _ledge_use_requested
	_ledge_use_requested = false
	if is_ledge_climbing:
		_update_ledge_climb(delta)
		return true
	if not is_ledge_hanging:
		if not use_requested or not can_attempt:
			return false
		if _try_grab_ledge(reach):
			_ledge_reach_remaining = 0.0
			return true
		if _ledge_reach_remaining <= 0.0 and animation_player and animation_player.has_animation("runtime/ledge_reach"):
			_ledge_reach_remaining = animation_player.get_animation("runtime/ledge_reach").length
		return false
	_ledge_hang_time += delta

	if _ledge_drop_requested or not is_instance_valid(_ledge_wall):
		_ledge_drop_requested = false
		_ledge_wall = null
		is_ledge_hanging = false
		return false

	if use_requested:
		_try_climb_ledge()
	return true

func _try_grab_ledge(reach: float) -> bool:
	var shape := collision_shape.shape as CylinderShape3D
	var height := shape.height * _body.global_basis.y.length()
	var radius := shape.radius * _body.global_basis.x.length()
	var ledge := _queries.find_ledge(radius, height * 0.55, height * 1.125, reach)
	if not ledge.is_empty() and _try_hang_from_ledge(ledge, radius):
		return true

	# Los escalones bajos necesitan un sondeo cerca de los pies y una subida directa.
	var low_max_height := height * 0.90
	if ledge.is_empty():
		ledge = _queries.find_ledge(radius, maxf(LEDGE_CLEARANCE * 1.5, height * 0.04), low_max_height, reach)
	if ledge.is_empty():
		return false
	var edge: Vector3 = ledge.edge
	if edge.y - _body.global_position.y > low_max_height:
		return false
	var wall: Node3D = ledge.wall
	var normal: Vector3 = ledge.normal
	var landing := _queries.landing_position(edge, normal, radius)
	if not _queries.has_clearance(landing, wall):
		return false

	_ledge_wall = wall
	_body.global_rotation.y = atan2(normal.x, normal.z)
	_reset_air.call()
	_start_ledge_climb(landing, LOW_LEDGE_CLIMB_DURATION)
	return true

func _try_hang_from_ledge(ledge: Dictionary, radius: float) -> bool:
	var edge: Vector3 = ledge.edge
	var normal: Vector3 = ledge.normal
	var hang_position := edge + normal * (radius + LEDGE_CLEARANCE)
	hang_position.y = edge.y - LEDGE_HANG_DEPTH * _body.global_basis.y.length()
	if _body.test_move(_body.global_transform, hang_position - _body.global_position):
		return false

	_body.global_position = hang_position
	_body.global_rotation.y = atan2(normal.x, normal.z)
	_ledge_wall = ledge.wall
	_ledge_edge = edge
	_ledge_normal = normal
	is_ledge_hanging = true
	_ledge_hang_time = 0.0
	_reset_air.call()
	return true

func _try_climb_ledge() -> void:
	var radius: float = collision_shape.shape.radius * _body.global_basis.x.length()
	var landing := _queries.landing_position(_ledge_edge, _ledge_normal, radius)
	if not _queries.has_clearance(landing, _ledge_wall):
		return

	if animation_player and animation_player.has_animation("runtime/ledge_climb"):
		_start_ledge_climb(landing, animation_player.get_animation("runtime/ledge_climb").length)
	else:
		_finish_ledge_climb(landing)

func _start_ledge_climb(landing: Vector3, duration: float) -> void:
	_ledge_drop_requested = false
	_ledge_climb_from = _body.global_position
	_ledge_climb_to = landing
	_ledge_climb_elapsed = 0.0
	_ledge_climb_duration = duration
	is_ledge_climbing = true

func _update_ledge_climb(delta: float) -> void:
	_ledge_climb_elapsed += delta
	var p := clampf(_ledge_climb_elapsed / maxf(_ledge_climb_duration, 0.01), 0.0, 1.0)
	var travel := _ledge_climb_to - _ledge_climb_from
	var horizontal := Vector3(travel.x, 0.0, travel.z)
	if is_ledge_hanging:
		# Estas curvas coinciden con ledge_climb_body() en el generador de la animación.
		_body.global_position = _ledge_climb_from + horizontal * smoothstep(0.45, 1.0, p) + Vector3.UP * travel.y * smoothstep(0.0, 0.8, p)
	else:
		# Pasa hacia delante cuando los pies ya están por encima del escalón.
		var next_position := _ledge_climb_from + Vector3.UP * travel.y * smoothstep(0.0, 0.55, p) + horizontal * smoothstep(0.55, 1.0, p)
		if not is_instance_valid(_ledge_wall) or _body.move_and_collide(next_position - _body.global_position):
			_ledge_wall = null
			is_ledge_climbing = false
			return

	if p >= 1.0:
		_finish_ledge_climb(_ledge_climb_to)

func _finish_ledge_climb(landing: Vector3) -> void:
	_body.global_position = landing
	_body.velocity = Vector3.ZERO
	_ledge_wall = null
	is_ledge_hanging = false
	is_ledge_climbing = false
	_finished.call()
