extends SkeletonModifier3D
## Equipo visible sobre el cuerpo: la mochila y las armas que no están en la mano.
## Cada pieza se coloca respecto de la pose de reposo de un hueso y lo sigue
## durante la animación. Solo dibuja; no afecta a la física ni al inventario.

const Model = preload("res://scripts/player/weapons/weapon_model.gd")
const Inventory = preload("res://scripts/inventory/inventory.gd")

const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")
const Items = preload("res://scripts/inventory/item_models.gd")

## Tiempo que tarda la mochila en pasar de la espalda al suelo, o de vuelta.
const PACK_MOVE_TIME := 0.45
## Cuánto se acerca el escudo (m) cuando no hay nada debajo.
const SHIELD_PULL_IN := 0.16
## Mochila en el suelo, abierta, a la derecha y un poco por delante del personaje (ejes del
## personaje, que mira hacia -Z): de pie, con la tapa abriéndose hacia fuera.
const PACK_GROUND := Transform3D(Basis(Vector3.LEFT, Vector3.BACK, Vector3.UP), Vector3(0.62, 0.21, -0.3))

## id -> [hueso, desplazamiento desde el hueso en reposo (m, ejes del personaje),
## hacia dónde apunta la boca o la punta, hacia dónde mira la parte superior del arma].
## El personaje mira hacia -Z y +X es su derecha. Son los de un diestro: un zurdo los lleva
## reflejados, para desenfundar con su mano sin cruzar el cuerpo.
const MOUNTS := {
	&"backpack": [&"mixamorig_Spine2", Vector3(0.0, -0.06, 0.19), Vector3.DOWN, Vector3.BACK],
	&"rifle": [&"mixamorig_Spine2", Vector3(0.0, -0.02, 0.31), Vector3(0.55, 1.0, 0.0), Vector3.BACK],
	&"shotgun": [&"mixamorig_Spine2", Vector3(-0.04, -0.04, 0.34), Vector3(-0.55, 1.0, 0.0), Vector3.BACK],
	&"smg": [&"mixamorig_Hips", Vector3(-0.22, -0.02, 0.06), Vector3(0.0, -1.0, 0.15), Vector3.LEFT],
	&"carbine": [&"mixamorig_Spine2", Vector3(0.05, -0.05, 0.29), Vector3(-0.35, 1.0, 0.0), Vector3.BACK],
	&"lever": [&"mixamorig_Spine2", Vector3(-0.06, -0.02, 0.33), Vector3(0.38, 1.0, 0.0), Vector3.BACK],
	&"crossbow": [&"mixamorig_Spine2", Vector3(0.0, -0.06, 0.36), Vector3(0.0, 1.0, 0.0), Vector3.BACK],
	# El arco cruza la espalda con la cuerda hacia el pecho.
	&"longbow": [&"mixamorig_Spine2", Vector3(0.02, -0.06, 0.26), Vector3.BACK, Vector3(0.45, 1.0, 0.0)],
	&"quarterstaff": [&"mixamorig_Spine2", Vector3(0.0, 0.0, 0.28), Vector3(-0.42, 1.0, 0.0), Vector3.RIGHT],
	&"launcher": [&"mixamorig_Spine2", Vector3(0.1, 0.02, 0.38), Vector3(0.2, 1.0, 0.0), Vector3.BACK],
	&"rail": [&"mixamorig_Spine2", Vector3(-0.02, 0.02, 0.33), Vector3(-0.55, 1.0, 0.0), Vector3.BACK],
	# Donde las armas pesadas se pueden guardar (las arenas y los demás mapas).
	&"redeemer": [&"mixamorig_Spine2", Vector3(0.1, 0.02, 0.38), Vector3(0.2, 1.0, 0.0), Vector3.BACK],
	&"minigun": [&"mixamorig_Spine2", Vector3(-0.05, 0.0, 0.32), Vector3(-0.25, 1.0, 0.0), Vector3.BACK],
	# El montante cuelga con la empuñadura sobre el hombro derecho.
	&"staff": [&"mixamorig_Spine2", Vector3(0.0, 0.07, 0.29), Vector3(-0.45, -1.0, 0.0), Vector3.RIGHT],
	&"pistol": [&"mixamorig_Hips", Vector3(0.2, -0.1, 0.04), Vector3(0.0, -1.0, 0.08), Vector3.FORWARD],
	&"baton": [&"mixamorig_Hips", Vector3(-0.2, -0.16, 0.02), Vector3(0.0, -1.0, 0.18), Vector3.RIGHT],
	&"knife": [&"mixamorig_Hips", Vector3(0.2, -0.08, 0.05), Vector3(0.0, -1.0, 0.12), Vector3.FORWARD],
	&"katana": [&"mixamorig_Hips", Vector3(-0.25, -0.06, 0.12), Vector3(0.0, -0.62, 1.0), Vector3.UP],
	&"longsword": [&"mixamorig_Spine2", Vector3(0.0, 0.08, 0.28), Vector3(-0.4, -1.0, 0.0), Vector3.RIGHT],
	&"luma": [&"mixamorig_Hips", Vector3(-0.21, -0.16, 0.0), Vector3(0.0, -1.0, 0.14), Vector3.RIGHT],
	&"cleaver": [&"mixamorig_Hips", Vector3(0.21, -0.1, 0.09), Vector3(0.0, -1.0, 0.14), Vector3.FORWARD],
	&"vibro": [&"mixamorig_Hips", Vector3(-0.26, -0.03, 0.14), Vector3(0.0, -0.55, 1.0), Vector3.UP],
	&"hammer": [&"mixamorig_Spine2", Vector3(0.0, 0.02, 0.33), Vector3(-0.35, 1.0, 0.0), Vector3.RIGHT],
	# El rollo de cuerda, plano contra la cadera por detrás.
	&"rope": [&"mixamorig_Hips", Vector3(0.13, -0.04, 0.16), Vector3.UP, Vector3(0.5, 0.0, 1.0)],
	# Por fuera de la mochila y las armas largas.
	&"shield": [&"mixamorig_Spine2", Vector3(0.0, -0.08, 0.37), Vector3.BACK, Vector3.UP],
	&"riot_shield": [&"mixamorig_Spine2", Vector3(0.0, -0.12, 0.38), Vector3.BACK, Vector3.UP],
}

var pieces := {}  # id -> Node3D
var _placements := {}  # id -> Transform3D en reposo, ejes del personaje
var _bones := {}  # id -> índice de hueso
var _rest := {}  # id -> reposo del hueso en ejes del personaje
var _body: Node3D
var _rig: Skeleton3D
var _inventory: Inventory
var _equipped := func() -> StringName: return &"unarmed"
## Objeto que se ve en la mano secundaria (&"" si ninguno).
var off_held := func() -> StringName: return &""
## Pide dejar la mochila en el suelo (true) o llevarla a la espalda (false).
var pack_out_target := false
## 0 = a la espalda, 1 = en el suelo y abierta.
var pack_out := 0.0
## 1 = el arma larga va vertical, para apoyar un costado en la pared.
var staff_upright := 0.0
var _long_vertical := {}  # id -> Transform3D de las armas largas en vertical
var _bounds := {}  # id -> AABB de lo que va a la espalda


## `equipped` devuelve el arma que está en la mano, que no se dibuja en el cuerpo. `side`: la
## mano que empuña, 1 la derecha y -1 la izquierda.
func setup(body: Node3D, rig: Skeleton3D, inventory: Inventory, equipped: Callable, side := 1) -> void:
	_body = body
	_rig = rig
	_inventory = inventory
	_equipped = equipped
	name = "BodyGear"
	# Sigue moviendo las piezas cuando el ragdoll toma el control de los huesos.
	set_meta(&"keep_with_ragdoll", true)
	var to_body := body.global_transform.affine_inverse() * rig.global_transform
	var mirror := Vector3(side, 1, 1)
	for id in MOUNTS:
		var mount: Array = MOUNTS[id]
		var at: Vector3 = mount[1] * mirror
		var toward: Vector3 = mount[2] * mirror
		var top: Vector3 = mount[3] * mirror
		var bone := rig.find_bone(mount[0])
		if bone < 0:
			continue
		var piece := Items.backpack() if id == &"backpack" else _weapon(id)
		piece.name = "Gear_%s" % id
		piece.visible = false
		body.add_child(piece)
		var rest := to_body * rig.get_bone_global_rest(bone)
		var facing := Basis.looking_at(toward.normalized(), top)
		# El centro de la pieza, no su empuñadura, queda en el punto de montaje.
		var bounds := Items.bounds(piece)
		var center := bounds.get_center()
		if mount[0] == &"mixamorig_Spine2":
			_bounds[id] = bounds
		var origin: Vector3 = rest.origin + at - facing * center
		pieces[id] = piece
		_bones[id] = bone
		_rest[id] = rest
		_placements[id] = Transform3D(facing, origin)
		if Catalog.is_long(id):
			var upright := Basis.looking_at(Vector3.UP * signf(toward.y), top)
			_long_vertical[id] = Transform3D(upright, rest.origin + at - upright * center)
	rig.add_child(self)


func _process_modification_with_delta(delta: float) -> void:
	pack_out = move_toward(pack_out, 1.0 if pack_out_target else 0.0, delta / PACK_MOVE_TIME)
	var to_body := _body.global_transform.affine_inverse() * _rig.global_transform
	# Una vez por cuadro, no por pieza.
	var main: StringName = _equipped.call()
	var off: StringName = off_held.call()
	for id in pieces:
		var piece: Node3D = pieces[id]
		var held := _inventory.count(id)
		piece.visible = held > 0 and held > int(main == id) + int(off == id)
		if not piece.visible:
			continue
		piece.transform = _mounted(id, to_body)
		if id == &"backpack" and pack_out > 0.0:
			piece.transform = _pack_transform(piece.transform)


## Lleva alguna que no está en las manos: de dos iguales puede colgar la segunda.
func _on_body(id: StringName) -> bool:
	return _inventory.count(id) > int(_equipped.call() == id) + int(off_held.call() == id)


## Dónde va la pieza `id` sobre el cuerpo en este momento, en ejes del personaje.
## Al sacar o guardar un arma, la mano la toma o la deja justo aquí.
func mount_transform(id: StringName) -> Variant:
	if not _bones.has(id):
		return null
	return _mounted(id, _body.global_transform.affine_inverse() * _rig.global_transform)


## Movimiento del hueso desde su reposo, expresado en ejes del personaje, aplicado
## a la colocación en reposo de la pieza.
func _mounted(id: StringName, to_body: Transform3D) -> Transform3D:
	var moved: Transform3D = (to_body * _rig.get_bone_global_pose(_bones[id])) * _rest[id].affine_inverse()
	moved.basis = moved.basis.orthonormalized()
	var placement: Transform3D = _placements[id]
	# Sin mochila ni armas largas debajo, el escudo apoya en la espalda.
	if id in [&"shield", &"riot_shield"] and not _covers_back():
		placement.origin.z -= SHIELD_PULL_IN
	if _long_vertical.has(id) and staff_upright > 0.0:
		placement = placement.interpolate_with(_long_vertical[id], staff_upright)
	return moved * placement


## Si algo ocupa la espalda por debajo del escudo.
func _covers_back() -> bool:
	if _inventory.has(&"backpack") and pack_out <= 0.0:
		return true
	return [&"rifle", &"staff", &"hammer", &"shotgun", &"launcher", &"rail", &"redeemer", &"minigun", &"carbine", &"lever", &"crossbow", &"longbow", &"quarterstaff", &"longsword"].any(func(id: StringName) -> bool: return _on_body(id))


## Esquinas de lo que lleva a la espalda, en ejes del personaje.
func contact_points() -> Array[Vector3]:
	var points: Array[Vector3] = []
	for id in _bounds:
		if not _on_body(id) or (id == &"backpack" and pack_out > 0.0):
			continue
		var placed: Transform3D = mount_transform(id)
		for i in 8:
			points.append(placed * (_bounds[id] as AABB).get_endpoint(i))
	return points


## Mezcla la mochila entre la espalda y el suelo, con un arco hacia arriba, y
## abre la tapa en el último tramo.
func _pack_transform(on_back: Transform3D) -> Transform3D:
	var t := smoothstep(0.0, 1.0, pack_out)
	var result := on_back.interpolate_with(PACK_GROUND, t)
	result.origin.y += sin(PI * t) * 0.25
	var flap: Node3D = pieces[&"backpack"].get_node("Flap")
	flap.rotation.x = Items.FLAP_OPEN * smoothstep(0.6, 1.0, pack_out)
	return result


## Si la mochila está fuera (o saliendo) de la espalda.
func pack_is_out() -> bool:
	return pack_out > 0.0


func _weapon(id: StringName) -> Node3D:
	var model := Items.build(id)
	if id == &"pistol":
		# Funda de cuero: cubre el cañón y deja la empuñadura a mano.
		Items.box(model, Vector3(0.072, 0.082, 0.235), Items.LEATHER, Vector3(0, Model.BORE - 0.004, -0.088))
		Items.box(model, Vector3(0.076, 0.03, 0.05), Items.LEATHER, Vector3(0, Model.BORE + 0.03, 0.03))
		Items.box(model, Vector3(0.02, 0.012, 0.02), Model.BRASS, Vector3(0, Model.BORE + 0.048, 0.03))
	return model
