@tool
extends Node3D
## Pasillo de paredes que van y vienen de lado: empujan al que cruza, que
## trastabilla, se apoya en ellas y puede acabar en el suelo. Se construye en
## código, también en el editor. Va a lo largo de -Z: la salida está en +Z.

const Obstacle = preload("res://scripts/obstacles/moving_obstacle.gd")

const WHITE := Color("d9dde3")
const AMBER := Color("ffb347")
## Por tramo: [desfase, periodo (s)]. El último va más rápido y pega más fuerte.
const SEGMENTS := [[0.0, 3.4], [0.5, 3.0], [0.2, 2.8], [0.7, 2.1]]
const LENGTH := 3.4
## Hueco a lo largo entre tramos (m).
const SPACING := 4.0
const THICKNESS := 1.0
const HEIGHT := 1.55

## Ancho libre del pasillo (m).
@export var gap := 1.7:
	set(value):
		gap = value
		_rebuild()
## Recorrido lateral a cada lado (m).
@export var sway := 0.95:
	set(value):
		sway = value
		_rebuild()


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
	var first := SPACING * (SEGMENTS.size() - 1) * 0.5
	var title := Label3D.new()
	title.text = "PASILLO DE PAREDES"
	title.font_size = 72
	title.pixel_size = 0.008
	title.outline_size = 14
	title.position = Vector3(0, 2.6, first + LENGTH * 0.5 + 1.0)
	title.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	root.add_child(title)
	for i in SEGMENTS.size():
		for side in [-1.0, 1.0]:
			var body := Obstacle.new()
			body.name = "Pared%d%s" % [i + 1, "A" if side < 0.0 else "B"]
			body.motion = Obstacle.Motion.SLIDE
			body.axis = Vector3.RIGHT
			body.amount = sway
			body.phase = SEGMENTS[i][0]
			body.period = SEGMENTS[i][1]
			body.knockdown_speed = 3.5
			body.position = Vector3(side * (gap + THICKNESS) * 0.5, 0, first - SPACING * i)
			_part(body, Vector3(THICKNESS, HEIGHT, LENGTH), Vector3(0, HEIGHT * 0.5, 0), AMBER if i == SEGMENTS.size() - 1 else WHITE)
			root.add_child(body)


func _part(body: Node3D, size: Vector3, at: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.6
	box.material = material
	mesh.mesh = box
	mesh.position = at
	body.add_child(mesh)
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = at
	body.add_child(collider)
