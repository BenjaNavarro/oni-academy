extends RefCounted
## Cuánto frena el giro lo que se lleva en las manos. Con un arma pesada o el escudo el
## personaje no puede girar más deprisa que esto, por mucho que se mueva el ratón: es lo
## que permite rodearlo y buscarle la espalda. Valores en radianes por segundo.

## Armas pesadas. Las que no figuran giran sin límite.
const HEAVY := {&"staff": 3.8, &"hammer": 3.0, &"redeemer": 2.6, &"minigun": 2.1}
## Con el arma pesada en pleno golpe cuesta más corregir la trayectoria.
const HEAVY_SWING := 0.65
## Escudo en la mano, levantado y en plena carga.
const SHIELD := 3.6
const SHIELD_GUARD := 2.6
const SHIELD_CHARGE := 1.4
## Giro que puede quedar acumulado para el siguiente movimiento del ratón (s).
const BURST := 0.05


## INF si nada lo limita. Con arma pesada y escudo a la vez manda el más lento.
## `ease`: lo manejable que es el escudo (`turn` en shield_catalog.gd).
static func limit(weapon: StringName, shield: bool, raised: bool, swinging: bool, charging: bool, ease := 1.0) -> float:
	var result := INF
	if HEAVY.has(weapon):
		result = float(HEAVY[weapon]) * (HEAVY_SWING if swinging else 1.0)
	if shield:
		result = minf(result, (SHIELD_CHARGE if charging else (SHIELD_GUARD if raised else SHIELD)) * ease)
	return result
