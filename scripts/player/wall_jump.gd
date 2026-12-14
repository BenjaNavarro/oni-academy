extends RefCounted
## Impulso, bloqueo breve y memoria de la última cara por personaje.
const WALL_JUMP_CONTROL_LOCK := 0.16
var _wall_jump_control_remaining: float = 0.0
var _wall_jump_animation_remaining: float = 0.0
var _wall_jump_clip: String = "wall_jump_front"
var _wall_jump_model_yaw: float = 0.0
var _last_wall_jump_normal: Vector3 = Vector3.ZERO
var _last_wall_jump_point: Vector3 = Vector3.ZERO

func tick(delta: float) -> void:
	_wall_jump_control_remaining = maxf(_wall_jump_control_remaining - delta, 0.0)
	_wall_jump_animation_remaining = maxf(_wall_jump_animation_remaining - delta, 0.0)

func landed() -> void:
	_wall_jump_animation_remaining = 0.0
	_wall_jump_control_remaining = 0.0
	_last_wall_jump_normal = Vector3.ZERO

func launch(_body: CharacterBody3D, wall: Dictionary, move: Vector2, incoming_velocity: Vector3, wall_jump_up_speed: float, wall_jump_push_speed: float, animation_player: AnimationPlayer) -> bool:
	_last_wall_jump_normal = wall.normal
	_last_wall_jump_point = wall.position
	var away := Vector3(_last_wall_jump_normal.x, 0.0, _last_wall_jump_normal.z).normalized()
	var input_direction := move
	# Mide la dirección de entrada contra la cara real, aunque el personaje esté de lado.
	var world_input := _body.global_basis.x.normalized() * input_direction.x + _body.global_basis.z.normalized() * input_direction.y
	var jump_straight_up := world_input.dot(away) < -0.5
	var incoming := Vector3(incoming_velocity.x, 0.0, incoming_velocity.z)
	_body.velocity = Vector3.UP * wall_jump_up_speed
	_wall_jump_control_remaining = WALL_JUMP_CONTROL_LOCK
	_wall_jump_model_yaw = _body.rotation.y

	if jump_straight_up:
		_wall_jump_clip = "wall_jump_up"
		_wall_jump_animation_remaining = animation_player.get_animation("runtime/wall_jump_up").length
		return true

	var tangent := (incoming.slide(away) * 0.5).limit_length(wall_jump_push_speed * 0.5)
	_body.velocity += away * wall_jump_push_speed + tangent
	var wall_direction := _body.global_basis.inverse() * -away
	if absf(wall_direction.x) > absf(wall_direction.z):
		_wall_jump_clip = "wall_jump_left" if wall_direction.x < 0.0 else "wall_jump_right"
	else:
		_wall_jump_clip = "wall_jump_front" if wall_direction.z < 0.0 else "wall_jump_back"
	_wall_jump_animation_remaining = animation_player.get_animation("runtime/" + _wall_jump_clip).length
	return true
