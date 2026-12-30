extends RefCounted
## Inventario de un personaje: cantidades por objeto y su peso total. No depende de
## Player, así que jugadores, NPC y bots comparten las mismas reglas.
## Se puede exceder la capacidad: la sobrecarga se informa, no se impide.

const Catalog = preload("res://scripts/inventory/item_catalog.gd")

signal changed

## Kilogramos que el personaje carga sin contenedores. Player la ajusta con Fuerza.
var capacity := 25.0:
	set(value):
		if not is_equal_approx(capacity, value):
			capacity = maxf(value, 0.001)
			changed.emit()

var _counts := {}  # StringName -> int
## Lo que suma lo que lleva: se consulta muchas veces por paso y cambia muy de vez en cuando.
var _weight := 0.0
var _extra := 0.0


func _init(initial: Dictionary = {}) -> void:
	for id in initial:
		add(id, int(initial[id]))


## Agrega hasta `amount` unidades respetando el límite por pila. Devuelve las agregadas.
func add(id: StringName, amount := 1) -> int:
	if not Catalog.has(id) or amount <= 0:
		return 0
	var added := mini(amount, Catalog.stack_limit(id) - count(id))
	if added <= 0:
		return 0
	_counts[id] = count(id) + added
	_weigh()
	changed.emit()
	return added


## Quita hasta `amount` unidades. Devuelve las quitadas.
func remove(id: StringName, amount := 1) -> int:
	var removed := mini(amount, count(id))
	if removed <= 0:
		return 0
	_counts[id] -= removed
	if _counts[id] == 0:
		_counts.erase(id)
	_weigh()
	changed.emit()
	return removed


func count(id: StringName) -> int:
	return _counts.get(id, 0)


func has(id: StringName) -> bool:
	return count(id) > 0


## Ids presentes, en el orden del catálogo.
func items() -> Array[StringName]:
	var result: Array[StringName] = []
	for id in Catalog.ITEMS:
		if has(id):
			result.append(id)
	return result


func total_weight() -> float:
	return _weight


func _weigh() -> void:
	_weight = 0.0
	_extra = 0.0
	for id in _counts:
		_weight += Catalog.weight(id) * _counts[id]
		_extra += Catalog.capacity_bonus(id) * _counts[id]


## Capacidad base más lo que suman los contenedores, como la mochila.
func total_capacity() -> float:
	return capacity + _extra


## Fracción de la capacidad ocupada; supera 1 con sobrecarga.
func load_ratio() -> float:
	return total_weight() / total_capacity()


func load_level() -> int:
	return Catalog.load_level(load_ratio())
