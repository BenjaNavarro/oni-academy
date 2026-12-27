extends MeshInstance3D
## Chispas que recorren el cuerpo de quien está aturdido por un relámpago. Desaparecen
## cuando vuelve en sí o si algo lo tira antes.

const COLOR := Color(0.62, 0.88, 1.0)
## Cada cuánto cambian de sitio (s), cuántas hay y su grosor (m).
const FLICKER := 0.05
const ARCS := 5
const WIDTH := 0.011
## Del eje del cuerpo a la chispa, y la franja de altura que ocupan (m, escala 1).
const RADIUS := 0.27
const LOW := 0.35
const HIGH := 1.75

var _target: CharacterBody3D
var _flicker := 0.0
var _shapes := ImmediateMesh.new()
var _light := OmniLight3D.new()
## Propio: el azar del juego no debe depender de los efectos.
var _rng := RandomNumberGenerator.new()


func follow(target: CharacterBody3D) -> void:
	_target = target
	mesh = _shapes
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = COLOR
	material_override = material
	_light.light_color = COLOR
	_light.omni_range = 2.4
	_light.position = Vector3.UP * 1.2
	add_child(_light)


func _process(delta: float) -> void:
	if not is_instance_valid(_target) or not _target.is_dazed or _target.is_knocked_down:
		queue_free()
		return
	_flicker -= delta
	if _flicker <= 0.0:
		_flicker = FLICKER
		_redraw()


func _redraw() -> void:
	_shapes.clear_surfaces()
	_light.light_energy = _rng.randf_range(0.3, 1.3)
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := to_local(camera.global_position)
	# Agachado las chispas bajan con él.
	var tall: float = _target.collision_shape.shape.height / 2.0
	_shapes.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in ARCS:
		var angle := _rng.randf() * TAU
		var height := _rng.randf_range(LOW, HIGH) * tall
		var before := _around(angle, height)
		var before_side := Vector3.ZERO
		for step in 5:
			angle += _rng.randf_range(-0.7, 0.7)
			height = clampf(height + _rng.randf_range(-0.22, 0.22), LOW * tall, HIGH * tall)
			var at := _around(angle, height)
			var side := (at - before).cross(eye - at).normalized() * WIDTH
			for corner: Vector3 in [before - before_side, before + before_side, at + side, before - before_side, at + side, at - side]:
				_shapes.surface_add_vertex(corner)
			before = at
			before_side = side
	_shapes.surface_end()


func _around(angle: float, height: float) -> Vector3:
	return Vector3(cos(angle), 0.0, sin(angle)) * RADIUS * _rng.randf_range(0.8, 1.2) + Vector3.UP * height
