extends RefCounted
## El ogro: una mole lenta, sobre todo al girarse, que pega como tres. Solo datos.
##
## No lleva armas, armadura ni poderes, y no esquiva, rueda ni se cubre. A cambio, los golpes
## sueltos no lo interrumpen. Se le gana la espalda, se le rompe la postura o se lo cansa.

## Tamaño respecto de una persona. Los golpes y las poses se estiran con él.
const SIZE := 1.45
## Fracción de la marcha y de la carrera de una persona, y de lo que salta.
const WALK := 0.95
const RUN := 0.74
const JUMP := 0.75
## Lo más deprisa que gira sobre sí mismo (rad/s): quieto o andando, y a medio golpe.
const TURN := 1.5
const TURN_STRIKING := 0.7
## Con los cañones girando.
const TURN_FIRING := 0.95

## Multiplican lo de una persona.
const VITALITY := 2.8
const POSTURE := 2.4
const BALANCE := 2.6
const STAMINA := 1.4

## Salto alto: segundos de más con el salto cargado hasta el tope, los m/s que suma y la
## estamina que cuesta. Llega a unos 5 m.
const LEAP_TIME := 0.6
const LEAP_BOOST := 5.4
const LEAP_STAMINA := 20.0
## Aguanta caídas más rápidas que una persona: las de su propio salto no le hacen nada.
const FALL := 1.4
## Un bot salta sobre quien tiene a estas distancias (m), y descansa entre saltos (s).
const LEAP_RANGE := Vector2(4.5, 8.5)
const LEAP_REST := Vector2(8.0, 14.0)

## Con todos contra él, la vida y la postura crecen con cada uno, y más si le disparan:
## con cinco a la vez, a golpes, es 1,4 veces la de arriba.
const GRIT_BASE := -0.1
const GRIT_PER_FOE := 0.3
const GRIT_MIN := 0.6
const GRIT_GUNS := 1.8
## Sin progresión, los demás parten con toda su fuerza y sus poderes.
const GRIT_FULL := 1.5
## A cambio, él tiene desde el principio estos niveles (0 a 100).
const FULL_LEVELS := {&"fuerza": 80.0, &"atleticismo": 70.0, &"agilidad": 50.0}

## Parte del aturdimiento y del empuje de un golpe que le llega.
const POISE := 0.3
## Los golpes que quitan al menos esta postura sí le cortan el suyo.
const FLINCH_POSTURE := 45.0
## Lo que se le queda parado tras un desvío, respecto de una persona: es cuando se le entra.
const PARRY_STAGGER := 1.5

## Onda del mazazo: hasta dónde llega (m, escala 1), qué empuja y cuánto desequilibra. Solo
## a quien pisa el suelo: saltarla es la salida.
const QUAKE_RADIUS := 1.6
const QUAKE_PUSH := 3.2
const QUAKE_BALANCE := 20.0

## Distancia entre centros (m) a la que un bot ogro da el zarpazo, a la que da el mazazo y a la que espera.
const REACH := 2.0
const SLAM_REACH := 3.2
const RING := 2.8
## Lo que un bot ogro no hace.
const BOT_LEVEL := {"guard": 0.0, "dodge": 0.0, "parry": 0.0, "charge": 0.0, "leap": 0.0, "grab": 0.0,
	"shove": 0.0, "sneak": 0.0, "roll": 0.0, "power": 0.0, "combo": 2}
## Donde hay armas de fuego, el ogro es un juggernaut: esta arma en las manos, que recarga pero
## no se acaba, y la armadura pesada entera, con los puntos de cada pieza multiplicados. Con las
## piezas rotas queda el ogro de siempre, así que aguanta menos por su cuenta (GRIT_GUNS).
const GUN := &"minigun"
const PLATING: Array[StringName] = [&"helm", &"plate", &"pauldrons", &"greaves"]
const PLATING_FACTOR := 2.0
## Distancias (m) a las que dispara un bot: avanza hasta la primera.
const FIRE_RANGE := Vector2(3.0, 11.0)
const JUGGERNAUT_LOOK := {"name": "Juggernaut", "color": Color("5b6068")}
const LOOK := {"name": "Ogro", "color": Color("6d7f4a")}


## Cuánto se multiplica lo que aguanta un ogro contra `foes` rivales a la vez.
static func grit(foes: int, guns: bool, full_strength := false) -> float:
	return maxf(GRIT_MIN, GRIT_BASE + GRIT_PER_FOE * foes) * (GRIT_GUNS if guns else 1.0) * (GRIT_FULL if full_strength else 1.0)
