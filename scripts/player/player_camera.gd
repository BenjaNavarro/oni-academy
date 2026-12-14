extends RefCounted
## Órbita, pitch y efectos por personaje. Player aplica el yaw devuelto al cuerpo
## y a TurnInPlace para conservar la dirección física de movimiento.

var orbit_active := false
var _host: Node3D
var _mount: Node3D
var _camera: Camera3D
var _base_fov := 65.0
var _fov_tween: Tween
var _return_tween: Tween

func setup(host: Node3D, mount: Node3D, arm: SpringArm3D, camera: Camera3D, body_rid: RID) -> void:
	_host = host
	_mount = mount
	_camera = camera
	arm.add_excluded_object(body_rid)
	_base_fov = camera.fov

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
