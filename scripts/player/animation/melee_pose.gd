extends SkeletonModifier3D
## Superpone a la animación de locomoción el hombro adelantado, la guardia, los
## golpes y las patadas. Brazos y piernas se resuelven con cinemática inversa de dos
## huesos sobre el rig, así que cada segmento conserva su largo. El marco del
## personaje es: x derecha, y arriba, z adelante, en metros.

const KickPose = preload("res://scripts/player/animation/kick_pose.gd")
const StrikeFootwork = preload("res://scripts/player/animation/strike_footwork.gd")
const Strike = preload("res://scripts/player/melee/melee_strike.gd")
const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")

## Giro del torso (rad) con el hombro adelantado en postura de combate.
const TWIST := 0.5
## Cómo se reparte el giro entre Spine, Spine1 y Spine2.
const SPINE_SHARE: Array[float] = [0.4, 0.3, 0.3]
## La cabeza contrarresta parte del giro para seguir mirando al frente.
const HEAD_COUNTER := 0.5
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
## De dónde viene el golpe que se cubre (ver melee_controller.gd).
var _cover := Vector2.ZERO
## Recorrido del desvío (0 → 1 → 0) y hacia qué lado aparta el golpe.
var _slide := 0.0
var _slide_way := 1.0
var _stagger := 0.0
var _idle_phase := 0.0
var _extra_twist := 0.0
var _lean := 0.0
var _roll := 0.0
var _hit := Vector3.ZERO
var _head_snap := Vector2.ZERO
var _low_guard := 0.0
## En plena voltereta no hay guardia ni giro de hombros: manda la animación (0..1).
var _tumble := 0.0
## Bloquea con escudo: la mano principal no sube al rostro.
var _shield := false
## Los pies acompañan la entrada y salida del bloqueo de los antebrazos.
var standing_guard: float:
	get:
		return smoothstep(0.0, 1.0, _block) * (1.0 - _low_guard)

var _wind_sequence := -1
var _wind_from := Vector3.ZERO
var _wind_body := Vector3.ZERO
var _wind_elbow := Vector3.ZERO
var _wind_wrist := 0.0
var _load_shift := 0.0
var _wind_shift := 0.0
var _fingers := [[], []]
var _arm_goal: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _arm_pole: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _arm_weight: Array[float] = [0.0, 0.0]
var _off_arm_offset: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _wrist_roll: Array[float] = [0.0, 0.0]
## Inclinación extra del tronco en los golpes aéreos (rad).
const AIR_ARCH := 0.12
const AIR_CRUNCH := 0.16
var kicks: Array[KickPose] = [KickPose.new(), KickPose.new()]
## Derrapando tras un impulso (0..1), sin haber dado una patada. Lo pone Player.
var skid := 0.0
var punch := preload("res://scripts/player/animation/punch_pose.gd").new()
var rod := preload("res://scripts/player/animation/rod_pose.gd").new()
var footwork: StrikeFootwork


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
	punch.reset()
	rod.reset()
	footwork = null
	_wind_sequence = -1
	_load_shift = 0.0
	_stance = 0.0
	_block = 0.0
	_parry = 0.0
	_cover = Vector2.ZERO
	_slide = 0.0
	_stagger = 0.0
	_idle_phase = 0.0
	_extra_twist = 0.0
	_lean = 0.0
	_roll = 0.0
	_low_guard = 0.0
	_tumble = 0.0
	_shield = false
	_hit = Vector3.ZERO
	_head_snap = Vector2.ZERO
	for i in 2:
		_arm_weight[i] = 0.0
		kicks[i].reset()
		_off_arm_offset[i] = Vector3.ZERO
		_wrist_roll[i] = 0.0
	active = false


## Se llama una vez por paso con el estado del controlador de melee.
var _idle := Strike.new()

func update_pose(delta: float, melee: RefCounted, staff_guard := 0.0) -> void:
	# Los golpes del ogro los dibuja ogre_pose.gd; de aquí solo salen sus sacudidas.
	var strike: Strike = _idle if melee.brute else melee.shown
	_stance = 0.0 if melee.brute else melee.readiness
	_lead = melee.lead_blend
	_parry = melee.guard.parry_flash
	_cover = melee.cover
	var flash: float = melee.guard.deflect_flash
	_slide = sin(PI * flash) if flash > 0.0 else 0.0
	if flash > 0.9:
		_slide_way = signf(_cover.x) if absf(_cover.x) > 0.1 else -signf(melee.lead_blend)
	_hit = melee.reaction * (0.6 if melee.brute else 1.0)
	_head_snap = melee.head_snap
	_shield = melee.shield
	_stagger = move_toward(_stagger, 1.0 if (melee.stagger_left > 0.0 or melee.exposed) and not melee.brute else 0.0, delta * 12.0)
	if _stance > 0.001:
		_idle_phase = fmod(_idle_phase + delta * 4.2, TAU)
	# Cubrirse golpeando (escudo, dos armas) no cambia la pose del golpe.
	var covering: bool = melee.guard.active and not melee.strike.is_busy()
	_low_guard = move_toward(_low_guard, 1.0 if melee.guard.low and covering else 0.0, delta * 9.0)
	_tumble = move_toward(_tumble, 1.0 if melee.flipping else 0.0, delta * 10.0)
	_block = move_toward(_block, 1.0 if covering else 0.0, delta / 0.08)
	var busy: bool = strike.is_busy()
	var punching: bool = busy and strike.kind == Catalog.Kind.PUNCH
	var kicking: bool = busy and strike.kind == Catalog.Kind.KICK
	var bashing: bool = busy and strike.kind == Catalog.Kind.BASH
	var shoving: bool = busy and strike.kind == Catalog.Kind.SHOVE
	var baton_swing: bool = busy and strike.kind == Catalog.Kind.BATON
	var thrust := strike.is_rod_thrust()
	# Dos preparaciones pueden sucederse sin pasar por la guardia. Capturar
	# el miembro y el torso una sola vez por ataque, incluso al amagar dos veces.
	var preparing := strike.phase == Strike.Phase.WINDUP or strike.feint
	if preparing and strike.sequence != _wind_sequence:
		_wind_sequence = strike.sequence
		var index := 1 if strike.side > 0 else 0
		_wind_from = _arm_goal[index]
		if punching:
			var guard := _guard_goal(strike.side) + _off_arm_offset[index]
			_wind_from = guard.lerp(_wind_from, _arm_weight[index])
		_wind_elbow = _arm_pole[index]
		_wind_wrist = _wrist_roll[index]
		_wind_body = Vector3(_extra_twist, _lean, _roll)
		_wind_shift = _load_shift

	var extension := 0.0
	var wind := 0.0
	var carry := 0.0
	var p := strike.progress()
	if preparing:
		var armed := strike.arming() if punching else smoothstep(0.0, 1.0, strike.windup_progress())
		var remaining := 1.0 - strike.feint_return()
		carry = (1.0 - armed) * remaining
		extension = armed * remaining * smoothstep(0.0, 0.58, strike.preparation_sweep())
		wind = armed * remaining - extension
	elif strike.phase == Strike.Phase.ACTIVE:
		var sweep := strike.active_sweep() if thrust else lerpf(strike.entry_sweep, 1.0, p)
		extension = smoothstep(0.0, 0.58, sweep)
		wind = 1.0 - extension
	elif strike.phase == Strike.Phase.RECOVER:
		extension = 1.0 - smoothstep(0.0, 0.62 if punching and strike.tech.get("fluid", false) else 0.82, p)
		if strike.rebound_from >= 0.0:
			var turn := smoothstep(0.0, 0.58, strike.rebound_sweep())
			wind = (1.0 - turn) * extension
			extension *= turn

	punch.update(delta, strike, melee.lead_side)
	rod.update(delta, strike, melee.staff_step)
	footwork = punch
	if rod.weight > punch.weight:
		footwork = rod
	for i in 2:
		kicks[i].update(delta, strike, kicking and strike.side == 2 * i - 1)
	var kick := kicks[1 if strike.side > 0 else 0]
	if skid > 0.0 and not kicking:
		# Frena la pierna del hombro adelantado.
		kicks[1 if melee.lead_side > 0 else 0].skid(skid, melee.lead_side)
	if kicking:
		extension = kick.extension
		wind = kick.weight * (1.0 - extension)
		if strike.phase == Strike.Phase.RECOVER:
			wind *= 1.0 - smoothstep(0.0, 0.60, p)

	for i in 2:
		var side := -1 if i == 0 else 1
		var s := float(side)
		var arm_on: bool = punching and strike.side == side
		var arm_target := 1.0 if arm_on else 0.0
		_arm_weight[i] = move_toward(_arm_weight[i], arm_target,
			delta / (LIMB_BLEND_IN if arm_on else LIMB_BLEND_OUT))
		# Cubriendo la cabeza, los codos se abren.
		var default_pole := Vector3(s * 0.42, -0.92, -0.14).lerp(Vector3(s * 0.9, -0.42, 0.20), maxf(0.0, _cover.y) * _block)
		if arm_on:
			_arm_goal[i] = _arm_strike_goal(strike, side)
			var pole_start := default_pole if _wind_elbow.is_zero_approx() else _wind_elbow
			var relaxed := strike.feint_return()
			if not strike.feint and strike.phase == Strike.Phase.RECOVER:
				relaxed = smoothstep(0.0, 0.62, p) if strike.tech.get("fluid", false) else smoothstep(0.15, 0.95, p)
			var posed := 1.0 - carry - relaxed
			_arm_pole[i] = pole_start * carry + _strike_arm_pole(strike, side) * posed + default_pole * relaxed
			_wrist_roll[i] = _wind_wrist * carry + _strike_wrist_roll(strike, side) * posed
		else:
			_arm_pole[i] = _arm_pole[i].lerp(default_pole, minf(1.0, delta * 18.0))
			_wrist_roll[i] = move_toward(_wrist_roll[i], 0.0, delta * 14.0)

		var off_target := Vector3.ZERO
		if punching and strike.side != side:
			var cheek := Vector3(s * 0.13, 0.17, 0.16)
			off_target = (cheek - _guard_goal(side)) * (extension + 0.65 * wind)
		elif kicking:
			if strike.side == side:
				var balance := Vector3(s * 0.28, -0.24, -0.43) if kick.circular else Vector3(s * 0.16, -0.16, -0.29)
				off_target = balance * extension + Vector3(s * 0.05, 0.02, -0.08) * wind
			else:
				off_target = Vector3(-s * 0.04, 0.085, -0.075) * (extension + wind)
			# Frenando, los brazos se abren para no irse hacia delante.
			off_target += Vector3(s * 0.20, -0.10, 0.06) * kick.brake
		elif shoving and melee.weapon == &"unarmed":
			# Sin arma, las dos palmas salen juntas al frente desde el pecho.
			var chest := Vector3(s * 0.15, 0.02, 0.14)
			var out := Vector3(s * 0.15, 0.05, 0.56)
			off_target = (chest.lerp(out, extension) - _guard_goal(side)) * minf(1.0, extension + wind)
		elif baton_swing and strike.side != side:
			# Recoger la mano libre para despejar el revés y equilibrar el remate.
			off_target = Vector3(s * 0.11, 0.025, -0.12) * rod.wind
			off_target += Vector3(s * 0.17, -0.12, -0.26) * rod.swing
		if not kicking:
			off_target += Vector3(s * 0.20, -0.10, 0.06) * skid
		_off_arm_offset[i] = _off_arm_offset[i].lerp(off_target, minf(1.0, delta * 18.0))

	# El pecho sigue a la pelvis. La mano trasera cruza la línea central.
	var twist_target := 0.0
	var lean := 0.0
	var roll := 0.0
	_load_shift = _wind_shift * carry
	if busy:
		var side := float(strike.side)
		var travel := float(Catalog.travel_sign(strike.cut))
		if punching:
			var hook := travel != 0.0
			var vertical := float(Catalog.vertical_sign(strike.cut))
			var finish := 1.12 if hook else (0.85 if strike.cut == Catalog.Cut.THRUST else 0.76)
			var pull := 0.36 if hook else 0.15
			twist_target = (side * finish - TWIST * _lead * _stance) * extension - side * pull * wind
			lean = (0.04 - vertical * 0.12) * wind - (0.19 - vertical * 0.14) * extension
			roll = side * ((0.06 + vertical * 0.10) * wind - (0.10 + vertical * 0.08) * extension)
		elif kicking:
			var high := maxf(0.0, float(Catalog.vertical_sign(strike.cut)))
			var incline := 0.15 if strike.tech.low_attack else 0.32 + high * 0.19
			# Al frenar en carrera, el peso se echa atrás contra el pie plantado.
			lean = incline * extension - 0.085 * wind + 0.30 * kick.brake
			roll = side * (0.11 * wind + (0.32 if kick.circular else 0.12) * extension)
			# El hombro contrario protege la cara al girar la cadera.
			var counter := 0.32 if kick.circular else 0.20
			twist_target = side * (0.14 * wind - counter * extension) - TWIST * _lead * _stance * kick.weight
		elif bashing:
			# Cargar el hombro del escudo y empujar con todo el peso.
			twist_target = side * (0.62 * extension - 0.34 * wind) - TWIST * _lead * _stance * (wind + extension)
			lean = 0.07 * wind - 0.27 * extension
			roll = side * (0.05 * wind - 0.08 * extension)
			_load_shift += side * (0.30 * extension - 0.20 * wind)
		elif shoving:
			# De frente al rival, recoger el pecho y echar el peso detrás del arma.
			twist_target = -_stance * TWIST * _lead * (wind + extension)
			lean = 0.10 * wind - 0.28 * extension
		elif thrust:
			# Recoger el hombro del arma y dejar que inicie el empuje antes
			# de extender el brazo. A dos manos el otro hombro sigue ayudando.
			var finish := 0.68 if baton_swing else 0.10
			twist_target = side * (finish * extension - 0.50 * wind) - _stance * TWIST * _lead * (wind + extension)
			lean = 0.04 * wind - 0.26 * extension
			roll = side * (0.04 * wind - 0.07 * extension)
		else:
			twist_target = rod.twist - _stance * TWIST * _lead * (rod.wind + rod.swing)
			lean = rod.lean
			roll = rod.roll
		if strike.tech.aerial and not kicking and not strike.tech.flip:
			# Arquearse hacia atrás al armar y encogerse sobre el golpe al soltarlo.
			lean += AIR_ARCH * wind - AIR_CRUNCH * extension
		if thrust:
			var shift_side := _lead
			if melee.staff_step.first_side != 0:
				shift_side = float(melee.staff_step.first_side)
			_load_shift += shift_side * (0.34 * extension - 0.26 * wind)
		twist_target += _wind_body.x * carry
		lean += _wind_body.y * carry
		roll += _wind_body.z * carry
	elif staff_guard > 0.0:
		# Adelantar el hombro de apoyo y dejar la mano principal junto a la
		# cadera. El siguiente ataque recoge este giro en _wind_body.
		twist_target = -_lead * (_stance * TWIST + 0.30) * staff_guard
		lean = -0.085 * staff_guard
		roll = -_lead * 0.04 * staff_guard
		_load_shift = _lead * 0.18 * staff_guard
	elif _shield and _block > 0.0:
		# El hombro del escudo pasa adelante y el cuerpo se recoge detrás.
		var shield_side := -float(melee.main_side)
		twist_target = (shield_side * 0.34 - _lead * _stance * TWIST) * _block
		lean = -0.09 * _block
		_load_shift = shield_side * 0.12 * _block
	if _block > 0.0 and not busy:
		# El cuerpo acompaña a los brazos: gira hacia el lado, se echa atrás arriba y se dobla abajo.
		twist_target -= _cover.x * 0.34 * _block
		lean += (0.11 * maxf(0.0, _cover.y) - 0.22 * maxf(0.0, -_cover.y)) * _block
		roll -= _cover.x * 0.08 * _block
	if _parry > 0.01:
		twist_target += _lead * 0.22 * _parry
		lean += 0.10 * _parry
	twist_target -= _slide_way * 0.40 * _slide
	if not kicking:
		lean += 0.26 * skid
	if _stagger > 0.01:
		lean += 0.24 * _stagger
		twist_target -= _lead * 0.18 * _stagger
	_extra_twist = move_toward(_extra_twist, twist_target, delta * 22.0)
	_lean = move_toward(_lean, lean, delta * 9.0)
	_roll = move_toward(_roll, roll, delta * 9.0)
	active = _hit.length_squared() > 0.0001 or _head_snap.length_squared() > 0.0001 or _stance > 0.001 or _block > 0.001 or _stagger > 0.001 \
		or _arm_weight[0] > 0.0 or _arm_weight[1] > 0.0 or kicks[0].weight > 0.0 or kicks[1].weight > 0.0 or skid > 0.0


# =============================================================================
# OBJETIVOS EN EL MARCO DEL PERSONAJE
# =============================================================================

func support_shift() -> float:
	return clampf(_load_shift, -1.0, 1.0)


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
	if _shield:
		blocking = Vector3(s * 0.21, -0.06, 0.17)
	else:
		# Los dos antebrazos van al lado del golpe: el de ese lado por fuera y el otro cruza delante.
		blocking.x += _cover.x * 0.17 + s * maxf(0.0, s * _cover.x) * 0.05
		blocking.z += maxf(0.0, -s * _cover.x) * 0.10
		var high := maxf(0.0, _cover.y)
		var under := maxf(0.0, -_cover.y) * (1.0 - _low_guard)
		blocking += Vector3(-s * 0.04 * high, 0.20 * high - 0.44 * under, -0.02 * high + 0.08 * under)
	guard = guard.lerp(blocking, _block)
	# Parry: los antebrazos salen al encuentro del golpe.
	guard += Vector3(s * 0.20 + _cover.x * 0.10, 0.08 + _cover.y * 0.09, 0.13) * _parry
	# Desvío: lo acompañan hacia fuera y abajo, y vuelven.
	guard += Vector3(_slide_way * 0.26, -0.11, 0.11) * _slide
	guard += Vector3(s * 0.12, -0.14, -0.06) * _stagger
	return guard


func _arm_strike_goal(strike: Strike, side: int) -> Vector3:
	var rest := _guard_goal(side)
	var p: float = strike.progress()
	if strike.phase == Strike.Phase.WINDUP or strike.feint:
		var wind := _punch_wrist(strike, side, strike.preparation_sweep())
		var prepared := _wind_from.lerp(wind, strike.arming())
		prepared += Vector3(float(side) * 0.05, -0.04, -0.08) * strike.preparation_pull()
		return prepared.lerp(rest, strike.feint_return())
	match strike.phase:
		Strike.Phase.ACTIVE:
			return _punch_wrist(strike, side, strike.active_sweep())
		Strike.Phase.RECOVER:
			var end := _punch_wrist(strike, side, 1.0)
			# El puño rebota del contacto y vuelve enseguida: rápido al salir, suave al llegar.
			var r := 1.0 - pow(1.0 - minf(p / 0.55, 1.0), 2.0) if strike.tech.get("fluid", false) else smoothstep(0.0, 0.80, p)
			var hook := Catalog.travel_sign(strike.cut) != 0
			var arc := Vector3(float(side) * 0.045, -0.035, 0.085 if hook else -0.11) * sin(r * PI)
			return end.lerp(rest, r) + arc
	return rest


## El catálogo describe el centro del puño. Dejar sitio para los nudillos
## y flexionar el codo para cruzar en arco o entrar desde abajo.
func _punch_wrist(strike: Strike, side: int, sweep: float) -> Vector3:
	var wrist := Catalog.limb_path(strike.tech, side, sweep)
	wrist.y -= 0.94 if strike.tech.crouched else 1.44
	var vertical := Catalog.vertical_sign(strike.cut)
	var hook := Catalog.travel_sign(strike.cut) != 0
	var reach := smoothstep(0.0, 0.46, sweep)
	if hook:
		wrist.x += side * 0.085 * reach
		wrist.z -= 0.125 * sin(PI * sweep)
		# El hombro de atrás aún viene girando al abrir el arco.
		if side * _lead < 0.0:
			wrist.z -= 0.075 * sin(PI * smoothstep(0.0, 0.64, sweep))
	elif vertical > 0:
		wrist.z -= 0.105 * reach
	elif vertical == 0:
		wrist.z -= 0.022 * reach
		wrist.y -= 0.034 * reach
	else:
		wrist.z -= 0.05 * reach
	if vertical < 0:
		wrist.y += 0.19 * (1.0 - reach) + 0.055 * reach
	elif vertical > 0:
		wrist.y -= 0.055 * reach
	return wrist


func _strike_arm_pole(strike: RefCounted, side: int) -> Vector3:
	var s := float(side)
	var across := Catalog.travel_sign(strike.cut)
	var vertical := Catalog.vertical_sign(strike.cut)
	if across != 0:
		return Vector3(s * 0.92, -0.08 - vertical * 0.68, 0.42)
	if vertical > 0:
		return Vector3(s * 0.30, -0.95, 0.32)
	if vertical < 0:
		return Vector3(s * 0.85, 0.32, 0.18)
	return Vector3(s * 0.32, -0.88, -0.12)


func _strike_wrist_roll(strike: RefCounted, side: int) -> float:
	var s := float(side)
	var across := Catalog.travel_sign(strike.cut)
	var vertical := Catalog.vertical_sign(strike.cut)
	if across != 0 and vertical == 0:
		return -s * 0.85
	if vertical > 0:
		return s * 1.1
	return 0.0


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
	var frame := to_rig * Basis(right, Vector3.UP, forward).scaled(Vector3.ONE * unit)

	var twist := (_stance * TWIST * _lead + _extra_twist + _hit.y * 0.32) * (1.0 - _tumble)
	for i in _spine.size():
		_rotate_bone(_spine[i], to_rig * right, (_lean + _hit.z * 0.44) * SPINE_SHARE[i])
		_rotate_bone(_spine[i], to_rig * -forward, (_roll - _hit.x * 0.38) * SPINE_SHARE[i])
	if absf(twist) > 0.0001:
		var axis := to_rig * Vector3.UP
		for i in _spine.size():
			_rotate_bone(_spine[i], axis, twist * SPINE_SHARE[i])
		for bone in _head:
			_rotate_bone(bone, axis, -twist * HEAD_COUNTER)

	if _head_snap.length_squared() > 0.0001:
		for bone in _head:
			_rotate_bone(bone, to_rig * right, _head_snap.x * 0.24)
			_rotate_bone(bone, to_rig * Vector3.UP, _head_snap.y * 0.30)

	# Mantener la mirada al frente al inclinar el torso.
	var focus := maxf(footwork.weight if footwork else 0.0, maxf(kicks[0].weight, kicks[1].weight))
	if focus > 0.001:
		for bone in _head:
			_rotate_bone(bone, to_rig * right, -_lean * 0.38 * focus)
			_rotate_bone(bone, to_rig * -forward, -_roll * 0.28 * focus)

	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var arm: Array = _arms[i]
		if not -1 in arm:
			var guard_weight := maxf(_stance, _block) * (1.0 - _tumble)
			var weight := maxf(guard_weight, _arm_weight[i])
			if weight > 0.001:
				var chest := _chest()
				var off_goal := _guard_goal(int(s)) + _off_arm_offset[i]
				var goal := off_goal.lerp(_arm_goal[i], _arm_weight[i])
				if i == punch.hand and punch.contact > 0.0:
					# La transferencia de peso mueve el pecho bajo la trayectoria de contacto.
					var center := _rig.to_local(_visuals.global_position) + frame.y * punch.contact_height
					chest = chest.lerp(center, punch.contact)
				var pole := _arm_pole[i] if not _arm_pole[i].is_zero_approx() else Vector3(s * 0.42, -0.92, -0.14)
				_solve(arm, chest + frame * goal, frame * pole, weight)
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
		if kicks[i].weight > 0.001:
			var origin := _rig.to_local(_visuals.global_position)
			kicks[i].apply(_rig, _legs[i], Transform3D(frame, origin))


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


## Para las poses que vienen después y necesitan mover una extremidad.
func solve(chain: Array, target: Vector3, pole: Vector3, weight: float) -> void:
	_solve(chain, target, pole, weight)


## Rotar solo el hueso padre conserva el largo de cada segmento.
func _direct(bone: int, child: int, direction: Vector3, weight: float) -> void:
	var pose := _rig.get_bone_global_pose(bone)
	var axis := pose.origin.direction_to(_rig.get_bone_global_pose(child).origin)
	var wanted := axis if weight <= 0.0 else axis.slerp(direction, clampf(weight, 0.0, 1.0))
	pose.basis = Basis(Quaternion(axis, wanted)) * pose.basis
	_rig.set_bone_global_pose(bone, pose)
