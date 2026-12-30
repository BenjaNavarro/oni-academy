extends RefCounted
## Guardia de un personaje: bloqueo mantenido, parry al pulsarlo justo a tiempo y desvío al
## atacar mientras bloquea (la mecánica de Movie Duels 2).
## Con escudo cubre más arco y también los golpes desde arriba agachado, a cambio
## de una ventana de desvío más corta.
## Sin escena: el controlador le pasa las direcciones.

enum Result { HIT, BLOCKED, PARRIED }

## Tras pulsar la guardia, un golpe que llega en este tiempo es un parry.
const PARRY_WINDOW := 0.20
## Evita encadenar pulsaciones para tener un parry permanente.
const PARRY_LOCKOUT := 0.60
## Cobertura frontal de la guardia, medida desde la dirección de la mirada.
const ARC_COS := -0.17
const SHIELD_ARC_COS := -0.42
const SHIELD_PARRY_WINDOW := 0.16
## El desvío pide mirar al atacante: cubre 60° a cada lado.
const CLICK_ARC_COS := 0.5
## Lo que llega desde más de 120° de la mirada es por la espalda.
const BACK_COS := -0.5

## Un toque basta para el parry: la ventana sigue abierta al soltar el botón, y un
## parry logrado permite intentar el siguiente enseguida.
var fluid := true
## El botón de guardia está pulsado.
var held := false
var low := false
## Protege con un escudo en vez de con los brazos.
var shield := false
## La guardia protege de verdad ahora (pulsada y el personaje puede actuar).
var active := false
var parry_left := 0.0
## Lo que alarga la ventana la práctica (ver Cuerpo a cuerpo en stats_catalog.gd).
var practice := 1.0
var lockout_left := 0.0
## Desvío: atacar mientras se bloquea desvía lo que llegue en este tiempo. La espera tras
## fallar es aparte: levantar la guardia no gasta el intento del desvío.
var click_window := 0.15
var click_left := 0.0
var click_lockout := 0.0
## El último golpe parado así fue un desvío (con el clic de ataque), no un parry.
var clicked := false
## Destello del último parry y del último desvío (1 → 0), para la pose.
var parry_flash := 0.0
var deflect_flash := 0.0


func press(can_parry: bool) -> void:
	held = true
	if can_parry and lockout_left <= 0.0:
		parry_left = (SHIELD_PARRY_WINDOW if shield else PARRY_WINDOW) * practice
		lockout_left = PARRY_LOCKOUT


func release() -> void:
	held = false
	if fluid and parry_left > 0.0:
		return
	active = false
	parry_left = 0.0


## Se atacó mientras se bloqueaba: abre la ventana del desvío.
func open_click() -> void:
	if click_lockout <= 0.0:
		click_left = click_window
		click_lockout = PARRY_LOCKOUT


## La guardia rota deja de proteger hasta pulsarla otra vez.
func break_guard() -> void:
	held = false
	active = false
	parry_left = 0.0
	click_left = 0.0


func tick(delta: float, allowed: bool) -> void:
	parry_left = maxf(0.0, parry_left - delta)
	active = (held or (fluid and parry_left > 0.0)) and allowed
	lockout_left = maxf(0.0, lockout_left - delta)
	click_left = maxf(0.0, click_left - delta)
	click_lockout = maxf(0.0, click_lockout - delta)
	parry_flash = maxf(0.0, parry_flash - delta * 4.0)
	deflect_flash = maxf(0.0, deflect_flash - delta * 3.0)


static func is_behind(facing: Vector3, toward_attacker: Vector3) -> bool:
	return facing.dot(toward_attacker) <= BACK_COS


## `facing` y `toward_attacker` son horizontales y normalizados.
func covers(facing: Vector3, toward_attacker: Vector3) -> bool:
	return facing.dot(toward_attacker) >= (SHIELD_ARC_COS if shield else ARC_COS)


func resolve(facing: Vector3, toward_attacker: Vector3, low_attack := false, overhead := false) -> int:
	if (low_attack and not low) or (overhead and low and not shield):
		return Result.HIT
	clicked = false
	var guarding := active and covers(facing, toward_attacker)
	# El parry pesa más: si las dos ventanas están abiertas, cuenta él.
	if guarding and parry_left > 0.0:
		parry_left = 0.0
		if fluid:
			lockout_left = 0.0
		parry_flash = 1.0
		return Result.PARRIED
	if click_left > 0.0 and facing.dot(toward_attacker) >= CLICK_ARC_COS:
		clicked = true
		click_left = 0.0
		click_lockout = 0.0
		deflect_flash = 1.0
		return Result.PARRIED
	return Result.BLOCKED if guarding else Result.HIT
