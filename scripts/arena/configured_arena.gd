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
const LastStanding = preload("res://scripts/arena/last_standing.gd")
const SurvivorBrain = preload("res://scripts/arena/survivor_brain.gd")
const ZoneMap = preload("res://scripts/arena/zone_map.gd")
const Teams = preload("res://scripts/arena/teams.gd")
const Flags = preload("res://scripts/arena/flags.gd")
const Abilities = Progress.Catalog.Abilities
const Weapons = Rules.Weapons

## Qué arma de fuego ocupa el sitio de una de mano, y al revés.
const GUN_FOR := {"knife": "smg", "baton": "shotgun", "staff": "rifle", "hammer": "launcher", "katana": "rail",
	"cleaver": "longbow", "luma": "lever", "longsword": "carbine", "quarterstaff": "crossbow", "vibro": "rail"}
const BLADE_FOR := {"smg": "knife", "shotgun": "baton", "rifle": "staff", "launcher": "hammer", "rail": "katana"}
## Lo que se añade en un mapa que no tiene munición ni salud, y las mochilas.
const GUN_SUPPLIES: Array[String] = ["ammo", "medkit", "grenades", "vest", "ammo", "vial", "plate", "ammo", "medkit"]
const SUPPLIES: Array[String] = ["medkit", "vest", "vial", "plate", "medkit", "vial"]
const PACKS := 3
## Piezas de armadura que se añaden mientras quede sitio.
## Las que ningún mapa trae puestas: van donde quede sitio, antes que la armadura.
const NEW_GUNS: Array[String] = ["crossbow", "ammo", "lever", "longbow", "ammo", "carbine"]
const NEW_BLADES: Array[String] = ["quarterstaff", "vibro", "longsword", "cleaver", "luma", "riot_shield"]
## Y los sitios repetidos de una de estas se turnan con sus parientes.
const COUSINS := {"rifle": ["carbine"], "rail": ["crossbow"], "smg": ["longbow"], "shotgun": ["lever"],
	"staff": ["longsword", "quarterstaff"], "katana": ["vibro"], "knife": ["cleaver"], "baton": ["luma"], "shield": ["riot_shield"]}
const ARMOR: Array[String] = ["helm", "bracers", "kneepads", "pauldrons", "cap", "greaves"]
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
## Lo que dura lo que deja un caído cuando nada vuelve a aparecer (s).
const KEEPSAKE_TIME := 90.0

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
## Una sola vida y la zona que se cierra; null si se juega a derribos.
var survival: LastStanding
## Las banderas; null si no se juega a capturarlas.
var flags: Flags


func _enter_tree() -> void:
	armed = false
	litter = realistic
	scavenging = true
	bot_count = rules.bots
	difficulty = rules.difficulty
	free_for_all = rules.free_for_all and rules.ogre == Rules.Ogres.NONE
	frag_limit = rules.frags
	progression = rules.progression
	if rules.mode == Rules.Mode.LAST:
		survival = LastStanding.new()
		survival.setup(self)
		# Nadie reaparece: ni se mejora ni se gana por derribos.
		progression = false
		frag_limit = 9999
		drop_time = KEEPSAKE_TIME
	if rules.mode in [Rules.Mode.TEAMS, Rules.Mode.FLAG]:
		teams = Teams.new()
		teams.setup(self, rules)
		free_for_all = false
		bot_count = teams.size * 2 - 1
	if rules.mode == Rules.Mode.FLAG:
		flags = Flags.new()
		flags.setup(self)
		frag_limit = 9999
	offered = Progress.Catalog.useful(has_guns, rules.armor or rules.ogre != Rules.Ogres.NONE and has_guns, rules.powers)
	for supplies in ["SuppliesStart", "SuppliesStorehouse", "SuppliesTerrace"]:
		if has_node(supplies):
			get_node(supplies).items = {}
	_weaken($Player)
	_prepare_bot($Player)
	_lay_out_floor()
	_sort_ammo()
	_complete_hud()


## Objeto repartido junto a un punto de aparición -> ese punto.
var _unsettled := {}


func _ready() -> void:
	super()
	if realistic:
		player.pickup_offer = _take_offer
	$Instructions/Controls.text = _help()
	if survival:
		_start_survival()
	if teams:
		add_child(teams)
		teams.enlist()
		var place := _free_spawn(player)
		player.respawn(place, _yaw_to_center(place))
		_reset_loadout(player)
	if flags:
		add_child(flags)


func _start_survival() -> void:
	add_child(survival)
	var map := ZoneMap.new()
	map.setup(self)
	$Instructions.add_child(map)
	# La ayuda va debajo del minimapa.
	$Instructions/Controls.offset_top += ZoneMap.SIDE + 6.0
	$Instructions/Controls.offset_bottom += ZoneMap.SIDE + 6.0
	while not is_ready:
		await get_tree().physics_frame
	map.survey()
	survival.begin()


func _help() -> String:
	var lines: Array[String] = ["ÚLTIMO EN PIE  ·  una sola vida" if survival
		else "%s  ·  primero a %d" % [Rules.choice(Rules.OPTIONS[1])[1].to_upper(), frag_limit]]
	if flags:
		lines = ["CAPTURAR LA BANDERA  ·  primero a %d" % rules.captures, "Tócala para robarla y llévala a tu base (aro azul)",
			"Solo puntúa con la tuya en su sitio · si te derriban, la sueltas"]
	elif teams:
		lines = ["POR EQUIPOS  ·  primero a %d derribos entre todos" % frag_limit]
	if teams and teams.commanded:
		lines.append("Tumba a su capitán: sin él, su tropa se queda sin órdenes")
	if player.is_ogre:
		lines.append("Eres el %s: todos van a por ti" % ("juggernaut" if player.is_juggernaut else "ogro"))
		if player.is_juggernaut:
			lines.append("Clic dispara la minigun · 0 la guarda y pelea con las garras")
			lines.append("V mazazo al suelo · R recarga, o agarra a quien tengas delante")
		else:
			lines.append("Clic zarpazo (A o D eligen lado) · V mazazo al suelo")
			lines.append("R agarra a quien tengas delante")
		lines.append("Con alguien en la mano: mantén el clic para medir la fuerza y suelta para lanzarlo")
		lines.append("Giras despacio: encara antes de golpear")
		lines.append("Esc pausa")
		return "\n".join(lines)
	if ogre:
		lines.append("Todos contra el %s: rodéalo, tarda en girarse" % ("juggernaut" if ogre.is_juggernaut else "ogro"))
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
	if body == $Player:
		body.is_ogre = rules.ogre == Rules.Ogres.PLAYER
	else:
		# El primero en llegar.
		body.is_ogre = rules.ogre == Rules.Ogres.BOT and $Bots.get_child_count() == 0
	if body.is_ogre:
		body.is_juggernaut = has_guns
		ogre = body
		# Contando al jugador, sus rivales son tantos como bots, sea quien sea el ogro.
		body.ogre_grit = Catalog.Ogre.grit(bot_count, has_guns, not progression)


func _assign_side(body: CharacterBody3D, index: int) -> void:
	if teams:
		teams.assign(body, index)


func _character_of(index: int) -> Dictionary:
	return teams.character_of(index) if teams else super(index)


func _look(index: int, data: Dictionary) -> Dictionary:
	# Se pide el nombre antes de repartir los bandos.
	return teams.look_of(index) if teams else super(index, data)


func _spawn_places(body: CharacterBody3D) -> Array[Vector3]:
	return teams.spawns(body, super(body)) if teams else super(body)


func _make_brain() -> Brain:
	if teams:
		return teams.make_brain($Bots.get_child_count() - 1)
	return SurvivorBrain.new() if survival else ArenaBrain.new()


func _add_fighter(body: CharacterBody3D) -> void:
	body._weapons.magazines = realistic
	super(body)
	if not progression:
		_grant_all(body)


## Sin progresión: las acrobacias completas y, si hay poderes, todos.
func _grant_all(body: CharacterBody3D) -> void:
	if body.is_ogre:
		for id: StringName in Catalog.Ogre.FULL_LEVELS:
			body.stats.set_level(id, Catalog.Ogre.FULL_LEVELS[id])
		return
	body.abilities.set_rank(Abilities.ACROBATICS, Abilities.max_rank(Abilities.ACROBATICS))
	if rules.powers and not (teams and teams.is_troop(body)):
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
	var seen := {}
	for pickup: Pickup in $Pickups.get_children():
		var kind: int = pickup.data.kind
		has_supplies = has_supplies or kind == FloorItems.Kind.HEALTH
		if kind in [FloorItems.Kind.WEAPON, FloorItems.Kind.MELEE]:
			pickup.item = _weapon_for(pickup.item, armory)
			_vary(pickup, seen)
			armory += 1
		elif kind == FloorItems.Kind.SHIELD:
			_vary(pickup, seen)
		elif kind == FloorItems.Kind.AMMO and not has_guns:
			pickup.item = "vial"
		pickup.lying = litter
		pickup.returns = survival == null
		var gone: bool = pickup.item == "" or (kind == FloorItems.Kind.GRENADE and not has_guns) \
			or (kind == FloorItems.Kind.SHIELD and rules.weapons == Weapons.FISTS) \
			or (kind == FloorItems.Kind.ARMOR and not rules.armor)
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
	if not rules.armor:
		extra = extra.filter(func(item: String) -> bool: return item not in ["vest", "plate"])
	var spare: Array[String] = []
	if has_guns:
		spare.append_array(NEW_GUNS)
	if rules.weapons in [Weapons.ALL, Weapons.MELEE]:
		spare.append_array(NEW_BLADES)
	if rules.armor:
		# Intercaladas, para que en un mapa pequeño haya de las dos cosas.
		for i in ARMOR.size():
			spare.insert(mini(i * 2 + 1, spare.size()), ARMOR[i])
	_scatter(extra, spare)


## El primer sitio de cada cosa se queda como está; los siguientes van pasando por la familia.
func _vary(pickup: Pickup, seen: Dictionary) -> void:
	var family: Array = COUSINS.get(pickup.item, [])
	if family.is_empty():
		return
	var turn: int = seen.get(pickup.item, 0)
	seen[pickup.item] = turn + 1
	if turn % (family.size() + 1) > 0:
		pickup.item = family[turn % (family.size() + 1) - 1]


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
## sitios. `spare` solo mientras quepa.
func _scatter(extra: Array[String], spare: Array[String] = []) -> void:
	var taken: Array[Vector3] = []
	for pickup: Pickup in $Pickups.get_children():
		taken.append(pickup.position)
	var places: Array[Vector3] = []
	var candidates: Array[Vector3] = []
	var beside_spawn := {}
	for marker: Marker3D in $PatrolPoints.get_children():
		candidates.append(marker.position)
	# Los de aparición, solo si con los de ronda no alcanza.
	for marker: Marker3D in $BotSpawns.get_children() if extra.size() + spare.size() > PACKS else []:
		# A unos pasos: quien reaparece no debe recogerlo sin querer.
		var center := Vector3(0, marker.position.y, 0)
		var near := marker.position.move_toward(center, FROM_SPAWN)
		candidates.append(near)
		beside_spawn[near] = marker.position
	for place in candidates:
		if taken.all(func(at: Vector3) -> bool: return at.distance_to(place) > SPACING):
			places.append(place)
			taken.append(place)
	if extra.size() > places.size():
		push_warning("No cabe todo en el suelo: faltan %d sitios" % (extra.size() - places.size()))
	extra = extra + spare.slice(0, maxi(places.size() - extra.size(), 0))
	for i in mini(extra.size(), places.size()):
		var pickup := Pickup.new()
		pickup.item = extra[i]
		pickup.lying = litter
		pickup.returns = survival == null
		# Salteados, para que lo mismo no quede todo en una esquina.
		pickup.position = places[i * 7 % places.size() if places.size() % 7 != 0 else i]
		pickup.name = "Extra%d" % (i + 1)
		$Pickups.add_child(pickup)
		if beside_spawn.has(pickup.position):
			_unsettled[pickup] = beside_spawn[pickup.position]


func _prepare_navigation() -> void:
	await super()
	_place_unsettled()


## Hacia el centro puede haber un muro o una columna: ya con el mapa hecho, lo que cayó
## dentro pasa a otro lado del punto de aparición.
func _place_unsettled() -> void:
	for pickup: Pickup in _unsettled:
		if not is_instance_valid(pickup):
			continue
		var spawn: Vector3 = _unsettled[pickup]
		var way := spawn.direction_to(pickup.position)
		var found := false
		for away: float in [1.0, 0.6, 1.5]:
			for turn in [0, 1, -1, 2, -2, 3, -3, 4]:
				var place := spawn + way.rotated(Vector3.UP, turn * PI / 4.0) * FROM_SPAWN * away
				if _is_clear(place) and _is_reachable(place) and _is_apart(pickup, place):
					pickup.position = place
					found = true
					break
			if found:
				break
		if not found:
			# Mejor que falte a que quede dentro de un muro.
			pickup.queue_free()
	_unsettled.clear()


func _is_reachable(at: Vector3) -> bool:
	var path := find_path($PlayerSpawn.global_position, to_global(at))
	return not path.is_empty() and path[-1].distance_to(to_global(at)) < 0.6


func _is_apart(pickup: Pickup, at: Vector3) -> bool:
	return $Pickups.get_children().all(func(other: Node3D) -> bool: return other == pickup or other.position.distance_to(at) > SPACING)


## Sitio libre para un objeto.
func _is_clear(at: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.35
	query.shape = ball
	query.transform.origin = to_global(at) + Vector3.UP * 0.6
	query.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_shape(query, 8).all(func(hit: Dictionary) -> bool:
		return hit.collider is CharacterBody3D or hit.collider is RigidBody3D)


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
	var pickups := get_tree().get_nodes_in_group(Pickup.GROUP).filter(func(pickup: Pickup) -> bool: return pickup.is_available())
	for body in fighters:
		if not body.vitality.is_conscious() or body.is_knocked_down:
			continue
		_held[body] = body.chosen_weapon()
		for pickup: Pickup in pickups:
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
	body.body_armor.clear()
	if body.is_ogre:
		if body.is_juggernaut:
			for id: StringName in Catalog.Ogre.PLATING:
				body.body_armor.wear(id, float(body.body_armor.Catalog.PIECES[id].armor) * Catalog.Ogre.PLATING_FACTOR)
			body._weapons.set_rounds(Catalog.Ogre.GUN, body._weapons.magazine(Catalog.Ogre.GUN))
		body.equip(Catalog.Ogre.GUN if body.is_juggernaut else &"unarmed")
		return
	if has_guns:
		body.inventory.add(&"pistol")
		body._weapons.ammo[&"pistol"] = body._weapons.magazine(&"pistol")
	if realistic:
		body.inventory.add(&"bandage", 2)
	body.equip(&"pistol" if has_guns else &"unarmed")
	if teams:
		teams.equip(body)


## Un bot deja en el suelo algo que le pesa de más.
func discard(body: CharacterBody3D, id: StringName) -> void:
	var item: RigidBody3D = body.drop_item(id, body.inventory.count(id))
	if item:
		get_tree().create_timer(LITTER_TIME, false, true).timeout.connect(func() -> void:
			if is_instance_valid(item) and item != player.held_object:
				item.queue_free())


# =============================================================================
# ÚLTIMO EN PIE
# =============================================================================

func _on_state_changed(state: int, body: CharacterBody3D) -> void:
	super(state, body)
	if survival and _waiting.has(body):
		# No vuelve hasta la próxima partida.
		_waiting[body] = INF
		survival.eliminate(body)


func _physics_process(delta: float) -> void:
	super(delta)
	if survival:
		# No hay cuenta atrás que enseñar.
		player_wait = 0.0


## Con una sola vida, caerse del mapa también elimina.
func _leave_map(body: CharacterBody3D) -> void:
	if survival:
		body.take_damage(0.0, body.vitality.max_vitality)
	else:
		super(body)


func ranking() -> Array[CharacterBody3D]:
	if survival:
		return survival.ranking()
	var order := super()
	if teams:
		# Los tuyos arriba.
		return order.filter(func(body: CharacterBody3D) -> bool: return teams.side(body) == 0) \
			+ order.filter(func(body: CharacterBody3D) -> bool: return teams.side(body) == 1)
	return order


## Capturar vale como varios derribos para las mejoras.
func score_of(body: CharacterBody3D) -> int:
	return super(body) + (int(flags.scored.get(body, 0)) * Flags.REWARD if flags else 0)


## La tropa no aprende ni mejora.
func _settle(body: CharacterBody3D) -> void:
	if not (teams and teams.is_troop(body)):
		super(body)


func patrol_point(brain: Brain) -> Vector3:
	if survival:
		return survival.shelter(brain.body.global_position)
	if teams:
		var order: Dictionary = teams.order_for(brain)
		if order.task == teams.Squad.Task.HOLD:
			# Vigila sin alejarse de su puesto.
			var spot: Vector3 = order.place + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(1.0, 3.5)
			return NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, spot)
	return super(brain)


func restart() -> void:
	if survival:
		survival.clear()
	if flags:
		flags.reset()
	if teams:
		teams.reset()
	for brain in brains:
		brain.memory.forget()
	super()
	for item: Node in get_tree().get_nodes_in_group(LooseItem.ITEMS):
		if item != player.held_object:
			item.queue_free()
	if survival:
		survival.begin()
