extends RefCounted
## Datos del combate cuerpo a cuerpo con las manos y los pies, y la lectura de la
## dirección del golpe. Solo números: no conoce al personaje ni la escena.
##
## El golpe cruza el cuerpo hacia el lado del movimiento. Avanzar dirige el golpe
## hacia abajo y retroceder, hacia arriba. En carrera frontal sale una estocada.

const Items = preload("res://scripts/inventory/item_catalog.gd")
const CharacterStats = preload("res://scripts/stats/character_stats.gd")

## MAUL son los golpes del ogro: zarpazo a un lado, y mazazo al suelo con los dos puños.
enum Kind { PUNCH, KICK, BATON, STAFF, BASH, SHOVE, MAUL }
## Sentido en que viaja el golpe, visto desde el personaje (izquierda = su izquierda).
enum Cut { STRAIGHT, UP, DOWN, LEFT, RIGHT, UP_LEFT, UP_RIGHT, DOWN_LEFT, DOWN_RIGHT, THRUST }

const MOVE_DEADZONE := 0.35

## Arrollamiento de lo que se lanza con todo el cuerpo: patada aérea, carga y tackle.
const TRAMPLE := 0.4

## Valores de partida de cada tipo de golpe. Distancias en metros para un personaje
## de escala 1; el controlador las multiplica por la escala real.
## `posture` abre la defensa del rival y `topple` le quita equilibrio (lo tira). Los
## puños rompen la postura casi sin mover al rival; patadas, armas largas y escudo, sí.
## `trample` (0..1) es la parte del empuje y del desequilibrio que atraviesa una guardia:
## 0 en los golpes que se detienen del todo; 1 en algo que no se puede frenar.
const _BASE := {
	# Maza.
	Kind.BATON: {
		"stamina": 8.0, "trauma": 14.0, "posture": 27.0, "topple": 9.0,
		"knockback": 2.3, "hitstun": 0.28,
		"reach": 0.72, "radius": 0.12,
		"lunge_speed": 0.0, "lunge_time": 0.0,
	},
	# Montante.
	Kind.STAFF: {
		"stamina": 13.0, "trauma": 21.0, "posture": 35.0, "topple": 13.0,
		"knockback": 3.4, "hitstun": 0.34,
		"reach": 1.44, "radius": 0.14,
		"lunge_speed": 0.0, "lunge_time": 0.0,
	},
	Kind.PUNCH: {
		"windup": 0.115, "active": 0.125, "recover": 0.225,
		"stamina": 5.0, "trauma": 7.0, "posture": 14.0, "topple": 3.0,
		"knockback": 0.95, "hitstun": 0.22,
		"reach": 0.95, "radius": 0.18, "height": 1.44,
		"lunge_speed": 0.0, "lunge_time": 0.0,
	},
	Kind.KICK: {
		"windup": 0.18, "active": 0.16, "recover": 0.31,
		"stamina": 9.0, "trauma": 6.0, "posture": 26.0, "topple": 12.0,
		"knockback": 4.0, "hitstun": 0.38,
		"reach": 1.20, "radius": 0.21, "height": 1.04,
		"lunge_speed": 0.0, "lunge_time": 0.0,
	},
	# Empujón con el arma tomada a dos manos: casi no hiere, pero aparta y desequilibra.
	Kind.SHOVE: {
		"windup": 0.16, "active": 0.12, "recover": 0.32,
		"stamina": 8.0, "trauma": 4.0, "posture": 24.0, "topple": 16.0,
		"knockback": 4.2, "hitstun": 0.30,
		"reach": 0.92, "radius": 0.24, "height": 1.30,
		"lunge_speed": 0.0, "lunge_time": 0.0,
	},
	# Golpe de escudo: casi no hiere, pero empuja y desarma la postura.
	Kind.BASH: {
		"windup": 0.19, "active": 0.14, "recover": 0.34,
		"stamina": 11.0, "trauma": 4.0, "posture": 38.0, "topple": 18.0,
		"knockback": 4.6, "hitstun": 0.36,
		"reach": 0.92, "radius": 0.26, "height": 1.22,
		"lunge_speed": 0.0, "lunge_time": 0.0,
	},
	# Zarpazo del ogro: se ve venir, barre a todos los que alcanza y pasa por encima de quien
	# se agacha.
	Kind.MAUL: {
		"windup": 0.62, "active": 0.24, "recover": 0.62,
		"stamina": 12.0, "trauma": 26.0, "posture": 42.0, "topple": 24.0,
		"knockback": 5.4, "hitstun": 0.46,
		"reach": 1.24, "radius": 0.22, "height": 1.26,
		"lunge_speed": 0.0, "lunge_time": 0.0, "cleave": true, "rush": 0.0,
	},
}

## Armas cuerpo a cuerpo. Cada una golpea con los gestos de su tipo (BATON: una mano;
## STAFF: dos) y reemplaza los valores que se indican. Los tiempos salen de su peso y
## su balance (ver item_catalog.gd).
## Alcance efectivo, en metros desde la empuñadura: desde `sweet` hasta la punta el golpe
## entra entero; hasta `root` (el palo, o la hoja junto a la guarda) solo hace la parte
## `weak`, y entre los dos sube poco a poco.
## Los ids son también los de su tecla: baton es la maza, staff el montante y hammer la
## alabarda; quarterstaff es el bastón, longsword la espada de dos manos, cleaver la cuchilla y
## vibro la vibrokatana. `pierce`: parte de lo que pararía la armadura que el filo se salta.
const WEAPONS := {
	# La cabeza rompe guardias; el mango apenas molesta.
	&"baton": {"kind": Kind.BATON, "root": 0.46, "sweet": 0.52, "weak": 0.4},
	# Corta con casi toda la hoja, mejor cuanto más lejos de la guarda.
	&"staff": {"kind": Kind.STAFF, "root": 0.50, "sweet": 1.05, "weak": 0.4},
	# Rápida y barata, pero hay que pegarse al rival.
	&"knife": {"kind": Kind.BATON, "stamina": 4.5, "trauma": 10.0, "posture": 11.0, "topple": 3.0,
		"knockback": 0.9, "hitstun": 0.2, "reach": 0.44, "root": 0.05, "sweet": 0.10, "weak": 0.4},
	# La que más hiere de una mano; rompe poco la guardia.
	&"katana": {"kind": Kind.BATON, "stamina": 9.0, "trauma": 17.0, "posture": 20.0, "topple": 5.0,
		"knockback": 1.6, "hitstun": 0.26, "reach": 0.98, "root": 0.15, "sweet": 0.60, "weak": 0.5},
	# Más barata y ligera que la maza: hiere poco, aturde y desequilibra. Pega con casi todo el palo.
	&"luma": {"kind": Kind.BATON, "stamina": 5.5, "trauma": 9.0, "posture": 24.0, "topple": 13.0,
		"knockback": 1.8, "hitstun": 0.34, "reach": 0.66, "root": 0.16, "sweet": 0.30, "weak": 0.5},
	# Hoja ancha y pesada en la punta: abre heridas hondas, pero de muy cerca.
	&"cleaver": {"kind": Kind.BATON, "stamina": 7.0, "trauma": 16.0, "posture": 15.0, "topple": 5.0,
		"knockback": 1.2, "hitstun": 0.24, "reach": 0.50, "root": 0.08, "sweet": 0.16, "weak": 0.4},
	# El filo vibra: corta la armadura y cansa más a quien se cubre.
	&"vibro": {"kind": Kind.BATON, "stamina": 10.0, "trauma": 18.0, "posture": 27.0, "topple": 5.0,
		"knockback": 1.6, "hitstun": 0.26, "reach": 0.98, "root": 0.15, "sweet": 0.50, "weak": 0.5, "pierce": 0.7},
	# Tan rápida como la katana, pero siempre a dos manos: más larga y con más peso detrás.
	&"longsword": {"kind": Kind.STAFF, "stamina": 10.5, "trauma": 19.0, "posture": 27.0, "topple": 8.0,
		"knockback": 2.4, "hitstun": 0.29, "reach": 1.14, "root": 0.30, "sweet": 0.70, "weak": 0.5},
	# Ligero y largo: poco daño y mucho equilibrio. Pega con casi todo el palo.
	&"quarterstaff": {"kind": Kind.STAFF, "stamina": 9.0, "trauma": 13.0, "posture": 29.0, "topple": 21.0,
		"knockback": 3.4, "hitstun": 0.32, "reach": 1.34, "root": 0.30, "sweet": 0.55, "weak": 0.6},
	# Lenta y agotadora, y la que más lejos llega: rompe guardias y tira al suelo. Todo el
	# peso va en la punta; de cerca solo se pega con el palo.
	&"hammer": {"kind": Kind.STAFF, "stamina": 18.0, "trauma": 30.0, "posture": 52.0, "topple": 30.0,
		"knockback": 5.0, "hitstun": 0.45, "reach": 1.70, "radius": 0.15, "root": 1.15, "sweet": 1.25, "weak": 0.3},
}
## Lo que conserva del empuje, la postura y el equilibrio un golpe que no hiciera daño
## alguno: el palo no corta, pero aparta.
const SHAFT_PUSH := 0.4

## Con las dos manos en la empuñadura pega más y aguanta mejor. Multiplica los valores.
const BOTH_HANDS := {"trauma": 1.2, "posture": 1.45, "topple": 1.5, "knockback": 1.4, "stamina": 1.15}
## Golpe con el arma de la mano secundaria.
const OFF_HAND := {"trauma": 0.8, "posture": 0.8, "stamina": 0.85}

## Ajustes por dirección: "mul" multiplica el valor base; el resto lo reemplaza.
const _PUNCH_CUTS := {
	Cut.STRAIGHT: {},
	Cut.UP: {"mul": {"windup": 1.15, "recover": 1.1, "trauma": 1.3, "posture": 1.1, "reach": 0.9, "stamina": 1.1}, "height": 1.55},
	Cut.DOWN: {"mul": {"windup": 1.2, "recover": 1.15, "trauma": 1.35, "posture": 1.3, "reach": 0.95, "stamina": 1.2}, "height": 1.05},
	Cut.LEFT: {"mul": {"windup": 0.95, "trauma": 1.1, "posture": 1.2, "reach": 0.95, "stamina": 1.05}},
	Cut.RIGHT: {"mul": {"windup": 0.95, "trauma": 1.1, "posture": 1.2, "reach": 0.95, "stamina": 1.05}},
	Cut.UP_LEFT: {"mul": {"windup": 1.1, "recover": 1.05, "trauma": 1.2, "posture": 1.15, "reach": 0.92, "stamina": 1.1}, "height": 1.5},
	Cut.UP_RIGHT: {"mul": {"windup": 1.1, "recover": 1.05, "trauma": 1.2, "posture": 1.15, "reach": 0.92, "stamina": 1.1}, "height": 1.5},
	Cut.DOWN_LEFT: {"mul": {"windup": 1.15, "recover": 1.1, "trauma": 1.3, "posture": 1.3, "reach": 0.95, "stamina": 1.15}, "height": 1.1},
	Cut.DOWN_RIGHT: {"mul": {"windup": 1.15, "recover": 1.1, "trauma": 1.3, "posture": 1.3, "reach": 0.95, "stamina": 1.15}, "height": 1.1},
	Cut.THRUST: {"mul": {"windup": 1.25, "recover": 1.7, "trauma": 1.5, "posture": 1.25, "reach": 1.12, "stamina": 1.7}, "lunge_speed": 6.5, "lunge_time": 0.2},
}

## El mazazo: más lento, casi rompe la guardia él solo y sacude el suelo alrededor.
const _MAUL_CUTS := {
	Cut.DOWN: {"mul": {"windup": 1.45, "active": 0.8, "recover": 1.35, "trauma": 1.5, "posture": 1.5, "topple": 1.5, "stamina": 1.6},
		"trample": 0.6, "radius": 0.30, "quake": true},
	Cut.LEFT: {"trample": 0.35},
	Cut.RIGHT: {"trample": 0.35},
}

const _KICK_CUTS := {
	Cut.STRAIGHT: {"mul": {"knockback": 1.3, "topple": 1.25}},
	Cut.UP: {"mul": {"windup": 1.25, "recover": 1.15, "trauma": 1.6, "reach": 0.95, "stamina": 1.2}, "height": 1.55},
	# A las piernas: poco daño, pero es lo que más desequilibra.
	Cut.DOWN: {"mul": {"windup": 0.9, "recover": 0.95, "trauma": 0.8, "posture": 1.5, "topple": 1.5, "stamina": 0.9}, "height": 0.45},
	Cut.LEFT: {"mul": {"windup": 1.1, "recover": 1.05, "trauma": 1.4, "posture": 1.2, "stamina": 1.2}, "height": 1.0},
	Cut.RIGHT: {"mul": {"windup": 1.1, "recover": 1.05, "trauma": 1.4, "posture": 1.2, "stamina": 1.2}, "height": 1.0},
	Cut.UP_LEFT: {"mul": {"windup": 1.2, "recover": 1.1, "trauma": 1.4, "posture": 1.1, "stamina": 1.2}, "height": 1.4},
	Cut.UP_RIGHT: {"mul": {"windup": 1.2, "recover": 1.1, "trauma": 1.4, "posture": 1.1, "stamina": 1.2}, "height": 1.4},
	Cut.DOWN_LEFT: {"mul": {"posture": 1.4, "topple": 1.4, "trauma": 0.9}, "height": 0.6},
	Cut.DOWN_RIGHT: {"mul": {"posture": 1.4, "topple": 1.4, "trauma": 0.9}, "height": 0.6},
	Cut.THRUST: {"mul": {"windup": 1.2, "recover": 1.6, "trauma": 1.6, "posture": 1.5, "topple": 1.5, "reach": 1.08, "knockback": 1.4, "stamina": 1.7}, "height": 1.0, "lunge_speed": 7.5, "lunge_time": 0.24},
}


## Al correr, el golpe de escudo es una carga.
const _BASH_CUTS := {
	Cut.THRUST: {"mul": {"windup": 1.15, "recover": 1.45, "trauma": 1.5, "posture": 1.35, "topple": 1.35, "knockback": 1.35, "stamina": 3.6}, "lunge_speed": 7.0, "lunge_time": 0.26, "trample": TRAMPLE},
}


## En el aire todo el cuerpo cae detrás del golpe: pega y empuja más, cansa más y atraviesa
## parte de la guardia, pero deja más vendido. La patada tiene sus propios valores.
const _AERIAL := {
	Kind.PUNCH: {"mul": {"windup": 1.1, "recover": 1.35, "trauma": 1.4, "posture": 1.6, "topple": 2.5, "knockback": 1.8, "stamina": 1.5}, "trample": 0.2, "height": 1.02},
	Kind.BATON: {"mul": {"windup": 0.9, "recover": 1.15, "trauma": 1.2, "posture": 1.25, "topple": 1.5, "knockback": 1.25, "stamina": 1.25}, "trample": 0.2},
	Kind.STAFF: {"mul": {"windup": 0.9, "recover": 1.15, "trauma": 1.2, "posture": 1.25, "topple": 1.5, "knockback": 1.25, "stamina": 1.25}, "trample": 0.3},
	Kind.BASH: {"mul": {"windup": 0.85, "recover": 1.15, "trauma": 1.5, "posture": 1.2, "topple": 1.3, "knockback": 1.2, "stamina": 1.2}, "trample": TRAMPLE, "height": 1.0},
	Kind.KICK: {"windup": 0.07, "active": 0.17, "recover": 0.22, "stamina": 13.0, "posture": 35.0, "topple": 22.0,
		"knockback": 5.0, "trample": TRAMPLE, "height": 0.68},
}
## Lo que cambia la altura del golpe en el aire hacia arriba o hacia abajo (m).
const _AERIAL_RISE := {Kind.PUNCH: 0.22, Kind.KICK: 0.32}
## Un golpe aéreo hiere más cuanto más rápido se avanza o se cae (m/s): nada hasta RUSH_FROM
## y todo el recargo desde RUSH_FULL.
const RUSH_FROM := 4.0
const RUSH_FULL := 11.0
const RUSH_BONUS := 0.5


## Golpe lanzado: sale en plena esquiva, Súper dash o bunny hop y se lleva el impulso. Arma
## antes, pega y desequilibra más (y cuanto más rápido se va, más; ver `rush`) y pasa parte
## de la guardia. A cambio hay que frenar después, y si falla se queda vendido.
const _CHARGE := {
	"mul": {"windup": 0.75, "recover": 1.35, "trauma": 1.15, "posture": 1.2, "topple": 1.7, "knockback": 1.35, "stamina": 1.3},
	"rush": 0.9,
}
const CHARGE_TRAMPLE := 0.35


static func to_charge(tech: Dictionary) -> void:
	_apply(tech, _CHARGE)
	tech["trample"] = maxf(float(tech.trample), CHARGE_TRAMPLE)
	tech["charge"] = true


## Golpes con vuelta entera. El cuerpo gira hacia donde viaja el golpe: tardan más en
## recorrer el arco y pegan más. El montante y la alabarda los dan al encadenar un segundo
## lateral pulsando solo A o D; las patadas, al encadenar una segunda.
const _SPIN := {
	Kind.STAFF: {"mul": {"active": 1.8, "recover": 1.05, "trauma": 1.15, "posture": 1.2, "topple": 1.3, "stamina": 1.25}},
	Kind.KICK: {"mul": {"active": 1.6, "recover": 1.05, "trauma": 1.3, "posture": 1.2, "topple": 1.4, "knockback": 1.3, "stamina": 1.25}},
}
## Golpe de la cadena desde el que hay vuelta.
const SPIN_FROM := 2

## El ataque que sale de un salto cargado hacia delante depende del arma. Todos parten del
## golpe aéreo hacia abajo.
## Las pesadas caen con todo el cuerpo detrás (`plunge`): es lo que más hiere y lo que más
## vendido deja, y la velocidad de la caída cuenta el doble. La alabarda ya tira y rompe
## guardias por sí sola, así que gana menos; la maza es la que antes se recupera.
## Las ligeras pasan por encima del rival con una voltereta y un corte (`flip`): hiere menos,
## pero se cae a su espalda y con el arma lista. La hoja pasa entera: no hay tramo flojo.
const LEAPS := {
	&"staff": {
		"mul": {"trauma": 1.7, "posture": 1.8, "topple": 3.4, "knockback": 1.3, "stamina": 1.5},
		"plunge": true, "trample": 0.6, "windup": 0.26, "active": 0.15, "recover": 1.05, "rush": 1.0,
	},
	&"quarterstaff": {
		"mul": {"trauma": 1.6, "posture": 1.7, "topple": 2.4, "knockback": 1.3, "stamina": 1.5},
		"plunge": true, "trample": 0.5, "windup": 0.22, "active": 0.14, "recover": 0.8, "rush": 1.0,
	},
	&"longsword": {
		"mul": {"trauma": 1.6, "posture": 1.7, "topple": 2.8, "knockback": 1.3, "stamina": 1.5},
		"plunge": true, "trample": 0.5, "windup": 0.24, "active": 0.14, "recover": 0.85, "rush": 1.0,
	},
	&"hammer": {
		"mul": {"trauma": 1.35, "posture": 1.4, "topple": 1.8, "knockback": 1.15, "stamina": 1.35},
		"plunge": true, "trample": 0.7, "windup": 0.32, "active": 0.17, "recover": 1.25, "rush": 1.0,
	},
	&"baton": {
		"mul": {"trauma": 1.8, "posture": 2.0, "topple": 3.4, "knockback": 1.4, "stamina": 1.6},
		"plunge": true, "trample": 0.5, "windup": 0.22, "active": 0.14, "recover": 0.85, "rush": 1.0,
	},
	&"luma": {
		"mul": {"trauma": 1.8, "posture": 1.9, "topple": 2.6, "knockback": 1.4, "stamina": 1.6},
		"plunge": true, "trample": 0.4, "windup": 0.20, "active": 0.14, "recover": 0.7, "rush": 1.0,
	},
	&"cleaver": {
		"mul": {"trauma": 1.3, "posture": 1.3, "topple": 1.6, "knockback": 0.7, "stamina": 1.5},
		"flip": true, "weak": 1.0, "windup": 0.22, "active": 0.74, "recover": 0.26,
	},
	&"vibro": {
		"mul": {"trauma": 1.2, "posture": 1.2, "topple": 1.4, "knockback": 0.7, "stamina": 1.4},
		"flip": true, "weak": 1.0, "windup": 0.24, "active": 0.76, "recover": 0.30,
	},
	&"katana": {
		"mul": {"trauma": 1.2, "posture": 1.2, "topple": 1.4, "knockback": 0.7, "stamina": 1.4},
		"flip": true, "weak": 1.0, "windup": 0.24, "active": 0.76, "recover": 0.30,
	},
	&"knife": {
		"mul": {"trauma": 1.4, "posture": 1.3, "topple": 1.6, "knockback": 0.7, "stamina": 1.5},
		"flip": true, "weak": 1.0, "windup": 0.22, "active": 0.74, "recover": 0.22,
	},
}
## Lo mínimo que avanza al lanzarse (m/s): el salto ya puede traer más.
const LEAP_SPEED := 4.5
## La voltereta se frena hasta esto (m/s), para caer cerca de la espalda del rival.
const FLIP_SPEED := 4.0
## Y vuelve a impulsar hacia arriba (m/s), lo justo para pasar sobre una cabeza.
const FLIP_RISE := 5.5
## Cayendo más rápido que esto (m/s) ya no se gana altura: no sirve para frenar una caída.
const FLIP_FALL := 2.0


## Convierte un golpe en su versión con vuelta.
static func to_spin(tech: Dictionary) -> void:
	_apply(tech, _SPIN[tech.kind])
	tech["spin"] = true


## El mismo golpe, lateral hacia `travel` (+1 derecha) y con la altura que ya tenía.
static func turned(cut: int, travel: int) -> int:
	match vertical_sign(cut):
		1: return Cut.UP_RIGHT if travel > 0 else Cut.UP_LEFT
		-1: return Cut.DOWN_RIGHT if travel > 0 else Cut.DOWN_LEFT
	return Cut.RIGHT if travel > 0 else Cut.LEFT


static func rush_factor(speed: float, bonus := RUSH_BONUS) -> float:
	return 1.0 + bonus * clampf(inverse_lerp(RUSH_FROM, RUSH_FULL, speed), 0.0, 1.0)


## Dirección del golpe según el movimiento (x: derecha +, y: atrás +) al pulsar.
## `running` es verdadero al correr hacia adelante: convierte el avance en estocada.
static func classify(move: Vector2, running: bool) -> int:
	if running and move.y < -MOVE_DEADZONE and absf(move.x) < MOVE_DEADZONE:
		return Cut.THRUST
	var horizontal := 0 if absf(move.x) < MOVE_DEADZONE else int(signf(move.x))
	var vertical := 0 if absf(move.y) < MOVE_DEADZONE else int(signf(move.y))
	match [horizontal, vertical]:
		[0, 1]: return Cut.UP
		[0, -1]: return Cut.DOWN
		[-1, 0]: return Cut.LEFT
		[1, 0]: return Cut.RIGHT
		[-1, 1]: return Cut.UP_LEFT
		[1, 1]: return Cut.UP_RIGHT
		[-1, -1]: return Cut.DOWN_LEFT
		[1, -1]: return Cut.DOWN_RIGHT
	return Cut.STRAIGHT


## Resuelve la intención al pulsar, antes de guardar una posible entrada anticipada.
## Solo en neutro intervienen el hombro del arma o la postura agachada.
## En el aire, sin dirección, las manos y las armas golpean hacia abajo.
static func directed_cut(kind: int, move: Vector2, running: bool, lead: int, crouched: bool, aerial := false) -> int:
	var cut := classify(move, running)
	# El escudo solo golpea de frente; en carrera, carga.
	if kind == Kind.BASH:
		return Cut.THRUST if cut == Cut.THRUST else Cut.STRAIGHT
	# El empujón con el arma siempre va al frente.
	if kind == Kind.SHOVE:
		return Cut.STRAIGHT
	# Sin A ni D, el zarpazo alterna de mano (ver melee_controller.gd).
	if kind == Kind.MAUL:
		return [Cut.LEFT, Cut.STRAIGHT, Cut.RIGHT][travel_sign(cut) + 1]
	if cut != Cut.STRAIGHT:
		return cut
	if aerial and kind != Kind.KICK:
		return Cut.DOWN
	if kind in [Kind.BATON, Kind.STAFF]:
		return Cut.LEFT if lead > 0 else Cut.RIGHT
	if kind == Kind.KICK and crouched:
		return Cut.DOWN
	return Cut.STRAIGHT


## Alejar el centro de masa cuesta más al arrancar y frenar que durante el
## barrido. La fuerza (`relief`) compensa esa carga. Los tiempos base están en segundos.
static func _set_rod_timing(result: Dictionary, weapon: StringName, relief: float) -> void:
	var item: Dictionary = Items.ITEMS[weapon]
	var load_factor := float(item.weight) * (0.20 + float(item.balance)) / relief
	result["windup"] = 0.12 + 0.096 * load_factor
	result["active"] = 0.174 + 0.053 * load_factor
	result["recover"] = 0.196 + 0.142 * load_factor


## W y nada más: el ataque de salto siempre va al frente.
static func can_leap(id: StringName, move: Vector2) -> bool:
	return LEAPS.has(id) and classify(move, false) == Cut.DOWN


## Convierte un golpe aéreo hacia abajo en el ataque de salto de esa arma.
static func to_leap(tech: Dictionary, id: StringName) -> void:
	_apply(tech, LEAPS[id])


## Pasa por encima del rival con una voltereta.
static func flips(id: StringName) -> bool:
	return LEAPS.has(id) and LEAPS[id].get("flip", false)


static func is_weapon(id: StringName) -> bool:
	return WEAPONS.has(id)


## Parte del daño que hace el arma en el punto `along` (m desde la empuñadura, a escala 1).
static func edge_factor(tech: Dictionary, along: float) -> float:
	if not tech.has("sweet"):
		return 1.0
	return lerpf(float(tech.weak), 1.0, clampf(inverse_lerp(float(tech.root), float(tech.sweet), along), 0.0, 1.0))


## Se maneja con las dos manos, como el montante.
static func is_long(id: StringName) -> bool:
	return WEAPONS.has(id) and WEAPONS[id].kind == Kind.STAFF


## `weapon` solo cuenta en los golpes con arma; sin ella, son los de la maza o el montante.
static func technique(kind: int, cut: int, crouched := false, aerial := false, stats: CharacterStats = null, weapon: StringName = &"") -> Dictionary:
	var result: Dictionary = _BASE[kind].duplicate()
	result["trample"] = 0.0
	result["plunge"] = false
	result["flip"] = false
	result["spin"] = false
	result["charge"] = false
	var rod := kind in [Kind.BATON, Kind.STAFF]
	if rod:
		if not WEAPONS.has(weapon) or WEAPONS[weapon].kind != kind:
			weapon = &"baton" if kind == Kind.BATON else &"staff"
		result.merge(WEAPONS[weapon], true)
		result["weapon"] = weapon
		_set_rod_timing(result, weapon, stats.weapon_load_relief() if stats else 1.0)
	var cuts: Dictionary = {}
	if kind == Kind.PUNCH:
		cuts = _PUNCH_CUTS
	elif kind == Kind.KICK:
		cuts = _KICK_CUTS
	elif kind == Kind.BASH:
		cuts = _BASH_CUTS
	elif kind == Kind.MAUL:
		cuts = _MAUL_CUTS
	var tweak: Dictionary = cuts.get(cut, {})
	_apply(result, tweak)
	result["kind"] = kind
	result["cut"] = cut
	result["aerial"] = aerial
	result["crouched"] = crouched
	var vertical := vertical_sign(cut)
	if aerial:
		# El empujón no tiene variante aérea: solo sale con los pies en el suelo.
		_apply(result, _AERIAL.get(kind, {}))
		if _AERIAL_RISE.has(kind):
			result["height"] += vertical * float(_AERIAL_RISE[kind])
	elif rod and cut == Cut.THRUST:
		# El paso con arma conserva la velocidad de marcha.
		result["recover"] *= 1.3
	elif rod and cut in [Cut.UP, Cut.DOWN]:
		result["posture"] *= 1.2
		result["windup"] *= 1.1
	var sweep := kind == Kind.KICK and crouched and vertical <= 0
	if sweep:
		result["height"] = 0.45
	result["low_attack"] = not aerial and kind == Kind.KICK and (vertical < 0 or sweep)
	result["overhead"] = aerial or ((rod or kind == Kind.MAUL) and vertical < 0)
	# El mismo reloj controla tanto la pose como los contactos.
	if stats:
		var speed := stats.melee_speed_multiplier()
		for phase in ["windup", "active", "recover"]:
			result[phase] /= speed
		var power := stats.melee_power_multiplier()
		result["trauma"] *= power
		result["posture"] *= stats.posture_damage_multiplier()
		result["knockback"] *= power
	return result


static func _apply(result: Dictionary, tweak: Dictionary) -> void:
	for key in tweak:
		if key == "mul":
			for field in tweak["mul"]:
				result[field] = float(result[field]) * float(tweak["mul"][field])
		else:
			result[key] = tweak[key]


## Lado hacia el que viaja el golpe: +1 derecha, -1 izquierda, 0 sin componente lateral.
static func travel_sign(cut: int) -> int:
	match cut:
		Cut.RIGHT, Cut.UP_RIGHT, Cut.DOWN_RIGHT: return 1
		Cut.LEFT, Cut.UP_LEFT, Cut.DOWN_LEFT: return -1
	return 0


## Componente vertical: +1 hacia arriba, -1 hacia abajo, 0 a la altura del pecho.
static func vertical_sign(cut: int) -> int:
	match cut:
		Cut.UP, Cut.UP_LEFT, Cut.UP_RIGHT: return 1
		Cut.DOWN, Cut.DOWN_LEFT, Cut.DOWN_RIGHT: return -1
	return 0


## Miembro que golpea: -1 izquierdo, +1 derecho. Los golpes laterales cruzan el
## cuerpo (la mano contraria al sentido del golpe); el resto alterna entre el lado
## adelantado y el trasero. La patada trasera da más potencia, y la baja usa la pierna
## adelantada por rapidez.
static func limb_side(kind: int, cut: int, lead_side: int, alternate: int) -> int:
	var travel := travel_sign(cut)
	if travel != 0:
		return -travel
	if kind == Kind.KICK:
		return lead_side if vertical_sign(cut) < 0 else -lead_side
	return lead_side if alternate % 2 == 0 else -lead_side


## El mismo golpe visto en un espejo: izquierda por derecha.
static func mirrored(cut: int) -> int:
	match cut:
		Cut.LEFT: return Cut.RIGHT
		Cut.RIGHT: return Cut.LEFT
		Cut.UP_LEFT: return Cut.UP_RIGHT
		Cut.UP_RIGHT: return Cut.UP_LEFT
		Cut.DOWN_LEFT: return Cut.DOWN_RIGHT
		Cut.DOWN_RIGHT: return Cut.DOWN_LEFT
	return cut


static func cut_name(cut: int) -> String:
	return Cut.keys()[cut]


## Centro del puño o del pie en metros locales (+Z hacia delante). El arco
## sirve tanto al IK como a las consultas de contacto de física.
static func limb_path(tech: Dictionary, side: int, progress: float) -> Vector3:
	var kick: bool = tech.kind == Kind.KICK
	var across := float(travel_sign(tech.cut))
	var vertical := float(vertical_sign(tech.cut))
	var lateral := across != 0.0
	if tech.kind == Kind.MAUL:
		return _maul_path(tech, across, progress)
	if tech.low_attack and tech.crouched and not lateral:
		across = -float(side)
		lateral = true
	var peak := float(tech.reach) - float(tech.radius)
	var height := float(tech.height)
	if tech.crouched and not tech.low_attack:
		height -= 0.5
	var start := Vector3(side * 0.20, height - vertical * 0.32, 0.24)
	if kick:
		start.y = minf(height, 0.74)
	if lateral:
		var width := 0.86 if kick else 0.54
		start.x = -across * width * 0.73
		var angle := lerpf(-1.1, 1.04, progress)
		var swing := Vector3(across * sin(angle) * width,
			height + vertical * (progress - 0.58) * 0.52, peak * cos(angle))
		return start.lerp(swing, smoothstep(0.0, 0.34, progress))
	var end := Vector3(side * 0.06, height, peak)
	# El puño sigue avanzando casi hasta el final: si llega antes, el brazo se queda
	# quieto y extendido, y el golpe parece lento.
	var settle := 1.4 if tech.kind == Kind.PUNCH and tech.get("fluid", true) else 2.6
	return start.lerp(end, 1.0 - pow(1.0 - progress, settle))


## Muñeca del zarpazo, o el centro de los dos puños en el mazazo.
static func _maul_path(tech: Dictionary, across: float, progress: float) -> Vector3:
	var peak := float(tech.reach) - float(tech.radius)
	if across == 0.0:
		# De detrás de la cabeza al suelo, por delante de los pies.
		var above := Vector3(0.0, 2.05, -0.18)
		var ahead := Vector3(0.0, 2.15, peak * 1.3)
		return above.lerp(ahead, progress).lerp(ahead.lerp(Vector3(0.0, 0.2, peak * 0.9), progress), progress)
	var turn := lerpf(-1.75, 1.2, progress)
	return Vector3(across * sin(turn) * 0.98, float(tech.height), peak * cos(turn))
