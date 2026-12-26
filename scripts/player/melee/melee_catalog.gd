extends RefCounted
## Datos del combate cuerpo a cuerpo con las manos y los pies, y la lectura de la
## dirección del golpe. Solo números: no conoce al personaje ni la escena.
##
## El golpe cruza el cuerpo hacia el lado del movimiento. Avanzar dirige el golpe
## hacia abajo y retroceder, hacia arriba. En carrera frontal sale una estocada.

const Items = preload("res://scripts/inventory/item_catalog.gd")
const CharacterStats = preload("res://scripts/stats/character_stats.gd")

enum Kind { PUNCH, KICK, BATON, STAFF, BASH }
## Sentido en que viaja el golpe, visto desde el personaje (izquierda = su izquierda).
enum Cut { STRAIGHT, UP, DOWN, LEFT, RIGHT, UP_LEFT, UP_RIGHT, DOWN_LEFT, DOWN_RIGHT, THRUST }

const MOVE_DEADZONE := 0.35

## Arrollamiento de lo que se lanza con todo el cuerpo: patada aérea, carga y tackle.
const TRAMPLE := 0.4

## Valores de partida de cada tipo de golpe. Distancias en metros para un personaje
## de escala 1; el controlador las multiplica por la escala real.
## `posture` abre la defensa del rival y `topple` le quita equilibrio (lo tira). Los
## puños rompen la postura casi sin mover al rival; patadas, vara larga y escudo, sí.
## `trample` (0..1) es la parte del empuje y del desequilibrio que atraviesa una guardia:
## 0 en los golpes que se detienen del todo; 1 en algo que no se puede frenar.
const _BASE := {
	Kind.BATON: {
		"stamina": 7.0, "trauma": 12.0, "posture": 21.0, "topple": 6.0,
		"knockback": 2.0, "hitstun": 0.26,
		"reach": 0.80, "radius": 0.12,
		"lunge_speed": 0.0, "lunge_time": 0.0,
	},
	Kind.STAFF: {
		"stamina": 12.0, "trauma": 17.0, "posture": 35.0, "topple": 14.0,
		"knockback": 3.8, "hitstun": 0.34,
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
	# Golpe de escudo: casi no hiere, pero empuja y desarma la postura.
	Kind.BASH: {
		"windup": 0.19, "active": 0.14, "recover": 0.34,
		"stamina": 11.0, "trauma": 4.0, "posture": 38.0, "topple": 18.0,
		"knockback": 4.6, "hitstun": 0.36,
		"reach": 0.92, "radius": 0.26, "height": 1.22,
		"lunge_speed": 0.0, "lunge_time": 0.0,
	},
}

## Armas cuerpo a cuerpo. Cada una golpea con los gestos de su tipo (BATON: una mano;
## STAFF: dos) y reemplaza los valores que se indican. Los tiempos salen de su peso y
## su balance (ver item_catalog.gd).
const WEAPONS := {
	&"baton": {"kind": Kind.BATON},
	&"staff": {"kind": Kind.STAFF},
	# Rápida y barata, pero hay que pegarse al rival.
	&"knife": {"kind": Kind.BATON, "stamina": 4.5, "trauma": 10.0, "posture": 11.0, "topple": 3.0,
		"knockback": 0.9, "hitstun": 0.2, "reach": 0.44},
	# La que más hiere de una mano; rompe poco la guardia.
	&"katana": {"kind": Kind.BATON, "stamina": 9.0, "trauma": 17.0, "posture": 20.0, "topple": 5.0,
		"knockback": 1.6, "hitstun": 0.26, "reach": 0.98},
	# Lento y agotador: rompe guardias y tira al suelo.
	&"hammer": {"kind": Kind.STAFF, "stamina": 18.0, "trauma": 27.0, "posture": 52.0, "topple": 32.0,
		"knockback": 5.5, "hitstun": 0.45, "reach": 1.15, "radius": 0.18},
}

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
	Cut.THRUST: {"mul": {"windup": 1.15, "recover": 1.45, "trauma": 1.5, "posture": 1.35, "topple": 1.35, "knockback": 1.35, "stamina": 1.6}, "lunge_speed": 7.0, "lunge_time": 0.26, "trample": TRAMPLE},
}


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
## Solo en neutro intervienen el hombro de la vara o la postura agachada.
static func directed_cut(kind: int, move: Vector2, running: bool, lead: int, crouched: bool) -> int:
	var cut := classify(move, running)
	# El escudo solo golpea de frente; en carrera, carga.
	if kind == Kind.BASH:
		return Cut.THRUST if cut == Cut.THRUST else Cut.STRAIGHT
	if cut != Cut.STRAIGHT:
		return cut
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


static func is_weapon(id: StringName) -> bool:
	return WEAPONS.has(id)


## Se maneja con las dos manos, como la vara larga.
static func is_long(id: StringName) -> bool:
	return WEAPONS.has(id) and WEAPONS[id].kind == Kind.STAFF


## `weapon` solo cuenta en los golpes con arma; sin ella, son los de la vara de ese tipo.
static func technique(kind: int, cut: int, crouched := false, aerial := false, stats: CharacterStats = null, weapon: StringName = &"") -> Dictionary:
	var result: Dictionary = _BASE[kind].duplicate()
	result["trample"] = 0.0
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
	var tweak: Dictionary = cuts.get(cut, {})
	for key in tweak:
		if key == "mul":
			for field in tweak["mul"]:
				result[field] = float(result[field]) * float(tweak["mul"][field])
		else:
			result[key] = tweak[key]
	result["kind"] = kind
	result["cut"] = cut
	result["aerial"] = aerial
	result["crouched"] = crouched
	var vertical := vertical_sign(cut)
	if aerial:
		result.merge({"windup": 0.085, "active": 0.21, "recover": 0.30,
			"stamina": 13.0, "posture": 35.0, "topple": 22.0, "knockback": 5.0, "trample": TRAMPLE, "height": 0.68 + vertical * 0.32}, true)
	elif rod and cut == Cut.THRUST:
		# El paso de ambas varas conserva la velocidad de marcha.
		result["recover"] *= 1.3
	elif rod and cut in [Cut.UP, Cut.DOWN]:
		result["posture"] *= 1.2
		result["windup"] *= 1.1
	var sweep := kind == Kind.KICK and crouched and vertical <= 0
	if sweep:
		result["height"] = 0.45
	result["low_attack"] = not aerial and kind == Kind.KICK and (vertical < 0 or sweep)
	result["overhead"] = aerial or (rod and vertical < 0)
	# El mismo reloj controla tanto la pose como los contactos.
	if stats:
		var speed := stats.melee_speed_multiplier()
		for phase in ["windup", "active", "recover"]:
			result[phase] /= speed
		var power := stats.melee_power_multiplier()
		result["trauma"] *= power
		result["knockback"] *= power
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


## Centro del puño o del pie en metros locales (+Z hacia delante). El arco
## sirve tanto al IK como a las consultas de contacto de física.
static func limb_path(tech: Dictionary, side: int, progress: float) -> Vector3:
	var kick: bool = tech.kind == Kind.KICK
	var across := float(travel_sign(tech.cut))
	var vertical := float(vertical_sign(tech.cut))
	var lateral := across != 0.0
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
