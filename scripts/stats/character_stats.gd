extends RefCounted
## Estadísticas de un personaje: atributos con progresión y su efecto sobre el
## costo de las acciones y los recursos. No depende de Player, así que jugadores,
## NPC y bots comparten las mismas reglas. Una instancia por personaje.

const Catalog = preload("res://scripts/stats/stats_catalog.gd")
const AttributeState = preload("res://scripts/stats/attribute_state.gd")

signal changed

var _attributes := {}  # StringName -> AttributeState
var _actions := {}     # StringName -> ActionDefinition


## `initial_levels`: id de atributo -> nivel (los no indicados parten de 0).
## Con todos los atributos en 0, cost_factor() y los multiplicadores valen 1.
func _init(initial_levels: Dictionary = {}, attribute_defs: Dictionary = {}, action_defs: Dictionary = {}) -> void:
	var attr_defs := attribute_defs if not attribute_defs.is_empty() else Catalog.attribute_definitions()
	_actions = action_defs if not action_defs.is_empty() else Catalog.action_definitions()
	for id in attr_defs:
		_attributes[id] = AttributeState.new(attr_defs[id], float(initial_levels.get(id, 0.0)))


func has_attribute(id: StringName) -> bool:
	return _attributes.has(id)


func attribute_ids() -> Array:
	return _attributes.keys()


func level(id: StringName) -> float:
	return _attributes[id].level if _attributes.has(id) else 0.0


## Aprovechamiento 0..1 del atributo; un id desconocido no aporta nada.
func efficiency(id: StringName) -> float:
	return _attributes[id].efficiency() if _attributes.has(id) else 0.0


func describe(id: StringName) -> String:
	return Catalog.describe_level(level(id))


## Multiplicador del costo base de una acción. Una acción sin definición no se modifica.
func cost_factor(action: StringName) -> float:
	var def = _actions.get(action)
	if def == null:
		return 1.0
	var primary := efficiency(def.primary_attribute)
	var blended := primary
	if def.secondary_attribute != &"":
		blended = def.primary_weight * primary + (1.0 - def.primary_weight) * efficiency(def.secondary_attribute)
	return 1.0 - def.maximum_cost_reduction * blended


func max_stamina_multiplier() -> float:
	return 1.0 + Catalog.STAMINA_MAX_BONUS * efficiency(&"resistencia")


func stamina_recovery_multiplier() -> float:
	return 1.0 + Catalog.STAMINA_RECOVERY_BONUS * efficiency(&"resistencia")


func vitality_multiplier() -> float:
	return 1.0 + Catalog.VITALITY_MAX_BONUS * efficiency(&"resistencia")


func trauma_recovery_multiplier() -> float:
	return 1.0 + Catalog.TRAUMA_RECOVERY_BONUS * efficiency(&"resistencia")


func wake_ratio() -> float:
	return Catalog.WAKE_RATIO_BASE + Catalog.WAKE_RATIO_MENTALITY_BONUS * efficiency(&"mentalidad")


func posture_max_multiplier() -> float:
	return 1.0 + Catalog.POSTURE_MAX_BONUS * efficiency(&"fuerza")


func carry_capacity_multiplier() -> float:
	return 1.0 + Catalog.CARRY_CAPACITY_BONUS * efficiency(&"fuerza")


func posture_recovery_multiplier() -> float:
	return 1.0 + Catalog.POSTURE_RECOVERY_BONUS * efficiency(&"agilidad")


func melee_speed_multiplier() -> float:
	return 1.0 + 0.16 * efficiency(&"agilidad") + 0.20 * efficiency(&"cuerpo_a_cuerpo") + 0.06 * efficiency(&"fuerza")


## Daño y empuje de los golpes propios.
func melee_power_multiplier() -> float:
	return 1.0 + Catalog.MELEE_POWER_BONUS * efficiency(&"fuerza")


## Divide la carga de un arma cuerpo a cuerpo (ver melee_catalog.gd).
func weapon_load_relief() -> float:
	return 1.0 + Catalog.WEAPON_LOAD_RELIEF * efficiency(&"fuerza")


## Factor sobre el costo de cualquier acción, aparte del dominio de cada una.
func stamina_cost_factor() -> float:
	return 1.0 - Catalog.STAMINA_COST_REDUCTION * efficiency(&"resistencia")


func sprint_speed_multiplier() -> float:
	return 1.0 + Catalog.SPRINT_SPEED_BONUS * efficiency(&"atleticismo")


## Aceleración y giro en el suelo.
func traction_multiplier() -> float:
	return 1.0 + Catalog.TRACTION_BONUS * efficiency(&"agilidad")


## Factor sobre la espera que sigue a una esquiva.
func dodge_recovery_factor() -> float:
	return 1.0 - Catalog.DODGE_RECOVERY_REDUCTION * efficiency(&"agilidad")


## Factor sobre las consecuencias de una caída.
func fall_damage_factor() -> float:
	return 1.0 - Catalog.FALL_DAMAGE_REDUCTION * efficiency(&"acrobacias")


# --- COMBATE ---

## Postura que quitan los golpes propios.
func posture_damage_multiplier() -> float:
	return 1.0 + Catalog.POSTURE_DAMAGE_BONUS * efficiency(&"cuerpo_a_cuerpo")


## Factor sobre la postura que cuesta parar un golpe con la guardia.
func guard_loss_factor() -> float:
	return 1.0 - Catalog.GUARD_LOSS_REDUCTION * efficiency(&"cuerpo_a_cuerpo")


func parry_window_multiplier() -> float:
	return 1.0 + Catalog.PARRY_WINDOW_BONUS * efficiency(&"cuerpo_a_cuerpo")


func gun_spread_factor() -> float:
	return 1.0 - Catalog.GUN_SPREAD_REDUCTION * efficiency(&"armas_de_fuego")


func reload_factor() -> float:
	return 1.0 - Catalog.RELOAD_REDUCTION * efficiency(&"armas_de_fuego")


## Lo deprisa que se lleva el arma al ojo.
func aim_speed_multiplier() -> float:
	return 1.0 + Catalog.AIM_SPEED_BONUS * efficiency(&"armas_de_fuego")


func grenade_reach_multiplier() -> float:
	return 1.0 + Catalog.GRENADE_REACH_BONUS * efficiency(&"armas_de_fuego")


## A qué parte de la distancia normal se le oye.
func noise_factor() -> float:
	return 1.0 - Catalog.NOISE_REDUCTION * efficiency(&"sigilo")


## Con qué rapidez, respecto de lo normal, lo reconoce quien lo ve.
func notice_factor() -> float:
	return 1.0 - Catalog.NOTICE_REDUCTION * efficiency(&"sigilo")


func grenade_radius_multiplier() -> float:
	return 1.0 + Catalog.GRENADE_RADIUS_BONUS * efficiency(&"armas_de_fuego")


## Factor sobre los puntos que pierde la armadura por lo que detiene.
func armor_wear_factor() -> float:
	return 1.0 - Catalog.ARMOR_WEAR_REDUCTION * efficiency(&"armaduras")


func armor_load_factor() -> float:
	return 1.0 - Catalog.ARMOR_LOAD_REDUCTION * efficiency(&"armaduras")


func armor_melee_multiplier() -> float:
	return 1.0 + Catalog.ARMOR_MELEE_BONUS * efficiency(&"armaduras")


## Fija el nivel de un atributo, sin experiencia de por medio (mejoras de las arenas).
func set_level(id: StringName, value: float) -> void:
	if not _attributes.has(id) or is_equal_approx(_attributes[id].level, maxf(value, 0.0)):
		return
	_attributes[id].start_at(value)
	changed.emit()


## Entrena un atributo. `learning_multiplier` agrupa bonificaciones externas
## (conocimiento teórico, entrenamiento especializado). Devuelve los niveles ganados.
func train(id: StringName, amount: float, difficulty: int = Catalog.Difficulty.ADEQUATE, learning_multiplier := 1.0) -> float:
	if not _attributes.has(id):
		return 0.0
	var gained: float = _attributes[id].add_xp(amount * Catalog.DIFFICULTY_XP[difficulty], learning_multiplier)
	if gained > 0.0:
		changed.emit()
	return gained


## Registra la experiencia de una acción: 100 % al principal y 50 % al secundario.
func register_action(action: StringName, difficulty: int = Catalog.Difficulty.ADEQUATE, learning_multiplier := 1.0) -> void:
	var def = _actions.get(action)
	if def == null:
		return
	train(def.primary_attribute, def.xp_reward, difficulty, learning_multiplier)
	if def.secondary_attribute != &"":
		train(def.secondary_attribute, def.xp_reward * 0.5, difficulty, learning_multiplier)


## Pérdida por inactividad de un atributo; respeta el nivel consolidado.
func detrain(id: StringName, amount: float) -> float:
	if not _attributes.has(id):
		return 0.0
	var lost: float = _attributes[id].detrain(amount)
	if lost > 0.0:
		changed.emit()
	return lost
