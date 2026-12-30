extends "res://scripts/bots/bot_arena.gd"
## Arena de armas: todos contra todos a tiros. Cada uno parte solo con la pistola;
## las armas, los blindajes y la salud están en el suelo.

const Guns = preload("res://scripts/player/weapons/gun_catalog.gd")
const ShooterBrain = preload("res://scripts/shooter/shooter_brain.gd")
## Para que cargar con varias armas no frene.
const CARRY := 80.0

## Luchador -> veces que se voló él solo.
var _own_kills := {}


func _init() -> void:
	frag_limit = 20


func _enter_tree() -> void:
	scavenging = true
	offered = Progress.Catalog.useful(true, true)
	_weaken($Player)
	_prepare_bot($Player)
	_sort_ammo()


func _ready() -> void:
	super()
	$Instructions/Controls.text = "ARENA DE ARMAS  ·  primero a %d bajas\n1 pistola · 2 rifle · 5 escopeta · 6 subfusil · 7 lanzagranadas · 8 riel · rueda abajo cambia\nRueda arriba elige granada (F lanza), escudo (clic derecho bloquea, F golpea) o telequinesis (F levanta)\nClic dispara · clic derecho apunta · R recarga la pistola · Esc pausa" % frag_limit
	if progression:
		$Instructions/Controls.text += "\nAl caer, derribos − caídas = puntos para mejoras · las habilidades se eligen con rueda arriba y F las lanza"
	for body in fighters:
		_reset_loadout(body)


## Reparte entre los sitios de munición los tipos de las armas que hay en el suelo. Al volver,
## cada sitio trae otro: así ninguna arma se queda sin la suya.
func _sort_ammo() -> void:
	var types: Array[String] = []
	var crates: Array[Pickup] = []
	for pickup: Pickup in $Pickups.get_children():
		if pickup.item == "ammo":
			crates.append(pickup)
		elif Guns.is_gun(StringName(pickup.item)) and pickup.item != "pistol":
			var type := String(Guns.ammo_of(StringName(pickup.item)))
			if type not in types:
				types.append(type)
	if types.is_empty():
		return
	for i in crates.size():
		crates[i].rotate_types(types, i, crates.size())


func _bot_vitality() -> float:
	return Progress.Catalog.BASE.max_vitality


func _prepare_bot(bot: CharacterBody3D) -> void:
	bot.starting_items = {&"pistol": 1}
	bot.carry_capacity = CARRY


func _make_brain() -> Brain:
	return ShooterBrain.new()


func _look(index: int, _data: Dictionary) -> Dictionary:
	return Catalog.COLORS[index % Catalog.COLORS.size()]


func _add_fighter(body: CharacterBody3D) -> void:
	body._weapons.pooled = true
	super(body)


## Solo la pistola, cargada y en la mano.
func _reset_loadout(body: CharacterBody3D) -> void:
	_lose_items(body)
	for id in Guns.GUNS:
		if id != &"pistol":
			body._weapons.ammo[id] = 0
	if not body.inventory.has(&"pistol"):
		body.inventory.add(&"pistol")
	body._weapons.ammo[&"pistol"] = body._weapons.magazine(&"pistol")
	body.body_armor.clear()
	body.equip(&"pistol")


## Los cohetes también hieren a quien los dispara: se anota para restarle la baja.
func _note_hit(target: Node3D, by: CharacterBody3D) -> void:
	if target == by:
		_last_hits[target] = [by, _clock]
	else:
		super(target, by)


func _credit(body: CharacterBody3D) -> void:
	if winner:
		return
	if attacker_of(body, CREDIT_TIME) == body:
		knockouts[body] -= 1
		_own_kills[body] = _own_kills.get(body, 0) + 1
		_last_hits.erase(body)
		score_changed.emit()
		return
	super(body)


## Volarse resta una baja en la clasificación; aquí ya cuenta como caída.
func score_of(body: CharacterBody3D) -> int:
	var total := super(body)
	for ally in _shares(body):
		total += int(_own_kills.get(ally, 0))
	return total


func _upgrade_order() -> Array[StringName]:
	return Progress.Catalog.BOT_GUNS


func _revive(body: CharacterBody3D) -> void:
	super(body)
	_reset_loadout(body)


func restart() -> void:
	# Antes de repartir de nuevo: reaparecer no debe contar las bajas propias de antes.
	_own_kills.clear()
	super()
