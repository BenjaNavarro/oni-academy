extends RefCounted
## Adaptar la distancia entre pisadas a la velocidad del cuerpo sin cambiar
## la cadencia de la captura ni volver a bajar la cadera en cada apoyo.
## Al detenerse, los pies se quedan donde pisaron y pasan al reposo de a un paso.

const MotionMatching = preload("res://scripts/player/animation/motion_matching.gd")
## Velocidad (m/s) bajo la cual una frenada deja de dar zancadas.
const SETTLE_SPEED := 0.6
## Espera con el cuerpo quieto, para que la mezcla al reposo termine antes de pisar.
const SETTLE_DELAY := 0.13
const STEP_TIME := 0.18
const STEP_LIFT := 0.05
## Diferencia (m) con el reposo que todavía no merece un paso.
const STEP_MIN := 0.04
## Altura extra (m) del pie que se traslada deprisa.
const CLEARANCE := 0.045

var lower := 0.0
var weight := 0.0
var _travel := Vector3.ZERO
var _plant := -1
var _anchor := Vector3.ZERO
var _offset: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
# Tobillos entregados en el cuadro anterior, válidos si hubo zancada o asentado.
var _last: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _walked := false
var _was_walking := false
var _clear: Array[float] = [0.0, 0.0]
var _settling := false
var _done: Array[bool] = [false, false]
var _step := -1
var _step_time := 0.0
var _from := Vector3.ZERO
var _rest_time := 0.0
# Resto del asentado interrumpido, que se devuelve sin saltos.
var _carry: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]

func reset() -> void:
	_stop_stride()
	_walked = false
	_settling = false
	_carry[0] = Vector3.ZERO
	_carry[1] = Vector3.ZERO

func _stop_stride() -> void:
	_plant = -1
	_offset[0] = Vector3.ZERO
	_offset[1] = Vector3.ZERO
	weight = 0.0
	lower = 0.0
	_clear[0] = 0.0
	_clear[1] = 0.0
	_travel = Vector3.ZERO

## Modifica `ankles` (mundo): zancada en marcha, asentado al frenar.
func update(body: CharacterBody3D, rig: Skeleton3D, toes: Array[int],
		ankles: Array[Vector3], motion: MotionMatching, hips: int, delta: float) -> void:
	var speed := body.velocity.slide(Vector3.UP).length() / body.global_basis.y.length()
	if motion.stopping and speed < SETTLE_SPEED and (_walked or _settling):
		_settle(body, ankles, speed, delta)
		return
	var interrupted := _unfinished()
	_settling = false
	_was_walking = _walked
	_walked = motion.take != "ID" and motion.cadence > 0.0 and not -1 in toes
	if _walked:
		_align(body, rig, toes, ankles, motion, hips, delta)
	else:
		_stop_stride()
	_return_carry(ankles, interrupted, delta)
	_last[0] = ankles[0]
	_last[1] = ankles[1]

## Otra pose toma las piernas (golpe, guardia): soltar los pies sin teletransportarlos.
func release(ankles: Array[Vector3], delta: float) -> void:
	var interrupted := _unfinished()
	_settling = false
	_walked = false
	_stop_stride()
	_return_carry(ankles, interrupted, delta)
	_last[0] = ankles[0]
	_last[1] = ankles[1]

func _unfinished() -> bool:
	return _settling and not (_done[0] and _done[1])

func _return_carry(ankles: Array[Vector3], interrupted: bool, delta: float) -> void:
	for i in 2:
		if interrupted:
			_carry[i] = _last[i] - ankles[i]
		else:
			_carry[i] *= exp(-15.0 * delta)
		ankles[i] += _carry[i]

func _settle(body: CharacterBody3D, ankles: Array[Vector3], speed: float, delta: float) -> void:
	var scale := body.global_basis.y.length()
	if _last[0].distance_to(ankles[0]) > scale or _last[1].distance_to(ankles[1]) > scale:
		reset()
		return
	if not _settling:
		_settling = true
		_done = [false, false]
		_step = -1
		_rest_time = 0.0
		_carry[0] = Vector3.ZERO
		_carry[1] = Vector3.ZERO
	_rest_time = _rest_time + delta if speed < 0.05 else 0.0
	# La corrección de zancada se apaga sin golpe de cadera ni de rodilla.
	var k := exp(-10.0 * delta)
	weight *= k
	lower *= k
	_plant = -1
	_offset[0] = Vector3.ZERO
	_offset[1] = Vector3.ZERO
	_travel = Vector3.ZERO
	var drift := body.get_platform_velocity() * delta
	if _step < 0:
		# Primero el pie que quedó en el aire. Los apoyados esperan al cuerpo.
		var best := 0.0
		for i in 2:
			if _done[i]:
				continue
			var raised := _last[i].y - ankles[i].y > STEP_MIN * scale
			if not raised and _rest_time < SETTLE_DELAY:
				continue
			var distance := (_last[i] - ankles[i]).length()
			var score := distance + (10.0 if raised else 0.0)
			if distance <= STEP_MIN * scale:
				_done[i] = true
				_carry[i] = _last[i] - ankles[i]
			elif score > best:
				best = score
				_step = i
				_step_time = 0.0
				_from = _last[i]
	for i in 2:
		if _done[i]:
			# Alcanzar sin salto lo poco que falte.
			_carry[i] *= exp(-15.0 * delta)
			ankles[i] += _carry[i]
		elif i == _step:
			_step_time = minf(_step_time + delta / STEP_TIME, 1.0)
			_from += drift
			var t := smoothstep(0.0, 1.0, _step_time)
			var span := (ankles[i] - _from).slide(Vector3.UP).length()
			var lift := STEP_LIFT * scale * clampf(span / (0.12 * scale), 0.0, 1.0)
			var point := _from.lerp(ankles[i], t)
			point.y += lift * sin(PI * t)
			if _step_time >= 1.0:
				_done[i] = true
				_step = -1
			ankles[i] = point
		else:
			var held := _last[i] + drift
			# Sin apoyo debajo no se queda flotando.
			held.y = move_toward(held.y, ankles[i].y, 0.8 * scale * delta)
			ankles[i] = held
		_last[i] = ankles[i]

func _align(body: CharacterBody3D, rig: Skeleton3D, toes: Array[int],
		ankles: Array[Vector3], motion: MotionMatching, hips: int, delta: float) -> void:
	var phase := motion.phase
	var cadence := motion.cadence
	var stopping := motion.stopping
	var scale := body.global_basis.y.length()
	var v := body.velocity.slide(Vector3.UP)
	var speed := v.length() / scale
	var running := smoothstep(1.9, 3.5, speed) if motion.crouched else smoothstep(2.6, 4.5, speed)
	var k := 1.0 - exp(-18.0 * delta)
	var goal := smoothstep(0.2, 1.6, speed)
	# Al frenar, el pie apoyado conserva su ancla hasta que toma el relevo el asentado.
	weight = lerpf(weight, maxf(goal, weight) if stopping else goal, k)
	_travel = _travel.lerp((v / cadence).limit_length(2.75 * scale), k)
	var dir := _travel.normalized()
	var right := body.global_basis.x.normalized()
	var lateral := absf(dir.dot(right))
	var slope := body.get_floor_normal().slide(Vector3.UP)
	var steepness := smoothstep(0.1, 0.5, slope.length())
	slope = slope.normalized()
	var duty := lerpf(0.45, 0.26, running) - 0.06 * lateral
	var support := 0 if phase < 0.5 else 1
	if absf(fposmod(phase, 0.5) - 0.25) > 0.25 - 0.092 * running:
		support = -1
	# Casi parado no hay paso nuevo: al invertir la marcha el cuerpo pasa por
	# velocidad cero sobre el mismo pie.
	if speed < 0.5:
		support = _plant
	for i in 2:
		var side := float(2 * i - 1)
		var toe := rig.to_global(rig.get_bone_global_pose(toes[i]).origin)
		var ball := toe - ankles[i]
		# Escalonar los apoyos para que el pie de cruce pase por delante.
		var stagger := 0.16 * dir.dot(right) * lateral
		var center := body.to_global(Vector3((0.09 + 0.03 * lateral) * side, 0.0, 0.025 - stagger * side))
		# El pie avanza suavemente en vuelo y retrocede a velocidad constante
		# durante el apoyo, compensando el avance del cuerpo.
		var t := fposmod(phase - 0.5 * i - 0.25 + duty * 0.5, 1.0)
		var swing := clampf((t - duty) / (1.0 - duty), 0.0, 1.0)
		var arc := sin(PI * swing)
		var stride := _travel * (0.5 * duty - t + smoothstep(0.0, 1.0, swing))
		var raw := (ankles[i] - center).slide(Vector3.UP)
		var step := stride.lerp(raw, 0.3 * arc * arc)
		# Conservar parte del desplazamiento transversal de la toma.
		if not dir.is_zero_approx():
			step += raw.slide(dir) * 0.16
		# Anclar el metatarso durante el apoyo. Devolver la corrección
		# progresivamente al despegar, incluso en un cambio de toma.
		step = step.limit_length((0.405 + 0.047 * running) * scale)
		# El ancla se mide sobre la posición final: vale lo mismo aunque la
		# corrección de zancada todavía esté entrando o saliendo.
		var shift := (step - raw) * weight
		var point := toe + shift
		if support == i:
			if _plant != i:
				_anchor = point + _offset[i]
			else:
				_anchor += body.get_platform_velocity() * delta
			_offset[i] = (_anchor - point).slide(Vector3.UP).limit_length(0.42 * scale)
		else:
			_offset[i] *= exp(-24.0 * delta * smoothstep(0.0, 0.3, swing))
		var reach := (0.455 + 0.05 * running) * scale
		reach = lerpf(maxf(reach, raw.length()), reach, weight)
		step = (raw + shift + _offset[i]).limit_length(reach)
		step -= slope * (0.40 * step.dot(slope) + 0.16 * scale) * steepness * weight
		var height := (ankles[i].y - body.global_position.y) / scale
		var ground := maxf(0.084, 0.010 - ball.y / scale)
		var lift := maxf(0.0, height - ground)
		var rise := (0.055 + 0.075 * running if motion.crouched else 0.090 + 0.080 * running) * arc * arc
		ankles[i] += step - raw
		ankles[i].y = lerpf(ankles[i].y, body.global_position.y + (ground + rise * 0.68 + lift * arc * 0.7) * scale, weight)
		# Un pie que se traslada va por el aire, también si cambia de destino
		# cuando ya iba a pisar.
		var pace := (ankles[i] - _last[i] - body.get_platform_velocity() * delta).slide(Vector3.UP).length() / (scale * maxf(delta, 0.001))
		var need := 0.0 if support == i or not _was_walking else CLEARANCE * smoothstep(0.6, 3.0, pace)
		_clear[i] = lerpf(_clear[i], need, k)
		var up := (ankles[i].y - body.global_position.y) / scale - ground
		ankles[i].y += _clear[i] * (1.0 - smoothstep(0.0, 2.0 * CLEARANCE, up)) * scale
	_plant = support
	# La captura agachada ya tiene la altura y la flexión de rodilla ajustadas.
	if motion.crouched:
		lower = 0.0
		return
	# La toma conserva su oscilación vertical en un margen de pocos cm.
	var hip_y := body.to_local(rig.to_global(rig.get_bone_global_pose(hips).origin)).y
	var target := 0.956 - 0.042 * lateral - 0.006 * running
	var sway := clampf((hip_y - 1.0) * (0.7 - 0.35 * lateral), -0.03, 0.03)
	lower = (hip_y - target - sway) * scale * weight * smoothstep(0.76, 0.9, hip_y)
