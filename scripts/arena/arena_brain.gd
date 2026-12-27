extends "res://scripts/shooter/shooter_brain.gd"
## Bot de la arena configurable: sirve para cualquier combinación de reglas. Con armas de
## las dos clases elige según la distancia, y con el inventario realista cuida lo que carga
## y guarda los botiquines para cuando hagan falta.

## Hasta qué distancia (m) prefiere su arma de mano: con un arma de fuego de verdad y si solo
## le queda la pistola. Al sacarla, un poco más, para no cambiar a cada paso.
const BLADE_RANGE := 2.8
const RUSH_RANGE := 6.0
const KEEP_BLADE := 2.5
## Lo que tiene que valer un arma de mano para dejar la de fuego (ver shooter_catalog.gd).
const GOOD_BLADE := 4.0
## Con más carga que esto (parte de la capacidad) deja algo.
const TOO_MUCH := 0.7
## Vida (parte) por debajo de la que abre un botiquín, y lo lejos que quiere al rival (m).
const HURT := 0.55
const TREAT_FROM := 7.0
const TREAT_LIMIT := 3.0

var _treating := 0.0


func setup(owner_body: CharacterBody3D, owner_input: BotKeys, owner_arena: Node, bot_kind: int, bot_level: int) -> void:
	super(owner_body, owner_input, owner_arena, bot_kind, bot_level)
	_min_worth = Pickup.SPARE_WORTH


func reset() -> void:
	super()
	_treating = 0.0


## Pelea según lo que tenga en la mano.
func is_gunner() -> bool:
	return Guns.is_gun(body._weapons.equipped)


func _should_fetch() -> bool:
	return not is_gunner() and _fetches()


func _physics_process(delta: float) -> void:
	super(delta)
	if _treating > 0.0:
		_treating -= delta
		if body._off_hand.item != &"medkit" or _threatened():
			_treating = 0.0
		elif _treating < TREAT_LIMIT - 0.2 and not body._off_hand.busy:
			input.tap(&"function")
		if _treating <= 0.0 and body._off_hand.item == &"medkit" and not body._off_hand.busy:
			body._off_hand.choose(OffHand.FREE)


func _choose_weapon() -> void:
	if _treating > 0.0 or not body.vitality.is_conscious() or body.is_dazed or not _can_switch() or body._off_hand.busy:
		return
	if body.realistic_inventory:
		if _open_medkit():
			return
		_lighten()
	var blade := _best_blade()
	if not arena.has_guns or _prefers(blade):
		input.set_held(&"attack", false)
		_wield(blade)
	else:
		_draw_gun(_best_gun())


## ¿A golpes o a tiros?
func _prefers(blade: StringName) -> bool:
	if not is_instance_valid(target) or blade == &"unarmed" or float(FloorItems.ITEMS[blade].value) < GOOD_BLADE:
		return false
	var gun := _best_gun()
	if gun == &"shotgun":
		return false
	var limit := RUSH_RANGE if gun == &"pistol" else BLADE_RANGE
	if Strikes.is_weapon(body._weapons.equipped):
		limit += KEEP_BLADE
	return _target_distance() < limit


# =============================================================================
# INVENTARIO REALISTA
# =============================================================================

func _threatened() -> bool:
	return is_instance_valid(target) and can_see_target and _target_distance() < TREAT_FROM


## Saca el botiquín si está malherido y no lo ven de cerca. Verdadero si empieza.
func _open_medkit() -> bool:
	if not body.inventory.has(&"medkit") or body.vitality.available() > body.vitality.max_vitality * HURT or _threatened():
		return false
	if not body.choose_off_hand(&"medkit"):
		return false
	_treating = TREAT_LIMIT
	return true


## Demasiada carga: suelta el arma que menos le sirve de las que no lleva en la mano.
func _lighten() -> void:
	if body.load_ratio() < TOO_MUCH:
		return
	var worst: StringName = &""
	var least := INF
	for id: StringName in body.inventory.items():
		if not FloorItems.ITEMS.has(id) or id in [body._weapons.equipped, body._off_hand.item, &"medkit", &"backpack"]:
			continue
		var value: float = FloorItems.ITEMS[id].value
		# Un arma sin balas es solo peso.
		if Guns.is_gun(id) and body._weapons.rounds(id) == 0:
			value = 0.0
		if value < least:
			worst = id
			least = value
	if worst != &"":
		arena.discard(body, worst)
