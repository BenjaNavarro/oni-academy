extends RefCounted
## Definiciones por defecto de atributos y acciones. Valores iniciales para balancear.

const AttrDef = preload("res://scripts/stats/attribute_definition.gd")
const ActionDef = preload("res://scripts/stats/action_definition.gd")

enum Difficulty { TRIVIAL, EASY, ADEQUATE, CHALLENGING, EXCEPTIONAL }

## Experiencia obtenida según la dificultad relativa de la actividad.
const DIFFICULTY_XP := {
	Difficulty.TRIVIAL: 0.01,
	Difficulty.EASY: 0.25,
	Difficulty.ADEQUATE: 1.0,
	Difficulty.CHALLENGING: 1.25,
	Difficulty.EXCEPTIONAL: 1.5,
}

## Efecto de Resistencia sobre los recursos (fracción extra con aprovechamiento 100 %).
const STAMINA_MAX_BONUS := 0.5
const STAMINA_RECOVERY_BONUS := 0.5
## Resistencia aumenta la vitalidad máxima y la recuperación de trauma.
const VITALITY_MAX_BONUS := 0.3
const TRAUMA_RECOVERY_BONUS := 0.5
## Mentalidad adelanta el despertar: umbral de trauma tolerado para recuperar la conciencia.
const WAKE_RATIO_BASE := 0.6
const WAKE_RATIO_MENTALITY_BONUS := 0.3
## Fuerza aumenta la postura máxima; Agilidad acelera su recuperación.
const POSTURE_MAX_BONUS := 0.3
const POSTURE_RECOVERY_BONUS := 0.5
## Fuerza aumenta la carga que se lleva sin sobrecarga.
const CARRY_CAPACITY_BONUS := 0.6
## Acrobacias reduce el daño y la pérdida de postura por caídas.
const FALL_DAMAGE_REDUCTION := 0.5
## Fuerza aumenta el daño y el empuje de los golpes: +40 % en el nivel 50.
const MELEE_POWER_BONUS := 0.72
## Fuerza compensa la carga del arma (su peso y su balance). Cuanto más pesada, más se
## nota: en el nivel 50 la alabarda tarda casi un tercio menos; la daga, apenas un 5 %.
const WEAPON_LOAD_RELIEF := 1.5
## Resistencia abarata todas las acciones: −30 % en el nivel 50.
const STAMINA_COST_REDUCTION := 0.54
## Atleticismo aumenta la velocidad máxima del sprint: +20 % en el nivel 50.
const SPRINT_SPEED_BONUS := 0.3
## Agilidad arranca y gira antes (+50 % en el nivel 50) y acorta la espera tras una
## esquiva (−50 %).
const TRACTION_BONUS := 1.0
const DODGE_RECOVERY_REDUCTION := 1.0

## Cuerpo a cuerpo rompe antes la postura ajena, cuida la propia al cubrirse y alarga la
## ventana del parry: +30 %, −25 % y +25 % en el nivel 50.
const POSTURE_DAMAGE_BONUS := 0.6
const GUARD_LOSS_REDUCTION := 0.5
const PARRY_WINDOW_BONUS := 0.5
## Armas de fuego: −50 % de dispersión, −35 % de recarga, +50 % al llevarse la mira al ojo y,
## con las granadas, +30 % de alcance y +20 % de radio en el nivel 50.
const GUN_SPREAD_REDUCTION := 0.9
const RELOAD_REDUCTION := 0.63
const AIM_SPEED_BONUS := 0.9
const GRENADE_REACH_BONUS := 0.54
const GRENADE_RADIUS_BONUS := 0.36
## Armaduras: las piezas se gastan un 40 % menos, pesan la mitad y paran un 30 % más de los
## golpes cuerpo a cuerpo en el nivel 50.
const ARMOR_WEAR_REDUCTION := 0.72
const ARMOR_LOAD_REDUCTION := 0.9
const ARMOR_MELEE_BONUS := 0.54

## Sigilo: los pasos se oyen un 36 % más cerca y tardan un 33 % más en reconocerte en el
## nivel 50.
const NOISE_REDUCTION := 0.72
const NOTICE_REDUCTION := 0.5

## [id, nombre, rama, K]
const _ATTRIBUTES := [
	[&"fuerza", "Fuerza", &"fisico", 40.0],
	[&"agilidad", "Agilidad", &"fisico", 50.0],
	[&"resistencia", "Resistencia", &"fisico", 40.0],
	[&"sigilo", "Sigilo", &"destreza", 50.0],
	[&"cuerpo_a_cuerpo", "Cuerpo a cuerpo", &"destreza", 50.0],
	[&"armas_de_fuego", "Armas de fuego", &"destreza", 40.0],
	[&"armaduras", "Armaduras", &"destreza", 40.0],
	[&"acrobacias", "Acrobacias", &"destreza", 60.0],
	[&"atleticismo", "Atleticismo", &"destreza", 25.0],
	[&"parkour", "Parkour", &"destreza", 60.0],
	[&"percepcion", "Percepción", &"inteligencia", 75.0],
	[&"mentalidad", "Mentalidad", &"inteligencia", 80.0],
	[&"arcanos", "Arcanos", &"inteligencia", 100.0],
]

## [acción, atributo principal, atributo secundario]
const _ACTIONS := [
	[&"throw_object", &"fuerza", &"atleticismo"],
	[&"jump", &"atleticismo", &""],
	[&"charged_jump", &"atleticismo", &"fuerza"],
	[&"bunny_hop", &"atleticismo", &"agilidad"],
	[&"dodge", &"acrobacias", &"agilidad"],
	[&"dash", &"acrobacias", &"agilidad"],
	[&"roll", &"acrobacias", &"agilidad"],
	[&"air_flip", &"acrobacias", &""],
	[&"slide", &"atleticismo", &""],
	[&"wall_run", &"parkour", &"agilidad"],
	[&"hook", &"parkour", &"fuerza"],
	[&"wall_jump", &"parkour", &"fuerza"],
	[&"climb", &"parkour", &"fuerza"],
	[&"ledge_hang", &"parkour", &"fuerza"],
	[&"melee_weapon", &"cuerpo_a_cuerpo", &"fuerza"],
	[&"melee_punch", &"cuerpo_a_cuerpo", &"fuerza"],
	[&"melee_kick", &"cuerpo_a_cuerpo", &"agilidad"],
	[&"melee_block", &"cuerpo_a_cuerpo", &"resistencia"],
]

## [nivel mínimo, descripción] en orden ascendente.
const _DESCRIPTIONS := [
	[0.0, "Deficiente"], [10.0, "Pobre"], [20.0, "Mediocre"], [30.0, "Regular"],
	[40.0, "Decente"], [50.0, "Buena"], [70.0, "Alta"], [100.0, "Excelente"],
	[150.0, "Excepcional"], [250.0, "Extraordinaria"], [500.0, "Prodigiosa"],
	[1000.0, "Legendaria"],
]


static func attribute_definitions() -> Dictionary:
	var result := {}
	for row in _ATTRIBUTES:
		var def := AttrDef.new()
		def.attribute_id = row[0]
		def.display_name = row[1]
		def.branch = row[2]
		def.efficiency_factor = row[3]
		result[row[0]] = def
	return result


static func action_definitions() -> Dictionary:
	var result := {}
	for row in _ACTIONS:
		var def := ActionDef.new()
		def.action_name = row[0]
		def.primary_attribute = row[1]
		def.secondary_attribute = row[2]
		result[row[0]] = def
	return result


static func describe_level(level: float) -> String:
	var label: String = _DESCRIPTIONS[0][1]
	for row in _DESCRIPTIONS:
		if level >= row[0]:
			label = row[1]
	return label
