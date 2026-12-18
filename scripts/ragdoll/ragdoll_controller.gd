extends Node
## Ragdoll reutilizable para cualquier personaje con esqueleto Mixamo (jugador o NPC).
## Usa RigidBody3D normales, con tamaños en metros, dentro de un nodo SIN escala. Así
## no depende de cómo el motor trate un esqueleto escalado (el modelo viene en cm con
## el Armature a 0.01). Cada frame, los cuerpos mueven los huesos del esqueleto.
## Los cuerpos se crean al morir, con la pose que tenga el personaje en ese momento.
## Esta primera versión es pasiva; los músculos (reacciones, tambaleo) vendrán después.
##
## Uso: add_child(controller); controller.setup(skeleton, animation_player)
##      controller.start(velocidad_heredada)

signal started
signal stopped

## Capa física propia: choca solo con el mundo (capa 1). No choca con la cápsula del
## personaje ni consigo mismaWAs, así que los miembros no se enganchan entre sí.
const RAGDOLL_LAYER := 1 << 3
const WORLD_MASK := 1

## hueso -> { end: hueso donde termina el segwWWWmento, mass, radius (m), swing/twist (°) }
## El padre físico es el ancestro más cercano de esta tabla (lo resuelve _nearest_body).
## Sin deWAdos, cuello ni punta de pie: 16 cuerpos por personaje.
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

var _container: Node3D
## Por hueso simulado: { "idx": int, "body": RigidBody3D }, en orden padre → hijo.
var _entries: Array[Dictionary] = []


func setup(target_skeleton: Skeleton3D, target_animation_player: AnimationPlayer = null) -> void:
	skeleton = target_skeleton
	animation_player = target_animation_player
	set_process(false)


func body_count() -> int:
	return _entries.size()


## Pasa el cuerpo a ragdoll. `inherited_velocity` es la velocidad del personaje al
## morir; `impulse` (opcional) se aplica a `impulse_bone` para un golpe direccional.
func start(inherited_velocity := Vector3.ZERO, impulse := Vector3.ZERO, impulse_bone := "mixamorig_Hips") -> void:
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
	if animation_player:
		animation_player.active = false
	for entry in _entries:
		var body: RigidBody3D = entry["body"]
		body.linear_velocity = inherited_velocity
		if impulse != Vector3.ZERO and skeleton.get_bone_name(entry["idx"]) == impulse_bone:
			body.apply_central_impulse(impulse)
	set_process(true)
	started.emit()
	_log_spread()


## Devuelve el control a la animación. Pensado para el futuro "levantarse".
func stop() -> void:
	if not is_active:
		return
	is_active = false
	set_process(false)
	_clear()
	if animation_player:
		animation_player.active = true
	stopped.emit()


## Cada frame los huesos copian la pose de sus cuerpos. Los huesos sin cuerpo (cuello,
## dedos, punta del pie) siguen a su padre porque conservan su pose local.
func _process(_delta: float) -> void:
	var skeleton_world := skeleton.global_transform
	var to_skeleton := skeleton_world.affine_inverse()
	var rotation_to_skeleton := skeleton_world.basis.orthonormalized().inverse()
	for entry in _entries:
		var world_pose: Transform3D = (entry["body"] as RigidBody3D).global_transform
		var pose := Transform3D(
			rotation_to_skeleton * world_pose.basis.orthonormalized(),
			to_skeleton * world_pose.origin)
		skeleton.set_bone_global_pose(entry["idx"], pose)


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
	var body_by_bone := {}
	var pending_joints: Array[Dictionary] = []
	for bone_name in BONES:
		var spec: Dictionary = BONES[bone_name]
		var idx := _find_bone(bone_name)
		var end_idx := _find_bone(spec["end"])
		if idx < 0 or end_idx < 0:
			push_warning("RagdollController: falta el hueso %s o %s." % [bone_name, spec["end"]])
			continue
		var bone_world := skeleton_world * skeleton.get_bone_global_pose(idx)
		var to_end := (skeleton_world * skeleton.get_bone_global_pose(end_idx)).origin - bone_world.origin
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
		body.collision_mask = WORLD_MASK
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
		_entries.append({"idx": idx, "body": body})
		var parent_body := _nearest_body(idx, body_by_bone)
		if parent_body and spec.has("swing"):
			pending_joints.append({"parent": parent_body, "child": body, "origin": bone_world.origin,
				"axis": to_end.normalized(), "swing": spec["swing"], "twist": spec["twist"]})

	for data in pending_joints:
		_make_joint(data)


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
