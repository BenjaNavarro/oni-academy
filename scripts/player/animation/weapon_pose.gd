extends SkeletonModifier3D
## Los puntos de agarre se calculan en metros locales del personaje.
## Se resuelven después de la locomoción, sin reemplazar las piernas.

const ArmIK = preload("res://scripts/player/animation/arm_ik.gd")
const RodPose = preload("res://scripts/player/animation/rod_pose.gd")
const Model = preload("res://scripts/player/weapons/weapon_model.gd")
const Guns = preload("res://scripts/player/weapons/gun_catalog.gd")
const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")
const Strike = preload("res://scripts/player/melee/melee_strike.gd")

const ThrowPose = preload("res://scripts/player/animation/throw_pose.gd")

const STAFF_GUARD_TIME := 0.20

## Durante el corte el brazo se va estirando: desde STRETCH_FROM del arco el mango puede
## alejarse hasta FOLLOW_REACH del hombro (casi todo el brazo y la mano), y desde
## FOLLOW_FROM sale además hacia donde va el arma.
const STRETCH_FROM := 0.1
const FOLLOW_FROM := 0.55
const FOLLOW_REACH := 0.59
## Cortando hacia abajo, brazo y hoja quedan casi en línea y la mano no puede girar
## tanto: se llega algo menos lejos para no soltar el mango.
const FOLLOW_DOWN := 0.04
## Alcance máximo de la muñeca desde el hombro, con el brazo sin estirar del todo.
const ARM_REACH := 0.556
## Al terminar el corte, ángulo mínimo entre el brazo estirado y la hoja: en línea, la
## muñeca no tiene cómo sujetarla.
const FOLLOW_CROSS := deg_to_rad(30.0)
## Cortando hacia abajo es al revés: el brazo acompaña la línea de la hoja, porque por
## encima de ella la palma no puede girar hasta él.
const FOLLOW_ALONG := deg_to_rad(12.0)
## Segundos que tarda una mano en soltar el mango o en volver a él.
const LET_GO_TIME := 0.18
## Cuánto sigue de largo (s) la mano al soltar, antes de que el brazo la recoja.
const CARRY_TIME := 0.025

## Media espada: al bloquear con un arma larga, la segunda mano deja la empuñadura y toma
## la hoja (o el asta) a esta distancia (m) de la mano principal.
const HALF_SWORD := {&"staff": 0.66, &"hammer": 0.72, &"quarterstaff": 0.62, &"longsword": 0.56}
## Lo que tarda en llevarse el arma de una mano al costado, y en volver.
const CARRY_BLEND := 0.18
## Tras golpear o cubrirse, lo que el arma sigue al frente antes de bajar al costado, y lo
## que tarda entonces en bajar.
const READY_HOLD := 1.5
const LOWER_BLEND := 0.35
## Lo que tarda el brazo en pasar de la postura tranquila a la de carrera.
const RUN_BLEND := 0.3
## Separación entre pies (m, de delante a atrás) con la que el brazo se mece del todo.
const STRIDE_SPAN := 0.65
## Hacia dónde apunta el codo del brazo derecho mientras tanto.
const CARRY_ELBOW := Vector3(0.15, -0.55, 1.0)
## Cuánto se mece el brazo entero desde el hombro con cada zancada.
const CARRY_SWING := 0.32
## Corriendo o encadenando bunny hops: el arma de una mano va al costado.
var running := false
## De pie (quieto o andando): el arma cuerpo a cuerpo de una mano también.
var upright := true
var _run_weight := 0.0
var _ready_left := 0.0
## Agarre de frente con un arma larga (ver takedown_pose.gd): dónde va el arma respecto
## del pecho, y cuánto manda sobre la pose.
var hold_grip := Transform3D.IDENTITY
var hold_weight := 0.0
## Zancada según los pies (-1..1): positiva con el izquierdo adelantado.
var stride := 0.0
var _feet: Array[int] = []
## Cuánto va ya el arma al costado (0..1).
var carry := 0.0
## Cuánto va el brazo libre de golpes y guardias (0..1): solo entonces manda el codo de
## carrera.
var _carry_free := 1.0
## Retraso de la mano frente al salto: baja al despegar y sube al caer.
var _carry_lag := 0.0

var model := Model.new()
var weapon: StringName = &"unarmed"
var side := 1
var aim := 0.0
var recoil := 0.0
var reload_blend := 0.0
## Cuerda del arco o la ballesta (0..1), y si hay algo puesto en ella.
var pull := 0.0
var loaded := false
## Punto del gesto de lanzar el arma (ver throw_pose.gd); negativo, no la lanza.
var toss := -1.0
var _toss_weight := 0.0
var _toss_at := 0.0
const TOSS_BLEND := 0.1
## Arma larga llevada en una sola mano (0..1): el brazo se adelanta como con la pistola.
var single := 0.0
const SINGLE_TIME := 0.16
## Arco: la mano de la cuerda respecto del pecho, bajo y al tensar, y cuánto se ladea.
const BOW_LOW := Vector3(0.07, -0.27, -0.13)
const BOW_DRAWN := Vector3(0.115, 0.045, -0.075)
const BOW_CANT := Vector2(0.75, 0.13)
## Parte de la recarga que lleva hecha (0..1), o -1 si no recarga.
var reload_progress := -1.0
## Recarga por detrás (redentor): cuánto está el tubo vuelto, y la otra mano fuera de él.
var _breech := 0.0
var _breech_hand := 0.0
## Arma de una mano bajada junto a la cadera (0..1): colgado de cara a la pared.
var tuck := 0.0
## El pecho tal como quedó posado. Fuera del modificador el esqueleto vuelve a la
## animación, que colgando de una mano queda lejos de lo que se ve.
var posed_chest := Vector3.ZERO
var block := 0.0
## Lo mismo para el arma de la mano secundaria, que cubre o golpea por su cuenta.
var off_block := 0.0
## El arma larga se eleva por delante del cuerpo. El mismo peso mueve el
## agarre, los codos, el tronco y los apoyos al entrar y salir del bloqueo.
var staff_low := 0.0
## De dónde viene el golpe que se cubre y los destellos del parry y del desvío (ver
## melee_controller.gd y melee_guard.gd).
var cover := Vector2.ZERO
var parry := 0.0
var deflect := 0.0
var staff_guard: float:
	get:
		return smoothstep(0.0, 1.0, block) * (1.0 - staff_low) if Catalog.is_long(weapon) else 0.0
var rod_plane := Plane()
var rod_pose: RodPose
var aim_point := Vector3.FORWARD * 100
## 0 = agarre con IK; 1 = el arma acompaña la mano animada (rodadas, giros, trepadas).
var loose := 0.0
var loose_target := false
## Cuánto se estira el brazo en el último agarre calculado (0..1).
var follow := 0.0
var _far := FOLLOW_REACH
## Lo que cada mano [izquierda, derecha] debe soltar el mango en ese agarre, y lo que
## lleva soltado en pantalla. A dos manos, un corte lateral lo termina la mano del lado
## al que va y la contraria lo suelta.
var _let_go := Vector2.ZERO
var _free := Vector2.ZERO
## Cómo empuñaba cada mano justo antes de soltar: de ahí sale, sin seguir al arma que se
## va. Al volver, `_rejoin` la lleva poco a poco al agarre de ese momento.
var _left_at: Array[Dictionary] = [{}, {}]
var _rejoin := Vector2.ZERO
var _grips: Array[ArmIK.Grip] = [ArmIK.Grip.new(), ArmIK.Grip.new()]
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
## Armas a la cadera: el asa trasera respecto del punto medio de los hombros, sin apuntar y
## apuntando, y hacia dónde se abren los codos.
const HIP_OFFSET := Vector3(0.17, -0.50, -0.16)
const HIP_AIM := Vector3(0.16, -0.46, -0.20)
const HIP_ELBOW := Vector3(0.75, -0.25, 0.8)
## Recarga del redentor: el tubo baja con la boca trasera hacia arriba, la otra mano saca un
## misil de la cadera, lo deja caer dentro como en un mortero y lo empuja hasta el fondo.
## Asa respecto del punto medio de los hombros, e inclinación.
const BREECH_OFFSET := Vector3(0.10, -0.36, -0.40)
const BREECH_PITCH := -1.22
## Tiempo en volver el tubo si algo corta la recarga (s).
const BREECH_BLEND := 0.22
## Momentos de la recarga, en partes del total: la mano llega a la cadera, tiene el misil
## sobre la boca, lo suelta dentro, lo empuja al fondo y vuelve a su sitio.
const BREECH_GRAB := 0.24
const BREECH_OVER := 0.48
const BREECH_DROP := 0.62
const BREECH_PUSH := 0.72
const BREECH_BACK := 0.88
## Altura mínima de la punta de un arma cuerpo a cuerpo durante el golpe (m): roza el suelo,
## así que el golpe todavía rebota en él, sin hundirse.
const TIP_CLEARANCE := 0.025
## Clavada tras la caída, la punta entra en el suelo (m).
const PLANT_DEPTH := 0.10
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
## La secundaria empuña con la hoja hacia atrás, por el lado del meñique (la daga). Los
## agarres de este script son siempre los del arma; la mano va dada la vuelta en ella.
var off_reversed := false
const REVERSED := Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3.ZERO)
## Golpeando así, el codo sube y se abre (0..1): la hoja sale de lado del antebrazo.
var off_lift := 0.0
## Cuánto sujeta la segunda mano la empuñadura de un arma de una mano (0..1).
var both := 0.0
var both_target := false
const BOTH_TIME := 0.16
## La segunda mano va detrás de la principal, junto al pomo.
const BOTH_GRIP := 0.105
## Distancia de la muñeca al mango en los ejes lateral y dorsal del agarre.
const GRIP_OFFSET := Vector2(0.032, 0.074)
## Al pasar el golpe a la otra mano, la que acababa de golpear vuelve sin saltos.
## Índice 0: principal; 1: secundaria.
const SETTLE_TIME := 0.24
var _settle_from: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _settle: Array[float] = [0.0, 0.0]
## Mientras golpea una mano, la otra se recoge hacia fuera para no estorbar (0..1).
const APART := Vector3(0.12, -0.05, 0.15)
var _apart: Array[float] = [0.0, 0.0]
var _last_chest := Vector3.ZERO
var _hips := -1
## En una voltereta los agarres giran con el tronco (ejes del personaje).
var flipping := false
var _flip_weight := 0.0
const FLIP_RELEASE := 0.12
var tumble: Basis:
	get:
		if _flip_weight <= 0.0:
			return Basis.IDENTITY
		var up := chest() - _body.to_local(_rig.to_global(_rig.get_bone_global_pose(_hips).origin))
		return Basis(Vector3.RIGHT, atan2(up.z, up.y) * smoothstep(0.0, 1.0, _flip_weight))


func setup(body: CharacterBody3D, rig: Skeleton3D, strike: Strike) -> void:
	_body = body
	_rig = rig
	_strike = strike
	_hips = rig.find_bone("mixamorig_Hips")
	for i in 2:
		var prefix := "mixamorig_Left" if i == 0 else "mixamorig_Right"
		_shoulders.append(rig.find_bone(prefix + "Arm"))
		_hands.append(rig.find_bone(prefix + "Hand"))
		_feet.append(rig.find_bone(prefix + "Foot"))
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
		_free = Vector2.ZERO
		for grip in _grips:
			grip.fresh = true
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
	var fingers := _gun_hand(true, side)[0] if gun else Vector3.DOWN
	var palm := Vector3(-side, 0, 0)
	# En este rig +Y apunta a los dedos y +Z a la palma.
	var grip_axes := Basis(fingers.cross(palm), fingers, palm)
	var orientation := hand_body.basis.orthonormalized() * grip_axes.inverse()
	return Transform3D(orientation, hand_body.origin - orientation * _wrist(true))


## Hacia dónde van los dedos y la palma en un arma de fuego, en sus ejes. A la cadera las dos
## manos cuelgan de un asa: la trasera, inclinada; la de delante, por encima.
func _gun_hand(main: bool, s: int) -> Array[Vector3]:
	if Guns.is_hip(weapon):
		return [(Vector3.DOWN + Vector3.FORWARD).normalized() if main else Vector3.DOWN, Vector3(-s, 0, 0)]
	return [Vector3.FORWARD, Vector3(-s, 0, 0) if main or Guns.is_drawn(weapon) else Vector3.UP]


func _shoulder(i: int) -> Vector3:
	return _body.to_local(_rig.to_global(_rig.get_bone_global_pose(_shoulders[i]).origin))


func chest() -> Vector3:
	return (_shoulder(0) + _shoulder(1)) * 0.5


## La recarga por detrás necesita el cuerpo erguido; tumbado se recarga como las demás.
func _breech_loading() -> bool:
	return Guns.GUNS.has(weapon) and Guns.GUNS[weapon].get("breech", false) and lying == &""


func _follow_breech(delta: float) -> void:
	var t := reload_progress if _breech_loading() else -1.0
	var tube := 0.0 if t < 0.0 else smoothstep(0.0, 0.16, t) * (1.0 - smoothstep(0.80, 1.0, t))
	var hand := 0.0 if t < 0.0 else smoothstep(0.04, 0.12, t) * (1.0 - smoothstep(BREECH_PUSH, BREECH_BACK, t))
	_breech = move_toward(_breech, tube, delta / BREECH_BLEND)
	_breech_hand = move_toward(_breech_hand, hand, delta / BREECH_BLEND)


## Dónde está el misil mientras la mano lo lleva, en el espacio del cuerpo.
func _missile_at(t: float) -> Transform3D:
	var half := Model.MISSILE_LENGTH * 0.5
	var out := Model.BREECH.z + half + 0.05
	var depth := lerpf(out, Model.BREECH.z, smoothstep(BREECH_OVER, BREECH_DROP, t))
	depth = lerpf(depth, Model.BREECH.z - half, smoothstep(BREECH_DROP + 0.03, BREECH_PUSH, t))
	var lined := model.transform * Transform3D(Basis.IDENTITY, Vector3(0, Model.BREECH.y, depth))
	var raise := smoothstep(BREECH_GRAB, BREECH_OVER, t)
	if raise >= 1.0:
		return lined
	# Colgado al costado, con la punta hacia abajo; al subir rodea la cara por fuera.
	var pouch := Transform3D(Basis(Vector3.RIGHT, -1.35), chest() + Vector3(-side * 0.30, -0.46, 0.10))
	var path := pouch.interpolate_with(lined, raise)
	path.origin += Vector3(-side * 0.10, 0.0, -0.14) * sin(PI * raise)
	return path


## Mano que carga el misil: primero lo agarra por el costado y al final empuja la cola.
func _breech_wrist(t: float) -> Transform3D:
	var held := _missile_at(t)
	var push := smoothstep(BREECH_DROP - 0.04, BREECH_DROP + 0.04, t)
	var palm := Vector3(side, 0, 0).slerp(Vector3.FORWARD, push).normalized()
	var fingers := Vector3.UP
	var tail := Model.MISSILE_LENGTH * 0.5
	var at := Vector3(-side * 0.082, -0.075, 0.07).lerp(Vector3(0, -0.085, tail + 0.03), push)
	# Al soltarlo la mano se aparta un poco antes de volver a empujar.
	at += Vector3(-side * 0.05, 0, 0.05) * sin(PI * push)
	return held * Transform3D(Basis(fingers.cross(palm), fingers, palm), at)


func firearm_grip() -> Transform3D:
	follow = 0.0
	_let_go = Vector2.ZERO
	var rifle := Guns.is_long(weapon)
	var pivot := chest()
	var pitch := clampf(atan2(aim_point.y - pivot.y, -aim_point.z), -1.2, 1.2)
	var lift := Basis(Vector3.RIGHT, pitch)
	var offset := Vector3(0.13, -0.075, -0.24) if rifle else Vector3(0.19, -0.14, -0.39)
	var raised := Vector3(0.118, 0.036, -0.248) if rifle else Vector3(0.108, 0.068, -0.608)
	if single > 0.0:
		offset = offset.lerp(Vector3(0.20, -0.13, -0.33), single)
		raised = raised.lerp(Vector3(0.13, 0.03, -0.44), single)
	var bow := Guns.is_drawn(weapon)
	if bow:
		offset = BOW_LOW
		raised = BOW_DRAWN
	offset = offset.lerp(raised, aim)
	var at_hip := Guns.is_hip(weapon) and lying == &""
	if at_hip:
		# El peso va abajo: apuntar solo la sube un poco, y al andar se mece.
		offset = HIP_OFFSET.lerp(HIP_AIM, aim) + Vector3(0.0, -0.012 * absf(stride), 0.018 * stride)
		lift = Basis(Vector3.RIGHT, pitch * 0.25)
	if lying != &"":
		offset = _lying_offset
	offset.x *= side
	var tilt := 0.0 if _breech_loading() else reload_blend
	offset.z += recoil * (0.063 if rifle else 0.04) + 0.09 * tilt
	offset.y -= 0.11 * tilt
	var center := pivot + lift * offset
	center.x = _beside_shield(center.x)
	var bore := center + lift.y * Model.BORE
	var direction := bore.direction_to(aim_point)
	var orientation := Basis.looking_at(direction, Vector3.UP) if direction.z < -0.01 else lift
	orientation *= Basis(Vector3.RIGHT, recoil * (0.11 if rifle else 0.22) + 0.44 * tilt)
	orientation *= Basis(Vector3.BACK, side * 0.55 * tilt)
	if bow:
		# Ladeado, y tumbado del todo atravesado, que el palo no quepa en el suelo no estorba.
		var cant := lerpf(BOW_CANT.x, BOW_CANT.y, aim) if lying == &"" else 1.35
		orientation = Basis(orientation * Vector3.FORWARD, side * cant) * orientation
		if lying == &"":
			orientation = Basis(Vector3.RIGHT, -0.5 * (1.0 - aim)) * orientation
	if lying != &"":
		return _above_floor(_fit(_above_floor(Transform3D(orientation, center))))
	var held := Transform3D(orientation, center)
	if _breech > 0.0:
		var low := pivot + BREECH_OFFSET * Vector3(side, 1.0, 1.0)
		held = held.interpolate_with(Transform3D(Basis(Vector3.RIGHT, BREECH_PITCH), low), _breech)
		_let_go[0 if side > 0 else 1] = _breech_hand
		return _above_floor(_fit(held))
	if carry > 0.0 and not rifle:
		var swing := stride * side
		var low := pivot + Vector3(side * 0.31, -0.47, -0.04 - 0.10 * swing)
		held = held.interpolate_with(Transform3D(Basis(Vector3.RIGHT, -1.15 - 0.15 * swing), low), smoothstep(0.0, 1.0, carry))
	if tuck > 0.0:
		var hip := pivot + Vector3(side * 0.30, -0.44, 0.02)
		held = held.interpolate_with(Transform3D(Basis(Vector3.RIGHT, -1.35), hip), smoothstep(0.0, 1.0, tuck))
	return _above_floor(_fit(held)) if at_hip else _fit(held)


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
	if Guns.is_hip(weapon):
		# La caja de munición cuelga por debajo de las manos y apoya en el suelo.
		low = minf(low, (grip * Model.HIP_BOX).y + FLOOR_CLEARANCE)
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


## Arma que se cubre a media espada: separadas las manos, una en la empuñadura y la otra
## en la hoja.
func half_sword() -> float:
	return HALF_SWORD.get(weapon, 0.0)


## El arma colocada entre las dos manos de la media espada: `lower` es la muñeca de la
## empuñadura y `upper` marca hacia dónde queda la de la hoja. En ejes del pecho.
func _between(lower: Vector3, upper: Vector3) -> Transform3D:
	var along := lower.direction_to(upper)
	var up := Vector3.UP if absf(along.y) < 0.9 else Vector3.BACK
	var orientation := Basis.looking_at(along, up)
	return Transform3D(orientation, lower - orientation * Vector3(0.0, GRIP_OFFSET.y, 0.0))


## Media espada en reposo: la empuñadura junto a la cadera de la mano dominante y la hoja
## cruzada ante el pecho, subiendo hacia el otro hombro.
func _staff_guard_grip() -> Transform3D:
	var hands := half_sword()
	var low := Vector3(side * 0.30, -0.24, -0.34)
	var along := Vector3(-side * 0.88, 0.46, -0.10).normalized()
	return _between(low, low + along * hands)


## La media espada va al encuentro del golpe: vertical por el lado que llega, atravesada
## sobre la cabeza o baja ante las piernas.
func _half_covering(guard: Transform3D) -> Transform3D:
	var hands := half_sword()
	var out := guard
	if cover.x != 0.0:
		var low := Vector3(cover.x * 0.27, -0.47, -0.38)
		var upright := _between(low, low + Vector3(cover.x * 0.05, 1.0, -0.05).normalized() * hands)
		out = out.interpolate_with(upright, minf(1.0, absf(cover.x)))
	if cover.y > 0.0:
		var over := Vector3(side * hands * 0.5 + cover.x * 0.08, 0.25, -0.34)
		out = out.interpolate_with(_between(over, over + Vector3(-side, 0.06, 0.0).normalized() * hands), minf(1.0, cover.y))
	elif cover.y < 0.0:
		var under := Vector3(side * hands * 0.5 + cover.x * 0.12, -0.46, -0.40)
		out = out.interpolate_with(_between(under, under + Vector3(-side, -0.05, 0.0).normalized() * hands), minf(1.0, -cover.y))
	return _parried(out)


## Arma de una mano al costado: el brazo abierto y separado del cuerpo, el codo algo doblado
## hacia atrás y la mano a la altura de la cadera. La hoja va hacia delante y un poco hacia
## fuera; con el agarre invertido, hacia atrás. Quieto o andando el brazo va más recogido;
## corriendo se abre y se mece entero desde el hombro contra la zancada.
func _carry_grip(reversed: bool) -> Transform3D:
	var run := smoothstep(0.0, 1.0, _run_weight)
	var swing := stride * side * lerpf(0.5, 1.0, run)
	var turn := _carry_turn(side)
	var breath := sin(Time.get_ticks_msec() * 0.0032) * 0.008 * (1.0 - run)
	# Se coloca la muñeca respecto del hombro, que gira y sube con cada paso: así el brazo
	# llega siempre igual, vaya como vaya la hoja.
	# Nunca del todo estirado: cerca del límite la mano gira en el mango y da un tirón. La
	# respiración y el salto la mueven sin cambiar ese largo.
	var toward := turn * Vector3(side * 0.22, -0.46, -0.04).lerp(Vector3(side * 0.30, -0.42, 0.02), run)
	var arm := (toward + Vector3(0.0, breath + _carry_lag, 0.0)).normalized() * (0.495 - 0.025 * swing)
	var hand := _shoulder(1 if side > 0 else 0) - chest() + arm
	var back := Vector3(side * 0.42, -0.62, 0.66).lerp(Vector3(side * 0.52, -0.47, 0.68), run)
	var ahead := Vector3(side * 0.40, -0.36, -0.84).lerp(Vector3(side * 0.55, -0.30, -0.78), run)
	var blade := turn * (back if reversed else ahead).normalized()
	# +Y del arma va hacia el codo.
	var orientation := Basis.looking_at(blade, Vector3(-side * 0.57, 0.80, 0.35).normalized())
	var wrist := _wrist(true)
	return Transform3D(orientation, hand - orientation * (REVERSED * wrist if reversed else wrist))


## Largo de la hoja que lleva esa mano.
func _blade_length(off: bool) -> float:
	if off and off_model and off_model.get_child_count() > 0:
		var held: Variant = off_model.get_child(off_model.get_child_count() - 1).get(&"rod_length")
		if held != null:
			return held
	return model.rod_length


## Giro del brazo de ese lado en este momento de la zancada.
func _carry_turn(hand_side: int) -> Basis:
	return Basis(Vector3.RIGHT, stride * hand_side * CARRY_SWING * lerpf(0.5, 1.0, smoothstep(0.0, 1.0, _run_weight)))


func carry_elbow(hand_side: int) -> Vector3:
	return _carry_turn(hand_side) * (CARRY_ELBOW * Vector3(hand_side, 1.0, 1.0))


## Adelanto de un pie respecto del otro en la pose animada.
func _follow_stride(delta: float) -> void:
	var to_body := _body.global_transform.affine_inverse() * _rig.global_transform
	var left := to_body * _rig.get_bone_global_pose(_feet[0]).origin
	var right := to_body * _rig.get_bone_global_pose(_feet[1]).origin
	stride = lerpf(stride, clampf((right.z - left.z) / STRIDE_SPAN, -1.0, 1.0), 1.0 - exp(-18.0 * delta))


## Cuánto manda la carrera sobre el codo de un arma de una mano.
func _carried() -> float:
	if Catalog.is_long(weapon) or lying != &"":
		return 0.0
	return smoothstep(0.0, 1.0, carry * _carry_free) * (1.0 - smoothstep(0.0, 1.0, both))


## La hoja cruza el pecho. Girar la empuñadura sobre su eje lleva los nudillos
## hacia delante y permite recoger el codo sin doblar la muñeca hacia abajo.
func _short_guard_grip() -> Transform3D:
	var guard := _rod_position(Vector3(side * 0.29, -0.14, -0.41), side * 1.52, 0.53)
	if both < 1.0:
		guard.basis *= Basis(Vector3.BACK, side * _guard_rotation(guard))
	if both > 0.0:
		# Con la otra mano en el pomo, levantar la hoja entre los dos antebrazos.
		var centered := _rod_position(Vector3(-side * 0.13, -0.185, -0.42), side * 0.085, 1.42, side * 0.30)
		guard = guard.interpolate_with(centered, smoothstep(0.0, 1.0, both))
	return guard


## La guardia del arma de una mano se mueve hacia el golpe: vertical a un lado, atravesada
## sobre la cabeza o baja ante las piernas.
func _covering(guard: Transform3D) -> Transform3D:
	var out := guard
	if cover.x != 0.0:
		var upright := _rod_position(Vector3(cover.x * 0.27 + side * 0.04, -0.16, -0.40),
			-cover.x * 0.10, 1.36, cover.x * 0.20)
		out = out.interpolate_with(upright, minf(1.0, absf(cover.x)))
	if cover.y > 0.0:
		var over := _rod_position(Vector3(side * 0.28 + cover.x * 0.08, 0.31, -0.31), side * 1.48, 0.14)
		out = out.interpolate_with(over, minf(1.0, cover.y))
	elif cover.y < 0.0:
		var under := _rod_position(Vector3(side * 0.14 + cover.x * 0.16, -0.36, -0.42), side * 0.55, -0.95)
		out = out.interpolate_with(under, minf(1.0, -cover.y))
	return _parried(out)


## El parry sale al encuentro del golpe y el desvío lo acompaña hacia fuera.
func _parried(guard: Transform3D) -> Transform3D:
	var out := guard
	out.origin += Vector3(cover.x * 0.08, cover.y * 0.07, -0.13) * parry
	if deflect > 0.0:
		var way := signf(cover.x) if absf(cover.x) > 0.1 else -float(side)
		var slide := sin(PI * deflect)
		out.origin += Vector3(way * 0.17, -0.10, -0.08) * slide
		out.basis = Basis(Vector3.FORWARD, way * 0.55 * slide) * out.basis
	return out


## Con la muñeca recta el codo describe un círculo al girar el mango.
## La distancia al hombro debe ser la longitud del brazo. Elegir la solución
## inferior y limitar el giro durante los cambios de hombro y los impactos.
func _guard_rotation(guard: Transform3D) -> float:
	var i := 1 if side > 0 else 0
	var hand := _hands[i]
	var shoulder := _shoulder(i)
	var to_body := _body.global_transform.affine_inverse() * _rig.global_transform
	var joint := to_body * _rig.get_bone_global_pose(_rig.get_bone_parent(hand)).origin
	var wrist := to_body * _rig.get_bone_global_pose(hand).origin
	var upper := shoulder.distance_to(joint)
	var local := guard.basis.transposed() * (shoulder - chest() - guard.origin)
	var center := Vector2(side * local.x, local.y)
	var radius := GRIP_OFFSET + Vector2(0.0, joint.distance_to(wrist))
	var numerator := local.length_squared() + radius.length_squared() - upper * upper
	var cosine := numerator / maxf(2.0 * center.length() * radius.length(), 0.0001)
	var angle := radius.angle_to(center) + acos(clampf(cosine, -1.0, 1.0))
	return clampf(angle, deg_to_rad(95.0), deg_to_rad(138.0))


## Si el arma ya estaba visible, el siguiente gesto parte de su posición actual.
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
## El arma larga reserva sitio para el brazo de apoyo. Tanto el contacto como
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
	# El codo carga flexionado y se va abriendo a lo largo del arco: las manos se alejan
	# del pecho. A dos manos hay menos margen, que la adelantada ya va más lejos.
	var forward := (0.30 if long else 0.34) + smoothstep(0.0, 0.65, sweep) * (0.12 if long else 0.20) + extension * (0.04 if long else 0.10)
	var hand := Vector3(side * 0.046 + lateral * (0.08 if long else 0.205),
		-0.12 + vertical * t * 0.22 - dip * 0.06, -forward)
	var pitch := vertical * t * (1.12 if travel == 0.0 else 0.82)
	if vertical == 0.0:
		pitch = -0.16 * t
	var roll := (travel * 0.34 if travel != 0.0 else side * 0.16) * extension
	return _rod_position(hand, -lateral * 1.19, pitch, roll)


## La caída: del arma tumbada detrás de la cabeza a la punta en el suelo, con los brazos
## largos todo el arco. La corta va por su hombro y baja más, para llegar al suelo.
func _plunge_grip(sweep: float, long: bool) -> Transform3D:
	var t := clampf(sweep, 0.0, 1.0)
	var out := sin(PI * t)
	var hand := Vector3(side * (0.04 if long else lerpf(0.17, 0.08, t)),
		lerpf(0.34, -0.40 if long else -0.50, t), -lerpf(0.10, 0.36 if long else 0.30, t) - 0.16 * out)
	return _rod_position(hand, 0.0, lerpf(2.35, -0.78 if long else -1.02, t), side * 0.10 * out)


## La voltereta, en los ejes del tronco: el brazo va largo por encima de la cabeza y la hoja
## baja por delante mientras el cuerpo da la vuelta.
func _flip_grip(sweep: float) -> Transform3D:
	var t := clampf(sweep, 0.0, 1.0)
	var arm := lerpf(1.75, 0.25, t)
	var hand := Vector3(side * 0.12, sin(arm) * 0.50, -cos(arm) * 0.50)
	return _rod_position(hand, 0.0, arm + lerpf(0.35, -0.25, t))


## Empujón: el arma cruzada ante el pecho sale al frente con los dos brazos. `center` es el
## pecho en los ejes de `grip`.
func _shoved(grip: Transform3D, strike: Strike, center: Vector3) -> Transform3D:
	var p := strike.progress()
	var weight := 1.0
	var extension := 0.0
	if strike.phase == Strike.Phase.WINDUP or strike.feint:
		weight = smoothstep(0.0, 1.0, strike.windup_progress()) * (1.0 - strike.feint_return())
	elif strike.phase == Strike.Phase.ACTIVE:
		extension = smoothstep(0.0, 0.6, strike.active_sweep())
	else:
		weight = 1.0 - smoothstep(0.35, 1.0, p)
		extension = 1.0 - smoothstep(0.1, 0.8, p)
	var across := _rod_position(center + Vector3(side * 0.22, -0.20, lerpf(-0.20, -0.54, extension)), side * 1.22, 0.40)
	return grip.interpolate_with(across, weight)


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
	return Vector3(-side * GRIP_OFFSET.x, GRIP_OFFSET.y, 0.0)


## Daga invertida en posición de pelea: el puño delante y la hoja hacia fuera y abajo.
func _reversed_rest(breath: float) -> Transform3D:
	var blade := Vector3(side * 0.72, -0.62, -0.22).normalized()
	return Transform3D(Basis.looking_at(blade, Vector3(0.0, 0.35, 0.94)), Vector3(side * 0.17, -0.20 + breath * 0.012, -0.34))


## El mismo recorrido con la hoja saliendo por debajo del puño: los tajos laterales la llevan
## igual; de arriba, de abajo y de punta apuñala con ella hacia abajo.
func _reversed_swing(swing: Transform3D, thrust: bool, vertical: float) -> Transform3D:
	if thrust or vertical != 0.0:
		# Cuanto más baja va ya la punta, menos se gira: que no acabe en la propia pierna.
		swing.basis *= Basis(Vector3.RIGHT, -0.75 * (1.0 - 0.9 * clampf(swing.basis.z.y, 0.0, 1.0)))
		swing.origin.y += 0.12
	return swing


func _side_grip(strike: Strike, sample: float, off: bool) -> Transform3D:
	var swinging: bool = strike.is_busy() and strike.tech.get("off_hand", false) == off
	var long := Catalog.is_long(weapon)
	var covered := off_block if off else block
	var idle_breath := sin(Time.get_ticks_msec() * 0.0032) * (1.0 - covered)
	var reversed := off and off_reversed
	var rest := _rod_position(Vector3(side * 0.18, -0.28 + idle_breath * 0.012, -0.28),
		side * (0.64 if long else -0.18), (0.70 if long else 0.94) + idle_breath * 0.022)
	if reversed:
		rest = _reversed_rest(idle_breath)
	var grip := rest
	# Punto del arco alcanzado, y cuánto quedan el arma y la mano suelta en él.
	var arc := 0.0
	var hold := 0.0
	var apart := 0.0
	if long and hold_weight > 0.0:
		grip = grip.interpolate_with(hold_grip, smoothstep(0.0, 1.0, hold_weight))
	if carry > 0.0 and not long and both < 1.0:
		grip = grip.interpolate_with(_carry_grip(reversed), smoothstep(0.0, 1.0, carry) * (1.0 - both))
	if covered > 0.0:
		var raised := smoothstep(0.0, 1.0, covered)
		if long:
			var guard := _half_covering(_staff_guard_grip())
			# Agachado se cubre igual, algo más recogido.
			guard.origin.y += 0.06 * staff_low
			grip = rest.interpolate_with(guard, raised)
			# Despejar el torso al levantar la punta y asentar después los codos.
			grip.origin.z -= 0.04 * sin(PI * raised) * (1.0 - staff_low)
		else:
			# Desde donde esté: al costado no hay que pasar antes por la postura de frente.
			var guard := _covering(_short_guard_grip())
			grip = grip.interpolate_with(guard * REVERSED if reversed else guard, raised)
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
			elif strike.planted_at >= 0.0:
				sweep = strike.planted_at
				weight = strike.planted_weight()
			elif strike.rebound_from >= 0.0:
				sweep = strike.rebound_sweep()
				weight = 1.0 - smoothstep(0.24, 1.0, p)
			else:
				sweep = 1.0 + 0.07 * sin(minf(p * 1.6, 1.0) * PI)
				# Aguantar un momento el brazo estirado antes de recoger el arma.
				weight = 1.0 - smoothstep(0.05 if strike.is_rod_thrust() else 0.30, 0.96, p)
				recover_dip = sin(p * PI)
		var recoil_weight := strike.recoil_weight() if strike.rebound_from >= 0.0 and sample < 0.0 else 0.0
		var swing: Transform3D
		var thrust := strike.is_rod_thrust()
		if not (preparing or thrust or strike.tech.plunge or strike.tech.flip):
			arc = sweep
			hold = weight
			apart = weight
			if sample < 0.0 and strike.phase == Strike.Phase.RECOVER and strike.planted_at < 0.0 and strike.rebound_from < 0.0:
				apart = 1.0 - smoothstep(0.55, 0.92, p)
		if thrust:
			swing = _thrust_grip(sweep, long, recover_dip, recoil_weight)
		elif strike.tech.plunge:
			swing = _plunge_grip(sweep, long)
		elif strike.tech.flip:
			swing = _flip_grip(sweep)
		else:
			var vertical := float(Catalog.vertical_sign(strike.cut))
			swing = _cut_grip(sweep, long, recover_dip, travel, vertical)
		if reversed:
			swing = _reversed_swing(swing, thrust, float(Catalog.vertical_sign(strike.cut)))
		swing.origin += strike.rebound_normal * 0.10 * recoil_weight
		if preparing:
			var start := _swing_from if _use_swing_from else grip
			var armed := start.interpolate_with(swing, weight)
			if not thrust:
				armed.origin += Vector3(-travel * 0.045, 0.035, 0.045) * strike.preparation_pull()
			grip = armed.interpolate_with(grip, strike.feint_return())
		else:
			grip = grip.interpolate_with(swing, weight)
	elif not off and strike.is_busy() and strike.kind == Catalog.Kind.SHOVE:
		grip = _shoved(grip, strike, Vector3.ZERO)
	elif not off and _use_swing_from and strike.kind == Catalog.Kind.KICK and strike.phase == Strike.Phase.WINDUP:
		# Al encadenar una patada, recoger el arma mientras se levanta la pierna.
		grip = _swing_from.interpolate_with(grip, smoothstep(0.0, 1.0, strike.progress()))
	if sample < 0.0 and not swinging:
		grip.origin += APART * Vector3(side, 1, 1) * smoothstep(0.0, 1.0, _apart[int(off)])
	if sample < 0.0 and _settle[int(off)] > 0.0:
		grip = grip.interpolate_with(_settle_from[int(off)], smoothstep(0.0, 1.0, _settle[int(off)]))
	# A dos manos el agarre va hacia el centro, donde llegan los dos brazos.
	grip.origin.x *= 1.0 - 0.55 * both
	grip = _follow_through(grip, strike, arc, hold, apart, long)
	if _flip_weight > 0.0:
		grip = Transform3D(tumble, Vector3.ZERO) * grip
	grip.origin += chest()
	grip = _fit(grip)
	# Al costado la punta cuelga: que no atraviese el suelo al agacharse o caer.
	if carry > 0.0 and not long and not swinging and covered <= 0.0 and _flip_weight <= 0.0:
		grip = _tip_off_floor(grip, _blade_length(off))
	if swinging and _flip_weight <= 0.0:
		var planted := sample < 0.0 and strike.planted_at >= 0.0
		grip = _tip_off_floor(grip, float(strike.tech.get("reach", 0.0)),
			lerpf(TIP_CLEARANCE, -PLANT_DEPTH, strike.planted_weight()) if planted else TIP_CLEARANCE)
	return _body.global_transform * grip


## El corte termina con el brazo estirado hacia donde va el arma. A dos manos, si es
## lateral, la sujeta solo la mano de ese lado. `grip` está en ejes del personaje,
## respecto del pecho.
func _follow_through(grip: Transform3D, strike: Strike, arc: float, hold: float, apart: float, long: bool) -> Transform3D:
	follow = smoothstep(STRETCH_FROM, 0.85, arc) * hold
	_far = FOLLOW_REACH - FOLLOW_DOWN * maxf(0.0, -float(Catalog.vertical_sign(strike.cut)))
	var end := smoothstep(FOLLOW_FROM, 1.0, arc)
	_let_go = Vector2.ZERO
	if end <= 0.0:
		return grip
	var across := float(Catalog.travel_sign(strike.cut))
	var up := float(Catalog.vertical_sign(strike.cut))
	var keeper := 1 if side > 0 else 0
	var two_hands := 1.0 if long else (smoothstep(0.0, 1.0, both) if Catalog.is_weapon(weapon) else 0.0)
	if across != 0.0 and two_hands > 0.0:
		var released := 0 if across > 0.0 else 1
		_let_go[released] = smoothstep(FOLLOW_FROM + 0.05, 0.95, arc) * apart * two_hands
		if two_hands > 0.5:
			keeper = 1 - released
	elif long:
		# En un corte vertical a dos manos se estira el brazo adelantado; el otro lo sigue.
		keeper = 1 - keeper
	var own := -1.0 if keeper == 0 else 1.0
	# Hacia su propio lado el brazo se abre del todo; cruzando el cuerpo, va por delante.
	var direction := Vector3(own * 0.12, up * 0.55 - 0.22, -0.85)
	if across != 0.0:
		direction = Vector3(across * (0.78 if across == own else 0.55), up * 0.50 - 0.18, -0.58 if across == own else -0.78)
	var handle := Vector3(0, 0, _wrist((keeper == 1) == (side > 0)).z)
	direction = direction.normalized()
	var blade := -grip.basis.z.normalized()
	var between := direction.angle_to(blade)
	if up < 0.0:
		if between > FOLLOW_ALONG:
			direction = blade.slerp(direction, FOLLOW_ALONG / between)
	elif between < FOLLOW_CROSS:
		# Apartar el brazo de la hoja, hacia abajo y hacia su lado.
		var apart_way := (direction + Vector3(own * 0.3, -0.5, 0.0)).slide(blade).normalized()
		direction = blade * cos(FOLLOW_CROSS) + apart_way * sin(FOLLOW_CROSS)
	var reached := _shoulder(keeper) - chest() + direction * _far - grip.basis * handle
	grip.origin = grip.origin.lerp(reached, end * hold)
	return grip


## Un corte hacia abajo con un arma larga rozaría el suelo: levantar la punta sin mover
## las manos.
func _tip_off_floor(grip: Transform3D, length: float, clearance := TIP_CLEARANCE) -> Transform3D:
	var along := -grip.basis.z
	var drop := (clearance - grip.origin.y) / maxf(length, 0.01)
	if along.y >= drop or drop >= 0.0:
		return grip
	var axis := along.cross(Vector3.UP).normalized()
	grip.basis = Basis(axis, asin(maxf(drop, -1.0)) - asin(along.y)) * grip.basis
	return grip


## Primero recoger las manos. Si todavía falta espacio, girar el arma hacia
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
	return (Catalog.is_weapon(weapon) and not Catalog.is_long(weapon) and both <= 0.0) \
		or (weapon == &"pistol" and (not support_free or carry >= 1.0)) or single >= 1.0 or _toss_weight >= 1.0


## En bloqueo a dos manos cada palma rodea el mango desde su lado.
## Girar también el punto de la muñeca para no soltar la empuñadura.
func _grip_turn(hand_side: int) -> Basis:
	var weight := smoothstep(0.0, 1.0, block) * smoothstep(0.0, 1.0, both)
	return Basis(Vector3.FORWARD, hand_side * 0.64 * weight)


func _wrist(main: bool) -> Vector3:
	if weapon == &"pistol" and not main:
		# Agarre a dos manos: la segunda mano envuelve la empuñadura por debajo.
		return Vector3(-side * 0.040, -0.045, 0.070)
	if Guns.is_hip(weapon):
		return Vector3(side * GRIP_OFFSET.x, 0.057, 0.057) if main else Model.HIP_HANDLE + Vector3(-side * GRIP_OFFSET.x, 0.08, 0.0)
	if Guns.is_drawn(weapon):
		# Una mano tira de la cuerda; la otra sujeta el arco.
		return Vector3(side * 0.02, Model.BORE - 0.012, model.nock.z + 0.095) if main \
			else Vector3(-side * 0.033, Model.BORE - 0.078, Model.BOW_GRIP + 0.077)
	if Guns.is_gun(weapon):
		return Vector3(side * 0.033, -0.008, 0.077) if main else Vector3(-side * 0.017, -0.028, -Model.SUPPORT + 0.068)
	var hand_side := side if main else -side
	if not Catalog.is_long(weapon):
		return _grip_turn(hand_side) * Vector3(hand_side * GRIP_OFFSET.x, GRIP_OFFSET.y, 0.0 if main else BOTH_GRIP)
	var wrist := Vector3(hand_side * GRIP_OFFSET.x, GRIP_OFFSET.y, 0.0 if main else -Model.SUPPORT)
	if not main and half_sword() > 0.0:
		wrist.z = lerpf(wrist.z, -half_sword(), smoothstep(0.0, 1.0, maxf(block, hold_weight)))
	return wrist


## Si se aleja un hombro al correr, acercar el arma completa conserva los
## dos apoyos sin estirar el esqueleto ni dejar la segunda mano en el aire.
func _fit(grip: Transform3D) -> Transform3D:
	var main := 1 if side > 0 else 0
	for i in [main, 1 - main]:
		if i != main and _one_handed():
			continue
		var wrist := _wrist(i == main)
		# Con el brazo estirándose la mano se alinea con él: se mide hasta el mango.
		var reach := grip * wrist.lerp(Vector3(0, 0, wrist.z), follow) - _shoulder(i)
		var limit := lerpf(ARM_REACH, _far, follow)
		grip.origin += (reach.limit_length(limit) - reach) * (1.0 if i == main else _support_weight()) * (1.0 - _let_go[i])
	return grip


## Dónde va el arma mientras se lanza: la mano hace el recorrido y la punta la sigue.
func _toss_grip() -> Transform3D:
	var orientation := Basis.looking_at(ThrowPose.pointing(_toss_at, side), Vector3(0.0, 0.5, 0.86))
	var hand := _shoulder(1 if side > 0 else 0) + ThrowPose.wrist(_toss_at, side)
	return Transform3D(orientation, hand - orientation * _wrist(true))


## La segunda mano entra y sale poco a poco de la empuñadura de un arma de una mano.
func _support_weight() -> float:
	return (1.0 - smoothstep(0.0, 1.0, _toss_weight)) * _support_grip()


func _support_grip() -> float:
	if weapon == &"pistol":
		return 1.0 - smoothstep(0.0, 1.0, carry)
	if single > 0.0:
		return 1.0 - smoothstep(0.0, 1.0, single)
	return smoothstep(0.0, 1.0, both) if Catalog.is_weapon(weapon) and not Catalog.is_long(weapon) else 1.0


func _process_modification_with_delta(delta: float) -> void:
	posed_chest = chest()
	both = move_toward(both, 1.0 if both_target and draw >= 1.0 else 0.0, delta / BOTH_TIME)
	for i in 2:
		_settle[i] = maxf(0.0, _settle[i] - delta / SETTLE_TIME)
		var other_strikes: bool = off_model != null and _shown.is_busy() and _shown.kind == Catalog.Kind.BATON \
			and _shown.phase != Strike.Phase.RECOVER and _shown.tech.get("off_hand", false) == (i == 0)
		_apart[i] = move_toward(_apart[i], 1.0 if other_strikes else 0.0, delta / 0.16)
	_flip_weight = 1.0 if flipping else maxf(0.0, _flip_weight - delta / FLIP_RELEASE)
	var turned := tumble
	_follow_stride(delta)
	_follow_breech(delta)
	_toss_weight = move_toward(_toss_weight, 1.0 if toss >= 0.0 else 0.0, delta / TOSS_BLEND)
	if toss >= 0.0:
		_toss_at = toss
	single = move_toward(single, 1.0 if Guns.is_single(weapon) and not support_free else 0.0, delta / SINGLE_TIME)
	model.pull_string(pull, loaded)
	_ready_left = READY_HOLD if _shown.is_busy() or block > 0.0 or off_block > 0.0 else maxf(0.0, _ready_left - delta)
	var relaxed := upright and _ready_left <= 0.0 and Catalog.is_weapon(weapon) and not Catalog.is_long(weapon)
	var lowered := (running or relaxed) and aim <= 0.0 and lying == &""
	var reversing: bool = off_reversed and _shown.is_busy() and _shown.tech.get("off_hand", false)
	off_lift = move_toward(off_lift, 1.0 if reversing and _shown.phase != Strike.Phase.RECOVER else 0.0, delta / 0.14)
	carry = move_toward(carry, 1.0 if lowered else 0.0, delta / (LOWER_BLEND if lowered and not running else CARRY_BLEND))
	_run_weight = move_toward(_run_weight, 1.0 if running else 0.0, delta / RUN_BLEND)
	_carry_free = move_toward(_carry_free, 0.0 if _shown.is_busy() or block > 0.0 else 1.0, delta / CARRY_BLEND)
	_carry_lag = lerpf(_carry_lag, clampf(-_body.velocity.y * 0.012, -0.05, 0.05), 1.0 - exp(-10.0 * delta))
	var gun := Guns.is_gun(weapon)
	loose = move_toward(loose, 1.0 if loose_target else 0.0, delta / LOOSE_BLEND_TIME)
	var grip: Transform3D
	if gun:
		grip = firearm_grip()
		if lying == &"" and _shown.is_busy() and _shown.kind == Catalog.Kind.SHOVE:
			grip = _fit(_shoved(grip, _shown, chest()))
	else:
		_last_chest = chest()
		grip = _clear_rod(_body.global_transform.affine_inverse() * rod_grip(_shown))
	if _toss_weight > 0.0:
		grip = grip.interpolate_with(_toss_grip(), smoothstep(0.0, 1.0, _toss_weight))
	if loose > 0.0:
		var weight := smoothstep(0.0, 1.0, loose)
		model.transform = grip.interpolate_with(_in_hand(), weight)
	else:
		model.transform = grip
	_show_missile()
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
		if gun and not main and _breech_hand > 0.0:
			_load_missile(i, s, to_rig)
			continue
		var wanted := 0.0 if gun else _let_go[i]
		_rejoin[i] = move_toward(_rejoin[i], 1.0 if wanted < _free[i] else 0.0, delta / (LET_GO_TIME * 0.5))
		_free[i] = move_toward(_free[i], wanted, delta / LET_GO_TIME)
		_grips[i].delta = delta
		if not main and (_one_handed() or loose > 0.5):
			continue
		var hold := _gun_hand(main, s)
		var palm := hold[1] if gun else Vector3(-s, 0, 0)
		var fingers := hold[0] if gun else Vector3.DOWN
		var wrist := to_rig * (model.transform * _wrist(main))
		var elbow := HIP_ELBOW * Vector3(s, 1.0, 1.0) if Guns.is_hip(weapon) else Vector3(0.58 * s, -0.95, 0.32)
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
		# Corriendo, el codo va atrás y abajo, no abierto hacia arriba.
		elbow = elbow.lerp(carry_elbow(s), 0.0 if gun else _carried())
		if main and _toss_weight > 0.0:
			elbow = elbow.lerp(ThrowPose.elbow(_toss_at, s), smoothstep(0.0, 1.0, _toss_weight))
		var pole := to_rig.basis * turned * elbow.lerp(Vector3(0.34 * s, -1.0, 0.45), staff_guard)
		var hand_frame := frame
		if not gun and not Catalog.is_long(weapon) and block > 0.0:
			hand_frame *= _grip_turn(s)
			# El eje +Y del arma apunta desde los nudillos hacia el codo.
			pole = pole.lerp(hand_frame.y, smoothstep(0.0, 1.0, block))
		if lying != &"":
			pole = lying_pole(_rig, _body, _hands[i], wrist)
		if not main and _support_weight() < 1.0:
			_solve_weighted(i, wrist, pole, hand_frame, fingers, palm, _support_weight(), [] if gun else _handle(main))
		elif gun:
			ArmIK.solve(_rig, _hands[i], wrist, pole, hand_frame, fingers, palm)
		else:
			var handle := _handle(main)
			ArmIK.solve_grip(_rig, _hands[i], wrist, pole, hand_frame, fingers, palm, handle[0], handle[1],
				to_rig.basis, s, 1.0 - loose, _elbow_open(), _grips[i])
		if _free[i] > 0.0:
			_swing_free(i, s, to_rig, delta)
		else:
			var pose := _arm_pose(i, to_rig)
			if delta > 0.0 and not _left_at[i].is_empty():
				pose.speed = (pose.wrist - _left_at[i].wrist) / delta
			_left_at[i] = pose
		_curl(i, gun, main, _free[i])


## La mano libre entre el tubo, la cadera y el misil.
func _load_missile(i: int, s: int, to_rig: Transform3D) -> void:
	var t := reload_progress if reload_progress >= 0.0 else 1.0
	var goal := _breech_wrist(clampf(t, BREECH_GRAB, BREECH_PUSH))
	var hold := _gun_hand(false, s)
	var support := model.transform * Transform3D(Basis(hold[0].cross(hold[1]), hold[0], hold[1]), _wrist(false))
	var reach := smoothstep(0.04, BREECH_GRAB, t) * (1.0 - smoothstep(BREECH_PUSH, BREECH_BACK, t))
	var hand := support.interpolate_with(goal, reach)
	hand.origin += Vector3(s * 0.10, 0.0, 0.0) * sin(PI * reach)
	var pole := to_rig.basis * Vector3(0.8 * s, -0.7, 0.15)
	ArmIK.solve(_rig, _hands[i], to_rig * hand.origin, pole, to_rig.basis * hand.basis, Vector3.UP, Vector3.BACK)
	# Abierta al soltar el misil y al empujarlo.
	_curl(i, true, false, maxf(smoothstep(BREECH_DROP - 0.05, BREECH_DROP, t), 1.0 - smoothstep(0.1, BREECH_GRAB, t)) * reach)


func _show_missile() -> void:
	if model.missile == null:
		return
	var held := _breech_loading() and reload_progress >= BREECH_GRAB and reload_progress < BREECH_PUSH
	model.missile.visible = held
	if held:
		model.missile.transform = model.transform.affine_inverse() * _missile_at(reload_progress)


## Con el brazo estirándose el codo ya no se abre: que se vea extenderse.
func _elbow_open() -> float:
	return ArmIK.GRIP_ELBOW * (1.0 - 0.75 * follow) * (1.0 - _carried()) if lying == &"" else 0.0


## Cómo está el brazo, en ejes del personaje y respecto de su hombro.
func _arm_pose(i: int, to_rig: Transform3D) -> Dictionary:
	var from_rig := to_rig.basis.orthonormalized().inverse()
	var hand := _rig.get_bone_global_pose(_hands[i])
	var elbow := _rig.get_bone_parent(_hands[i])
	var shoulder := _rig.get_bone_global_pose(_rig.get_bone_parent(elbow)).origin
	var back := to_rig.affine_inverse()
	return {"wrist": back * hand.origin - back * shoulder,
		"speed": Vector3.ZERO,
		"elbow": (from_rig * (_rig.get_bone_global_pose(elbow).origin - shoulder)).normalized(),
		"hand": (from_rig * hand.basis.orthonormalized()).get_rotation_quaternion()}


## Brazo suelto tras un corte a dos manos: baja y se abre hacia su lado, haciendo de
## contrapeso, por un solo arco alrededor del hombro, y por el mismo sitio vuelve.
func _swing_free(i: int, s: int, to_rig: Transform3D, delta: float) -> void:
	var live := _arm_pose(i, to_rig)
	var from: Dictionary = live if _left_at[i].is_empty() else _left_at[i]
	# Sigue con la inercia del corte en vez de pararse en seco.
	from.wrist += (from.speed as Vector3) * delta
	from.speed *= exp(-delta / CARRY_TIME)
	var t := smoothstep(0.0, 1.0, _free[i])
	var joined := _rejoin[i]
	var start: Vector3 = (from.wrist as Vector3).lerp(live.wrist, joined)
	var rest := Vector3(s * 0.24, -0.34, 0.03)
	var offset := start.normalized().slerp(rest.normalized(), t) * lerpf(start.length(), rest.length(), t)
	var elbow: Vector3 = (from.elbow as Vector3).slerp(live.elbow, joined)
	elbow = elbow.slerp(Vector3(s * 0.55, -0.35, 1.0).normalized(), t)
	var fingers := Vector3(0.0, -0.75, -0.66).normalized()
	var palm := Vector3(-s, 0, 0)
	var hand: Quaternion = (from.hand as Quaternion).slerp(live.hand, joined)
	var turned := Basis(hand.slerp(Basis(fingers.cross(palm), fingers, palm).get_rotation_quaternion(), t))
	var axes := to_rig.basis.orthonormalized()
	ArmIK.solve(_rig, _hands[i], to_rig * (_shoulder(i) + offset), axes * elbow, axes, turned.y, turned.z)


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
	for i in 2:
		var s := -1 if i == 0 else 1
		var main := s == side
		var weight := reach if main else smoothstep(SUPPORT_FROM, 1.0, draw)
		if weight <= 0.0 or (not main and _one_handed()):
			continue
		var hold := _gun_hand(main, s)
		var palm := hold[1] if gun else Vector3(-s, 0, 0)
		var fingers := hold[0] if gun else Vector3.DOWN
		var wrist := to_rig * (model.transform * _wrist(main))
		var elbow := HIP_ELBOW * Vector3(s, 1.0, 1.0) if Guns.is_hip(weapon) else Vector3(0.58 * s, -0.95, 0.32)
		if main and not gun:
			elbow = elbow.lerp(carry_elbow(s), _carried())
		var pole := to_rig.basis * elbow
		_solve_weighted(i, wrist, pole, frame, fingers, palm, weight, [] if gun else _handle(main))
		if weight > 0.5:
			_curl(i, gun, main)


## Punto del mango que sujeta una mano puesta en `hand` (arma cuerpo a cuerpo), esté
## como esté girada alrededor de él. `unit` es la escala del personaje.
static func palm_point(hand: Transform3D, unit := 1.0) -> Vector3:
	return hand.origin + (hand.basis.y.normalized() * GRIP_OFFSET.y + hand.basis.z.normalized() * GRIP_OFFSET.x) * unit


## Punto del mango bajo una mano y dirección de la hoja, en el espacio del rig.
func _handle(main: bool) -> Array:
	var to_rig := _rig.global_transform.affine_inverse() * _body.global_transform
	return [to_rig * (model.transform * Vector3(0, 0, _wrist(main).z)), to_rig.basis * -model.basis.z]


## IK de un brazo mezclada con la animación: con `weight` < 1 el brazo queda entre
## la pose animada y la resuelta, sin saltos al empezar ni al terminar.
func _solve_weighted(i: int, wrist: Vector3, pole: Vector3, frame: Basis, fingers: Vector3, palm: Vector3, weight: float, handle := []) -> void:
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
	if handle.is_empty():
		ArmIK.solve(_rig, hand, wrist, pole, frame, fingers, palm)
	else:
		ArmIK.solve_grip(_rig, hand, wrist, pole, frame, fingers, palm, handle[0], handle[1],
			_rig.global_transform.affine_inverse().basis * _body.global_basis, -1.0 if i == 0 else 1.0,
			1.0 - loose, _elbow_open(), _grips[i])
	if weight >= 1.0:
		return
	for j in bones.size():
		var after := _rig.get_bone_pose_rotation(bones[j])
		_rig.set_bone_pose_rotation(bones[j], (before[j] as Quaternion).slerp(after, weight))


func _curl(i: int, gun: bool, main: bool, open := 0.0) -> void:
	for j in _fingers[i].size():
		var bone: int = _fingers[i][j]
		var curl: float = [0.18, 1.14, 0.88][j % 3]
		if gun and main and j < 3:
			curl *= 0.42
		curl *= lerpf(1.0, 0.35, open)
		var rest := _rig.get_bone_rest(bone).basis.get_rotation_quaternion()
		_rig.set_bone_pose_rotation(bone, rest * Quaternion(Vector3.RIGHT, curl))
