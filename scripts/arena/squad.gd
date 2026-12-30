extends RefCounted
## La escuadra de un equipo. Reúne lo que ven los suyos, el capitán elige un plan y reparte
## órdenes. El plan se elige por cómo ha ido antes en esta partida: si pierde terreno, prueba
## otro. Con el capitán en el suelo no hay órdenes nuevas: la tropa sigue con las últimas.

enum Plan { TOGETHER, PINCER, HOLD }
## ADVANCE: a por un rival. HOLD: guardar un sitio. FETCH: ir a por una bandera. CHASE: a por
## quien se lleva la tuya. ESCORT: junto a quien lleva la suya. HOME: volver con ella.
enum Task { NONE, ADVANCE, HOLD, FETCH, CHASE, ESCORT, HOME }

const PLAN_NAMES := {Plan.TOGETHER: "Avancen juntos", Plan.PINCER: "Rodéenlos", Plan.HOLD: "Aguanten la posición"}
## Lo que dura un plan (s), y lo que tiene que perder para abandonarlo antes.
const PLAN_TIME := 25.0
const SETBACK := 2.0
const THINK := 0.5
## Lo que vale saber dónde estaba un rival (s).
const FRESH := 7.0
## Con tantos menos en pie que el rival, se repliega hasta que vuelvan.
const OUTNUMBERED := 2
## Con qué frecuencia prueba un plan que no es el que mejor le va.
const CURIOSITY := 0.15
## Hasta dónde busca un sitio para rodear (m).
const FLANK_RANGE := 16.0

var teams: Node3D
var side := 0
var members: Array[Node] = []
var captain: Node
var plan := Plan.TOGETHER
## Cuánto le ha rendido cada plan.
var worth := {}
## Rival -> [dónde lo vieron, cuándo].
var known := {}

var _orders := {}
var _clock := 0.0
var _think_left := 0.0
var _plan_left := 0.0
var _lead_before := 0.0
var _rally := Vector3.INF


func _init(owner_teams: Node3D, which: int) -> void:
	teams = owner_teams
	side = which


func enlist(brain: Node, leads: bool) -> void:
	members.append(brain)
	if leads:
		captain = brain


func reset() -> void:
	worth.clear()
	known.clear()
	_orders.clear()
	_plan_left = 0.0
	_think_left = 0.0
	_rally = Vector3.INF


## Qué está mandando, dicho para el jugador.
func order_name() -> String:
	if teams.arena.flags:
		if teams.arena.flags.carriers[side]:
			return "Recuperen la bandera"
		if teams.arena.flags.carriers[1 - side]:
			return "Cubran a quien lleva la suya"
	elif _is_outnumbered():
		return "Replegarse"
	return PLAN_NAMES[plan]


## Alguien puede dar órdenes nuevas.
func is_led() -> bool:
	return captain != null and captain.body.vitality.is_conscious()


func order_for(brain: Node) -> Dictionary:
	return _orders.get(brain, {"task": Task.NONE})


func tick(delta: float) -> void:
	_clock += delta
	_plan_left -= delta
	_think_left -= delta
	for brain in members:
		if brain.can_see_target and is_instance_valid(brain.target):
			known[brain.target] = [brain.target.global_position, _clock]
	if _think_left > 0.0:
		return
	_think_left = THINK
	# Sin capitán solo cambia lo que nadie tiene que ordenar: quién lleva una bandera.
	if not is_led():
		_carry_home()
		return
	_review()
	_orders.clear()
	if teams.arena.flags:
		_share_flag_work(_able())
	else:
		_share_fight(_able())
	_carry_home()


func _able() -> Array[Node]:
	return members.filter(func(brain: Node) -> bool: return brain.body.vitality.is_conscious())


func _give(brain: Node, task: Task, place: Vector3, foe: Node = null) -> void:
	_orders[brain] = {"task": task, "place": place, "foe": foe}


# =============================================================================
# EL PLAN
# =============================================================================

func _review() -> void:
	var lead: float = teams.lead(side)
	if _plan_left > 0.0 and lead > _lead_before - SETBACK:
		return
	if _lead_before != INF and _orders.size() > 0:
		# Cuenta más lo reciente: el rival también cambia.
		worth[plan] = lerpf(worth.get(plan, 0.0), lead - _lead_before, 0.6)
	plan = _best_plan()
	_plan_left = PLAN_TIME
	_lead_before = lead


func _best_plan() -> Plan:
	var learns: float = captain.level.get("learn", 0.0)
	# Un capitán torpe no saca conclusiones.
	if randf() > learns or randf() < CURIOSITY:
		return Plan.values().pick_random()
	var best := plan
	var most := -INF
	for each: Plan in Plan.values():
		# Lo que no ha probado vale lo mismo que quedarse igual.
		var value: float = worth.get(each, 0.1) + randf() * 0.05
		if value > most:
			most = value
			best = each
	return best


func _is_outnumbered() -> bool:
	return teams.standing(side) + OUTNUMBERED <= teams.standing(1 - side)


# =============================================================================
# POR DERRIBOS
# =============================================================================

func _share_fight(able: Array[Node]) -> void:
	var foe := _focus()
	if plan == Plan.HOLD or _is_outnumbered():
		var post: Vector3 = teams.bases[side].lerp(teams.bases[1 - side], 0.22)
		for brain in able:
			_give(brain, Task.HOLD, _on_mesh(post), foe)
		return
	var place := _rally_point() if foe == null else known[foe][0] as Vector3
	var around := _flank(place) if plan == Plan.PINCER and foe else Vector3.INF
	for i in able.size():
		var brain := able[i]
		# La mitad va por el otro lado; cuando llega, se echa encima.
		var wide: bool = i % 2 == 1 and around != Vector3.INF and brain.body.global_position.distance_to(around) > 3.0 \
			and brain.body.global_position.distance_to(place) > 6.0
		_give(brain, Task.ADVANCE, around if wide else place, foe)


## A por quién: el más malherido y cercano de los que han visto hace poco.
func _focus() -> CharacterBody3D:
	var best: CharacterBody3D
	var least := INF
	for foe: CharacterBody3D in known:
		if not is_instance_valid(foe) or not foe.vitality.is_conscious() or _clock - float(known[foe][1]) > FRESH:
			continue
		var distance: float = captain.body.global_position.distance_to(known[foe][0])
		var score: float = foe.vitality.available() / foe.vitality.max_vitality + distance / 25.0
		if score < least:
			least = score
			best = foe
	return best


## Sin nadie a la vista, la escuadra se mueve junta de un punto a otro.
func _rally_point() -> Vector3:
	if _rally == Vector3.INF or captain.body.global_position.distance_to(_rally) < 4.0:
		var markers: Array = teams.arena.get_node(^"PatrolPoints").get_children()
		_rally = (markers.pick_random() as Marker3D).global_position
	return _rally


## Un punto de ronda al otro lado del rival, visto desde los suyos.
func _flank(place: Vector3) -> Vector3:
	var from: Vector3 = captain.body.global_position
	var ahead := from.direction_to(place)
	var best := Vector3.INF
	var most := 0.1
	for marker: Marker3D in teams.arena.get_node(^"PatrolPoints").get_children():
		var beyond := marker.global_position - place
		if beyond.length() < 5.0 or beyond.length() > FLANK_RANGE:
			continue
		var score := beyond.normalized().dot(ahead)
		if score > most:
			most = score
			best = marker.global_position
	return best


func _on_mesh(place: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(teams.arena.get_world_3d().navigation_map, place)


# =============================================================================
# LA BANDERA
# =============================================================================

func _share_flag_work(able: Array[Node]) -> void:
	var flags: Node3D = teams.arena.flags
	var thief: CharacterBody3D = flags.carriers[side]
	var ours: CharacterBody3D = flags.carriers[1 - side]
	var own_place: Vector3 = flags.place_of(side)
	var prize: Vector3 = flags.place_of(1 - side)
	var left := able.filter(func(brain: Node) -> bool: return brain.body != ours)
	if thief:
		_nearest_first(left, own_place)
		# Si también llevan la suya, la mitad la protege.
		var chasers := left.size() if ours == null else ceili(left.size() * 0.5)
		for brain in left.slice(0, chasers):
			_give(brain, Task.CHASE, own_place, thief)
		left = left.slice(chasers)
	elif not flags.is_home(side):
		_nearest_first(left, own_place)
		for brain in left.slice(0, 2):
			_give(brain, Task.FETCH, own_place)
		left = left.slice(2)
	if ours:
		for brain in left:
			_give(brain, Task.ESCORT, ours.global_position)
		return
	_nearest_first(left, prize)
	var guards: int = {Plan.TOGETHER: mini(1, left.size() - 1), Plan.PINCER: 0, Plan.HOLD: left.size() - 1}[plan]
	var raiders := left.size() - maxi(guards, 0)
	for i in left.size():
		if i < raiders:
			_give(left[i], Task.FETCH, prize)
		else:
			_give(left[i], Task.HOLD, teams.bases[side])


## Quien lleva la bandera no necesita que se lo ordenen.
func _carry_home() -> void:
	var flags: Node3D = teams.arena.flags
	if flags == null:
		return
	for brain in members:
		if flags.carriers[1 - side] == brain.body:
			_give(brain, Task.HOME, teams.bases[side])
		elif order_for(brain).task == Task.HOME:
			_orders.erase(brain)


func _nearest_first(brains: Array, place: Vector3) -> void:
	brains.sort_custom(func(a: Node, b: Node) -> bool:
		return a.body.global_position.distance_squared_to(place) < b.body.global_position.distance_squared_to(place))
