extends "res://scripts/player/animation/strike_footwork.gd"
## La pelvis inicia el giro, el pecho lo sigue y los brazos llevan el arma
## por el arco de contacto. Los ángulos se expresan en radianes.

const StaffFootwork = preload("res://scripts/player/melee/staff_footwork.gd")

var twist := 0.0
var lean := 0.0
var roll := 0.0
var wind := 0.0
var swing := 0.0
var elbow_lift := 0.0
var _from_elbow := 0.0


func reset() -> void:
	super()
	elbow_lift = 0.0


func update(delta: float, strike: Strike, step: StaffFootwork) -> void:
	if not strike.is_busy() or strike.kind not in [Catalog.Kind.BATON, Catalog.Kind.STAFF]:
		_release(delta)
		elbow_lift = move_toward(elbow_lift, 0.0, delta * 10.0)
		return
	if strike.sequence != _sequence:
		_from_elbow = elbow_lift
		_capture(strike)
	var long := strike.kind == Catalog.Kind.STAFF
	var side := float(strike.side)
	var travel := float(Catalog.travel_sign(strike.cut))
	var vertical := float(Catalog.vertical_sign(strike.cut))
	var preparing := strike.phase == Strike.Phase.WINDUP or strike.feint
	var recovery := strike.progress() if strike.phase == Strike.Phase.RECOVER and not strike.feint else 0.0
	var pull := strike.windup_progress() if preparing else 1.0
	var armed := smoothstep(0.0, 1.0, pull)
	var sweep := 1.0
	if preparing:
		sweep = strike.preparation_sweep()
	elif strike.phase == Strike.Phase.ACTIVE:
		sweep = strike.active_sweep()
	elif strike.planted_at >= 0.0:
		sweep = 1.0
	elif strike.rebound_from >= 0.0:
		# Al chocar, la cadera también frena en el punto del arco alcanzado.
		sweep = strike.rebound_sweep()
	var release := (1.0 - strike.feint_return()) * (1.0 - smoothstep(0.08, 0.94, recovery))
	if strike.planted_at >= 0.0:
		release = strike.planted_weight()
	weight = armed * release
	var drive := smoothstep(-0.22, 0.75, pull - 1.0 + sweep) * weight
	var windup_weight := weight - drive
	# El arco lateral ya acelera en active_sweep. Evitar acelerar dos veces el pecho.
	swing = lerpf(clampf(sweep, 0.0, 1.0), smoothstep(0.0, 0.86, sweep), 0.5) * weight
	wind = weight - swing
	var carry := (1.0 - armed) * release
	elbow_lift = _from_elbow * carry
	step_foot = -1
	hips = Vector3.ZERO
	if strike.is_rod_thrust():
		# La zancada y la elevación del talón las resuelve place_thrust.
		yaw = side * ((0.16 if long else 0.42) * drive - 0.24 * windup_weight)
		_blend_from_previous(carry)
		return

	if strike.tech.flip:
		# El cuerpo lo lleva la voltereta.
		weight = 0.0
		yaw = 0.0
		twist = 0.0
		lean = 0.0
		roll = 0.0
		wind = 0.0
		swing = 0.0
		return

	if strike.tech.plunge:
		_plunge(side, drive, 1.0 if strike.planted_at >= 0.0 else 0.0)
		_blend_from_previous(carry)
		return

	# En un revés el hombro del arma ya parte adelantado. A dos manos
	# el hombro de apoyo necesita espacio para guiar el extremo del arma.
	if travel != 0.0:
		var bias := side * (-0.10 if long else 0.23)
		twist = bias * weight + travel * ((0.68 if long else 0.56) * wind - 0.83 * swing)
		yaw = travel * ((0.37 if long else 0.24) * windup_weight - (0.62 if long else 0.49) * drive)
	else:
		twist = side * ((0.12 if long else 0.59) * swing - (0.42 if long else 0.21) * wind)
		yaw = side * ((0.21 if long else 0.36) * drive - 0.19 * windup_weight)
	lean = (0.005 - vertical * 0.12) * wind - (0.18 - vertical * 0.16) * swing
	roll = travel * (0.13 * swing - 0.08 * wind) - side * vertical * 0.055 * weight
	elbow_lift += (0.62 - 0.36 * vertical) * wind + (0.40 + 0.28 * vertical) * swing

	# Flexionar antes del ascendente y recibir el peso al terminar el descendente.
	var dip := 0.078 if vertical > 0.0 else (0.012 if vertical < 0.0 else 0.038)
	var finish := 0.074 if vertical < 0.0 else (0.006 if vertical > 0.0 else 0.032)
	var shift := float(step.step_side) * (drive - windup_weight)
	hips = Vector3(shift * (0.042 if long else 0.065), -dip * windup_weight - finish * drive, 0.0)
	if not long:
		hips += step.step_direction * (0.06 * drive - 0.027 * windup_weight)
	if strike.tech.crouched:
		yaw *= 0.36
		hips *= 0.25
	_blend_from_previous(carry)
	if step.step_side == 0:
		return

	step_foot = 1 if step.step_side > 0 else 0
	var push := 1 - step_foot
	pivot[push] += (-travel * 0.54 if travel != 0.0 else side * 0.19) * drive
	heel[push] += (0.49 if long else 0.38) * drive
	if long:
		# El paso físico ya traslada ambos tobillos. Abrir el pie que recibe
		# la carga mientras está en el aire y conservar el apoyo al aterrizar.
		pivot[step_foot] += -travel * 0.22 * drive
		return

	# Con la corta se sale de la base y se vuelve a ella sin mover la cápsula.
	var land := smoothstep(0.24, 1.32, pull + sweep)
	var reach := land * (1.0 - strike.feint_return()) * (1.0 - smoothstep(0.26, 0.94, recovery))
	var distance := 0.10 if vertical > 0.0 else 0.14
	feet[step_foot] += step.step_direction * (distance * reach)
	feet[step_foot].y += 0.055 * sin(PI * reach)
	pivot[step_foot] += -travel * 0.20 * reach


## Arqueado hacia atrás con el arma en alto; al soltarla el cuerpo se cierra sobre ella y
## cae en zancada, con la rodilla de atrás casi en el suelo.
func _plunge(side: float, drive: float, grounded: float) -> void:
	twist = 0.0
	roll = 0.0
	yaw = 0.0
	lean = 0.34 * wind - 0.46 * swing
	elbow_lift += 0.95 * wind + 0.35 * swing
	hips = Vector3(0.0, -0.30 * drive * grounded, -0.05 * drive)
	if grounded <= 0.0:
		return
	var front := 0 if side > 0.0 else 1
	step_foot = front
	feet[front] += Vector3(0.0, 0.0, -0.20) * weight
	feet[1 - front] += Vector3(0.0, 0.0, 0.24) * weight
	heel[1 - front] += 0.85 * weight
