extends RefCounted
## Guardia de un personaje: bloqueo mantenido y desvío (parry) al pulsarlo.
## Con escudo cubre más arco y también los golpes desde arriba agachado, a cambio
## de una ventana de desvío más corta.
## Sin escena: el controlador le pasa las direcciones.

enum Result { HIT, BLOCKED, PARRIED }

## Tras pulsar la guardia, un golpe que llega en este tiempo se desvía.
const PARRY_WINDOW := 0.20
## Evita encadenar pulsaciones para tener un desvío permanente.
const PARRY_LOCKOUT := 0.60
## Cobertura frontal de la guardia, medida desde la dirección de la mirada.
const ARC_COS := -0.17
const SHIELD_ARC_COS := -0.42
const SHIELD_PARRY_WINDOW := 0.16

## El botón de guardia está pulsado.
var held := false
var low := false
## Protege con un escudo en vez de con los brazos.
var shield := false
## La guardia protege de verdad ahora (pulsada y el personaje puede actuar).
var active := false
var parry_left := 0.0
var lockout_left := 0.0
## Destello del último desvío (1 → 0), para la pose.
var parry_flash := 0.0


func press(can_parry: bool) -> void:
	held = true
	if can_parry and lockout_left <= 0.0:
		parry_left = SHIELD_PARRY_WINDOW if shield else PARRY_WINDOW
		lockout_left = PARRY_LOCKOUT


func release() -> void:
	active = false
	held = false
	parry_left = 0.0


## La guardia rota deja de proteger hasta pulsarla otra vez.
func break_guard() -> void:
	held = false
	active = false
	parry_left = 0.0


func tick(delta: float, allowed: bool) -> void:
	active = held and allowed
	parry_left = maxf(0.0, parry_left - delta)
	lockout_left = maxf(0.0, lockout_left - delta)
	parry_flash = maxf(0.0, parry_flash - delta * 4.0)


## `facing` y `toward_attacker` son horizontales y normalizados.
func covers(facing: Vector3, toward_attacker: Vector3) -> bool:
	return facing.dot(toward_attacker) >= (SHIELD_ARC_COS if shield else ARC_COS)


func resolve(facing: Vector3, toward_attacker: Vector3, low_attack := false, overhead := false) -> int:
	if not active or not covers(facing, toward_attacker):
		return Result.HIT
	if (low_attack and not low) or (overhead and low and not shield):
		return Result.HIT
	if parry_left > 0.0:
		parry_left = 0.0
		parry_flash = 1.0
		return Result.PARRIED
	return Result.BLOCKED
