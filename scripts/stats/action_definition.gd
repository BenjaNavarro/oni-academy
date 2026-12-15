extends Resource
class_name ActionDefinition
## Relaciona una acción con los atributos que reducen su costo. El costo base
## sigue en los ajustes del jugador y corresponde a un personaje de nivel 0.

@export var action_name: StringName
@export var primary_attribute: StringName
@export var secondary_attribute: StringName
## Fracción máxima del costo que el dominio puede ahorrar.
@export_range(0.0, 1.0, 0.05) var maximum_cost_reduction := 0.30
## Peso del atributo principal frente al secundario.
@export_range(0.0, 1.0, 0.05) var primary_weight := 0.7
## Experiencia base al ejecutar la acción con dificultad adecuada.
@export var xp_reward := 1.0
