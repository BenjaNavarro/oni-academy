extends Node3D
## Polvo, esquirlas y onda donde una espada se clava en el suelo. Solo es imagen: el golpe
## no alcanza a nadie más que a quien toca la hoja.

const LIFE := 0.7
const DUST := Color(0.80, 0.76, 0.68)

var _wave: MeshInstance3D
var _left := LIFE
var _force := 1.0


func play(point: Vector3, force: float) -> void:
	_force = force
	top_level = true
	global_position = point + Vector3.UP * 0.03
	_wave = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.90
	ring.outer_radius = 1.0
	_wave.mesh = ring
	_wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wave.material_override = _material(Color(DUST, 0.5))
	_wave.scale = Vector3(0.1, 0.05, 0.1)
	add_child(_wave)
	_burst(int(16 * force), _puff(), 1.5 * force, 25.0, Vector3(0, 0.6, 0))
	_burst(int(10 * force), _chip(), 3.6 * force, 55.0, Vector3(0, -9.8, 0))


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		queue_free()
		return
	var t := 1.0 - _left / LIFE
	var size := lerpf(0.10, 0.55 * _force, 1.0 - pow(1.0 - t, 3.0))
	_wave.scale = Vector3(size, 0.25, size)
	(_wave.material_override as StandardMaterial3D).albedo_color.a = 0.5 * pow(1.0 - t, 2.0)


## Bocanada de cara a la cámara, que se deshace hacia el borde.
static func _puff() -> Mesh:
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	var soft := GradientTexture2D.new()
	soft.gradient = fade
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.width = 48
	soft.height = 48
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.42
	var material := _material(Color(DUST, 0.40))
	material.albedo_texture = soft
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	quad.material = material
	return quad


static func _chip() -> Mesh:
	var chip := BoxMesh.new()
	chip.size = Vector3(0.035, 0.02, 0.028)
	chip.material = _material(Color(0.30, 0.28, 0.26))
	return chip


func _burst(count: int, piece: Mesh, speed: float, lift: float, pull: Vector3) -> void:
	var cloud := CPUParticles3D.new()
	cloud.mesh = piece
	cloud.amount = count
	cloud.one_shot = true
	cloud.explosiveness = 0.95
	cloud.lifetime = LIFE * 0.85
	# De lado, con el ángulo del chorro por encima del suelo.
	cloud.direction = Vector3.UP
	cloud.spread = 90.0 - lift * 0.5
	cloud.initial_velocity_min = speed * 0.4
	cloud.initial_velocity_max = speed
	cloud.damping_min = speed * 0.6
	cloud.damping_max = speed * 1.2
	cloud.gravity = pull
	var fade := Curve.new()
	fade.add_point(Vector2(0.0, 0.5))
	fade.add_point(Vector2(0.3, 1.0))
	fade.add_point(Vector2(1.0, 0.0))
	cloud.scale_amount_curve = fade
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cloud)
	cloud.emitting = true


static func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	return material
