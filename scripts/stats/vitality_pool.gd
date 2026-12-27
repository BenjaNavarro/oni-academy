extends RefCounted
## Vitalidad con dos tipos de daño. El trauma (golpes) se recupera solo y puede
## dejar inconsciente; las heridas persisten hasta recibir tratamiento y, al
## alcanzar el máximo, matan. Una instancia por personaje.

enum State { CONSCIOUS, UNCONSCIOUS, DEAD }

signal state_changed(new_state: int)

var max_vitality: float
var trauma := 0.0
var wounds := 0.0
## Heridas nuevas por segundo mientras haya sangrado.
var bleed_rate := 0.0
## Se recupera la conciencia cuando el trauma baja de esta fracción de la
## vitalidad no herida (la histéresis evita parpadear entre estados).
var wake_ratio := 0.6
## Fuera de combate: ya no despierta solo, hace falta revive(). Lo usan las arenas.
var is_out := false
var state: int = State.CONSCIOUS


func _init(maximum: float) -> void:
	max_vitality = maxf(maximum, 1.0)


## Vitalidad disponible: max(0, máximo − heridas − trauma).
func available() -> float:
	return maxf(0.0, max_vitality - wounds - trauma)


func is_conscious() -> bool:
	return state == State.CONSCIOUS


func is_dead() -> bool:
	return state == State.DEAD


func set_max(maximum: float) -> void:
	max_vitality = maxf(maximum, 1.0)
	_clamp_and_evaluate()


## Daño recibido. Un golpe suele traer solo trauma; un corte, heridas y sangrado.
func take_damage(trauma_amount: float, wound_amount := 0.0, new_bleed_rate := 0.0) -> void:
	if state == State.DEAD:
		return
	trauma += maxf(trauma_amount, 0.0)
	wounds += maxf(wound_amount, 0.0)
	bleed_rate = maxf(bleed_rate, maxf(new_bleed_rate, 0.0))
	_clamp_and_evaluate()


## El trauma se recupera con el tiempo, incluso inconsciente; el sangrado agrega heridas.
func tick(delta: float, trauma_recovery_rate: float) -> void:
	if state == State.DEAD:
		return
	if bleed_rate > 0.0:
		wounds += bleed_rate * delta
	trauma = maxf(0.0, trauma - maxf(trauma_recovery_rate, 0.0) * delta)
	_clamp_and_evaluate()


## Vendaje: detiene el sangrado sin curar heridas.
func bandage() -> void:
	bleed_rate = 0.0


## Tratamiento: recupera heridas. No revive a un personaje muerto.
func treat(amount: float) -> void:
	if state == State.DEAD:
		return
	wounds = maxf(0.0, wounds - maxf(amount, 0.0))
	_clamp_and_evaluate()


## La curación gasta primero sus puntos en heridas y el resto en trauma.
func heal(amount: float) -> void:
	if not is_conscious() or amount <= 0.0:
		return
	trauma = maxf(0.0, trauma - maxf(0.0, amount - wounds))
	treat(amount)


## Recupera toda la vitalidad, también tras morir (reaparición en una arena).
func revive() -> void:
	trauma = 0.0
	wounds = 0.0
	bleed_rate = 0.0
	is_out = false
	if state != State.CONSCIOUS:
		state = State.CONSCIOUS
		state_changed.emit(state)


func _clamp_and_evaluate() -> void:
	wounds = minf(wounds, max_vitality)
	trauma = clampf(trauma, 0.0, max_vitality - wounds)
	var next := state
	if wounds >= max_vitality:
		next = State.DEAD
	elif state == State.CONSCIOUS and available() <= 0.0:
		next = State.UNCONSCIOUS
	elif state == State.UNCONSCIOUS and not is_out and trauma <= wake_ratio * (max_vitality - wounds):
		next = State.CONSCIOUS
	if next != state:
		state = next
		if next == State.DEAD:
			bleed_rate = 0.0
		state_changed.emit(next)
