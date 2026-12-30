extends RefCounted
## Habilidades del personaje y lo que hace cada una según su nivel. Se compran en las
## arenas (progression_catalog.gd). Solo datos, para balancear en un sitio.

const Guns = preload("res://scripts/player/weapons/gun_catalog.gd")

const LIGHTNING := &"lightning"
const MIND_TRICK := &"mind_trick"
const INVISIBILITY := &"invisibility"
const HEAL := &"heal"
const SHOVE := &"shove"
const TELEKINESIS := &"telekinesis"
const SUPER_REFLEX := &"super_reflex"
const FORCE_SHIELD := &"force_shield"
const SUPER_DASH := &"super_dash"

## Las que se compran, se eligen en la mano secundaria y se usan con F. El escudo de
## energía, además, cubre con el clic derecho. El empuje y el superreflejo actúan solos.
const ACTIVE: Array[StringName] = [TELEKINESIS, LIGHTNING, MIND_TRICK, INVISIBILITY, HEAL, FORCE_SHIELD, SUPER_DASH]
const SUPER_JUMP := &"super_jump"
const ACROBATICS := &"acrobatics"
const MOVEMENT: Array[StringName] = [SUPER_JUMP, ACROBATICS]
const MAX_RANK := 4
const SUPER_CHARGE_TIME := 0.6
enum Acrobatics { ROLL = 1, WALL_JUMP, AIR_FLIP, WALL_RUN }
const NAMES := {
	SUPER_JUMP: "Supersalto",
	ACROBATICS: "Acrobacias",
	LIGHTNING: "Relámpago",
	MIND_TRICK: "Truco mental",
	INVISIBILITY: "Invisibilidad",
	HEAL: "Curación",
	SHOVE: "Empuje",
	TELEKINESIS: "Telequinesis",
	SUPER_REFLEX: "Superreflejo",
	FORCE_SHIELD: "Escudo de energía",
	SUPER_DASH: "Súper dash",
}
const COLORS := {
	SUPER_JUMP: Color("80cfff"),
	ACROBATICS: Color("ffcc73"),
	LIGHTNING: Color("8fd8ff"),
	MIND_TRICK: Color("c79bff"),
	INVISIBILITY: Color("7ff3de"),
	HEAL: Color("91f57d"),
	SHOVE: Color("f3a35f"),
	TELEKINESIS: Color("a4e57c"),
	SUPER_REFLEX: Color("ff9ac1"),
	FORCE_SHIELD: Color("8ea8ff"),
	SUPER_DASH: Color("ffb45e"),
}

## Concentración que pide cada lanzamiento. El empuje no gasta. Lo que pide la telequinesis
## depende de lo que levantes (telekinesis.gd), y el superreflejo, de lo que desvíes.
const COSTS := {SUPER_JUMP: 30.0, LIGHTNING: 35.0, MIND_TRICK: 60.0, INVISIBILITY: 15.0, HEAL: 5.0, SHOVE: 0.0, FORCE_SHIELD: 5.0, SUPER_DASH: 12.0}

## Lo que gasta golpear con el escudo de energía, sin mejorarlo.
const FORCE_BASH := 8.0

## Lo que gasta la curación por segundo. COSTS[HEAL] es lo mínimo para empezar.
const HEAL_DRAIN := 25.0

## Una fila por nivel. En metros, segundos y puntos.
## Relámpago: `stun`, segundos sin poder hacer nada; `jumps`, a cuántos rivales más salta.
## Truco mental: `time`, lo que tarda en volver en sí.
## Invisibilidad: `drain`, concentración por segundo; `notice`, desde dónde te ven igual.
## Curación: `rate`, vida por segundo mientras se mantiene F.
## Empuje: `speed`, parte de tu velocidad que se lleva el otro; `balance`, equilibrio que
## pierde.
## Telequinesis: `range`, desde dónde levanta; `throw` y `cost`, velocidad al lanzar y
## concentración que gasta, por lo que valen sin mejorarla.
## Superreflejo: `cost`, concentración por punto de impulso de lo que llega (N·s; ver
## gun_catalog.gd); `returns`, parte del daño con la que la bala vuelve a quien disparó.
## Con 0 solo se aparta.
## Escudo de energía: `drain`, concentración por segundo mientras está levantado; `cost`, la
## que gasta por cada punto de estamina que costaría parar lo mismo con un escudo de acero.
## Súper dash: `distance` y `cost`, lo que recorre y lo que gasta cargado del todo. Un toque
## gasta lo de COSTS.
const RANKS := {
	SUPER_JUMP: [{"boost": 1.0}, {"boost": 2.0}, {"boost": 3.0}],
	ACROBATICS: [
		{"move": "Rodadas en el suelo y al aterrizar"},
		{"move": "Salto de pared"},
		{"move": "Giros en el aire"},
		{"move": "Carrera por la pared"},
	],
	LIGHTNING: [
		{"range": 18.0, "damage": 22.0, "posture": 30.0, "stun": 0.8, "jumps": 0},
		{"range": 18.0, "damage": 26.0, "posture": 36.0, "stun": 1.0, "jumps": 1},
		{"range": 18.0, "damage": 30.0, "posture": 42.0, "stun": 1.2, "jumps": 2},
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
	HEAL: [{"rate": 10.0}, {"rate": 17.5}, {"rate": 25.0}],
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
	SUPER_REFLEX: [
		{"cost": 3.0, "returns": 0.0},
		{"cost": 2.25, "returns": 0.5},
		{"cost": 1.5, "returns": 1.0},
	],
	FORCE_SHIELD: [
		{"drain": 8.0, "cost": 1.0},
		{"drain": 6.0, "cost": 0.75},
		{"drain": 4.0, "cost": 0.5},
	],
	SUPER_DASH: [
		{"distance": 10.0, "cost": 40.0},
		{"distance": 13.0, "cost": 34.0},
		{"distance": 16.0, "cost": 28.0},
	],
}

## Estamina por punto de impulso que cuesta parar una bala con un escudo.
const SHOT_STAMINA := 4.0
## Distancia a la que el relámpago salta de un rival a otro, y con qué parte de su fuerza.
const JUMP_RADIUS := 6.0
const JUMP_FACTOR := 0.6


static func max_rank(id: StringName) -> int:
	return RANKS[id].size()


static func values(id: StringName, rank: int) -> Dictionary:
	return RANKS[id][clampi(rank, 1, max_rank(id)) - 1]


## Qué hace la habilidad, sin números.
static func summary(id: StringName) -> String:
	match id:
		SUPER_JUMP:
			return "Mantén Espacio tras completar el salto natural."
		ACROBATICS:
			return "Cada nivel añade una maniobra de movimiento."
		LIGHTNING:
			return "Un rayo hacia donde miras. Aturde y no se bloquea."
		MIND_TRICK:
			return "Deja indefenso y quieto al rival que miras."
		INVISIBILITY:
			return "Te pierden de vista. Se acaba al atacar."
		HEAL:
			return "Mantén F para curarte. Un golpe la corta."
		SHOVE:
			return "Al correr, esquivar o en bunny hop, apartas a quien toques."
		SUPER_REFLEX:
			return "En guardia desvías proyectiles. Con un arma pesada, balas no."
		SUPER_DASH:
			return "Mantén F para cargar; al soltarla sales hacia donde miras."
		FORCE_SHIELD:
			return "Clic derecho: un escudo que gasta concentración. F golpea con él."
	return "F levanta objetos o rivales y el clic los lanza."


## Lo que da en ese nivel, en una línea.
static func effect(id: StringName, rank: int) -> String:
	var row := values(id, rank)
	match id:
		SUPER_JUMP:
			return "Hasta +%d m/s verticales  ·  hasta %d de concentración" % [row.boost, COSTS[id]]
		ACROBATICS:
			return "Nivel %d  ·  %s" % [rank, row.move]
		LIGHTNING:
			var chain: String = ["", "  ·  salta a otro rival", "  ·  salta a otros dos"][int(row.jumps)]
			return "%d de daño  ·  aturde %s s%s" % [row.damage, number(row.stun), chain]
		MIND_TRICK:
			return "Aturde %s s  ·  hasta %d m" % [number(row.time), row.range]
		INVISIBILITY:
			return "Hasta %d s  ·  solo te ven a menos de %s m" % [floori(invisible_time(row, 100.0)), number(row.notice)]
		HEAL:
			return "+%s de vida por segundo  ·  gasta %d de concentración" % [number(row.rate), HEAL_DRAIN]
		SHOVE:
			return "Le das el %d %% de tu velocidad  ·  −%d de equilibrio" % [roundi(row.speed * 100.0), row.balance]
		SUPER_REFLEX:
			var back := "Los devuelves  ·  balas al %d %%" % roundi(row.returns * 100.0) if row.returns > 0.0 else "Los apartas"
			return "%s  ·  una bala de pistola cuesta %s" % [back, number(row.cost * float(Guns.GUNS[&"pistol"].impulse))]
		SUPER_DASH:
			return "Hasta %d m  ·  gasta de %d a %d de concentración" % [row.distance, COSTS[id], row.cost]
		FORCE_SHIELD:
			return "Gasta %d por segundo  ·  una bala de pistola cuesta %s" % [row.drain, number(row.cost * SHOT_STAMINA * float(Guns.GUNS[&"pistol"].impulse))]
	return "Hasta %d m  ·  lanza +%d %%  ·  gasta −%d %%" % [row.range, roundi((row.throw - 1.0) * 100.0), roundi((1.0 - row.cost) * 100.0)]


## Segundos que se aguanta invisible gastando `concentration` entera.
static func invisible_time(row: Dictionary, concentration: float) -> float:
	return maxf(0.0, concentration - float(COSTS[INVISIBILITY])) / float(row.drain)


## Con coma decimal y sin ceros de sobra: 2 · 2,75 · 3,5.
static func number(value: float) -> String:
	return String.num(value, 2).trim_suffix(".0").replace(".", ",")
