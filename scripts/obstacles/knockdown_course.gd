@tool
extends Node3D
## Pista de derribos estilo concurso: un carril con obstáculos móviles que tiran al
## personaje para probar el ragdoll activo. Se construye en código, también en el
## editor. El carril va a lo largo de -Z: la salida está en +Z y la meta en -Z.
##
## Obstáculos, en orden: barrida baja giratoria, tres péndulos, empujadores laterales
## y una barrida doble (barra baja para saltar y barra alta para agacharse).

const Obstacle = preload("res://scripts/obstacles/moving_obstacle.gd")

const PINK := Color("ff5fa2")
const YELLOW := Color("ffd23f")
const CYAN := Color("3fd6ff")
const PURPLE := Color("8a5cff")
const WHITE := Color("f4f6ff")
const STEEL := Color("4a5266")

## Ancho del carril entre las barandas (m).
@export var width := 12.0:
	set(value):
		width = value
		_rebuild()
## Largo del tramo con obstáculos (m).
@export var length := 36.0:
	set(value):
		length = value
		_rebuild()
## Tramo libre entre la última barrida y la meta (m): las barras giratorias
## alcanzan casi 6 m desde su poste, así que la meta queda fuera de su alcance.
@export var finish_length := 10.0:
	set(value):
		finish_length = value
		_rebuild()

var _materials := {}


func _ready() -> void:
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
	var half := length * 0.5
	var side := width * 0.5

	# Barandas a los lados, abiertas en la salida para entrar desde el mapa.
	var finish := -half - finish_length
	var rail_length := length - 4.0 + finish_length
	for x in [-side - 0.2, side + 0.2]:
		_static_box(root, Vector3(0.4, 0.7, rail_length), Vector3(x, 0.35, -2.0 - finish_length * 0.5), PURPLE)
	_static_box(root, Vector3(width + 0.8, 0.7, 0.4), Vector3(0, 0.35, finish), PURPLE)
	_strip(root, Vector3(width, 0.02, 0.5), Vector3(0, 0.01, half - 2.0), WHITE)
	_strip(root, Vector3(width, 0.02, 0.5), Vector3(0, 0.01, finish + 1.5), YELLOW)
	var title := Label3D.new()
	title.text = "PISTA DE DERRIBOS"
	title.font_size = 96
	title.pixel_size = 0.01
	title.outline_size = 18
	title.position = Vector3(0, 3.2, half - 2.0)
	title.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	root.add_child(title)

	_sweeper(root, Vector3(0, 0, half - 8.0), 1.5, [[0.45, 0.0]], PINK, "BarridaBaja")
	for i in 3:
		_pendulum(root, Vector3((i - 1) * 4.0, 0, 1.0), [0.0, 0.33, 0.66][i], "Pendulo%d" % (i + 1))
	var rows := [[-1.0, -4.0, 0.0], [1.0, -6.5, 0.33], [-1.0, -9.0, 0.66], [1.0, -9.0, 0.16]]
	for i in rows.size():
		var row: Array = rows[i]
		_pusher(root, row[0], row[1], row[2], "Empujador%d" % (i + 1))
	_sweeper(root, Vector3(0, 0, -half + 4.0), -1.2, [[0.4, 0.0], [1.5, PI * 0.5]], CYAN, "BarridaDoble")


## Barra que gira sobre un poste central. `arms`: [[altura, ángulo inicial], ...].
func _sweeper(root: Node3D, at: Vector3, speed: float, arms: Array, color: Color, label: String) -> void:
	var body := _obstacle(root, label, at)
	body.motion = Obstacle.Motion.SPIN
	body.axis = Vector3.UP
	body.amount = speed
	_part(body, Vector3(0.7, 2.0, 0.7), Vector3(0, 1.0, 0), YELLOW)
	var reach := width - 0.6
	for arm in arms:
		var piece := _part(body, Vector3(reach, 0.35, 0.35), Vector3(0, arm[0], 0), color)
		piece.rotation.y = arm[1]
		var shape := body.get_node(NodePath(String(piece.name) + "_shape")) as CollisionShape3D
		shape.rotation.y = arm[1]
	root.add_child(body)


## Martillo que oscila de lado a lado colgado de un pórtico.
func _pendulum(root: Node3D, at: Vector3, phase: float, label: String) -> void:
	var pivot_height := 5.6
	_static_box(root, Vector3(0.3, pivot_height, 0.3), at + Vector3(0, pivot_height * 0.5, -0.9), STEEL)
	_static_box(root, Vector3(0.3, pivot_height, 0.3), at + Vector3(0, pivot_height * 0.5, 0.9), STEEL)
	_static_box(root, Vector3(0.3, 0.3, 2.1), at + Vector3(0, pivot_height, 0), STEEL)
	var body := _obstacle(root, label, at + Vector3(0, pivot_height, 0))
	body.motion = Obstacle.Motion.SWING
	body.axis = Vector3.BACK
	body.amount = 1.1
	body.period = 2.6
	body.phase = phase
	_part(body, Vector3(0.14, 4.4, 0.14), Vector3(0, -2.2, 0), STEEL)
	_part(body, Vector3(1.6, 0.9, 0.9), Vector3(0, -4.5, 0), PINK)
	root.add_child(body)


## Bloque que sale de la baranda (`side` -1 izquierda, 1 derecha) hacia el centro.
func _pusher(root: Node3D, side: float, z: float, phase: float, label: String) -> void:
	var depth := 2.2
	var body := _obstacle(root, label, Vector3(side * (width * 0.5 - depth * 0.5), 0, z))
	body.motion = Obstacle.Motion.PUSH
	body.axis = Vector3(-side, 0, 0)
	body.amount = 3.4
	body.period = 2.2
	body.phase = phase
	_part(body, Vector3(depth, 1.6, 1.6), Vector3(0, 0.8, 0), YELLOW)
	_part(body, Vector3(0.1, 1.2, 1.2), Vector3(-side * (depth * 0.5 + 0.05), 0.8, 0), PINK)
	root.add_child(body)


## Cuerpo del obstáculo, fuera del árbol: se añade cuando ya tiene sus piezas, para
## que el detector de golpes copie las colisiones al entrar.
func _obstacle(_root: Node3D, label: String, at: Vector3) -> Obstacle:
	var body := Obstacle.new()
	body.name = label
	body.position = at
	return body


## Pieza visible con su colisión, hija del cuerpo del obstáculo.
func _part(body: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = _material(color)
	mesh.mesh = box
	mesh.position = at
	mesh.name = "Part%d" % body.get_child_count()
	body.add_child(mesh)
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = at
	collider.name = String(mesh.name) + "_shape"
	body.add_child(collider)
	return mesh


func _static_box(root: Node3D, size: Vector3, at: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = at
	root.add_child(body)
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = _material(color)
	mesh.mesh = box
	body.add_child(mesh)


## Franja pintada en el suelo, sin colisión.
func _strip(root: Node3D, size: Vector3, at: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = _material(color)
	mesh.mesh = box
	mesh.position = at
	root.add_child(mesh)


func _material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.55
		_materials[color] = material
	return _materials[color]
