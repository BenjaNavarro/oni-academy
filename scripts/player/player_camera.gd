extends RefCounted
## Órbita, pitch y efectos por personaje. Player aplica el yaw devuelto al cuerpo
## y a TurnInPlace para conservar la dirección física de movimiento.

var orbit_active := false
var _host: Node3D
var _mount: Node3D
var _camera: Camera3D
var _arm: SpringArm3D
var _shoulder: float
var _arm_y: float
var _body_rid: RID
var _base_fov := 65.0
var _fov_tween: Tween
var _return_tween: Tween
## Cuánto más se abre el hombro (m).
var spread := 0.0

func setup(host: Node3D, mount: Node3D, arm: SpringArm3D, camera: Camera3D, body_rid: RID) -> void:
	_host = host
	_mount = mount
	_camera = camera
	_arm = arm
	_shoulder = arm.position.x
	_arm_y = arm.position.y
	_body_rid = body_rid
	arm.add_excluded_object(body_rid)
	_base_fov = camera.fov

## Pasa la cámara sobre el hombro derecho (+1) o izquierdo (-1). El brazo se
## desliza hasta ahí en update_shoulder.
func set_shoulder_side(side: int) -> void:
	_shoulder = absf(_shoulder) * (1.0 if side >= 0 else -1.0)

# El brazo controla la distancia hacia atrás, pero su origen también debe quedar
# libre lateralmente cuando el hombro derecho pasa al lado de una pared.
func update_shoulder(delta: float, wall_side: int) -> void:
	var target := -absf(_shoulder) * wall_side if wall_side != 0 and not orbit_active else _shoulder
	target += signf(target) * spread
	var x := move_toward(_arm.position.x, target, 5.5 * delta)
	if not is_zero_approx(x):
		var clearance := _arm.margin + 0.04
		var axis := _mount.global_basis.x * signf(x)
		var origin := _mount.global_position
		var ray := PhysicsRayQueryParameters3D.create(origin, origin + axis * (absf(x) + clearance), _arm.collision_mask, [_body_rid])
		var hit := _mount.get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			x = signf(x) * maxf(0.0, origin.distance_to(hit.position) / axis.length() - clearance)
	_arm.position.x = x

## Acompañar la altura del torso sin cambiar la distancia ni la inclinación.
func follow_vault_height(drop: float) -> void:
	_arm.position.y = _arm_y + drop * 0.78

## Entregar al cuerpo el ángulo de órbita al aterrizar. La vista permanece
## en el mismo rumbo, incluso si estaba volviendo de una órbita anterior.
func take_orbit_yaw() -> float:
	if _return_tween and _return_tween.is_valid():
		_return_tween.kill()
	orbit_active = false
	var yaw := _mount.rotation.y
	_mount.rotation.y = 0.0
	return yaw

## El cuerpo ha girado de golpe `yaw` radianes hacia atrás: la vista se queda donde
## estaba y lo sigue suavemente.
func absorb_yaw(yaw: float) -> void:
	if _return_tween and _return_tween.is_valid():
		_return_tween.kill()
	_mount.rotation.y = wrapf(_mount.rotation.y + yaw, -PI, PI)
	if not orbit_active:
		_return_tween = _host.create_tween().set_trans(Tween.TRANS_SINE)
		_return_tween.tween_property(_mount, "rotation:y", 0.0, 0.25)

func handle_input(event: InputEvent, uses_device: bool, sensitivity: float, can_rotate: bool) -> float:
	if not uses_device:
		return 0.0
	if event.is_action_pressed("free_cam") and not event.is_echo():
		toggle_orbit()
		return 0.0
	var body_yaw := 0.0
	if event is InputEventMouseMotion:
		if orbit_active:
			_mount.rotation.y = wrapf(_mount.rotation.y - event.relative.x * sensitivity, -PI, PI)
		elif can_rotate:
			body_yaw = -float(event.relative.x) * sensitivity
		_mount.rotation.x = clampf(_mount.rotation.x - event.relative.y * sensitivity, -1.2, 1.2)
	return body_yaw

func toggle_orbit() -> void:
	orbit_active = not orbit_active
	if _return_tween and _return_tween.is_valid():
		_return_tween.kill()
	if not orbit_active:
		_return_tween = _host.create_tween().set_trans(Tween.TRANS_SINE)
		_return_tween.tween_property(_mount, "rotation:y", 0.0, 0.2)

## Cierra un poco el campo de visión al conectar. No mueve la mira.
func pulse(degrees: float, time := 0.12) -> void:
	if _camera == null or (_fov_tween and _fov_tween.is_running() and _camera.fov > _base_fov):
		return
	if _fov_tween and _fov_tween.is_valid():
		_fov_tween.kill()
	_camera.fov = _base_fov - degrees
	_fov_tween = _host.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_fov_tween.tween_property(_camera, "fov", _base_fov, time)

func play_bhop_feedback(timing: String, chain_count: int, crouching: bool) -> void:
	if timing == "perfect" and _camera != null:
		if _fov_tween and _fov_tween.is_valid():
			_fov_tween.kill()
		_fov_tween = _host.create_tween()
		var boost_fov: float = _base_fov + 10.0 + minf(chain_count * 2.0, 10.0)
		_fov_tween.tween_property(_camera, "fov", boost_fov, 0.1)
		_fov_tween.tween_property(_camera, "fov", _base_fov, 0.3)
	if _mount != null:
		var bump := _host.create_tween()
		var start_y := _mount.position.y
		var target_y := 1.5 if not crouching else 1.2
		bump.tween_property(_mount, "position:y", start_y - 0.1, 0.05)
		bump.tween_property(_mount, "position:y", target_y, 0.1)

func animate_stance(tween: Tween, camera_y: float) -> void:
	# Comparte la cancelación y duración del tween físico de postura.
	tween.tween_property(_mount, "position:y", camera_y, 0.1)
