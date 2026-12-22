extends SkeletonModifier3D
## IK de pies. Cada pie busca el suelo bajo su tobillo y se apoya a su altura;
## si un pie queda más abajo que el cuerpo, la cadera baja para que llegue. El pie
## se inclina con la normal del suelo. Un pie sin suelo debajo queda a la altura
## del cuerpo; si ninguno de los dos lo tiene, `edge_slip.gd` hace caer al personaje.
##
## Los raycasts se hacen en el paso de física (`update_ground`) con las posiciones
## animadas del paso de dibujo anterior; aquí solo se suaviza y se aplica al rig.
## Distancias en metros para un personaje de escala 1; se multiplican por la escala
## del cuerpo.

const BeamBalance = preload("res://scripts/player/beam_balance.gd")
## En la viga, cuánto se abre la rodilla hacia afuera respecto del frente.
const BEAM_KNEE_OUTWARD := 0.2

## Altura máxima a la que sube un pie sobre el origen del cuerpo.
const MAX_STEP_UP := 0.45
## Máximo que baja un pie (y la cadera) bajo el origen del cuerpo.
const MAX_DROP := 0.5
const STAIR_RAMP_LAYER := preload("res://scripts/stairs.gd").RAMP_LAYER
## Inclinación máxima del pie para seguir la normal.
const MAX_FOOT_TILT := deg_to_rad(30.0)
const BLEND_TIME := 0.15
const HEIGHT_RESPONSE := 16.0
const NORMAL_RESPONSE := 12.0

var _body: CharacterBody3D
var _beam: BeamBalance
var _rig: Skeleton3D
var _hips := -1
var _combat_weight := 0.0
var _lead := 1.0
var _support_shift := 0.0
## [izquierda, derecha]; cada una [muslo, rodilla, tobillo].
var _legs: Array = [[], []]

# Escrito al modificar el rig: tobillo animado en el mundo, antes de la IK.
var _anim_ankle: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _has_anim := false

# Escrito en física.
var _enabled := false
var _target_offset: Array[float] = [0.0, 0.0]
var _target_normal: Array[Vector3] = [Vector3.UP, Vector3.UP]
## Útil para depurar y para pruebas: el pie tiene suelo debajo.
var supported: Array[bool] = [false, false]
## En este paso se buscó suelo bajo ambos pies (`supported` es válido).
var probed := false

# Suavizado al aplicar.
var _weight := 0.0
var _offset: Array[float] = [0.0, 0.0]
var _normal: Array[Vector3] = [Vector3.UP, Vector3.UP]


func setup(body: CharacterBody3D, rig: Skeleton3D, beam: BeamBalance) -> void:
	_body = body
	_beam = beam
	_rig = rig
	_hips = rig.find_bone("mixamorig_Hips")
	var sides := ["Left", "Right"]
	for i in 2:
		_legs[i] = [rig.find_bone("mixamorig_" + sides[i] + "UpLeg"),
			rig.find_bone("mixamorig_" + sides[i] + "Leg"),
			rig.find_bone("mixamorig_" + sides[i] + "Foot")]
	active = _hips >= 0 and not -1 in _legs[0] and not -1 in _legs[1]
	influence = 1.0
	rig.add_child(self)


## Cambiar la base antes de sondear el suelo mantiene los pies sobre peldaños
## de distinta altura. Al patear el peso pasa al pie que sigue en el suelo.
func combat_stance(delta: float, weight: float, lead: float, support: float) -> void:
	_combat_weight = move_toward(_combat_weight, weight, delta * 6.0)
	_lead = lead
	_support_shift = move_toward(_support_shift, support, delta * 8.0)


func reset_pose() -> void:
	_combat_weight = 0.0
	_support_shift = 0.0
	_enabled = false
	_weight = 0.0
	for i in 2:
		_offset[i] = 0.0
		_target_offset[i] = 0.0
		_normal[i] = Vector3.UP
		_target_normal[i] = Vector3.UP
		supported[i] = false


## Una vez por paso de física, después de move_and_slide.
## `grounded`: los pies deben apoyarse.
func update_ground(grounded: bool) -> void:
	_enabled = grounded and active
	probed = false
	for i in 2:
		_target_offset[i] = 0.0
		_target_normal[i] = Vector3.UP
		supported[i] = false
	if not _enabled or not _has_anim:
		return
	var s := _body.global_basis.y.length()
	var space := _body.get_world_3d().direct_space_state
	var base_y := _body.global_position.y
	probed = true
	for i in 2:
		var hit := _probe(space, _anim_ankle[i], base_y, s)
		if hit.is_empty():
			continue
		supported[i] = true
		_target_offset[i] = clampf(hit.position.y - base_y, -MAX_DROP * s, MAX_STEP_UP * s)
		var normal: Vector3 = hit.normal
		if normal.y > 0.2:
			_target_normal[i] = normal.normalized()

 
func _probe(space: PhysicsDirectSpaceState3D, at: Vector3, base_y: float, s: float) -> Dictionary:
	var from := Vector3(at.x, base_y + MAX_STEP_UP * s, at.z)
	var to := Vector3(at.x, base_y - MAX_DROP * s, at.z)
	# Las rampas de escalera solo sostienen el cuerpo: los pies buscan los peldaños.
	var query := PhysicsRayQueryParameters3D.create(from, to, _body.collision_mask & ~STAIR_RAMP_LAYER, [_body.get_rid()])
	var hit := space.intersect_ray(query)
	# Otros personajes no sirven de apoyo para los pies.
	if not hit.is_empty() and hit.collider is Node and (hit.collider as Node).is_in_group(&"characters"):
		return {}
	return hit


func _process_modification_with_delta(delta: float) -> void:
	if _body == null or _rig == null:
		return
	var rig_xf := _rig.global_transform
	var to_rig := rig_xf.affine_inverse()
	for i in 2:
		var ankle := rig_xf * _rig.get_bone_global_pose(_legs[i][2]).origin
		if _beam.active:
			ankle = _beam.foot_target(_body, ankle, i)
		elif _combat_weight > 0.0:
			var side := -1.0 if i == 0 else 1.0
			var guard := _body.to_global(Vector3(side * 0.19, 0, -side * _lead * 0.23))
			guard.y = ankle.y
			ankle = ankle.lerp(guard, _combat_weight)
		_anim_ankle[i] = ankle
	_has_anim = true

	_weight = move_toward(_weight, 1.0 if _enabled else 0.0, delta / BLEND_TIME)
	var height_k := 1.0 - exp(-HEIGHT_RESPONSE * delta)
	var normal_k := 1.0 - exp(-NORMAL_RESPONSE * delta)
	for i in 2:
		_offset[i] = lerpf(_offset[i], _target_offset[i], height_k)
		# Si el pie ya está alineado, slerp intentaría normalizar un eje casi nulo.
		var goal := _target_normal[i]
		if _normal[i].is_equal_approx(goal):
			_normal[i] = goal
		else:
			_normal[i] = _normal[i].slerp(goal, normal_k).normalized()
	if _weight <= 0.0001:
		return

	var w := _weight
	# La cadera solo baja: el cuerpo ya descansa sobre el apoyo más alto.
	var drop := minf(0.0, minf(_offset[0], _offset[1])) * w
	var foot_world: Array[Basis] = []
	for i in 2:
		foot_world.append((rig_xf * _rig.get_bone_global_pose(_legs[i][2])).basis)

	var hips := rig_xf * _rig.get_bone_global_pose(_hips)
	hips.origin += Vector3.UP * drop
	if not _beam.active:
		hips.origin += _body.global_basis * Vector3(_support_shift * 0.14, -0.075, 0) * _combat_weight * w
	_rig.set_bone_global_pose(_hips, to_rig * hips)

	for i in 2:
		var leg: Array = _legs[i]
		# El objetivo se guardó antes de bajar la cadera y coincide con el sondeo.
		var target := _anim_ankle[i] + Vector3.UP * (_offset[i] * w)
		_solve(leg, to_rig * target)
		# Recuperar la orientación animada del pie y sumarle la del suelo.
		var tilt := Basis.IDENTITY
		var angle := Vector3.UP.angle_to(_normal[i])
		if angle > 0.001:
			var axis := Vector3.UP.cross(_normal[i]).normalized()
			tilt = Basis(axis, minf(angle, MAX_FOOT_TILT) * w)
		var pose := _rig.get_bone_global_pose(leg[2])
		pose.basis = to_rig.basis * (tilt * foot_world[i])
		_rig.set_bone_global_pose(leg[2], pose)


## IK de dos huesos en el espacio del rig. La rodilla conserva el lado hacia el que
## la dobla la animación.
func _solve(chain: Array, target: Vector3) -> void:
	var root := _rig.get_bone_global_pose(chain[0]).origin
	var mid_now := _rig.get_bone_global_pose(chain[1]).origin
	var tip_now := _rig.get_bone_global_pose(chain[2]).origin
	var upper := root.distance_to(mid_now)
	var lower := mid_now.distance_to(tip_now)
	var to_target := target - root
	if to_target.length_squared() < 0.000001 or upper <= 0.0 or lower <= 0.0:
		return
	var margin := (upper + lower) * 0.001
	var dist := clampf(to_target.length(), absf(upper - lower) + margin, upper + lower - margin)
	var dir := to_target.normalized()
	var along := (upper * upper - lower * lower + dist * dist) / (2.0 * dist)
	var height := sqrt(maxf(upper * upper - along * along, 0.0))
	var pole := mid_now - root
	if _beam.active:
		# En la viga el clip de paso frontal se desplaza de lado: su rodilla animada queda casi
		# alineada con la pierna y el lado del doblez saltaba de un cuadro a otro. Hacia delante y
		# un poco afuera, como al caminar.
		var outward := -BEAM_KNEE_OUTWARD if chain[0] == _legs[0][0] else BEAM_KNEE_OUTWARD
		pole = _rig.global_basis.inverse() * (-_body.global_basis.z + _body.global_basis.x * outward)
	elif _combat_weight > 0.0:
		var knee_dir := -_body.global_basis.z + _body.global_basis.x * (-0.32 if chain[0] == _legs[0][0] else 0.32)
		pole = pole.lerp(_rig.global_basis.inverse() * knee_dir, _combat_weight)
	var bend := pole - dir * pole.dot(dir)
	if bend.length_squared() < 0.000001:
		# Pierna estirada: doblar la rodilla hacia delante del tobillo.
		bend = (tip_now - root).cross(_rig.get_bone_global_pose(chain[0]).basis.x)
		if bend.length_squared() < 0.000001:
			return
	bend = bend.normalized()
	var mid := root + dir * along + bend * height
	var tip := root + dir * dist
	_direct(chain[0], chain[1], (mid - root).normalized())
	var mid_after := _rig.get_bone_global_pose(chain[1]).origin
	_direct(chain[1], chain[2], (tip - mid_after).normalized())


## Rotar solo el hueso padre conserva el largo de cada segmento.
func _direct(bone: int, child: int, direction: Vector3) -> void:
	var pose := _rig.get_bone_global_pose(bone)
	var axis := pose.origin.direction_to(_rig.get_bone_global_pose(child).origin)
	pose.basis = Basis(Quaternion(axis, direction)) * pose.basis
	_rig.set_bone_global_pose(bone, pose)
