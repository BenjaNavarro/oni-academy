extends Node3D
## Zona segura de «Último en pie»: un círculo que espera, se cierra hacia otro más pequeño
## dentro de él y vuelve a esperar, hasta desaparecer. Fuera se pierde vida. Solo cuenta la
## distancia en planta: da igual a qué altura se esté.

## `wait` y `close`: segundos de aviso y de cierre. `radius`: tamaño final, como parte del
## inicial. `damage`: vida por segundo que se pierde fuera desde que empieza la fase.
const PHASES := [
	{"wait": 20.0, "close": 30.0, "radius": 0.58, "damage": 1.5},
	{"wait": 20.0, "close": 25.0, "radius": 0.34, "damage": 2.5},
	{"wait": 18.0, "close": 20.0, "radius": 0.18, "damage": 4.0},
	{"wait": 12.0, "close": 15.0, "radius": 0.08, "damage": 7.0},
	{"wait": 12.0, "close": 15.0, "radius": 0.0, "damage": 12.0},
]
## Radio (m) para el que están pensados los tiempos; en un mapa menor todo va más deprisa.
const FULL_SIZE := 58.0
const FASTEST := 0.6
const HEIGHT := 70.0
const COLOR := Color("8a7bff")
const SHADER := "
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tint : source_color;
uniform float radius = 50.0;
uniform float tall = 70.0;
varying float height;
void vertex() { height = VERTEX.y + tall * 0.5; }
void fragment() {
	float around = UV.x * 6.2831853 * radius;
	float bars = smoothstep(0.93, 1.0, abs(fract(around / 3.0) * 2.0 - 1.0));
	float waves = smoothstep(0.90, 1.0, abs(fract(height / 3.0 - TIME * 0.25) * 2.0 - 1.0));
	ALBEDO = tint;
	ALPHA = (0.16 + 0.4 * max(bars, waves)) * (1.0 - smoothstep(4.0, tall * 0.6, height));
}
"

signal phase_changed

var center := Vector2.ZERO
var radius := 1.0
var next_center := Vector2.ZERO
var next_radius := 1.0
var phase := 0
## Se está cerrando; si no, avisa de dónde va a quedar.
var closing := false
## Segundos hasta que empieza a cerrarse o termina de hacerlo.
var time_left := 0.0
## Ya no queda zona.
var is_closed: bool:
	get:
		return phase >= PHASES.size()
var damage: float:
	get:
		return PHASES[mini(phase, PHASES.size() - 1)].damage

var _full := 1.0
var _pace := 1.0
var _from_center := Vector2.ZERO
var _from_radius := 1.0
## Lleva un punto del plano a uno que se pueda pisar.
var _settle: Callable
var _wall := MeshInstance3D.new()
var _material := ShaderMaterial.new()


func _ready() -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = HEIGHT
	mesh.cap_top = false
	mesh.cap_bottom = false
	mesh.radial_segments = 96
	mesh.rings = 1
	var shader := Shader.new()
	shader.code = SHADER
	_material.shader = shader
	_material.set_shader_parameter(&"tint", COLOR)
	_material.set_shader_parameter(&"tall", HEIGHT)
	mesh.material = _material
	_wall.mesh = mesh
	_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wall)
	_show()


## Empieza cubriendo `full` metros alrededor del centro del mapa.
func begin(full: float, settle: Callable) -> void:
	_full = full
	_settle = settle
	_pace = clampf(full / FULL_SIZE, FASTEST, 1.0)
	center = Vector2.ZERO
	radius = full
	_start_phase(0)
	_show()


func tick(delta: float) -> void:
	if is_closed:
		return
	time_left -= delta
	if closing:
		var part := clampf(1.0 - time_left / (float(PHASES[phase].close) * _pace), 0.0, 1.0)
		center = _from_center.lerp(next_center, part)
		radius = lerpf(_from_radius, next_radius, part)
		_show()
		if time_left <= 0.0:
			_start_phase(phase + 1)
	elif time_left <= 0.0:
		closing = true
		time_left = float(PHASES[phase].close) * _pace
		_from_center = center
		_from_radius = radius
		phase_changed.emit()


## Metros que faltan para salirse de la zona; negativo, los que hay hasta entrar.
func margin(place: Vector3) -> float:
	return radius - center.distance_to(Vector2(place.x, place.z))


## Lo mismo con la zona que quedará al cerrarse.
func next_margin(place: Vector3) -> float:
	return next_radius - next_center.distance_to(Vector2(place.x, place.z))


## Segundos hasta que la zona termine de cerrarse.
func time_to_close() -> float:
	return time_left if closing or is_closed else time_left + float(PHASES[phase].close) * _pace


func _start_phase(index: int) -> void:
	phase = index
	closing = false
	if is_closed:
		time_left = 0.0
	else:
		time_left = float(PHASES[phase].wait) * _pace
		next_radius = _full * float(PHASES[phase].radius)
		next_center = _pick_center()
	phase_changed.emit()


## Al azar, siempre dentro de la zona actual y sobre algo que se pueda pisar.
func _pick_center() -> Vector2:
	var room := radius - next_radius
	for i in 12:
		var place := center + Vector2.from_angle(randf() * TAU) * room * sqrt(randf())
		var stood: Vector3 = _settle.call(Vector3(place.x, 0.0, place.y))
		var found := Vector2(stood.x, stood.z)
		if found.distance_to(center) <= room:
			return found
	return center


func _show() -> void:
	_wall.position = Vector3(center.x, HEIGHT * 0.5 - 16.0, center.y)
	_wall.scale = Vector3(maxf(radius, 0.01), 1.0, maxf(radius, 0.01))
	_wall.visible = radius > 0.05
	_material.set_shader_parameter(&"radius", roundf(maxf(radius, 1.0) * TAU / 3.0) * 3.0 / TAU)
