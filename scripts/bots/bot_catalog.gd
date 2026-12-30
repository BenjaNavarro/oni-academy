extends RefCounted
## Tipos de bot y niveles de dificultad. Solo datos, para balancear en un sitio.

const Strikes = preload("res://scripts/player/melee/melee_catalog.gd")
const Ogre = preload("res://scripts/player/ogre/ogre_catalog.gd")

enum Kind { BRAWLER, BATON, STAFF, GUARD, GUNNER }
enum Level { EASY, NORMAL, HARD }

## `reach`: distancia entre centros (m) a la que conecta su golpe, medida con un
## rival quieto y algo de margen. `ring`: distancia a la que espera su turno.
const KINDS := {
	Kind.BRAWLER: {"name": "Púgil", "weapon": &"unarmed", "items": {}, "reach": 1.28, "ring": 2.5, "color": Color("d9822b")},
	Kind.BATON: {"name": "Maza", "weapon": &"baton", "items": {&"baton": 1}, "reach": 1.54, "ring": 2.8, "color": Color("3f8fd1")},
	Kind.STAFF: {"name": "Montante", "weapon": &"staff", "items": {&"staff": 1}, "reach": 2.1, "ring": 3.2, "color": Color("8a5cc9")},
	Kind.GUARD: {"name": "Escudero", "weapon": &"baton", "items": {&"baton": 1, &"shield": 1}, "reach": 1.54, "ring": 2.5, "color": Color("3aa06a")},
	Kind.GUNNER: {"name": "Tirador", "weapon": &"pistol", "items": {&"pistol": 1}, "reach": 1.5, "ring": 9.0, "color": Color("c23b4b")},
}

## Sin armas todos son púgiles y cada uno lleva su color y su nombre.
const COLORS := [
	{"name": "Naranja", "color": Color("d9822b")},
	{"name": "Azul", "color": Color("3f8fd1")},
	{"name": "Rojo", "color": Color("c23b4b")},
	{"name": "Verde", "color": Color("3aa06a")},
	{"name": "Morado", "color": Color("8a5cc9")},
	{"name": "Amarillo", "color": Color("e3c53a")},
	{"name": "Negro", "color": Color("30343d")},
	{"name": "Blanco", "color": Color("e9edf2")},
]

## Alcance de la patada, igual para todos.
const KICK_REACH := 1.52
## Distancia entre centros (m) a la que llega cada golpe, para saber si el que viene
## alcanza. Las embestidas suman su avance aparte.
const STRIKE_REACH := {
	Strikes.Kind.PUNCH: 1.28, Strikes.Kind.KICK: KICK_REACH, Strikes.Kind.BATON: 1.54,
	Strikes.Kind.STAFF: 2.1, Strikes.Kind.BASH: 1.3,
	Strikes.Kind.SHOVE: 1.3, Strikes.Kind.MAUL: Ogre.SLAM_REACH,
}
## Lo más lejos que golpea cada arma. Con lo demás en la mano quedan las patadas.
const WEAPON_REACH := {&"knife": 1.26, &"baton": 1.54, &"katana": 1.8, &"staff": 2.1, &"quarterstaff": 2.0, &"hammer": 2.35,
	&"longsword": 1.86, &"luma": 1.48, &"cleaver": 1.32, &"vibro": 1.8}
## Del centro de quien golpea a la superficie del rival, sin contar el arma (m).
const GRIP_AHEAD := 0.45

## `attackers`: cuántos golpean a la vez; el resto espera alrededor.
## `pause`: descanso entre ataques (s). `combo`: golpes seguidos como máximo.
## `guard`, `dodge`, `parry`, `charge`: probabilidades de cubrirse al esperar y al
## acercarse, de esquivar y desviar un golpe que llega, y de entrar corriendo con una
## estocada. `punish`: de lanzarse sin descanso sobre un rival con la postura rota.
## `leap`, `flow`, `grab`, `shove`, `sneak`, `roll`: probabilidades de entrar con un ataque de
## salto, de encadenar hacia el mismo lado (vueltas), de agarrar a quien se cubre, de empujar
## a quien se le pega, de ir a por la espalda de quien no lo mira y de rodar al tropezar.
## `power`: de usar un poder cuando le sirve; `power_rest`: descanso entre poderes (s).
## `learn`: cuánto aprovecha lo que aprende de cada rival (bot_memory.gd).
## `notice`: tiempo en reaccionar al ver a alguien (s). `spread`: error de puntería
## (m por cada metro de distancia). `aim`: tiempo apuntando antes de disparar (s).
const LEVELS := {
	Level.EASY: {"name": "Fácil", "vitality": 36.0, "attackers": 1, "pause": [1.4, 2.6], "combo": 1,
		"guard": 0.25, "dodge": 0.2, "parry": 0.0, "charge": 0.1, "punish": 0.35,
		"leap": 0.0, "flow": 0.15, "grab": 0.1, "shove": 0.1, "sneak": 0.15, "roll": 0.1, "power": 0.25, "power_rest": [9.0, 14.0],
		"learn": 0.25, "notice": 0.9, "spread": 0.14, "aim": 1.2, "shots": [1.8, 2.8]},
	Level.NORMAL: {"name": "Normal", "vitality": 52.0, "attackers": 2, "pause": [0.8, 1.7], "combo": 2,
		"guard": 0.5, "dodge": 0.45, "parry": 0.06, "charge": 0.3, "punish": 0.75,
		"leap": 0.25, "flow": 0.5, "grab": 0.3, "shove": 0.3, "sneak": 0.5, "roll": 0.4, "power": 0.55, "power_rest": [5.0, 9.0],
		"learn": 0.6, "notice": 0.5, "spread": 0.09, "aim": 0.8, "shots": [1.2, 2.0]},
	Level.HARD: {"name": "Difícil", "vitality": 72.0, "attackers": 3, "pause": [0.35, 0.9], "combo": 3,
		"guard": 0.65, "dodge": 0.65, "parry": 0.22, "charge": 0.5, "punish": 1.0,
		"leap": 0.5, "flow": 0.8, "grab": 0.5, "shove": 0.45, "sneak": 0.9, "roll": 0.8, "power": 0.9, "power_rest": [2.5, 5.0],
		"learn": 1.0, "notice": 0.25, "spread": 0.05, "aim": 0.5, "shots": [0.7, 1.3]},
}


## El nivel de al lado (`way`: −1 o 1). Más allá del fácil y del difícil, sigue la tendencia.
static func beside(at: Level, way: int) -> Dictionary:
	if LEVELS.has(at + way):
		return LEVELS[at + way]
	var here: Dictionary = LEVELS[at]
	var other: Dictionary = LEVELS[at - way]
	var further := here.duplicate(true)
	for key in here:
		if here[key] is Array:
			for i in here[key].size():
				further[key][i] = maxf(here[key][i] * 0.5, here[key][i] + (here[key][i] - other[key][i]) * 0.5)
		elif here[key] is float:
			further[key] = maxf(here[key] * 0.5, here[key] + (here[key] - other[key]) * 0.5)
			if key not in ["vitality", "notice", "spread", "aim"]:
				further[key] = minf(further[key], 1.0)
		elif here[key] is int:
			further[key] = maxi(1, here[key] + way)
	return further


## Más cerca que esto (m entre centros), el arma pega con el palo o con la base de la hoja.
static func near_reach(weapon: StringName) -> float:
	return float(Strikes.WEAPONS[weapon].sweet) + GRIP_AHEAD if Strikes.WEAPONS.has(weapon) else 0.0
