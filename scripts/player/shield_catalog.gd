extends RefCounted
## Escudos que se llevan en la mano secundaria. Solo datos, para balancear en un sitio.
## `rows`: silueta que tapa, en franjas [ancho, alto, centro vertical] de arriba abajo (m,
## desde la empuñadura). `turn`: cuánto más deprisa deja girar. `blow` y `shot`: lo que
## cuesta detener un golpe y una bala, frente al de acero. `bash`: lo que pega.

const SHIELDS := {
	&"shield": {
		"rows": [[0.42, 0.07, 0.425], [0.52, 0.47, 0.155], [0.46, 0.09, -0.125],
			[0.36, 0.08, -0.21], [0.24, 0.08, -0.29], [0.12, 0.08, -0.37]],
		"turn": 1.0, "blow": 1.0, "shot": 1.0, "bash": 1.0,
	},
	# Antidisturbios: lámina transparente, más alta y ligera. Para bien los golpes y deja
	# girar antes, pero las balas la castigan y golpea con menos peso.
	&"riot_shield": {
		"rows": [[0.50, 0.05, 0.525], [0.56, 0.98, 0.01], [0.50, 0.05, -0.505]],
		"turn": 1.35, "blow": 0.75, "shot": 1.7, "bash": 0.75,
	},
}


static func is_shield(id: StringName) -> bool:
	return SHIELDS.has(id)


## Un dato del escudo `id`; sin él (el de energía), el valor normal.
static func value(id: StringName, key: String) -> float:
	return float(SHIELDS[id][key]) if SHIELDS.has(id) else 1.0


## El que lleva en el inventario, o &"" si ninguno.
static func carried(inventory: RefCounted) -> StringName:
	for id: StringName in SHIELDS:
		if inventory.has(id):
			return id
	return &""
