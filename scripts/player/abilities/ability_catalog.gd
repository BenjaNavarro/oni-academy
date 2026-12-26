extends RefCounted
## Habilidades del personaje y lo que hace cada una según su nivel. Se compran en las
## arenas (progression_catalog.gd). Solo datos, para balancear en un sitio.

const LIGHTNING := &"lightning"
const MIND_TRICK := &"mind_trick"
const INVISIBILITY := &"invisibility"
const SHOVE := &"shove"
const TELEKINESIS := &"telekinesis"

## Las que se compran, se eligen en la mano secundaria (off_hand.gd) y se lanzan con F, en
## el orden de la rueda. La telequinesis también va ahí, pero la tiene cualquiera, y el
## empuje actúa solo.
const ACTIVE: Array[StringName] = [LIGHTNING, MIND_TRICK, INVISIBILITY]
const MAX_RANK := 3
const NAMES := {
	LIGHTNING: "Relámpago",
	MIND_TRICK: "Truco mental",
	INVISIBILITY: "Invisibilidad",
	SHOVE: "Empuje",
	TELEKINESIS: "Telequinesis",
}
const COLORS := {
	LIGHTNING: Color("8fd8ff"),
	MIND_TRICK: Color("c79bff"),
	INVISIBILITY: Color("7ff3de"),
	SHOVE: Color("f3a35f"),
	TELEKINESIS: Color("a4e57c"),
}

## Concentración que pide cada lanzamiento. El empuje no gasta, y lo que pide la
## telequinesis depende de lo que levantes (telekinesis.gd).
const COSTS := {LIGHTNING: 35.0, MIND_TRICK: 60.0, INVISIBILITY: 15.0, SHOVE: 0.0}

## Una fila por nivel. En metros, segundos y puntos.
## Relámpago: `jumps`, a cuántos rivales más salta.
## Truco mental: `time`, lo que tarda en volver en sí.
## Invisibilidad: `drain`, concentración por segundo; `notice`, desde dónde te ven igual.
## Empuje: `speed`, parte de tu velocidad que se lleva el otro; `balance`, equilibrio que
## pierde.
## Telequinesis: `range`, desde dónde levanta; `throw` y `cost`, velocidad al lanzar y
## concentración que gasta, por lo que valen sin mejorarla. Todos la tienen de entrada.
const RANKS := {
	LIGHTNING: [
		{"range": 18.0, "damage": 22.0, "posture": 30.0, "jumps": 0},
		{"range": 18.0, "damage": 26.0, "posture": 36.0, "jumps": 1},
		{"range": 18.0, "damage": 30.0, "posture": 42.0, "jumps": 2},
	],
	MIND_TRICK: [
		{"range": 10.0, "time": 2.0},
		{"range": 14.0, "time": 2.75},
		{"range": 14.0, "time": 3.5},
	],
	INVISIBILITY: [
		{"drain": 14.0, "notice": 3.0},
		{"drain": 11.0, "notice": 2.2},
		{"drain": 8.0, "notice": 1.6},
	],
	SHOVE: [
		{"speed": 0.65, "balance": 35.0},
		{"speed": 0.80, "balance": 45.0},
		{"speed": 0.95, "balance": 55.0},
	],
	TELEKINESIS: [
		{"range": 16.0, "throw": 1.10, "cost": 0.85},
		{"range": 18.0, "throw": 1.20, "cost": 0.70},
		{"range": 20.0, "throw": 1.30, "cost": 0.55},
	],
}

## Distancia a la que el relámpago salta de un rival a otro, y con qué parte de su fuerza.
const JUMP_RADIUS := 6.0
const JUMP_FACTOR := 0.6


static func values(id: StringName, rank: int) -> Dictionary:
	return RANKS[id][clampi(rank, 1, MAX_RANK) - 1]


## Qué hace la habilidad, sin números.
static func summary(id: StringName) -> String:
	match id:
		LIGHTNING:
			return "Un rayo al rival que miras. No se bloquea."
		MIND_TRICK:
			return "Deja indefenso y quieto al rival que miras."
		INVISIBILITY:
			return "Te pierden de vista. Se acaba al atacar."
		SHOVE:
			return "Al correr o esquivar, apartas a quien toques."
	return "Ya la tienes: rueda arriba, F levanta y el clic lanza."


## Lo que da en ese nivel, en una línea.
static func effect(id: StringName, rank: int) -> String:
	var row := values(id, rank)
	match id:
		LIGHTNING:
			var chain: String = ["", "  ·  salta a otro rival", "  ·  salta a otros dos"][int(row.jumps)]
			return "%d de daño y %d de postura%s" % [row.damage, row.posture, chain]
		MIND_TRICK:
			return "Aturde %s s  ·  hasta %d m" % [number(row.time), row.range]
		INVISIBILITY:
			return "Hasta %d s  ·  solo te ven a menos de %s m" % [floori(invisible_time(row, 100.0)), number(row.notice)]
		SHOVE:
			return "Le das el %d %% de tu velocidad  ·  −%d de equilibrio" % [roundi(row.speed * 100.0), row.balance]
	return "Hasta %d m  ·  lanza +%d %%  ·  gasta −%d %%" % [row.range, roundi((row.throw - 1.0) * 100.0), roundi((1.0 - row.cost) * 100.0)]


## Segundos que se aguanta invisible gastando `concentration` entera.
static func invisible_time(row: Dictionary, concentration: float) -> float:
	return maxf(0.0, concentration - float(COSTS[INVISIBILITY])) / float(row.drain)


## Con coma decimal y sin ceros de sobra: 2 · 2,75 · 3,5.
static func number(value: float) -> String:
	return String.num(value, 2).trim_suffix(".0").replace(".", ",")
