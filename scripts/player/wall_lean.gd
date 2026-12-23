extends RefCounted
## Apoyarse en una pared: decide cuándo se puede y cuál es la superficie.
## No mueve al personaje; la inclinación la calcula wall_lean_pose.gd.

const Traversal = preload("res://scripts/player/traversal_queries.gd")

## Separación máxima (m) entre el cilindro del personaje y la pared.
const REACH := 0.25
## La pared debe cubrir estas alturas (m): la cadera y los hombros.
const HEIGHTS := [0.85, 1.4]
## Con la pared de frente no hay apoyo. Coseno respecto de la mirada, con margen
## para no soltarse al corregir la vista.
const FRONT_START := 0.6
const FRONT_KEEP := 0.8
## A partir de aquí la pared está a un lado y no a la espalda.
const LATERAL := 0.5

var active := false
## Normal de la pared (global, horizontal), hacia el personaje.
var normal := Vector3.ZERO
## Distancia del eje del personaje a la pared (m globales).
var distance := 0.0


func start(body: CharacterBody3D, traversal: Traversal) -> bool:
	var hit := traversal.find_wall(REACH * body.global_basis.x.length(), Vector3.ZERO, Vector3.ZERO)
	if hit.is_empty():
		return false
	normal = (hit.normal as Vector3).slide(Vector3.UP).normalized()
	active = _follow(body, traversal, FRONT_START)
	return active


## Una vez por paso de física: la pared puede acabarse, moverse o quedar de frente.
func update(body: CharacterBody3D, traversal: Traversal, allowed: bool) -> void:
	if active:
		active = allowed and _follow(body, traversal, FRONT_KEEP)


func stop() -> void:
	active = false


## Lado de la pared: -1 izquierda, +1 derecha, 0 a la espalda.
func side(body: Node3D) -> int:
	var x := -normal.dot(body.global_basis.x.normalized())
	return 0 if absf(x) < LATERAL else (1 if x > 0.0 else -1)


func _follow(body: CharacterBody3D, traversal: Traversal, front: float) -> bool:
	if -normal.dot(-body.global_basis.z.normalized()) > front:
		return false
	var s := body.global_basis.x.length()
	var radius: float = traversal.collision_shape.shape.radius * s
	var nearest := INF
	for height: float in HEIGHTS:
		var from := body.global_position + Vector3.UP * height * s
		var hit := traversal._cast_movement_ray(from, from - normal * (radius + REACH * s))
		if hit.is_empty() or not traversal._is_static_traversal_surface(hit.collider) or hit.normal.dot(normal) < 0.95:
			return false
		nearest = minf(nearest, from.distance_to(hit.position))
	distance = nearest
	return true
