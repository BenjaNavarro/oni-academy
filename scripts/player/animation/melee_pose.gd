extends SkeletonModifier3D
## Superpone a la animación de locomoción el hombro adelantado, la guardia, los
## golpes y las patadas. Brazos y piernas se resuelven con cinemática inversa de dos
## huesos sobre el rig, así que cada segmento conserva su largo. El marco del
## personaje es: x derecha, y arriba, z adelante, en metros.

const Strike = preload("res://scripts/player/melee/melee_strike.gd")
const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")

## Giro del torso (rad) con el hombro adelantado en postura de combate.
const TWIST := 0.5
## Cómo se reparte el giro entre Spine, Spine1 y Spine2.
const SPINE_SHARE: Array[float] = [0.4, 0.3, 0.3]
## La cabeza contrarresta parte del giro para seguir mirando al frente.
const HEAD_COUNTER := 0.5
## Giro extra del torso al golpear con el puño (hacia atrás al preparar).
const WINDUP_TWIST := 0.12
const STRIKE_TWIST := 0.74
const LIMB_BLEND_IN := 0.06
const LIMB_BLEND_OUT := 0.10

var _visuals: Node3D
var _rig: Skeleton3D
var _spine: Array[int] = []
var _head: Array[int] = []
## [izquierdo, derecho]; cada uno [hombro, codo, muñeca] o [cadera, rodilla, tobillo].
var _arms: Array = [[], []]
var _legs: Array = [[], []]

var _stance := 0.0
var _lead := 1.0
var _block := 0.0
var _parry := 0.0
var _stagger := 0.0
var _idle_phase := 0.0
var _extra_twist := 0.0
var _lean := 0.0
var _roll := 0.0
var _hit := Vector3.ZERO
var _low_guard := 0.0
var _preparing := false
var _wind_from := Vector3.ZERO
var _wind_weight := 0.0
var _fingers := [[], []]
var _arm_goal: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _arm_pole: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _arm_weight: Array[float] = [0.0, 0.0]
var _off_arm_offset: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _wrist_roll: Array[float] = [0.0, 0.0]
var _leg_goal: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _leg_pole: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _leg_weight: Array[float] = [0.0, 0.0]
var _kick_extend: Array[float] = [0.0, 0.0]


func setup(visuals: Node3D, rig: Skeleton3D) -> void:
	_visuals = visuals
	_rig = rig
	for bone in ["Spine", "Spine1", "Spine2"]:
		_spine.append(rig.find_bone("mixamorig_" + bone))
	for bone in ["Neck", "Head"]:
		_head.append(rig.find_bone("mixamorig_" + bone))
	var sides := ["Left", "Right"]
	for i in 2:
		_arms[i] = [rig.find_bone("mixamorig_" + sides[i] + "Arm"),
			rig.find_bone("mixamorig_" + sides[i] + "ForeArm"),
			rig.find_bone("mixamorig_" + sides[i] + "Hand")]
		_legs[i] = [rig.find_bone("mixamorig_" + sides[i] + "UpLeg"),
			rig.find_bone("mixamorig_" + sides[i] + "Leg"),
			rig.find_bone("mixamorig_" + sides[i] + "Foot")]
		for finger in ["Index", "Middle", "Ring", "Pinky"]:
			for joint in range(1, 4):
				var bone := rig.find_bone("mixamorig_" + sides[i] + "Hand" + finger + str(joint))
				if bone >= 0:
					_fingers[i].append(bone)
	active = false
	influence = 1.0
	rig.add_child(self)


func reset_pose() -> void:
	_preparing = false
	_stance = 0.0
	_block = 0.0
	_parry = 0.0
	_stagger = 0.0
	_idle_phase = 0.0
	_extra_twist = 0.0
	_lean = 0.0
	_roll = 0.0
	_low_guard = 0.0
	_hit = Vector3.ZERO
	for i in 2:
		_arm_weight[i] = 0.0
		_leg_weight[i] = 0.0
		_off_arm_offset[i] = Vector3.ZERO
		_wrist_roll[i] = 0.0
		_kick_extend[i] = 0.0
	active = false


## Se llama una vez por paso con el estado del controlador de melee.
func update_pose(delta: float, melee: RefCounted) -> void:
	var strike = melee.strike
	_stance = melee.readiness
	_lead = melee.lead_blend
	_parry = melee.guard.parry_flash
	_hit = melee.reaction
	_stagger = move_toward(_stagger, 1.0 if melee.stagger_left > 0.0 else 0.0, delta * 12.0)
	if _stance > 0.001:
		_idle_phase = fmod(_idle_phase + delta * 4.2, TAU)
	_low_guard = move_toward(_low_guard, 1.0 if melee.guard.low and melee.guard.active else 0.0, delta * 9.0)
	_block = move_toward(_block, 1.0 if melee.guard.active else 0.0, delta / 0.08)
	var busy: bool = strike.is_busy()
	var punching: bool = busy and strike.kind == Catalog.Kind.PUNCH
	var kicking: bool = busy and strike.kind == Catalog.Kind.KICK
	var baton_swing: bool = busy and strike.kind == Catalog.Kind.BATON
	# Si el mismo miembro cambia de trayectoria, partir de donde quedó en la
	# recuperación. El nuevo golpe mantiene su propio arco y tiempo de salida.
	# Un toque entre dos pasos de física entra directamente en el amague.
	var preparing: bool = strike.phase == Strike.Phase.WINDUP or strike.feint
	if preparing and not _preparing:
		var index := 1 if strike.side > 0 else 0
		_wind_weight = _leg_weight[index] if kicking else _arm_weight[index]
		_wind_from = _leg_goal[index] if kicking else _arm_goal[index]
	_preparing = preparing

	var extension := 0.0
	var wind := 0.0
	if busy and not strike.feint:
		var p: float = strike.progress()
		match strike.phase:
			Strike.Phase.WINDUP: wind = smoothstep(0.0, 1.0, p)
			Strike.Phase.ACTIVE:
				extension = smoothstep(0.0, 0.58, p)
				wind = 1.0 - extension
			Strike.Phase.RECOVER:
				extension = 1.0 - smoothstep(0.0, 0.82, p)
				if strike.rebound_from >= 0.0:
					var turn := smoothstep(0.0, 0.58, strike.rebound_sweep())
					wind = (1.0 - turn) * extension
					extension *= turn

	for i in 2:
		var side := -1 if i == 0 else 1
		var s := float(side)
		var arm_on: bool = punching and strike.side == side
		var leg_on: bool = kicking and strike.side == side
		var arm_target := 1.0 if arm_on else 0.0
		_arm_weight[i] = move_toward(_arm_weight[i], arm_target,
			delta / (LIMB_BLEND_IN if arm_on else LIMB_BLEND_OUT))
		var default_pole := Vector3(s * 0.42, -0.92, -0.14)
		if arm_on:
			_arm_goal[i] = _arm_strike_goal(strike, side)
			_arm_pole[i] = _strike_arm_pole(strike, side)
			_wrist_roll[i] = _strike_wrist_roll(strike, side)
		else:
			_arm_pole[i] = _arm_pole[i].lerp(default_pole, minf(1.0, delta * 18.0))
			_wrist_roll[i] = move_toward(_wrist_roll[i], 0.0, delta * 14.0)

		var off_target := Vector3.ZERO
		if punching and strike.side != side and not strike.feint:
			var back_pull := -0.12 if strike.cut == Catalog.Cut.THRUST else 0.06
			off_target = Vector3(-s * 0.04, 0.09, back_pull) * extension + Vector3(-s * 0.02, 0.04, 0.03) * wind
		elif kicking and not strike.feint:
			if strike.side == side:
				off_target = Vector3(s * 0.14, -0.16, -0.26) * (extension + wind * 0.5)
			else:
				off_target = Vector3(-s * 0.04, 0.11, 0.04) * (extension + wind * 0.5)
		elif baton_swing and strike.side != side:
			off_target = Vector3(s * 0.11, -0.09, -0.18) * (extension + wind * 0.4)
		_off_arm_offset[i] = _off_arm_offset[i].lerp(off_target, minf(1.0, delta * 18.0))

		if leg_on:
			_leg_goal[i] = _leg_strike_goal(strike, side)
			_leg_pole[i] = _strike_leg_pole(strike, side)
			_leg_weight[i] = _leg_phase_weight(strike)
			_kick_extend[i] = extension
		else:
			_leg_weight[i] = move_toward(_leg_weight[i], 0.0, delta / LIMB_BLEND_OUT)
			_kick_extend[i] = move_toward(_kick_extend[i], 0.0, delta * 16.0)
			if _leg_weight[i] <= 0.001:
				_leg_pole[i] = Vector3(s * 0.25, 0.35, 1.0)

	# El giro parte de los hombros. La mano trasera cruza la línea central,
	# y al patear se carga el peso sobre la pierna de apoyo.
	var twist_target := 0.0
	var lean := 0.0
	var roll := 0.0
	if busy and not strike.feint:
		var side := float(strike.side)
		if punching:
			twist_target = (side * STRIKE_TWIST - TWIST * _lead) * extension - side * WINDUP_TWIST * wind
			lean = -0.27 * extension + 0.07 * wind
			roll = -side * (extension * 0.14 - wind * 0.05)
		elif kicking:
			lean = 0.44 * extension - 0.08 * wind
			roll = side * (0.20 * wind + 0.42 * extension)
			twist_target = -side * (0.44 * extension - 0.12 * wind)
		else:
			var travel := float(Catalog.travel_sign(strike.cut))
			twist_target = travel * (wind * 0.36 - extension * 0.56)
			lean = -0.21 * extension + 0.06 * wind
	if _parry > 0.01:
		twist_target += _lead * 0.22 * _parry
		lean += 0.10 * _parry
	if _stagger > 0.01:
		lean += 0.24 * _stagger
		twist_target -= _lead * 0.18 * _stagger
	_extra_twist = move_toward(_extra_twist, twist_target, delta * 22.0)
	_lean = move_toward(_lean, lean, delta * 9.0)
	_roll = move_toward(_roll, roll, delta * 9.0)
	active = _hit.length_squared() > 0.0001 or _stance > 0.001 or _block > 0.001 or _stagger > 0.001 \
		or _arm_weight[0] > 0.0 or _arm_weight[1] > 0.0 or _leg_weight[0] > 0.0 or _leg_weight[1] > 0.0


# =============================================================================
# OBJETIVOS EN EL MARCO DEL PERSONAJE
# =============================================================================

func support_shift() -> float:
	return _leg_weight[0] - _leg_weight[1]


## Posición de reposo de la mano respecto al pecho: guardia, o manos al rostro al bloquear.
func _guard_goal(side: int) -> Vector3:
	var s := float(side)
	var lead_weight := 0.5 * (1.0 + s * _lead)
	var rear := Vector3(s * 0.12, 0.14, 0.23)
	var front := Vector3(s * 0.15, 0.10, 0.36)
	var guard := rear.lerp(front, lead_weight)
	var bob := sin(_idle_phase + (0.0 if side > 0 else 0.8)) * 0.014 * (1.0 - _block) * _stance
	guard.y += bob
	guard.z += cos(_idle_phase) * 0.008 * (1.0 - _block) * _stance
	var blocking := Vector3(s * 0.115, 0.20 - _low_guard * 0.33, 0.23)
	guard = guard.lerp(blocking, _block)
	# Al desviar, los antebrazos barren hacia afuera y arriba.
	guard += Vector3(s * 0.28, 0.09, 0.08) * _parry
	guard += Vector3(s * 0.12, -0.14, -0.06) * _stagger
	return guard


func _arm_strike_goal(strike: RefCounted, side: int) -> Vector3:
	var rest := _guard_goal(side)
	var p: float = strike.progress()
	var base_y := 0.94 if strike.tech.crouched else 1.44
	var offset := Vector3.UP * base_y
	var wind := Catalog.limb_path(strike.tech, side, 0.0) - offset
	if strike.phase == Strike.Phase.WINDUP or strike.feint:
		# Conservar también el retroceso de la mano al cambiar de fase.
		var t: float = strike.feint_from if strike.feint else p
		var pull := Vector3(float(side) * 0.05, -0.04, -0.08) * sin(t * PI)
		var prepared := rest.lerp(_wind_from, _wind_weight).lerp(wind, smoothstep(0.0, 1.0, t)) + pull
		if strike.feint:
			return prepared.lerp(rest, p) + Vector3(0, 0, 0.14 * sin(p * PI))
		return prepared
	match strike.phase:
		Strike.Phase.ACTIVE:
			var lateral := Catalog.travel_sign(strike.cut) != 0
			var shaped := smoothstep(0.0, 0.92, p) if lateral else 1.0 - pow(1.0 - p, 1.35)
			return Catalog.limb_path(strike.tech, side, shaped) - offset
		Strike.Phase.RECOVER:
			var end := Catalog.limb_path(strike.tech, side, 1.0) - offset
			var r := smoothstep(0.0, 0.88, p)
			var arc := Vector3(float(side) * 0.05, -0.09, -0.04) * sin(r * PI)
			return end.lerp(rest, r) + arc
	return rest


func _strike_arm_pole(strike: RefCounted, side: int) -> Vector3:
	var s := float(side)
	var across := Catalog.travel_sign(strike.cut)
	var vertical := Catalog.vertical_sign(strike.cut)
	if across != 0 and vertical == 0:
		return Vector3(s * 0.92, 0.18, -0.12)
	if vertical > 0:
		return Vector3(s * 0.30, -0.95, 0.32)
	if vertical < 0:
		return Vector3(s * 0.72, 0.65, -0.10)
	return Vector3(s * 0.48, -0.78, -0.22)


func _strike_wrist_roll(strike: RefCounted, side: int) -> float:
	var s := float(side)
	var across := Catalog.travel_sign(strike.cut)
	var vertical := Catalog.vertical_sign(strike.cut)
	if across != 0 and vertical == 0:
		return -s * 0.85
	if vertical > 0:
		return s * 1.1
	return 0.0


func _kick_chamber(strike: RefCounted, side: int, base: Vector3) -> Vector3:
	var s := float(side)
	if strike.tech.crouched:
		return Vector3(s * 0.28, 0.32, 0.18) - base
	var across := Catalog.travel_sign(strike.cut)
	var vertical := Catalog.vertical_sign(strike.cut)
	if across != 0:
		return Vector3(s * 0.32, 0.88 + vertical * 0.08, 0.22) - base
	return Vector3(s * 0.12, 0.92 + (0.14 if vertical > 0 else 0.0), 0.34) - base


func _leg_strike_goal(strike: RefCounted, side: int) -> Vector3:
	var p: float = strike.progress()
	var base := Vector3(side * 0.09, 0.56 if strike.tech.crouched else 0.96, 0)
	var wind := Catalog.limb_path(strike.tech, side, 0.0) - base
	var chamber := _kick_chamber(strike, side, base)
	match strike.phase:
		Strike.Phase.WINDUP:
			var w := smoothstep(0.0, 1.0, p)
			var start := _wind_from if _wind_weight > 0.0 else wind
			return start.lerp(chamber, sin(w * PI * 0.5) * 0.72).lerp(wind, smoothstep(0.45, 1.0, w))
		Strike.Phase.ACTIVE:
			var lateral := Catalog.travel_sign(strike.cut) != 0
			var shaped := smoothstep(0.0, 0.88, p) if lateral else 1.0 - pow(1.0 - p, 1.55)
			var path_pt := Catalog.limb_path(strike.tech, side, shaped) - base
			return chamber.lerp(path_pt, smoothstep(0.0, 0.20, p))
		Strike.Phase.RECOVER:
			var end := Catalog.limb_path(strike.tech, side, 1.0) - base
			if p < 0.55:
				return end.lerp(chamber, smoothstep(0.0, 0.55, p))
			return chamber.lerp(wind, smoothstep(0.55, 1.0, p))
	return wind


func _strike_leg_pole(strike: RefCounted, side: int) -> Vector3:
	var s := float(side)
	var across := Catalog.travel_sign(strike.cut)
	var vertical := Catalog.vertical_sign(strike.cut)
	if strike.tech.crouched or (across != 0 and vertical < 0):
		return Vector3(s * 0.65, 0.50, 0.55)
	if across != 0:
		return Vector3(s * 0.92, 0.42, 0.35)
	return Vector3(s * 0.22, 0.55, 0.90)


## La pierna entra en la animación al armar la patada y sale al recuperarse.
func _leg_phase_weight(strike: RefCounted) -> float:
	var p: float = strike.progress()
	match strike.phase:
		Strike.Phase.WINDUP: return lerpf(_wind_weight, 1.0, smoothstep(0.0, 1.0, p))
		Strike.Phase.RECOVER: return 1.0 - smoothstep(0.35, 1.0, p)
	return 1.0


# =============================================================================
# APLICACIÓN AL RIG
# =============================================================================

func _process_modification_with_delta(_delta: float) -> void:
	if _visuals == null or _rig == null:
		return
	var rig_scale := _rig.global_basis.y.length()
	if rig_scale < 0.00001:
		return
	var to_rig := _rig.global_basis.orthonormalized().transposed()
	var unit := _visuals.global_basis.y.length() / rig_scale
	var forward := -_visuals.global_basis.z
	forward.y = 0.0
	if forward.is_zero_approx():
		return
	forward = forward.normalized()
	var right := forward.cross(Vector3.UP)

	# Marco del personaje (metros) -> dirección en el espacio del rig.
	var frame := func(v: Vector3) -> Vector3:
		return to_rig * (right * v.x + Vector3.UP * v.y + forward * v.z) * unit

	var twist := _stance * TWIST * _lead + _extra_twist + _hit.y * 0.32
	for i in _spine.size():
		_rotate_bone(_spine[i], to_rig * right, (_lean + _hit.z * 0.44) * SPINE_SHARE[i])
		_rotate_bone(_spine[i], to_rig * -forward, (_roll - _hit.x * 0.38) * SPINE_SHARE[i])
	if absf(twist) > 0.0001:
		var axis := to_rig * Vector3.UP
		for i in _spine.size():
			_rotate_bone(_spine[i], axis, twist * SPINE_SHARE[i])
		for bone in _head:
			_rotate_bone(bone, axis, -twist * HEAD_COUNTER)

	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var arm: Array = _arms[i]
		if not -1 in arm:
			var guard_weight := maxf(_stance, _block)
			var weight := maxf(guard_weight, _arm_weight[i])
			if weight > 0.001:
				var chest := _chest()
				var off_goal := _guard_goal(int(s)) + _off_arm_offset[i]
				var goal := off_goal.lerp(_arm_goal[i], _arm_weight[i])
				var pole := _arm_pole[i] if not _arm_pole[i].is_zero_approx() else Vector3(s * 0.42, -0.92, -0.14)
				_solve(arm, chest + frame.call(goal), frame.call(pole), weight)
				# La muñeca sigue al antebrazo y rota según el plano del golpe.
				var forearm := _rig.get_bone_global_pose(arm[1])
				var hand := _rig.get_bone_global_pose(arm[2])
				var fingers := forearm.origin.direction_to(hand.origin)
				var palm := (to_rig * (-right * s - Vector3.UP * _arm_weight[i])).slide(fingers).normalized()
				if not palm.is_zero_approx():
					var roll_basis := Basis(fingers, _wrist_roll[i] * _arm_weight[i])
					palm = (roll_basis * palm).normalized()
					var axes := Basis(fingers.cross(palm), fingers, palm)
					hand.basis = hand.basis.orthonormalized().slerp(axes, weight).scaled(hand.basis.get_scale())
					_rig.set_bone_global_pose(arm[2], hand)
				for j in _fingers[i].size():
					var bone: int = _fingers[i][j]
					var closed := _rig.get_bone_rest(bone).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, [1.18, 1.45, 0.94][j % 3])
					_rig.set_bone_pose_rotation(bone, _rig.get_bone_pose_rotation(bone).slerp(closed, weight))
		var leg: Array = _legs[i]
		if not -1 in leg and _leg_weight[i] > 0.001:
			var hip := _rig.get_bone_global_pose(leg[0]).origin
			var leg_pole := _leg_pole[i] if not _leg_pole[i].is_zero_approx() else Vector3(s * 0.25, 0.35, 1.0)
			_solve(leg, hip + frame.call(_leg_goal[i]), frame.call(leg_pole), _leg_weight[i])
			# Extender ligeramente el empeine siguiendo la tibia durante la patada.
			var knee := _rig.get_bone_global_pose(leg[1]).origin
			var foot_pose := _rig.get_bone_global_pose(leg[2])
			var shin := knee.direction_to(foot_pose.origin)
			var flex_angle := -0.45 * _leg_weight[i] * (0.4 + 0.6 * _kick_extend[i])
			var side_axis := shin.cross(to_rig * Vector3.UP)
			if not side_axis.is_zero_approx():
				foot_pose.basis = Basis(side_axis.normalized(), flex_angle) * foot_pose.basis
				_rig.set_bone_global_pose(leg[2], foot_pose)


## Punto medio entre los hombros, en el espacio del rig.
func _chest() -> Vector3:
	var left := _rig.get_bone_global_pose(_arms[0][0]).origin
	var right := _rig.get_bone_global_pose(_arms[1][0]).origin
	return (left + right) * 0.5


func _rotate_bone(bone: int, axis: Vector3, angle: float) -> void:
	if bone < 0:
		return
	var pose := _rig.get_bone_global_pose(bone)
	pose.basis = Basis(Quaternion(axis, angle)) * pose.basis
	_rig.set_bone_global_pose(bone, pose)


## Cinemática inversa de dos huesos. `chain` = [raíz, medio, punta]; `pole` orienta
## el codo o la rodilla. Con peso < 1 se mezcla con la dirección animada.
func _solve(chain: Array, target: Vector3, pole: Vector3, weight: float) -> void:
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
	var bend := pole - dir * pole.dot(dir)
	if bend.length_squared() < 0.000001:
		bend = dir.cross(Vector3.UP)
	bend = bend.normalized()
	var mid := root + dir * along + bend * height
	var tip := root + dir * dist
	_direct(chain[0], chain[1], (mid - root).normalized(), weight)
	var mid_after := _rig.get_bone_global_pose(chain[1]).origin
	_direct(chain[1], chain[2], (tip - mid_after).normalized(), weight)


## Rotar solo el hueso padre conserva el largo de cada segmento.
func _direct(bone: int, child: int, direction: Vector3, weight: float) -> void:
	var pose := _rig.get_bone_global_pose(bone)
	var axis := pose.origin.direction_to(_rig.get_bone_global_pose(child).origin)
	var wanted := axis if weight <= 0.0 else axis.slerp(direction, clampf(weight, 0.0, 1.0))
	pose.basis = Basis(Quaternion(axis, wanted)) * pose.basis
	_rig.set_bone_global_pose(bone, pose)
