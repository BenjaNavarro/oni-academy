extends Resource
class_name AttributeDefinition
## Curvas de progresión de un atributo entrenable. Sin nivel máximo: la dificultad
## de subir crece y el beneficio de cada nivel decrece (soft cap).

@export var attribute_id: StringName
@export var display_name := ""
## fisico, destreza o inteligencia.
@export var branch: StringName = &"fisico"

@export_group("Progresión")
## XP necesaria para pasar del nivel 0 al 1.
@export var base_xp := 100.0
## Nivel en el que el costo de XP se multiplica por 2^exponente.
@export var xp_growth := 50.0
@export var xp_exponent := 2.0

@export_group("Rendimiento")
## K: nivel en el que se alcanza el 50 % del beneficio potencial.
@export var efficiency_factor := 50.0

@export_group("Memoria")
## Fracción de lo ganado sobre la base que se conserva al desentrenar.
@export_range(0.0, 1.0, 0.05) var retention_ratio := 0.4
## Multiplicador de XP al recuperar niveles ya alcanzados antes.
@export var relearning_multiplier := 3.0


## XP para subir un nivel entero desde `level`.
func get_required_xp(level: float) -> float:
	return base_xp * pow(1.0 + maxf(level, 0.0) / maxf(xp_growth, 0.001), xp_exponent)


## Fracción 0..1 del beneficio potencial que se aprovecha: N / (N + K).
func get_efficiency(level: float) -> float:
	var n := maxf(level, 0.0)
	return n / maxf(n + efficiency_factor, 0.001)
