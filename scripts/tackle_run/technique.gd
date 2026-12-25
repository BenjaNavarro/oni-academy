extends RefCounted
## Con qué maniobra se libra un tackle y cuánto vale. Las que arriesgan más, más.
## `ram` no lo esquiva: lo aguanta corriendo agachado (ver receive_tackle en player.gd).

const MOVES := {
	&"cut": {"name": "Quiebro", "points": 100},
	&"dodge": {"name": "Esquiva", "points": 150},
	&"ram": {"name": "A la carga", "points": 150},
	&"jump": {"name": "Salto", "points": 200},
	&"roll": {"name": "Rodada", "points": 200},
	&"slide": {"name": "Por debajo", "points": 250},
	&"dive": {"name": "Zambullida", "points": 250},
	&"flip": {"name": "Giro aéreo", "points": 300},
	&"wall": {"name": "Por la pared", "points": 300},
}


## La maniobra que está haciendo ahora mismo.
static func of(body: CharacterBody3D) -> StringName:
	if body.is_wall_running:
		return &"wall"
	if body.is_air_flipping:
		return &"flip"
	if body.is_diving:
		return &"dive"
	if body.is_sliding:
		return &"slide"
	if body.is_rolling:
		return &"roll"
	if body.is_dodging:
		return &"dodge"
	return &"cut" if body.is_on_floor() else &"jump"


## La más valiosa de las dos: basta con hacerla en algún momento del tackle.
static func best(a: StringName, b: StringName) -> StringName:
	return a if a != &"" and (b == &"" or MOVES[a].points >= MOVES[b].points) else b
