extends RefCounted
## Oleadas de la carrera de tackles: qué obstáculos y qué rivales trae cada una y dónde
## se colocan. Solo datos y reparto, para balancear en un sitio. El mismo número de
## oleada da siempre la misma pista: al repetirla ya sabes lo que viene.

enum Tackler { GUARD, HUNTER, BULL }
enum Obstacle { HURDLE, BEAM, GATE, SWEEPER, PENDULUMS, PUSHERS }

## La pista va a lo largo de -Z. Medio ancho libre, salida y meta (m).
const HALF_WIDTH := 7.0
const START_Z := 36.0
const GOAL_Z := -36.0
## Rivales a la vez como máximo.
const MAX_TACKLERS := 9
## A partir de esta oleada los rivales ya no afinan más.
const SHARPEST_WAVE := 12

## `speed`: carrera (m/s; tú corres a 5). `dive`: velocidad del tackle (m/s).
## `notice`: distancia a la que sale a por ti (m). `commit`: distancia a la que se prepara.
## `lead`: cuánto se adelanta a tu carrera (0 = va a donde estás, 1 = a donde estarás).
## `windup`: aviso antes de lanzarse (s). `chases`: te sigue si lo dejas atrás.
## `charges`: no frena mientras avisa.
const KINDS := {
	Tackler.GUARD: {"name": "Guardián", "speed": 4.0, "dive": 7.0, "notice": 17.0, "commit": 6.0,
		"lead": 0.45, "windup": 0.34, "chases": false, "charges": false, "color": Color("3f8fd1")},
	Tackler.HUNTER: {"name": "Cazador", "speed": 5.0, "dive": 7.0, "notice": 21.0, "commit": 6.4,
		"lead": 0.85, "windup": 0.28, "chases": true, "charges": false, "color": Color("d9822b")},
	Tackler.BULL: {"name": "Toro", "speed": 6.4, "dive": 9.0, "notice": 27.0, "commit": 8.6,
		"lead": 0.3, "windup": 0.4, "chases": true, "charges": true, "color": Color("c23b4b")},
}

## Lo que ocupa cada obstáculo a lo largo, a cada lado de su centro (m). Ningún rival
## espera dentro ni lo cruza.
const CLEARANCE := {
	Obstacle.HURDLE: 1.6, Obstacle.BEAM: 1.8, Obstacle.GATE: 1.6,
	Obstacle.SWEEPER: 7.6, Obstacle.PENDULUMS: 2.4, Obstacle.PUSHERS: 4.6,
}

const G := Tackler.GUARD
const H := Tackler.HUNTER
const B := Tackler.BULL
## Cada oleada presenta algo nuevo. Los rivales van de la salida a la meta.
const WAVES := [
	{"title": "Primer contacto", "tip": "Espacio + A o D esquiva a los lados", "tacklers": [G, G], "obstacles": []},
	{"title": "Vallas", "tip": "Mantén Espacio un instante y suelta para saltarlas", "tacklers": [G, H, G], "obstacles": [Obstacle.HURDLE]},
	{"title": "El hueco", "tip": "Corre agachado (Shift + C) para aguantar un tackle de frente", "tacklers": [G, H, H], "obstacles": [Obstacle.GATE]},
	{"title": "Por debajo", "tip": "Tras un bunny hop, C te desliza por debajo, también de un tackle", "tacklers": [H, G, H, G], "obstacles": [Obstacle.BEAM, Obstacle.HURDLE]},
	{"title": "Suelta al toro", "tip": "El toro corre más que tú, pero gira mal", "tacklers": [B, G, H, B], "obstacles": [Obstacle.GATE]},
	{"title": "Barrida", "tip": "Salta la barra o pasa cuando se aleje", "tacklers": [H, G, B, H], "obstacles": [Obstacle.SWEEPER]},
	{"title": "Péndulos", "tip": "Ya se lanzan de dos en dos, y esperan si te deslizas pronto", "tacklers": [G, H, B, H, G], "obstacles": [Obstacle.HURDLE, Obstacle.PENDULUMS]},
	{"title": "Empujones", "tip": "Sin equilibrio no se aguanta: déjalo volver entre un tackle y otro", "tacklers": [H, B, G, H, B], "obstacles": [Obstacle.PUSHERS, Obstacle.BEAM]},
]
## Desde ahí no hay final: se combinan al azar y cada dos oleadas se suma un rival.
const ENDLESS_SETS := [
	[Obstacle.HURDLE, Obstacle.SWEEPER, Obstacle.GATE],
	[Obstacle.PENDULUMS, Obstacle.BEAM, Obstacle.HURDLE],
	[Obstacle.GATE, Obstacle.PUSHERS, Obstacle.HURDLE],
	[Obstacle.BEAM, Obstacle.SWEEPER, Obstacle.PENDULUMS],
]


## Oleada `number` (desde 1): {title, tip, sharpness, attackers, obstacles, tacklers}.
## `obstacles`: [{kind, z, x}]. `tacklers`: [{kind, place, zone}], con la franja de la
## pista (z mínima y máxima) de la que no salen.
static func wave(number: int) -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = hash("oni-%d" % number)
	var title := "Sin final"
	var tip := ""
	var kinds: Array = []
	var pieces: Array = []
	if number <= WAVES.size():
		var data: Dictionary = WAVES[number - 1]
		title = data.title
		tip = data.tip
		kinds = data.tacklers
		pieces = data.obstacles
	else:
		pieces = ENDLESS_SETS[(number - WAVES.size() - 1) % ENDLESS_SETS.size()]
		for i in mini(5 + ceili((number - WAVES.size()) * 0.5), MAX_TACKLERS):
			kinds.append([G, H, H, B][random.randi() % 4])
	var obstacles := _place_obstacles(pieces, random)
	return {
		"title": title,
		"tip": tip,
		"sharpness": clampf((number - 1.0) / (SHARPEST_WAVE - 1.0), 0.0, 1.0),
		"attackers": 1 if number < 7 else 2,
		"obstacles": obstacles,
		"tacklers": _place_tacklers(kinds, obstacles, random),
	}


## Repartidos a lo largo, dejando libres la salida y la meta. El hueco cambia de lado.
static func _place_obstacles(pieces: Array, random: RandomNumberGenerator) -> Array:
	var placed := []
	for i in pieces.size():
		var z := lerpf(START_Z - 9.0, GOAL_Z + 7.0, (i + 0.5) / pieces.size())
		var side := -1.0 if random.randf() < 0.5 else 1.0
		placed.append({"kind": pieces[i], "z": z, "x": side * random.randf_range(1.5, HALF_WIDTH - 2.6)})
	return placed


## Los tramos libres entre obstáculos se reparten los rivales según su largo.
static func _place_tacklers(kinds: Array, obstacles: Array, random: RandomNumberGenerator) -> Array:
	var zones := free_zones(obstacles)
	var total := 0.0
	for zone in zones:
		total += zone.y - zone.x
	var placed := []
	var side := -1.0 if random.randf() < 0.5 else 1.0
	for i in kinds.size():
		# Metros libres recorridos desde la salida.
		var along := total * (i + 0.6) / kinds.size()
		for zone in zones:
			var length := zone.y - zone.x
			if along > length:
				along -= length
				continue
			side = -side
			placed.append({
				"kind": kinds[i],
				"place": Vector3(side * random.randf_range(0.6, HALF_WIDTH - 2.2), 0.0, zone.y - along),
				"zone": zone,
			})
			break
	return placed


## Tramos (z mínima, z máxima) sin obstáculos, de la salida a la meta. El primero deja
## sitio para arrancar.
static func free_zones(obstacles: Array) -> Array[Vector2]:
	var zones: Array[Vector2] = []
	var top := START_Z - 10.0
	for obstacle in obstacles:
		var reach: float = CLEARANCE[obstacle.kind]
		if top - (obstacle.z + reach) > 2.0:
			zones.append(Vector2(obstacle.z + reach, top))
		top = minf(top, obstacle.z - reach)
	if top - (GOAL_Z + 2.0) > 2.0:
		zones.append(Vector2(GOAL_Z + 2.0, top))
	return zones
