extends Node
## Ragdoll reutilizable para cualquier personaje con esqueleto Mixamo (jugador o NPC).
## Usa RigidBody3D normales, con tamaños en metros, dentro de un nodo SIN escala. Así
## no depende de cómo el motor trate un esqueleto escalado (el modelo viene en cm con
## el Armature a 0.01). Cada frame, los cuerpos mueven los huesos del esqueleto.
## Los cuerpos se crean al empezar, con la pose que tenga el personaje en ese momento.
##
## Músculos: con `muscle_strength` > 0, cada articulación lleva su giro relativo hacia
## la pose del inicio, así que el cuerpo cae con forma en vez de desplomarse. Con 0 el
## ragdoll es pasivo, como al morir. No mantiene el equilibrio. `set_tone` afloja o
## tensa una parte, y `aim_bone` la dirige hacia un punto del mundo en vez de la pose.
##
## Cuerpos: las piezas chocan con el escenario, los objetos sueltos, las piezas de otros
## personajes y el bulto de quien está de pie (BodyCore), nunca con las propias. Un objeto suelto solo nota el peso del
## caído si su máscara incluye RAGDOLL_LAYER.
##
## Necesita Jolt Physics (project.godot): con Godot Physics, las articulaciones
## entran en resonancia al golpear el suelo y el ragdoll sale disparado.
##
## Uso: add_child(controller); controller.setup(skeleton, animation_player)
##      controller.start(velocidad_heredada, impulso, hueso, músculos)
##      controller.strike(velocidad, punto)  # golpe localizado
##      controller.stop(tiempo_de_mezcla)  # vuelve a la animación

signal started
signal stopped

## Capa física propia. Las piezas de un mismo cuerpo no chocan entre sí, para que los
## miembros no se enganchen; con las de otro personaje, sí.
const RAGDOLL_LAYER := 1 << 3
const WORLD_MASK := 1
const BodyCore = preload("res://scripts/ragdoll/body_core.gd")
const PIECE_MASK := WORLD_MASK | RAGDOLL_LAYER | BodyCore.LAYER
## Contactos que recuerda cada pieza por paso (ver pressing_bodies).
const PIECE_CONTACTS := 6

## hueso -> { end: hueso donde termina el segmento, mass, radius (m), swing/twist (°) }
## El padre físico es el ancestro más cercano de esta tabla (lo resuelve _nearest_body).
## Sin dedos, cuello ni punta de pie: 16 cuerpos por personaje.
const BONES := {
	"mixamorig_Hips": {"end": "mixamorig_Spine", "mass": 12.0, "radius": 0.14},
	"mixamorig_Spine": {"end": "mixamorig_Spine2", "mass": 8.0, "radius": 0.13, "swing": 20.0, "twist": 15.0},
	"mixamorig_Spine2": {"end": "mixamorig_Neck", "mass": 10.0, "radius": 0.14, "swing": 25.0, "twist": 20.0},
	"mixamorig_Head": {"end": "mixamorig_HeadTop_End", "mass": 5.0, "radius": 0.10, "swing": 45.0, "twist": 40.0},
	"mixamorig_LeftArm": {"end": "mixamorig_LeftForeArm", "mass": 3.0, "radius": 0.05, "swing": 70.0, "twist": 40.0},
	"mixamorig_LeftForeArm": {"end": "mixamorig_LeftHand", "mass": 2.0, "radius": 0.04, "swing": 60.0, "twist": 30.0},
	"mixamorig_LeftHand": {"end": "mixamorig_LeftHandMiddle1", "mass": 0.8, "radius": 0.04, "swing": 40.0, "twist": 20.0},
	"mixamorig_RightArm": {"end": "mixamorig_RightForeArm", "mass": 3.0, "radius": 0.05, "swing": 70.0, "twist": 40.0},
	"mixamorig_RightForeArm": {"end": "mixamorig_RightHand", "mass": 2.0, "radius": 0.04, "swing": 60.0, "twist": 30.0},
	"mixamorig_RightHand": {"end": "mixamorig_RightHandMiddle1", "mass": 0.8, "radius": 0.04, "swing": 40.0, "twist": 20.0},
	"mixamorig_LeftUpLeg": {"end": "mixamorig_LeftLeg", "mass": 7.0, "radius": 0.08, "swing": 60.0, "twist": 25.0},
	"mixamorig_LeftLeg": {"end": "mixamorig_LeftFoot", "mass": 4.0, "radius": 0.06, "swing": 75.0, "twist": 10.0},
	"mixamorig_LeftFoot": {"end": "mixamorig_LeftToeBase", "mass": 1.5, "radius": 0.05, "swing": 30.0, "twist": 15.0},
	"mixamorig_RightUpLeg": {"end": "mixamorig_RightLeg", "mass": 7.0, "radius": 0.08, "swing": 60.0, "twist": 25.0},
	"mixamorig_RightLeg": {"end": "mixamorig_RightFoot", "mass": 4.0, "radius": 0.06, "swing": 75.0, "twist": 10.0},
	"mixamorig_RightFoot": {"end": "mixamorig_RightToeBase", "mass": 1.5, "radius": 0.05, "swing": 30.0, "twist": 15.0},
}

var skeleton: Skeleton3D
var animation_player: AnimationPlayer
var is_active := false
## Medir las separaciones solo al depurar articulaciones.
var debug_spread := false

## Fuerza de los músculos, 0..1. Se puede cambiar durante el ragdoll.
var muscle_strength := 0.0
## Con fuerza 1: rapidez con que un músculo corrige el ángulo (1/s), y cuánto de la
## velocidad pedida impone por segundo (1/s). Más alto = más rígido.
const MUSCLE_RATE := 30.0
const MUSCLE_RESPONSE := 60.0
## Velocidad angular máxima que pide un músculo (rad/s).
const MUSCLE_MAX_SPIN := 30.0
## Velocidades máximas de cada pieza (m/s y rad/s); ver _limit_speeds.
const MAX_LINEAR_SPEED := 20.0
const MAX_ANGULAR_SPEED := 30.0
## Cada pieza hereda el movimiento que llevaba en la animación, hasta estos límites
## (m/s y rad/s): una pierna que daba un paso sigue dándolo al caer.
const MAX_LIMB_SPEED := 5.0
const MAX_LIMB_SPIN := 12.0
## Golpe localizado: distancia (m) a la que ya se nota mucho menos, y parte que recibe
## incluso la pieza más lejana.
const STRIKE_REACH := 0.4
const STRIKE_REST := 0.12

var _container: Node3D
## Por hueso simulado: { "idx": int, "body": RigidBody3D, "parent": RigidBody3D,
## "rest": Quaternion (rotación respecto del padre al empezar), "inertia": float,
## "center" y "axis": Vector3 (locales), "velocity" y "spin": las que llevaba en la
## animación, "tone": float, "aim": Vector3 }, padre → hijo.
var _entries: Array[Dictionary] = []
## Mezcla de vuelta a la animación al terminar (ver stop).
var _blend: PoseBlend
## Modificadores del esqueleto apagados durante el ragdoll, para reactivarlos.
var _paused_modifiers: Array[SkeletonModifier3D] = []
## Últimas dos poses dibujadas (en ejes del esqueleto) de los huesos que importan, con
## los modificadores ya aplicados: fuera de skeleton_updated el esqueleto devuelve la
## animación sin ellos, y el cuerpo saltaría a otra pose al caer.
var _drawn := {}
var _drawn_before := {}
var _drawn_frame := -1
var _drawn_gap := 0.0
var _tracked: PackedInt32Array = []


func setup(target_skeleton: Skeleton3D, target_animation_player: AnimationPlayer = null) -> void:
	skeleton = target_skeleton
	animation_player = target_animation_player
	set_process(false)
	set_physics_process(false)
	_blend = PoseBlend.new()
	_blend.name = "RagdollBlend"
	skeleton.add_child(_blend)
	for bone_name in BONES:
		for idx in [_find_bone(bone_name), _find_bone(BONES[bone_name]["end"])]:
			if idx >= 0 and not _tracked.has(idx):
				_tracked.append(idx)
	skeleton.skeleton_updated.connect(_remember_pose)


func _remember_pose() -> void:
	if is_active:
		return
	# Varias actualizaciones en el mismo cuadro son la misma pose.
	if Engine.get_process_frames() != _drawn_frame:
		_drawn_frame = Engine.get_process_frames()
		_drawn_before = _drawn
		_drawn_gap = get_process_delta_time()
		_drawn = {}
	for idx in _tracked:
		_drawn[idx] = skeleton.get_bone_global_pose(idx)


## Cuerpo físico de un hueso (p. ej. "mixamorig_Hips"), o null.
func body_for(bone_name: String) -> RigidBody3D:
	return _entry_for(bone_name).get("body")


func _entry_for(bone_name: String) -> Dictionary:
	var idx := _find_bone(bone_name)
	for entry in _entries:
		if entry["idx"] == idx:
			return entry
	return {}


## Fuerza de una parte respecto de `muscle_strength`: 0 la deja suelta.
func set_tone(bone_names: Array, tone: float) -> void:
	for bone_name in bone_names:
		var entry := _entry_for(bone_name)
		if entry:
			entry["tone"] = tone


## El músculo lleva el hueso a apuntar hacia `direction` (global) en vez de a su pose.
## Con Vector3.ZERO vuelve a la pose.
func aim_bone(bone_name: String, direction: Vector3) -> void:
	var entry := _entry_for(bone_name)
	if entry:
		entry["aim"] = direction.normalized()


## Golpe en `at` (global) que cambia en `velocity` la velocidad del centro de masas.
## Lo que está cerca del punto sale primero y arrastra al resto por las articulaciones:
## en la cadera barre las piernas y dobla el tronco; en el pecho lo tumba de espaldas.
func strike(velocity: Vector3, at: Vector3, reach := STRIKE_REACH) -> void:
	var weights := PackedFloat32Array()
	var mean := 0.0
	for entry in _entries:
		var far := _center_of(entry).distance_to(at) / reach
		var weight := STRIKE_REST + exp(-far * far)
		weights.append(weight)
		mean += weight * (entry["body"] as RigidBody3D).mass
	mean /= maxf(total_mass(), 0.001)
	for i in _entries.size():
		(_entries[i]["body"] as RigidBody3D).linear_velocity += velocity * weights[i] / mean


## Objetos sueltos en contacto con el cuerpo. El valor es verdadero si alguna pieza lo
## tiene encima, y no solo al lado.
func loose_contacts() -> Dictionary:
	var result := {}
	for entry in _entries:
		var state := PhysicsServer3D.body_get_direct_state((entry["body"] as RigidBody3D).get_rid())
		for i in state.get_contact_count():
			var other := state.get_contact_collider_object(i) as RigidBody3D
			if other and not other.collision_layer & RAGDOLL_LAYER:
				# La normal va del otro cuerpo hacia la pieza.
				result[other] = result.get(other, false) or state.get_contact_local_normal(i).y < -0.35
	return result


func bodies() -> Array[RigidBody3D]:
	var result: Array[RigidBody3D] = []
	for entry in _entries:
		result.append(entry["body"])
	return result


func total_mass() -> float:
	var mass := 0.0
	for entry in _entries:
		mass += (entry["body"] as RigidBody3D).mass
	return mass


## Velocidad del centro de masas (m/s).
func center_velocity() -> Vector3:
	var total := Vector3.ZERO
	for entry in _entries:
		var body: RigidBody3D = entry["body"]
		total += body.linear_velocity * body.mass
	return total / maxf(total_mass(), 0.001)


## Centro de masas (global): lo que de verdad cae y pesa, no la cadera.
func center_of_mass() -> Vector3:
	var total := Vector3.ZERO
	for entry in _entries:
		total += _center_of(entry) * (entry["body"] as RigidBody3D).mass
	return total / maxf(total_mass(), 0.001)


func _center_of(entry: Dictionary) -> Vector3:
	return (entry["body"] as RigidBody3D).global_transform * (entry["center"] as Vector3)


## Extremo del hueso (la muñeca del antebrazo, el cuello del pecho), global.
func tip_of(bone_name: String) -> Vector3:
	var entry := _entry_for(bone_name)
	return (entry["body"] as RigidBody3D).global_transform * (entry["center"] * 2.0) if entry else Vector3.ZERO


## Velocidad media de los cuerpos, ponderada por su masa (m/s).
func average_speed() -> float:
	var total := 0.0
	var mass := 0.0
	for entry in _entries:
		var body: RigidBody3D = entry["body"]
		total += body.linear_velocity.length() * body.mass
		mass += body.mass
	return total / maxf(mass, 0.001)


## Ángulo medio (rad) entre cada articulación y su pose del inicio.
func average_pose_error() -> float:
	var total := 0.0
	var count := 0
	for entry in _entries:
		if entry["parent"] == null:
			continue
		var parent: RigidBody3D = entry["parent"]
		var body: RigidBody3D = entry["body"]
		var relative := parent.global_basis.get_rotation_quaternion().inverse() * body.global_basis.get_rotation_quaternion()
		total += relative.angle_to(entry["rest"])
		count += 1
	return total / maxi(count, 1)


func body_count() -> int:
	return _entries.size()


## Pasa el cuerpo a ragdoll. `inherited_velocity` es la velocidad del personaje al
## morir; `impulse` (opcional) se aplica a `impulse_bone` para un golpe direccional.
func start(inherited_velocity := Vector3.ZERO, impulse := Vector3.ZERO, impulse_bone := "mixamorig_Hips", muscles := 0.0) -> void:
	if is_active:
		return
	if skeleton == null:
		push_warning("RagdollController: no hay Skeleton3D.")
		return
	_build()
	if _entries.is_empty():
		push_warning("RagdollController: no hay huesos físicos; no se puede iniciar.")
		return
	is_active = true
	muscle_strength = muscles
	_blend.weight = 0.0
	_pause_modifiers()
	if animation_player:
		animation_player.active = false
	for entry in _entries:
		var body: RigidBody3D = entry["body"]
		body.linear_velocity = inherited_velocity + entry["velocity"]
		body.angular_velocity = entry["spin"]
		if impulse != Vector3.ZERO and skeleton.get_bone_name(entry["idx"]) == impulse_bone:
			body.apply_central_impulse(impulse)
	set_process(true)
	set_physics_process(true)
	started.emit()
	if debug_spread:
		_log_spread()


## Devuelve el control a la animación. Con `blend_time` > 0, la pose del ragdoll se
## funde con la animación durante ese tiempo en vez de saltar de golpe.
func stop(blend_time := 0.0) -> void:
	if not is_active:
		return
	is_active = false
	set_process(false)
	set_physics_process(false)
	if blend_time > 0.0:
		_blend.capture(skeleton, blend_time)
		_draw_after_blend()
	_resume_modifiers()
	_clear()
	if animation_player:
		animation_player.active = true
	stopped.emit()


## Cada frame los huesos copian el giro de sus cuerpos, y solo la cadera también la
## posición. Las articulaciones físicas ceden si algo tira de una pieza (por ejemplo,
## alguien que camina sobre el caído): copiar ese estirón separaba el modelo en trozos,
## y no se corregía al levantarse porque las animaciones solo reponen los giros.
## Los huesos sin cuerpo (cuello, dedos, punta del pie) siguen a su padre.
func _process(_delta: float) -> void:
	var skeleton_world := skeleton.global_transform
	var to_skeleton := skeleton_world.affine_inverse()
	var rotation_to_skeleton := skeleton_world.basis.orthonormalized().inverse()
	for entry in _entries:
		var idx: int = entry["idx"]
		var world_pose: Transform3D = (entry["body"] as RigidBody3D).global_transform
		var turn := rotation_to_skeleton * world_pose.basis.orthonormalized()
		if entry["parent"] == null:
			skeleton.set_bone_global_pose(idx, Transform3D(turn, to_skeleton * world_pose.origin))
			continue
		# Van de padre a hijo: el padre ya tiene su pose de este frame.
		var above := skeleton.get_bone_global_pose(skeleton.get_bone_parent(idx)).basis.orthonormalized()
		skeleton.set_bone_pose_rotation(idx, (above.inverse() * turn).get_rotation_quaternion())


## Músculos: cada articulación lleva su velocidad angular relativa hacia la que la
## devuelve a la pose del inicio. Se hace en velocidades, no con pares: el solver de
## las articulaciones lo absorbe sin oscilar, aunque un miembro arrastre a otros.
func _physics_process(delta: float) -> void:
	_limit_speeds()
	if muscle_strength <= 0.0:
		return
	var rate := MUSCLE_RATE * muscle_strength
	var blend := 1.0 - exp(-MUSCLE_RESPONSE * muscle_strength * delta)
	for entry in _entries:
		var parent: RigidBody3D = entry["parent"]
		if parent == null:
			continue
		var body: RigidBody3D = entry["body"]
		var tone: float = entry["tone"]
		if tone <= 0.0:
			continue
		var turn := body.global_basis.get_rotation_quaternion()
		var error: Quaternion
		if (entry["aim"] as Vector3).is_zero_approx():
			error = parent.global_basis.get_rotation_quaternion() * (entry["rest"] as Quaternion) * turn.inverse()
		else:
			error = Quaternion(turn * (entry["axis"] as Vector3), entry["aim"])
		if error.w < 0.0:
			error = -error
		var angle := 2.0 * acos(clampf(error.w, -1.0, 1.0))
		var axis := Vector3(error.x, error.y, error.z)
		var correction := axis.normalized() * angle if axis.length_squared() > 1e-10 else Vector3.ZERO
		var spin := body.angular_velocity - parent.angular_velocity
		var wanted := (correction * rate * tone).limit_length(MUSCLE_MAX_SPIN)
		body.angular_velocity = parent.angular_velocity + spin.lerp(wanted, minf(blend * tone, 1.0))


## Freno de seguridad: ningún golpe del juego pide más que esto, así que una pieza
## más rápida es un error del solver y se recorta.
func _limit_speeds() -> void:
	for entry in _entries:
		var body: RigidBody3D = entry["body"]
		if body.linear_velocity.length_squared() > MAX_LINEAR_SPEED * MAX_LINEAR_SPEED:
			body.linear_velocity = body.linear_velocity.limit_length(MAX_LINEAR_SPEED)
		if body.angular_velocity.length_squared() > MAX_ANGULAR_SPEED * MAX_ANGULAR_SPEED:
			body.angular_velocity = body.angular_velocity.limit_length(MAX_ANGULAR_SPEED)


func _pause_modifiers() -> void:
	_paused_modifiers.clear()
	for child in skeleton.get_children():
		var modifier := child as SkeletonModifier3D
		# Las medidas del cuerpo (body_shape.gd) valen también tirado: siguen, y las primeras.
		if modifier and modifier != _blend and modifier.active and not modifier.has_meta(&"keep_with_ragdoll") and not modifier.has_meta(&"shapes_body"):
			modifier.active = false
			_paused_modifiers.append(modifier)


## Los modificadores que siguen activos con el ragdoll colocan cosas sobre los huesos
## (equipo, objeto en la mano), así que van después de la mezcla: antes de ella leerían
## la animación de pie mientras el cuerpo todavía se dibuja en el suelo.
func _draw_after_blend() -> void:
	for child in skeleton.get_children():
		if child.has_meta(&"keep_with_ragdoll"):
			skeleton.move_child(child, -1)


func _resume_modifiers() -> void:
	for modifier in _paused_modifiers:
		if is_instance_valid(modifier):
			modifier.active = true
	_paused_modifiers.clear()


func _clear() -> void:
	_entries.clear()
	if _container:
		_container.queue_free()
		_container = null


func _build() -> void:
	_clear()
	_container = Node3D.new()
	_container.name = "RagdollBodies"
	_container.top_level = true # ignora la escala y posición del personaje
	add_child(_container)
	_container.global_transform = Transform3D.IDENTITY

	var skeleton_world := skeleton.global_transform
	var capsules := get_tree().get_nodes_in_group(&"characters").filter(func(node: Node) -> bool: return node is CharacterBody3D and node.has_node(^"BodyCore"))
	# El bulto propio tarda un paso en apagarse: que no empuje a sus piezas.
	var own_core := get_parent().get_node_or_null(^"BodyCore")
	if own_core:
		capsules.append(own_core)
	var body_by_bone := {}
	var pending_joints: Array[Dictionary] = []
	for bone_name in BONES:
		var spec: Dictionary = BONES[bone_name]
		var idx := _find_bone(bone_name)
		var end_idx := _find_bone(spec["end"])
		if idx < 0 or end_idx < 0:
			push_warning("RagdollController: falta el hueso %s o %s." % [bone_name, spec["end"]])
			continue
		var bone_world := skeleton_world * _pose_of(idx)
		var to_end := (skeleton_world * _pose_of(end_idx)).origin - bone_world.origin
		var length := to_end.length()
		if length < 0.005:
			continue
		var rotation := bone_world.basis.orthonormalized()
		var radius: float = spec["radius"]

		var body := RigidBody3D.new()
		body.name = "Physical_" + bone_name.trim_prefix("mixamorig_")
		body.mass = spec["mass"]
		body.linear_damp = 0.1
		body.angular_damp = 3.0
		body.collision_layer = RAGDOLL_LAYER
		body.collision_mask = PIECE_MASK
		body.max_contacts_reported = PIECE_CONTACTS
		for other: PhysicsBody3D in body_by_bone.values() + capsules:
			body.add_collision_exception_with(other)
		_container.add_child(body)
		body.global_transform = Transform3D(rotation, bone_world.origin)

		# Cápsula a lo largo del hueso, desde su origen hasta el hueso final (en metros).
		var direction_local := rotation.inverse() * to_end.normalized()
		var shape := CapsuleShape3D.new()
		shape.radius = radius
		shape.height = maxf(length, radius * 2.0 + 0.01)
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.transform = Transform3D(Basis(Quaternion(Vector3.UP, direction_local)), direction_local * length * 0.5)
		body.add_child(collider)

		body_by_bone[idx] = body
		var parent_body := _nearest_body(idx, body_by_bone)
		var rest := Quaternion.IDENTITY
		if parent_body:
			rest = parent_body.global_basis.get_rotation_quaternion().inverse() * body.global_basis.get_rotation_quaternion()
		# Inercia aproximada de la cápsula (igual en todos los ejes): basta para que el
		# músculo dé la misma respuesta a un brazo y al torso.
		var inertia: float = body.mass * (length * length / 12.0 + radius * radius / 4.0)
		_entries.append({"idx": idx, "body": body, "parent": parent_body, "rest": rest, "inertia": inertia,
			"center": direction_local * length * 0.5, "axis": direction_local, "tone": 1.0, "aim": Vector3.ZERO,
			"velocity": _limb_velocity(idx, end_idx), "spin": _limb_spin(idx)})
		if parent_body and spec.has("swing"):
			pending_joints.append({"parent": parent_body, "child": body, "origin": bone_world.origin,
				"axis": to_end.normalized(), "swing": spec["swing"], "twist": spec["twist"]})

	for data in pending_joints:
		_make_joint(data)



## Pose dibujada del hueso, o la de la animación si todavía no se dibujó ninguna.
func _pose_of(idx: int) -> Transform3D:
	return _drawn[idx] if _drawn.has(idx) else skeleton.get_bone_global_pose(idx)


## Velocidad (global, m/s) del medio del hueso por la animación, sin la del personaje.
func _limb_velocity(idx: int, end_idx: int) -> Vector3:
	if _drawn_gap <= 0.0 or not (_drawn_before.has(idx) and _drawn_before.has(end_idx)):
		return Vector3.ZERO
	var now := (_pose_of(idx).origin + _pose_of(end_idx).origin) * 0.5
	var before: Vector3 = (_drawn_before[idx].origin + _drawn_before[end_idx].origin) * 0.5
	return (skeleton.global_basis * (now - before) / _drawn_gap).limit_length(MAX_LIMB_SPEED)


func _limb_spin(idx: int) -> Vector3:
	if _drawn_gap <= 0.0 or not _drawn_before.has(idx):
		return Vector3.ZERO
	var turn := _pose_of(idx).basis.get_rotation_quaternion() * (_drawn_before[idx] as Transform3D).basis.get_rotation_quaternion().inverse()
	if turn.w < 0.0:
		turn = -turn
	var angle := turn.get_angle()
	if angle < 0.001:
		return Vector3.ZERO
	return (skeleton.global_basis.orthonormalized() * turn.get_axis() * angle / _drawn_gap).limit_length(MAX_LIMB_SPIN)


## Joint cónico en el origen del hueso hijo. Su eje de torsión es X, así que se orienta
## a lo largo del hueso.
func _make_joint(data: Dictionary) -> void:
	var joint := ConeTwistJoint3D.new()
	_container.add_child(joint)
	joint.global_transform = Transform3D(Basis(Quaternion(Vector3.RIGHT, data["axis"])), data["origin"])
	joint.swing_span = deg_to_rad(data["swing"])
	joint.twist_span = deg_to_rad(data["twist"])
	joint.node_a = joint.get_path_to(data["parent"])
	joint.node_b = joint.get_path_to(data["child"])


## Cuerpo del ancestro más cercano (por jerarquía de huesos) que ya tenga cuerpo.
func _nearest_body(idx: int, body_by_bone: Dictionary) -> RigidBody3D:
	var parent := skeleton.get_bone_parent(idx)
	while parent >= 0:
		if body_by_bone.has(parent):
			return body_by_bone[parent]
		parent = skeleton.get_bone_parent(parent)
	return null


## Godot importa "mixamorig:Hips" como "mixamorig_Hips"; se aceptan ambos nombres.
func _find_bone(bone_name: String) -> int:
	var idx := skeleton.find_bone(bone_name)
	if idx < 0:
		idx = skeleton.find_bone(bone_name.replace("mixamorig_", "mixamorig:"))
	return idx


## DEPURACIÓN: imprime cuánto se alejan los cuerpos de la cadera (m) durante 2 s.
## En un ragdoll sano la separación máxima ronda 1 m y se estabiliza.
func _log_spread() -> void:
	for step in 6:
		await get_tree().create_timer(0.35).timeout
		if _entries.is_empty():
			return
		var hips: RigidBody3D = _entries[0]["body"]
		var worst := 0.0
		var worst_name := ""
		for entry in _entries:
			var body: RigidBody3D = entry["body"]
			var d := body.global_position.distance_to(hips.global_position)
			if d > worst:
				worst = d
				worst_name = body.name
		print("[Ragdoll] t=%.2fs cadera=%s separación máx.=%.2f m (%s)" % [(step + 1) * 0.35, hips.global_position.snapped(Vector3.ONE * 0.01), worst, worst_name])


## Funde la última pose del ragdoll con la animación. Corre después de la animación,
## como cualquier modificador del esqueleto, y su peso baja de 1 a 0.
class PoseBlend extends SkeletonModifier3D:
	var weight := 0.0
	var _duration := 0.3
	var _poses: Array[Transform3D] = []
	## Huesos raíz: su pose está en ejes del esqueleto, que se mueve con el personaje,
	## así que se guardan en coordenadas globales.
	var _roots := {}

	func capture(target: Skeleton3D, duration: float) -> void:
		_duration = duration
		weight = 1.0
		_poses.clear()
		_roots.clear()
		var skeleton_world := target.global_transform
		for i in target.get_bone_count():
			_poses.append(target.get_bone_pose(i))
			if target.get_bone_parent(i) < 0:
				_roots[i] = skeleton_world * target.get_bone_global_pose(i)

	func _process_modification_with_delta(delta: float) -> void:
		if weight <= 0.0:
			return
		var target := get_skeleton()
		if target == null or _poses.size() != target.get_bone_count():
			weight = 0.0
			return
		var to_skeleton := target.global_transform.affine_inverse()
		var t := smoothstep(0.0, 1.0, weight)
		for i in _poses.size():
			var saved: Transform3D = _roots[i] if _roots.has(i) else _poses[i]
			if _roots.has(i):
				saved = to_skeleton * saved
			var animated := target.get_bone_pose(i)
			var blended := animated.basis.get_rotation_quaternion().slerp(saved.basis.orthonormalized().get_rotation_quaternion(), t)
			# Lo que mide cada hueso no cambia al levantarse: solo la cadera viaja.
			var origin := animated.origin.lerp(saved.origin, t) if _roots.has(i) else animated.origin
			target.set_bone_pose(i, Transform3D(Basis(blended).scaled(animated.basis.get_scale()), origin))
		weight = maxf(0.0, weight - delta / maxf(_duration, 0.001))
