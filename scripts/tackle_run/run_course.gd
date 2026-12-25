extends "res://scripts/obstacles/knockdown_course.gd"
## Obstáculos de la oleada en curso. Reutiliza las piezas móviles de la pista de
## derribos y añade vallas, vigas bajas y muros con un hueco.

const Catalog = preload("res://scripts/tackle_run/wave_catalog.gd")
const HURDLE_HEIGHT := 0.36
## Bajo la viga se pasa agachado (1,45 m), rodando o deslizándose; de pie, no.
const BEAM_CLEARANCE := 1.52
const GATE_WIDTH := 3.4
const WALL_HEIGHT := 2.6
const RED := Color("a3231c")
const DARK := Color("23212b")

var _obstacles: Array = []


## Cambia la pista: retira la anterior y monta la de `obstacles` (ver wave_catalog.gd).
func build(obstacles: Array) -> void:
	_obstacles = obstacles
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree():
		return
	var old := get_node_or_null(^"Generated")
	if old:
		remove_child(old)
		old.queue_free()
	var root := Node3D.new()
	root.name = "Generated"
	add_child(root)
	for i in _obstacles.size():
		var at := Vector3(0, 0, _obstacles[i].z)
		var label := "%d" % (i + 1)
		match _obstacles[i].kind:
			Catalog.Obstacle.HURDLE:
				_hurdle(root, at)
			Catalog.Obstacle.BEAM:
				_beam(root, at)
			Catalog.Obstacle.GATE:
				_gate(root, at, _obstacles[i].x)
			Catalog.Obstacle.SWEEPER:
				_sweeper(root, at, 1.3 * signf(_obstacles[i].x), [[0.45, 0.0]], PINK, "Barrida" + label)
			Catalog.Obstacle.PENDULUMS:
				for j in 3:
					_pendulum(root, at + Vector3((j - 1) * 4.4, 0, 0), [0.0, 0.33, 0.66][j], "Pendulo%s%d" % [label, j + 1])
			Catalog.Obstacle.PUSHERS:
				for j in 3:
					_pusher(root, -1.0 if j % 2 == 0 else 1.0, at.z + (1 - j) * 2.8, j * 0.33, "Empujador%s%d" % [label, j + 1])


func _hurdle(root: Node3D, at: Vector3) -> void:
	_static_box(root, Vector3(width, HURDLE_HEIGHT, 0.16), at + Vector3.UP * HURDLE_HEIGHT * 0.5, YELLOW)
	_strip(root, Vector3(width, 0.02, 0.3), at + Vector3(0, 0.01, 1.0), YELLOW)


func _beam(root: Node3D, at: Vector3) -> void:
	var height := WALL_HEIGHT - BEAM_CLEARANCE
	_static_box(root, Vector3(width, height, 0.4), at + Vector3.UP * (BEAM_CLEARANCE + height * 0.5), CYAN)
	_strip(root, Vector3(width, 0.02, 0.3), at + Vector3(0, 0.01, 1.4), CYAN)
	for x in [-1.0, 1.0]:
		_static_box(root, Vector3(0.4, WALL_HEIGHT, 0.6), at + Vector3(x * (width * 0.5 - 0.2), WALL_HEIGHT * 0.5, 0), STEEL)


func _gate(root: Node3D, at: Vector3, x: float) -> void:
	var half := width * 0.5
	for side in [[-half, x - GATE_WIDTH * 0.5], [x + GATE_WIDTH * 0.5, half]]:
		var length: float = side[1] - side[0]
		if length <= 0.05:
			continue
		var middle := at + Vector3((side[0] + side[1]) * 0.5, 0, 0)
		_static_box(root, Vector3(length, WALL_HEIGHT, 0.4), middle + Vector3.UP * WALL_HEIGHT * 0.5, RED)
		_static_box(root, Vector3(length, 0.2, 0.6), middle + Vector3.UP * (WALL_HEIGHT + 0.1), DARK)
	_strip(root, Vector3(GATE_WIDTH, 0.02, 0.3), at + Vector3(x, 0.01, 0), WHITE)
