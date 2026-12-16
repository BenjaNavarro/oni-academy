extends RefCounted
## Consultas físicas compartidas por pared y cornisa; nunca modifican el cuerpo.
const LEDGE_CLEARANCE := 0.045
var _body: CharacterBody3D
var collision_shape: CollisionShape3D

func setup(body: CharacterBody3D, shape: CollisionShape3D) -> void:
	_body = body
	collision_shape = shape

func find_wall(reach_extra: float, last_normal: Vector3, last_point: Vector3, rays: Array[Vector3] = []) -> Dictionary:
	var origin: Vector3 = collision_shape.global_position
	var radius: float = collision_shape.shape.radius * _body.global_basis.x.length()
	var reach := radius + reach_extra
	var nearest := {}
	var nearest_distance := INF

	# El salto explora todo el contorno. La carrera solo consulta los rayos laterales.
	if rays.is_empty():
		rays = []
		for index in range(8):
			var angle := TAU * index / 8.0
			rays.append(Vector3(cos(angle), 0.0, sin(angle)))
	for direction in rays:
		var hit := _cast_movement_ray(origin, origin + direction * reach)
		if hit.is_empty() or not _is_static_traversal_surface(hit.collider):
			continue
		var normal: Vector3 = hit.normal
		var point: Vector3 = hit.position
		if absf(normal.y) > 0.14:
			continue
		# La misma cara no da otro impulso aunque esté formada por varios cuerpos.
		if normal.dot(last_normal) > 0.95 and absf(last_normal.dot(point - last_point)) < 0.25:
			continue
		var distance := origin.distance_squared_to(point)
		if distance < nearest_distance:
			nearest_distance = distance
			# Separación perpendicular, incluso al entrar en diagonal.
			hit.gap = normal.slide(Vector3.UP).normalized().dot(origin - point) - radius
			nearest = hit
	return nearest

func find_ledge(radius: float, min_height: float, max_height: float, reach_extra: float) -> Dictionary:
	var forward := -_body.global_basis.z.normalized()
	var probe := _body.global_position + Vector3.UP * (min_height - LEDGE_CLEARANCE)
	return _sample_ledge(probe, forward, radius + reach_extra, _body.global_position.y + min_height, _body.global_position.y + max_height)

## Permite juntas entre bloques alineados, pero no huecos, esquinas ni desniveles.
func ledge_support(edge: Vector3, normal: Vector3) -> Node3D:
	var probe := edge + normal * 0.20 - Vector3.UP * 0.10
	var ledge := _sample_ledge(probe, -normal, 0.40, edge.y - 0.02, edge.y + 0.02)
	if ledge.is_empty() or ledge.normal.dot(normal) < 0.995 or absf(normal.dot(ledge.edge - edge)) > 0.025:
		return null
	return ledge.wall

func _sample_ledge(probe: Vector3, forward: Vector3, reach: float, min_y: float, max_y: float) -> Dictionary:
	var wall_hit := _cast_movement_ray(probe, probe + forward * reach)
	if wall_hit.is_empty():
		return {}

	var wall := wall_hit.collider as Node3D
	if not _is_static_traversal_surface(wall):
		return {}
	var normal: Vector3 = wall_hit.normal
	if absf(normal.y) > 0.15 or normal.dot(-forward) < 0.65:
		return {}
	normal.y = 0.0
	normal = normal.normalized()

	# La cara superior debe pertenecer a la pared que tocó el rayo frontal.
	var top_sample: Vector3 = wall_hit.position - normal * 0.10
	top_sample.y = max_y + LEDGE_CLEARANCE
	var top_end := top_sample
	top_end.y = min_y
	var top_hit := _cast_movement_ray(top_sample, top_end)
	if top_hit.is_empty() or top_hit.collider != wall or top_hit.normal.y < 0.94:
		return {}
	var edge: Vector3 = wall_hit.position
	edge.y = top_hit.position.y
	if edge.y > max_y:
		return {}

	return {"wall": wall, "edge": edge, "normal": normal}

func landing_position(edge: Vector3, normal: Vector3, radius: float) -> Vector3:
	return edge - normal * (radius + LEDGE_CLEARANCE) + Vector3.UP * LEDGE_CLEARANCE

func has_clearance(landing: Vector3, wall: Node3D) -> bool:
	var support := _cast_movement_ray(landing, landing - Vector3.UP * LEDGE_CLEARANCE * 3.0)
	if support.is_empty() or support.collider != wall or support.normal.y < 0.94:
		return false

	# Comprueba todo el volumen del personaje al subir y al pasar sobre la repisa.
	var raised := _body.global_transform
	raised.origin.y = landing.y
	if _body.test_move(_body.global_transform, raised.origin - _body.global_position):
		return false
	return not _body.test_move(raised, landing - raised.origin)

func _is_static_traversal_surface(collider: Object) -> bool:
	return (collider is StaticBody3D or collider is CSGShape3D) and not collider is AnimatableBody3D

func _cast_movement_ray(from: Vector3, to: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(from, to, _body.collision_mask, [_body.get_rid()])
	return _body.get_world_3d().direct_space_state.intersect_ray(ray)
