extends RefCounted
## Postura física y consulta de espacio. El tween conserva el movimiento de cámara.

var crouching := false
var prone := false
var wants_uncrouch := false
var default_height := 2.0
var crouch_height := 1.45
var prone_height := 0.7
var tween: Tween
var _body: CharacterBody3D
var _shape: CollisionShape3D
var _animate_camera: Callable

func setup(body: CharacterBody3D, shape: CollisionShape3D, animate_camera: Callable) -> void:
	_body = body
	_shape = shape
	_animate_camera = animate_camera
	# La altura cambia en ejecución: no puede compartirse entre instancias/bots.
	_shape.shape = _shape.shape.duplicate()
	default_height = _shape.shape.height

func apply_crouch(crouched: bool) -> void:
	var height := crouch_height if crouched else default_height
	apply(height, height * 0.5, 1.2 if crouched else 1.5)

func apply(height: float, center_y: float, camera_y: float) -> void:
	if tween and tween.is_valid():
		tween.kill()
	tween = _body.create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	tween.tween_property(_shape.shape, "height", height, 0.1)
	tween.tween_property(_shape, "position:y", center_y, 0.1)
	_animate_camera.call(tween, camera_y)

func can_fit(height: float) -> bool:
	var target_shape := CylinderShape3D.new()
	target_shape.radius = _shape.shape.radius * _body.global_basis.x.length()
	target_shape.height = height * _body.global_basis.y.length()
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = target_shape
	query.transform = Transform3D(Basis.IDENTITY, _body.global_position + _body.global_basis.y * (height * 0.5) + Vector3.UP * 0.02)
	query.collision_mask = _body.collision_mask
	query.exclude = [_body.get_rid()]
	return _body.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()
