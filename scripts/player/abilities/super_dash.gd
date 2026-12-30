extends RefCounted
## Súper dash: mantener F carga y soltarla lanza el cuerpo hacia donde mira la cámara, también
## en el aire. Cuanto más cargado, más lejos llega y más concentración gasta. Va en línea
## recta: aparta a quien pille y, si antes hay un muro, se estrella.

const Catalog = preload("res://scripts/player/abilities/ability_catalog.gd")
const Effects = preload("res://scripts/player/abilities/ability_effects.gd")

## Segundos hasta la carga completa.
const CHARGE_TIME := 0.7
const SPEED := 30.0
## Lo que recorre un toque (m).
const LEAST := 3.5
## Cuánto puede subir o bajar la mira (rad). Por debajo de `FLAT`, desde el suelo va a ras.
const STEEPEST := 0.75
const FLAT := 0.16
## Velocidad contra un muro (m/s) desde la que se estrella; por debajo, lo roza y sigue.
const CRASH := 10.0
## Con lo que sale del impulso (m/s): se ve la frenada.
const EXIT := 11.0
## Bajando no se clava a toda velocidad: parte de ella que cuenta al tocar el suelo.
const SOFT_LANDING := 0.45
## Nivel de Empuje con el que aparta a quien toca, aunque no lo tenga comprado.
const RAM_RANK := 3
## Cada cuánto deja un aro por el camino (s).
const TRAIL := 0.05

## Fuerza acumulada, 0..1, mientras se mantiene F.
var charge := 0.0
var charging := false
## En pleno impulso.
var active := false
var direction := Vector3.FORWARD
var _trail_left := 0.0


func begin() -> void:
	charging = true
	charge = 0.0


func build(delta: float) -> void:
	charge = minf(charge + delta / CHARGE_TIME, 1.0)


func cancel() -> void:
	charging = false
	charge = 0.0


static func reach(row: Dictionary, amount: float) -> float:
	return lerpf(LEAST, float(row.distance), amount)


static func price(row: Dictionary, amount: float) -> float:
	return lerpf(float(Catalog.COSTS[Catalog.SUPER_DASH]), float(row.cost), amount)


## Sale hacia `look`. Devuelve lo que dura el impulso (s).
func launch(body: CharacterBody3D, look: Vector3, row: Dictionary) -> float:
	var pitch := clampf(asin(clampf(look.y, -1.0, 1.0)), -STEEPEST, STEEPEST)
	if body.is_on_floor() and pitch < FLAT:
		pitch = 0.0
	var flat := look.slide(Vector3.UP).normalized()
	if flat == Vector3.ZERO:
		flat = -body.global_basis.z.normalized()
	direction = (flat * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
	var time := reach(row, charge) / SPEED
	cancel()
	active = true
	_trail_left = 0.0
	Effects.burst(body, direction)
	return time


## Velocidad de este paso, y la estela.
func advance(body: CharacterBody3D, delta: float) -> Vector3:
	if direction.y < 0.0 and body.is_on_floor():
		direction = direction.slide(Vector3.UP).normalized()
	_trail_left -= delta
	if _trail_left <= 0.0:
		_trail_left = TRAIL
		Effects.wake(body, direction)
	return direction * SPEED


## Termina el impulso: sigue con lo que le queda, que la marcha normal frena.
func finish() -> Vector3:
	active = false
	var out := direction * EXIT
	# Hacia arriba deja un resto de subida; hacia abajo no empuja contra el suelo.
	out.y = clampf(out.y, -4.0, 5.0)
	return out
