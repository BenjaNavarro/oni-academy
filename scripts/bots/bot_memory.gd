extends RefCounted
## Lo que un bot aprende de cada rival durante la partida: qué golpes repite, cuánto se cubre
## y quién suele ganar. No se borra al caer; empieza de nuevo con cada partida.

## Golpes vistos (y encuentros) con los que ya se fía a medias de lo que sabe.
const HALF_SURE := 5.0
## La parte de sus golpes que puede ser siempre el mismo sin que se note: quien varía no
## regala nada.
const USUAL := 0.4
## Lo que pesa cada vistazo a su guardia, y el olvido de los golpes de antes.
const GUARD_WEIGHT := 0.04
const FADE := 0.93

class Notes:
	## Golpe -> cuántas veces lo ha visto, cada vez menos si es antiguo.
	var strikes := {}
	var guards := 0.0
	var wins := 0
	var losses := 0

## Rival -> Notes.
var _foes := {}


func forget() -> void:
	_foes.clear()


func about(foe: Node) -> Notes:
	if not _foes.has(foe):
		_foes[foe] = Notes.new()
	return _foes[foe]


## Apunta un golpe. Devuelve cuánto se lo esperaba (0..1): mucho si siempre hace el mismo.
func see_strike(foe: Node, kind: int, cut: int) -> float:
	var strikes: Dictionary = about(foe).strikes
	var key := Vector2i(kind, cut)
	var total := 0.0
	for each in strikes:
		total += strikes[each]
	var share: float = strikes.get(key, 0.0) / (total + HALF_SURE)
	var expected := maxf(0.0, share - USUAL) / (1.0 - USUAL)
	for each in strikes:
		strikes[each] *= FADE
	strikes[key] = strikes.get(key, 0.0) + 1.0
	return expected


func see_guard(foe: Node, up: bool) -> void:
	var notes := about(foe)
	notes.guards = lerpf(notes.guards, 1.0 if up else 0.0, GUARD_WEIGHT)


func add_result(foe: Node, won: bool) -> void:
	var notes := about(foe)
	if won:
		notes.wins += 1
	else:
		notes.losses += 1


## Cuánto se le atraganta (0..1): sube si lo tumba más de lo que lo tumban.
func trouble(foe: Node) -> float:
	var notes := about(foe)
	return clampf((notes.losses - notes.wins) / 3.0, 0.0, 1.0)
