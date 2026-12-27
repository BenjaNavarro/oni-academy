extends RefCounted
## Dirección del apoyo de los golpes con arma. Solo las largas y las estocadas
## aportan desplazamiento físico además del gesto de las piernas.

const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")
const Strike = preload("res://scripts/player/melee/melee_strike.gd")

## Metros para escala 1. La diagonal conserva la longitud de un solo paso.
const FORWARD := 0.24
const LATERAL := 0.20
const BACKWARD := 0.15
const THRUST := 0.30
const LIFT := 0.065
## Paso lateral que acompaña la vuelta entera.
const SPIN_STEP := 0.55
## El pie llega justo antes de terminar la extensión del brazo.
const PLANT := Strike.THRUST_REACH - 0.07

## Desplazamientos locales sobre la pose de guardia o el ciclo de marcha.
var feet: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var hips := Vector3.ZERO
var first_side := 0
## Durante la zancada los tobillos tienen destinos propios en vez de sumar
## un desplazamiento a un pie que el ciclo de carrera puede tener en el aire.
var stride_weight := 0.0
var stride_side := 0
var ankles: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var back_heel := 0.0
var _planted := false
var _rear_z := 0.0
var _run := 0.0
var _from_feet: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _from_hips := Vector3.ZERO
var step_direction := Vector3.ZERO
var step_side := 0
var _heading := Vector3.ZERO
var _distance := 0.0
var _advanced := 0.0


func begin(strike: Strike, move: Vector2) -> void:
	stop()
	step_side = 0
	step_direction = Vector3.ZERO
	# En el aire no hay dónde pisar.
	if strike.tech.crouched or strike.tech.aerial or strike.kind not in [Catalog.Kind.BATON, Catalog.Kind.STAFF]:
		return
	# Aunque el barrido neutro sale de un hombro, el paso sigue siendo frontal.
	var cut := Catalog.classify(move, false)
	var x := Catalog.travel_sign(cut)
	var z := Catalog.vertical_sign(cut)
	step_direction = Vector3.FORWARD if x == 0 and z == 0 else Vector3(x, 0, z).normalized()
	step_side = x if x != 0 else (-strike.side if z > 0 else strike.side)
	if strike.kind == Catalog.Kind.BATON and not strike.is_rod_thrust():
		return
	stride_side = 0
	_planted = false
	for i in 2:
		_from_feet[i] = feet[i]
	_from_hips = hips
	first_side = step_side
	_distance = LATERAL if x != 0 else FORWARD
	if z > 0:
		_distance = BACKWARD
	elif strike.cut == Catalog.Cut.THRUST:
		_distance = THRUST
	# Un golpe muy rápido acorta el paso para no convertirlo en un impulso.
	_distance = minf(_distance, float(strike.tech.active) * 1.2)
	if strike.tech.get("spin", false):
		_distance = SPIN_STEP


func stop() -> void:
	first_side = 0
	_heading = Vector3.ZERO
	_advanced = 0.0


## Devuelve solo la velocidad de este paso físico. Una pausa de impacto
## congela el arco y por tanto tampoco avanza el cuerpo.
func advance(strike: Strike, body: CharacterBody3D, delta: float, allowed: bool, walk_speed: float) -> Vector3:
	if delta <= 0.0:
		return Vector3.ZERO
	if first_side != 0 and (not allowed or not strike.is_busy() or strike.blocked or strike.rebound_from >= 0.0):
		stop()
	var preparing := strike.phase == Strike.Phase.WINDUP or strike.feint
	var thrust := first_side != 0 and strike.is_rod_thrust()
	if not thrust or preparing:
		stride_weight = move_toward(stride_weight, 0.0, delta * 9.0)
	if first_side == 0:
		if not hips.is_zero_approx() or not feet[0].is_zero_approx() or not feet[1].is_zero_approx():
			for i in 2:
				feet[i] = feet[i].move_toward(Vector3.ZERO, delta * 1.5)
			hips = hips.move_toward(Vector3.ZERO, delta * 0.6)
		return Vector3.ZERO

	var unit := body.global_basis.y.length()
	var speed := Vector2(body.velocity.x, body.velocity.z).length()
	# La marcha ya cubre parte del paso. Al correr se conserva su inercia.
	var weight := 1.0 - smoothstep(0.04, 1.0, speed / maxf(walk_speed, 0.1))
	var pose_weight := lerpf(0.20, 1.0, weight)
	var front := 0.0
	var rear := 0.0
	var travel := 0.0
	var load_leg := 0.0
	var carry := 0.0
	var direction := step_direction
	if preparing:
		# Descargar el primer pie, aún sin mover la cápsula. Un amague lo
		# vuelve a apoyar y deja libre la elección del siguiente paso.
		var preparation := smoothstep(0.32, 1.0, strike.windup_progress())
		carry = 1.0 - preparation
		load_leg = preparation * (1.0 - strike.feint_return())
		front = 0.0 if thrust else 0.14 * load_leg
	else:
		# Fijar el rumbo al despegar para que la cámara no arrastre el apoyo.
		var basis := body.global_basis.orthonormalized()
		if _heading.is_zero_approx():
			_heading = (basis * step_direction).slide(Vector3.UP).normalized()
		direction = basis.transposed() * _heading
		var p := strike.progress()
		if strike.phase == Strike.Phase.RECOVER:
			p = 1.0 + p * 1.6
		travel = smoothstep(0.0, 1.0, p)
		front = lerpf(0.14, 1.0, smoothstep(0.0, 0.48, p))
		rear = smoothstep(0.50, 1.30, p)
		load_leg = 1.0 - smoothstep(0.0, 0.48, p)

	# La carrera ya aporta distancia. Solo completar lo que falta si se
	# soltó W o si el personaje apenas empieza a avanzar.
	var amount := travel - _advanced
	_advanced = travel
	var motion := _heading * (amount * _distance * unit * weight / delta)
	if strike.tech.get("spin", false):
		# Los apoyos de la vuelta los pone spin_pose.
		feet.fill(Vector3.ZERO)
		hips = Vector3.ZERO
		return motion
	if thrust and not preparing:
		# La zancada se resuelve después de mover el cuerpo y resolver colisiones.
		_run = 1.0 - weight
		feet.fill(Vector3.ZERO)
		return motion

	# Restar el avance del cuerpo deja el pie que soporta el peso en el sitio.
	for i in 2:
		var first := (i * 2 - 1) == first_side
		var phase := front if first else rear
		var offset := direction * (_distance * (phase - travel))
		offset.y = sin(PI * phase) * LIFT * (1.0 if first else 0.72)
		feet[i] = _from_feet[i] * carry + offset * pose_weight
	var transfer := front - rear
	var shift := direction * (0.035 * transfer - 0.04 * load_leg) - Vector3.UP * 0.03 * transfer
	hips = _from_hips * carry + shift * pose_weight
	if thrust:
		hips += Vector3.DOWN * 0.035 * load_leg
	return motion


## Después de move_and_slide. Compensar el recorrido real de la cápsula
## bajo el apoyo trasero y, al aterrizar, bajo el delantero.
func place_thrust(strike: Strike, body: CharacterBody3D, delta: float, lead: int) -> void:
	if first_side == 0 or strike.feint or strike.phase == Strike.Phase.WINDUP:
		return
	var recovering := strike.phase == Strike.Phase.RECOVER
	var sweep := 1.0 if recovering else strike.active_sweep()
	var reach := smoothstep(strike.entry_sweep, PLANT, sweep)
	var release := smoothstep(0.0, 0.45, strike.progress()) if recovering else 0.0
	var motion := body.global_basis.inverse() * (body.get_position_delta() - body.get_platform_velocity() * delta)
	var advance_z := -motion.z
	if stride_side == 0:
		stride_side = lead
		first_side = lead
		_rear_z = lerpf(0.23, 0.08, _run)

	var front := 1 if stride_side > 0 else 0
	var rear := 1 - front
	stride_weight = smoothstep(strike.entry_sweep, PLANT - 0.10, sweep) * (1.0 - release)
	if not _planted:
		var start_z := lerpf(-0.23, -0.12, _run)
		var lift := sin(PI * reach) * lerpf(0.105, 0.075, _run)
		ankles[front] = Vector3(0.105 * stride_side, 0.09 + lift, lerpf(start_z, -0.44, reach))
		_planted = sweep >= PLANT
	else:
		ankles[front].z = minf(0.32, ankles[front].z + advance_z)
		ankles[front].y = 0.09 + 0.038 * sin(PI * release) * (1.0 - _run)
	_rear_z = clampf(_rear_z + advance_z, -0.23, 0.47)
	var follow := smoothstep(PLANT, 1.28, sweep + release)
	var rear_lift := lerpf(0.055 * sin(PI * follow), 0.14 * follow, _run)
	ankles[rear] = Vector3(-0.11 * stride_side, 0.09 + rear_lift, lerpf(_rear_z, 0.23, follow))
	back_heel = deg_to_rad(35.0) * reach * (1.0 - follow)
	var transfer := reach * (1.0 - release)
	hips = Vector3(0.025 * stride_side * transfer, -0.035 * (1.0 - release) - 0.075 * transfer, -0.055 * transfer)


## Quitar el paso después de move_and_slide sin recuperar la velocidad de
## marcha que se perdió contra una pared. Un choque corta el avance restante.
func gait_after_slide(body: CharacterBody3D, gait: Vector3) -> Vector3:
	gait.y = body.velocity.y
	if body.is_on_wall():
		var normal := body.get_wall_normal().slide(Vector3.UP).normalized()
		if gait.dot(normal) < 0.0:
			gait = gait.slide(normal)
		if _heading.dot(normal) < 0.0:
			stop()
	return gait
