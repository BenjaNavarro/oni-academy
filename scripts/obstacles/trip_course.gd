@tool
extends Node3D
## Carril para probar el tropiezo: vallas bajas cada vez más altas, separadas para
## volver a tomar carrera. Se construye en código, también en el editor. Va a lo
## largo de -Z: la salida está en +Z.

const YELLOW := Color("ffd23f")
const PINK := Color("ff5fa2")
## Alturas de las vallas, en el orden en que se encuentran (m).
const HEIGHTS: Array[float] = [0.15, 0.25, 0.35, 0.45]
const SPACING := 6.0

## Ancho de cada valla (m).
@export var width := 4.0:
	set(value):
		width = value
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
	var first := SPACING * (HEIGHTS.size() - 1) * 0.5
	_label(root, "PISTA DE TROPIEZOS", Vector3(0, 2.4, first + 4.0), 72)
	for i in HEIGHTS.size():
		var z := first - SPACING * i
		_hurdle(root, HEIGHTS[i], z, YELLOW if i % 2 == 0 else PINK)
		_label(root, "%d cm" % roundi(HEIGHTS[i] * 100.0), Vector3(width * 0.5 + 0.5, 0.6, z), 48)


func _hurdle(root: Node3D, height: float, z: float, color: Color) -> void:
	var size := Vector3(width, height, 0.14)
	var body := StaticBody3D.new()
	body.position = Vector3(0, height * 0.5, z)
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.55
	box.material = material
	mesh.mesh = box
	body.add_child(mesh)
	root.add_child(body)


func _label(root: Node3D, text: String, at: Vector3, size: int) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.008
	label.outline_size = 14
	label.position = at
	label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	root.add_child(label)
