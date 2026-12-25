extends RefCounted
## Dos ragdolls agarrados: el de quien se lanza a un tackle y el de quien lo recibe.
## Los cuerpos chocan pieza contra pieza; aquí solo está lo que hacen los brazos: el
## hombro se pega a la parte que golpea y las manos la rodean. Todo son impulsos
## iguales y opuestos con fuerza limitada, así que el conjunto conserva la cantidad de
## movimiento: el peso, la velocidad y el punto de contacto de cada uno deciden cómo
## caen. El agarre se suelta al parar, al agotarse o si los cuerpos se separan.

const RagdollController = preload("res://scripts/ragdoll/ragdoll_controller.gd")

## Fuerza máxima (N) del hombro contra el rival y de cada mano.
const SHOULDER_FORCE := 5200.0
const HAND_FORCE := 420.0
## Tiempo (s) que empuja el hombro y que aguantan las manos.
const DRIVE_TIME := 0.22
const HOLD_TIME := 0.95
## Más lejos que esto (m) de su punto, la mano se suelta.
const REACH := 0.75
## Rapidez con que la mano busca su punto (1/s).
const HAND_RATE := 14.0
## Lo que se puede agarrar: el tronco y los muslos.
const HOLDS := ["mixamorig_Hips", "mixamorig_Spine", "mixamorig_Spine2", "mixamorig_LeftUpLeg", "mixamorig_RightUpLeg"]
const ARMS := ["mixamorig_LeftArm", "mixamorig_LeftForeArm", "mixamorig_LeftHand",
	"mixamorig_RightArm", "mixamorig_RightForeArm", "mixamorig_RightHand"]

var holder: RagdollController
var held: RagdollController
var active := false
## Parte del rival que recibió el hombro.
var struck: RigidBody3D
var _time := 0.0
var _hands: Array[Dictionary] = []


## `forward`: dirección horizontal del tackle.
func start(by: RagdollController, other: RagdollController, forward: Vector3) -> void:
	holder = by
	held = other
	_time = 0.0
	_hands.clear()
	var shoulder := holder.tip_of("mixamorig_Spine2")
	struck = _nearest(shoulder)
	active = struck != null
	if not active:
		return
	var side := forward.cross(Vector3.UP).normalized()
	# La cabeza pasa por el costado: nadie remata con la frente.
	var head := holder.body_for("mixamorig_Head")
	var lean := 1.0 if (struck.global_position - shoulder).dot(side) < 0.0 else -1.0
	holder.aim_bone("mixamorig_Head", forward * 0.55 + side * lean * 0.8 + Vector3.UP * 0.25)
	head.add_collision_exception_with(struck)
	holder.set_tone(ARMS, 0.12)
	for hand in [["mixamorig_LeftHand", -1.0], ["mixamorig_RightHand", 1.0]]:
		var body := holder.body_for(hand[0])
		if body:
			# Detrás de la cintura, un poco hacia su lado: los brazos se cierran.
			var goal: Vector3 = struck.global_position + forward * 0.17 + side * float(hand[1]) * 0.06
			_hands.append({"body": body, "at": struck.global_transform.affine_inverse() * goal})


## Avanza el agarre un paso de física. Falso cuando ya se soltó.
func tick(delta: float) -> bool:
	if not active:
		return false
	_time += delta
	if not (is_instance_valid(struck) and holder.is_active and held.is_active) or _time > HOLD_TIME:
		release()
		return false
	if _time < DRIVE_TIME:
		_drive(delta)
	for hand in _hands.duplicate():
		var body: RigidBody3D = hand["body"]
		var goal: Vector3 = struck.global_transform * (hand["at"] as Vector3)
		var to_goal := goal - body.global_position
		if to_goal.length() > REACH:
			_hands.erase(hand)
			continue
		var offset := goal - struck.global_position
		var wanted := struck.linear_velocity + struck.angular_velocity.cross(offset) + (to_goal * HAND_RATE).limit_length(6.0)
		# La mano sola pesa poco: detrás tira el antebrazo.
		var pull := ((wanted - body.linear_velocity) * 2.0).limit_length(HAND_FORCE * delta)
		body.apply_central_impulse(pull)
		struck.apply_impulse(-pull, offset)
	return true


func release() -> void:
	active = false
	_hands.clear()
	if is_instance_valid(holder) and holder.is_active:
		holder.set_tone(ARMS, 1.0)
		holder.aim_bone("mixamorig_Head", Vector3.ZERO)


## El hombro y lo que golpea acaban yendo a la misma velocidad: no rebota.
func _drive(delta: float) -> void:
	var chest := holder.body_for("mixamorig_Spine2")
	var gap := chest.linear_velocity - struck.linear_velocity
	# Masa que hay detrás de cada parte, no solo la de la pieza.
	var push := (gap * 16.0).limit_length(SHOULDER_FORCE * delta)
	chest.apply_central_impulse(-push)
	struck.apply_central_impulse(push)


func _nearest(point: Vector3) -> RigidBody3D:
	var best: RigidBody3D
	var distance := INF
	for bone_name in HOLDS:
		var body := held.body_for(bone_name)
		if body == null:
			continue
		var from := body.global_position
		var near := Geometry3D.get_closest_point_to_segment(point, from, held.tip_of(bone_name))
		if near.distance_to(point) < distance:
			distance = near.distance_to(point)
			best = body
	return best
