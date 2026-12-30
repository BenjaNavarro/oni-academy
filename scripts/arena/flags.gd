extends Node3D
## Capturar la bandera: una en cada base. Se roba tocándola, se suelta si te derriban y puntúa
## al llegar a tu base con la tuya en su sitio. La tuya, caída, vuelve si la toca uno de los
## tuyos o al cabo de un rato. Quien la lleva no puede ser invisible.

const REACH := 1.4
const REACH_HEIGHT := 1.9
const SCORE_REACH := 1.8
## Lo que espera en el suelo antes de volver sola (s).
const RETURN_TIME := 20.0
## Tras soltarla no la puede volver a coger enseguida (s).
const FUMBLE_TIME := 1.0
## Más lejos que esto (m) de donde se puede pisar, vuelve: nadie llegaría a ella.
const OUT_OF_REACH := 1.5
const POLE := 1.9
## Puntos para mejoras de quien captura.
const REWARD := 2

var arena: Node3D
var teams: Node3D
## Quién lleva la bandera de cada equipo, o null.
var carriers: Array = [null, null]
## Cuántas ha capturado cada equipo.
var captures: Array[int] = [0, 0]
## Luchador -> capturas suyas.
var scored := {}

var _flags: Array[Node3D] = []
var _homes: Array[Vector3] = []
## Lo que le queda en el suelo a cada una; negativo, está en su sitio o la llevan.
var _lying: Array[float] = [-1.0, -1.0]
## Luchador -> hasta cuándo no puede cogerla.
var _fumbled := {}
var _clock := 0.0


func setup(owner_arena: Node3D) -> void:
	arena = owner_arena
	teams = arena.teams
	name = "Flags"
	for side in 2:
		_homes.append(teams.bases[side])
		add_child(_stand(teams.COLORS[side], teams.bases[side]))
		var flag := _flag(teams.COLORS[side])
		add_child(flag)
		_flags.append(flag)
		_send_home(side)


func reset() -> void:
	captures = [0, 0]
	scored.clear()
	_fumbled.clear()
	for side in 2:
		_send_home(side)


## Dónde está ahora la bandera de ese equipo.
func place_of(side: int) -> Vector3:
	return carriers[side].global_position if carriers[side] else _flags[side].global_position


func is_home(side: int) -> bool:
	return carriers[side] == null and _lying[side] < 0.0


## De qué equipo es la bandera que lleva, o -1.
func carried_by(body: Node) -> int:
	return carriers.find(body) if body else -1


func time_lying(side: int) -> float:
	return maxf(_lying[side], 0.0)


func _physics_process(delta: float) -> void:
	_clock += delta
	if not arena.is_ready or arena.winner:
		return
	for side in 2:
		var holder: CharacterBody3D = carriers[side]
		if holder:
			if not holder.vitality.is_conscious() or holder.is_knocked_down:
				_drop(side)
				continue
			holder.abilities.reveal()
			_hold(side)
			if is_home(1 - side) and _touches(holder, _homes[1 - side], SCORE_REACH):
				_capture(side, holder)
			continue
		if _lying[side] >= 0.0:
			_lying[side] -= delta
			if _lying[side] < 0.0:
				_send_home(side)
				_tell("La bandera %s volvió a su base" % _color_name(side), side)
				continue
		for body: CharacterBody3D in arena.fighters:
			if not body.vitality.is_conscious() or body.is_knocked_down or not _touches(body, _flags[side].global_position, REACH):
				continue
			if teams.side(body) != side:
				if float(_fumbled.get(body, 0.0)) <= _clock:
					_take(side, body)
					break
			elif _lying[side] >= 0.0:
				_send_home(side)
				_tell("%s recuperó la bandera %s" % [_name_of(body), _color_name(side)], side)
				break


func _touches(body: Node3D, place: Vector3, reach: float) -> bool:
	var gap := body.global_position - place
	return absf(gap.y) < REACH_HEIGHT and Vector2(gap.x, gap.z).length() < reach


func _take(side: int, body: CharacterBody3D) -> void:
	carriers[side] = body
	_lying[side] = -1.0
	_hold(side)
	_tell("%s tiene la bandera %s" % [_name_of(body), _color_name(side)], teams.side(body))


## A la espalda, inclinada.
func _hold(side: int) -> void:
	var body: CharacterBody3D = carriers[side]
	var frame := body.global_basis.orthonormalized()
	_flags[side].global_transform = Transform3D(frame * Basis(Vector3.RIGHT, 0.28), body.global_position + frame * Vector3(0.0, 0.55, 0.24))


func _drop(side: int) -> void:
	var body: CharacterBody3D = carriers[side]
	carriers[side] = null
	_fumbled[body] = _clock + FUMBLE_TIME
	var place := body.global_position
	var ground := NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, place)
	if Vector2(ground.x - place.x, ground.z - place.z).length() > OUT_OF_REACH or place.y < ground.y - 3.0:
		_send_home(side)
		_tell("La bandera %s volvió a su base" % _color_name(side), side)
		return
	_lying[side] = RETURN_TIME
	_flags[side].global_transform = Transform3D(Basis(Vector3.BACK, 0.35), ground)
	_tell("La bandera %s está en el suelo" % _color_name(side), side)


func _send_home(side: int) -> void:
	carriers[side] = null
	_lying[side] = -1.0
	_flags[side].global_transform = Transform3D(Basis.IDENTITY, arena.to_global(_homes[side]) if arena.is_inside_tree() else _homes[side])


func _capture(side: int, body: CharacterBody3D) -> void:
	var team: int = teams.side(body)
	captures[team] += 1
	scored[body] = int(scored.get(body, 0)) + 1
	_send_home(side)
	_tell("¡%s capturó la bandera %s!" % [_name_of(body), _color_name(side)], team)
	arena.score_changed.emit()
	if captures[team] >= int(arena.rules.captures):
		arena.declare_winner(body)


func _color_name(side: int) -> String:
	return "azul" if side == 0 else "roja"


func _name_of(body: CharacterBody3D) -> String:
	var brain: Node = arena.brain_of(body)
	return brain.label if brain else "Un azul"


func _tell(text: String, side: int) -> void:
	if arena.player and text.begins_with("Un azul"):
		text = text.replace("Un azul tiene", "Tienes").replace("Un azul recuperó", "Recuperaste")
	arena.picked_up.emit(text.replace("¡Un azul capturó", "¡Capturaste"), teams.COLORS[side])


# =============================================================================
# CÓMO SE VEN
# =============================================================================

func _paint(color: Color, glow := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = glow
	return material


func _mesh(shape: PrimitiveMesh, material: Material, at: Vector3) -> MeshInstance3D:
	shape.material = material
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.position = at
	return node


## Mástil y paño, con el origen en el pie.
func _flag(color: Color) -> Node3D:
	var flag := Node3D.new()
	var pole := CylinderMesh.new()
	pole.top_radius = 0.022
	pole.bottom_radius = 0.022
	pole.height = POLE
	flag.add_child(_mesh(pole, _paint(Color("d8c9a3")), Vector3(0, POLE * 0.5, 0)))
	var cloth := BoxMesh.new()
	cloth.size = Vector3(0.62, 0.42, 0.015)
	flag.add_child(_mesh(cloth, _paint(color, 0.7), Vector3(0.33, POLE - 0.24, 0)))
	return flag


## La base: un aro en el suelo.
func _stand(color: Color, place: Vector3) -> Node3D:
	var ring := TorusMesh.new()
	ring.inner_radius = SCORE_REACH - 0.14
	ring.outer_radius = SCORE_REACH
	return _mesh(ring, _paint(color, 1.2), place + Vector3.UP * 0.03)
