extends MeshInstance3D
## Estela del golpe: una cinta que recorre el último tramo del arco del puño, el pie o
## el arma. Usa la misma trayectoria que comprueba los impactos, así que no depende de los
## cuadros dibujados: un golpe de tres cuadros deja un arco continuo.

const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")
const Strike = preload("res://scripts/player/melee/melee_strike.gd")

const STEPS := 14
## Fracción del arco que abarca la cinta.
const SPAN := 0.42
## La cinta se recoge al terminar el golpe.
const FADE := 0.08
const LIMB_WIDTH := 0.04
const THRUST_WIDTH := 0.08
const COLOR := Color(1.0, 0.98, 0.92)
const LIMB_ALPHA := 0.22
const ROD_ALPHA := 0.42

var _body: CharacterBody3D
var _melee: RefCounted
var _rod_grip: Callable
var _ribbon := ImmediateMesh.new()
var _sequence := -1
var _head := 0.0
var _left := 0.0


func setup(body: CharacterBody3D, rig: Skeleton3D, melee: RefCounted, rod_grip: Callable) -> void:
	_body = body
	_melee = melee
	_rod_grip = rod_grip
	mesh = _ribbon
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	material_override = material
	body.add_child(self)
	global_transform = Transform3D.IDENTITY
	# Con la pose del golpe ya aplicada: fuera de ahí el esqueleto vuelve a la locomoción
	# y la cinta quedaría separada del arma.
	rig.skeleton_updated.connect(_redraw)


func _process(delta: float) -> void:
	var strike: Strike = _melee.shown
	if not strike.is_busy() or strike.feint or strike.kind in [Catalog.Kind.BASH, Catalog.Kind.SHOVE] or not _melee.fluid:
		_left = 0.0
		return
	if strike.phase == Strike.Phase.ACTIVE:
		_sequence = strike.sequence
		_head = strike.active_sweep()
		_left = FADE
	elif strike.phase == Strike.Phase.RECOVER and strike.sequence == _sequence:
		_left -= delta
		if strike.rebound_from >= 0.0:
			_head = minf(_head, strike.rebound_from)
	else:
		_left = 0.0


func _redraw() -> void:
	_ribbon.clear_surfaces()
	if _left <= 0.0 or not _melee.shown.is_busy():
		return
	var strike: Strike = _melee.shown
	var fade := _left / FADE
	var tail := maxf(0.0, _head - SPAN * fade)
	if _head - tail < 0.01:
		return
	_draw_ribbon(strike, tail, fade)


func _draw_ribbon(strike: Strike, tail: float, fade: float) -> void:
	var rod := strike.kind in [Catalog.Kind.BATON, Catalog.Kind.STAFF]
	_ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in STEPS + 1:
		var t := float(i) / STEPS
		var edge := _edge(strike, rod, lerpf(tail, _head, t))
		var alpha := (ROD_ALPHA if rod else LIMB_ALPHA) * t * t * fade
		# El filo exterior brilla y la cinta se deshace hacia la mano.
		_ribbon.surface_set_color(Color(COLOR, alpha * (0.0 if rod and not strike.is_rod_thrust() else 1.0)))
		_ribbon.surface_add_vertex(edge[0])
		_ribbon.surface_set_color(Color(COLOR, alpha))
		_ribbon.surface_add_vertex(edge[1])
	_ribbon.surface_end()


## Los dos bordes de la cinta en ese punto del arco, en el mundo.
func _edge(strike: Strike, rod: bool, sweep: float) -> Array[Vector3]:
	var unit := _body.global_basis.y.length()
	if rod:
		var grip: Transform3D = strike.spin_around(_body, sweep) * (_rod_grip.call(strike, sweep) as Transform3D)
		var axis := -grip.basis.z.normalized() * float(strike.tech.reach) * unit
		if strike.is_rod_thrust():
			# La punta avanza a lo largo del arma: la cinta se abre a los lados.
			var side := _body.global_basis.x.normalized() * THRUST_WIDTH * unit
			return [grip.origin + axis - side, grip.origin + axis + side]
		return [grip.origin + axis * 0.45, grip.origin + axis]
	var center := Catalog.limb_path(strike.tech, strike.side, sweep)
	# La cinta es perpendicular al recorrido: de canto en los ganchos, de pie en los rectos.
	var width := Vector3.UP * LIMB_WIDTH
	if Catalog.travel_sign(strike.cut) == 0 and Catalog.vertical_sign(strike.cut) != 0:
		width = Vector3.RIGHT * LIMB_WIDTH
	var local := Vector3(center.x, center.y, -center.z)
	var spin := strike.spin_around(_body, sweep)
	return [spin * _body.to_global(local - width), spin * _body.to_global(local + width)]
