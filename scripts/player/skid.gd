extends RefCounted
## Frenada después de un impulso: el cuerpo se echa atrás y derrapa hasta el paso que se
## pide. No decide cuándo empieza; ver player.gd.

## Frenado (m/s²) y lo que tarda en verse o quitarse la pose (s).
const BRAKE := 24.0
const BLEND := 0.09
## Más tiempo que esto (s) ya no es una frenada.
const LIMIT := 0.7

var active := false
## Peso de la pose, 0..1.
var amount := 0.0
var _time := 0.0


func start() -> void:
	active = true
	_time = 0.0


func stop() -> void:
	active = false


## Frena hasta `keep` m/s en la misma dirección.
func brake(velocity: Vector3, keep: float, delta: float) -> Vector3:
	var flat := Vector2(velocity.x, velocity.z)
	var speed := move_toward(flat.length(), keep, BRAKE * delta)
	flat = flat.normalized() * speed
	if speed <= keep + 0.01:
		stop()
	return Vector3(flat.x, velocity.y, flat.y)


## `held`: otro motivo para mantener la pose, como el golpe que se está frenando.
func tick(delta: float, held: bool) -> void:
	if active:
		_time += delta
		if _time > LIMIT:
			stop()
	amount = move_toward(amount, 1.0 if active or held else 0.0, delta / BLEND)
