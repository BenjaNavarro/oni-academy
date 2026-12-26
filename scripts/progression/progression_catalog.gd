extends RefCounted
## Mejoras de las arenas: cuántos puntos da el marcador, qué cuesta cada mejora y qué
## se nota en cada nivel. Solo datos y cuentas, para balancear en un sitio.

const CharacterStats = preload("res://scripts/stats/character_stats.gd")
const Abilities = preload("res://scripts/player/abilities/ability_catalog.gd")
const Strikes = preload("res://scripts/player/melee/melee_catalog.gd")

## Puntos por cada derribo que llevas por encima de tus caídas.
const POINTS_PER_SCORE := 1

const ATTRIBUTES: Array[StringName] = [&"fuerza", &"resistencia", &"atleticismo", &"agilidad"]
const ABILITIES: Array[StringName] = [Abilities.LIGHTNING, Abilities.MIND_TRICK, Abilities.INVISIBILITY, Abilities.SHOVE,
	Abilities.TELEKINESIS]
const ALL: Array[StringName] = [&"fuerza", &"resistencia", &"atleticismo", &"agilidad",
	Abilities.LIGHTNING, Abilities.MIND_TRICK, Abilities.INVISIBILITY, Abilities.SHOVE, Abilities.TELEKINESIS]
const ATTRIBUTE_RANKS := 5
## Niveles de atributo que sube cada compra. Los topes que anuncia el panel (+40 % de
## daño, −30 % de estamina, 6 m/s) son los de las cinco.
const LEVELS_PER_RANK := 10.0
const ATTRIBUTE_COST := 1
const ABILITY_COST := 2
## Velocidad del sprint sin mejoras (m/s), para el texto del panel.
const BASE_SPRINT := 5.0

const ATTRIBUTE_COLOR := Color("7ff3de")
const NAMES := {&"fuerza": "Fuerza", &"resistencia": "Resistencia", &"atleticismo": "Velocidad", &"agilidad": "Agilidad"}
const SUMMARIES := {
	&"fuerza": "Golpes más fuertes y armas pesadas más rápidas.",
	&"resistencia": "Todo cansa menos y aguantas más.",
	&"atleticismo": "Corres más rápido.",
	&"agilidad": "Arrancas, giras y te recuperas antes.",
}

## Lo que compran los bots, en orden: se reparten por cuál empiezan y los van subiendo por
## turnos. Sin habilidades por ahora.
const BOT_MELEE: Array[StringName] = [&"fuerza", &"resistencia", &"atleticismo", &"agilidad"]
const BOT_GUNS: Array[StringName] = [&"atleticismo", &"agilidad", &"resistencia"]


## Puntos que vale un marcador, F = derribos − caídas.
static func points_for(score: int) -> int:
	return maxi(score, 0) * POINTS_PER_SCORE


static func is_ability(id: StringName) -> bool:
	return id in ABILITIES


static func max_rank(id: StringName) -> int:
	return Abilities.MAX_RANK if is_ability(id) else ATTRIBUTE_RANKS


static func cost(id: StringName) -> int:
	return ABILITY_COST if is_ability(id) else ATTRIBUTE_COST


static func display_name(id: StringName) -> String:
	return Abilities.NAMES[id] if is_ability(id) else NAMES[id]


static func color(id: StringName) -> Color:
	return Abilities.COLORS[id] if is_ability(id) else ATTRIBUTE_COLOR


static func summary(id: StringName) -> String:
	return Abilities.summary(id) if is_ability(id) else SUMMARIES[id]


## Lo que se nota con `rank` compras, en una línea. `start`: nivel del atributo sin ellas.
static func effect(id: StringName, rank: int, start := 0.0) -> String:
	if is_ability(id):
		return Abilities.effect(id, rank)
	var stats := CharacterStats.new({id: start + rank * LEVELS_PER_RANK})
	match id:
		&"fuerza":
			return "Daño y empuje +%s  ·  mazo −%s de tiempo  ·  postura +%s" % [
				_percent(stats.melee_power_multiplier()), _percent(_strike_time(stats) / _strike_time(null)), _percent(stats.posture_max_multiplier())]
		&"resistencia":
			return "Las acciones gastan −%s  ·  estamina +%s  ·  vida +%s" % [
				_percent(stats.stamina_cost_factor()), _percent(stats.max_stamina_multiplier()), _percent(stats.vitality_multiplier())]
		&"atleticismo":
			return "Sprint hasta %s m/s  ·  saltar gasta −%s" % [
				("%.1f" % (BASE_SPRINT * stats.sprint_speed_multiplier())).replace(".", ","), _percent(stats.cost_factor(&"jump"))]
	return "Arrancas y giras +%s  ·  golpes +%s  ·  recuperas postura +%s" % [
		_percent(stats.traction_multiplier()), _percent(stats.melee_speed_multiplier()), _percent(stats.posture_recovery_multiplier())]


## Cuánto se aparta un factor de 1: «24 %».
static func _percent(factor: float) -> String:
	return "%d %%" % roundi(absf(factor - 1.0) * 100.0)


## Lo que dura un golpe entero con el mazo, el arma en la que más se nota la Fuerza (s).
static func _strike_time(stats: CharacterStats) -> float:
	var swing := Strikes.technique(Strikes.Kind.STAFF, Strikes.Cut.RIGHT, false, false, stats, &"hammer")
	return swing.windup + swing.active + swing.recover
