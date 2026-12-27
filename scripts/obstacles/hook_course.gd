@tool
extends Node3D
## Zona para practicar el gancho: subir a una torre, cruzar un hueco colgado de un
## travesaño y trepar al mirador. Se construye en código, también en el editor. Va a lo
## largo de -Z: la salida está en +Z.

const BASE := Color("1a2633")
const TEAL := Color("21b3ab")
const AMBER := Color("f29436")

## Altura de la primera torre, de la segunda, del mirador y del travesaño (m).
const FIRST := 6.0
const SECOND := 7.0
const LOOKOUT := 12.0
const BEAM := 14.0


func _ready() -> void:
	var old := get_node_or_null(^"Generated")
	if old:
		remove_child(old)
		old.queue_free()
	var root := Node3D.new()
	root.name = "Generated"
	add_child(root)
	_tower(root, "FirstTower", Vector3(0, FIRST, 4.0), Vector2(5, 5), TEAL)
	_tower(root, "SecondTower", Vector3(0, SECOND, -9.75), Vector2(5, 3.5), TEAL)
	_tower(root, "Lookout", Vector3(0, LOOKOUT, -13.0), Vector2(3, 3), AMBER)
	# Pórtico sobre el hueco: el travesaño queda por delante de la primera torre.
	_box(root, "Beam", Vector3(0, BEAM, -3.5), Vector3(12, 0.4, 0.4), AMBER)
	for side in [-1.0, 1.0]:
		_box(root, "Post%d" % side, Vector3(side * 5.8, BEAM * 0.5 - 0.1, -3.5), Vector3(0.4, BEAM - 0.2, 0.4), BASE)
	_label(root, "GANCHO\nCuerda en la mano secundaria (rueda ↑)\nMantén F para cargar, suelta para lanzar\nApunta por encima del borde\nClavado, mantén F para subir", Vector3(-4.8, 2.6, 9.0), 48)
	_label(root, "Gancho al travesaño\nEspacio para soltarte", Vector3(-3.0, FIRST + 2.4, 1.6), 30)
	_label(root, "%d m" % LOOKOUT, Vector3(0, LOOKOUT + 1.8, -13.0), 72)


## `top`: centro de la cara de arriba. El ribete de color marca el borde que engancha.
func _tower(root: Node3D, title: String, top: Vector3, size: Vector2, color: Color) -> void:
	_box(root, title, top - Vector3.UP * top.y * 0.5, Vector3(size.x, top.y, size.y), BASE)
	var rim := _mesh(Vector3(size.x + 0.02, 0.18, size.y + 0.02), color)
	rim.position = top - Vector3.UP * 0.088
	root.add_child(rim)


func _box(root: Node3D, title: String, at: Vector3, size: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.name = title
	body.position = at
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	body.add_child(_mesh(size, color))
	root.add_child(body)


func _mesh(size: Vector3, color: Color) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	box.material = material
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	return mesh


func _label(root: Node3D, text: String, at: Vector3, size: int) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.008
	label.outline_size = 14
	label.position = at
	label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	root.add_child(label)
