extends "res://scripts/shooter/shooter_arena.gd"
## Arena configurable: el mismo mapa con las reglas elegidas en el menú (arena_rules.gd).
## Cambia lo que hay en el suelo, con qué parte cada uno, si hay poderes y mejoras y si las
## cosas pesan. Lo demás es la arena de siempre.

const Rules = preload("res://scripts/arena/arena_rules.gd")
const ArenaBrain = preload("res://scripts/arena/arena_brain.gd")
const Items = preload("res://scripts/inventory/item_catalog.gd")
const LooseItem = preload("res://scripts/inventory/item_pickup.gd")
const ThrowHint = preload("res://scripts/throw_hint.gd")
const InventoryPanel = preload("res://scripts/inventory_panel.gd")
const InventoryMenu = preload("res://scripts/inventory_menu.gd")
const Abilities = Progress.Catalog.Abilities
const Weapons = Rules.Weapons

## Qué arma de fuego ocupa el sitio de una de mano, y al revés.
const GUN_FOR := {"knife": "smg", "baton": "shotgun", "staff": "rifle", "hammer": "launcher", "katana": "rail"}
const BLADE_FOR := {"smg": "knife", "shotgun": "baton", "rifle": "staff", "launcher": "hammer", "rail": "katana"}
## Lo que se añade en un mapa que no tiene munición ni salud, y las mochilas.
const GUN_SUPPLIES: Array[String] = ["ammo", "medkit", "grenades", "vest", "ammo", "vial", "plate", "ammo", "medkit"]
const SUPPLIES: Array[String] = ["medkit", "vest", "vial", "plate", "medkit", "vial"]
const PACKS := 3
## Lo mínimo (m) entre algo añadido y lo que ya hay en el suelo.
const SPACING := 1.4
## Lo que se aparta (m) de un punto de aparición, hacia el centro.
const FROM_SPAWN := 2.5
## Capacidad (kg) con el inventario realista: con una pistola, un rifle y un chaleco ya se nota.
const REALISTIC_CARRY := 12.0
## Sin progresión, todos los poderes parten en este nivel.
const POWER_RANK := 2
## Vida normal de un personaje, sin rebajar.
const FULL_VITALITY := 100.0
## Segundos que duran en el suelo las cosas que suelta un bot.
const LITTER_TIME := 25.0

var rules: Dictionary = Rules.current.duplicate()
var realistic: bool:
	get:
		return rules.realistic
## Se puede disparar en este modo.
var has_guns: bool:
	get:
		return rules.weapons in [Weapons.ALL, Weapons.GUNS]
## Lo que F recogería ahora; solo con el inventario realista.
var offer: Pickup


func _enter_tree() -> void:
	armed = false
	litter = realistic
	scavenging = true
	bot_count = rules.bots
	difficulty = rules.difficulty
	free_for_all = rules.free_for_all
	frag_limit = rules.frags
	progression = rules.progression
	if not rules.powers:
		offered = Progress.Catalog.ATTRIBUTES.duplicate()
		offered.append(Abilities.ACROBATICS)
	for supplies in ["SuppliesStart", "SuppliesStorehouse", "SuppliesTerrace"]:
		if has_node(supplies):
			get_node(supplies).items = {}
	_weaken($Player)
	_prepare_bot($Player)
	_lay_out_floor()
	_complete_hud()


func _ready() -> void:
	super()
	if realistic:
		player.pickup_offer = _take_offer
	$Instructions/Controls.text = _help()


func _help() -> String:
	var lines: Array[String] = ["%s  ·  primero a %d" % [Rules.choice(Rules.OPTIONS[1])[1].to_upper(), frag_limit]]
	lines.append("Clic golpea o dispara · V patada · clic derecho guardia o mira" if has_guns else "Clic izq. golpear · V patada · clic der. guardia")
	if rules.weapons != Weapons.FISTS:
		lines.append("1–8 armas · 0 puños · rueda abajo cambia")
	if realistic:
		if has_guns:
			lines.append("R recarga: cada arma tiene su cargador")
		lines.append("F recoge · Tab inventario: suelta lo que te frene")
	if rules.powers:
		lines.append("Poderes: rueda arriba elige, F usa")
	if progression:
		lines.append("Al caer, derribos − caídas = puntos para mejoras")
	lines.append("Esc pausa")
	return "\n".join(lines)


func _weaken(body: CharacterBody3D) -> void:
	if progression:
		super(body)


func _bot_vitality() -> float:
	var full: float = Progress.Catalog.BASE.max_vitality if progression else FULL_VITALITY
	# A golpes, la dificultad también está en lo que aguantan.
	return full if has_guns else float(Catalog.LEVELS[difficulty].vitality) * full / float(Progress.Catalog.BASE.max_vitality)


func _prepare_bot(body: CharacterBody3D) -> void:
	body.starting_items = {}
	body.carry_capacity = REALISTIC_CARRY if realistic else CARRY
	body.realistic_inventory = realistic


func _make_brain() -> Brain:
	return ArenaBrain.new()


func _add_fighter(body: CharacterBody3D) -> void:
	body._weapons.magazines = realistic
	super(body)
	if not progression:
		_grant_all(body)


## Sin progresión: las acrobacias completas y, si hay poderes, todos.
func _grant_all(body: CharacterBody3D) -> void:
	body.abilities.set_rank(Abilities.ACROBATICS, Abilities.max_rank(Abilities.ACROBATICS))
	if rules.powers:
		for id in Progress.Catalog.ABILITIES:
			if id != Abilities.ACROBATICS:
				body.abilities.set_rank(id, POWER_RANK)


func _upgrade_order() -> Array[StringName]:
	return Progress.Catalog.BOT_GUNS if has_guns else Progress.Catalog.BOT_MELEE


# =============================================================================
# EL SUELO
# =============================================================================

## Antes de que las cosas del suelo se construyan.
func _lay_out_floor() -> void:
	var armory := 0
	var has_supplies := false
	for pickup: Pickup in $Pickups.get_children():
		var kind: int = pickup.data.kind
		has_supplies = has_supplies or kind == FloorItems.Kind.HEALTH
		if kind in [FloorItems.Kind.WEAPON, FloorItems.Kind.MELEE]:
			pickup.item = _weapon_for(pickup.item, armory)
			armory += 1
		elif kind == FloorItems.Kind.AMMO and not has_guns:
			pickup.item = "vial"
		pickup.lying = litter
		var gone: bool = pickup.item == "" or (kind == FloorItems.Kind.GRENADE and not has_guns) \
			or (kind == FloorItems.Kind.SHIELD and rules.weapons == Weapons.FISTS)
		if gone:
			# Se va antes de entrar en el árbol: nadie llega a verlo.
			$Pickups.remove_child(pickup)
			pickup.free()
	var extra: Array[String] = []
	if realistic:
		for i in PACKS:
			extra.append("backpack")
	if not has_supplies and (has_guns or realistic):
		extra.append_array(GUN_SUPPLIES if has_guns else SUPPLIES)
	_scatter(extra)


## Lo que ocupa el sitio de un arma en este modo; "" si nada.
func _weapon_for(item: String, index: int) -> String:
	match rules.weapons:
		Weapons.GUNS:
			return GUN_FOR.get(item, item)
		Weapons.MELEE:
			return BLADE_FOR.get(item, item)
		Weapons.ALL:
			# Alternadas: la mitad de los sitios cambia de clase.
			return item if index % 2 == 0 else String(GUN_FOR.get(item, BLADE_FOR.get(item, item)))
	return ""


## Reparte lo añadido por los puntos de ronda y de aparición libres, siempre en los mismos
## sitios.
func _scatter(extra: Array[String]) -> void:
	var taken: Array[Vector3] = []
	for pickup: Pickup in $Pickups.get_children():
		taken.append(pickup.position)
	var places: Array[Vector3] = []
	var candidates: Array[Vector3] = []
	for marker: Marker3D in $PatrolPoints.get_children():
		candidates.append(marker.position)
	# Los de aparición, solo si con los de ronda no alcanza.
	for marker: Marker3D in $BotSpawns.get_children() if extra.size() > PACKS else []:
		# A unos pasos: quien reaparece no debe recogerlo sin querer.
		var center := Vector3(0, marker.position.y, 0)
		candidates.append(marker.position.move_toward(center, FROM_SPAWN))
	for place in candidates:
		if taken.all(func(at: Vector3) -> bool: return at.distance_to(place) > SPACING):
			places.append(place)
			taken.append(place)
	if extra.size() > places.size():
		push_warning("No cabe todo en el suelo: faltan %d sitios" % (extra.size() - places.size()))
	for i in mini(extra.size(), places.size()):
		var pickup := Pickup.new()
		pickup.item = extra[i]
		pickup.lying = litter
		# Salteados, para que lo mismo no quede todo en una esquina.
		pickup.position = places[i * 7 % places.size() if places.size() % 7 != 0 else i]
		pickup.name = "Extra%d" % (i + 1)
		$Pickups.add_child(pickup)


## Los mapas no traen el mismo HUD: pone lo que falte.
func _complete_hud() -> void:
	var hud: CanvasLayer = $Instructions
	for part in [["ThrowHint", ThrowHint], ["InventoryMenu", InventoryMenu]]:
		if not hud.has_node(part[0]):
			_add_panel(hud, part[0], part[1])
	# Es una línea larga que aquí taparía tu estado y las armas.
	hud.get_node(^"ThrowHint").show_weapon_tips = false
	if realistic and not hud.has_node(^"InventoryPanel"):
		_add_panel(hud, "InventoryPanel", InventoryPanel)
	elif not realistic and hud.has_node(^"InventoryPanel"):
		# Sin peso no hay carga que enseñar.
		var panel := hud.get_node(^"InventoryPanel")
		hud.remove_child(panel)
		panel.free()


func _add_panel(hud: CanvasLayer, title: String, script: Script) -> void:
	var panel: Control = script.new()
	panel.name = title
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(panel)


func _collect_pickups() -> void:
	if not realistic:
		super()
		return
	offer = null
	var nearest := INF
	for body in fighters:
		if not body.vitality.is_conscious() or body.is_knocked_down:
			continue
		_held[body] = body.chosen_weapon()
		for pickup: Pickup in get_tree().get_nodes_in_group(Pickup.GROUP):
			if not pickup.is_available() or not pickup.in_reach(body):
				continue
			if body != player:
				if pickup.appeal(body) > 0.0:
					pickup.give(body)
			elif pickup.worth(body) > 0.0:
				var distance := pickup.global_position.distance_squared_to(body.global_position)
				if distance < nearest:
					offer = pickup
					nearest = distance


## F, con algo a los pies.
func _take_offer() -> bool:
	if not is_instance_valid(offer) or not offer.give(player):
		return false
	picked_up.emit(offer.data.name, offer.data.color)
	offer = null
	return true


# =============================================================================
# EQUIPO
# =============================================================================

## Con lo que parte cada uno: la pistola si se dispara; si no, las manos.
func _reset_loadout(body: CharacterBody3D) -> void:
	_lose_items(body)
	for id in Guns.GUNS:
		body._weapons.set_rounds(id, 0)
	body.armor = 0.0
	body.armor_absorb = 0.0
	if has_guns:
		body.inventory.add(&"pistol")
		body._weapons.ammo[&"pistol"] = body._weapons.magazine(&"pistol")
	if realistic:
		body.inventory.add(&"bandage", 2)
	body.equip(&"pistol" if has_guns else &"unarmed")


func _lose_items(body: CharacterBody3D) -> void:
	for id in body.inventory.items():
		body.inventory.remove(id, body.inventory.count(id))


## Un bot deja en el suelo algo que le pesa de más.
func discard(body: CharacterBody3D, id: StringName) -> void:
	var item: RigidBody3D = body.drop_item(id, body.inventory.count(id))
	if item:
		get_tree().create_timer(LITTER_TIME, false, true).timeout.connect(func() -> void:
			if is_instance_valid(item) and item != player.held_object:
				item.queue_free())


func restart() -> void:
	super()
	for item: Node in get_tree().get_nodes_in_group(LooseItem.ITEMS):
		if item != player.held_object:
			item.queue_free()
