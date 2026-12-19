extends RefCounted
## Definiciones de objetos del inventario. Pesos en kilogramos, valores iniciales para balancear.
## Las armas usan el mismo id que su acción de selección en weapon_controller.gd.

enum Kind { WEAPON }

## Niveles de carga según la fracción de la capacidad ocupada. Por ahora solo se
## informan: el efecto sobre la movilidad y la estamina queda para más adelante.
enum Load { LIGHT, MEDIUM, HEAVY, OVERLOADED }

## [nivel, fracción máxima de la capacidad, nombre], en orden ascendente.
const LOAD_THRESHOLDS := [
	[Load.LIGHT, 0.40, "Ligera"],
	[Load.MEDIUM, 0.70, "Media"],
	[Load.HEAVY, 1.00, "Pesada"],
]
const OVERLOADED_NAME := "Sobrecarga"

## id -> {name, weight, kind, stack}
const ITEMS := {
	&"pistol": {"name": "Pistola", "weight": 0.9, "kind": Kind.WEAPON, "stack": 1},
	&"rifle": {"name": "Rifle semiautomático", "weight": 3.8, "kind": Kind.WEAPON, "stack": 1},
	&"baton": {"name": "Vara corta", "weight": 0.6, "kind": Kind.WEAPON, "stack": 1},
	&"staff": {"name": "Vara larga", "weight": 1.8, "kind": Kind.WEAPON, "stack": 1},
}


static func has(id: StringName) -> bool:
	return ITEMS.has(id)


static func weight(id: StringName) -> float:
	return float(ITEMS[id].weight) if ITEMS.has(id) else 0.0


static func display_name(id: StringName) -> String:
	return ITEMS[id].name if ITEMS.has(id) else String(id)


static func stack_limit(id: StringName) -> int:
	return int(ITEMS[id].stack) if ITEMS.has(id) else 0


static func load_level(ratio: float) -> int:
	for row in LOAD_THRESHOLDS:
		if ratio <= row[1]:
			return row[0]
	return Load.OVERLOADED


static func load_name(level: int) -> String:
	for row in LOAD_THRESHOLDS:
		if row[0] == level:
			return row[2]
	return OVERLOADED_NAME
