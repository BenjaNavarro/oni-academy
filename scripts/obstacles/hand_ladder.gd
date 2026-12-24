@tool
extends StaticBody3D
## La cara accesible mira hacia +Z. Cada apoyo coincide con la cara superior
## del travesaño, incluido el último, a ras de la plataforma.
const SPACING := 0.30
const RUNGS := 15
const HEIGHT := SPACING * RUNGS
const LAST_STEP := RUNGS - 2
const RAIL_X := 0.43
const RAIL_SIZE := Vector3(0.085, HEIGHT, 0.14)

enum Entry { NONE, FRONT, PLATFORM }

@export var wood: Material
@export var step_wood: Material

## Se puede agarrar entre dos travesaños. Arriba el personaje se gira solo,
## tanto si llega caminando de frente al borde como si retrocede hasta él.
func entry_for(body: CharacterBody3D) -> Entry:
	var local := to_local(body.global_position)
	if absf(local.x) > 0.65:
		return Entry.NONE
	if body.is_on_floor() and absf(local.y - HEIGHT) < 0.14 and local.z >= -1.35 and local.z <= 0.12:
		return Entry.PLATFORM
	if local.y < -0.12 or local.y > LAST_STEP * SPACING + 0.1 or local.z < 0.25 or local.z > 1.25:
		return Entry.NONE
	if body.global_basis.z.normalized().dot(global_basis.z.normalized()) < 0.45:
		return Entry.NONE
	return Entry.FRONT

func _ready() -> void:
	var rail := _piece(RAIL_SIZE, wood)
	var rung := _piece(Vector3(0.78, 0.065, 0.09), step_wood)
	for x in [-RAIL_X, RAIL_X]:
		_place(rail, Vector3(x, HEIGHT * 0.5, 0.0))
	for i in range(1, RUNGS + 1):
		_place(rung, Vector3(0.0, SPACING * i - rung.size.y * 0.5, 0.0))

func _piece(size: Vector3, finish: Material) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = finish
	return mesh

func _place(mesh: BoxMesh, center: Vector3) -> void:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.position = center
	add_child(visual)
	var shape := BoxShape3D.new()
	shape.size = mesh.size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = center
	add_child(collider)
