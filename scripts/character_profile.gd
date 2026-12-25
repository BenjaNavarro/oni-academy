# character_profile.gd
extends Resource
class_name CharacterProfile

@export var profile_name: String = "Human"

# Movimiento
@export var walk_speed: float = 5.0
@export var sprint_max_speed: float = 10.0

# Salto
@export var jump_min_force: float = 3.0
@export var jump_max_force: float = 6.0
@export var jump_charge_rate: float = 1.0
@export var jump_max_charge: float = 1.0
@export var can_long_jump: bool = false
@export var long_jump_force: float = 0.0

# Stamina
@export var max_stamina: float = 100.0

# Concentración (habilidades)
@export var max_concentration: float = 100.0

# Vitalidad
@export var max_vitality: float = 100.0

# Postura
@export var max_posture: float = 100.0

# Equilibrio
@export var max_balance: float = 100.0

# Inventario
@export var carry_capacity: float = 25.0
## Objetos iniciales (id -> cantidad). Vacío = los del Player.
@export var starting_items: Dictionary = {}
## Nivel inicial por atributo (id -> nivel), p. ej. { &"acrobacias": 40.0 }.
## Los atributos omitidos parten de 0. Ver scripts/stats/stats_catalog.gd.
@export var attribute_levels: Dictionary = {}
