extends "res://scripts/player/animation/strike_footwork.gd"
## Apoyos del puñetazo y referencia para alinear los nudillos con el contacto.

var contact := 0.0
var contact_height := 0.0
var hand := 0
var _lead := 1


func reset() -> void:
	super()
	contact = 0.0


func update(delta: float, strike: Strike, lead: int) -> void:
	contact = 0.0
	if not strike.is_busy() or strike.kind != Catalog.Kind.PUNCH:
		_release(delta)
		return
	if strike.sequence != _sequence:
		_lead = lead
		_capture(strike)

	var side := float(strike.side)
	var hook := Catalog.travel_sign(strike.cut) != 0
	var vertical := Catalog.vertical_sign(strike.cut)
	var up := vertical > 0
	var down := vertical < 0
	var front := strike.side == _lead
	var jab := front and strike.cut == Catalog.Cut.STRAIGHT
	var p := strike.progress()
	var preparing := strike.phase == Strike.Phase.WINDUP or strike.feint
	var arm := strike.windup_progress() if preparing else 1.0
	var active := strike.active_sweep() if strike.phase == Strike.Phase.ACTIVE else 1.0
	var recover := p if not preparing and strike.phase == Strike.Phase.RECOVER else 0.0
	if preparing:
		active = strike.preparation_sweep()
	else:
		hand = 1 if strike.side > 0 else 0
		contact_height = 0.94 if strike.tech.crouched else 1.44
		contact = smoothstep(0.0, 0.28, active) * (1.0 - smoothstep(0.0, 0.72, recover))

	# La cadera arranca antes del hombro. La mano de atrás recorre más
	# ángulo y el gancho transfiere el peso de un lado al otro.
	var turn := smoothstep(-0.26, 0.66 if hook else 0.60, active + arm - 1.0)
	var armed := smoothstep(0.0, 0.82, arm)
	var release := (1.0 - strike.feint_return()) * (1.0 - smoothstep(0.04, 0.90, recover))
	var windup_weight := armed * (1.0 - turn) * release
	var drive := turn * release
	var carry := (1.0 - armed) * release
	weight = windup_weight + drive
	var angle := 0.76 if hook else (0.33 if jab else 0.58)
	var wind := 0.27 if hook else (0.08 if jab else 0.18)
	yaw = side * (angle * drive - wind * windup_weight)
	var back := -side if jab else side
	var across := -side if hook else float(_lead)
	var dip := 0.095 if up else (0.015 if down else 0.042)
	var finish := -0.078 if down else (-0.005 if up else -0.025)
	var advance := 0.045 if hook else (0.065 if up else 0.078)
	if strike.cut == Catalog.Cut.THRUST:
		advance = 0.105
	hips = Vector3(back * 0.048, -dip, 0.028) * windup_weight
	hips += Vector3(across * (0.073 if hook else 0.045), finish, -advance) * drive
	if strike.tech.crouched:
		hips *= 0.28
		yaw *= 0.38
	_blend_from_previous(carry)
	step_foot = -1
	if strike.tech.crouched or strike.tech.aerial or strike.cut == Catalog.Cut.THRUST:
		return
	# El directo adelanta el pie de guardia y empuja con el de atrás.
	# En los ganchos el pie del puño pivota y el opuesto abre la base.
	var sign_push := side if hook or up else -float(_lead)
	var push := 1 if sign_push > 0.0 else 0
	step_foot = 1 - push
	pivot[push] += sign_push * (0.66 if hook else (0.16 if jab else 0.42)) * drive
	heel[push] += (0.46 if hook or not front else 0.32) * drive
	var land := smoothstep(0.12, 1.12, arm + active)
	var travel := land * (1.0 - smoothstep(0.22, 0.90, recover)) * (1.0 - strike.feint_return())
	var distance := 0.14 if jab else (0.11 if down else 0.055)
	var offset := Vector3(-sign_push * 0.095, 0.0, -0.045) if hook else Vector3(0.0, 0.0, -distance)
	feet[step_foot] += offset * travel
	feet[step_foot].y += (0.05 if jab or hook else 0.033) * sin(PI * travel)
