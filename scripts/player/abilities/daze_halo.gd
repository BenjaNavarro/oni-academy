extends Node3D
## Anillos violetas que giran sobre la cabeza de quien está aturdido por el truco mental.
## Desaparecen cuando vuelve en sí, o si algo lo tira antes.

const COLOR := Color(0.72, 0.45, 1.0)
const LIFT := 0.24
const FADE_IN := 0.2

var _target: CharacterBody3D
var _time := 0.0
var _rings: Array[MeshInstance3D] = []


func follow(target: CharacterBody3D) -> void:
	_target = target
	top_level = true
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_color = Color(COLOR, 0.85)
	for radius in [0.23, 0.15]:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = radius
		torus.outer_radius = radius + 0.022
		ring.mesh = torus
		ring.material_override = material
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		_rings.append(ring)
	var light := OmniLight3D.new()
	light.light_color = COLOR
	light.light_energy = 0.8
	light.omni_range = 1.6
	add_child(light)
	_place()


func _process(delta: float) -> void:
	if not is_instance_valid(_target) or not _target.is_dazed or _target.is_knocked_down:
		queue_free()
		return
	_time += delta
	_place()


func _place() -> void:
	global_position = _target.head_position() + Vector3.UP * LIFT
	scale = Vector3.ONE * smoothstep(0.0, FADE_IN, _time + 0.02)
	for i in _rings.size():
		_rings[i].rotation = Vector3(0.35 * sin(_time * 3.0 + i * 2.0), _time * 4.0, 0.35 * cos(_time * 3.4 + i * 2.0))
