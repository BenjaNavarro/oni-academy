extends RefCounted
## Datos del combate cuerpo a cuerpo con las manos y los pies, y la lectura de la
## dirección del golpe. Solo números: no conoce al personaje ni la escena.
##
## La dirección sigue la lógica de Jedi Academy / Oni: el golpe viaja en sentido
## contrario al movimiento. Moverse a la derecha golpea hacia la izquierda; avanzar
## golpea hacia abajo; retroceder golpea hacia arriba (uppercut). Sin dirección el
## golpe es recto, y corriendo hacia adelante es una estocada.

enum Kind { PUNCH, KICK, BATON, STAFF }
## Sentido en que viaja el golpe, visto desde el personaje (izquierda = su izquierda).
enum Cut { STRAIGHT, UP, DOWN, LEFT, RIGHT, UP_LEFT, UP_RIGHT, DOWN_LEFT, DOWN_RIGHT, THRUST }

const MOVE_DEADZONE := 0.35

## Valores de partida de cada tipo de golpe. Distancias en metros para un personaje
## de escala 1; el controlador las multiplica por la escala real.
const _BASE := {
	Kind.BATON: {
		"windup": 0.15, "active": 0.19, "recover": 0.24,
		"stamina": 7.0, "trauma": 12.0, "posture": 21.0,
		"knockback": 2.0, "hitstun": 0.26,
		"reach": 0.80, "radius": 0.12,
		"lunge_speed": 0.0, "lunge_time": 0.0,
	},
	Kind.STAFF: {
		"windup": 0.26, "active": 0.25, "recover": 0.40,
		"stamina": 12.0, "trauma": 17.0, "posture": 35.0,
		"knockback": 3.8, "hitstun": 0.34,
		"reach": 1.44, "radius": 0.14,
		"lunge_speed": 0.0, "lunge_time": 0.0,
	},
	Kind.PUNCH: {
		"windup": 0.16, "active": 0.10, "recover": 0.26,
		"stamina": 5.0, "trauma": 7.0, "posture": 14.0,
		"knockback": 1.6, "hitstun": 0.22,
		"reach": 0.95, "radius": 0.34, "height": 1.30,
		"lunge_speed": 0.0, "lunge_time": 0.0,
	},
	Kind.KICK: {
		"windup": 0.22, "active": 0.12, "recover": 0.40,
		"stamina": 9.0, "trauma": 6.0, "posture": 26.0,
		"knockback": 4.0, "hitstun": 0.38,
		"reach": 1.20, "radius": 0.38, "height": 0.95,
		"lunge_speed": 0.0, "lunge_time": 0.0,
	},
}

## Ajustes por dirección: "mul" multiplica el valor base; el resto lo reemplaza.
const _PUNCH_CUTS := {
	Cut.STRAIGHT: {},
	Cut.UP: {"mul": {"windup": 1.15, "recover": 1.1, "trauma": 1.3, "posture": 1.1, "reach": 0.9, "stamina": 1.1}, "height": 1.55},
	Cut.DOWN: {"mul": {"windup": 1.2, "recover": 1.15, "trauma": 1.35, "posture": 1.3, "reach": 0.95, "stamina": 1.2}, "height": 1.05},
	Cut.LEFT: {"mul": {"windup": 0.95, "trauma": 1.1, "posture": 1.2, "reach": 0.95, "radius": 1.35, "stamina": 1.05}},
	Cut.RIGHT: {"mul": {"windup": 0.95, "trauma": 1.1, "posture": 1.2, "reach": 0.95, "radius": 1.35, "stamina": 1.05}},
	Cut.UP_LEFT: {"mul": {"windup": 1.1, "recover": 1.05, "trauma": 1.2, "posture": 1.15, "reach": 0.92, "radius": 1.2, "stamina": 1.1}, "height": 1.5},
	Cut.UP_RIGHT: {"mul": {"windup": 1.1, "recover": 1.05, "trauma": 1.2, "posture": 1.15, "reach": 0.92, "radius": 1.2, "stamina": 1.1}, "height": 1.5},
	Cut.DOWN_LEFT: {"mul": {"windup": 1.15, "recover": 1.1, "trauma": 1.3, "posture": 1.3, "reach": 0.95, "radius": 1.2, "stamina": 1.15}, "height": 1.1},
	Cut.DOWN_RIGHT: {"mul": {"windup": 1.15, "recover": 1.1, "trauma": 1.3, "posture": 1.3, "reach": 0.95, "radius": 1.2, "stamina": 1.15}, "height": 1.1},
	Cut.THRUST: {"mul": {"windup": 1.25, "recover": 1.7, "trauma": 1.5, "posture": 1.25, "reach": 1.45, "stamina": 1.7}, "lunge_speed": 6.5, "lunge_time": 0.2},
}

const _KICK_CUTS := {
	Cut.STRAIGHT: {"mul": {"knockback": 1.3}},
	Cut.UP: {"mul": {"windup": 1.25, "recover": 1.15, "trauma": 1.6, "reach": 0.95, "stamina": 1.2}, "height": 1.55},
	Cut.DOWN: {"mul": {"windup": 0.9, "recover": 0.95, "trauma": 0.8, "posture": 1.5, "stamina": 0.9}, "height": 0.45},
	Cut.LEFT: {"mul": {"windup": 1.1, "recover": 1.05, "trauma": 1.4, "posture": 1.2, "radius": 1.4, "stamina": 1.2}, "height": 1.0},
	Cut.RIGHT: {"mul": {"windup": 1.1, "recover": 1.05, "trauma": 1.4, "posture": 1.2, "radius": 1.4, "stamina": 1.2}, "height": 1.0},
	Cut.UP_LEFT: {"mul": {"windup": 1.2, "recover": 1.1, "trauma": 1.4, "posture": 1.1, "radius": 1.2, "stamina": 1.2}, "height": 1.4},
	Cut.UP_RIGHT: {"mul": {"windup": 1.2, "recover": 1.1, "trauma": 1.4, "posture": 1.1, "radius": 1.2, "stamina": 1.2}, "height": 1.4},
	Cut.DOWN_LEFT: {"mul": {"posture": 1.4, "radius": 1.2, "trauma": 0.9}, "height": 0.6},
	Cut.DOWN_RIGHT: {"mul": {"posture": 1.4, "radius": 1.2, "trauma": 0.9}, "height": 0.6},
	Cut.THRUST: {"mul": {"windup": 1.2, "recover": 1.6, "trauma": 1.6, "posture": 1.5, "reach": 1.25, "knockback": 1.4, "stamina": 1.7}, "height": 1.0, "lunge_speed": 7.5, "lunge_time": 0.24},
}


## Dirección del golpe según el movimiento (x: derecha +, y: atrás +) al pulsar.
## `running` es verdadero al correr hacia adelante: convierte el avance en estocada.
static func classify(move: Vector2, running: bool) -> int:
	if running and move.y < -MOVE_DEADZONE and absf(move.x) < absf(move.y):
		return Cut.THRUST
	# El golpe viaja al lado contrario del movimiento lateral; avanzar es golpear
	# hacia abajo y retroceder, hacia arriba.
	var horizontal := 0 if absf(move.x) < MOVE_DEADZONE else -signi(int(signf(move.x)))
	var vertical := 0 if absf(move.y) < MOVE_DEADZONE else signi(int(signf(move.y)))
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


## Técnica completa (diccionario con claves de texto) para un tipo y una dirección.
static func technique(kind: int, cut: int) -> Dictionary:
	var result: Dictionary = _BASE[kind].duplicate()
	var cuts: Dictionary = {}
	if kind == Kind.PUNCH:
		cuts = _PUNCH_CUTS
	elif kind == Kind.KICK:
		cuts = _KICK_CUTS
	var tweak: Dictionary = cuts.get(cut, {})
	for key in tweak:
		if key == "mul":
			for field in tweak["mul"]:
				result[field] = float(result[field]) * float(tweak["mul"][field])
		else:
			result[key] = tweak[key]
	result["kind"] = kind
	result["cut"] = cut
	return result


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


static func cut_name(cut: int) -> String:
	return Cut.keys()[cut]
