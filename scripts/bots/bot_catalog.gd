extends RefCounted
## Tipos de bot y niveles de dificultad. Solo datos, para balancear en un sitio.

enum Kind { BRAWLER, BATON, STAFF, GUARD, GUNNER }
enum Level { EASY, NORMAL, HARD }

## `reach`: distancia entre centros (m) a la que conecta su golpe, medida con un
## rival quieto y algo de margen. `ring`: distancia a la que espera su turno.
const KINDS := {
	Kind.BRAWLER: {"name": "Púgil", "weapon": &"unarmed", "items": {}, "reach": 1.28, "ring": 2.5, "color": Color("d9822b")},
	Kind.BATON: {"name": "Vara corta", "weapon": &"baton", "items": {&"baton": 1}, "reach": 1.62, "ring": 2.8, "color": Color("3f8fd1")},
	Kind.STAFF: {"name": "Vara larga", "weapon": &"staff", "items": {&"staff": 1}, "reach": 2.1, "ring": 3.2, "color": Color("8a5cc9")},
	Kind.GUARD: {"name": "Escudero", "weapon": &"baton", "items": {&"baton": 1, &"shield": 1}, "reach": 1.62, "ring": 2.5, "color": Color("3aa06a")},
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

## `attackers`: cuántos golpean a la vez; el resto espera alrededor.
## `pause`: descanso entre ataques (s). `combo`: golpes seguidos como máximo.
## `guard`, `dodge`, `parry`, `charge`: probabilidades de cubrirse al esperar, de
## esquivar y desviar un golpe que llega, y de entrar corriendo con una estocada.
## `notice`: tiempo en reaccionar al ver a alguien (s). `spread`: error de puntería
## (m por cada metro de distancia). `aim`: tiempo apuntando antes de disparar (s).
const LEVELS := {
	Level.EASY: {"name": "Fácil", "vitality": 45.0, "attackers": 1, "pause": [1.4, 2.6], "combo": 1,
		"guard": 0.2, "dodge": 0.08, "parry": 0.0, "charge": 0.1, "notice": 0.9, "spread": 0.14, "aim": 1.2, "shots": [1.8, 2.8]},
	Level.NORMAL: {"name": "Normal", "vitality": 65.0, "attackers": 2, "pause": [0.8, 1.7], "combo": 2,
		"guard": 0.4, "dodge": 0.2, "parry": 0.06, "charge": 0.3, "notice": 0.5, "spread": 0.09, "aim": 0.8, "shots": [1.2, 2.0]},
	Level.HARD: {"name": "Difícil", "vitality": 90.0, "attackers": 3, "pause": [0.35, 0.9], "combo": 3,
		"guard": 0.55, "dodge": 0.35, "parry": 0.22, "charge": 0.5, "notice": 0.25, "spread": 0.05, "aim": 0.5, "shots": [0.7, 1.3]},
}
