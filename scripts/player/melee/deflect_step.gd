extends RefCounted
## Paso tras un desvío con A o D pulsada: rodea al atacante hacia ese lado, en arco y
## sin dejar de mirarlo, buscando su espalda. Player lo pide y aplica la velocidad.

## Duración del paso (s).
const TIME := 0.40
## Distancia al atacante durante el paso (m, a escala 1): dos cuerpos no se rozan.
const NEAR := 1.05
const FAR := 1.30
## Lo más que se rodea de una vez (rad).
const MAX_SWEEP := deg_to_rad(140.0)
## Giro máximo del cuerpo para seguir mirándolo (rad/s).
const TURN_RATE := 14.0

var active := false
var _target: Node3D
var _left := 0.0
## Ángulo que falta por recorrer alrededor del atacante, con signo.
var _sweep := 0.0
var _from := 0.0
var _to := 0.0


## `side` es el lado pulsado (+1 derecha, -1 izquierda) y `angle`, a cuántos radianes de su
## frente se quiere acabar.
func start(body: CharacterBody3D, attacker: Node3D, side: float, angle: float) -> void:
	var offset := _offset(body, attacker)
	var forward := (-attacker.global_basis.z).slide(Vector3.UP)
	if offset.is_zero_approx() or forward.is_zero_approx() or is_zero_approx(side):
		return
	var way := signf(side)
	# Su derecha queda a la izquierda de quien lo mira, así que el ángulo crece hacia `way`.
	var now := forward.normalized().signed_angle_to(offset.normalized(), Vector3.UP)
	_sweep = way * clampf((way * angle - now) * way, 0.0, MAX_SWEEP)
	if is_zero_approx(_sweep):
		return
	var unit := body.global_basis.y.length()
	_from = offset.length()
	_to = clampf(_from, NEAR * unit, FAR * unit)
	_target = attacker
	_left = TIME
	active = true


func cancel() -> void:
	active = false
	_target = null


## Velocidad horizontal de este paso de física, y gira el cuerpo hacia el atacante.
func advance(body: CharacterBody3D, delta: float) -> Vector3:
	if not is_instance_valid(_target) or delta <= 0.0:
		cancel()
		return Vector3.ZERO
	var before := smoothstep(0.0, 1.0, 1.0 - _left / TIME)
	_left = maxf(0.0, _left - delta)
	var after := smoothstep(0.0, 1.0, 1.0 - _left / TIME)
	var offset := _offset(body, _target)
	var radius := lerpf(_from, _to, after)
	var next := offset.normalized().rotated(Vector3.UP, _sweep * (after - before)) * radius
	var toward := -next
	var yaw := atan2(-toward.x, -toward.z)
	var turn := rotate_toward(body.rotation.y, yaw, TURN_RATE * delta) - body.rotation.y
	body.rotate_y(turn)
	if _left <= 0.0:
		cancel()
	return (next - offset) / delta


func _offset(body: Node3D, attacker: Node3D) -> Vector3:
	return (body.global_position - attacker.global_position).slide(Vector3.UP)
