extends RefCounted
## Mano secundaria: lo que lleva la mano contraria al arma. La rueda la cambia y F la usa.
## Las habilidades se eligen aquí pero no ocupan la mano: con ellas, como con la mano libre,
## F recoge o agarra lo que haya al alcance y, si no hay nada, las lanza.

const ItemCatalog = preload("res://scripts/inventory/item_catalog.gd")
const Inventory = preload("res://scripts/inventory/inventory.gd")
const Melee = preload("res://scripts/player/melee/melee_catalog.gd")
const ThrowPose = preload("res://scripts/player/animation/throw_pose.gd")
const Abilities = preload("res://scripts/player/abilities/ability_catalog.gd")
const Shields = preload("res://scripts/player/shield_catalog.gd")

const FREE := &"free"
const TELEKINESIS := &"telekinesis"
## Las dos manos en el arma principal. No lleva nada, así que F sigue recogiendo.
const GRIP := &"grip"
## Cuerda con gancho: ver swing_hook.gd.
const ROPE := &"rope"
## Armas que se pueden tomar con una mano o con las dos.
const GRIPPABLE: Array[StringName] = [&"katana", &"vibro"]
## Armas cortas que pueden ir en la secundaria, de la preferida a la última.
const BLADES: Array[StringName] = [&"knife", &"cleaver", &"baton", &"luma"]
## Las que ahí se empuñan invertidas, con la hoja hacia atrás.
const REVERSED: Array[StringName] = [&"knife"]
## Las que se pueden llevar iguales, una en cada mano. La katana, solo así.
const TWINS: Array[StringName] = [&"pistol", &"katana", &"knife", &"cleaver", &"baton", &"luma"]
## Orden de la rueda hacia arriba.
const CHOICES: Array[StringName] = [FREE, GRIP, &"knife", &"cleaver", &"baton", &"luma", &"katana", &"pistol", &"grenade", &"shield", &"riot_shield", ROPE, &"medkit", &"bandage", TELEKINESIS,
	Abilities.LIGHTNING, Abilities.MIND_TRICK, Abilities.INVISIBILITY, Abilities.HEAL, Abilities.FORCE_SHIELD, Abilities.SUPER_DASH]
const NAMES := {
	FREE: "Mano libre",
	GRIP: "Agarre a dos manos",
	&"knife": "Daga",
	&"baton": "Maza",
	&"cleaver": "Cuchilla",
	&"luma": "Luma",
	&"katana": "Katana",
	&"pistol": "Pistola",
	&"grenade": "Granada",
	&"shield": "Escudo",
	&"riot_shield": "Escudo antidisturbios",
	ROPE: "Cuerda con gancho",
	&"medkit": "Botiquín",
	&"bandage": "Venda",
	TELEKINESIS: "Telequinesis",
}
## Armas de la mano principal según cuántas manos piden. Las versátiles van con las dos
## si la secundaria está libre, y con una si lleva algo.
const TWO_HANDED: Array[StringName] = [&"rifle", &"staff", &"hammer", &"shotgun", &"launcher", &"rail",
	&"redeemer", &"minigun", &"carbine", &"lever", &"crossbow", &"longbow", &"quarterstaff", &"longsword"]
const VERSATILE: Array[StringName] = [&"pistol", &"smg"]

## Uso de consumibles: duración del gesto (s) y efecto.
const USE_TIME := {&"medkit": 1.2, &"bandage": 0.8}
const MEDKIT_HEAL := 40.0

## Gesto de lanzar con telequinesis (s) y espera antes de volver a levantar algo.
const CAST_TIME := 0.35
const CAST_COOLDOWN := 0.5

## Pistola en la mano secundaria: su propio cargador, mismos datos que la principal.
const GUN := {"capacity": 10, "interval": 0.23, "reload": 1.05, "damage": 18.0, "impulse": 3.0}
## Con una en cada mano se dispara el doble, pero ninguna tan fina (rad).
const TWIN_SPREAD := 0.022
## Tiempo que el brazo queda apuntando tras disparar (s).
const AIM_HOLD := 0.9

var item: StringName = FREE
## Habilidades compradas que se pueden elegir.
var learned: Array[StringName] = []
## Gesto de usar un consumible en curso (s restantes); 0 = ninguno.
var use_left := 0.0
## Gesto de lanzar con telequinesis en curso (s restantes).
var cast_left := 0.0
## Punto del gesto de lanzar una granada (ver throw_pose.gd); negativo, no lanza.
var toss := -1.0
## La palma sobre el pecho mientras dura la curación.
var channeling := false
var cooldown := 0.0
var ammo := int(GUN.capacity)
var reload_left := 0.0
## Factor sobre lo que tarda la recarga (ver Armas de fuego en stats_catalog.gd).
var reload_factor := 1.0
## Callable(gastar: int) -> int: balas de repuesto que saca, o cuántas quedan con 0 (-1, sin
## límite). La pone el personaje.
var feed := Callable()
var aim_left := 0.0


## Las habilidades y el agarre a dos manos no ocupan la mano: cuentan como mano libre.
static func occupies(id: StringName) -> bool:
	return id != FREE and id != GRIP and id not in Abilities.ACTIVE


static func display_name(id: StringName) -> String:
	return NAMES.get(id, Abilities.NAMES.get(id, String(id)))


static func two_handed(weapon: StringName) -> bool:
	return weapon in TWO_HANDED


## Un arma de mano en la secundaria, sea cual sea.
static func is_blade(id: StringName) -> bool:
	return id in BLADES or id == &"katana"


static func is_shield(id: StringName) -> bool:
	return Shields.is_shield(id)


## Si `id` puede ir en la secundaria acompañando a `main`.
static func pairs(id: StringName, main: StringName) -> bool:
	if id == main and id in TWINS:
		return true
	return id in BLADES and Melee.is_weapon(main) and not two_handed(main)


var hand_free: bool:
	get:
		return not occupies(item)


var busy: bool:
	get:
		return use_left > 0.0 or cast_left > 0.0 or toss >= 0.0


## Lo que se puede llevar en la mano secundaria con `main` en la principal.
func available(id: StringName, main: StringName, inventory: Inventory) -> bool:
	if id == FREE:
		return true
	if id in Abilities.ACTIVE:
		return id in learned
	if id == GRIP:
		return main in GRIPPABLE
	if is_blade(id) and not pairs(id, main):
		# La segunda arma acompaña a otra de una mano.
		return false
	if inventory == null:
		return true
	# Una igual en cada mano necesita dos.
	var needed := 2 if id == main else 1
	return inventory.count(id) >= needed


## Arma del inventario que puede acompañar a `main`, o &"" si no hay: otra igual, o una corta.
func partner_of(main: StringName, inventory: Inventory) -> StringName:
	if inventory:
		if main in TWINS and available(main, main, inventory):
			return main
		for id in BLADES:
			if available(id, main, inventory):
				return id
	return &""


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
	channeling = false
	# De una habilidad a otra, el gesto se termina: es lo que las separa.
	if id not in Abilities.ACTIVE:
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
	if toss >= 0.0:
		toss += delta / (ThrowPose.COCK_TIME if toss < 1.0 else (ThrowPose.WHIP_TIME if toss < 2.0 else ThrowPose.FOLLOW_TIME))
		if toss >= 3.0:
			toss = -1.0
	aim_left = maxf(0.0, aim_left - delta)
	if reload_left > 0.0:
		reload_left = maxf(0.0, reload_left - delta)
		if reload_left == 0.0:
			var missing := int(GUN.capacity) - ammo
			ammo += int(feed.call(missing)) if feed.is_valid() else missing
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
		reload()
		return false
	if cooldown > 0.0:
		return false
	ammo -= 1
	cooldown = GUN.interval
	aim_left = AIM_HOLD
	return true


func reload() -> void:
	if item == &"pistol" and reload_left <= 0.0 and ammo < GUN.capacity and (not feed.is_valid() or int(feed.call(0)) != 0):
		reload_left = GUN.reload * reload_factor


## Empieza a lanzar por encima del hombro. Lo que se lanza sale en ThrowPose.RELEASE.
func start_toss() -> void:
	toss = 0.0


## Gesto de lanzar una habilidad.
func start_throw() -> void:
	cast_left = CAST_TIME


## Gesto de lanzar con telequinesis.
func start_cast() -> bool:
	if item != TELEKINESIS:
		return false
	cast_left = CAST_TIME
	cooldown = CAST_COOLDOWN
	return true
