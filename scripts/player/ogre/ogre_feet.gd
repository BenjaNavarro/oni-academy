extends RefCounted
## Las pisadas del ogro. Cada pie se queda clavado donde pisó hasta que le toca dar el paso: así
## no patina, y al girar sobre sí mismo tiene que recolocar los pies uno a uno.
## Medidas en metros a escala 1. `at` está en el mundo; lo demás, en ejes del personaje.

## Media zancada andando despacio y a la carrera, y la mayor de lado, para no cruzar las piernas.
const STRIDE_WALK := 0.32
const STRIDE_RUN := 0.50
const STRIDE_SIDE := 0.24
## Parte del ciclo que pasa cada pie en el suelo. Por debajo de la mitad, hay un instante en el aire.
const DUTY_WALK := 0.66
const DUTY_RUN := 0.47
## Velocidades (m/s a escala 1) entre las que pasa de andar a cargar.
const WALK_SPEED := 1.5
const RUN_SPEED := 2.5
## Quieto, cuánto se aparta un pie de su sitio (m, rad) antes de recolocarlo, y lo que tarda (s).
const DRIFT := 0.11
const TWIST := 0.40
const SHUFFLE := 0.40
## Lo más deprisa que un pie en el aire cambia de destino (m/s), si el cuerpo cambia de rumbo.
const SWERVE := 4.0
## Un pie más lejos que esto ya no llega: da el paso aunque no le toque.
const TETHER := 0.72


class Foot:
	var at := Vector3.ZERO
	var yaw := 0.0
	## Altura del pie y cabeceo: positivo, de puntillas; negativo, sobre el talón.
	var lift := 0.0
	var pitch := 0.0
	var swinging := false
	var _from := Vector3.ZERO
	var _goal := Vector3.INF
	var _from_yaw := 0.0
	var _from_lift := 0.0
	var _from_pitch := 0.0
	var time := 0.0
	var duration := 1.0
	var height := 0.1
	## Va a su sitio y no a la zancada que toque: es un paso de un golpe.
	var placed := false

	func raise(seconds: float, how_high: float, on_purpose := false) -> void:
		_from = at
		_goal = Vector3.INF
		_from_yaw = yaw
		_from_lift = lift
		_from_pitch = pitch
		time = 0.0
		duration = seconds
		height = how_high
		placed = on_purpose
		swinging = true

	## Devuelve si acaba de pisar.
	func swing(delta: float, goal: Vector3, goal_yaw: float, swerve: float) -> bool:
		time += delta
		_goal = _goal.move_toward(goal, swerve * delta) if _goal.is_finite() else goal
		var t := clampf(time / duration, 0.0, 1.0)
		at = _from.lerp(_goal, smoothstep(0.0, 0.94, t))
		yaw = lerp_angle(_from_yaw, goal_yaw, smoothstep(0.0, 0.9, t))
		# Sube sin prisa y cae a plomo.
		lift = lerpf(_from_lift, 0.0, smoothstep(0.0, 0.8, t)) + height * sin(PI * pow(t, 1.45))
		pitch = lerpf(_from_pitch, 0.0, smoothstep(0.0, 0.5, t)) - minf(height, 0.14) * 2.0 * sin(PI * t * t)
		if t >= 1.0:
			swinging = false
			lift = 0.0
			pitch = 0.0
			return true
		return false


var feet: Array[Foot] = [Foot.new(), Foot.new()]
## Sitio de cada pie bajo el cuerpo (x, z) y hacia dónde apunta (rad, + hacia fuera).
var home: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var splay := 0.24
## Lo que ha caído al suelo en este cuadro: 0 nada, 1 una zancada a la carrera.
var stomp := 0.0
## 0 quieto o andando, 1 a la carrera.
var charge := 0.0
var _last := 1
var _since := INF
var _rested := 0.0
var _airborne := 0.0
var _heading := 0.0
var _fresh := true


func reset() -> void:
	_fresh = true


## `tuck`: dónde encoge los pies en el aire, en ejes del personaje.
func update(delta: float, body: CharacterBody3D, tuck: Array[Vector3]) -> void:
	stomp = 0.0
	var unit := body.global_basis.y.length()
	var axes := body.global_basis.orthonormalized()
	var facing := body.global_rotation.y
	var spin := 0.0 if _fresh or delta <= 0.0 else wrapf(facing - _heading, -PI, PI) / delta
	_heading = facing
	var grounded := body.is_on_floor()
	var carried := body.get_platform_velocity() if grounded else Vector3.ZERO
	var speed3 := (body.get_real_velocity() - carried).slide(Vector3.UP)
	var speed := speed3.length() / unit
	charge = smoothstep(WALK_SPEED, RUN_SPEED, speed)
	for i in 2:
		var foot := feet[i]
		if _fresh or foot.at.distance_to(body.global_position) > 2.2 * unit:
			foot.at = body.to_global(home[i])
			foot.yaw = facing + _outward(i)
			foot.swinging = false
			foot.lift = 0.0
			foot.pitch = 0.0
		foot.at += carried * delta
		foot._from += carried * delta
		foot._goal += carried * delta
	_fresh = false

	if not grounded:
		_airborne += delta
		for i in 2:
			_dangle(feet[i], i, delta, body, tuck[i], facing)
		_since = INF
		return
	if _airborne > 0.0:
		# Los dos pies caen a la vez donde estén.
		_airborne = 0.0
		for foot in feet:
			foot.swinging = false
	_since += delta
	var moving := speed > 0.25
	_rested = 0.0 if moving else _rested + delta

	var way := axes.inverse() * speed3.normalized() if moving else Vector3.ZERO
	var stride := lerpf(lerpf(STRIDE_WALK, STRIDE_RUN, smoothstep(0.5, RUN_SPEED, speed)), STRIDE_SIDE, absf(way.x))
	var stance := minf(2.0 * stride / maxf(speed, 0.3), 0.75)
	var cycle := stance / lerpf(DUTY_WALK, DUTY_RUN, charge)
	var airtime := cycle - stance
	for i in 2:
		var foot := feet[i]
		if foot.swinging:
			var left := maxf(0.0, foot.duration - foot.time)
			var goal := body.global_position + axes.rotated(Vector3.UP, spin * minf(left, 0.3)) * home[i] * unit + speed3 * left
			if moving and not foot.placed:
				goal += speed3 * stance * 0.5
				# De lado, un pie pasa por delante del otro.
				goal -= axes.z * absf(way.x) * (0.09 if i == 1 else -0.09) * unit
			if foot.swing(delta, goal, facing + _outward(i) + spin * minf(left, 0.3), SWERVE * unit):
				stomp = maxf(stomp, lerpf(0.4, 1.0, charge) if moving else 0.22)
		else:
			# Se asienta plano, y al quedarse atrás despega el talón.
			foot.lift = move_toward(foot.lift, 0.0, delta * 3.0)
			var local := body.to_local(foot.at) - home[i]
			var behind := -local.dot(way) if moving else 0.0
			foot.pitch = move_toward(foot.pitch, 0.85 * smoothstep(0.10, 0.48, behind) * maxf(0.0, -way.z), delta * 7.0)

	if moving:
		var next := 1 - _last
		if _since > cycle:
			# Al arrancar sale el pie más atrasado; de lado, el que abre el paso.
			next = 0 if _lag(0, body, way) > _lag(1, body, way) else 1
		if _since >= cycle * 0.5 and not feet[next].swinging:
			_lift(next, airtime, lerpf(0.10, 0.17, charge) * lerpf(1.0, 0.7, absf(way.x)))
	elif not (feet[0].swinging or feet[1].swinging) and _since > SHUFFLE + 0.05:
		var worst := -1
		var most := 1.0
		for i in 2:
			var drift := (feet[i].at - body.to_global(home[i])).slide(Vector3.UP).length() / unit
			var twist := absf(wrapf(feet[i].yaw - facing - _outward(i), -PI, PI))
			var need := maxf(drift / (DRIFT if _rested < 0.3 else 0.05), twist / (TWIST if absf(spin) > 0.05 else 0.12))
			if need > most:
				most = need
				worst = i
		if worst >= 0:
			_lift(worst, SHUFFLE, 0.085)
	for i in 2:
		if not feet[i].swinging and (feet[i].at - body.to_global(home[i])).slide(Vector3.UP).length() > TETHER * unit:
			_lift(i, minf(airtime, 0.25), 0.08)


## Un paso de un golpe: el pie va a su sitio, que el golpe acaba de mover.
func place(i: int, seconds: float, how_high: float) -> void:
	feet[i].raise(seconds, how_high, true)
	_last = i
	_since = 0.0


func _lift(i: int, seconds: float, how_high: float) -> void:
	feet[i].raise(maxf(seconds, 0.12), how_high)
	_last = i
	_since = 0.0


func _outward(i: int) -> float:
	return splay if i == 0 else -splay


func _lag(i: int, body: CharacterBody3D, way: Vector3) -> float:
	var local := body.to_local(feet[i].at) - home[i]
	return -local.dot(way) + home[i].dot(way) * absf(way.x)


func _dangle(foot: Foot, i: int, delta: float, body: CharacterBody3D, tuck: Vector3, facing: float) -> void:
	foot.swinging = false
	var pull := 1.0 - exp(-9.0 * delta)
	# Acompaña al cuerpo y se va encogiendo.
	var local := body.to_local(foot.at)
	var goal := Vector3(tuck.x, 0.0, tuck.z)
	local = (local + body.global_basis.inverse() * body.velocity * delta).lerp(goal, pull)
	local.y = 0.0
	foot.at = body.to_global(local)
	foot.yaw = lerp_angle(foot.yaw, facing + _outward(i), pull)
	foot.lift = lerpf(foot.lift, tuck.y, pull)
	foot.pitch = lerpf(foot.pitch, 0.45, pull)
