extends "res://scripts/bots/scavenger_brain.gd"
## Bot de la arena con armas cuerpo a cuerpo en el suelo. Empieza a puños, va a por un
## arma mejor que la suya y pelea a la distancia de la que lleva en la mano.

const FloorItems = preload("res://scripts/shooter/shooter_catalog.gd")
const OffHand = preload("res://scripts/player/off_hand.gd")
## Lo que suma a un arma de una mano llevar también un escudo.
const SHIELD_BONUS := 3.0
## Lo que suma poder llevar otra arma corta en la mano secundaria.
const PAIR_BONUS := 2.0
## Y su arma favorita.
const FAVORITE_BONUS := 5.0
## Distancia a la que espera su turno, más allá del alcance de su arma (m).
const RING_MARGIN := 1.15


func setup(owner_body: CharacterBody3D, owner_input: BotKeys, owner_arena: Node, bot_kind: int, bot_level: int) -> void:
	super(owner_body, owner_input, owner_arena, bot_kind, bot_level)
	# Copia propia: cambia con el arma.
	kind = kind.duplicate()
	# Un arma peor que la suya no le interesa.
	_min_worth = Pickup.SPARE_WORTH


func reset() -> void:
	_fight_with(&"unarmed")
	super()


func _fight_with(weapon: StringName) -> void:
	kind.weapon = weapon
	if body.is_ogre:
		return
	if weapon == &"unarmed":
		kind.reach = Catalog.KINDS[Catalog.Kind.BRAWLER].reach
		kind.ring = Catalog.KINDS[Catalog.Kind.BRAWLER].ring
	else:
		kind.reach = Catalog.WEAPON_REACH[weapon]
		kind.ring = kind.reach + RING_MARGIN


func _choose_weapon() -> void:
	if not _can_switch():
		return
	_wield(_best_blade())


## Ni a medio golpe ni a medio poder se cambia de arma.
func _can_switch() -> bool:
	return not (body._weapons.switching or body._melee.is_busy or powers.casting or _leap_time >= 0.0 or _clinch != &"") \
		and body._hands_free()


## Su mejor arma de mano, o los puños.
func _best_blade() -> StringName:
	var armed_with_shield: bool = OffHand.Shields.carried(body.inventory) != &""
	var best: StringName = &"unarmed"
	var best_value := 0.0
	for id: StringName in Strikes.WEAPONS:
		if not body.inventory.has(id):
			continue
		var value: float = FloorItems.ITEMS[id].value
		if armed_with_shield and not OffHand.two_handed(id):
			value += SHIELD_BONUS
		elif body._off_hand.partner_of(id, body.inventory) != &"":
			value += PAIR_BONUS
		if body.favors(id):
			value += FAVORITE_BONUS
		if value > best_value:
			best = id
			best_value = value
	return best


## La saca y elige con qué acompañarla en la otra mano.
func _wield(best: StringName) -> void:
	var hands = body._weapons
	if best != hands.equipped:
		body._make_room_for(best)
		hands.select(best, true)
	if best != kind.weapon:
		_fight_with(best)
	if OffHand.Shields.carried(body.inventory) != &"" and not body.has_shield() and not OffHand.two_handed(best):
		body.toggle_shield()
	elif body._off_hand.item == OffHand.FREE and body._off_hand.available(OffHand.GRIP, best, body.inventory):
		body._off_hand.choose(OffHand.GRIP)


## Con un arma mejor más cerca que el rival, primero va a por ella.
func _fight(delta: float) -> void:
	if not _should_fetch():
		super(delta)
		return
	arena.end_turn(self)
	_set_guard(false)
	_level_view(delta)
	_was_far = true
	_fetch(delta)


func _should_fetch() -> bool:
	return _fetches()


## Hay algo mejor más cerca que el rival.
func _fetches() -> bool:
	if not _has_goal() or not is_instance_valid(target) or not target.vitality.is_conscious() \
			or body._melee.strike.is_busy() or _strike_action != &"":
		return false
	var to_rival := body.global_position.distance_to(target.global_position)
	return to_rival > DUEL_DISTANCE and body.global_position.distance_to(_wanted.global_position) < to_rival
