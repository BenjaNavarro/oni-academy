extends "res://scripts/arena/arena_brain.gd"
## Bot de «Último en pie»: lo de siempre, pero sin que lo pille la zona. Sale con tiempo
## hacia el círculo siguiente y, si ya está fuera, entrar va antes que pelear.

## Lo que avanza de media por el mapa, con rodeos (m/s), y lo que sale antes de tiempo (s).
const PACE := 1.8
const SPARE_TIME := 7.0
## Con el rival así de cerca se defiende aunque toque irse (m), hasta que la zona le saca
## esta ventaja (m).
const CORNERED := 2.4
const BURNING := 1.5
## Mientras quede este tiempo todavía va a por cosas que quedarán fuera (s).
const LOOT_TIME := 25.0

var _shelter := Vector3.INF
var _shelter_phase := -1


func reset() -> void:
	super()
	_shelter = Vector3.INF


func _patrol(delta: float) -> void:
	if not _escape(delta):
		super(delta)


func _search(delta: float) -> void:
	if not _escape(delta):
		super(delta)


func _fight(delta: float) -> void:
	# Darle la espalda a quien tiene encima sale caro; quedarse quemándose, más.
	var cornered: bool = is_instance_valid(target) and can_see_target and _target_distance() < CORNERED \
		and arena.survival.zone.margin(body.global_position) > -BURNING
	if cornered or not _escape(delta):
		super(delta)


## Va hacia la zona que va a quedar, si le toca. Verdadero mientras se ocupa de eso.
func _escape(delta: float) -> bool:
	var zone = arena.survival.zone
	if not _must_leave(zone):
		_shelter = Vector3.INF
		return false
	if _shelter == Vector3.INF or _shelter_phase != zone.phase or _stuck_count > 5:
		_shelter = arena.survival.nearest_shelter(body.global_position)
		_shelter_phase = zone.phase
		_stuck_count = 0
	arena.end_turn(self)
	_set_guard(false)
	_burst_left = 0.0
	input.set_held(&"attack", false)
	input.set_held(&"crouch", false)
	_level_view(delta)
	_was_far = true
	if _go_to(_shelter, true, delta):
		_shelter = Vector3.INF
	return true


func _must_leave(zone: Node3D) -> bool:
	if zone.margin(body.global_position) < 1.0 and not zone.is_closed:
		return true
	var away: float = -zone.next_margin(body.global_position)
	return away > 0.0 and away / PACE + SPARE_TIME > zone.time_to_close()


func _is_worth_the_trip(pickup: Pickup) -> bool:
	var zone = arena.survival.zone
	return zone.margin(pickup.global_position) > 1.0 \
		and (zone.next_margin(pickup.global_position) > 0.0 or zone.time_to_close() > LOOT_TIME)
