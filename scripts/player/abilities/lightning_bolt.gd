extends MeshInstance3D
## Rayo entre varios puntos del mundo: una cinta quebrada que cambia de forma varias veces
## antes de apagarse, con un destello donde alcanza a cada uno.

const LIFE := 0.34
## Cada cuánto cambia de forma (s).
const FLICKER := 0.045
## Metros entre quiebros y cuánto se desvían.
const STEP := 0.5
const JITTER := 0.20
const GLOW := Color(0.35, 0.70, 1.0, 0.30)
const CORE := Color(0.92, 0.98, 1.0, 1.0)
const GLOW_WIDTH := 0.13
const CORE_WIDTH := 0.028
const LIGHT := 5.0

var _path: PackedVector3Array
var _left := LIFE
var _flicker := 0.0
var _ribbon := ImmediateMesh.new()
var _lights: Array[OmniLight3D] = []
## Propio: el azar del juego no debe depender de los efectos.
var _rng := RandomNumberGenerator.new()


func play(path: PackedVector3Array) -> void:
	_path = path
	mesh = _ribbon
	top_level = true
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	material_override = material
	for i in path.size():
		var light := OmniLight3D.new()
		light.light_color = Color(0.60, 0.85, 1.0)
		light.omni_range = 5.0
		add_child(light)
		light.global_position = path[i]
		_lights.append(light)
	_redraw()


func _process(delta: float) -> void:
	_left -= delta
	_flicker -= delta
	if _left <= 0.0:
		queue_free()
		return
	for light in _lights:
		light.light_energy = LIGHT * _left / LIFE
	if _flicker <= 0.0:
		_flicker = FLICKER
		_redraw()


func _redraw() -> void:
	_ribbon.clear_surfaces()
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var fade := clampf(_left / LIFE * 1.6, 0.0, 1.0)
	for i in _path.size() - 1:
		var points := _break_up(_path[i], _path[i + 1])
		_draw_ribbon(points, camera.global_position, GLOW_WIDTH, Color(GLOW, GLOW.a * fade))
		_draw_ribbon(points, camera.global_position, CORE_WIDTH, Color(CORE, fade))
		# Una rama que se pierde en el aire.
		var fork := points[_rng.randi_range(0, points.size() - 1)]
		var way := (_path[i].direction_to(_path[i + 1]) + _scatter()).normalized()
		_draw_ribbon(_break_up(fork, fork + way * _rng.randf_range(0.5, 1.1)), camera.global_position, CORE_WIDTH * 0.7, Color(CORE, fade * 0.6))


func _break_up(from: Vector3, to: Vector3) -> PackedVector3Array:
	var steps := maxi(2, ceili(from.distance_to(to) / STEP))
	var points := PackedVector3Array([from])
	for i in range(1, steps):
		points.append(from.lerp(to, float(i) / steps) + _scatter() * JITTER)
	points.append(to)
	return points


func _scatter() -> Vector3:
	return Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))


## Cinta que siempre da la cara a la cámara.
func _draw_ribbon(points: PackedVector3Array, eye: Vector3, width: float, color: Color) -> void:
	_ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in points.size():
		var along := points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
		var side := along.cross(eye - points[i]).normalized() * width
		_ribbon.surface_set_color(color)
		_ribbon.surface_add_vertex(points[i] - side)
		_ribbon.surface_set_color(color)
		_ribbon.surface_add_vertex(points[i] + side)
	_ribbon.surface_end()
