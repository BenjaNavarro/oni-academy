extends RefCounted
## Sprint del bunny hop. Cada salto cubre dos pasos de carrera, y uno de ellos cae
## con el aterrizaje. La fase y la altura son visuales: no tocan la física del salto.
## Fase 0: contacto del pie izquierdo; 0,5: del derecho, igual que en la captura.

const CLIP := "runtime/sprint"
## [velocidad en m/s, ciclos por segundo]. Dos pasos por ciclo.
const CADENCE := [Vector2(5.0, 1.7), Vector2(9.0, 2.15), Vector2(12.0, 2.35)]
## Cuánto puede variar la cadencia para que un paso coincida con el aterrizaje.
const SYNC := 0.18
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
## Cuánto baja el modelo respecto del cuerpo físico (m, en el mundo).
var lower := 0.0
var _from := 0.0
var _gap := 0.0
var _lower_weight := 0.0
var _cycles := 1
var _duty := 0.22
var _sweep := 0.83


func setup(clip: Animation) -> void:
	_cycles = clip.get_meta("cycles")
	_duty = clip.get_meta("duty")
	_sweep = clip.get_meta("sweep")


func begin(from_phase: float) -> void:
	active = true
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


## `landing`: segundos hasta tocar el suelo, o INF.
func advance(delta: float, speed: float, landing: float) -> float:
	var now := rate(speed)
	if is_finite(landing) and landing > delta:
		var arrival := phase + cadence(speed) * landing
		var error := roundf(arrival * 2.0) * 0.5 - arrival
		now *= 1.0 + clampf(error / (cadence(speed) * landing), -SYNC, SYNC)
	_from = phase
	phase = fposmod(phase + now * delta, _cycles)
	return now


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
	lower = _gap * smoothstep(0.0, 1.0, _lower_weight)


## Pierna que va delante al despegar: la contraria a la que empuja.
func leading_side() -> String:
	return "right" if fposmod(phase, 1.0) < 0.5 else "left"
