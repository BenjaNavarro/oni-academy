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
	Abilities.TELEKINESIS, Abilities.HEAL, Abilities.FORCE_SHIELD, Abilities.SUPER_DASH, Abilities.SUPER_REFLEX, Abilities.SUPER_JUMP, Abilities.ACROBATICS]
## Las ramas de combate. Se compran y suben como los atributos.
const COMBAT: Array[StringName] = [&"cuerpo_a_cuerpo", &"armas_de_fuego", &"armaduras", &"sigilo"]
## Lo que se guarda como nivel en las estadísticas del personaje.
const STATS: Array[StringName] = [&"fuerza", &"resistencia", &"atleticismo", &"agilidad", &"cuerpo_a_cuerpo", &"armas_de_fuego", &"armaduras", &"sigilo"]
const ALL: Array[StringName] = [&"fuerza", &"resistencia", &"atleticismo", &"agilidad", &"cuerpo_a_cuerpo", &"armas_de_fuego", &"armaduras", &"sigilo",
	Abilities.LIGHTNING, Abilities.MIND_TRICK, Abilities.INVISIBILITY, Abilities.SHOVE, Abilities.TELEKINESIS, Abilities.HEAL,
	Abilities.FORCE_SHIELD, Abilities.SUPER_DASH, Abilities.SUPER_REFLEX, Abilities.SUPER_JUMP, Abilities.ACROBATICS]
const ATTRIBUTE_RANKS := 5
## Niveles de atributo que sube cada compra. Los topes que anuncia el panel (+40 % de
## daño, −30 % de estamina, 5 m/s) son los de las cinco.
const LEVELS_PER_RANK := 10.0
const ATTRIBUTE_COST := 1
const ABILITY_COST := 2
## Con qué parten todos en las arenas, por debajo de los valores normales de player.gd: más
## lentos, menos ágiles y con menos aguante. Las mejoras suben desde aquí.
const BASE := {
	# Velocidad
	"speed_base": 2.1, "speed_run": 4.2,
	# Agilidad
	"ground_acceleration": 24.0, "sprint_acceleration": 7.5, "ground_turn_acceleration": 9.0,
	"dodge_recovery": 0.10, "posture_recovery_rate": 20.0, "balance_recovery_rate": 20.0,
	# Resistencia
	"max_stamina": 80.0, "stamina_recover_rate": 11.0,
	# Vitalidad
	"max_vitality": 80.0,
}

const ATTRIBUTE_COLOR := Color("7ff3de")
const COMBAT_COLOR := Color("f2b04e")
const NAMES := {&"fuerza": "Fuerza", &"resistencia": "Resistencia", &"atleticismo": "Velocidad", &"agilidad": "Agilidad",
	&"cuerpo_a_cuerpo": "Cuerpo a cuerpo", &"armas_de_fuego": "Armas de fuego", &"armaduras": "Armaduras", &"sigilo": "Sigilo"}
const SUMMARIES := {
	&"fuerza": "Golpes más fuertes y armas pesadas más rápidas.",
	&"resistencia": "Todo cansa menos y aguantas más.",
	&"atleticismo": "Corres más rápido.",
	&"agilidad": "Arrancas, giras y te recuperas antes.",
	&"cuerpo_a_cuerpo": "Rompes antes su postura y te cubres mejor.",
	&"armas_de_fuego": "Más puntería, recargas antes y granadas más lejos.",
	&"armaduras": "Lo que te pongas dura más y pesa menos.",
	&"sigilo": "Haces menos ruido y tardan más en reconocerte.",
}

## Lo que compran los bots, en orden: se reparten por cuál empiezan y los van subiendo por
## turnos, ahorrando si no les alcanza. Alternan atributos y poderes, para que en una misma
## partida haya bots distintos. El Supersalto no lo usan.
const BOT_MELEE: Array[StringName] = [&"fuerza", Abilities.LIGHTNING, &"resistencia", &"cuerpo_a_cuerpo", Abilities.FORCE_SHIELD,
	&"atleticismo", &"armaduras", Abilities.HEAL, &"agilidad", Abilities.INVISIBILITY, Abilities.SHOVE, Abilities.MIND_TRICK,
	Abilities.SUPER_REFLEX, Abilities.TELEKINESIS, Abilities.SUPER_DASH, Abilities.ACROBATICS, &"sigilo"]
const BOT_GUNS: Array[StringName] = [&"armas_de_fuego", Abilities.LIGHTNING, &"agilidad", Abilities.HEAL, &"resistencia",
	Abilities.TELEKINESIS, &"armaduras", &"atleticismo", Abilities.FORCE_SHIELD, Abilities.MIND_TRICK, &"cuerpo_a_cuerpo", Abilities.ACROBATICS, &"sigilo"]


## Perfiles de progreso (se eligen en Personajes): en qué se especializa cada uno. Va primero
## a lo suyo, hasta el tope, y después a lo de todos. Los bots compran solos; a ti te lo
## ofrece el menú de mejoras.
const BALANCED := &"balanced"
const PROFILES := {
	BALANCED: {"name": "Equilibrado", "hint": "De todo un poco.", "order": []},
	&"warrior": {"name": "Guerrero", "hint": "Fuerza, cuerpo a cuerpo y aguante para ir de frente.",
		"order": [&"fuerza", &"cuerpo_a_cuerpo", &"resistencia", Abilities.SHOVE, &"armaduras"]},
	&"gunner": {"name": "Tirador", "hint": "Puntería y recarga, y piernas para guardar la distancia.",
		"order": [&"armas_de_fuego", &"agilidad", Abilities.SUPER_REFLEX, &"resistencia"]},
	&"acrobat": {"name": "Acróbata", "hint": "Velocidad, saltos y esquivas: que no te alcancen.",
		"order": [Abilities.ACROBATICS, &"atleticismo", &"agilidad", Abilities.SUPER_DASH, Abilities.SUPER_JUMP]},
	&"shadow": {"name": "Sombra", "hint": "Sigilo, invisibilidad y engaños para llegar por la espalda.",
		"order": [&"sigilo", Abilities.INVISIBILITY, &"agilidad", Abilities.MIND_TRICK, &"cuerpo_a_cuerpo"]},
	&"mystic": {"name": "Místico", "hint": "Los poderes antes que los músculos.",
		"order": [Abilities.LIGHTNING, Abilities.TELEKINESIS, Abilities.FORCE_SHIELD, Abilities.HEAL, &"resistencia"]},
	&"guardian": {"name": "Guardián", "hint": "Vida, armaduras y curación: el último en caer.",
		"order": [&"resistencia", &"armaduras", Abilities.FORCE_SHIELD, Abilities.HEAL, &"fuerza"]},
}
## Lo que los bots no saben usar.
const NOT_FOR_BOTS: Array[StringName] = [Abilities.SUPER_JUMP]


## Lo que busca un perfil de entre lo que se ofrece.
static func favorites(profile: StringName, offered: Array[StringName]) -> Array[StringName]:
	var list: Array[StringName] = []
	list.assign(PROFILES.get(profile, PROFILES[BALANCED]).order.filter(func(id: StringName) -> bool: return id in offered))
	return list


## Deja a un personaje con los valores de partida. Antes de que entre en el árbol o de que se
## prepare: su vida y su estamina se llenan al empezar.
static func weaken(body: CharacterBody3D) -> void:
	for field in BASE:
		body.set(field, BASE[field])


## Puntos que vale un marcador, F = derribos − caídas.
static func points_for(score: int) -> int:
	return maxi(score, 0) * POINTS_PER_SCORE


## Las mejoras que sirven con esas reglas: sin armas de fuego o sin armaduras, sus ramas sobran.
static func useful(guns: bool, armor: bool, powers := true) -> Array[StringName]:
	return ALL.filter(func(id: StringName) -> bool:
		if id == &"armas_de_fuego":
			return guns
		if id == &"armaduras":
			return armor
		return powers or not is_ability(id) or id == Abilities.ACROBATICS)


static func is_ability(id: StringName) -> bool:
	return id in ABILITIES


static func max_rank(id: StringName) -> int:
	return Abilities.max_rank(id) if is_ability(id) else ATTRIBUTE_RANKS


static func cost(id: StringName) -> int:
	return ABILITY_COST if is_ability(id) else ATTRIBUTE_COST


static func display_name(id: StringName) -> String:
	return Abilities.NAMES[id] if is_ability(id) else NAMES[id]


static func color(id: StringName) -> Color:
	if is_ability(id):
		return Abilities.COLORS[id]
	return COMBAT_COLOR if id in COMBAT else ATTRIBUTE_COLOR


static func summary(id: StringName) -> String:
	return Abilities.summary(id) if is_ability(id) else SUMMARIES[id]


## Lo que se nota con `rank` compras, en una línea. `start`: nivel del atributo sin ellas.
static func effect(id: StringName, rank: int, start := 0.0) -> String:
	if is_ability(id):
		return Abilities.effect(id, rank)
	var stats := CharacterStats.new({id: start + rank * LEVELS_PER_RANK})
	match id:
		&"fuerza":
			return "Daño y empuje +%s  ·  alabarda −%s de tiempo  ·  postura +%s" % [
				_percent(stats.melee_power_multiplier()), _percent(_strike_time(stats) / _strike_time(null)), _percent(stats.posture_max_multiplier())]
		&"resistencia":
			return "Las acciones gastan −%s  ·  estamina +%s  ·  vida +%s" % [
				_percent(stats.stamina_cost_factor()), _percent(stats.max_stamina_multiplier()), _percent(stats.vitality_multiplier())]
		&"atleticismo":
			return "Sprint hasta %s m/s  ·  saltar gasta −%s" % [
				("%.1f" % (float(BASE.speed_run) * stats.sprint_speed_multiplier())).replace(".", ","), _percent(stats.cost_factor(&"jump"))]
		&"cuerpo_a_cuerpo":
			return "Velocidad +%s  ·  rompes postura +%s  ·  guardia −%s  ·  parry +%s" % [
				_percent(stats.melee_speed_multiplier()), _percent(stats.posture_damage_multiplier()),
				_percent(stats.guard_loss_factor()), _percent(stats.parry_window_multiplier())]
		&"armas_de_fuego":
			return "Dispersión −%s  ·  recarga −%s  ·  apuntas +%s  ·  granadas +%s" % [
				_percent(stats.gun_spread_factor()), _percent(stats.reload_factor()),
				_percent(stats.aim_speed_multiplier()), _percent(stats.grenade_reach_multiplier())]
		&"armaduras":
			return "Se gasta −%s  ·  pesa −%s  ·  contra golpes para +%s" % [
				_percent(stats.armor_wear_factor()), _percent(stats.armor_load_factor()), _percent(stats.armor_melee_multiplier())]
		&"sigilo":
			return "Pasos: se oyen −%s  ·  tardan +%s en reconocerte" % [_percent(stats.noise_factor()), _percent(1.0 / stats.notice_factor())]
	return "Arrancas y giras +%s  ·  golpes +%s  ·  recuperas postura +%s" % [
		_percent(stats.traction_multiplier()), _percent(stats.melee_speed_multiplier()), _percent(stats.posture_recovery_multiplier())]


## Cuánto se aparta un factor de 1: «24 %».
static func _percent(factor: float) -> String:
	return "%d %%" % roundi(absf(factor - 1.0) * 100.0)


## Lo que dura un golpe entero con la alabarda, el arma en la que más se nota la Fuerza (s).
static func _strike_time(stats: CharacterStats) -> float:
	var swing := Strikes.technique(Strikes.Kind.STAFF, Strikes.Cut.RIGHT, false, false, stats, &"hammer")
	return swing.windup + swing.active + swing.recover
