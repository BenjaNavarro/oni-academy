extends RefCounted
## Definiciones de objetos del inventario. Pesos en kilogramos, valores iniciales para balancear.
## Las armas usan el mismo id que su acción de selección en weapon_controller.gd. De las que se
## pueden llevar en las dos manos caben dos.

enum Kind { WEAPON, CONTAINER, SUPPLY, ARMOR }

## Niveles de carga según la fracción de la capacidad ocupada.
enum Load { LIGHT, MEDIUM, HEAVY, OVERLOADED }

## Efectos de la carga sobre el personaje; columnas de LOAD_EFFECTS.
enum Effect { SPEED = 1, JUMP = 2, STAMINA_COST = 3, STAMINA_RECOVERY = 4 }
## [fracción de la capacidad, velocidad, salto, costo de estamina, recuperación de
## estamina]. Entre filas se interpola; más allá de la última, se mantiene. Hasta
## carga ligera no hay efecto. Con sobrecarga, además, no se puede esprintar.
const LOAD_EFFECTS := [
	[0.40, 1.00, 1.00, 1.00, 1.00],
	[0.70, 0.92, 0.95, 1.15, 0.90],
	[1.00, 0.80, 0.85, 1.35, 0.75],
	[1.50, 0.50, 0.60, 1.80, 0.50],
]

## [nivel, fracción máxima de la capacidad, nombre], en orden ascendente.
const LOAD_THRESHOLDS := [
	[Load.LIGHT, 0.40, "Ligera"],
	[Load.MEDIUM, 0.70, "Media"],
	[Load.HEAVY, 1.00, "Pesada"],
]
const OVERLOADED_NAME := "Sobrecarga"

## `balance` es la distancia en metros del agarre principal al centro de masa.
## Los contenedores suman `capacity` kg. Las armas `heavy` frenan el giro (turn_weight.gd)
## y en el mapa de movimiento no se guardan: solo van en las manos.
const ITEMS := {
	&"pistol": {"name": "Pistola", "weight": 0.9, "kind": Kind.WEAPON, "stack": 2},
	&"rifle": {"name": "Rifle semiautomático", "weight": 3.8, "kind": Kind.WEAPON, "stack": 1},
	&"baton": {"name": "Maza", "weight": 0.9, "balance": 0.40, "kind": Kind.WEAPON, "stack": 2},
	&"staff": {"name": "Montante", "weight": 2.6, "balance": 0.42, "kind": Kind.WEAPON, "stack": 1, "heavy": true},
	# En la arena con bots y en el mapa de movimiento. El peso y el balance también marcan el ritmo del golpe.
	&"knife": {"name": "Daga", "weight": 0.3, "balance": 0.10, "kind": Kind.WEAPON, "stack": 2},
	&"katana": {"name": "Katana", "weight": 1.2, "balance": 0.36, "kind": Kind.WEAPON, "stack": 2},
	&"quarterstaff": {"name": "Bastón", "weight": 1.5, "balance": 0.34, "kind": Kind.WEAPON, "stack": 1},
	# El balance cerca de la mano la hace tan rápida como la katana.
	&"longsword": {"name": "Espada de dos manos", "weight": 1.5, "balance": 0.248, "kind": Kind.WEAPON, "stack": 1},
	&"luma": {"name": "Luma", "weight": 0.7, "balance": 0.28, "kind": Kind.WEAPON, "stack": 2},
	&"cleaver": {"name": "Cuchilla", "weight": 0.8, "balance": 0.22, "kind": Kind.WEAPON, "stack": 2},
	&"vibro": {"name": "Vibrokatana", "weight": 1.2, "balance": 0.36, "kind": Kind.WEAPON, "stack": 1},
	&"hammer": {"name": "Alabarda", "weight": 2.8, "balance": 0.90, "kind": Kind.WEAPON, "stack": 1, "heavy": true},
	# En la arena de armas y en el mapa de movimiento.
	&"shotgun": {"name": "Escopeta", "weight": 3.5, "kind": Kind.WEAPON, "stack": 1},
	&"carbine": {"name": "Carabina", "weight": 2.7, "kind": Kind.WEAPON, "stack": 1},
	&"lever": {"name": "Carabina de palanca", "weight": 3.1, "kind": Kind.WEAPON, "stack": 1},
	&"crossbow": {"name": "Ballesta", "weight": 3.4, "kind": Kind.WEAPON, "stack": 1},
	&"longbow": {"name": "Arco", "weight": 1.2, "kind": Kind.WEAPON, "stack": 1},
	&"smg": {"name": "Subfusil", "weight": 2.5, "kind": Kind.WEAPON, "stack": 1},
	&"launcher": {"name": "Lanzagranadas", "weight": 5.0, "kind": Kind.WEAPON, "stack": 1},
	&"rail": {"name": "Riel", "weight": 6.0, "kind": Kind.WEAPON, "stack": 1},
	# Solo en el mapa de movimiento.
	&"redeemer": {"name": "Redentor", "weight": 10.0, "kind": Kind.WEAPON, "stack": 1, "heavy": true},
	&"minigun": {"name": "Minigun", "weight": 28.0, "kind": Kind.WEAPON, "stack": 1, "heavy": true},
	&"grenade": {"name": "Granada", "weight": 0.4, "kind": Kind.SUPPLY, "stack": 6},
	# Van en la mano secundaria (ver off_hand.gd).
	&"shield": {"name": "Escudo", "weight": 3.5, "kind": Kind.WEAPON, "stack": 1},
	&"riot_shield": {"name": "Escudo antidisturbios", "weight": 2.6, "kind": Kind.WEAPON, "stack": 1},
	&"rope": {"name": "Cuerda con gancho", "weight": 1.6, "kind": Kind.SUPPLY, "stack": 1},
	&"backpack": {"name": "Mochila", "weight": 1.4, "kind": Kind.CONTAINER, "stack": 1, "capacity": 15.0},
	# Suministros. La munición es de un tipo de arma (`ammo` en gun_catalog.gd).
	&"bandage": {"name": "Venda", "weight": 0.05, "kind": Kind.SUPPLY, "stack": 20},
	&"medkit": {"name": "Botiquín", "weight": 0.6, "kind": Kind.SUPPLY, "stack": 3},
	&"pistol_ammo": {"name": "Munición de pistola", "weight": 0.012, "kind": Kind.SUPPLY, "stack": 120},
	&"rifle_ammo": {"name": "Munición de rifle", "weight": 0.025, "kind": Kind.SUPPLY, "stack": 90},
	&"shells": {"name": "Cartuchos", "weight": 0.045, "kind": Kind.SUPPLY, "stack": 48},
	&"bolts": {"name": "Virotes", "weight": 0.05, "kind": Kind.SUPPLY, "stack": 30},
	&"arrows": {"name": "Flechas", "weight": 0.03, "kind": Kind.SUPPLY, "stack": 48},
	&"cells": {"name": "Celdas de riel", "weight": 0.12, "kind": Kind.SUPPLY, "stack": 24},
	&"bombs": {"name": "Granadas de lanzador", "weight": 0.23, "kind": Kind.SUPPLY, "stack": 24},
	&"belt": {"name": "Cinta de minigun", "weight": 0.012, "kind": Kind.SUPPLY, "stack": 450},
	&"missiles": {"name": "Misiles", "weight": 1.8, "kind": Kind.SUPPLY, "stack": 3},
	# Armadura: no se guarda, se lleva puesta (ver scripts/player/armor/).
	&"cap": {"name": "Casco ligero", "weight": 0.6, "kind": Kind.ARMOR, "stack": 1},
	&"vest": {"name": "Chaleco", "weight": 3.0, "kind": Kind.ARMOR, "stack": 1},
	&"bracers": {"name": "Brazales", "weight": 0.8, "kind": Kind.ARMOR, "stack": 1},
	&"kneepads": {"name": "Rodilleras", "weight": 0.8, "kind": Kind.ARMOR, "stack": 1},
	&"helm": {"name": "Yelmo", "weight": 2.2, "kind": Kind.ARMOR, "stack": 1},
	&"plate": {"name": "Coraza", "weight": 8.0, "kind": Kind.ARMOR, "stack": 1},
	&"pauldrons": {"name": "Hombreras", "weight": 3.0, "kind": Kind.ARMOR, "stack": 1},
	&"greaves": {"name": "Grebas", "weight": 3.2, "kind": Kind.ARMOR, "stack": 1},
	&"barrier": {"name": "Barrera de energía", "weight": 1.5, "kind": Kind.ARMOR, "stack": 1},
	# Lastre para probar la carga en el mapa.
	&"sandbag": {"name": "Saco de arena", "weight": 8.0, "kind": Kind.SUPPLY, "stack": 4},
}

## Huecos de equipo del menú, en orden: [id del objeto, etiqueta del hueco].
## Lo que no tiene hueco va dentro de la mochila.
const EQUIPMENT := [
	[&"backpack", "Mochila"],
	[&"rifle", "Arma principal"],
	[&"staff", "Arma larga"],
	[&"pistol", "Pistola"],
	[&"baton", "Cuerpo a cuerpo"],
	[&"shield", "Escudo"],
]


static func has(id: StringName) -> bool:
	return ITEMS.has(id)


static func weight(id: StringName) -> float:
	return float(ITEMS[id].weight) if ITEMS.has(id) else 0.0


static func display_name(id: StringName) -> String:
	return ITEMS[id].name if ITEMS.has(id) else String(id)


static func kind(id: StringName) -> int:
	return int(ITEMS[id].kind) if ITEMS.has(id) else -1


static func is_equipment(id: StringName) -> bool:
	for slot in EQUIPMENT:
		if slot[0] == id:
			return true
	return false


static func capacity_bonus(id: StringName) -> float:
	return float(ITEMS[id].get("capacity", 0.0)) if ITEMS.has(id) else 0.0


static func is_heavy(id: StringName) -> bool:
	return ITEMS.has(id) and ITEMS[id].get("heavy", false)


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


## Factor de un efecto de la carga para la fracción de capacidad ocupada.
static func load_effect(ratio: float, effect: Effect) -> float:
	var first: Array = LOAD_EFFECTS[0]
	if ratio <= first[0]:
		return first[effect]
	for i in range(1, LOAD_EFFECTS.size()):
		var row: Array = LOAD_EFFECTS[i]
		if ratio <= row[0]:
			var previous: Array = LOAD_EFFECTS[i - 1]
			return lerpf(previous[effect], row[effect], inverse_lerp(previous[0], row[0], ratio))
	return LOAD_EFFECTS[-1][effect]
