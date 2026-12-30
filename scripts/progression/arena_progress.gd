extends RefCounted
## Puntos y mejoras de cada luchador de una arena. Los puntos se cobran al caer, según el
## marcador, y lo comprado empieza a valer al reaparecer. Nada se pierde al caer.

const Catalog = preload("res://scripts/progression/progression_catalog.gd")

## Cambiaron los puntos o las mejoras de alguien.
signal changed

## Luchador -> {earned, gifted, spent, ranks, start}.
var _records := {}


## Apunta a un luchador con los niveles que ya trae.
func add(body: CharacterBody3D) -> void:
	var start := {}
	for id in Catalog.STATS:
		start[id] = body.stats.level(id)
	_records[body] = {"earned": 0, "gifted": 0, "spent": 0, "ranks": {}, "start": start}


## Cobra los puntos de `score` (derribos − caídas). Solo cuenta lo que mejora su mejor
## marcador al caer: dejarse caer no da nada, y bajar tampoco quita. Devuelve los nuevos.
func settle(body: CharacterBody3D, score: int) -> int:
	if not _records.has(body):
		return 0
	var record: Dictionary = _records[body]
	var gained := maxi(0, Catalog.points_for(score) - int(record.earned))
	if gained > 0:
		record.earned += gained
		changed.emit()
	return gained


## Los puntos que tendría si cayera con ese marcador.
func expected(body: CharacterBody3D, score: int) -> int:
	if not _records.has(body):
		return 0
	return available(body) + maxi(0, Catalog.points_for(score) - int(_records[body].earned))


## Puntos de regalo, aparte del marcador.
func gift(body: CharacterBody3D, points: int) -> void:
	if points > 0 and _records.has(body):
		_records[body].gifted += points
		changed.emit()


func available(body: CharacterBody3D) -> int:
	if not _records.has(body):
		return 0
	var record: Dictionary = _records[body]
	return int(record.earned) + int(record.gifted) - int(record.spent)


func rank(body: CharacterBody3D, id: StringName) -> int:
	return int(_records[body].ranks.get(id, 0)) if _records.has(body) else 0


## Cuántas mejoras lleva compradas.
func total(body: CharacterBody3D) -> int:
	var count := 0
	if _records.has(body):
		for id in _records[body].ranks:
			count += int(_records[body].ranks[id])
	return count


## Nivel que traía el atributo sin mejoras.
func start_level(body: CharacterBody3D, id: StringName) -> float:
	return float(_records[body].start.get(id, 0.0)) if _records.has(body) else 0.0


func can_buy(body: CharacterBody3D, id: StringName) -> bool:
	return rank(body, id) < Catalog.max_rank(id) and available(body) >= Catalog.cost(id)


## Le alcanza para alguna mejora de `options`.
func can_buy_any(body: CharacterBody3D, options: Array[StringName]) -> bool:
	return options.any(func(id: StringName) -> bool: return can_buy(body, id))


## Compra un nivel. No se nota hasta apply().
func buy(body: CharacterBody3D, id: StringName) -> bool:
	if not can_buy(body, id):
		return false
	var record: Dictionary = _records[body]
	record.ranks[id] = rank(body, id) + 1
	record.spent += Catalog.cost(id)
	changed.emit()
	return true


## Gasta todo lo que pueda en `order`: siempre lo que menos nivel tenga y, a igualdad, lo
## primero de la lista. Si no le alcanza para eso, lo guarda hasta que le alcance.
func buy_all(body: CharacterBody3D, order: Array[StringName]) -> void:
	while true:
		var next := &""
		for id in order:
			if rank(body, id) < Catalog.max_rank(id) and (next == &"" or rank(body, id) < rank(body, next)):
				next = id
		if next == &"" or not buy(body, next):
			return


## Primero lo de su perfil y, cuando ya no le queda nada por subir ahí, lo demás.
func buy_profile(body: CharacterBody3D, favorites: Array[StringName], rest: Array[StringName]) -> void:
	buy_all(body, favorites)
	if favorites.all(func(id: StringName) -> bool: return rank(body, id) >= Catalog.max_rank(id)):
		buy_all(body, rest)


## Pone en el personaje lo que tiene comprado. Conviene con él en el suelo, justo antes
## de reaparecer: subir la vitalidad máxima puede despertar a quien está inconsciente.
func apply(body: CharacterBody3D) -> void:
	if not _records.has(body):
		return
	for id in Catalog.STATS:
		body.stats.set_level(id, start_level(body, id) + rank(body, id) * Catalog.LEVELS_PER_RANK)
	for id in Catalog.ABILITIES:
		body.abilities.set_rank(id, rank(body, id))


## Todos sin puntos ni mejoras. Falta apply() en cada uno.
func reset() -> void:
	for record: Dictionary in _records.values():
		record.merge({"earned": 0, "gifted": 0, "spent": 0, "ranks": {}}, true)
	changed.emit()
