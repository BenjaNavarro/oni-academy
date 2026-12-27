extends MeshInstance3D
## El Escudo de energía: una lámina ovalada delante del brazo contrario al arma. Se abre al
## levantar la guardia y se cierra al bajarla. Cuándo y dónde lo decide off_hand_pose.gd;
## lo que gasta, ability_controller.gd.

const Catalog = preload("res://scripts/player/abilities/ability_catalog.gd")

## Medio ancho y medio alto (m), centro respecto de la muñeca y cuánto se curva hacia atrás.
const HALF := Vector2(0.38, 0.60)
const CENTER := Vector3(0.0, 0.06, -0.17)
const BEND := 0.10
const CODE := "shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled;
uniform vec3 tint : source_color = vec3(0.4, 0.7, 1.0);
uniform vec2 half_size = vec2(0.38, 0.60);
uniform vec2 center = vec2(0.0, 0.06);
uniform float bend = 0.10;
uniform float raised = 0.0;
uniform float impact = 0.0;
varying vec2 at;
float cell(vec2 p) {
	p.x *= 1.1547;
	p.y += mod(floor(p.x), 2.0) * 0.5;
	p = abs(mod(p, 1.0) - 0.5);
	return abs(max(p.x * 1.5 + p.y, p.y * 2.0) - 1.0);
}
void vertex() {
	at = (VERTEX.xy - center) / half_size;
	VERTEX.z += dot(at, at) * bend;
}
void fragment() {
	float r = length(at) / max(raised, 0.01);
	if (r > 1.0) discard;
	float edge = smoothstep(0.70, 0.97, r);
	float lines = 1.0 - smoothstep(0.02, 0.14, cell(at * vec2(3.4, 5.4)));
	float pulse = 0.65 + 0.35 * sin(TIME * 4.0 - r * 7.0);
	ALBEDO = tint * (1.0 + 1.6 * impact);
	ALPHA = clamp(0.07 + 0.55 * edge + 0.22 * lines * pulse + impact * (0.35 + 0.3 * lines), 0.0, 1.0);
}"

static var _shader: Shader

var _material := ShaderMaterial.new()


func _init() -> void:
	name = "ForceShield"
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	var sheet := QuadMesh.new()
	sheet.size = HALF * 2.0
	sheet.subdivide_width = 10
	sheet.subdivide_depth = 14
	sheet.center_offset = CENTER
	mesh = sheet
	_material.shader = _shader
	_material.set_shader_parameter(&"tint", Color.from_hsv(Catalog.COLORS[Catalog.FORCE_SHIELD].h, 0.75, 1.0))
	_material.set_shader_parameter(&"half_size", HALF)
	_material.set_shader_parameter(&"center", Vector2(CENTER.x, CENTER.y))
	_material.set_shader_parameter(&"bend", BEND)
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


## `placed`: muñeca y orientación en el espacio del cuerpo. `raised` y `impact`, de 0 a 1.
func show_at(placed: Transform3D, raised: float, impact: float) -> void:
	visible = raised > 0.0
	transform = placed
	_material.set_shader_parameter(&"raised", raised)
	_material.set_shader_parameter(&"impact", impact)


## Punto (global) donde el tramo `from`-`to` atraviesa la lámina, o null si la libra.
func crossing(from: Vector3, to: Vector3) -> Variant:
	var a := to_local(from) - CENTER
	var b := to_local(to) - CENTER
	if is_equal_approx(a.z, b.z):
		return null
	var t := a.z / (a.z - b.z)
	if t < 0.0 or t > 1.0:
		return null
	var at := a.lerp(b, t)
	return to_global(at + CENTER) if (Vector2(at.x, at.y) / HALF).length() <= 1.0 else null
