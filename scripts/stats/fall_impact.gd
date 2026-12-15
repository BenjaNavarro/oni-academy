extends RefCounted
## Consecuencias de un impacto (caída o choque) según su velocidad (m/s). Sin
## estado: el llamador pasa la configuración y aplica el resultado.

## Devuelve { trauma, wounds, posture }. `factor` escala todo (acrobacias, rodada).
## Trauma y heridas crecen linealmente por encima de su velocidad mínima; la postura
## se pierde desde posture_min_speed (el llamador decide si hubo aterrizaje fuerte).
static func evaluate(speed: float, trauma_min_speed: float, trauma_per_speed: float, wound_min_speed: float, wounds_per_speed: float, posture_min_speed: float, posture_per_speed: float, factor := 1.0) -> Dictionary:
	var scale := maxf(factor, 0.0)
	return {
		"trauma": maxf(speed - trauma_min_speed, 0.0) * trauma_per_speed * scale,
		"wounds": maxf(speed - wound_min_speed, 0.0) * wounds_per_speed * scale,
		"posture": maxf(speed - posture_min_speed, 0.0) * posture_per_speed * scale,
	}
