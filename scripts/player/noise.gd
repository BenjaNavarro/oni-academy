extends RefCounted
## El ruido que hace un personaje: los pasos, según cómo se mueve, las caídas y lo que lanza.
## Los bots lo oyen (bot_brain.gd). Un objeto lanzado suena donde da, no donde estás: sirve
## para mandarlos a mirar a otro lado.

const Items = preload("res://scripts/inventory/item_catalog.gd")
## Quien oye: `hear(place, radius, by)`.
const LISTENERS := &"listeners"
## A cuántos metros se oyen los pasos a cada velocidad (m/s).
const STEPS := [Vector2(0.4, 0.0), Vector2(1.5, 3.0), Vector2(2.5, 5.0), Vector2(5.0, 10.0), Vector2(8.0, 14.0)]
## Agachado y despacio no suena. Agachado y corriendo, o deslizándose, a medias.
const CRAWL_SPEED := 0.6
const CRAWL := 1.5
const LOW_RUN := 0.5
## Con la carga por encima de esta parte de la capacidad, el equipo suena.
const HEAVY := 0.7
const HEAVY_FACTOR := 1.3
const OGRE_FACTOR := 1.6
## Aterrizar: velocidad de caída (m/s) -> radio (m). Con las piernas flexionadas, la mitad.
const LANDING_SPEED := Vector2(3.0, 13.0)
const LANDING := Vector2(3.0, 16.0)
## Algo lanzado: cambio de velocidad (m/s) que suena, radios (m) y cuánto se le sigue (s).
const KNOCK := 2.5
const KNOCK_FULL := 12.0
const THROWN := Vector2(6.0, 14.0)
const FOLLOW_TIME := 4.0

## A cuántos metros se le oye ahora.
var radius := 0.0
var _body: CharacterBody3D
var _fall := 0.0
## [objeto, velocidad, tiempo que queda].
var _flying: Array[Array] = []


func setup(body: CharacterBody3D) -> void:
	_body = body


func follow(item: RigidBody3D) -> void:
	_flying.append([item, item.linear_velocity, FOLLOW_TIME])


func tick(delta: float) -> void:
	radius = _steps()
	if not _body.is_on_floor():
		_fall = maxf(_fall, -_body.velocity.y)
	elif _fall > 0.0:
		if _fall > LANDING_SPEED.x:
			var loud := remap(minf(_fall, LANDING_SPEED.y), LANDING_SPEED.x, LANDING_SPEED.y, LANDING.x, LANDING.y)
			make(_body.global_position, loud * (0.5 if _body.is_crouching or _body.is_dashing else 1.0) * _body.stats.noise_factor())
		_fall = 0.0
	for flight in _flying.duplicate():
		if not is_instance_valid(flight[0]):
			_flying.erase(flight)
			continue
		var item: RigidBody3D = flight[0]
		var change := (item.linear_velocity - (flight[1] as Vector3)).length()
		flight[1] = item.linear_velocity
		flight[2] -= delta
		if change > KNOCK:
			make(item.global_position, remap(minf(change, KNOCK_FULL), KNOCK, KNOCK_FULL, THROWN.x, THROWN.y))
		if flight[2] <= 0.0:
			_flying.erase(flight)


func make(place: Vector3, loud: float) -> void:
	_body.get_tree().call_group(LISTENERS, &"hear", place, loud, _body)


func _steps() -> float:
	if not _body.is_on_floor() and not _body.is_wall_running:
		return 0.0
	var speed: float = _body.velocity.length()
	var loud := 0.0
	for i in range(1, STEPS.size()):
		loud = remap(clampf(speed, STEPS[i - 1].x, STEPS[i].x), STEPS[i - 1].x, STEPS[i].x, STEPS[i - 1].y, STEPS[i].y)
		if speed <= STEPS[i].x:
			break
	if _body.is_prone:
		loud = CRAWL if speed > CRAWL_SPEED else 0.0
	elif _body.is_crouching:
		loud = loud * LOW_RUN if _body.is_crouch_running or _body.is_sliding else 0.0
	if _body.is_ogre:
		loud *= OGRE_FACTOR
	elif _body.load_ratio() > HEAVY:
		loud *= HEAVY_FACTOR
	return loud * _body.stats.noise_factor()
