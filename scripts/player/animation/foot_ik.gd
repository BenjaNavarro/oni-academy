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

const SprintCycle = preload("res://scripts/player/animation/sprint_cycle.gd")
const MotionMatching = preload("res://scripts/player/animation/motion_matching.gd")
const KickPose = preload("res://scripts/player/animation/kick_pose.gd")
const StrikeFootwork = preload("res://scripts/player/animation/strike_footwork.gd")
const BeamBalance = preload("res://scripts/player/beam_balance.gd")
const TurnInPlace = preload("res://scripts/turn_in_place.gd")
const StaffFootwork = preload("res://scripts/player/melee/staff_footwork.gd")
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
var _turn: TurnInPlace
var _rig: Skeleton3D
var _hips := -1
var _spine := -1
var kicks: Array[KickPose] = []
var footwork: StrikeFootwork
var _combat_weight := 0.0
var _lead := 1.0
var _support_shift := 0.0
var _staff_step: StaffFootwork
var _guard_weight := 0.0
## Gesto de recoger o dejar algo (m): la cadera baja y va un poco atrás; los pies
## siguen en su sitio y las rodillas se doblan. Lo fija player.gd desde object_carry.gd.
var pickup_dip := 0.0
var _guard_lead := 1.0
## Flexión al recibir el peso de un salto: máximo (m), segundos hasta el fondo
## y metros por cada m/s de caída. La cadera baja y los pies siguen plantados.
const LAND_DIP_MAX := 0.09
const LAND_DIP_TIME := 0.06
const LAND_DIP_PER_SPEED := 0.03
## Caídas más lentas (escalones, bordes) no se amortiguan.
const LAND_MIN_SPEED := 1.0
var _land_dip := 0.0
var _land_time := 0.0
## Apoyo del cuerpo en una pared; ver wall_lean_pose.gd.
var wall_lean := preload("res://scripts/player/animation/wall_lean_pose.gd").new()
var _guard_steps := preload("res://scripts/player/animation/guard_steps.gd").new()
var _toes: Array[int] = []
var _toe_tips: Array[int] = []
## [izquierda, derecha]; cada una [muslo, rodilla, tobillo].
var _legs: Array = [[], []]

# Escrito al modificar el rig: tobillo animado en el mundo, antes de la IK.
var _anim_ankle: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _has_anim := false
## En el sprint, altura mínima del metatarso sobre el suelo (m). Al mezclar con el
## salto anterior, la punta podría describir un arco por debajo.
var min_toe := 0.0
const SPRINT_TOE := 0.02
var _base_y := 0.0
## Giro de la pelvis hacia el rumbo del sprint; ver sprint_cycle.gd. El torso deshace
## la mayor parte para seguir mirando al frente.
var sprint: SprintCycle
const HEADING_TORSO := 0.7
var motion: MotionMatching
var _contacts := preload("res://scripts/player/animation/motion_contacts.gd").new()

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


func setup(body: CharacterBody3D, rig: Skeleton3D, beam: BeamBalance, turn: TurnInPlace) -> void:
	_body = body
	_beam = beam
	_turn = turn
	_rig = rig
	_hips = rig.find_bone("mixamorig_Hips")
	_spine = rig.find_bone("mixamorig_Spine")
	wall_lean.setup(rig)
	var sides := ["Left", "Right"]
	for i in 2:
		_toes.append(rig.find_bone("mixamorig_" + sides[i] + "ToeBase"))
		_toe_tips.append(rig.find_bone("mixamorig_" + sides[i] + "Toe_End"))
		_legs[i] = [rig.find_bone("mixamorig_" + sides[i] + "UpLeg"),
			rig.find_bone("mixamorig_" + sides[i] + "Leg"),
			rig.find_bone("mixamorig_" + sides[i] + "Foot")]
	active = _hips >= 0 and not -1 in _legs[0] and not -1 in _legs[1]
	influence = 1.0
	rig.add_child(self)


## Cambiar la base antes de sondear el suelo mantiene los pies sobre peldaños
## de distinta altura. Al patear el peso pasa al pie que sigue en el suelo.
func combat_stance(delta: float, weight: float, lead: float, support: float,
		step: StaffFootwork, guard_weight: float, guard_lead: float) -> void:
	_combat_weight = move_toward(_combat_weight, weight, delta * 6.0)
	_lead = lead
	_support_shift = move_toward(_support_shift, support, delta * 8.0)
	_staff_step = step
	_guard_weight = guard_weight
	_guard_lead = guard_lead


func update_guard_steps(delta: float, guarding: bool, quick: bool, step_phase := 0.0, distance := 0.0) -> void:
	var local_step := Vector3.ZERO
	if guarding:
		# El suelo móvil puede llevar al personaje aunque esté quieto.
		local_step = _body.global_basis.inverse() * (_body.get_position_delta() - _body.get_platform_velocity() * delta)
		local_step.y = 0.0
	_guard_steps.update(delta, local_step, _guard_lead, quick, step_phase if guarding else 0.0,
		distance / _body.global_basis.y.length())


func land(speed: float) -> void:
	if speed >= LAND_MIN_SPEED:
		_land_dip = minf(speed * LAND_DIP_PER_SPEED, LAND_DIP_MAX)
		_land_time = 0.0


func _landing_dip(delta: float) -> float:
	if _land_dip <= 0.0:
		return 0.0
	_land_time += delta / LAND_DIP_TIME
	var dip := _land_dip * _land_time * exp(1.0 - _land_time)
	if _land_time > 8.0:
		_land_dip = 0.0
	return dip


func reset_pose() -> void:
	_land_dip = 0.0
	if sprint:
		sprint.reset_pose()
	_combat_weight = 0.0
	_support_shift = 0.0
	_staff_step = null
	_guard_weight = 0.0
	_guard_steps.reset()
	_contacts.reset()
	wall_lean.reset()
	_enabled = false
	_weight = 0.0
	for i in 2:
		_offset[i] = 0.0
		_target_offset[i] = 0.0
		_normal[i] = Vector3.UP
		_target_normal[i] = Vector3.UP
		supported[i] = false


## Una vez por paso de física, después de move_and_slide.
## `grounded`: los pies deben apoyarse. `gap`: lo que el modelo baja respecto del cuerpo.
func update_ground(grounded: bool, gap := 0.0) -> void:
	_enabled = grounded and active
	probed = false
	for i in 2:
		_target_offset[i] = 0.0
		_target_normal[i] = Vector3.UP
		supported[i] = false
	if not _enabled or not _has_anim:
		return
	for kick in kicks:
		kick.track_support(_body)
	var s := _body.global_basis.y.length()
	var space := _body.get_world_3d().direct_space_state
	var base_y := _body.global_position.y - gap
	_base_y = base_y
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


## Si ya estaba en combate, levantar un pie por vez para cambiar el apoyo.
func _guard_ankle(i: int, ankle: Vector3, striking: bool) -> Vector3:
	var side := -1.0 if i == 0 else 1.0
	var target := Vector3(side * 0.19, 0.0, -side * _lead * 0.23)
	var blend := _combat_weight
	if _guard_weight > 0.0:
		var rear := 0.5 * (1.0 - side * _guard_lead)
		var t := clampf(_guard_weight / _combat_weight, 0.0, 1.0)
		var step := smoothstep(0.5 * rear, 0.5 * rear + 0.5, t)
		# El talón trasero queda casi en línea con el delantero. La apertura
		# de la guardia la dan la rodilla y la punta del pie, no los tobillos.
		var guard := Vector3(side * lerpf(0.065, 0.085, rear), 0.0, -side * _guard_lead * 0.18)
		# El giro ya aportó la elevación del paso en ankle.y. Conservar su
		# pivote horizontal sobre la base estrecha en vez de la pose neutra.
		target = target.lerp(guard.rotated(Vector3.UP, _turn.foot_yaw[i]), step)
		target.y = 0.035 * sin(PI * step)
	elif striking and footwork.step_foot >= 0:
		# Al entrar desde reposo, asentar primero el pie que dará el impulso.
		var stepping := i == footwork.step_foot
		blend = smoothstep(0.30, 0.76, blend) if stepping else smoothstep(0.0, 0.30, blend)
		target += footwork.feet[i]
		ankle.y += 0.04 * sin(PI * blend) * _body.global_basis.y.length()
	var world := _body.to_global(target)
	world.y += ankle.y - _body.global_position.y
	return ankle.lerp(world, blend)


func _support_kick(i: int) -> KickPose:
	if not _enabled or _beam.active or kicks.is_empty():
		return null
	var kick := kicks[1 - i]
	return kick if kick.plant > 0.0 else null


func _process_modification_with_delta(delta: float) -> void:
	if _body == null or _rig == null:
		return
	var rig_xf := _rig.global_transform
	var to_rig := rig_xf.affine_inverse()
	if sprint:
		if absf(sprint.heading) > 0.001:
			_turn_to_heading(rig_xf, to_rig, sprint.heading)
		if sprint.lean > 0.001:
			var right := _body.global_basis.x.rotated(_body.global_basis.y.normalized(), sprint.heading * (1.0 - HEADING_TORSO))
			sprint.apply_lean(_rig, (to_rig.basis * right).normalized())
	var stride := _staff_step.stride_weight if _staff_step and _enabled and not _beam.active else 0.0
	# Si el personaje ya camina, el clip de locomoción aporta la zancada.
	var striking := footwork != null and footwork.weight > 0.0 and _enabled and not _beam.active
	# Con un arma de fuego no hay pose de guardia cuerpo a cuerpo, pero sí paso.
	var evading := _guard_steps.evading and _enabled
	for i in 2:
		var ankle := rig_xf * _rig.get_bone_global_pose(_legs[i][2]).origin
		if _beam.active:
			if evading:
				ankle += _body.global_basis * _guard_steps.feet[i]
			ankle = _beam.foot_target(_body, ankle, i)
		elif _combat_weight > 0.0 or evading:
			if _combat_weight > 0.0:
				ankle = _guard_ankle(i, ankle, striking)
			ankle += _body.global_basis * _guard_steps.feet[i] * (1.0 if evading else _guard_weight)
		if _staff_step and _enabled and not _beam.active:
			ankle += _body.global_basis * _staff_step.feet[i]
			if stride > 0.0:
				ankle = ankle.lerp(_body.to_global(_staff_step.ankles[i]), stride)
		var kick := _support_kick(i)
		if kick:
			ankle = _body.to_global(kick.support_ankle(2 * i - 1, _body.to_local(ankle)))
		_anim_ankle[i] = ankle
	if not (motion and motion.active and _enabled and not _beam.active):
		_contacts.reset()
	elif _combat_weight <= 0.0 and not striking:
		_contacts.update(_body, _rig, _toes, _anim_ankle, motion, _hips, delta)
	else:
		_contacts.release(_anim_ankle, delta)
	if motion:
		# Antes de las poses de armas y golpes, que mandan sobre los brazos.
		motion.arms.apply(_rig, motion.take, motion.phase,
			not motion.crouched and _enabled and not _beam.active and _combat_weight <= 0.0 and not striking, delta)
	_has_anim = true
	wall_lean.advance(delta, _body, _rig)
	var landing := _landing_dip(delta)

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
	hips.origin += Vector3.UP * (drop - _contacts.lower * w)
	if _beam.active:
		if evading:
			hips.origin += _body.global_basis * _guard_steps.hips * w
	else:
		var stance := Vector3(_support_shift * 0.14, -0.075 - 0.02 * _guard_weight, 0.035 * _guard_weight)
		var step_weight := 1.0 if evading else _guard_weight * _combat_weight
		hips.origin += _body.global_basis * _guard_steps.hips * step_weight * w
		hips.origin += _body.global_basis * stance * _combat_weight * w
		if _staff_step and _enabled:
			hips.origin += _body.global_basis * _staff_step.hips * w
		# El apoyo tarda más en entrar que el golpe del aterrizaje.
		hips.origin += _body.global_basis * Vector3.DOWN * landing * smoothstep(0.0, 0.3, w)
		if pickup_dip > 0.0:
			hips.origin += _body.global_basis * Vector3(0.0, -pickup_dip, pickup_dip * 0.15) * w
	# La pelvis inicia el giro. El pecho se orienta por separado en melee_pose.
	var turn := 0.0
	if striking:
		hips.origin += _body.global_basis * footwork.hips * w
		# La zancada lateral ya gira la pelvis hacia el desplazamiento.
		# Descontar ese giro si coincide con el impulso del golpe.
		var facing := hips.basis.z.slide(Vector3.UP)
		var base := (-_body.global_basis.z).signed_angle_to(facing, Vector3.UP)
		turn = footwork.yaw * (1.0 - smoothstep(0.12, 1.36, signf(footwork.yaw) * base)) * w
	if _enabled and not _beam.active:
		for i in kicks.size():
			var kick := kicks[i]
			if kick.plant <= 0.0:
				continue
			var shift := Vector3((1 - 2 * i) * 0.12, 0.0, -kick.hip_advance)
			if not kick.crouched:
				shift.y = 0.96 - 0.17 * kick.brake - _body.to_local(hips.origin).y + drop / _body.global_basis.y.length()
			hips.origin += _body.global_basis * shift * kick.plant * w
			turn += kick.hip_yaw * kick.plant * w
	if absf(turn) > 0.0001:
		hips.basis = Basis(Vector3.UP, turn) * hips.basis
	hips = wall_lean.tilt_hips(hips, _body, w)
	_rig.set_bone_global_pose(_hips, to_rig * hips)
	if _spine >= 0 and absf(turn) > 0.0001:
		var spine := _rig.get_bone_global_pose(_spine)
		spine.basis = Basis(rig_xf.basis.inverse().y.normalized(), -turn) * spine.basis
		_rig.set_bone_global_pose(_spine, spine)
	wall_lean.level_neck(_rig, w)

	for i in 2:
		var leg: Array = _legs[i]
		# El objetivo se guardó antes de bajar la cadera y coincide con el sondeo.
		var target := _anim_ankle[i] + Vector3.UP * (_offset[i] * w)
		# Recuperar la orientación animada del pie y sumarle la del suelo.
		var tilt := Basis.IDENTITY
		var angle := Vector3.UP.angle_to(_normal[i])
		if angle > 0.001:
			var axis := Vector3.UP.cross(_normal[i]).normalized()
			tilt = Basis(axis, minf(angle, MAX_FOOT_TILT) * w)
		var toe := _toes[i]
		var ground_up := tilt * Vector3.UP
		if _guard_weight > 0.0 and not _beam.active and toe >= 0:
			# El clip de reposo ya abre un pie más que el otro. Medir la
			# dirección real permite reflejar la guardia al cambiar de hombro.
			var side := -1.0 if i == 0 else 1.0
			var rear := 0.5 * (1.0 - side * _guard_lead)
			var forward := (-_body.global_basis.z).slide(Vector3.UP).rotated(Vector3.UP, _turn.foot_yaw[i])
			var toes := (foot_world[i] * _rig.get_bone_pose_position(toe)).slide(Vector3.UP)
			var yaw := toes.signed_angle_to(forward, Vector3.UP) - side * lerpf(0.08, 0.56, rear)
			tilt *= Basis(Vector3.UP, yaw * _guard_weight * _combat_weight * w)
		var heel := _guard_steps.heel * _guard_weight * _combat_weight * w
		if striking and toe >= 0 and _combat_weight > 0.0:
			# Desplazar el tobillo lo justo para conservar el contacto al girar.
			var ball := foot_world[i] * _rig.get_bone_pose_position(toe)
			var pivot := Basis(Vector3.UP, footwork.pivot[i] * _combat_weight * w)
			target += tilt * (ball - pivot * ball)
			tilt *= pivot
			heel += footwork.heel[i] * _combat_weight * w
		if stride > 0.0 and toe >= 0:
			# El clip de carrera puede tener la punta mirando al suelo.
			# Aplanar primero la planta y pivotar sobre el metatarso trasero.
			var ball := foot_world[i] * _rig.get_bone_pose_position(toe)
			var flat := _body.global_basis * Vector3(0.012 * (2 * i - 1), -0.082, -0.11)
			var level := Quaternion(ball.normalized(), flat.normalized())
			tilt *= Basis(Quaternion.IDENTITY.slerp(level, stride * w))
			if 2 * i - 1 == -_staff_step.stride_side:
				heel += _staff_step.back_heel * stride * w
		var kick := _support_kick(i)
		if kick:
			var planted := _body.global_basis.orthonormalized() * Basis(Vector3.UP, kick.pivot)
			# +Y del pie sigue el metatarso, inclinado hasta la planta.
			planted *= Basis(Vector3.RIGHT, -PI + atan2(KickPose.TOE_FORWARD, KickPose.ANKLE_HEIGHT))
			var level := foot_world[i].orthonormalized().slerp(planted, kick.plant)
			foot_world[i] = level.scaled(foot_world[i].get_scale())
		var foot := tilt * foot_world[i]
		var on_ball := heel > 0.0 and toe >= 0 and not _beam.active
		var toe_basis := Basis.IDENTITY
		if on_ball:
			# Pivotar el tobillo alrededor del metatarso y dejar los dedos
			# paralelos al suelo, también con el pie trasero abierto.
			var ball := foot * _rig.get_bone_pose_position(toe)
			var axis := ground_up.cross(ball).normalized()
			var rock := Basis(axis, heel)
			target += ball - rock * ball
			toe_basis = to_rig.basis * foot * _rig.get_bone_pose(toe).basis
			foot = rock * foot
		if motion and motion.active and motion.crouched and supported[i] and toe >= 0 and _toe_tips[i] >= 0:
			# Al frenar, la punta puede quedar por debajo del metatarso.
			# Medir ambas contra el plano del apoyo, también en pendiente.
			var ball := foot * _rig.get_bone_pose_position(toe)
			var tip := foot * (_rig.get_bone_pose(toe) * _rig.get_bone_pose_position(_toe_tips[i]))
			var low := minf(ball.dot(ground_up), tip.dot(ground_up)) / ground_up.y
			target.y += maxf(0.0, _base_y + _offset[i] * w - target.y - low) * w
		if min_toe > 0.0 and toe >= 0:
			var low := target.y + (foot * _rig.get_bone_pose_position(toe)).y
			target.y += maxf(0.0, _base_y + _offset[i] * w + min_toe * _body.global_basis.y.length() - low) * w
		_solve(leg, to_rig * target)
		var pose := _rig.get_bone_global_pose(leg[2])
		pose.basis = to_rig.basis * foot
		_rig.set_bone_global_pose(leg[2], pose)
		if on_ball:
			var toe_pose := _rig.get_bone_global_pose(toe)
			toe_pose.basis = toe_basis
			_rig.set_bone_global_pose(toe, toe_pose)


func _turn_to_heading(rig_xf: Transform3D, to_rig: Transform3D, heading: float) -> void:
	var turn := Transform3D(Basis(_body.global_basis.y.normalized(), heading), Vector3.ZERO)
	var center := Transform3D(Basis.IDENTITY, _body.global_position)
	var hips := rig_xf * _rig.get_bone_global_pose(_hips)
	_rig.set_bone_global_pose(_hips, to_rig * (center * turn * center.affine_inverse() * hips))
	if _spine >= 0:
		var spine := _rig.get_bone_global_pose(_spine)
		var up := (to_rig.basis * _body.global_basis.y).normalized()
		spine.basis = Basis(up, -heading * HEADING_TORSO) * spine.basis
		_rig.set_bone_global_pose(_spine, spine)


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
	if _contacts.weight > 0.0:
		# Suavizar el final de la extensión. Cerca del límite, unos milímetros
		# de movimiento del pie producirían un golpe seco en la rodilla.
		var limit := upper + lower - margin
		var band := 0.04 * limit * _contacts.weight
		var stretch := to_target.length() - (limit - band)
		if stretch > 0.0:
			dist = limit - band * exp(-stretch / band)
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
	elif _combat_weight > 0.0 or (_staff_step and _staff_step.stride_weight > 0.0):
		var i := 0 if chain[0] == _legs[0][0] else 1
		var side := -1.0 if i == 0 else 1.0
		var outward := 0.32 - 0.24 * side * _guard_lead * _guard_weight
		var knee_dir := -_body.global_basis.z + _body.global_basis.x * side * outward
		knee_dir = knee_dir.rotated(Vector3.UP, _turn.foot_yaw[i] * _guard_weight)
		if footwork and _enabled:
			knee_dir = knee_dir.rotated(Vector3.UP, footwork.pivot[i] * _combat_weight)
		var stride := _staff_step.stride_weight if _staff_step else 0.0
		pole = pole.lerp(_rig.global_basis.inverse() * knee_dir, maxf(_combat_weight, stride))
	elif _contacts.weight > 0.0:
		# Al alargar una zancada la nueva línea cadera-tobillo puede
		# cruzar la rodilla original. Conservar su lado de flexión.
		var outward := -0.16 if chain[0] == _legs[0][0] else 0.16
		var forward := -_body.global_basis.z + _body.global_basis.x * outward
		var guide := _rig.global_basis.inverse() * forward
		var original := pole.slide((tip_now - root).normalized())
		pole = original + guide.normalized() * upper * 0.45
	var kick := _support_kick(0 if chain[0] == _legs[0][0] else 1)
	if kick:
		var facing := Vector3.FORWARD.rotated(Vector3.UP, kick.pivot)
		var support := _rig.global_basis.inverse() * (_body.global_basis * facing)
		pole = pole.normalized().lerp(support.normalized(), kick.plant)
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
