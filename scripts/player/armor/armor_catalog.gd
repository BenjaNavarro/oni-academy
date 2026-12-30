extends RefCounted
## Piezas de armadura. Solo datos, para balancear en un sitio. Se combinan como se quiera:
## cada una cubre su zona y solo esa, y lo que pesa está en item_catalog.gd.

enum Slot { HEAD, CHEST, ARMS, LEGS }

const SLOT_NAMES := {Slot.HEAD: "Cabeza", Slot.CHEST: "Torso", Slot.ARMS: "Brazos", Slot.LEGS: "Piernas"}

## `armor`: puntos que aguanta antes de romperse. `absorb`: parte del daño de balas y
## explosiones que detiene mientras tanto.
const PIECES := {
	# Ligeras: lona y placas finas.
	&"cap": {"name": "Casco ligero", "slot": Slot.HEAD, "armor": 25.0, "absorb": 0.45, "color": Color("8fbf6a")},
	&"vest": {"name": "Chaleco", "slot": Slot.CHEST, "armor": 50.0, "absorb": 0.5, "color": Color("8fbf6a")},
	&"bracers": {"name": "Brazales", "slot": Slot.ARMS, "armor": 25.0, "absorb": 0.45, "color": Color("8fbf6a")},
	&"kneepads": {"name": "Rodilleras", "slot": Slot.LEGS, "armor": 25.0, "absorb": 0.45, "color": Color("8fbf6a")},
	# Pesadas: acero.
	&"helm": {"name": "Yelmo", "slot": Slot.HEAD, "armor": 50.0, "absorb": 0.7, "color": Color("d8a84a")},
	&"plate": {"name": "Coraza", "slot": Slot.CHEST, "armor": 100.0, "absorb": 0.7, "color": Color("d8a84a")},
	&"pauldrons": {"name": "Hombreras", "slot": Slot.ARMS, "armor": 50.0, "absorb": 0.65, "color": Color("d8a84a")},
	&"greaves": {"name": "Grebas", "slot": Slot.LEGS, "armor": 50.0, "absorb": 0.65, "color": Color("d8a84a")},
	# De energía, solo para el torso.
	&"barrier": {"name": "Barrera de energía", "slot": Slot.CHEST, "armor": 150.0, "absorb": 1.0, "color": Color("7a8cff")},
}

## Lo que detiene de un golpe cuerpo a cuerpo, respecto de una bala.
const MELEE := 0.5
## Una explosión llega a todas partes: lo que ayuda cada pieza que no es la del torso.
const BLAST := 0.35


static func has(id: StringName) -> bool:
	return PIECES.has(id)


static func slot_of(id: StringName) -> Slot:
	return PIECES[id].slot


## Lo que vale una pieza con `points` puntos: lo que llega a detener.
static func worth(id: StringName, points: float) -> float:
	return points * float(PIECES[id].absorb)
