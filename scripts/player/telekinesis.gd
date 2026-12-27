extends RefCounted
## Telequinesis: habilidad de la mano secundaria. F sobre un objeto lejano lo levanta
## y lo mantiene flotando delante del personaje, donde mira la cámara; F lo suelta y
## G o el clic izquierdo lo lanzan hacia la mira. Mantenerlo y lanzarlo cuesta concentración.
## El objeto sigue siendo un cuerpo físico: choca con el escenario mientras flota.
## Cualquiera la tiene; en las arenas se puede mejorar.

const ArenaBall = preload("res://scripts/arena_ball.gd")
const ItemPickup = preload("res://scripts/inventory/item_pickup.gd")
const RagdollController = preload("res://scripts/ragdoll/ragdoll_controller.gd")

## Alcance desde el personaje (m), sin mejoras.
const RANGE := 14.0
## Masa máxima que se puede levantar (kg); la Fuerza no influye.
const MAX_MASS := 120.0
## Distancia a la que flota, entre estos límites según dónde estaba (m).
const HOLD_MIN := 2.2
const HOLD_MAX := 4.5
## Altura extra sobre la línea de mira, para no tapar la vista.
const HOLD_LIFT := 0.35
## Rapidez con que el objeto alcanza su punto (1/s) y velocidad máxima (m/s).
const FOLLOW := 7.0
const MAX_SPEED := 11.0
## Velocidad de lanzamiento de un objeto de hasta 10 kg (m/s); más pesado, más lento.
const THROW_SPEED := 17.0
## Concentración: por segundo sosteniendo (más por cada 25 kg) y al lanzar.
const HOLD_COST := 4.0
const THROW_COST := 16.0
## Concentración que se pierde al usarla sin nada en la mira.
const MISS_COST := 4.0
## Personajes: se sostienen por la cadera, con el resto del cuerpo colgando un poco.
const CHARACTER_THROW_SPEED := 12.0
const LIMB_GRAVITY := 0.25
const CHARACTER_HALO := 0.75
## Si el objeto queda atascado más lejos que esto de su punto, se pierde (m, s).
const LOSE_DISTANCE := 2.5
const LOSE_TIME := 0.6
## Grupo y metadato que marcan el objeto sostenido.
const GROUP := &"telekinesis_held"

## Lo que cambia su nivel (una fila de ability_catalog.gd). Vacío, los valores de arriba.
var upgrade := {}
var held: RigidBody3D
## Personaje al que pertenece `held` (su cadera), o null si es un objeto.
var character: CharacterBody3D
var _last_error := INF
var _distance := HOLD_MIN
var _saved_gravity := 1.0
var _saved_angular_damp := 0.0
var _stuck := 0.0
var _halo: Node3D


## Objeto o personaje que se puede levantar bajo la mira: rayo desde la cámara hasta donde
## alcanza el personaje. Devuelve null si no hay ninguno.
static func find(player: CharacterBody3D, camera: Camera3D) -> PhysicsBody3D:
	if camera == null:
		return null
	var from := camera.global_position
	var dir := -camera.global_basis.z
	var reach: float = player._tk.reach()
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * (reach + from.distance_to(player.global_position)))
	query.collision_mask = player.collision_mask | ArenaBall.LAYER | ItemPickup.LAYER | RagdollController.RAGDOLL_LAYER
	query.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return null
	var body: PhysicsBody3D = _character_of(hit.collider)
	if body == null:
		body = hit.collider as RigidBody3D
		if not can_lift(body):
			return null
	elif body == player or not body.can_be_lifted():
		return null
	if body.global_position.distance_to(player.global_position) > reach:
		return null
	return body


## De pie se toca la cápsula del personaje; derribado, una pieza de su ragdoll.
static func _character_of(node: Node) -> CharacterBody3D:
	while node:
		if node is CharacterBody3D and node.is_in_group(&"characters") and node.has_method(&"telekinesis_lift"):
			return node
		node = node.get_parent()
	return null


## Punto donde marcar en pantalla lo que se puede levantar.
static func mark_point(target: PhysicsBody3D) -> Vector3:
	if target is CharacterBody3D:
		var hips: RigidBody3D = target._ragdoll.body_for("mixamorig_Hips")
		return hips.global_position if hips else target.to_global(Vector3.UP * 1.1)
	return target.global_position


static func can_lift(body: RigidBody3D) -> bool:
	return body != null and not body.freeze and body.mass <= MAX_MASS \
		and not body.has_meta(&"_carried_by") and not body.is_in_group(GROUP)


## Hasta dónde alcanza (m).
func reach() -> float:
	return float(upgrade.get("range", RANGE))


## Punto donde flota: delante del pecho, en la dirección de la mira.
func hold_point(chest: Vector3, aim: Vector3) -> Vector3:
	return chest + aim * _distance + Vector3.UP * HOLD_LIFT


func grab(body: RigidBody3D, chest: Vector3) -> void:
	if held:
		release()
	held = body
	_distance = clampf(chest.distance_to(body.global_position), HOLD_MIN, HOLD_MAX)
	_saved_gravity = body.gravity_scale
	_saved_angular_damp = body.angular_damp
	body.gravity_scale = 0.0
	body.angular_damp = maxf(body.angular_damp, 3.0)
	body.sleeping = false
	body.add_to_group(GROUP)
	_stuck = 0.0
	_last_error = INF
	_add_halo()


## Levanta a un personaje. Devuelve false si ahora no se puede.
func grab_character(target: CharacterBody3D, chest: Vector3) -> bool:
	release()
	var hips: RigidBody3D = target.telekinesis_lift()
	if hips == null:
		return false
	character = target
	for body in target._ragdoll.bodies():
		body.gravity_scale = LIMB_GRAVITY
		body.sleeping = false
	grab(hips, chest)
	_saved_gravity = 1.0
	return true


## Lleva el objeto a su punto. Devuelve false si se perdió (atascado o destruido).
func tick(chest: Vector3, aim: Vector3, delta: float) -> bool:
	if not is_instance_valid(held) or not held.is_inside_tree():
		release()
		return false
	var goal := hold_point(chest, aim)
	var error := goal - held.global_position
	# Traerlo desde lejos lleva su tiempo: solo cuenta si no se acerca.
	var approaching := error.length() < _last_error - 0.5 * delta
	_last_error = error.length()
	_stuck = _stuck + delta if error.length() > LOSE_DISTANCE and not approaching else 0.0
	if _stuck > LOSE_TIME:
		release()
		return false
	held.sleeping = false
	# Velocidad hacia el punto, con un leve vaivén para que se note que flota.
	var wanted := (error * FOLLOW).limit_length(MAX_SPEED)
	wanted.y += sin(Time.get_ticks_msec() * 0.004) * 0.08
	var push := (wanted - held.linear_velocity) * minf(1.0, delta * 12.0)
	if is_instance_valid(character):
		# Mover todas las piezas a la vez evita que las articulaciones tiren de la cadera.
		for body in character._ragdoll.bodies():
			body.linear_velocity += push
	else:
		held.linear_velocity += push
	if _halo:
		# Sigue al objeto sin heredar su giro; los anillos rotan a su ritmo.
		_halo.global_position = held.global_position
		_halo.rotate_y(delta * 2.0)
	return true


## Concentración por segundo para sostener el objeto actual.
func hold_cost() -> float:
	if not is_instance_valid(held):
		return 0.0
	var mass: float = character._ragdoll.total_mass() if is_instance_valid(character) else held.mass
	return HOLD_COST * (1.0 + mass / 25.0) * float(upgrade.get("cost", 1.0))


## Concentración que cuesta lanzarlo.
func throw_cost() -> float:
	return THROW_COST * float(upgrade.get("cost", 1.0))


## Lanza el objeto hacia `target` (global).
func throw(target: Vector3) -> void:
	if not is_instance_valid(held):
		return
	var body := held
	var thrown := character
	release()
	var dir := body.global_position.direction_to(target)
	var power := float(upgrade.get("throw", 1.0))
	if is_instance_valid(thrown):
		for piece in thrown._ragdoll.bodies():
			piece.linear_velocity = dir * CHARACTER_THROW_SPEED * power
		return
	var speed := THROW_SPEED * power / maxf(1.0, sqrt(body.mass / 10.0))
	body.linear_velocity = dir * speed


func release() -> void:
	if is_instance_valid(held):
		held.gravity_scale = _saved_gravity
		held.angular_damp = _saved_angular_damp
		held.remove_from_group(GROUP)
		held.sleeping = false
	if is_instance_valid(character):
		for body in character._ragdoll.bodies():
			body.gravity_scale = 1.0
		character.telekinesis_drop()
	character = null
	if is_instance_valid(_halo):
		_halo.queue_free()
	_halo = null
	held = null
	_stuck = 0.0


## Aura turquesa alrededor del objeto sostenido: dos anillos que giran y una luz.
func _add_halo() -> void:
	var size := CHARACTER_HALO if character else 0.3
	for child in held.get_children():
		var shape := child as CollisionShape3D
		if shape and shape.shape:
			var aabb := shape.shape.get_debug_mesh().get_aabb()
			size = maxf(size, aabb.size.length() * 0.5)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(0.35, 0.9, 1.0, 0.75)
	_halo = MeshInstance3D.new()
	_halo.name = "TelekinesisHalo"
	held.add_child(_halo)
	_halo.top_level = true
	for tilt in [0.5, -0.9]:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = size * 0.95
		torus.outer_radius = size * 0.95 + 0.035
		torus.material = mat
		ring.mesh = torus
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.rotation = Vector3(tilt, 0, tilt * 0.4)
		_halo.add_child(ring)
	var light := OmniLight3D.new()
	light.light_color = Color(0.4, 0.9, 1.0)
	light.light_energy = 0.9
	light.omni_range = size * 3.0
	_halo.add_child(light)
