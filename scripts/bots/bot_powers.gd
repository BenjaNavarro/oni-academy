extends RefCounted
## Los poderes de un bot: cuál conviene, apuntar y pulsar F, igual que el jugador. Lo usa
## cualquier cerebro (bot_brain.gd) y solo hace algo con los poderes que el cuerpo tenga.
## Con qué frecuencia los usa y cuánto falla dependen de su dificultad (bot_catalog.gd).

const Abilities = preload("res://scripts/player/abilities/ability_catalog.gd")
const Controller = preload("res://scripts/player/abilities/ability_controller.gd")
const OffHand = preload("res://scripts/player/off_hand.gd")

enum Phase { NONE, AIM, CAST, HEAL, HOLD, CHARGE }

## Cada cuánto mira si le conviene alguno, y lo que espera si decide que no (s).
const THINK := 0.25
const DOUBT := Vector2(1.0, 2.2)
## Ángulo (rad) con el que da la mira por buena y tiempo máximo buscándola (s).
const ON_TARGET := 0.05
const AIM_LIMIT := 1.6
## Parte de la vida por debajo de la que se cura, y hasta dónde.
const HURT := 0.6
const HEALED := 0.95
## Con un rival más cerca que esto (m) no se pone a curarse, y deja de hacerlo.
const SAFE := 5.5
const THREAT := 3.5
## Concentración con la que elige el escudo de energía y con la que lo deja.
const SHIELD_FROM := 45.0
const SHIELD_TO := 8.0
## Entre qué distancias (m) se echa encima con el Súper dash.
const DASH_GAP := Vector2(4.5, 13.0)
## Lo que sostiene en el aire a un rival antes de lanzarlo (s).
const HOLD_TIME := 0.6

## Elige, apunta o lanza uno: el cerebro no pelea mientras tanto.
var casting: bool:
	get:
		return _phase != Phase.NONE
## Cuántas veces ha usado cada uno.
var used := {}

var _brain: Node
var _body: CharacterBody3D
var _phase := Phase.NONE
var _id: StringName = &""
## Lo que llevaba en la mano secundaria.
var _kept: StringName = OffHand.FREE
var _time := 0.0
var _think_left := 0.0
var _rest := 0.0
var _error := Vector3.ZERO
var _throw_at := Vector3.ZERO


func setup(brain: Node) -> void:
	_brain = brain
	_body = brain.body
	_think_left = randf() * THINK
	_body.abilities.cast.connect(func(id: StringName) -> void: used[id] = int(used.get(id, 0)) + 1)


func reset() -> void:
	interrupt()
	_rest = randf_range(1.0, 3.0)


## Perdió el control, o hay algo más urgente.
func interrupt() -> void:
	if casting:
		_finish(DOUBT)


## Verdadero mientras esté ocupado con un poder.
func think(delta: float) -> bool:
	_rest -= delta
	_think_left -= delta
	if casting:
		return _advance(delta)
	_keep_stance()
	if _think_left > 0.0 or _rest > 0.0 or _body.abilities.owned().is_empty():
		return false
	_think_left = THINK
	if not _body.abilities._can_cast():
		return false
	var options := _useful()
	if options.is_empty():
		return false
	if randf() > float(_brain.level.power):
		_think_left = randf_range(DOUBT.x, DOUBT.y)
		return false
	_start(options.pick_random())
	return true


# =============================================================================
# CUÁL
# =============================================================================

## Los que sirven ahora mismo. Curarse va por delante de los demás.
func _useful() -> Array[StringName]:
	var options: Array[StringName] = []
	var life: float = _life()
	var foe: CharacterBody3D = _foe()
	if _has(Abilities.HEAL) and life < HURT and _body.concentration > Abilities.HEAL_DRAIN and _threat() > SAFE:
		return [Abilities.HEAL]
	if foe == null or foe.is_knocked_down or foe.is_getting_up or foe.is_lifted:
		return options
	var gap := _gap(foe)
	if _has(Abilities.LIGHTNING) and gap > 2.2 and gap < _reach(Abilities.LIGHTNING):
		options.append(Abilities.LIGHTNING)
	if _has(Abilities.MIND_TRICK) and gap > 2.0 and gap < _reach(Abilities.MIND_TRICK) and foe.can_be_dazed():
		options.append(Abilities.MIND_TRICK)
	if _has(Abilities.TELEKINESIS) and gap > 3.5 and gap < minf(_body._tk.reach() - 2.0, 11.0) \
			and _body.concentration > 45.0 and foe.can_be_lifted():
		options.append(Abilities.TELEKINESIS)
	# A tiros se delata al momento: es para quien pelea de cerca o para quien huye.
	if _has(Abilities.INVISIBILITY) and not _body.abilities.invisible and not _brain.is_gunner() \
			and _body.concentration > 50.0 and gap > 4.0 and gap < 14.0:
		options.append(Abilities.INVISIBILITY)
	if _has(Abilities.SUPER_DASH) and gap > DASH_GAP.x and gap < minf(_dash_reach(), DASH_GAP.y) and not _brain.is_gunner() \
			and _body.concentration > 45.0 and _body.can_super_dash() and _safe_way(foe):
		options.append(Abilities.SUPER_DASH)
	return options


func _dash_reach() -> float:
	return Controller.SuperDash.reach(_body.abilities.values(Abilities.SUPER_DASH), 1.0)


## Hay suelo a su altura hasta el rival y un poco más allá, y nada en medio.
func _safe_way(foe: CharacterBody3D) -> bool:
	var way := foe.global_position - _body.global_position
	if absf(way.y) > 0.6 or not _brain.arena.clear_view(_body.global_position + Vector3.UP * 0.5, foe.global_position + Vector3.UP * 0.5):
		return false
	var far := way.length() + 3.0
	var step := 1.0
	while step < far:
		var at := _body.global_position + way.normalized() * step
		if _brain.arena.clear_view(at + Vector3.UP * 0.5, at + Vector3.DOWN * 0.9):
			return false
		step += 1.0
	return true


func _has(id: StringName) -> bool:
	return _body.abilities.rank(id) > 0 and _body.abilities.is_affordable(id)


func _reach(id: StringName) -> float:
	return float(_body.abilities.values(id).range) * 0.9


func _life() -> float:
	return _body.vitality.available() / _body.vitality.max_vitality


## Su rival, si lo tiene a la vista.
func _foe() -> CharacterBody3D:
	var foe: CharacterBody3D = _brain.target if is_instance_valid(_brain.target) else null
	return foe if foe and _brain.can_see_target and foe.vitality.is_conscious() and not foe.is_hidden_from(_body) else null


func _gap(other: CharacterBody3D) -> float:
	return _body.global_position.distance_to(other.global_position)


## A qué distancia está el rival más cercano que puede hacerle algo.
func _threat() -> float:
	var nearest := INF
	for other: CharacterBody3D in _brain.arena.rivals_of(_body):
		if other.is_knocked_down or other.is_dazed or other.is_lifted or other.is_hidden_from(_body):
			continue
		var gap := _gap(other)
		# Quien dispara molesta desde más lejos.
		if other._weapons.equipped in other._weapons.GUNS and _brain.can_see_target and other == _brain.target:
			gap *= 0.4
		nearest = minf(nearest, gap)
	return nearest


## Sin nada mejor en la otra mano, pelea con el escudo de energía mientras le dure.
func _keep_stance() -> void:
	var hand = _body._off_hand
	if hand.item == Abilities.FORCE_SHIELD:
		if _body.concentration < SHIELD_TO or _brain.state != _brain.State.FIGHT or _body.abilities.rank(Abilities.FORCE_SHIELD) == 0:
			hand.choose(OffHand.FREE)
	elif hand.item == OffHand.FREE and not hand.busy and _brain.state == _brain.State.FIGHT and not _body.abilities.invisible \
			and _body.abilities.rank(Abilities.FORCE_SHIELD) > 0 and _body.concentration > SHIELD_FROM \
			and (not _brain.is_gunner() or _life() < HURT):
		hand.choose(Abilities.FORCE_SHIELD)


# =============================================================================
# USARLO
# =============================================================================

func _start(id: StringName) -> void:
	_id = id
	_kept = _body._off_hand.item
	_time = 0.0
	_error = _brain._miss()
	_brain._set_guard(false)
	_brain.input.set_held(&"attack", false)
	_brain.input.set_held(&"sprint", false)
	_brain.arena.end_turn(_brain)
	_body._off_hand.choose(id)
	_phase = Phase.HEAL if id == Abilities.HEAL else Phase.AIM
	if _phase == Phase.HEAL:
		_brain.input.set_held(&"function", true)


func _finish(rest: Vector2) -> void:
	_phase = Phase.NONE
	_brain.input.set_held(&"function", false)
	var hand = _body._off_hand
	if hand.item == _id:
		hand.choose(_kept if hand.available(_kept, _body._main_hand(), _body.inventory) else OffHand.FREE)
	_rest = randf_range(rest.x, rest.y)


func _rested() -> Vector2:
	return Vector2(_brain.level.power_rest[0], _brain.level.power_rest[1])


func _advance(delta: float) -> bool:
	_time += delta
	match _phase:
		Phase.HEAL:
			return _heal(delta)
		Phase.AIM:
			return _aim(delta)
		Phase.HOLD:
			return _toss(delta)
		Phase.CHARGE:
			return _charge(delta)
	# El gesto termina antes de volver a lo que llevaba.
	if _time > OffHand.CAST_TIME + 0.05:
		_finish(_rested())
		return false
	return true


func _heal(delta: float) -> bool:
	var started: bool = _time > Controller.BUFFER + 0.1
	if _life() > HEALED or _threat() < THREAT or (started and not _body.abilities.healing):
		_finish(DOUBT)
		return false
	var foe := _foe()
	if foe:
		# Se aleja sin darle la espalda.
		_brain._face(foe.global_position, delta)
		_brain._hold_distance(_gap(foe), 10.0, 0.5, delta)
	return true


func _aim(delta: float) -> bool:
	var foe := _foe()
	# Un golpe que ya viene es más urgente.
	if foe == null or _time > AIM_LIMIT or _brain._incoming() != null:
		_finish(DOUBT)
		return false
	var gap := _gap(foe)
	# A quien se levanta se le toca con la mira, no basta con pasar cerca.
	var drift := 0.35 if _id == Abilities.TELEKINESIS else 1.0
	var miss: float = _brain._aim_at(Controller.chest_of(foe) + _error * gap * drift, delta)
	_brain._hold_distance(gap, gap, 0.6, delta)
	if miss < ON_TARGET and _id == Abilities.SUPER_DASH:
		_brain.input.set_held(&"function", true)
		_time = 0.0
		_phase = Phase.CHARGE
		return true
	if miss < ON_TARGET and _time > float(_brain.level.aim) * 0.4:
		_brain.input.tap(&"function")
		_time = 0.0
		_phase = Phase.CAST
		if _id == Abilities.TELEKINESIS:
			_throw_at = _best_throw(foe)
			_phase = Phase.HOLD
		elif _id == Abilities.INVISIBILITY:
			_brain.vanish()
	return true


## Carga lo justo para alcanzarlo, sin dejar de mirarlo, y sale.
func _charge(delta: float) -> bool:
	var foe := _foe()
	var dash = _body.abilities.dash
	if foe == null or (not dash.charging and _time > 0.2):
		# Cambiar de mano antes de soltar F anula la carga.
		dash.cancel()
		_finish(DOUBT)
		return false
	_brain._aim_at(Controller.chest_of(foe) + _error * _gap(foe) * 0.5, delta)
	if dash.charging and dash.reach(_body.abilities.values(Abilities.SUPER_DASH), dash.charge) >= minf(_gap(foe) + 0.5, _dash_reach()):
		_brain.input.set_held(&"function", false)
		_time = 0.0
		_phase = Phase.CAST
	return true


## Con el rival en el aire: busca dónde estrellarlo y lo lanza.
func _toss(delta: float) -> bool:
	if _body._tk.held == null:
		# Todavía sale la mano, no lo alcanzó, o ya lo lanzó.
		if _time > 0.3:
			_finish(_rested())
			return false
		return true
	var miss: float = _brain._aim_at(_throw_at, delta)
	if _time > HOLD_TIME and (miss < 0.12 or _time > HOLD_TIME * 3.0):
		_brain.input.tap(&"attack")
		used[Abilities.TELEKINESIS] = int(used.get(Abilities.TELEKINESIS, 0)) + 1
		_time = 0.0
		_phase = Phase.CAST
	return true


## Otro rival al que tirárselo encima; si no, la pared más cercana.
func _best_throw(lifted: CharacterBody3D) -> Vector3:
	var eyes := Controller.chest_of(_body)
	for other: CharacterBody3D in _brain.arena.rivals_of(_body):
		if other != lifted and _gap(other) < 14.0 and _brain.arena.clear_view(eyes, Controller.chest_of(other)):
			return Controller.chest_of(other)
	for reach in [4.0, 7.0, 10.0]:
		for step in 8:
			var way := (-_body.global_basis.z.normalized()).rotated(Vector3.UP, TAU * step / 8.0)
			if not _brain.arena.clear_view(eyes, eyes + way * reach):
				return eyes + way * reach
	return Controller.chest_of(lifted) + Vector3.UP
