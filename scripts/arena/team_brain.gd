extends "res://scripts/arena/arena_brain.gd"
## Bot de los modos por equipos: aprende y pelea como cualquiera, pero cumple lo que toca en
## su escuadra (squad.gd). Pelear va antes que la orden salvo que la orden corra más prisa.

const Squad = preload("res://scripts/arena/squad.gd")
const Task = Squad.Task
## Lo cerca que se queda de un sitio que guarda, y de quien escolta (m).
const POST := 4.0
const ESCORT_GAP := 3.5
## Con la bandera, o a por ella, solo se para con alguien así de cerca (m).
const CORNERED := 2.4
## A esta distancia de una bandera suelta no se entretiene (m).
const SNATCH := 10.0
## Persiguiendo a un ladrón, ignora a quien esté más lejos que esto (m).
const BRUSH_OFF := 4.0


func _order() -> Dictionary:
	return arena.teams.order_for(self)


func _patrol(delta: float) -> void:
	if not _obey(delta):
		super(delta)


func _search(delta: float) -> void:
	if not _obey(delta):
		super(delta)


func _fight(delta: float) -> void:
	if not (_is_urgent() and _obey(delta)):
		super(delta)


## La orden no puede esperar a que acabe la pelea.
func _is_urgent() -> bool:
	if body._melee.strike.is_busy() or _strike_action != &"" or body._melee.stagger_left > 0.0:
		return false
	var order := _order()
	var gap := _target_distance() if is_instance_valid(target) and can_see_target else INF
	match order.task:
		Task.HOME:
			return gap > CORNERED or body.global_position.distance_to(order.place) < SNATCH * 0.5
		Task.FETCH:
			return gap > CORNERED and body.global_position.distance_to(order.place) < SNATCH
		Task.CHASE:
			return target != order.foe and gap > BRUSH_OFF
	return false


## Va a donde le toca. Falso si ya está y puede hacer lo suyo.
func _obey(delta: float) -> bool:
	var order := _order()
	if order.task == Task.NONE:
		return false
	var away := body.global_position.distance_to(order.place)
	var near := 0.0
	match order.task:
		Task.HOLD:
			near = POST
		Task.ESCORT:
			near = ESCORT_GAP
		Task.ADVANCE:
			near = 2.5
	if away <= near:
		return false
	arena.end_turn(self)
	_set_guard(false)
	_burst_left = 0.0
	input.set_held(&"attack", false)
	input.set_held(&"crouch", false)
	_level_view(delta)
	_was_far = true
	if _go_to(order.place, true, delta) and near > 0.0:
		return false
	if _stuck_count > 5:
		_stuck_count = 0
		_path.clear()
	return true


## Si tiene delante al que la escuadra quiere tumbar, va a por ese.
func _sense() -> void:
	super()
	var foe: Variant = _order().get("foe")
	if state != State.FIGHT or not is_instance_valid(foe) or foe == target or not foe.vitality.is_conscious():
		return
	var distance := body.global_position.distance_to(foe.global_position)
	if _target_distance() > BRUSH_OFF and _sees(foe, distance):
		target = foe
		can_see_target = true
