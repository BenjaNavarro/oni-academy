extends Node3D
## Dos equipos en la arena configurable: quién va con quién, dónde está la base de cada uno,
## con qué parte la tropa y la escuadra que da las órdenes (squad.gd). El tuyo es el 0.

const Rules = preload("res://scripts/arena/arena_rules.gd")
const Bots = preload("res://scripts/bots/bot_catalog.gd")
const Look = preload("res://scripts/character/character_look.gd")
const Squad = preload("res://scripts/arena/squad.gd")
const Band = preload("res://scripts/arena/team_band.gd")
const TeamBrain = preload("res://scripts/arena/team_brain.gd")
const SoldierBrain = preload("res://scripts/arena/soldier_brain.gd")

const COLORS: Array[Color] = [Color("4aa3ea"), Color("e4583c")]
const NAMES: Array[String] = ["Azul", "Rojo"]
## Los bots tienen nombre; la tropa se llama como su equipo de combate.
const CAPTAINS: Array[String] = ["Ren", "Kaede", "Sora", "Daichi", "Mika", "Jiro", "Yumi"]
## Con qué parte cada clase de tropa. Es todo lo que tiene: no compra mejoras ni usa poderes.
const TROOPS := {
	&"escudero": {"name": "Escudero", "items": {&"baton": 1, &"shield": 1}, "weapon": &"baton"},
	&"piquero": {"name": "Piquero", "items": {&"quarterstaff": 1}, "weapon": &"quarterstaff"},
	&"espadachin": {"name": "Espadachín", "items": {&"longsword": 1}, "weapon": &"longsword"},
	&"fusilero": {"name": "Fusilero", "items": {&"carbine": 1}, "weapon": &"carbine"},
	&"asaltante": {"name": "Asaltante", "items": {&"smg": 1, &"grenade": 1}, "weapon": &"smg"},
	&"escopetero": {"name": "Escopetero", "items": {&"shotgun": 1}, "weapon": &"shotgun"},
	&"pugil": {"name": "Púgil", "items": {}, "weapon": &"unarmed"},
}
## Qué tropa sale según las armas que haya, en orden.
const MUSTER := {
	Rules.Weapons.ALL: [&"fusilero", &"escudero", &"asaltante"],
	Rules.Weapons.GUNS: [&"fusilero", &"asaltante", &"escopetero"],
	Rules.Weapons.MELEE: [&"escudero", &"piquero", &"espadachin"],
	Rules.Weapons.FISTS: [&"pugil"],
}
## Diferencia de altura (m) con la que dos puntos sirven aún como bases enfrentadas.
const LEVEL := 1.0

var arena: Node3D
var size := 4
var commanded := true
## Dónde está la base de cada equipo.
var bases: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var squads: Array[Squad] = []
## Luchador -> equipo.
var _sides := {}
## Luchador -> clase de tropa; los bots no están.
var _troops := {}


func setup(owner_arena: Node3D, rules: Dictionary) -> void:
	arena = owner_arena
	name = "Teams"
	size = rules.size
	commanded = rules.command
	_sides[arena.get_node(^"Player")] = 0
	for side in 2:
		squads.append(Squad.new(self, side))
	_find_bases()


## Los dos puntos de aparición más alejados entre sí y a la misma altura.
func _find_bases() -> void:
	var places: Array[Vector3] = [arena.get_node(^"PlayerSpawn").position]
	for marker: Marker3D in arena.get_node(^"BotSpawns").get_children():
		places.append(marker.position)
	var far := 0.0
	for a in places:
		for b in places:
			var apart := Vector2(a.x - b.x, a.z - b.z).length()
			if apart > far and absf(a.y - b.y) < LEVEL:
				far = apart
				bases = [a, b]
	# La tuya, la que quede más cerca de donde siempre has empezado.
	if places[0].distance_to(bases[1]) < places[0].distance_to(bases[0]):
		bases.reverse()


# =============================================================================
# QUIÉN VA CON QUIÉN
# =============================================================================

## El bot `index` de la arena: primero van tus compañeros.
func side_of_index(index: int) -> int:
	return 0 if index < size - 1 else 1


## El primero de cada equipo manda; los demás, según las reglas, son tropa.
func is_captain_index(index: int) -> bool:
	return index == 0 or index == size - 1


func is_troop_index(index: int) -> bool:
	return commanded and not is_captain_index(index)


func assign(body: CharacterBody3D, index: int) -> void:
	_sides[body] = side_of_index(index)
	if is_troop_index(index):
		_troops[body] = _troop_of(index)


func _troop_of(index: int) -> StringName:
	var kinds: Array = MUSTER[arena.rules.weapons]
	return kinds[(index - (1 if index < size - 1 else size)) % kinds.size()]


func side(body: Node) -> int:
	return _sides.get(body, -1)


func are_rivals(a: Node, b: Node) -> bool:
	return side(a) != side(b)


func is_troop(body: Node) -> bool:
	return _troops.has(body)


## Nombre y color del bot `index`, para el marcador.
func look_of(index: int) -> Dictionary:
	var color := COLORS[side_of_index(index)]
	if is_troop_index(index):
		return {"name": TROOPS[_troop_of(index)].name, "color": color.darkened(0.3)}
	return {"name": CAPTAINS[index % CAPTAINS.size()], "color": color}


## La tropa va de uniforme.
func character_of(index: int) -> Dictionary:
	return Look.defaults() if is_troop_index(index) else Look.of(index % Look.BOTS + 1)


func make_brain(index: int) -> Node:
	return SoldierBrain.new() if is_troop_index(index) else TeamBrain.new()


## Ya con todos en el mapa.
func enlist() -> void:
	for body: CharacterBody3D in arena.fighters:
		Band.new().setup(body, body._rig(), COLORS[side(body)])
	for i in arena.brains.size():
		squads[side_of_index(i)].enlist(arena.brains[i], is_captain_index(i))


func reset() -> void:
	for squad in squads:
		squad.reset()


func members(which: int) -> Array[CharacterBody3D]:
	return arena.fighters.filter(func(body: CharacterBody3D) -> bool: return side(body) == which)


## Los que siguen peleando.
func standing(which: int) -> int:
	return members(which).filter(func(body: CharacterBody3D) -> bool: return body.vitality.is_conscious()).size()


# =============================================================================
# EN LA PARTIDA
# =============================================================================

func _physics_process(delta: float) -> void:
	if not arena.is_ready or arena.winner:
		return
	for squad in squads:
		squad.tick(delta)


func order_for(brain: Node) -> Dictionary:
	return squads[side(brain.body)].order_for(brain)


## Lo que lleva de más la tropa sobre lo que reparte la arena.
func equip(body: CharacterBody3D) -> void:
	if not is_troop(body):
		return
	var kit: Dictionary = TROOPS[_troops[body]]
	for id: StringName in kit.items:
		body.inventory.add(id, kit.items[id])
		if id in body._weapons.GUNS:
			body._weapons.set_rounds(id, body._weapons.rounds_limit(id))
	body.equip(kit.weapon)


## Aparecen en su mitad del mapa.
func spawns(body: Node, places: Array[Vector3]) -> Array[Vector3]:
	var own := bases[side(body)]
	var other := bases[1 - side(body)]
	var near := places.filter(func(place: Vector3) -> bool: return place.distance_to(own) < place.distance_to(other))
	# El puesto de la bandera se deja libre.
	if near.size() > 2:
		near = near.filter(func(place: Vector3) -> bool: return place.distance_to(own) > 1.5)
	var result: Array[Vector3] = []
	result.assign(near if not near.is_empty() else places)
	return result


## Lo que lleva de ventaja un equipo, para que su capitán sepa si el plan funciona.
func lead(which: int) -> float:
	var kills: Array[int] = [0, 0]
	for body: CharacterBody3D in arena.fighters:
		kills[side(body)] += arena.knockouts[body]
	var ahead := float(kills[which] - kills[1 - which])
	if arena.flags:
		ahead = ahead * 0.5 + 4.0 * (arena.flags.captures[which] - arena.flags.captures[1 - which])
	return ahead
