extends MeshInstance3D
## Lo que envuelve la mano secundaria mientras hay un poder elegido: chispas con el
## relámpago, luz verde que sube con la curación, y así con cada uno. Con poca concentración
## se apaga casi del todo y al usarlo se aviva. No decide nada: ver `aura` en
## ability_controller.gd.

const Catalog = preload("res://scripts/player/abilities/ability_catalog.gd")

## Brillo sin concentración para lanzarlo, en reposo y en uso.
const FAINT := 0.22
const CALM := 0.65
const VIVID := 1.25
## Rapidez con que cambia de brillo (por segundo).
const FADE := 5.0
## Del hueso de la muñeca al centro de la mano, y tamaño del resplandor (m, escala 1).
const PALM := 0.085
const GLOW := 0.24
const DISC_SIDES := 18
const LIGHT_RANGE := 1.6
const LIGHT_ENERGY := 0.28
## Los colores del menú son claros: sumados a la piel darían blanco.
const SATURATION := 1.75
## Cada cuánto cambian de forma las chispas (s).
const FLICKER := 0.05
const SPARKS := 7

var _body: CharacterBody3D
var _rig: Skeleton3D
var _hands: Array[int] = []
var _shapes := ImmediateMesh.new()
var _light := OmniLight3D.new()
var _shown: StringName = &""
var _power := 0.0
var _time := 0.0
var _flicker := 0.0
var _crackle := 1.0
## Chispas del momento, en metros alrededor de la mano.
var _sparks: Array[PackedVector3Array] = []
## Propio: el azar del juego no debe depender de los efectos.
var _rng := RandomNumberGenerator.new()
var _eye := Vector3.ZERO
var _center := Vector3.ZERO
var _unit := 1.0


func setup(body: CharacterBody3D, rig: Skeleton3D) -> void:
	_body = body
	_rig = rig
	for prefix in ["mixamorig_Left", "mixamorig_Right"]:
		_hands.append(rig.find_bone(prefix + "Hand"))
	name = "HandAura"
	mesh = _shapes
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	material_override = material
	_light.shadow_enabled = false
	_light.visible = false
	add_child(_light)
	body.add_child(self)
	global_transform = Transform3D.IDENTITY
	# Con el brazo ya colocado.
	rig.skeleton_updated.connect(_redraw)


func _process(delta: float) -> void:
	_time += delta
	var wanted: StringName = _body.abilities.aura
	var goal := 0.0
	if wanted == _shown and wanted != &"":
		goal = VIVID if _body.abilities.aura_active else (CALM if _body.abilities.is_affordable(wanted) else FAINT)
	_power = move_toward(_power, goal, FADE * delta)
	# El color cambia con la mano apagada.
	if _power <= 0.0:
		_shown = wanted
	_flicker -= delta
	if _flicker <= 0.0:
		_flicker = FLICKER
		_crackle = _rng.randf_range(0.45, 1.3)
		_scatter_sparks()


static func tint(id: StringName) -> Color:
	var color: Color = Catalog.COLORS[id]
	return Color.from_hsv(color.h, minf(1.0, color.s * SATURATION), 1.0)


func _redraw() -> void:
	_shapes.clear_surfaces()
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	_light.visible = _power > 0.0 and _shown != &"" and camera != null
	if not _light.visible:
		return
	_unit = _body.global_basis.x.length()
	_eye = camera.global_position
	var bone := (_rig.global_transform * _rig.get_bone_global_pose(_hands[0 if _body._off_hand_pose.side < 0 else 1])).orthonormalized()
	_center = bone * Vector3(0.0, PALM * _unit, 0.0)
	var color := tint(_shown)
	var beat := _crackle if _shown == Catalog.LIGHTNING else 1.0 + 0.18 * sin(_time * 3.4)
	_light.global_position = _center + (_eye - _center).normalized() * 0.1 * _unit
	_light.light_color = color
	_light.omni_range = LIGHT_RANGE * _unit
	_light.light_energy = LIGHT_ENERGY * _power * beat
	_shapes.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_disc(Vector3.ZERO, GLOW * (0.85 + 0.2 * _power), Color(color, 0.42 * _power * lerpf(1.0, beat, 0.5)))
	_disc(Vector3.ZERO, 0.11, Color(color, 0.38 * _power * beat))
	match _shown:
		Catalog.LIGHTNING:
			for spark in _sparks:
				_ribbon(spark, 0.017, Color(color, 0.60 * _power))
				_ribbon(spark, 0.0050, Color(0.94, 0.99, 1.0, minf(1.0, 1.3 * _power)))
		Catalog.HEAL:
			_motes(color)
		Catalog.MIND_TRICK:
			for turn in 3:
				_ribbon(_spiral(TAU * turn / 3.0), 0.007, Color(color, 0.75 * _power))
		Catalog.INVISIBILITY:
			for i in 6:
				var drift := _time * 0.55 + i * 1.7
				_disc(Vector3(sin(drift), 0.7 * sin(drift * 1.3 + i), cos(drift * 0.8)) * 0.085, 0.075,
					Color(color, 0.20 * _power * (0.6 + 0.4 * sin(drift * 2.0))))
		Catalog.FORCE_SHIELD:
			# Un hexágono que gira despacio con otro más pequeño dentro.
			for size: float in [0.13, 0.075]:
				_ribbon(_hexagon(size), 0.006, Color(color, 0.85 * _power))
		Catalog.SUPER_DASH:
			# Rachas que pasan de largo, más juntas cuanto más cargado.
			for i in 5:
				_ribbon(_gust(i, 1.0 + _body.abilities.dash.charge), 0.007, Color(color, 0.85 * _power))
		Catalog.TELEKINESIS:
			for tilt: float in [0.55, -0.85]:
				_ribbon(_ring(tilt), 0.0055, Color(color, 0.85 * _power))
	_shapes.surface_end()


## Arcos cortos que saltan de un punto a otro de la mano; alguno se escapa al aire.
func _scatter_sparks() -> void:
	_sparks.clear()
	if _shown != Catalog.LIGHTNING or _power <= 0.0:
		return
	var count := SPARKS if _power > FAINT + 0.05 else 1
	for i in count + (3 if _power > CALM + 0.05 else 0):
		var from := _direction() * 0.055
		var to := (from.normalized() + _direction() * 0.9).normalized() * _rng.randf_range(0.13, 0.28)
		var points := PackedVector3Array([from])
		for step in range(1, 5):
			points.append(from.lerp(to, step / 5.0) + _direction() * 0.028)
		points.append(to)
		_sparks.append(points)


func _direction() -> Vector3:
	return Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)).normalized()


## Motas que suben girando alrededor de la mano.
func _motes(color: Color) -> void:
	for i in 12:
		var life := fposmod(_time * (0.55 + 0.05 * (i % 4)) + i * 0.381, 1.0)
		var angle := i * 2.4 + _time * 1.6
		var out := 0.05 + 0.05 * sin(PI * life)
		var at := Vector3(cos(angle) * out, lerpf(-0.07, 0.20, life), sin(angle) * out)
		var alpha := sin(PI * life) * _power
		_disc(at, 0.034, Color(color, 0.75 * alpha))
		_disc(at, 0.011, Color(0.90, 1.0, 0.85, minf(1.0, alpha)))


func _spiral(phase: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in 12:
		var t := i / 11.0
		var angle := phase + t * 3.6 - _time * 2.6
		points.append(Vector3(cos(angle), 0.45 * sin(angle * 0.5 + phase), sin(angle)) * lerpf(0.03, 0.125, t))
	return points


func _gust(i: int, pace: float) -> PackedVector3Array:
	var at := fposmod(_time * 2.2 * pace + i * 0.37, 1.0)
	var around := i * 2.5
	var forward: Vector3 = -_body.global_basis.z.normalized()
	var aside := forward.cross(Vector3.UP).normalized() * cos(around) * 0.07 + Vector3.UP * sin(around) * 0.07
	var points := PackedVector3Array()
	for step in 4:
		points.append(aside + forward * (0.20 - 0.36 * at - 0.05 * step))
	return points


func _ring(tilt: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	var tilted := Basis(Vector3.UP, _time * 2.2 * signf(tilt)) * Basis(Vector3.RIGHT, tilt)
	for i in 25:
		points.append(tilted * Vector3(cos(TAU * i / 24.0), 0.0, sin(TAU * i / 24.0)) * 0.115)
	return points


## De cara a la cámara.
func _hexagon(size: float) -> PackedVector3Array:
	var toward := (_eye - _center).normalized()
	var right := (Vector3.UP if absf(toward.y) < 0.95 else Vector3.RIGHT).cross(toward).normalized()
	var up := toward.cross(right)
	var points := PackedVector3Array()
	for i in 7:
		var angle := TAU * (i % 6) / 6.0 + _time * 0.7
		points.append((right * cos(angle) + up * sin(angle)) * size)
	return points


## Mancha de luz de cara a la cámara, que se deshace hacia el borde.
func _disc(at: Vector3, radius: float, color: Color) -> void:
	var middle := _center + at * _unit
	var toward := (_eye - middle).normalized()
	var right := (Vector3.UP if absf(toward.y) < 0.95 else Vector3.RIGHT).cross(toward).normalized() * radius * _unit
	var up := toward.cross(right)
	var rim := Color(color, 0.0)
	for i in DISC_SIDES:
		var a := TAU * i / DISC_SIDES
		var b := TAU * (i + 1) / DISC_SIDES
		_vertex(middle, color)
		_vertex(middle + right * cos(a) + up * sin(a), rim)
		_vertex(middle + right * cos(b) + up * sin(b), rim)


## Cinta de cara a la cámara, más fina en las puntas.
func _ribbon(points: PackedVector3Array, width: float, color: Color) -> void:
	var last := points.size() - 1
	var before := Vector3.ZERO
	var before_side := Vector3.ZERO
	for i in points.size():
		var at := _center + points[i] * _unit
		var along := points[mini(i + 1, last)] - points[maxi(i - 1, 0)]
		var thin := 1.0 if points[0].is_equal_approx(points[last]) else lerpf(1.0, 0.25, float(i) / last)
		var side := along.cross(_eye - at).normalized() * width * _unit * thin
		if i > 0:
			for corner: Vector3 in [before - before_side, before + before_side, at + side, before - before_side, at + side, at - side]:
				_vertex(corner, color)
		before = at
		before_side = side


func _vertex(at: Vector3, color: Color) -> void:
	_shapes.surface_set_color(color)
	_shapes.surface_add_vertex(at)
