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
var _arm_weight: Array[float] = [0.0, 0.0]
var _leg_goal: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _leg_weight: Array[float] = [0.0, 0.0]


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
	_extra_twist = 0.0
	_lean = 0.0
	_roll = 0.0
	_low_guard = 0.0
	_hit = Vector3.ZERO
	for i in 2:
		_arm_weight[i] = 0.0
		_leg_weight[i] = 0.0
	active = false


## Se llama una vez por paso con el estado del controlador de melee.
func update_pose(delta: float, melee: RefCounted) -> void:
	var strike = melee.strike
	_stance = melee.readiness
	_lead = melee.lead_blend
	_parry = melee.guard.parry_flash
	_hit = melee.reaction
	_low_guard = move_toward(_low_guard, 1.0 if melee.guard.low and melee.guard.active else 0.0, delta * 9.0)
	_block = move_toward(_block, 1.0 if melee.guard.active else 0.0, delta / 0.08)
	var busy: bool = strike.is_busy()
	var punching: bool = busy and strike.kind == Catalog.Kind.PUNCH
	var kicking: bool = busy and strike.kind == Catalog.Kind.KICK
	# Si el mismo miembro cambia de trayectoria, partir de donde quedó en la
	# recuperación. El nuevo golpe mantiene su propio arco y tiempo de salida.
	var preparing: bool = strike.phase == Strike.Phase.WINDUP
	if preparing and not _preparing:
		var index := 1 if strike.side > 0 else 0
		_wind_weight = _leg_weight[index] if kicking else _arm_weight[index]
		_wind_from = _leg_goal[index] if kicking else _arm_goal[index]
	_preparing = preparing
	for i in 2:
		var side := -1 if i == 0 else 1
		var arm_on: bool = punching and strike.side == side
		var leg_on: bool = kicking and strike.side == side
		var arm_target := 1.0 if arm_on else 0.0
		_arm_weight[i] = move_toward(_arm_weight[i], arm_target,
			delta / (LIMB_BLEND_IN if arm_on else LIMB_BLEND_OUT))
		if arm_on:
			_arm_goal[i] = _arm_strike_goal(strike, side)
		if leg_on:
			_leg_goal[i] = _leg_strike_goal(strike, side)
			_leg_weight[i] = _leg_phase_weight(strike)
		else:
			_leg_weight[i] = move_toward(_leg_weight[i], 0.0, delta / LIMB_BLEND_OUT)
	# El giro parte de los hombros. La mano trasera cruza la línea central,
	# y al patear se carga el peso sobre la pierna de apoyo.
	var twist_target := 0.0
	var lean := 0.0
	var roll := 0.0
	if busy and not strike.feint:
		var side := float(strike.side)
		var p: float = strike.progress()
		var extension := 0.0
		var wind := 0.0
		match strike.phase:
			Strike.Phase.WINDUP: wind = smoothstep(0.0, 1.0, p)
			Strike.Phase.ACTIVE:
				extension = smoothstep(0.0, 0.58, p)
				wind = 1.0 - extension
			Strike.Phase.RECOVER: extension = 1.0 - smoothstep(0.0, 0.82, p)
		if punching:
			twist_target = (side * STRIKE_TWIST - TWIST * _lead) * extension - side * WINDUP_TWIST * wind
			lean = -0.24 * extension
			roll = -side * extension * 0.12
		elif kicking:
			lean = 0.37 * extension
			roll = side * (0.16 * wind + 0.36 * extension)
			twist_target = -side * 0.40 * extension
		else:
			var travel := float(Catalog.travel_sign(strike.cut))
			twist_target = travel * (wind * 0.34 - extension * 0.53)
			lean = -0.19 * extension
	_extra_twist = move_toward(_extra_twist, twist_target, delta * 16.0)
	_lean = move_toward(_lean, lean, delta * 6.0)
	_roll = move_toward(_roll, roll, delta * 6.0)
	active = _hit.length_squared() > 0.0001 or _stance > 0.001 or _block > 0.001 or _arm_weight[0] > 0.0 or _arm_weight[1] > 0.0 \
		or _leg_weight[0] > 0.0 or _leg_weight[1] > 0.0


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
	var blocking := Vector3(s * 0.115, 0.20 - _low_guard * 0.33, 0.23)
	guard = guard.lerp(blocking, _block)
	# Al desviar, los antebrazos barren hacia afuera.
	guard.x += s * 0.28 * _parry
	return guard


func _arm_strike_goal(strike: RefCounted, side: int) -> Vector3:
	var rest := _guard_goal(side)
	var p: float = strike.progress()
	var base_y := 0.94 if strike.tech.crouched else 1.44
	var offset := Vector3.UP * base_y
	var wind := Catalog.limb_path(strike.tech, side, 0.0) - offset
	match strike.phase:
		Strike.Phase.WINDUP:
			return rest.lerp(_wind_from, _wind_weight).lerp(wind, smoothstep(0.0, 1.0, p))
		Strike.Phase.ACTIVE:
			return Catalog.limb_path(strike.tech, side, p) - offset
		Strike.Phase.RECOVER:
			if strike.feint:
				var start := rest.lerp(_wind_from, _wind_weight).lerp(wind, smoothstep(0.0, 1.0, float(strike.feint_from)))
				return start.lerp(rest, p) + Vector3(0, 0, 0.14 * sin(p * PI))
			var end := Catalog.limb_path(strike.tech, side, 1.0) - offset
			return end.lerp(rest, smoothstep(0.0, 0.88, p))
	return rest


func _leg_strike_goal(strike: RefCounted, side: int) -> Vector3:
	var p: float = strike.progress()
	var base := Vector3(side * 0.09, 0.56 if strike.tech.crouched else 0.96, 0)
	var wind := Catalog.limb_path(strike.tech, side, 0.0) - base
	match strike.phase:
		Strike.Phase.WINDUP:
			return _wind_from.lerp(wind, smoothstep(0.0, 1.0, p)) if _wind_weight > 0.0 else wind
		Strike.Phase.ACTIVE:
			return Catalog.limb_path(strike.tech, side, p) - base
		Strike.Phase.RECOVER:
			var end := Catalog.limb_path(strike.tech, side, 1.0) - base
			return end.lerp(wind, smoothstep(0.0, 0.74, p))
	return wind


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
				var goal := _guard_goal(int(s)).lerp(_arm_goal[i], _arm_weight[i])
				_solve(arm, chest + frame.call(goal), frame.call(Vector3(s * 0.39, -0.96, -0.10)), weight)
				# La muñeca sigue al antebrazo en lugar de heredar la mano abierta del clip.
				var forearm := _rig.get_bone_global_pose(arm[1])
				var hand := _rig.get_bone_global_pose(arm[2])
				var fingers := forearm.origin.direction_to(hand.origin)
				var palm := (to_rig * (-right * s - Vector3.UP * _arm_weight[i])).slide(fingers).normalized()
				if not palm.is_zero_approx():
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
			_solve(leg, hip + frame.call(_leg_goal[i]), frame.call(Vector3(s * 0.25, 0.35, 1.0)), _leg_weight[i])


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
