extends RefCounted
## Apoyos de los golpes con las manos o con una vara en el marco local del cuerpo (-Z al frente).
## El reloj del golpe también detiene el giro durante la pausa de impacto.

const Strike = preload("res://scripts/player/melee/melee_strike.gd")
const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")

var hips := Vector3.ZERO
var yaw := 0.0
## Índices 0 izquierda, 1 derecha. El talón gira alrededor del metatarso.
var feet: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var pivot := Vector2.ZERO
var heel := Vector2.ZERO
var weight := 0.0
var step_foot := -1
var _sequence := -1
var _from_weight := 0.0
var _from_hips := Vector3.ZERO
var _from_yaw := 0.0
var _from_feet: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _from_pivot := Vector2.ZERO
var _from_heel := Vector2.ZERO


func reset() -> void:
	_sequence = -1
	hips = Vector3.ZERO
	yaw = 0.0
	weight = 0.0
	step_foot = -1
	pivot = Vector2.ZERO
	heel = Vector2.ZERO
	feet.fill(Vector3.ZERO)


func _release(delta: float) -> void:
	if weight > 0.0:
		# Interrupción por daño o cambio de acción.
		var remaining := move_toward(weight, 0.0, delta / 0.10)
		var fade := remaining / weight
		hips *= fade
		yaw *= fade
		heel *= fade
		pivot *= fade
		for i in 2:
			feet[i] *= fade
		weight = remaining


## El siguiente ataque puede empezar antes de volver a la base.
func _capture(strike: Strike) -> void:
	_sequence = strike.sequence
	_from_weight = weight
	_from_hips = hips
	_from_yaw = yaw
	_from_pivot = pivot
	_from_heel = heel
	_from_feet.assign(feet)


func _blend_from_previous(carry: float) -> void:
	weight += _from_weight * carry
	hips += _from_hips * carry
	yaw += _from_yaw * carry
	pivot = _from_pivot * carry
	heel = _from_heel * carry
	for i in 2:
		feet[i] = _from_feet[i] * carry
