extends RefCounted
## Estado de un atributo en un personaje. Una instancia por personaje y atributo.

var definition: Resource
## Capacidad mínima natural (nivel de origen).
var base_value := 0.0
## Nivel actual; la parte decimal es el progreso hacia el siguiente.
var level := 0.0
var historical_peak := 0.0


func _init(def: Resource, initial_level := 0.0) -> void:
	definition = def
	start_at(initial_level)


## Fija el nivel como si el personaje partiera de él: olvida lo entrenado antes.
func start_at(initial_level: float) -> void:
	base_value = maxf(initial_level, 0.0)
	level = base_value
	historical_peak = base_value


## Nivel que se conserva durante la inactividad: base + retención × (máximo − base).
func retained_value() -> float:
	return base_value + definition.retention_ratio * maxf(historical_peak - base_value, 0.0)


func efficiency() -> float:
	return definition.get_efficiency(level)


## Suma experiencia y devuelve los niveles ganados. Por debajo del máximo
## histórico aplica la memoria muscular; al superarlo vuelve la dificultad normal.
func add_xp(amount: float, multiplier := 1.0) -> float:
	var xp := maxf(amount, 0.0) * maxf(multiplier, 0.0)
	var start := level
	var steps := 0
	while xp > 0.0 and steps < 100000:
		steps += 1
		var whole := floorf(level)
		var required: float = definition.get_required_xp(whole)
		var boost := 1.0
		var boundary := whole + 1.0
		if level < historical_peak:
			boost = maxf(definition.relearning_multiplier, 1.0)
			boundary = minf(boundary, historical_peak)
		var xp_to_boundary: float = (boundary - level) * required / boost
		if xp >= xp_to_boundary:
			xp -= xp_to_boundary
			level = boundary
		else:
			level += xp * boost / required
			xp = 0.0
	historical_peak = maxf(historical_peak, level)
	return level - start


## Pérdida por inactividad: nunca baja del nivel consolidado. Devuelve lo perdido.
func detrain(amount: float) -> float:
	var floor_level := minf(retained_value(), level)
	var lost := minf(maxf(amount, 0.0), level - floor_level)
	level -= lost
	return lost
