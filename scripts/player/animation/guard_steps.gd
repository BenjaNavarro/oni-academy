extends RefCounted
## Paso de arrastre sobre la base de guardia. Distancias en metros locales.
## Un pie abre y el otro empieza a seguirlo antes de que termine el paso.

const WALK_STRIDE := 0.36
const QUICK_STRIDE := 0.50
## Fracción del ciclo entre el inicio de ambos recorridos.
const WALK_DELAY := 0.24
const QUICK_DELAY := 0.19
## De lado un pie abre mientras el otro sostiene el peso, y luego se cierra la base.
const SIDE_STRIDE := 0.44
const QUICK_SIDE_STRIDE := 0.60
## Fracción del ciclo que cada pie pasa en el aire. El resto queda plantado.
const SIDE_SWING := 0.54
## Parte de la zancada que se reparte para que la base no se abra de más.
const SIDE_CENTER := 0.18
const SIDE_LIFT := 0.055
## Descenso de la cadera por metro de esquive.
const EVADE_DIP := 0.115
const HEEL_ANGLE := deg_to_rad(19.0)

var feet: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var hips := Vector3.ZERO
var heel := 0.0
var evading := false
var _first := 0
var _phase := 0.0
var _quick := 0.0
var _side := 0.0


func reset() -> void:
	evading = false
	_first = 0
	_quick = 0.0
	_side = 0.0
	_phase = 0.0
	feet.fill(Vector3.ZERO)
	hips = Vector3.ZERO
	heel = 0.0


func update(delta: float, motion: Vector3, lead: float, quick: bool, step_phase := 0.0, step_length := 0.0) -> void:
	evading = step_phase > 0.0
	var distance := motion.length()
	if distance <= 0.04 * delta:
		# Asentar el pie que aún estaba en el aire, incluso al topar con un muro.
		_first = 0
		_side = 0.0
		_quick = move_toward(_quick, 0.0, delta * 8.0)
		heel = move_toward(heel, 0.0, delta * 3.0)
		hips = hips.move_toward(Vector3.ZERO, delta * 0.45)
		for i in 2:
			feet[i] = feet[i].move_toward(Vector3.ZERO, delta * 1.3)
		return

	var direction := motion / distance
	# Al avanzar abre el pie adelantado y al retroceder el de atrás.
	var first := 1 if direction.z * lead < 0.0 else -1
	# En diagonal también abre el pie exterior para que no se crucen.
	if absf(direction.x) > 0.4:
		first = 1 if direction.x > 0.0 else -1
	if evading:
		_evade(delta, direction, first, step_phase, step_length)
		return
	if first != _first:
		_first = first
		_phase = 0.0

	_quick = move_toward(_quick, 1.0 if quick else 0.0, delta * 7.0)
	_side = move_toward(_side, smoothstep(0.35, 0.65, absf(direction.x)), delta * 6.0)
	var stride := lerpf(lerpf(WALK_STRIDE, QUICK_STRIDE, _quick), lerpf(SIDE_STRIDE, QUICK_SIDE_STRIDE, _quick), _side)
	var delay := lerpf(lerpf(WALK_DELAY, QUICK_DELAY, _quick), 1.0 - SIDE_SWING, _side)
	_phase = fposmod(_phase + distance / stride, 1.0)
	var swing := sin(TAU * _phase)
	var bounce := sin(PI * _phase)
	for i in 2:
		var opens := i * 2 - 1 == _first
		# Al avanzar o retroceder ambos pies se mueven en el tramo central y uno
		# se arrastra a ras del suelo. De lado los apoyos se alternan.
		var start := 0.0 if opens else delay
		var travel := smoothstep(start, start + 1.0 - delay, _phase)
		var offset := direction * stride * (travel - _phase)
		offset += direction * stride * SIDE_CENTER * _side * (-1.0 if opens else 1.0)
		var drag := 0.0
		if opens == (_phase < 0.5):
			drag = swing * swing * (0.030 if opens else 0.012) * (1.0 + 0.35 * _quick)
		var air := clampf((_phase - start) / (1.0 - delay), 0.0, 1.0)
		var step := pow(sin(PI * air), 2.0) * SIDE_LIFT * (1.0 if opens else 0.8) * (1.0 + 0.25 * _quick)
		offset.y = lerpf(drag, step, _side)
		# Acotar el cambio de objetivo al invertir el sentido o cambiar de hombro.
		feet[i] = feet[i].move_toward(offset, delta * 3.5)
	heel = HEEL_ANGLE * _quick * (0.76 + 0.24 * bounce * bounce)
	hips = Vector3(-0.012 * _first * swing, lerpf(0.008, 0.028, _quick) * bounce * bounce, 0.0)
	# De lado el peso pasa del pie de apoyo al que abre, y la cadera baja al separar los pies.
	var weight_shift := direction * (-0.022 * swing) + Vector3.DOWN * (lerpf(0.022, 0.035, _quick) * bounce * bounce)
	hips = hips.lerp(weight_shift, _side)


## Un solo paso. Abre el pie del lado de salida y el otro recupera la base.
## Restar la curva del cuerpo conserva el apoyo al despegar y al aterrizar.
func _evade(delta: float, direction: Vector3, first: int, phase: float, length: float) -> void:
	_first = 0
	var travel := smoothstep(0.0, 1.0, phase)
	var dip := sin(PI * phase)
	for i in 2:
		var opens := i * 2 - 1 == first
		var start := 0.0 if opens else 0.30
		var step := smoothstep(start, start + 0.70, phase)
		var offset := direction * length * (step - travel)
		# Como en el arrastre, el otro pie roza el suelo al cambiar el apoyo.
		if opens == (phase < 0.5):
			offset.y = pow(sin(TAU * phase), 2.0) * (0.075 if opens else 0.045)
		# Margen para que el pie siga la curva sin quedarse atrás en pasos largos.
		feet[i] = feet[i].move_toward(offset, delta * 8.0)
	# Un paso más largo flexiona más las piernas para que los pies alcancen el suelo.
	hips = direction * (0.035 * sin(TAU * phase)) + Vector3.DOWN * (EVADE_DIP * length * dip)
	heel = move_toward(heel, 0.0, delta * 4.0)
