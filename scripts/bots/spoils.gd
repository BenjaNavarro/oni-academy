extends RefCounted
## Lo que deja un caído: todo su inventario y la armadura que llevaba puesta, repartido
## alrededor del cuerpo. Un arma de fuego conserva sus balas y una pieza de armadura, los
## puntos que le quedaban.

const Pickup = preload("res://scripts/shooter/shooter_pickup.gd")
const LooseItem = preload("res://scripts/inventory/item_pickup.gd")
const FloorItems = preload("res://scripts/shooter/shooter_catalog.gd")
const Guns = preload("res://scripts/player/weapons/gun_catalog.gd")
const Items = preload("res://scripts/inventory/item_catalog.gd")
const WORLD := 1
## Separación (m) de lo que rodea al cuerpo, y cuántas cosas caben en cada vuelta.
const RING := 0.75
const PER_RING := 6
## Con qué fuerza saltan las cosas sueltas (m/s).
const TOSS := 1.6


## Le quita todo a `body` y lo deja en el suelo de `arena` durante `time` segundos. `first`,
## lo que llevaba en la mano, queda a sus pies. `loose`: como objetos con física, para los
## mapas donde no se recoge al pasar.
static func scatter(arena: Node3D, body: CharacterBody3D, first: StringName, time: float, lying: bool, loose := false) -> void:
	var spoils := _strip(body, first)
	var turn := randf() * TAU
	for i in spoils.size():
		var ring := (i - 1) / PER_RING + 1 if i > 0 else 0
		var way := Vector3.FORWARD.rotated(Vector3.UP, turn + TAU * i / PER_RING + ring * 0.5)
		if loose:
			_toss(arena, body, spoils[i], way, time)
		else:
			_lay(arena, body, spoils[i], way * RING * ring, time, lying)


## [{"id", "amount", "rounds", "points"}], lo de la mano primero.
static func _strip(body: CharacterBody3D, first: StringName) -> Array[Dictionary]:
	var spoils: Array[Dictionary] = []
	for id: StringName in body.inventory.items():
		var count: int = body.inventory.count(id)
		var rounds: int = body._weapons.rounds(id) if Guns.is_gun(id) else 0
		# Lo que se apila va junto; las armas, los botiquines y las mochilas, por separado.
		var piled: bool = Items.kind(id) == Items.Kind.SUPPLY and id != &"medkit"
		for i in 1 if piled else count:
			spoils.append({"id": id, "amount": count if piled else 1, "rounds": rounds, "points": -1.0})
		body.inventory.remove(id, count)
		if Guns.is_gun(id):
			body._weapons.set_rounds(id, 0)
	for piece in body.body_armor.pieces():
		spoils.append({"id": piece.id, "amount": 1, "rounds": 0, "points": piece.points})
	body.body_armor.clear()
	for i in spoils.size():
		if spoils[i].id == first:
			spoils.push_front(spoils.pop_at(i))
			break
	return spoils


static func _lay(arena: Node3D, body: CharacterBody3D, spoil: Dictionary, offset: Vector3, time: float, lying: bool) -> void:
	# En el suelo de las arenas las granadas son un paquete.
	var item := "grenades" if spoil.id == &"grenade" else String(spoil.id)
	if not FloorItems.ITEMS.has(StringName(item)):
		_toss(arena, body, spoil, offset, time)
		return
	var place: Variant = _floor(arena, body.global_position, offset)
	if place == null:
		return
	var pickup := Pickup.new()
	pickup.item = item
	pickup.dropped_ammo = spoil.rounds
	pickup.amount = spoil.amount
	pickup.points = spoil.points
	pickup.lying = lying
	pickup.position = arena.to_local(place)
	arena.add_child(pickup)
	pickup.expires = time


## Suelo a `offset` del cuerpo; si hay una pared o un hueco en medio, debajo de él.
static func _floor(arena: Node3D, from: Vector3, offset: Vector3) -> Variant:
	var space := arena.get_world_3d().direct_space_state
	var chest := from + Vector3.UP * 0.8
	var below: Variant = _ground(space, chest)
	if offset == Vector3.ZERO:
		return below
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, chest + offset * 1.2, WORLD, _bodies(arena))).is_empty():
		return below
	var place: Variant = _ground(space, chest + offset)
	if place == null or below == null or absf(place.y - below.y) > 1.0:
		return below
	return place


static func _ground(space: PhysicsDirectSpaceState3D, from: Vector3) -> Variant:
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 20.0, WORLD)
	# Ni los cuerpos ni las cosas sueltas son suelo.
	for i in 8:
		var hit := space.intersect_ray(query)
		if hit.is_empty() or hit.collider is StaticBody3D or hit.collider is CSGShape3D:
			return hit.get("position")
		query.exclude += [hit.rid]
	return null


static func _bodies(arena: Node3D) -> Array[RID]:
	return arena._bodies


static func _toss(arena: Node3D, body: CharacterBody3D, spoil: Dictionary, way: Vector3, time: float) -> void:
	var item: RigidBody3D = LooseItem.create(spoil.id, spoil.amount)
	item.points = spoil.points
	arena.add_child(item)
	item.global_position = body.global_position + Vector3.UP * 0.6 + way.normalized() * 0.3
	item.rotation.y = randf() * TAU
	item.lay_flat()
	item.linear_velocity = way.normalized() * TOSS + Vector3.UP * TOSS
	arena.get_tree().create_timer(time, false, true).timeout.connect(func() -> void:
		if is_instance_valid(item) and item != arena.player.held_object:
			item.queue_free())
