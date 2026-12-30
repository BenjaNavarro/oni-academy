extends "res://scripts/shooter/shooter_brain.gd"
## Bot de la arena configurable: sirve para cualquier combinación de reglas. Con armas de
## las dos clases elige según la distancia, y con el inventario realista cuida lo que carga
## y guarda los botiquines para cuando hagan falta.

## Lo que mira por delante de los pies (m), con lo que avanza en este tiempo (s), y a partir
## de qué profundidad es un precipicio (m).
const STEP_AHEAD := 0.55
const EDGE_TIME := 0.22
const DEEP := 6.0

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
const Memory = preload("res://scripts/bots/bot_memory.gd")
## Malherido por debajo de esta parte de la vida, y hasta dónde va a curarse (m).
const BADLY_HURT := 0.35
const HEAL_TRIP := 14.0

## Lo que va aprendiendo de cada rival.
var memory := Memory.new()
## A golpes siempre pierde contra el que tiene delante: prefiere pelear de lejos.
var _keeps_away := false

var _treating := 0.0


## Peleando, apartándose o a la carrera se puede ir hacia un borde: si delante no hay suelo
## ni varios metros más abajo, se para. Bajar un piso de un salto sí vale.
func _mind_the_edge() -> void:
	if input.move == Vector2.ZERO or not body.is_on_floor():
		return
	var way := _flat(body.global_basis.orthonormalized() * Vector3(input.move.x, 0.0, input.move.y)).normalized()
	var speed := _flat(body.velocity)
	# Un paso en la dirección de la marcha y lo que tardaría en frenar.
	for ahead: Vector3 in [way * STEP_AHEAD, speed * EDGE_TIME + speed.normalized() * STEP_AHEAD]:
		var from := body.global_position + ahead + Vector3.UP
		if arena.clear_view(from, from + Vector3.DOWN * DEEP):
			# A la carrera no basta con soltar: frena hacia atrás.
			var back := body.global_basis.orthonormalized().inverse() * -speed
			input.move = Vector2(back.x, back.z).limit_length(1.0)
			input.set_held(&"sprint", false)
			return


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
	return not is_gunner() and _fetches() or _retreats_to_heal()


# =============================================================================
# LO QUE APRENDE
# =============================================================================

func remember_fall(other: CharacterBody3D, won: bool) -> void:
	memory.add_result(other, won)


## Cuanto más repite un rival el mismo golpe, más fácil le resulta pararlo.
func _reading(foe: CharacterBody3D) -> float:
	var strike: Strike = foe._melee.strike
	return memory.see_strike(foe, strike.kind, strike.cut) * float(level.get("learn", 0.0))


## A quien vive cubierto, lo agarra.
func _grab_chance() -> float:
	if not is_instance_valid(target):
		return level.grab
	return lerpf(level.grab, 0.95, memory.about(target).guards * float(level.get("learn", 0.0)))


func _sense() -> void:
	super()
	if state == State.FIGHT and is_instance_valid(target) and can_see_target and _target_distance() < DUEL_DISTANCE:
		memory.see_guard(target, target._melee.guard.active)


## Contra quien ya lo ha tumbado varias veces cambia de idea: por la espalda, cubierto y sin
## ir de frente.
func _engage(other: CharacterBody3D) -> void:
	super(other)
	_keeps_away = randf() < memory.trouble(other) * float(level.get("learn", 0.0))
	if _keeps_away:
		_sneaks = true
		_covers_fire = true
		_charging = false


## Malherido y con salud a mano, va a por ella aunque esté peleando.
func _retreats_to_heal() -> bool:
	if float(level.get("learn", 0.0)) <= 0.0 or not _has_goal() or _wanted.data.kind != FloorItems.Kind.HEALTH:
		return false
	return body.vitality.available() < body.vitality.max_vitality * BADLY_HURT and _target_distance() > DUEL_DISTANCE \
		and body.global_position.distance_to(_wanted.global_position) < HEAL_TRIP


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
	_mind_the_edge()


func _choose_weapon() -> void:
	if body.is_ogre:
		return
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
	if gun != &"pistol" and _keeps_away:
		return false
	var limit := RUSH_RANGE if gun == &"pistol" else BLADE_RANGE
	if body.favors(blade):
		limit = RUSH_RANGE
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
