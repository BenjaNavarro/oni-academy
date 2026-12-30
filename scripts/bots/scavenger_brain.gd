extends "res://scripts/bots/bot_brain.gd"
## Bot que recoge lo que hay en el suelo: sin rival a la vista va a por lo que más le
## sirve y, si puede, peleando también. Cada modo decide qué arma usa.

const Pickup = preload("res://scripts/shooter/shooter_pickup.gd")

## Peleando, se desvía a por algo que tenga así de cerca (m).
const GRAB_RANGE := 7.0

var _wanted: Pickup
var _think_left := 0.0
## Lo que le sirva menos que esto no merece el viaje.
var _min_worth := 0.0


func reset() -> void:
	super()
	_wanted = null


func _physics_process(delta: float) -> void:
	_think_left -= delta
	if _think_left <= 0.0:
		_think_left = 0.4
		_choose_weapon()
		_wanted = _best_pickup(INF if state != State.FIGHT else GRAB_RANGE)
	super(delta)


func _choose_weapon() -> void:
	pass


func _best_pickup(within: float) -> Pickup:
	var best: Pickup
	var best_score := 0.0
	for pickup: Pickup in body.get_tree().get_nodes_in_group(Pickup.GROUP):
		if not pickup.is_available() or not _is_worth_the_trip(pickup):
			continue
		var distance := body.global_position.distance_to(pickup.global_position)
		var worth := pickup.appeal(body)
		if distance > within or worth <= _min_worth:
			continue
		var score := worth / (distance + 6.0)
		if score > best_score:
			best = pickup
			best_score = score
	return best


## Lo que un modo descarta por dónde está, aunque sirva.
func _is_worth_the_trip(_pickup: Pickup) -> bool:
	return true


func _has_goal() -> bool:
	return is_instance_valid(_wanted) and _wanted.is_available() and _wanted.appeal(body) > _min_worth


func _patrol(delta: float) -> void:
	if not _has_goal():
		super(delta)
		return
	_level_view(delta)
	if _stare(delta):
		return
	_wait_left = 0.0
	_fetch(delta)


func _fetch(delta: float) -> void:
	_go_to(_wanted.global_position, true, delta)
	if _stuck_count > 5:
		_wanted = null
		_stuck_count = 0
