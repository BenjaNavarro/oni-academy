@tool
extends Node3D
## Escalera de subida, descanso y bajada. Avanza hacia -Z desde el origen.
##
## Los peldaños son sólidos comunes (capa 1): balones, cajas, balas y cámara chocan
## con ellos. El cuerpo del jugador es un cilindro de base plana que no sube un
## escalón vertical, así que además hay una rampa invisible en la capa RAMP_LAYER
## que solo ve el jugador. La rampa pasa por las narices de los peldaños: el
## cilindro nunca toca una contrahuella y la IK de pies, que ignora la rampa,
## apoya los pies en las huellas.

## Capa física 3: rampas que solo pisa el cuerpo del jugador.
const RAMP_LAYER := 1 << 2
const RAMP_THICKNESS := 0.3
## La rampa pasa este margen por encima de las narices: si las tocara, el borde
## de la base del cilindro se trabaría en la esquina de un peldaño al caminar.
const NOSE_CLEARANCE := 0.03

## Cantidad de contrahuellas hasta el descanso.
@export_range(2, 30) var risers := 9:
	set(value):
		risers = value
		_rebuild()
## Altura de cada escalón (m).
@export_range(0.05, 0.4, 0.01, "suffix:m") var rise := 0.18:
	set(value):
		rise = value
		_rebuild()
## Profundidad de cada huella (m).
@export_range(0.15, 0.8, 0.01, "suffix:m") var tread := 0.30:
	set(value):
		tread = value
		_rebuild()
@export_range(0.6, 8.0, 0.1, "suffix:m") var width := 3.0:
	set(value):
		width = value
		_rebuild()
## Profundidad del descanso superior (m).
@export_range(0.5, 8.0, 0.1, "suffix:m") var landing := 2.4:
	set(value):
		landing = value
		_rebuild()
## Bajar por el otro lado después del descanso.
@export var descend := true:
	set(value):
		descend = value
		_rebuild()
@export var color := Color("e0a15a"):
	set(value):
		color = value
		_rebuild()

func _ready() -> void:
	_rebuild()


## Altura del descanso.
func top() -> float:
	return risers * rise


## Longitud total sobre Z, desde el primer escalón.
func length() -> float:
	var flight := (risers - 1) * tread
	return flight + landing + (flight if descend else 0.0)


func _rebuild() -> void:
	if not is_inside_tree():
		return
	for child in get_children():
		if child.has_meta(&"generated"):
			remove_child(child)
			child.queue_free()
	var solid := _make_body("Steps", 1)
	var ramps := _make_body("Ramps", RAMP_LAYER)
	var face := _material(color)
	var edge := _material(Color("e0e8eb"))
	var flight := (risers - 1) * tread
	# Subida: el escalón k ocupa d ∈ [(k-1)·huella, k·huella] con techo k·altura.
	for k in range(1, risers):
		_block(solid, face, (k - 1) * tread, tread, k * rise)
		_nose(edge, (k - 1) * tread, k * rise, 1.0)
	_block(solid, face, flight, landing, top())
	_nose(edge, flight, top(), 1.0)
	# La rampa empieza en el suelo algo más de una huella antes del primer escalón y
	# termina a ras del descanso, sin resaltes en ninguno de los dos extremos.
	var shift := NOSE_CLEARANCE * tread / rise
	_ramp(ramps, Vector2(-tread - shift, 0.0), Vector2(flight - shift, top()))
	if descend:
		var start := flight + landing
		for k in range(1, risers):
			var h := (risers - k) * rise
			_block(solid, face, start + (k - 1) * tread, tread, h)
			_nose(edge, start + k * tread, h, -1.0)
		_nose(edge, start, top(), -1.0)
		_ramp(ramps, Vector2(start + shift, top()), Vector2(start + risers * tread + shift, 0.0))


func _make_body(body_name: String, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = layer
	body.collision_mask = 0
	body.set_meta(&"generated", true)
	add_child(body)
	return body


## Bloque macizo desde el suelo. `d` es la distancia recorrida hacia -Z.
func _block(body: StaticBody3D, material: Material, d: float, depth: float, height: float) -> void:
	var size := Vector3(width, height, depth)
	var center := Vector3(0.0, height * 0.5, -(d + depth * 0.5))
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = center
	body.add_child(collider)
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.position = center
	visual.set_meta(&"generated", true)
	add_child(visual)


## Franja clara en la nariz del escalón, a distancia `d`; `facing` 1 si se sube
## hacia -Z (nariz al frente), -1 si se baja (nariz al fondo).
func _nose(material: Material, d: float, height: float, facing: float) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, 0.012, 0.07)
	mesh.material = material
	var strip := MeshInstance3D.new()
	strip.mesh = mesh
	# La franja queda sobre la huella, pegada al borde.
	strip.position = Vector3(0.0, height + 0.006, -d - facing * 0.035)
	strip.set_meta(&"generated", true)
	add_child(strip)


## Rampa con la cara superior en el segmento a→b, en (distancia, altura).
func _ramp(body: StaticBody3D, a: Vector2, b: Vector2) -> void:
	var p := Vector3(0.0, a.y, -a.x)
	var q := Vector3(0.0, b.y, -b.x)
	var along := p.direction_to(q)
	var up := Vector3.RIGHT.cross(along)
	if up.y < 0.0:
		up = -up
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, RAMP_THICKNESS, p.distance_to(q))
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.transform = Transform3D(Basis(Vector3.RIGHT, up, Vector3.RIGHT.cross(up)),
		(p + q) * 0.5 - up * RAMP_THICKNESS * 0.5)
	body.add_child(collider)


func _material(albedo: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = 0.85
	return mat
