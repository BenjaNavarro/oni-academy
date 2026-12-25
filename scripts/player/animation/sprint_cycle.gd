extends RefCounted
## Sprint compartido. Cada salto termina en el apoyo opuesto. La fase y la altura
## son visuales y no intervienen en la física ni en la ventana del bunny hop.
## Fase 0: contacto del pie izquierdo; 0,5: del derecho, igual que en la captura.

const CLIP := "runtime/sprint"
## [velocidad en m/s, ciclos por segundo]. Dos pasos por ciclo.
const CADENCE := [Vector2(5.0, 1.7), Vector2(9.0, 2.15), Vector2(12.0, 2.35)]
## Parte de la altura física que recorre el modelo en el vuelo del paso.
const LIFT := 0.30
## Al final del vuelo la pierna se extiende y el pie baja para recibir el peso.
const APPROACH_TIME := 0.12
## Fase máxima de recuperación de la pierna mientras se espera el próximo salto.
const RECOVERY_PHASE := 0.31
const BLEND := 0.16
const HEADING_MAX := 0.75
const HEADING_RESPONSE := 10.0
## Tiempo que tarda el cuerpo en bajar al suelo, o en volver a la altura del salto.
const LOWER_TIME := 0.12
## Con más separación del suelo que esto (m) ya no es un paso: es un salto largo.
const MAX_GAP := 0.4

var active := false
## Fase continua: la parte entera elige una de las zancadas del clip.
var phase := 0.0
## Giro de la pelvis hacia el desplazamiento en diagonal (rad).
var heading := 0.0
## La inclinación se aplica sobre el mismo ciclo y no cambia el pie de apoyo.
var lean := 0.0
var _lean_weight := 0.0
# De la pelvis al pecho, para lanzar el cuerpo entero en vez de doblar la cintura.
# El cuello compensa la inclinación y los brazos recuperan parte de su recorrido:
# los puños siguen subiendo y los codos quedan más atrás.
const LEAN_BONES := {
	"Hips": 0.34, "Spine": 0.34, "Spine1": 0.20, "Spine2": 0.12,
	"Neck": -0.56, "Head": -0.36, "LeftArm": -0.70, "RightArm": -0.70,
}
var _lean_bones: Dictionary[int, float] = {}
var _hips := -1
## Los muslos conservan su pose: la pelvis gira sobre ellos y la zancada no cambia.
var _thighs: Array[int] = []
## Cuánto baja el modelo respecto del cuerpo físico (m, en el mundo).
var lower := 0.0
## Referencia del terreno para la IK y la cámara, antes de conservar parte del vuelo.
var ground_drop := 0.0
var _from := 0.0
var _arrival := INF
var _gap := 0.0
var _lower_weight := 0.0
var _cycles := 1
var _duty: float
var _sweep: float


func setup(clip: Animation, rig: Skeleton3D) -> void:
	_cycles = clip.get_meta("cycles")
	_duty = clip.get_meta("duty")
	_sweep = clip.get_meta("sweep")
	_lean_bones.clear()
	for bone: String in LEAN_BONES:
		var index := rig.find_bone("mixamorig_" + bone)
		if index >= 0:
			_lean_bones[index] = LEAN_BONES[bone]
	_hips = rig.find_bone("mixamorig_Hips")
	_thighs.assign([rig.find_bone("mixamorig_LeftUpLeg"), rig.find_bone("mixamorig_RightUpLeg")])


func reset_pose() -> void:
	heading = 0.0
	_lean_weight = 0.0
	lean = 0.0


func update_lean(delta: float, superhuman: bool, angle: float, blend_time: float) -> void:
	var target := 1.0 if active and superhuman else 0.0
	_lean_weight = move_toward(_lean_weight, target, delta / blend_time)
	lean = angle * smoothstep(0.0, 1.0, _lean_weight)


## El eje lateral del jugador está en el espacio del esqueleto. Se aplica de
## padres a hijos. La pelvis gira sobre el centro de las caderas, no sobre su
## origen, para que los pies y la altura del cuerpo no cambien.
func apply_lean(rig: Skeleton3D, right: Vector3) -> void:
	var left_thigh := rig.get_bone_global_pose(_thighs[0])
	var right_thigh := rig.get_bone_global_pose(_thighs[1])
	var pivot := (left_thigh.origin + right_thigh.origin) * 0.5
	for index: int in _lean_bones:
		var pose := rig.get_bone_global_pose(index)
		var turn := Basis(right, -lean * _lean_bones[index])
		pose.basis = turn * pose.basis
		if index == _hips:
			pose.origin = pivot + turn * (pose.origin - pivot)
		rig.set_bone_global_pose(index, pose)
	rig.set_bone_global_pose(_thighs[0], left_thigh)
	rig.set_bone_global_pose(_thighs[1], right_thigh)


func begin(from_phase: float) -> void:
	active = true
	_arrival = INF
	phase = fposmod(from_phase, 1.0) + floorf(phase)


## El dibujo avanza desde aquí al ritmo que devuelve `advance` y llega a `phase` al
## terminar el paso de física.
func position(clip: Animation) -> float:
	return fposmod(_from / _cycles, 1.0) * clip.length


static func cadence(speed: float) -> float:
	for i in range(1, CADENCE.size()):
		if speed < CADENCE[i].x:
			var t := clampf(inverse_lerp(CADENCE[i - 1].x, CADENCE[i].x, speed), 0.0, 1.0)
			return lerpf(CADENCE[i - 1].y, CADENCE[i].y, t)
	return CADENCE[-1].y


## Ciclos por segundo en este punto de la zancada. Con el pie apoyado, el ritmo lo
## marca el suelo; el tiempo que sobra se va en el vuelo. Por eso, a más velocidad,
## el apoyo es más breve y la zancada más larga.
func rate(speed: float) -> float:
	var pace := cadence(speed)
	var stance := clampf(speed * _duty / _sweep, pace * 0.85, pace * 1.5)
	var flight := (0.5 - _duty) / (0.5 / pace - _duty / stance)
	var p := fposmod(phase, 0.5)
	return stance if p < _duty else flight


## El último tramo del vuelo recorre más fase por segundo. La punta queda
## libre hasta la llegada y la velocidad se acerca a la del próximo apoyo.
func _flight_weight(seconds: float) -> float:
	var t := minf(seconds, APPROACH_TIME)
	return seconds + t * (1.0 - 0.5 * t / APPROACH_TIME)


## Cada medio ciclo comienza con un contacto. Fijar el siguiente una sola
## vez al despegar evita cambiar de pie cuando se acelera en pleno salto.
func advance(delta: float, speed: float, grounded: bool, window: float, remaining: float) -> float:
	_from = phase
	if not grounded:
		if not is_finite(_arrival):
			_arrival = (floorf(phase * 2.0) + 1.0) * 0.5
		var progress := phase - (_arrival - 0.5)
		var fraction := _flight_weight(remaining) / _flight_weight(remaining + delta)
		var step := (_arrival - phase) * (1.0 - fraction)
		if progress < _duty and remaining > 0.0:
			# Terminar el empuje al ritmo del suelo aun si se pulsó muy temprano.
			step = maxf(step, rate(speed) * delta)
		phase = minf(phase + step, _arrival)
	elif is_finite(_arrival):
		phase = _arrival
		_arrival = INF
	else:
		# Mientras todavía se pueda encadenar, reservar la extensión de la
		# rodilla para el vuelo. Al cerrar la ventana vuelve la carrera libre.
		var pace := rate(speed)
		var progress := fposmod(phase, 0.5)
		if window > 0.0 and progress >= _duty:
			pace = minf(pace, maxf(0.0, RECOVERY_PHASE - progress) / maxf(window, delta))
		phase += pace * delta
	var rate_now := (phase - _from) / delta
	if not is_finite(_arrival):
		phase = fposmod(phase, _cycles)
	return rate_now


## Una vez por paso de física, también fuera del sprint, para soltar la pose sin saltos.
func settle(delta: float, local_velocity: Vector2, gap: float, max_gap: float) -> void:
	var goal := 0.0
	if active:
		goal = clampf(-atan2(local_velocity.x, -local_velocity.y), -HEADING_MAX, HEADING_MAX)
	heading = lerpf(heading, goal, 1.0 - exp(-HEADING_RESPONSE * delta))
	_lower_weight = move_toward(_lower_weight, 1.0 if active else 0.0, delta / LOWER_TIME)
	# Al salir de un borde el suelo desaparece de golpe: soltar la última altura poco a poco.
	if gap <= max_gap:
		_gap = gap
	ground_drop = _gap * smoothstep(0.0, 1.0, _lower_weight)
	lower = ground_drop * (1.0 - LIFT)


## Pierna que va delante al despegar: la contraria a la que empuja.
func leading_side() -> String:
	return "right" if fposmod(phase, 1.0) < 0.5 else "left"
