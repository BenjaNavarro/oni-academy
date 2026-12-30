extends Node3D
## Flecha o virote: vuela con peso, hay que apuntar por encima de lo que está lejos. Se clava
## donde da y ahí se queda un rato. Contra un cuerpo cuenta como una bala: el escudo la para,
## el Superreflejo la aparta y la cabeza duele más.

const Guns = preload("res://scripts/player/weapons/gun_catalog.gd")
const LIFE := 6.0
## Segundos que queda clavada.
const STUCK := 14.0
const SHAFT := Color("d8c49a")

var _velocity := Vector3.ZERO
var _shot: Dictionary
var _shooter: CharacterBody3D
var _mask := 1
var _landed: Callable
var _left := LIFE


## `shot`: daño, empuje, velocidad (`pace`) y largo (`length`).
func loose(shooter: CharacterBody3D, from: Vector3, to: Vector3, shot: Dictionary, mask: int, landed: Callable) -> void:
	_shooter = shooter
	_shot = shot
	_mask = mask
	_landed = landed
	top_level = true
	global_position = from
	_velocity = from.direction_to(to) * float(shot.pace)
	_face()
	add_child(shape(float(shot.get("length", 0.72))))


func _face() -> void:
	var way := _velocity.normalized()
	look_at(global_position + way, Vector3.UP if absf(way.y) < 0.99 else Vector3.RIGHT)


func _physics_process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		queue_free()
		return
	if _velocity == Vector3.ZERO:
		return
	_velocity += Vector3.DOWN * 9.8 * Guns.ARROW_DROP * delta
	var from := global_position
	var to := from + _velocity * delta
	var exclude: Array[RID] = []
	if is_instance_valid(_shooter):
		exclude.append(_shooter.get_rid())
	var query := PhysicsRayQueryParameters3D.create(from, to, _mask, exclude)
	query.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		global_position = to
		_face()
		return
	_strike(hit.collider, hit.position)


func _strike(target: Node3D, point: Vector3) -> void:
	var way := _velocity.normalized()
	var stopped: Variant = null
	if target.has_method(&"receive_shot"):
		stopped = target.receive_shot(way, point, _shot.damage, _shot.impulse, _shooter if is_instance_valid(_shooter) else null)
	elif target.has_method(&"take_damage"):
		target.take_damage(0.0, _shot.damage)
	if target is RigidBody3D:
		target.apply_impulse(way * float(_shot.impulse), point - target.global_position)
	if _landed.is_valid() and is_instance_valid(_shooter) and (target.has_method(&"receive_shot") or target.has_method(&"take_damage")):
		_landed.call(target)
	_velocity = Vector3.ZERO
	if stopped != null:
		# Rebotada en un escudo: no se queda clavada en el aire.
		queue_free()
		return
	_left = STUCK
	_stick(target, point - way * 0.12)


## Se queda en lo que golpeó: en un personaje, en el hueso más cercano.
func _stick(target: Node3D, at: Vector3) -> void:
	var facing := global_basis
	var holder := target
	var rig: Skeleton3D = target.get_node_or_null(^"visuals/mixamo_base/Armature/Skeleton3D")
	if rig:
		var closest := 0
		var least := INF
		for bone in rig.get_bone_count():
			var distance := at.distance_squared_to(rig.to_global(rig.get_bone_global_pose(bone).origin))
			if distance < least:
				least = distance
				closest = bone
		var pin := BoneAttachment3D.new()
		pin.bone_name = rig.get_bone_name(closest)
		rig.add_child(pin)
		pin.on_skeleton_update()
		holder = pin
	top_level = false
	reparent(holder)
	if holder != target:
		# El anclaje se va con ella.
		tree_exited.connect(holder.queue_free, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	global_transform = Transform3D(facing, at)


## Punta hacia -Z, con el centro a un tercio del astil por detrás de ella.
static func shape(length: float) -> Node3D:
	var arrow := Node3D.new()
	_piece(arrow, Vector3(0.011, 0.011, length), SHAFT, Vector3(0, 0, length * 0.2))
	var head := _piece(arrow, Vector3(0.026, 0.026, 0.05), Color("9fb0bd"), Vector3(0, 0, -length * 0.3 - 0.02))
	head.rotation.z = PI / 4.0
	for turn in 3:
		var feather := _piece(arrow, Vector3(0.004, 0.036, length * 0.16), Color("e4623c"), Vector3(0, 0, length * 0.58))
		feather.rotation.z = turn * TAU / 3.0
		feather.position += feather.basis.y * 0.018
	return arrow


static func _piece(parent: Node3D, size: Vector3, color: Color, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	part.mesh = mesh
	part.position = at
	parent.add_child(part)
	return part
