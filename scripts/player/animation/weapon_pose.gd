extends SkeletonModifier3D
## Los puntos de agarre se calculan en metros locales del personaje.
## Se resuelven después de la locomoción, sin reemplazar las piernas.

const ArmIK = preload("res://scripts/player/animation/arm_ik.gd")
const RodPose = preload("res://scripts/player/animation/rod_pose.gd")
const Model = preload("res://scripts/player/weapons/weapon_model.gd")
const Guns = preload("res://scripts/player/weapons/gun_catalog.gd")
const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")
const Strike = preload("res://scripts/player/melee/melee_strike.gd")

const STAFF_GUARD_TIME := 0.20
const STAFF_ELEVATION := deg_to_rad(64.0)
const STAFF_TILT := deg_to_rad(13.0)
const STAFF_GRIP_SLIDE := 0.05

var model := Model.new()
var weapon: StringName = &"unarmed"
var side := 1
var aim := 0.0
var recoil := 0.0
var reload_blend := 0.0
var block := 0.0
## La vara larga se eleva por delante del cuerpo. El mismo peso mueve el
## agarre, los codos, el tronco y los apoyos al entrar y salir del bloqueo.
var staff_low := 0.0
var staff_side := 1.0
var staff_guard: float:
	get:
		return smoothstep(0.0, 1.0, block) * (1.0 - staff_low) if Catalog.is_long(weapon) else 0.0
var rod_plane := Plane()
var rod_pose: RodPose
var aim_point := Vector3.FORWARD * 100
## 0 = agarre con IK; 1 = el arma acompaña la mano animada (rodadas, giros, trepadas).
var loose := 0.0
var loose_target := false
## La mano secundaria está libre: la pistola (versátil) se toma con las dos manos.
var support_free := false
## Segundos para pasar de un modo al otro.
const LOOSE_BLEND_TIME := 0.14
## Sacar o guardar: 0 = el arma en su sitio del cuerpo, 1 = en la mano. Lo avanza
## el controlador de armas.
var draw := 1.0
## Callable(id) -> Transform3D o null: el sitio del arma sobre el cuerpo, en ejes
## del personaje (ver body_gear.gd). Sin él, el arma aparece directamente en la mano.
var mount_of := Callable()
## Callable() -> [Transform3D del escudo en ejes del personaje, cuánto está levantado],
## o null sin escudo en la mano. La pistola se aparta para asomar junto a su canto.
var shield_of := Callable()
## Media anchura del escudo, y holgura (m) para la mano y el arma junto al canto.
const SHIELD_HALF_WIDTH := 0.26
const SHIELD_GAP := 0.07
## Primer tramo de `draw`: la mano va hasta el arma. En el resto, la lleva.
const REACH_PART := 0.35
## La segunda mano se suma al final del gesto.
const SUPPORT_FROM := 0.85
## Postura tumbada en curso (clip sin "_crawl"), o vacía. El tronco ya está orientado
## por la animación; aquí cambian el agarre, los codos y la distancia al suelo.
var lying: StringName = &""
## Dónde queda el arma respecto del centro de los hombros: [pistola, arma larga].
## Boca arriba pasa por encima del vientre y las rodillas.
const LYING_OFFSETS := {
	&"prone": [Vector3(0.07, 0.03, -0.52), Vector3(0.15, 0.03, -0.27)],
	&"prone_side_left": [Vector3(0.0, 0.05, -0.48), Vector3(0.0, 0.05, -0.27)],
	&"prone_side_right": [Vector3(0.0, 0.05, -0.48), Vector3(0.0, 0.05, -0.27)],
	&"prone_supine": [Vector3(0.05, 0.31, -0.42), Vector3(0.10, 0.31, -0.24)],
}
const LYING_RESPONSE := 14.0
## Altura mínima (m) de muñecas, codos y boca del arma sobre el suelo.
const FLOOR_CLEARANCE := 0.06
var _lying_offset := Vector3.ZERO
var _body: CharacterBody3D
var _rig: Skeleton3D
var _shoulders: Array[int] = []
var _hands: Array[int] = []
var _fingers := [[], []]
var _strike: Strike
## El arma rebotando en una guardia (ver melee_controller.gd): manda sobre el golpe.
var bounce := Strike.new()
var _shown: Strike:
	get:
		return bounce if bounce.is_busy() else _strike
var _swing_from := Transform3D.IDENTITY
var _use_swing_from := false
## Arma de la mano secundaria, colocada por off_hand_pose.gd; null si no lleva.
var off_model: Node3D
## Cuánto sujeta la segunda mano la empuñadura de un arma de una mano (0..1).
var both := 0.0
var both_target := false
const BOTH_TIME := 0.16
## La segunda mano va detrás de la principal, junto al pomo.
const BOTH_GRIP := 0.105
## Al pasar el golpe a la otra mano, la que acababa de golpear vuelve sin saltos.
## Índice 0: principal; 1: secundaria.
const SETTLE_TIME := 0.24
var _settle_from: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _settle: Array[float] = [0.0, 0.0]
## Mientras golpea una mano, la otra se recoge hacia fuera para no estorbar (0..1).
const APART := Vector3(0.12, -0.05, 0.15)
var _apart: Array[float] = [0.0, 0.0]
var _last_chest := Vector3.ZERO


func setup(body: CharacterBody3D, rig: Skeleton3D, strike: Strike) -> void:
	_body = body
	_rig = rig
	_strike = strike
	for i in 2:
		var prefix := "mixamorig_Left" if i == 0 else "mixamorig_Right"
		_shoulders.append(rig.find_bone(prefix + "Arm"))
		_hands.append(rig.find_bone(prefix + "Hand"))
		var fingers: Array = _fingers[i]
		for finger in ["Index", "Middle", "Ring", "Pinky"]:
			for joint in range(1, 4):
				fingers.append(rig.find_bone(prefix + "Hand" + finger + str(joint)))
	model.name = "Weapon"
	body.add_child(model)
	rig.add_child(self)
	set_drawn(false)


func set_drawn(drawn: bool) -> void:
	if not drawn:
		_last_chest = Vector3.ZERO
	if drawn and not active:
		# Al desenfundar durante una maniobra, aparecer directamente en la mano.
		loose = 1.0 if loose_target else 0.0
	active = drawn
	model.visible = drawn


## El agarre completo está listo: sin maniobra en curso ni transición.
func gripping() -> bool:
	return active and loose == 0.0


## Transformación del arma (local al personaje) si la mano principal la sostiene
## tal como queda la muñeca, con los mismos ejes que usa el IK.
func _in_hand() -> Transform3D:
	var gun := Guns.is_gun(weapon)
	var main := 1 if side > 0 else 0
	var hand := _rig.get_bone_global_pose(_hands[main])
	var to_body := _body.global_transform.affine_inverse() * _rig.global_transform
	var hand_body := to_body * Transform3D(hand.basis.orthonormalized(), hand.origin)
	var fingers := Vector3.FORWARD if gun else Vector3.DOWN
	var palm := Vector3(-side, 0, 0)
	# En este rig +Y apunta a los dedos y +Z a la palma.
	var grip_axes := Basis(fingers.cross(palm), fingers, palm)
	var orientation := hand_body.basis.orthonormalized() * grip_axes.inverse()
	return Transform3D(orientation, hand_body.origin - orientation * _wrist(true))


func _shoulder(i: int) -> Vector3:
	return _body.to_local(_rig.to_global(_rig.get_bone_global_pose(_shoulders[i]).origin))


func chest() -> Vector3:
	return (_shoulder(0) + _shoulder(1)) * 0.5


func firearm_grip() -> Transform3D:
	var rifle := Guns.is_long(weapon)
	var pivot := chest()
	var pitch := clampf(atan2(aim_point.y - pivot.y, -aim_point.z), -1.2, 1.2)
	var lift := Basis(Vector3.RIGHT, pitch)
	var offset := Vector3(0.13, -0.075, -0.24) if rifle else Vector3(0.19, -0.14, -0.39)
	var raised := Vector3(0.118, 0.036, -0.248) if rifle else Vector3(0.108, 0.068, -0.608)
	offset = offset.lerp(raised, aim)
	if lying != &"":
		offset = _lying_offset
	offset.x *= side
	offset.z += recoil * (0.063 if rifle else 0.04) + 0.09 * reload_blend
	offset.y -= 0.11 * reload_blend
	var center := pivot + lift * offset
	center.x = _beside_shield(center.x)
	var bore := center + lift.y * Model.BORE
	var direction := bore.direction_to(aim_point)
	var orientation := Basis.looking_at(direction, Vector3.UP) if direction.z < -0.01 else lift
	orientation *= Basis(Vector3.RIGHT, recoil * (0.11 if rifle else 0.22) + 0.44 * reload_blend)
	orientation *= Basis(Vector3.BACK, side * 0.55 * reload_blend)
	if lying != &"":
		return _above_floor(_fit(_above_floor(Transform3D(orientation, center))))
	return _fit(Transform3D(orientation, center))


## Lleva `x` hacia el lado del arma lo que haga falta para librar el escudo levantado.
func _beside_shield(x: float) -> float:
	var shield: Variant = shield_of.call() if shield_of.is_valid() else null
	if shield == null:
		return x
	var placed: Transform3D = shield[0]
	var edge := -INF
	for way in [-1.0, 1.0]:
		edge = maxf(edge, (placed * Vector3(way * SHIELD_HALF_WIDTH, 0.0, -0.07)).x * side)
	return lerpf(x, maxf(x * side, edge + SHIELD_GAP) * side, shield[1])


## Al mirar hacia abajo, levantar el arma entera en vez de hundirla en el suelo.
func _above_floor(grip: Transform3D) -> Transform3D:
	var low := minf((grip * model.muzzle).y, (grip * _wrist(true)).y)
	if not _one_handed():
		low = minf(low, (grip * _wrist(false)).y)
	grip.origin.y += maxf(0.0, FLOOR_CLEARANCE - low)
	return grip


func set_lying(clip: StringName, delta: float) -> void:
	if clip != &"" and LYING_OFFSETS.has(clip):
		var target: Vector3 = LYING_OFFSETS[clip][1 if Guns.is_long(weapon) else 0]
		_lying_offset = target if lying == &"" else _lying_offset.lerp(target, 1.0 - exp(-LYING_RESPONSE * delta))
	lying = clip


## Tumbado, el codo conserva el lado que le da la animación (apoyado hacia fuera o
## recogido de costado) y solo se levanta lo justo para no entrar en el suelo.
static func lying_pole(rig: Skeleton3D, body: Node3D, hand: int, goal: Vector3) -> Vector3:
	var elbow := rig.get_bone_parent(hand)
	var shoulder := rig.get_bone_global_pose(rig.get_bone_parent(elbow)).origin
	var joint := rig.get_bone_global_pose(elbow).origin
	var pole := joint - shoulder
	var a := shoulder.distance_to(joint)
	var b := joint.distance_to(rig.get_bone_global_pose(hand).origin)
	var axis := shoulder.direction_to(goal)
	var d := clampf(shoulder.distance_to(goal), absf(a - b) + 0.001, a + b - 0.001)
	var along := (a * a - b * b + d * d) / (2.0 * d)
	var bend := sqrt(maxf(0.0, a * a - along * along))
	var up := (rig.global_basis.inverse() * Vector3.UP).normalized()
	var to_body := body.global_transform.affine_inverse() * rig.global_transform
	for step in 9:
		var candidate := pole.normalized().lerp(up, step / 8.0)
		var bent := shoulder + axis * along + candidate.slide(axis).normalized() * bend
		if (to_body * bent).y >= FLOOR_CLEARANCE:
			return candidate
	return up


func _rod_position(offset: Vector3, yaw: float, pitch: float, roll := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, roll), offset)


## Manos junto a la cintura, punta hacia arriba y ligeramente hacia el lado
## de la mano principal. Inclinar en el plano frontal evita torcer las muñecas.
func _staff_guard_grip() -> Transform3D:
	var orientation := Basis(Vector3.FORWARD, staff_side * STAFF_TILT) * Basis(Vector3.RIGHT, STAFF_ELEVATION)
	return Transform3D(orientation, Vector3(staff_side * 0.085, -0.465, -0.305))


## Si la vara ya estaba visible, el siguiente gesto parte de su posición actual.
func begin_swing(_kind: int, _cut: int) -> void:
	_use_swing_from = gripping() and not _last_chest.is_zero_approx() and Catalog.is_weapon(weapon)
	var off: bool = _strike.tech.get("off_hand", false)
	if off and off_model == null:
		_use_swing_from = false
	if off_model and _use_swing_from:
		var other := 0 if off else 1
		_settle_from[other] = (model if off else off_model).transform
		_settle_from[other].origin -= _last_chest
		_settle[other] = 1.0
	if _use_swing_from:
		_swing_from = (off_model if off else model).transform
		# Fuera del modificador el esqueleto ya ha vuelto a la locomoción.
		_swing_from.origin -= _last_chest
		_settle[int(off)] = 0.0


## La guardia corta la recuperación: el arma va a cubrir desde donde estaba.
func cut_recovery() -> void:
	var off: bool = _strike.tech.get("off_hand", false)
	if not gripping() or _last_chest.is_zero_approx() or not Catalog.is_weapon(weapon) or (off and off_model == null):
		return
	_settle_from[int(off)] = (off_model if off else model).transform
	_settle_from[int(off)].origin -= _last_chest
	_settle[int(off)] = 1.0


## La mano se recoge junto a las costillas, con la punta ya mirando al frente.
## La vara larga reserva sitio para el brazo de apoyo. Tanto el contacto como
## el amague recorren esta misma línea, en coordenadas relativas al pecho.
func _thrust_grip(sweep: float, long: bool, dip: float, recoil_weight: float) -> Transform3D:
	var t := clampf(sweep / Strike.THRUST_REACH, 0.0, 1.0)
	var push := lerpf(t, smoothstep(0.0, 1.0, t), 0.55)
	var drawn := Vector3(side * 0.275, -0.32, 0.14)
	var extended := Vector3(side * 0.09, -0.185, -0.29) if long else Vector3(side * 0.145, -0.165, -0.59)
	var hand := drawn.lerp(extended, push)
	hand.y -= dip * 0.05
	var yaw := side * lerpf(0.19 if long else 0.24, 0.06, push)
	var pitch := lerpf(0.09, 0.015, push) + 0.26 * recoil_weight
	return _rod_position(hand, yaw, pitch)


func _cut_grip(sweep: float, long: bool, dip: float, travel: float, vertical: float) -> Transform3D:
	var t := 2.0 * sweep - 1.0
	var lateral := travel * t
	var extension := sin(PI * clampf(sweep, 0.0, 1.0))
	var forward := 0.265 + extension * (0.052 if long else 0.19)
	var hand := Vector3(side * 0.046 + lateral * (0.08 if long else 0.205),
		-0.12 + vertical * t * 0.22 - dip * 0.06, -forward)
	var pitch := vertical * t * (1.12 if travel == 0.0 else 0.82)
	if vertical == 0.0:
		pitch = -0.16 * t
	var roll := (travel * 0.34 if travel != 0.0 else side * 0.16) * extension
	return _rod_position(hand, -lateral * 1.19, pitch, roll)


## Con `sample`, el agarre de la mano que golpea en ese punto del arco (zona de daño).
## Sin él, el de la mano principal en este momento.
func rod_grip(strike: Strike, sample := -1.0) -> Transform3D:
	return _hand_grip(strike, sample, sample >= 0.0 and strike.tech.get("off_hand", false))


## Agarre actual del arma de la mano secundaria, en ejes del personaje.
func off_grip() -> Transform3D:
	return _body.global_transform.affine_inverse() * _hand_grip(_shown, -1.0, true)


## La mano secundaria usa los mismos gestos en espejo.
func _hand_grip(strike: Strike, sample: float, off: bool) -> Transform3D:
	var main_side := side
	if off:
		side = -side
	var grip := _side_grip(strike, sample, off)
	side = main_side
	return grip


func off_wrist() -> Vector3:
	return Vector3(-side * 0.032, 0.074, 0.0)


func _side_grip(strike: Strike, sample: float, off: bool) -> Transform3D:
	var swinging: bool = strike.is_busy() and strike.tech.get("off_hand", false) == off
	var long := Catalog.is_long(weapon)
	var idle_breath := sin(Time.get_ticks_msec() * 0.0032) * (1.0 - block)
	var rest := _rod_position(Vector3(side * 0.18, -0.28 + idle_breath * 0.012, -0.28),
		side * (0.64 if long else -0.18), (0.70 if long else 0.94) + idle_breath * 0.022)
	var guard := _rod_position(Vector3(side * 0.24, -0.14, -0.39), side * 1.37, 0.53)
	var raised := block
	if long and block > 0.0:
		guard = _staff_guard_grip().interpolate_with(guard, staff_low)
		raised = smoothstep(0.0, 1.0, block)
	var grip := rest.interpolate_with(guard, raised)
	if long and block > 0.0:
		# Despejar el torso al levantar la punta y asentar después los codos.
		grip.origin.z -= 0.04 * sin(PI * raised) * (1.0 - staff_low)
	if swinging and strike.kind in [Catalog.Kind.BATON, Catalog.Kind.STAFF]:
		var travel := float(Catalog.travel_sign(strike.cut))
		var p := strike.progress()
		var sweep := sample
		var weight := 1.0
		var recover_dip := 0.0
		var preparing := sample < 0.0 and (strike.phase == Strike.Phase.WINDUP or strike.feint)
		if preparing:
			sweep = strike.preparation_sweep()
			weight = smoothstep(0.0, 1.0, strike.windup_progress())
		elif sample < 0.0:
			if strike.phase == Strike.Phase.ACTIVE:
				sweep = strike.active_sweep()
			elif strike.rebound_from >= 0.0:
				sweep = strike.rebound_sweep()
				weight = 1.0 - smoothstep(0.24, 1.0, p)
			else:
				sweep = 1.0 + 0.07 * sin(minf(p * 1.6, 1.0) * PI)
				weight = 1.0 - smoothstep(0.05, 0.96, p)
				recover_dip = sin(p * PI)
		var recoil_weight := strike.recoil_weight() if strike.rebound_from >= 0.0 and sample < 0.0 else 0.0
		var swing: Transform3D
		var thrust := strike.is_rod_thrust()
		if thrust:
			swing = _thrust_grip(sweep, long, recover_dip, recoil_weight)
		else:
			var vertical := float(Catalog.vertical_sign(strike.cut))
			swing = _cut_grip(sweep, long, recover_dip, travel, vertical)
		swing.origin += strike.rebound_normal * 0.10 * recoil_weight
		if preparing:
			var start := _swing_from if _use_swing_from else grip
			var armed := start.interpolate_with(swing, weight)
			if not thrust:
				armed.origin += Vector3(-travel * 0.045, 0.035, 0.045) * strike.preparation_pull()
			grip = armed.interpolate_with(grip, strike.feint_return())
		else:
			grip = grip.interpolate_with(swing, weight)
	elif not off and _use_swing_from and strike.kind == Catalog.Kind.KICK and strike.phase == Strike.Phase.WINDUP:
		# Al encadenar una patada, recoger la vara mientras se levanta la pierna.
		grip = _swing_from.interpolate_with(grip, smoothstep(0.0, 1.0, strike.progress()))
	if sample < 0.0 and not swinging:
		grip.origin += APART * Vector3(side, 1, 1) * smoothstep(0.0, 1.0, _apart[int(off)])
	if sample < 0.0 and _settle[int(off)] > 0.0:
		grip = grip.interpolate_with(_settle_from[int(off)], smoothstep(0.0, 1.0, _settle[int(off)]))
	# A dos manos el agarre va hacia el centro, donde llegan los dos brazos.
	grip.origin.x *= 1.0 - 0.55 * both
	grip.origin += chest()
	return _body.global_transform * _fit(grip)


## Primero recoger las manos. Si todavía falta espacio, girar la vara hacia
## la tangente de la superficie conservando su largo y los dos agarres.
func _clear_rod(grip: Transform3D) -> Transform3D:
	var normal := rod_plane.normal
	if normal.is_zero_approx():
		return grip
	var axis := -grip.basis.z.normalized()
	var depth := 0.04 - rod_plane.distance_to(grip.origin + axis * model.rod_length)
	if depth <= 0.0:
		return grip
	grip.origin += normal * minf(depth, 0.08)
	if depth > 0.08:
		var tangent := axis.slide(normal)
		if tangent.is_zero_approx():
			tangent = (Vector3.UP if absf(normal.y) < 0.95 else Vector3.FORWARD).slide(normal)
		var dot := clampf((0.04 - rod_plane.distance_to(grip.origin)) / model.rod_length, -1.0, 1.0)
		var goal := normal * dot + tangent.normalized() * sqrt(1.0 - dot * dot)
		grip.basis = Basis(Quaternion(axis, goal)) * grip.basis
	return _fit(grip)


## Una sola mano: las armas cortas siempre; la pistola si la otra mano lleva algo.
func _one_handed() -> bool:
	return (Catalog.is_weapon(weapon) and not Catalog.is_long(weapon) and both <= 0.0) or (weapon == &"pistol" and not support_free)


func _wrist(main: bool) -> Vector3:
	if weapon == &"pistol" and not main:
		# Agarre a dos manos: la segunda mano envuelve la empuñadura por debajo.
		return Vector3(-side * 0.040, -0.045, 0.070)
	if Guns.is_gun(weapon):
		return Vector3(side * 0.033, -0.008, 0.077) if main else Vector3(-side * 0.017, -0.028, -Model.SUPPORT + 0.068)
	var hand_side := side if main else -side
	if not Catalog.is_long(weapon):
		return Vector3(hand_side * 0.032, 0.074, 0.0 if main else BOTH_GRIP)
	var wrist := Vector3(hand_side * 0.032, 0.074, 0.0 if main else -Model.SUPPORT)
	if staff_guard > 0.0:
		# Al cambiar de hombro, las manos intercambian la altura de agarre.
		# Separar las muñecas cuando se cruzan a mitad del recorrido.
		var lower := 0.5 * (1.0 + hand_side * staff_side)
		var guard_z := lerpf(-Model.SUPPORT + STAFF_GRIP_SLIDE, -STAFF_GRIP_SLIDE, lower)
		wrist.z = lerpf(wrist.z, guard_z, staff_guard)
		wrist.x += hand_side * 0.05 * (1.0 - absf(staff_side)) * staff_guard
	return wrist


## Si se aleja un hombro al correr, acercar el arma completa conserva los
## dos apoyos sin estirar el esqueleto ni dejar la segunda mano en el aire.
func _fit(grip: Transform3D) -> Transform3D:
	var main := 1 if side > 0 else 0
	for i in [main, 1 - main]:
		if i != main and _one_handed():
			continue
		var reach := grip * _wrist(i == main) - _shoulder(i)
		grip.origin += (reach.limit_length(0.556) - reach) * (1.0 if i == main else _support_weight())
	return grip


## La segunda mano entra y sale poco a poco de la empuñadura de un arma de una mano.
func _support_weight() -> float:
	return smoothstep(0.0, 1.0, both) if Catalog.is_weapon(weapon) and not Catalog.is_long(weapon) else 1.0


func _process_modification_with_delta(delta: float) -> void:
	both = move_toward(both, 1.0 if both_target and draw >= 1.0 else 0.0, delta / BOTH_TIME)
	for i in 2:
		_settle[i] = maxf(0.0, _settle[i] - delta / SETTLE_TIME)
		var other_strikes: bool = off_model != null and _shown.is_busy() and _shown.kind == Catalog.Kind.BATON \
			and _shown.phase != Strike.Phase.RECOVER and _shown.tech.get("off_hand", false) == (i == 0)
		_apart[i] = move_toward(_apart[i], 1.0 if other_strikes else 0.0, delta / 0.16)
	var gun := Guns.is_gun(weapon)
	loose = move_toward(loose, 1.0 if loose_target else 0.0, delta / LOOSE_BLEND_TIME)
	var grip: Transform3D
	if gun:
		grip = firearm_grip()
	else:
		_last_chest = chest()
		grip = _clear_rod(_body.global_transform.affine_inverse() * rod_grip(_shown))
	if loose > 0.0:
		var weight := smoothstep(0.0, 1.0, loose)
		model.transform = grip.interpolate_with(_in_hand(), weight)
	else:
		model.transform = grip
	var mount: Variant = mount_of.call(weapon) if draw < 1.0 and mount_of.is_valid() else null
	if mount != null and loose < 1.0:
		_draw_motion(mount, gun)
		return
	if loose >= 1.0:
		# La animación manda sobre los brazos; solo cerrar la mano principal.
		_curl(1 if side > 0 else 0, gun, true)
		return
	var to_rig := _rig.global_transform.affine_inverse() * _body.global_transform
	var frame := to_rig.basis * model.basis
	for i in 2:
		var s := -1 if i == 0 else 1
		var main := s == side
		if not main and (_one_handed() or loose > 0.5):
			continue
		var palm := Vector3(-s, 0, 0) if main or not gun else Vector3.UP
		var fingers := Vector3.FORWARD if gun else Vector3.DOWN
		var wrist := to_rig * (model.transform * _wrist(main))
		var elbow := Vector3(0.58 * s, -0.95, 0.32)
		if not gun and rod_pose and rod_pose.elbow_lift > 0.0:
			# Abrir el codo al cargar, manteniendo el brazo de apoyo más
			# recogido. La orientación del codo no altera ningún agarre.
			var lift := rod_pose.elbow_lift * (1.0 if main else 0.55)
			elbow = elbow.lerp(Vector3(0.96 * s, -0.16, 0.42), lift)
		if main and _shown.is_rod_thrust():
			# Guiar el codo hacia atrás según la posición real del agarre,
			# también si se retoma el gesto a mitad del amague.
			var drawn := smoothstep(-0.27, 0.05, model.position.z - _last_chest.z)
			elbow = elbow.lerp(Vector3(0.40 * s, -0.48, 1.0), drawn)
		var pole := to_rig.basis * elbow.lerp(Vector3(0.34 * s, -1.0, 0.45), staff_guard)
		if lying != &"":
			pole = lying_pole(_rig, _body, _hands[i], wrist)
		if not main and _support_weight() < 1.0:
			_solve_weighted(i, wrist, pole, frame, fingers, palm, _support_weight())
		else:
			ArmIK.solve(_rig, _hands[i], wrist, pole, frame, fingers, palm)
		_curl(i, gun, main)


## Sacar o guardar: la mano principal va al sitio del arma en el cuerpo y la lleva
## hasta el agarre (o al revés). La segunda mano solo se suma al final.
func _draw_motion(mount: Transform3D, gun: bool) -> void:
	var reach := smoothstep(0.0, REACH_PART, draw)
	var carry := smoothstep(REACH_PART, 1.0, draw)
	var grip := model.transform
	var moving := mount.interpolate_with(grip, carry)
	# Un pequeño arco hacia fuera y arriba, para no atravesar el costado.
	var arc := sin(PI * carry)
	moving.origin += Vector3(0.12 * side, 0.08, -0.06) * arc
	if lying != &"":
		moving = _above_floor(moving)
	model.transform = moving
	var to_rig := _rig.global_transform.affine_inverse() * _body.global_transform
	var frame := to_rig.basis * model.basis
	var fingers := Vector3.FORWARD if gun else Vector3.DOWN
	for i in 2:
		var s := -1 if i == 0 else 1
		var main := s == side
		var weight := reach if main else smoothstep(SUPPORT_FROM, 1.0, draw)
		if weight <= 0.0 or (not main and _one_handed()):
			continue
		var palm := Vector3(-s, 0, 0) if main or not gun else Vector3.UP
		var wrist := to_rig * (model.transform * _wrist(main))
		var pole := to_rig.basis * Vector3(0.58 * s, -0.95, 0.32)
		_solve_weighted(i, wrist, pole, frame, fingers, palm, weight)
		if weight > 0.5:
			_curl(i, gun, main)


## IK de un brazo mezclada con la animación: con `weight` < 1 el brazo queda entre
## la pose animada y la resuelta, sin saltos al empezar ni al terminar.
func _solve_weighted(i: int, wrist: Vector3, pole: Vector3, frame: Basis, fingers: Vector3, palm: Vector3, weight: float) -> void:
	var hand := _hands[i]
	var elbow := _rig.get_bone_parent(hand)
	var bones := [_rig.get_bone_parent(elbow), elbow, hand]
	var before := []
	for bone in bones:
		before.append(_rig.get_bone_pose_rotation(bone))
	if lying != &"":
		# Mezclar ángulos describiría un arco bajo el suelo: llevar la muñeca en
		# línea recta y mezclar solo el giro de la mano.
		var goal := _rig.get_bone_global_pose(hand).origin.lerp(wrist, weight)
		var turned := _rig.get_bone_global_pose(hand).basis.get_rotation_quaternion()
		ArmIK.solve(_rig, hand, goal, lying_pole(_rig, _body, hand, goal), frame, fingers, palm)
		var solved := _rig.get_bone_global_pose(hand)
		solved.basis = Basis(turned.slerp(solved.basis.get_rotation_quaternion(), weight)).scaled(solved.basis.get_scale())
		_rig.set_bone_global_pose(hand, solved)
		return
	ArmIK.solve(_rig, hand, wrist, pole, frame, fingers, palm)
	if weight >= 1.0:
		return
	for j in bones.size():
		var after := _rig.get_bone_pose_rotation(bones[j])
		_rig.set_bone_pose_rotation(bones[j], (before[j] as Quaternion).slerp(after, weight))


func _curl(i: int, gun: bool, main: bool) -> void:
	for j in _fingers[i].size():
		var bone: int = _fingers[i][j]
		var curl: float = [0.18, 1.14, 0.88][j % 3]
		if gun and main and j < 3:
			curl *= 0.42
		var rest := _rig.get_bone_rest(bone).basis.get_rotation_quaternion()
		_rig.set_bone_pose_rotation(bone, rest * Quaternion(Vector3.RIGHT, curl))
