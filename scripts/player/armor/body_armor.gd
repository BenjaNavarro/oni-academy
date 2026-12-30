extends RefCounted
## La armadura que lleva puesta un personaje: una pieza por zona, cada una con los puntos
## que le quedan. No depende de Player.

const Catalog = preload("res://scripts/player/armor/armor_catalog.gd")
const Items = preload("res://scripts/inventory/item_catalog.gd")

signal changed
## Una pieza se quedó sin puntos y se deshizo.
signal broken(id: StringName)

## Puntos que gasta por cada uno que detiene: quien sabe llevarla la cuida (ver Armaduras).
var wear_factor := 1.0

var _worn := {}  # Slot -> {"id", "points", "absorb"}


## Se pone `id` y devuelve la que llevaba ahí, como take_off(). Negativo: entera.
func wear(id: StringName, points := -1.0) -> Dictionary:
	var data: Dictionary = Catalog.PIECES[id]
	var before := take_off(data.slot)
	var now := points if points >= 0.0 else float(data.armor)
	# `full`: con lo que se compara lo que le queda. Una pieza reforzada empieza por encima.
	_worn[data.slot] = {"id": id, "points": now, "absorb": float(data.absorb), "full": maxf(now, float(data.armor))}
	changed.emit()
	return before


## {"id", "points", "absorb"}, o vacío si no llevaba nada.
func take_off(slot: Catalog.Slot) -> Dictionary:
	var piece: Dictionary = _worn.get(slot, {})
	if _worn.erase(slot):
		changed.emit()
	return piece


func clear() -> void:
	if not _worn.is_empty():
		_worn.clear()
		changed.emit()


func piece(slot: Catalog.Slot) -> Dictionary:
	return _worn.get(slot, {})


## Las que lleva, de la cabeza a los pies.
func pieces() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for slot in Catalog.SLOT_NAMES:
		if _worn.has(slot):
			result.append(_worn[slot])
	return result


func wears(id: StringName) -> bool:
	return Catalog.has(id) and piece(Catalog.slot_of(id)).get("id", &"") == id


func points(slot: Catalog.Slot) -> float:
	return float(piece(slot).get("points", 0.0))


func total() -> float:
	var sum := 0.0
	for slot in _worn:
		sum += float(_worn[slot].points)
	return sum


func weight() -> float:
	var sum := 0.0
	for slot in _worn:
		sum += Items.weight(_worn[slot].id)
	return sum


## Cuánto mejora ponerse `id` con esos puntos: 1 si no lleva nada ahí, 0 si no mejora.
func gain(id: StringName, new_points := -1.0) -> float:
	var full := Catalog.worth(id, new_points if new_points >= 0.0 else float(Catalog.PIECES[id].armor))
	var now := piece(Catalog.slot_of(id))
	var before: float = float(now.points) * float(now.absorb) if not now.is_empty() else 0.0
	return clampf((full - before) / maxf(full, 0.001), 0.0, 1.0)


## Daño que atraviesa la pieza de esa zona; ella se gasta con lo que detiene. `share`:
## parte de lo que detendría de una bala.
func absorb(damage: float, slot: Catalog.Slot, share := 1.0) -> float:
	if not _worn.has(slot) or damage <= 0.0:
		return damage
	var worn: Dictionary = _worn[slot]
	var stopped := minf(damage * float(worn.absorb) * share, float(worn.points) / wear_factor)
	worn.points -= stopped * wear_factor
	if worn.points <= 0.001:
		take_off(slot)
		broken.emit(worn.id)
	return damage - stopped


## Explosiones y rayos: el torso los recibe de lleno y lo demás ayuda.
func absorb_all(damage: float) -> float:
	damage = absorb(damage, Catalog.Slot.CHEST)
	for slot in [Catalog.Slot.HEAD, Catalog.Slot.ARMS, Catalog.Slot.LEGS]:
		damage = absorb(damage, slot, Catalog.BLAST)
	return damage
