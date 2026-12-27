extends RefCounted
## Cinemática inversa de hombro, codo y mano compartida entre objetos y armas.

## Al empuñar un arma, hasta este doblez de muñeca se respeta el agarre tal cual; desde
## GRIP_FULL la mano sigue del todo al antebrazo.
const GRIP_EASE := deg_to_rad(35.0)
const GRIP_FULL := deg_to_rad(75.0)
## El mango cruza la palma en diagonal: cuánto se inclinan los dedos hacia la punta o
## hacia el pomo.
const GRIP_LEAN := deg_to_rad(45.0)
const GRIP_COCK := deg_to_rad(30.0)
## Cuánto puede girar la palma desde «mirando hacia dentro» sin torcer el antebrazo.
const GRIP_TWIST := deg_to_rad(130.0)
## Cuánto se abre el codo hacia fuera y arriba (0..1) para que el antebrazo llegue de lado.
const GRIP_ELBOW := 0.85
const GRIP_STEPS := 6
## Velocidad máxima (rad/s) a la que la mano gira alrededor del mango, y a la que el
## ajuste entra o sale (1/s). Sin esto, al estirar el brazo saltaba de una solución a otra.
const GRIP_SPEED := 18.0
const GRIP_BLEND := 12.0


## Lo que recuerda una mano que empuña de un cuadro al siguiente.
class Grip:
	var weight := 0.0
	var turn := 0.0
	var lean := 0.0
	var delta := 0.0
	var fresh := true

	func ease(to_weight: float, to_turn: float, to_lean: float) -> void:
		var step := INF if fresh else GRIP_SPEED * delta
		weight = move_toward(weight, to_weight, INF if fresh else GRIP_BLEND * delta)
		turn = move_toward(turn, to_turn, step)
		lean = move_toward(lean, to_lean, step)
		fresh = false

static func solve(_rig: Skeleton3D, wrist: int, goal: Vector3, pole: Vector3, frame: Basis, finger_dir: Vector3, palm_dir: Vector3) -> void:
	if wrist < 0:
		return
	var elbow := _rig.get_bone_parent(wrist)
	var shoulder := _rig.get_bone_parent(elbow)
	var arm := _rig.get_bone_global_pose(shoulder)
	var forearm := _rig.get_bone_global_pose(elbow)
	var hand := _rig.get_bone_global_pose(wrist)
	var a := arm.origin.distance_to(forearm.origin)
	var b := forearm.origin.distance_to(hand.origin)
	var axis := arm.origin.direction_to(goal)
	if axis.is_zero_approx():
		return
	var d := clampf(arm.origin.distance_to(goal), absf(a - b) + 0.001, a + b - 0.001)
	var along := (a * a - b * b + d * d) / (2.0 * d)
	var bend := pole.slide(axis).normalized()
	var joint := arm.origin + axis * along + bend * sqrt(maxf(0.0, a * a - along * along))
	arm.basis = Basis(Quaternion(arm.origin.direction_to(forearm.origin), arm.origin.direction_to(joint))) * arm.basis
	_rig.set_bone_global_pose(shoulder, arm)
	forearm = _rig.get_bone_global_pose(elbow)
	hand = _rig.get_bone_global_pose(wrist)
	var desired := forearm.origin.direction_to(arm.origin + axis * d)
	forearm.basis = Basis(Quaternion(forearm.origin.direction_to(hand.origin), desired)) * forearm.basis
	_rig.set_bone_global_pose(elbow, forearm)
	hand = _rig.get_bone_global_pose(wrist)
	# En este rig +Y apunta a los dedos y +Z a la palma.
	var fingers := (frame * finger_dir).normalized()
	var palm := (frame * palm_dir).slide(fingers).normalized()
	hand.basis = Basis(fingers.cross(palm), fingers, palm).scaled(hand.basis.get_scale())
	_rig.set_bone_global_pose(wrist, hand)


## Como `solve`, para un mango que pasa por `pivot` y sigue hacia `blade`. La mano gira
## alrededor del mango, sin soltarlo ni mover el arma, hasta que la muñeca deja de quedar
## doblada contra el antebrazo. `body` son los ejes del personaje (x derecha, y arriba)
## en el espacio del rig, como todo lo demás; `side`, -1 izquierda y 1 derecha. `amount`
## atenúa el ajuste y `elbow` cuánto puede abrirse el codo (0 si el suelo lo manda). Con
## `memory`, el ajuste cambia poco a poco.
static func solve_grip(rig: Skeleton3D, wrist: int, goal: Vector3, pole: Vector3, frame: Basis, finger_dir: Vector3, palm_dir: Vector3,
		pivot: Vector3, blade: Vector3, body: Basis, side: float, amount := 1.0, elbow := GRIP_ELBOW, memory: Grip = null) -> void:
	if wrist < 0:
		return
	solve(rig, wrist, goal, pole, frame, finger_dir, palm_dir)
	var fingers := (frame * finger_dir).normalized()
	var palm := (frame * palm_dir).slide(fingers).normalized()
	# Si la muñeca no alcanza su sitio, girar la mano del todo: así no suelta el mango.
	var weight := maxf(smoothstep(GRIP_EASE, GRIP_FULL, _forearm(rig, wrist).angle_to(fingers)),
		smoothstep(0.93, 1.0, _stretch(rig, wrist, goal))) * amount
	var axis := blade.normalized()
	var from := fingers.slide(axis).normalized()
	var axes := body.orthonormalized()
	var outward := (axes.x * side + axes.y * 0.3).normalized()
	var turned := 0.0
	var leaned := 0.0
	if weight > 0.0:
		var opened := pole.normalized().slerp(outward, elbow * weight)
		# Giro que deja la palma hacia dentro y un poco abajo: el centro del rango natural.
		var relaxed := (-axes.x * side - axes.y * 0.3).slide(axis).normalized()
		var center := palm.slide(axis).signed_angle_to(relaxed, axis)
		# Al girar la mano la muñeca se desplaza y el antebrazo cambia. Con el brazo casi
		# estirado cambia mucho: acercarse a medias cada vez evita que oscile.
		solve(rig, wrist, goal, opened, frame, finger_dir, palm_dir)
		var along := _forearm(rig, wrist)
		for step in GRIP_STEPS:
			var across := along.slide(axis)
			var twist := wrapf(from.signed_angle_to(across, axis) - center, -PI, PI)
			# Lo que pida más allá del rango vuelve poco a poco al centro, sin saltos.
			if absf(twist) > GRIP_TWIST:
				twist = signf(twist) * GRIP_TWIST * (PI - absf(twist)) / (PI - GRIP_TWIST)
			# Con el antebrazo casi en línea con el mango no hay lado al que girar.
			twist *= smoothstep(0.15, 0.6, across.length())
			turned = wrapf(center + twist, -PI, PI) * weight
			leaned = clampf(asin(clampf(along.dot(axis), -1.0, 1.0)), -GRIP_COCK, GRIP_LEAN) * weight
			_turn_hand(rig, wrist, goal, opened, pivot, axis, from, fingers, palm, turned, leaned)
			along = (along + _forearm(rig, wrist)).normalized()
	if memory:
		memory.ease(weight, turned, leaned)
		weight = memory.weight
		turned = memory.turn
		leaned = memory.lean
	elif weight <= 0.0:
		return
	_turn_hand(rig, wrist, goal, pole.normalized().slerp(outward, elbow * weight), pivot, axis, from, fingers, palm, turned, leaned)


## Lleva la mano a su agarre girado `turned` alrededor del mango e inclinado `leaned`.
static func _turn_hand(rig: Skeleton3D, wrist: int, goal: Vector3, pole: Vector3, pivot: Vector3, axis: Vector3, from: Vector3,
		fingers: Vector3, palm: Vector3, turned: float, leaned: float) -> void:
	var around := Basis(axis, turned)
	var turn := Basis((around * from).cross(axis).normalized(), leaned) * around
	solve(rig, wrist, pivot + turn * (goal - pivot), pole, Basis.IDENTITY, turn * fingers, turn * palm)


## Distancia del hombro a `goal` respecto del largo del brazo.
static func _stretch(rig: Skeleton3D, wrist: int, goal: Vector3) -> float:
	var elbow := rig.get_bone_parent(wrist)
	var shoulder := rig.get_bone_global_pose(rig.get_bone_parent(elbow)).origin
	var joint := rig.get_bone_global_pose(elbow).origin
	var length := shoulder.distance_to(joint) + joint.distance_to(rig.get_bone_global_pose(wrist).origin)
	return shoulder.distance_to(goal) / maxf(length, 0.0001)


static func _forearm(rig: Skeleton3D, wrist: int) -> Vector3:
	return rig.get_bone_global_pose(rig.get_bone_parent(wrist)).origin.direction_to(rig.get_bone_global_pose(wrist).origin)
