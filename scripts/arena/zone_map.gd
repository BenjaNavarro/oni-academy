extends Control
## Minimapa de «Último en pie»: el mapa visto desde arriba (más claro, más alto), la zona,
## la que va a quedar y dónde estás. No enseña a los rivales.

const Zone = preload("res://scripts/arena/safe_zone.gd")
const SIDE := 176.0
## Puntos por lado de la imagen del mapa: uno por cada rayo que se lanza al empezar.
const DETAIL := 112
const INK := Color("102136")
const ACCENT := Color("7ff3de")
const LOW := Color("2c4258")
const HIGH := Color("d5c9a8")
## Altura (m) que se pinta con el color más claro.
const TOP := 11.0

var arena: Node3D
var _texture: ImageTexture
## Metros del centro al borde del mapa.
var _half := 1.0


func setup(owner_arena: Node3D) -> void:
	arena = owner_arena
	name = "ZoneMap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -SIDE - 16.0
	offset_right = -16.0
	offset_top = 14.0
	offset_bottom = 14.0 + SIDE


## Mira el mapa desde arriba, un rayo por punto. Una vez, con las colisiones ya puestas.
func survey() -> void:
	_half = 1.0
	for vertex in arena._region.navigation_mesh.get_vertices():
		_half = maxf(_half, maxf(absf(vertex.x), absf(vertex.z)))
	_half += 1.0
	var image := Image.create(DETAIL, DETAIL, false, Image.FORMAT_RGBA8)
	var space := arena.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = arena.WORLD
	query.exclude = arena._bodies
	for y in DETAIL:
		for x in DETAIL:
			var place := (Vector2(x, y) + Vector2.ONE * 0.5) / DETAIL * 2.0 - Vector2.ONE
			query.from = Vector3(place.x * _half, 40.0, place.y * _half)
			query.to = query.from + Vector3.DOWN * 45.0
			var hit := space.intersect_ray(query)
			if not hit.is_empty():
				image.set_pixel(x, y, LOW.lerp(HIGH, clampf((hit.position.y + 3.0) / (TOP + 3.0), 0.0, 1.0)))
	_texture = ImageTexture.create_from_image(image)


func _process(_delta: float) -> void:
	queue_redraw()


func _to_map(place: Vector2) -> Vector2:
	return (place / _half + Vector2.ONE) * SIDE * 0.5


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(INK, 0.85))
	if _texture == null:
		return
	draw_texture_rect(_texture, Rect2(Vector2.ZERO, size), false, Color(1, 1, 1, 0.85))
	var zone: Zone = arena.survival.zone
	var scale_to := SIDE * 0.5 / _half
	if not zone.is_closed:
		draw_arc(_to_map(zone.next_center), maxf(zone.next_radius * scale_to, 2.0), 0.0, TAU, 48, Color.WHITE, 1.5, true)
	draw_arc(_to_map(zone.center), maxf(zone.radius * scale_to, 1.0), 0.0, TAU, 64, Zone.COLOR, 3.0, true)
	var body: CharacterBody3D = arena.survival.watched if arena.survival.watched else arena.player
	var at := _to_map(Vector2(body.global_position.x, body.global_position.z))
	var ahead := Vector2(-body.global_basis.z.x, -body.global_basis.z.z).normalized()
	var side := ahead.orthogonal()
	if zone.margin(body.global_position) < 0.0:
		# Por dónde se vuelve.
		draw_dashed_line(at, _to_map(zone.center), Color.WHITE, 1.5, 4.0)
	draw_colored_polygon(PackedVector2Array([at + ahead * 9.0, at - ahead * 5.0 + side * 6.0, at - ahead * 5.0 - side * 6.0]), INK)
	draw_colored_polygon(PackedVector2Array([at + ahead * 7.0, at - ahead * 3.5 + side * 4.0, at - ahead * 3.5 - side * 4.0]), ACCENT)
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.35), false, 1.0)
