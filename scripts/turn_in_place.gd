extends SkeletonModifier3D
## Pasos de giro sobre la pose de reposo. Solo modifica el esqueleto, después de AnimationPlayer.

const STEP_ANGLE := deg_to_rad(22.0)
const STEP_DURATION := 0.36
const DOUBLE_SUPPORT_TIME := 0.08
const MAX_TWIST := deg_to_rad(58.0)
## En guardia los tobillos están casi en línea. Un desfase mayor acabaría
## cruzando la pierna trasera por delante de la otra al pivotar.
const GUARD_TWIST := deg_to_rad(15.0)

class Leg:
	var thigh: int
	var knee: int
	var foot: int
	var toe: int
	var tip: int
	var lag := 0.0

	func _init(rig: Skeleton3D, side: String) -> void:
		foot = rig.find_bone("mixamorig_" + side + "Foot")
		toe = rig.find_bone("mixamorig_" + side + "ToeBase")
		tip = rig.find_bone("mixamorig_" + side + "Toe_End")
		knee = rig.get_bone_parent(foot)
		thigh = rig.get_bone_parent(knee)

var grounded_idle := false
## Giro local de los apoyos para el IK que se ejecuta después de este modificador.
var foot_yaw := Vector2.ZERO
var _guard := 0.0
var _kneel_blend := false
var _rig: Skeleton3D
var _to_body: Transform3D
var _to_rig: Transform3D
var _up_in_rig: Vector3
var _hips: int
var _spine: int
var _left: Leg
var _right: Leg
var _swing: Leg
var _yaw := 0.0
var _phase := 0.0
var _support_remaining := 0.0
var _stride := 0.0
var _rest_time := 0.0

func setup(body: Node3D, rig: Skeleton3D) -> void:
	_rig = rig
	_to_body = body.global_transform.affine_inverse() * rig.global_transform
	_to_rig = _to_body.affine_inverse()
	_up_in_rig = (_to_rig.basis * Vector3.UP).normalized()
	_hips = rig.find_bone("mixamorig_Hips")
	_spine = rig.find_bone("mixamorig_Spine")
	_left = Leg.new(rig, "Left")
	_right = Leg.new(rig, "Right")
	active = false
	rig.add_child(self)

func set_ground_pose(standing: bool, kneel_blend: bool, guard := 0.0) -> void:
	grounded_idle = standing and not kneel_blend
	_guard = guard
	if kneel_blend and not _kneel_blend:
		_yaw = 0.0
		_left.lag = 0.0
		_right.lag = 0.0
		_swing = null
		_support_remaining = 0.0
		influence = 1.0
		active = true
	_kneel_blend = kneel_blend

func add_yaw(yaw: float) -> void:
	if grounded_idle and yaw != 0.0:
		_yaw += yaw
		influence = 1.0
		active = true

func _process_modification_with_delta(delta: float) -> void:
	foot_yaw = Vector2.ZERO
	if _kneel_blend:
		_clear_floor(_left)
		_clear_floor(_right)
		return
	if grounded_idle:
		_advance_step(delta)
	else:
		# Dejar que el clip de movimiento tome el relevo aunque haya un pie en el aire.
		_yaw = 0.0
		influence = move_toward(influence, 0.0, delta / 0.08)
		if influence <= 0.0:
			_left.lag = 0.0
			_right.lag = 0.0
			_swing = null
	if _swing == null and _left.lag == 0.0 and _right.lag == 0.0:
		_support_remaining = 0.0
		active = false
		return
	_apply_pose()

func _advance_step(delta: float) -> void:
	# Cada pie conserva su orientación de apoyo hasta que le toca dar el paso.
	# El límite permite pivotar en giros bruscos sin retorcer la rodilla.
	_left.lag = clampf(_left.lag + _yaw, -MAX_TWIST, MAX_TWIST)
	_right.lag = clampf(_right.lag + _yaw, -MAX_TWIST, MAX_TWIST)
	_rest_time = _rest_time + delta if _yaw == 0.0 else 0.0
	_yaw = 0.0
	var lag := maxf(absf(_left.lag), absf(_right.lag))
	# Dejar ambos pies apoyados entre pasos, incluso si el mouse sigue girando.
	if _support_remaining > 0.0:
		_support_remaining = maxf(_support_remaining - delta, 0.0)
		return
	if _swing == null and lag >= STEP_ANGLE:
		# Con ambos pies plantados abre el del lado del giro. Luego sigue el más atrasado.
		if is_equal_approx(_left.lag, _right.lag):
			_swing = _left if _left.lag > 0.0 else _right
		else:
			_swing = _left if absf(_left.lag) > absf(_right.lag) else _right
		_phase = 0.0
		# El ángulo cambia la amplitud del paso sin acelerarlo.
		_stride = lerpf(0.60, 1.0, smoothstep(STEP_ANGLE, MAX_TWIST, lag))
	if _swing != null:
		_phase = minf(_phase + delta / STEP_DURATION, 1.0)
		if _phase >= 1.0:
			_swing.lag = 0.0
			_swing = null
			_support_remaining = DOUBLE_SUPPORT_TIME
	elif _rest_time > 0.12:
		# Un ajuste fino de la mirada se relaja sin disparar un paso completo.
		_left.lag = move_toward(_left.lag, 0.0, delta * 0.8)
		_right.lag = move_toward(_right.lag, 0.0, delta * 0.8)

func _apply_pose() -> void:
	var arc := 0.0
	# Acotar el giro antes de interpolar para que el pie empiece a
	# recuperar su posición desde el momento en que se despega.
	var limit := lerpf(MAX_TWIST, GUARD_TWIST, _guard)
	var left_angle := clampf(-_left.lag, -limit, limit)
	var right_angle := clampf(-_right.lag, -limit, limit)
	if _swing != null:
		arc = _stride * pow(sin(PI * _phase), 1.6) * lerpf(1.0, 0.42, _guard)
		var remaining := 1.0 - smoothstep(0.0, 1.0, _phase)
		if _swing == _left:
			left_angle *= remaining
		else:
			right_angle *= remaining
	foot_yaw = Vector2(left_angle, right_angle) * influence
	var left := _foot_target(_left, left_angle, -arc if _swing == _left else 0.0)
	var right := _foot_target(_right, right_angle, arc if _swing == _right else 0.0)
	# Transferir el peso al apoyo mientras el pecho sigue la mirada.
	var hips := _to_body * _rig.get_bone_global_pose(_hips)
	var twist := (left_angle + right_angle) * 0.30
	var support := 1.0 if _swing == _left else -1.0
	hips.origin += Vector3(0.045 * support, -0.025, 0.0) * arc
	hips.basis = Basis(Vector3.UP, twist) * hips.basis
	_rig.set_bone_global_pose(_hips, _to_rig * hips)
	var chest := _rig.get_bone_global_pose(_spine)
	# Compensar el 80 % del giro de cadera sobre el mismo eje vertical.
	# Así se conserva la escala sin convertir una base escalada en cuaternión.
	chest.basis = Basis(_up_in_rig, -0.8 * twist) * chest.basis
	_rig.set_bone_global_pose(_spine, chest)
	_place_leg(_left, left)
	_place_leg(_right, right)

func _foot_target(leg: Leg, angle: float, swing: float) -> Transform3D:
	var foot := _to_body * _rig.get_bone_global_pose(leg.foot)
	if swing != 0.0:
		foot.origin += Vector3(0.065 * swing, 0.12 * absf(swing), -0.025 * absf(swing))
		var pitch := -0.35 * absf(swing) * cos(PI * _phase)
		foot.basis = Basis(Vector3.RIGHT, pitch) * foot.basis
	return _to_rig * foot.rotated(Vector3.UP, angle)

# El talón se eleva al arrodillarse. Comprobar ambos extremos de la punta
# permite conservar la inclinación del pie y corregir solo la penetración.
func _clear_floor(leg: Leg) -> void:
	var toe := _to_body * _rig.get_bone_global_pose(leg.toe).origin
	var tip := _to_body * _rig.get_bone_global_pose(leg.tip).origin
	var lift := -minf(toe.y, tip.y)
	if lift > 0.0:
		var target := _rig.get_bone_global_pose(leg.foot)
		target.origin += _to_rig.basis * Vector3.UP * lift
		_place_leg(leg, target)

# IK de dos segmentos. Conservar la dirección de flexión de la pose de pie o agachada.
func _place_leg(leg: Leg, target: Transform3D) -> void:
	var thigh := _rig.get_bone_global_pose(leg.thigh)
	var knee := _rig.get_bone_global_pose(leg.knee)
	var foot := _rig.get_bone_global_pose(leg.foot)
	var a := thigh.origin.distance_to(knee.origin)
	var b := knee.origin.distance_to(foot.origin)
	var distance := clampf(thigh.origin.distance_to(target.origin), absf(a - b) + 0.001, a + b - 0.001)
	var axis := thigh.origin.direction_to(target.origin)
	var initial_axis := thigh.origin.direction_to(foot.origin)
	var pole := (knee.origin - thigh.origin).slide(initial_axis).normalized()
	var bend := Quaternion(initial_axis, axis) * pole
	var along := (a * a + distance * distance - b * b) / (2.0 * distance)
	var joint := thigh.origin + axis * along + bend * sqrt(maxf(0.0, a * a - along * along))
	thigh.basis = Basis(Quaternion(thigh.origin.direction_to(knee.origin), thigh.origin.direction_to(joint))) * thigh.basis
	_rig.set_bone_global_pose(leg.thigh, thigh)
	knee = _rig.get_bone_global_pose(leg.knee)
	foot = _rig.get_bone_global_pose(leg.foot)
	knee.basis = Basis(Quaternion(knee.origin.direction_to(foot.origin), knee.origin.direction_to(target.origin))) * knee.basis
	_rig.set_bone_global_pose(leg.knee, knee)
	foot = _rig.get_bone_global_pose(leg.foot)
	foot.basis = target.basis
	_rig.set_bone_global_pose(leg.foot, foot)
