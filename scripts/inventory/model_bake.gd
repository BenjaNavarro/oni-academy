extends RefCounted
## Funde un modelo hecho de piezas en una sola malla. Un arma son veinte cajas, y suelta por
## el suelo cada caja se dibujaba aparte, también en las sombras. Los colores lisos pasan a
## los vértices y comparten material; lo que brilla o se transparenta conserva el suyo.
##
## Solo para lo que no se mueve por dentro: el arma de la mano tiene cañones y cuerdas.

## [rugosidad, metal, caras] -> material de los colores lisos.
static var _plain := {}


## [malla, si da sombra] de lo visible bajo `root`, en sus ejes.
static func bake(root: Node3D) -> Array:
	var groups := {}  # [material, si da sombra] -> [vértices, normales, colores, índices]
	_gather(root, Transform3D.IDENTITY, groups)
	var result := []
	for casts in [true, false]:
		var mesh := ArrayMesh.new()
		for key: Array in groups:
			if key[1] != casts:
				continue
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = groups[key][0]
			arrays[Mesh.ARRAY_NORMAL] = groups[key][1]
			arrays[Mesh.ARRAY_COLOR] = groups[key][2]
			arrays[Mesh.ARRAY_INDEX] = groups[key][3]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, key[0])
		if mesh.get_surface_count() > 0:
			result.append([mesh, casts])
	return result


static func _gather(node: Node3D, xform: Transform3D, groups: Dictionary) -> void:
	for child in node.get_children():
		if not child is Node3D or not child.visible:
			continue
		var placed: Transform3D = xform * child.transform
		if child is MeshInstance3D and child.mesh:
			for surface in child.mesh.get_surface_count():
				_add(child, surface, placed, groups)
		_gather(child, placed, groups)


static func _add(part: MeshInstance3D, surface: int, placed: Transform3D, groups: Dictionary) -> void:
	var own := part.get_active_material(surface) as BaseMaterial3D
	var key := [_shared(own), part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF]
	if not groups.has(key):
		groups[key] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedInt32Array()]
	var into: Array = groups[key]
	var from := part.mesh.surface_get_arrays(surface)
	var first: int = into[0].size()
	var points: PackedVector3Array = from[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = from[Mesh.ARRAY_NORMAL]
	var turn := placed.basis.inverse().transposed()
	for i in points.size():
		into[0].append(placed * points[i])
		into[1].append((turn * normals[i]).normalized())
		into[2].append(own.albedo_color if own else Color.WHITE)
	# Una pieza reflejada tendría las caras del revés.
	var flipped := placed.basis.determinant() < 0.0
	var indices: Variant = from[Mesh.ARRAY_INDEX]
	var count: int = indices.size() if indices else points.size()
	for i in range(0, count, 3):
		for corner in ([0, 2, 1] if flipped else [0, 1, 2]):
			into[3].append(first + (indices[i + corner] if indices else i + corner))


## El material con el que se dibuja: el común de los colores lisos o el suyo.
static func _shared(own: BaseMaterial3D) -> BaseMaterial3D:
	if own == null or own.emission_enabled or own.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or own.albedo_texture:
		return own
	var key := [own.roughness, own.metallic, own.cull_mode]
	if not _plain.has(key):
		var plain := own.duplicate() as BaseMaterial3D
		plain.albedo_color = Color.WHITE
		plain.vertex_color_use_as_albedo = true
		plain.vertex_color_is_srgb = true
		_plain[key] = plain
	return _plain[key]
