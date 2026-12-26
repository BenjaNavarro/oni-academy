extends RefCounted
## Aspecto de quien se hizo invisible: solo queda el contorno, también de lo que lleva en
## las manos y a la espalda. No toca `visible`, que decide si el escudo para las balas.

const CODE := "shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, unshaded, shadows_disabled;
uniform vec3 tint : source_color = vec3(0.50, 0.95, 0.87);
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = tint;
	ALPHA = mix(0.05, 0.60, rim);
}"

static var _material: ShaderMaterial

var _body: Node3D
## Mallas tapadas: [malla, la sombra que daba]. Una lista y no un diccionario: cambiar de
## arma libera mallas, y con varias claves liberadas recorrerlo puede no terminar nunca.
var _covered: Array[Array] = []


func start(body: Node3D) -> void:
	_body = body
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = Shader.new()
		_material.shader.code = CODE
	cover()


## También lo que saque o recoja mientras dura.
func cover() -> void:
	for mesh: MeshInstance3D in _body.find_children("*", "MeshInstance3D", true, false):
		# Las estelas y los destellos traen su propio material.
		if mesh.material_override == null:
			_covered.append([mesh, mesh.cast_shadow])
			mesh.material_override = _material
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func stop() -> void:
	for entry in _covered:
		if is_instance_valid(entry[0]) and entry[0].material_override == _material:
			entry[0].material_override = null
			entry[0].cast_shadow = entry[1]
	_covered.clear()
