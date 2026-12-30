extends RefCounted
## Consultas físicas compartidas por pared y cornisa; nunca modifican el cuerpo.
const LEDGE_CLEARANCE := 0.045
# Anchuras en metros para escala 1. Por debajo del mínimo no caben los pies en línea.
const MIN_BEAM := 0.24
const MAX_BEAM := 0.70
const LOW_VAULT_WIDTH := 0.46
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
	var min_y := _body.global_position.y + min_height
	var max_y := _body.global_position.y + max_height
	var ledge := _sample_ledge(probe, forward, radius + reach_extra, min_y, max_y)
	# Una reja abierta puede tener solo el travesaño superior. El barrido se
	# limita a la pulsación de usar, nunca a la locomoción de cada fotograma.
	if ledge.is_empty():
		probe.y = max_y - 0.02
		while probe.y >= min_y - 0.02:
			ledge = _sample_ledge(probe, forward, radius + reach_extra, min_y, max_y)
			if not ledge.is_empty():
				break
			probe.y -= 0.05
	return ledge

## Una cara por la que se puede andar también sirve para subirse, aunque sea una rampa.
func _is_top(normal: Vector3) -> bool:
	return normal.y >= cos(_body.floor_max_angle)

## Lo que sube una cara de normal `slope` al desplazarse `offset` en horizontal.
static func rise(slope: Vector3, offset: Vector3) -> float:
	return -(slope.x * offset.x + slope.z * offset.z) / slope.y

## En pendiente el cilindro se apoya en su canto: el centro queda así de alto sobre la cara.
func _tilt_lift(slope: Vector3) -> float:
	var radius: float = collision_shape.shape.radius * _body.global_basis.x.length()
	return radius * sqrt(maxf(1.0 - slope.y * slope.y, 0.0)) / slope.y

## Permite juntas entre bloques alineados, pero no huecos, esquinas ni desniveles.
func ledge_support(edge: Vector3, normal: Vector3) -> Node3D:
	var probe := edge + normal * 0.20 - Vector3.UP * 0.035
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
	var top_sample: Vector3 = wall_hit.position - normal * 0.015
	top_sample.y = max_y + LEDGE_CLEARANCE
	var top_end := top_sample
	top_end.y = min_y
	var top_hit := _cast_movement_ray(top_sample, top_end)
	if top_hit.is_empty() or top_hit.collider != wall or not _is_top(top_hit.normal):
		return {}
	var edge: Vector3 = wall_hit.position
	edge.y = top_hit.position.y
	if edge.y > max_y:
		return {}

	return {"wall": wall, "edge": edge, "normal": normal, "slope": top_hit.normal}

## Mide la cara opuesta a la altura del borde. INF deja las terrazas en la ruta normal.
func top_width(edge: Vector3, normal: Vector3, wall: Node3D) -> float:
	var scale_x := _body.global_basis.x.length()
	var near := edge - Vector3.UP * 0.025 * scale_x
	var far := _cast_movement_ray(near - normal * (MAX_BEAM + 0.04) * scale_x, near)
	if far.is_empty() or far.collider != wall or far.normal.dot(normal) > -0.99:
		return INF
	var width := normal.dot(near - far.position) / scale_x
	return width if width > 0.0 and width <= MAX_BEAM else INF

func landing_position(edge: Vector3, normal: Vector3, radius: float, width := INF, slope := Vector3.UP) -> Vector3:
	var depth := width * _body.global_basis.x.length() * 0.5 if is_finite(width) else radius + LEDGE_CLEARANCE
	return edge - normal * depth + Vector3.UP * (LEDGE_CLEARANCE + rise(slope, -normal * depth) + _tilt_lift(slope))

## El cilindro debe poder subir, cruzar entero y empezar a caer sin rozar el otro lado.
func vault_exit(edge: Vector3, normal: Vector3, width: float, radius: float) -> Variant:
	var s := _body.global_basis.x.length()
	var beyond := edge - normal * (width * s + radius + LEDGE_CLEARANCE * 2.0)
	var exit := beyond + Vector3.UP * LEDGE_CLEARANCE
	if not _clear_path(exit):
		return null
	var floor_hit := _cast_movement_ray(exit, beyond - Vector3.UP * 4.5 * s)
	if floor_hit.is_empty() or not _is_static_traversal_surface(floor_hit.collider) or floor_hit.normal.y < 0.90:
		return null
	var drop: float = beyond.y - floor_hit.position.y
	if drop < 0.15 * s:
		return null
	var raised := _body.global_transform
	raised.origin = exit
	if _body.test_move(raised, Vector3.DOWN * drop):
		return null
	return exit

## Busca dos flancos paralelos bajo el centro del cuerpo. Una sola orilla no es una viga.
func beam_at_feet() -> Dictionary:
	var s := _body.global_basis.x.length()
	var feet := _body.global_position
	var inner := feet - Vector3.UP * 0.05 * s
	for axis in [Vector3.RIGHT, Vector3.FORWARD]:
		var face := _cast_movement_ray(inner + axis * (MAX_BEAM + 0.08) * s, inner)
		if face.is_empty() or not _is_static_traversal_surface(face.collider) or absf(face.normal.y) > 0.04:
			continue
		var normal: Vector3 = face.normal.slide(Vector3.UP).normalized()
		var offset := normal.dot(face.position - inner)
		if offset < 0.0:
			continue
		var edge := feet + normal * offset
		var width := top_width(edge, normal, face.collider)
		if width < MIN_BEAM or not is_finite(width) or offset > width * s:
			continue
		var center := edge - normal * width * s * 0.5
		var side := Vector3.UP.cross(normal) * 0.44 * s
		if _flat_top(center, s) and (_flat_top(center + side, s) or _flat_top(center - side, s)):
			return {"normal": normal, "center": center}
	return {}

func _flat_top(at: Vector3, s: float) -> bool:
	var hit := _cast_movement_ray(at + Vector3.UP * 0.05 * s, at - Vector3.UP * 0.05 * s)
	return not hit.is_empty() and hit.normal.y > 0.98 and _is_static_traversal_surface(hit.collider)

## El centro y las dos plantas necesitan apoyo en la misma cara. No confundir
## un cruce bloqueado o la esquina de una caja con una superficie para aterrizar.
func has_box_support(landing: Vector3, normal: Vector3, wall: Node3D, slope := Vector3.UP) -> bool:
	if not has_clearance(landing, wall, slope):
		return false
	var s := _body.global_basis.x.length()
	var side := Vector3.UP.cross(normal)
	for sign_x in [-1.0, 1.0]:
		var offset: Vector3 = (side * sign_x * 0.18 - normal * 0.10) * s
		var foot := landing + offset + Vector3.UP * rise(slope, offset)
		var hit := _cast_movement_ray(foot, foot - Vector3.UP * (LEDGE_CLEARANCE * 3.0 + _tilt_lift(slope)))
		if hit.is_empty() or hit.collider != wall or not _is_top(hit.normal):
			return false
	return true

func has_clearance(landing: Vector3, wall: Node3D, slope := Vector3.UP) -> bool:
	var support := _cast_movement_ray(landing, landing - Vector3.UP * (LEDGE_CLEARANCE * 3.0 + _tilt_lift(slope)))
	if support.is_empty() or support.collider != wall or not _is_top(support.normal):
		return false

	return _clear_path(landing)

func _clear_path(landing: Vector3) -> bool:
	# Comprueba todo el volumen del personaje al subir y al pasar sobre la repisa.
	var raised := _body.global_transform
	raised.origin.y = landing.y
	if _body.test_move(_body.global_transform, raised.origin - _body.global_position):
		return false
	return not _body.test_move(raised, landing - raised.origin)

## Superficies a las que se puede subir o agarrar: el escenario fijo y los cuerpos
## pesados empujables (como el contenedor), que solo se mueven al empujarlos.
func _is_static_traversal_surface(collider: Object) -> bool:
	if collider is RigidBody3D:
		return collider.is_in_group(&"pushable")
	return (collider is StaticBody3D or collider is CSGShape3D) and not collider is AnimatableBody3D

func _cast_movement_ray(from: Vector3, to: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(from, to, _body.collision_mask, [_body.get_rid()])
	return _body.get_world_3d().direct_space_state.intersect_ray(ray)
