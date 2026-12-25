extends RefCounted
## Mano secundaria: lo que lleva la mano contraria al arma. La rueda la cambia y F la usa.
## Con la mano libre (o con una habilidad, que no ocupa la mano) F recoge e interactúa.

const ItemCatalog = preload("res://scripts/inventory/item_catalog.gd")
const Inventory = preload("res://scripts/inventory/inventory.gd")

const FREE := &"free"
const TELEKINESIS := &"telekinesis"
## Orden de la rueda hacia arriba.
const CHOICES: Array[StringName] = [FREE, &"pistol", &"grenade", &"shield", &"medkit", &"bandage", TELEKINESIS]
const NAMES := {
	FREE: "Mano libre",
	&"pistol": "Pistola",
	&"grenade": "Granada",
	&"shield": "Escudo",
	&"medkit": "Botiquín",
	&"bandage": "Venda",
	TELEKINESIS: "Telequinesis",
}
## Armas de la mano principal según cuántas manos piden. Las versátiles van con las dos
## si la secundaria está libre, y con una si lleva algo.
const TWO_HANDED: Array[StringName] = [&"rifle", &"staff", &"shotgun", &"smg", &"launcher", &"rail"]
const VERSATILE: Array[StringName] = [&"pistol"]

## Uso de consumibles: duración del gesto (s) y efecto.
const USE_TIME := {&"medkit": 1.2, &"bandage": 0.8}
const MEDKIT_HEAL := 40.0

## Gesto de lanzar con telequinesis (s) y espera antes de volver a levantar algo.
const CAST_TIME := 0.35
const CAST_COOLDOWN := 0.5

## Pistola en la mano secundaria: su propio cargador, mismos datos que la principal.
const GUN := {"capacity": 10, "interval": 0.23, "reload": 1.05, "damage": 18.0, "impulse": 3.0}
## Tiempo que el brazo queda apuntando tras disparar (s).
const AIM_HOLD := 0.9

var item: StringName = FREE
## Gesto de usar un consumible en curso (s restantes); 0 = ninguno.
var use_left := 0.0
## Gesto de lanzar con telequinesis en curso (s restantes).
var cast_left := 0.0
var cooldown := 0.0
var ammo := int(GUN.capacity)
var reload_left := 0.0
var aim_left := 0.0


## La habilidad no ocupa la mano: cuenta como mano libre.
static func occupies(id: StringName) -> bool:
	return id != FREE and id != TELEKINESIS


static func two_handed(weapon: StringName) -> bool:
	return weapon in TWO_HANDED


var hand_free: bool:
	get:
		return not occupies(item)


var busy: bool:
	get:
		return use_left > 0.0 or cast_left > 0.0


## Lo que se puede llevar en la mano secundaria con `main` en la principal.
func available(id: StringName, main: StringName, inventory: Inventory) -> bool:
	if id == FREE or id == TELEKINESIS:
		return true
	if inventory == null:
		return true
	# Una pistola en cada mano necesita dos pistolas.
	var needed := 2 if id == main else 1
	return inventory.count(id) >= needed


## Siguiente opción disponible en la rueda (dir = +1 o -1).
func next(main: StringName, inventory: Inventory, dir := 1) -> StringName:
	var start := maxi(CHOICES.find(item), 0)
	for step in range(1, CHOICES.size() + 1):
		var candidate: StringName = CHOICES[posmod(start + step * dir, CHOICES.size())]
		if available(candidate, main, inventory):
			return candidate
	return FREE


## Cambia lo que lleva la mano. Interrumpe el gesto en curso.
func choose(id: StringName) -> void:
	if id == item:
		return
	item = id
	use_left = 0.0
	cast_left = 0.0
	aim_left = 0.0
	reload_left = 0.0


## Si ya no tiene lo que llevaba en la mano (se acabó, se soltó), queda libre.
func validate(main: StringName, inventory: Inventory) -> void:
	if not available(item, main, inventory):
		# El gesto de lanzar la última se termina de ver.
		var cast := cast_left
		choose(FREE)
		cast_left = cast


## Empieza a usar el consumible. Devuelve false si no hay nada que usar.
func start_use() -> bool:
	if not USE_TIME.has(item) or busy:
		return false
	use_left = USE_TIME[item]
	return true


func cancel_use() -> void:
	use_left = 0.0


## Avanza los temporizadores. Devuelve el consumible terminado (&"" si ninguno).
func tick(delta: float) -> StringName:
	cooldown = maxf(0.0, cooldown - delta)
	cast_left = maxf(0.0, cast_left - delta)
	aim_left = maxf(0.0, aim_left - delta)
	if reload_left > 0.0:
		reload_left = maxf(0.0, reload_left - delta)
		if reload_left == 0.0:
			ammo = GUN.capacity
	if use_left > 0.0:
		use_left = maxf(0.0, use_left - delta)
		if use_left == 0.0:
			return item
	return &""


## Progreso 0..1 del gesto de uso.
func use_progress() -> float:
	if use_left <= 0.0 or not USE_TIME.has(item):
		return 0.0
	return 1.0 - use_left / float(USE_TIME[item])


func can_shoot() -> bool:
	return item == &"pistol" and cooldown <= 0.0 and reload_left <= 0.0 and ammo > 0


## Dispara si puede. Sin munición, empieza a recargar.
func shoot() -> bool:
	if item != &"pistol" or reload_left > 0.0:
		return false
	if ammo <= 0:
		reload_left = GUN.reload
		return false
	if cooldown > 0.0:
		return false
	ammo -= 1
	cooldown = GUN.interval
	aim_left = AIM_HOLD
	return true


func reload() -> void:
	if item == &"pistol" and reload_left <= 0.0 and ammo < GUN.capacity:
		reload_left = GUN.reload


## Gesto de lanzar una granada.
func start_throw() -> void:
	cast_left = CAST_TIME


## Gesto de lanzar con telequinesis.
func start_cast() -> bool:
	if item != TELEKINESIS:
		return false
	cast_left = CAST_TIME
	cooldown = CAST_COOLDOWN
	return true
