extends SkeletonModifier3D
## El cuerpo del ogro, de pies a cabeza: sustituye al clip en vez de colocarse encima. Parte de
## la pose de reposo del esqueleto, apoya las piernas en sus pisadas (ogre_feet.gd) y deja caer
## el peso sobre el pie que pisa. `_stand`, `_carry_on`, `_fly`, `_strike` y `_reel` dan forma al
## cuerpo; los muelles le ponen la inercia.
##
## Va antes de la IK de pies, que lo adapta al terreno, y de los tropiezos y lo que lleva en
## brazos. Medidas en metros a escala 1, en ejes del personaje (-Z hacia delante).

const ArmIK = preload("res://scripts/player/animation/arm_ik.gd")
const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")
const Strike = preload("res://scripts/player/melee/melee_strike.gd")
const Feet = preload("res://scripts/player/ogre/ogre_feet.gd")

const SPINE: Array[StringName] = [&"mixamorig_Spine", &"mixamorig_Spine1", &"mixamorig_Spine2"]
## Proporciones: brazos largos y gruesos, espalda ancha y cabeza pequeña.
const BUILD := {&"mixamorig_Spine2": 1.16, &"mixamorig_LeftArm": 1.17, &"mixamorig_RightArm": 1.17,
	&"mixamorig_LeftHand": 1.12, &"mixamorig_RightHand": 1.12, &"mixamorig_Neck": 0.74}
## Lo que se encorva (rad), lo que baja la cadera y lo que separa los pies.
const HUNCH := 0.54
const SINK := 0.085
const STANCE := 0.20
## Cómo cuelgan los brazos desde el hombro.
const HANG := Vector3(0.15, -0.60, -0.17)
## Frecuencia (rad/s) y freno de los muelles: a su aire, armando el golpe y descargándolo.
const LOOSE := Vector2(9.0, 0.62)
const ARMING := Vector2(17.0, 0.95)
const SNAP := Vector2(75.0, 1.0)
## Lo más deprisa que un codo cambia de lado (rad/s).
const ELBOW := 9.0
## Tramo final de la pierna (m) en que se estira cada vez menos: la rodilla no se bloquea de golpe.
const EASE := 0.05


## Un valor que va hacia su sitio con inercia.
class Spring:
	var x: Variant
	var v: Variant

	func _init(at: Variant) -> void:
		x = at
		v = at * 0.0

	func pull(goal: Variant, how: Vector2, delta: float) -> Variant:
		# Implícito: no se dispara aunque el cuadro sea largo.
		var w := how.x
		v = (v + (goal - x) * (w * w * delta)) / (1.0 + 2.0 * how.y * w * delta + w * w * delta * delta)
		x += v * delta
		return x


## Hacia dónde va el cuerpo en este cuadro.
class Shape:
	## Tronco: inclinación al frente, giro hacia su izquierda y caída hacia su derecha (rad).
	var bend := Vector3(HUNCH, 0.0, 0.0)
	## Cadera: a su derecha, hacia abajo y hacia delante (m).
	var hips := Vector3(0.0, SINK, 0.0)
	## Pelvis: giro hacia su izquierda y caída hacia su derecha.
	var pelvis := Vector2.ZERO
	## Cabeza, además de seguir mirando al frente: abajo, a su izquierda y caída a su derecha.
	var head := Vector3.ZERO
	## Hombros encogidos hacia las orejas, y hacia delante.
	var shrug := Vector2(0.16, 0.18)
	## Muñecas respecto de su hombro (izquierda, derecha), y cuánto cierra cada puño.
	var hands: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var fists: Array[float] = [0.45, 0.45]
	## Hacia dónde abre el codo, por delante de «fuera y atrás».
	var elbows: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	## Golpeando, dónde va la muñeca en ejes del personaje y cuánto manda eso (0..1): es el
	## recorrido con el que hiere, así que no lleva inercia.
	var aim: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var grip: Array[float] = [0.0, 0.0]


var melee: RefCounted
## El agarre (ogre_grab.gd).
var grab: RefCounted
var feet := Feet.new()
## Lo que manda sobre el clip: el cuerpo entero, y las piernas (en una viga son del clip).
var weight := 0.0
var _legs_weight := 1.0
## Dónde queda la cabeza, en ejes del personaje: fuera de aquí el esqueleto enseña la del clip.
var head := Transform3D.IDENTITY
var _body: CharacterBody3D
var _rig: Skeleton3D
var _spine: Array[int] = []
var _neck := -1
var _head := -1
var _hips := -1
var _shoulders: Array[int] = []
var _hands: Array[int] = []
var _ankles: Array[int] = []
var _toes: Array[int] = []
var _fingers: Array = [[], []]
var _lower := {}
var _build := {}

var _bend := Spring.new(Vector3(HUNCH, 0.0, 0.0))
var _hip := Spring.new(Vector3(0.0, SINK, 0.0))
var _pelvis := Spring.new(Vector2.ZERO)
var _look := Spring.new(Vector3.ZERO)
var _arms: Array[Spring] = [Spring.new(Vector3(-HANG.x, HANG.y, HANG.z)), Spring.new(HANG)]
var _fist: Array[float] = [0.45, 0.45]
## Hacia dónde abre ahora cada codo.
var _elbow: Array[Vector3] = [Vector3(-0.6, 0.0, 0.8), Vector3(0.6, 0.0, 0.8)]
var _delta := 0.0
## Rebote del cuerpo al pisar (m): baja de golpe y vuelve.
var _shock := Spring.new(0.0)
var _breath := 0.0
var _clock := 0.0
var _spin := 0.0
var _heading := 0.0
var _fall := 0.0
var _landed := INF
var _landing := 0.0
var _air := 0.0
var _daze := 0.0
var _crouch := 0.0
var _coil := 0.0
## El golpe en curso y los pasos que ya se han dado en él.
var _sequence := -1
var _steps := 0


func setup(body: CharacterBody3D, rig: Skeleton3D, fighting: RefCounted) -> void:
	_body = body
	_rig = rig
	melee = fighting
	name = "OgrePose"
	for bone in SPINE:
		_spine.append(rig.find_bone(bone))
	_neck = rig.find_bone("mixamorig_Neck")
	_head = rig.find_bone("mixamorig_Head")
	_hips = rig.find_bone("mixamorig_Hips")
	_lower[_hips] = true
	for i in 2:
		var prefix: String = ["mixamorig_Left", "mixamorig_Right"][i]
		_shoulders.append(rig.find_bone(prefix + "Shoulder"))
		_hands.append(rig.find_bone(prefix + "Hand"))
		_ankles.append(rig.find_bone(prefix + "Foot"))
		_toes.append(rig.find_bone(prefix + "ToeBase"))
		for part in ["UpLeg", "Leg", "Foot", "ToeBase"]:
			_lower[rig.find_bone(prefix + part)] = true
		for finger in ["Index", "Middle", "Ring", "Pinky"]:
			for joint in range(1, 4):
				var bone := rig.find_bone("%sHand%s%d" % [prefix, finger, joint])
				if bone >= 0:
					_fingers[i].append(bone)
	for bone: StringName in BUILD:
		_build[rig.find_bone(bone)] = float(BUILD[bone])
	_plant_homes(1.0)
	rig.add_child(self)


## Derribado, levantándose o agarrado de algo, manda la animación.
func _free() -> bool:
	return not (_body.is_knocked_down or _body.is_getting_up or _body.is_ledge_hanging or _body.is_ledge_climbing
		or _body.is_on_ladder or _body.is_swinging or _body.is_wall_running) and _body.vitality.is_conscious()


func _process_modification_with_delta(delta: float) -> void:
	for bone: int in _build:
		_rig.set_bone_pose_scale(bone, Vector3.ONE * float(_build[bone]))
	var free := _free()
	if _body.is_knocked_down or _body.is_getting_up:
		# El cuerpo suelto detiene las poses: al volver ya no queda nada de esta.
		weight = 0.0
	if not free and weight <= 0.0:
		feet.reset()
		return
	weight = move_toward(weight, 1.0 if free else 0.0, delta * (5.0 if free else 9.0))
	_legs_weight = move_toward(_legs_weight, 0.0 if _body._beam.active else 1.0, delta * 6.0)
	_delta = delta
	_sense(delta)

	var shape := Shape.new()
	_stand(shape)
	_carry_on(shape)
	_fly(shape)
	var strike: Strike = melee.shown
	var striking := strike.is_busy() and strike.kind == Catalog.Kind.MAUL
	if striking:
		_strike(shape, strike)
	elif _steps > 0:
		_steps = 0
		_plant_homes(1.0)
	if grab and grab.busy:
		_grab(shape)
	_reel(shape)
	var how := LOOSE
	if striking:
		how = SNAP if strike.phase == Strike.Phase.ACTIVE else ARMING
	_settle(shape, how, striking, delta)

	# Partir del reposo: del clip solo queda lo que falte de peso.
	var clip := {}
	var w := smoothstep(0.0, 1.0, weight)
	var clip_hips := _rig.get_bone_pose_position(_hips)
	for bone in _rig.get_bone_count():
		var part := w * (_legs_weight if _lower.has(bone) else 1.0)
		if part < 1.0:
			clip[bone] = [_rig.get_bone_pose_rotation(bone), part]
		_rig.set_bone_pose_rotation(bone, _rig.get_bone_rest(bone).basis.get_rotation_quaternion())
	_rig.set_bone_pose_position(_hips, _rig.get_bone_rest(_hips).origin)
	_pose(shape)
	for bone: int in clip:
		_rig.set_bone_pose_rotation(bone, (clip[bone][0] as Quaternion).slerp(_rig.get_bone_pose_rotation(bone), clip[bone][1]))
	if clip.has(_hips):
		_rig.set_bone_pose_position(_hips, clip_hips.lerp(_rig.get_bone_pose_position(_hips), clip[_hips][1]))
	head = _body.global_transform.affine_inverse() * _rig.global_transform * _rig.get_bone_global_pose(_head)


# =============================================================================
# LO QUE LE PASA
# =============================================================================

func _sense(delta: float) -> void:
	_clock += delta
	# Cansado, resuella.
	var tired: float = 1.0 - _body.stamina / maxf(_body.max_stamina, 1.0)
	_breath = fmod(_breath + delta * lerpf(1.5, 4.2, tired), TAU)
	var facing := _body.global_rotation.y
	var spin := wrapf(facing - _heading, -PI, PI) / maxf(delta, 0.001)
	_heading = facing
	_spin = lerpf(_spin, clampf(spin, -2.0, 2.0), 1.0 - exp(-7.0 * delta))
	var grounded := _body.is_on_floor()
	_landed += delta
	if grounded and _air > 0.12:
		_landed = 0.0
		_landing = clampf(_fall / 9.0, 0.25, 1.0)
		_shock.v += _landing * 1.5
	_air = 0.0 if grounded else _air + delta
	_fall = maxf(0.0, -_body.velocity.y) if not grounded else 0.0
	_crouch = move_toward(_crouch, 1.0 if _body.is_crouching else 0.0, delta * 4.0)
	var coil: float = minf(1.0, _body.jump_charge / maxf(_body.max_jump_charge, 0.001)) + 0.4 * _body.super_jump_ratio()
	_coil = move_toward(_coil, coil if _body._charge_pose_visible() else 0.0, delta * 6.0)
	_daze = move_toward(_daze, 1.0 if melee.stagger_left > 0.0 else 0.0, delta * (9.0 if melee.stagger_left > 0.0 else 2.6))
	var rising := _body.velocity.y > 0.5
	feet.update(delta, _body, [Vector3(-0.17, 0.10 if rising else 0.20, 0.16 if rising else -0.10),
		Vector3(0.17, 0.24 if rising else 0.14, -0.12 if rising else 0.04)])
	if feet.stomp > 0.0:
		_shock.v += feet.stomp * 0.62


## Los pies bajo el cuerpo: más juntos al correr y separados al plantarse a pegar.
func _plant_homes(spread: float) -> void:
	for i in 2:
		feet.home[i] = Vector3((-STANCE if i == 0 else STANCE) * spread, 0.0, 0.0)


# =============================================================================
# FORMAS
# =============================================================================

## Quieto: respira con todo el pecho y cambia el peso de pie sin prisa.
func _stand(shape: Shape) -> void:
	var calm := 1.0 - smoothstep(0.1, 0.8, _body.get_horizontal_speed())
	var breath := sin(_breath)
	var lean := sin(_clock * 0.9) * calm
	shape.bend.x += 0.035 * breath + 0.42 * _crouch + 0.30 * _coil
	shape.shrug.x += 0.05 * breath
	shape.hips += Vector3(0.035 * lean, 0.006 * breath + 0.27 * _crouch + 0.17 * _coil, 0.0)
	shape.bend.z += 0.05 * lean
	shape.pelvis.y -= 0.04 * lean
	shape.head = Vector3(0.0, 0.16 * sin(_clock * 0.43) * calm, 0.05 * lean)
	# Al girar, la cabeza y los hombros van delante de los pies.
	shape.bend.y += 0.16 * _spin
	shape.head.y += 0.14 * _spin
	shape.bend.z -= 0.05 * _spin
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var hang := HANG * Vector3(s, 1.0, 1.0)
		hang += Vector3(0.0, 0.015 * breath, -0.03 * s * lean)
		# Agachado, los nudillos casi rozan el suelo.
		hang = hang.lerp(Vector3(s * 0.20, -0.58, -0.24), _crouch)
		shape.hands[i] = hang.lerp(Vector3(s * 0.18, -0.46, 0.40), _coil)


## Andando: el cuerpo cae sobre el pie que pisa y el brazo contrario va delante. A la carrera se
## echa encima, con los hombros por delante.
func _carry_on(shape: Shape) -> void:
	var left := _body.to_local(feet.feet[0].at)
	var right := _body.to_local(feet.feet[1].at)
	var pace := smoothstep(0.1, 1.4, _body.get_horizontal_speed())
	var charge: float = feet.charge
	# Positivo con el pie izquierdo atrás.
	var stride := clampf((left.z - right.z) / 0.75, -1.0, 1.0)
	# Positivo cuando carga el derecho.
	var load := clampf((feet.feet[0].lift - feet.feet[1].lift) / 0.10, -1.0, 1.0)
	shape.hips.x += lerpf(0.065, 0.045, charge) * load
	shape.hips.z += 0.05 * charge
	shape.hips.y += 0.05 * charge + 0.06 * absf(stride) * pace
	shape.pelvis += Vector2(-0.22 * stride, 0.075 * load)
	shape.bend += Vector3(0.03 * pace + 0.14 * charge, 0.30 * stride * pace, lerpf(0.13, 0.09, charge) * load)
	shape.head += Vector3(0.0, 0.0, -0.06 * load)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var swing := s * stride * pace
		# Positivo, delante. Corriendo dobla los codos y braceaba con todo el hombro.
		shape.hands[i] += Vector3(-s * 0.08 * maxf(0.0, swing), 0.10 * absf(swing) + 0.10 * charge, -lerpf(0.24, 0.34, charge) * swing - 0.04 * charge)
		shape.hands[i] += Vector3(s * 0.05 * pace, 0.0, 0.0)
		shape.fists[i] = lerpf(0.45, 0.9, charge)


## En el aire abre los brazos; al caer se hunde y apoya los nudillos.
func _fly(shape: Shape) -> void:
	var up := smoothstep(0.0, 0.18, _air)
	if up > 0.0:
		var falling := smoothstep(0.5, 5.0, _fall)
		shape.bend.x = lerpf(shape.bend.x, lerpf(0.20, 0.58, falling), up)
		shape.hips.y = lerpf(shape.hips.y, 0.02, up)
		for i in 2:
			var s := -1.0 if i == 0 else 1.0
			shape.hands[i] = shape.hands[i].lerp(Vector3(s * 0.46, lerpf(-0.18, 0.24, falling), lerpf(-0.24, 0.02, falling)), up)
			shape.fists[i] = 0.25
	var hit := _landing * (1.0 - smoothstep(0.12, lerpf(0.35, 0.95, _landing), _landed)) if _landed < 1.0 else 0.0
	if hit > 0.0:
		shape.bend.x += 0.75 * hit
		shape.hips.y += 0.27 * hit
		for i in 2:
			var s := -1.0 if i == 0 else 1.0
			shape.hands[i] = shape.hands[i].lerp(Vector3(s * 0.16, -0.60, -0.20), hit)
			shape.fists[i] = lerpf(shape.fists[i], 1.0, hit)


## Aturdido: el cuerpo se va atrás, los brazos caen abiertos y la cabeza da tumbos.
func _reel(shape: Shape) -> void:
	if _daze <= 0.0:
		return
	var d := smoothstep(0.0, 1.0, _daze)
	var wobble := sin(_clock * 6.5)
	shape.bend = shape.bend.lerp(Vector3(-0.06 + 0.06 * wobble, 0.18 * wobble, 0.16 * cos(_clock * 4.7)), d)
	shape.hips += Vector3(0.05 * wobble, 0.05, -0.13) * d
	shape.head += Vector3(0.42, 0.22 * wobble, 0.26 * cos(_clock * 5.6)) * d
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		shape.hands[i] = shape.hands[i].lerp(Vector3(s * 0.27, -0.58 + 0.05 * wobble * s, 0.02 + 0.10 * wobble), d)
		shape.fists[i] = lerpf(shape.fists[i], 0.15, d)


func _strike(shape: Shape, strike: Strike) -> void:
	if strike.sequence != _sequence:
		_sequence = strike.sequence
		_steps = 0
	var p := strike.progress()
	# Cuánto está armado (1 = del todo atrás), cuánto ha descargado y cuánto le queda del gesto:
	# al cuerpo y a las manos, que se despegan después.
	var armed := 1.0
	var spent := 0.0
	var held := 1.0
	var stuck := 1.0
	if strike.feint:
		held = 1.0 - strike.feint_return()
		stuck = held
		armed = strike.arming()
	elif strike.phase == Strike.Phase.WINDUP:
		armed = p
	elif strike.phase == Strike.Phase.ACTIVE:
		spent = strike.active_sweep()
	else:
		spent = 1.0
		# Se queda abajo un momento: es cuando se le puede entrar.
		held = 1.0 - smoothstep(0.30, 0.95, p)
		stuck = 1.0 - smoothstep(0.42, 1.0, p)
	if strike.cut == Catalog.Cut.DOWN:
		_slam(shape, strike, armed, spent, held, stuck)
	else:
		_maul(shape, strike, armed, spent, held, stuck)


## Zarpazo: echa la pierna y el brazo atrás, y entra con los dos a la vez, con la garra abierta.
func _maul(shape: Shape, strike: Strike, armed: float, spent: float, held: float, stuck: float) -> void:
	var side := float(strike.side)
	var hand := 1 if strike.side > 0 else 0
	var wind := smoothstep(0.0, 0.8, armed)
	_step_into(strike, 0, hand, Vector3(side * (STANCE + 0.05), 0.0, 0.24), 0.30, 0.07)
	_step_into(strike, 1, hand, Vector3(side * STANCE * 0.85, 0.0, -0.38), 0.0, 0.10)
	var coiled := Vector3(0.24, -side * 0.78, side * 0.20)
	var thrown := Vector3(0.74, side * 0.98, -side * 0.16)
	shape.bend = shape.bend.lerp(shape.bend.lerp(coiled, wind).lerp(thrown, spent), held)
	shape.hips = shape.hips.lerp(Vector3(side * 0.07, 0.15, -0.09).lerp(Vector3(-side * 0.05, 0.20, 0.26), spent), held * wind)
	shape.pelvis = shape.pelvis.lerp(Vector2(-side * 0.38 * wind, 0.0).lerp(Vector2(side * 0.42, 0.0), spent), held)
	shape.shrug += Vector2(0.14 * wind * (1.0 - spent), 0.22 * spent) * held
	var path := Catalog.limb_path(strike.tech, strike.side, spent)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		if i == hand:
			shape.aim[i] = Vector3(path.x, path.y, -path.z)
			if strike.phase == Strike.Phase.WINDUP or strike.feint:
				# Baja, pasa por la cadera y sube por detrás.
				var low := Vector3(s * 0.40, -0.44, 0.22)
				shape.hands[i] = shape.hands[i].lerp(low, stuck)
				shape.grip[i] = smoothstep(0.30, 0.95, armed) * stuck
			elif strike.phase == Strike.Phase.ACTIVE:
				shape.grip[i] = 1.0
			else:
				# Sigue de largo y cae hacia el otro lado.
				shape.hands[i] = shape.hands[i].lerp(Vector3(-s * 0.34, -0.36, -0.36), stuck)
				shape.grip[i] = 1.0 - smoothstep(0.0, 0.3, strike.progress())
			shape.fists[i] = lerpf(shape.fists[i], lerpf(0.10, 0.42, spent), stuck)
			shape.elbows[i] = Vector3(s * 0.5, 0.75, 0.3) * stuck
		else:
			# El otro brazo va delante al armar y se abre atrás para hacer contrapeso.
			var counter := Vector3(s * 0.20, -0.22, -0.42).lerp(Vector3(s * 0.46, -0.28, 0.30), spent)
			shape.hands[i] = shape.hands[i].lerp(counter, held * wind)
			shape.fists[i] = lerpf(shape.fists[i], 0.7, held)


## Agarre: el brazo libre sale con el hombro detrás, sube a la presa a la altura de la cara y,
## al medir la fuerza, se carga hacia atrás con todo el tronco.
func _grab(shape: Shape) -> void:
	var side: int = grab.side()
	var s := float(side)
	var i := 0 if side < 0 else 1
	var w: float = grab.grip()
	var at: Vector3 = grab.hand()
	shape.aim[i] = at
	shape.grip[i] = w
	# El hombro sigue a la mano: delante gira hacia ella y atrás se abre.
	var reach := clampf(-at.z / 0.9, -0.3, 1.0)
	shape.bend = shape.bend.lerp(Vector3(lerpf(0.10, 0.52, maxf(reach, 0.0)), s * lerpf(-0.45, 0.55, clampf(reach, 0.0, 1.0)), 0.0), w)
	shape.hips.z += 0.10 * reach * w
	shape.head.x -= 0.10 * w
	shape.fists[i] = lerpf(shape.fists[i], 0.75 if grab.victim else 0.12, w)
	shape.elbows[i] = Vector3(s * 0.55, -0.9, 0.35) * w


## Mazazo: se encoge, se estira hasta quedar de puntillas con los puños en alto y cae entero.
func _slam(shape: Shape, strike: Strike, armed: float, spent: float, held: float, stuck: float) -> void:
	var gather := smoothstep(0.0, 0.30, armed) * (1.0 - smoothstep(0.30, 0.62, armed))
	var rise := smoothstep(0.30, 0.88, armed)
	var lead := 1 if strike.side > 0 else 0
	var s_lead := float(strike.side)
	_step_into(strike, 0, 1 - lead, Vector3(-s_lead * (STANCE + 0.07), 0.0, 0.10), 0.30, 0.06)
	_step_into(strike, 1, lead, Vector3(s_lead * (STANCE + 0.07), 0.0, -0.34), 0.0, 0.14)
	var bend := shape.bend.lerp(Vector3(0.95, 0.0, 0.0), gather).lerp(Vector3(-0.30, 0.0, 0.0), rise)
	shape.bend = shape.bend.lerp(bend.lerp(Vector3(1.42, 0.0, 0.0), spent), held)
	var hips := shape.hips.lerp(Vector3(0.0, 0.27, -0.06), gather).lerp(Vector3(0.0, -0.005, 0.03), rise)
	shape.hips = shape.hips.lerp(hips.lerp(Vector3(0.0, 0.36, 0.20), spent), held)
	shape.pelvis *= 1.0 - held
	# Arriba mira a su presa; abajo se queda con la cabeza hundida.
	shape.head = shape.head.lerp(Vector3(0.12 * rise, 0.0, 0.0).lerp(Vector3(0.30, 0.0, 0.0), spent), held)
	shape.shrug += Vector2(0.38 * rise * (1.0 - spent), 0.12 * spent) * held
	var path := Catalog.limb_path(strike.tech, strike.side, spent)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		shape.aim[i] = Vector3(s * 0.075, path.y, -path.z)
		shape.grip[i] = stuck
		if strike.phase == Strike.Phase.WINDUP or strike.feint:
			# Los puños bajan, y suben por delante hasta detrás de la cabeza.
			var low := Vector3(s * 0.06, -0.60, -0.08)
			var front := Vector3(-s * 0.04, 0.10, -0.60)
			shape.hands[i] = shape.hands[i].lerp(low.lerp(front, smoothstep(0.26, 0.55, armed)), stuck)
			shape.grip[i] *= smoothstep(0.50, 0.94, armed)
		shape.fists[i] = lerpf(shape.fists[i], 1.0, stuck)
		shape.elbows[i] = Vector3(s * 0.9, 0.2, -0.2) * stuck * (1.0 - spent)
	if strike.phase == Strike.Phase.RECOVER and _steps == 2:
		_steps = 3
		_shock.v += 1.3


## El paso `order` del golpe: el primero al armarlo y el segundo al descargarlo. Andando, las
## piernas siguen a lo suyo.
func _step_into(strike: Strike, order: int, foot: int, to: Vector3, seconds: float, height: float) -> void:
	var now := strike.phase == Strike.Phase.WINDUP and strike.progress() > 0.12 if order == 0 else strike.phase == Strike.Phase.ACTIVE
	if not now or _steps != order or strike.feint:
		return
	_steps = order + 1
	if _body.get_horizontal_speed() > 0.5 or not _body.is_on_floor():
		return
	feet.home[foot] = to
	feet.place(foot, seconds if seconds > 0.0 else float(strike.tech.active) * 0.85, height)


# =============================================================================
# DE LA FORMA AL ESQUELETO
# =============================================================================

func _settle(shape: Shape, how: Vector2, striking: bool, delta: float) -> void:
	shape.bend = _bend.pull(shape.bend, how, delta)
	shape.hips = _hip.pull(shape.hips, how if striking else Vector2(13.0, 0.8), delta)
	shape.pelvis = _pelvis.pull(shape.pelvis, how if striking else Vector2(13.0, 0.85), delta)
	shape.head = _look.pull(shape.head, Vector2(8.0, 0.55), delta)
	var shock: float = _shock.pull(0.0, Vector2(15.0, 0.55), delta)
	shape.hips.y += maxf(shock, -0.02)
	shape.bend.x += shock * 1.6
	shape.head.x += shock * 2.2
	for i in 2:
		shape.hands[i] = _arms[i].pull(shape.hands[i], ARMING if striking else Vector2(11.0, 0.6), delta)
		shape.hands[i].y -= shock * 0.5
		_fist[i] = move_toward(_fist[i], shape.fists[i], delta * 7.0)


func _pose(shape: Shape) -> void:
	var to_rig := _rig.global_transform.affine_inverse() * _body.global_transform
	var axes := to_rig.basis.orthonormalized()
	var turned := func(yaw: float, roll: float, lean: float) -> Basis:
		return axes * Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, -roll) * Basis(Vector3.RIGHT, -lean) * axes.inverse()

	# Los pies, medidos en el reposo antes de mover la cadera.
	var soles := []
	for i in 2:
		soles.append(_sole(i, to_rig, axes))
	# Parte de lo que se encorva sale de la cadera.
	var hips := _rig.get_bone_global_pose(_hips)
	var aim := (feet_yaw(0) + feet_yaw(1)) * 0.4 + shape.pelvis.x
	hips.origin += to_rig.basis * Vector3(shape.hips.x, -shape.hips.y, -shape.hips.z)
	hips.basis = (turned.call(aim, shape.pelvis.y, shape.bend.x * 0.28) as Basis) * hips.basis
	_rig.set_bone_global_pose(_hips, hips)
	for i in 2:
		_plant(i, soles[i], to_rig)

	var share: Basis = turned.call((shape.bend.y - aim) / 3.0, (shape.bend.z - shape.pelvis.y) / 3.0, shape.bend.x * 0.72 / 3.0)
	for bone in _spine:
		_rotate(bone, share)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		_rotate(_shoulders[i], axes * Basis(Vector3.BACK, s * shape.shrug.x) * Basis(Vector3.UP, s * shape.shrug.y) * axes.inverse())
	# El cuello sale hacia delante y la cara sigue mirando al frente.
	_rotate(_neck, turned.call(-shape.bend.y * 0.45 + shape.head.y * 0.5, -shape.bend.z * 0.4 + shape.head.z * 0.5, -shape.bend.x * 0.30 + shape.head.x * 0.4))
	_rotate(_head, turned.call(-shape.bend.y * 0.45 + shape.head.y * 0.5, -shape.bend.z * 0.4 + shape.head.z * 0.5, -shape.bend.x * 0.58 + shape.head.x * 0.6))
	for i in 2:
		_reach(i, shape, to_rig, axes)


## Lo que apunta cada pie respecto del cuerpo, sin contar que los lleva abiertos.
func feet_yaw(i: int) -> float:
	return clampf(wrapf(feet.feet[i].yaw - _body.global_rotation.y - (feet.splay if i == 0 else -feet.splay), -PI, PI), -0.7, 0.7)


## Dónde va el tobillo: el pie pisa plano, y de puntillas gira sobre el metatarso.
func _sole(i: int, to_rig: Transform3D, axes: Basis) -> Transform3D:
	var foot: Feet.Foot = feet.feet[i]
	var ankle := _rig.get_bone_global_pose(_ankles[i])
	var ball := to_rig.affine_inverse() * _rig.get_bone_global_pose(_toes[i]).origin - to_rig.affine_inverse() * ankle.origin
	var height := (to_rig.affine_inverse() * ankle.origin).y
	# En reposo el pie ya apunta algo hacia fuera.
	var natural := atan2(-ball.x, -ball.z)
	var yaw := wrapf(foot.yaw - _body.global_rotation.y, -PI, PI)
	var flat := Basis(Vector3.UP, yaw - natural)
	var tilt := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -foot.pitch) * Basis(Vector3.UP, -yaw)
	var at := _body.to_local(foot.at)
	at.y = height + foot.lift
	var toe := flat * ball
	if foot.pitch > 0.0:
		at += toe - tilt * toe
	return Transform3D(axes * tilt * flat * axes.inverse() * ankle.basis, to_rig * at)


func _plant(i: int, sole: Transform3D, to_rig: Transform3D) -> void:
	var ankle := _ankles[i]
	var shin := _rig.get_bone_parent(ankle)
	var thigh := _rig.get_bone_parent(shin)
	var s := -1.0 if i == 0 else 1.0
	var yaw := wrapf(feet.feet[i].yaw - _body.global_rotation.y, -PI, PI)
	# Rodillas abiertas, hacia donde apunta el pie.
	var pole := to_rig.basis * (Vector3.FORWARD.rotated(Vector3.UP, yaw) + Vector3(s * 0.22, 0.0, 0.0))
	var root := _rig.get_bone_global_pose(thigh).origin
	var knee := _rig.get_bone_global_pose(shin).origin
	var length := root.distance_to(knee) + knee.distance_to(_rig.get_bone_global_pose(ankle).origin)
	var band := EASE * to_rig.basis.x.length()
	var reach := root.distance_to(sole.origin)
	if reach > length - band:
		reach = length - band * exp(-(reach - length + band) / band)
	ArmIK.solve(_rig, ankle, root + root.direction_to(sole.origin) * reach, pole, Basis.IDENTITY, Vector3.UP, Vector3.BACK)
	var foot := _rig.get_bone_global_pose(ankle)
	foot.basis = sole.basis
	_rig.set_bone_global_pose(ankle, foot)


func _shoulder(i: int) -> Vector3:
	return _body.to_local(_rig.to_global(_rig.get_bone_global_pose(_rig.get_bone_parent(_rig.get_bone_parent(_hands[i]))).origin))


func _reach(i: int, shape: Shape, to_rig: Transform3D, axes: Basis) -> void:
	var s := -1.0 if i == 0 else 1.0
	var offset := shape.hands[i]
	if shape.grip[i] > 0.0:
		offset = offset.lerp(shape.aim[i] - _shoulder(i), shape.grip[i])
		# Al soltarse, la mano sigue desde aquí.
		_arms[i].x = offset
		_arms[i].v *= 1.0 - shape.grip[i]
	# Los codos, atrás y algo abiertos: brazos de gorila.
	var pole := Vector3(s * 0.62, 0.0, 0.85)
	if not shape.elbows[i].is_zero_approx():
		pole = pole.lerp(shape.elbows[i], minf(1.0, shape.elbows[i].length()))
	var along := offset.normalized()
	var wanted := pole.slide(along).normalized()
	var now := _elbow[i].slide(along).normalized()
	if not (wanted.is_zero_approx() or now.is_zero_approx()):
		var angle := now.signed_angle_to(wanted, along)
		_elbow[i] = now.rotated(along, clampf(angle, -ELBOW * _delta, ELBOW * _delta))
	var fingers := (offset.normalized() + Vector3(0.0, -0.25, -0.12)).normalized()
	var palm := Vector3(-s, -0.1, 0.25).slide(fingers).normalized()
	ArmIK.solve(_rig, _hands[i], to_rig * (_shoulder(i) + offset), axes * _elbow[i], axes, fingers, palm)
	for bone: int in _fingers[i]:
		var rest := _rig.get_bone_rest(bone).basis.get_rotation_quaternion()
		_rig.set_bone_pose_rotation(bone, rest * Quaternion(Vector3.RIGHT, 1.25 * _fist[i]))


func _rotate(bone: int, turn: Basis) -> void:
	var pose := _rig.get_bone_global_pose(bone)
	pose.basis = turn * pose.basis
	_rig.set_bone_global_pose(bone, pose)
