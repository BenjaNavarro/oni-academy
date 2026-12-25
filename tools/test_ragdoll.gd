extends SceneTree
## Ragdoll: construcción de huesos físicos sobre el modelo Mixamo y arranque sin errores.
## godot --headless --path . --script tools/test_ragdoll.gd

const RagdollController = preload("res://scripts/ragdoll/ragdoll_controller.gd")
const Model = preload("res://assets/models/mixamo_base.glb")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		print("FALLO: ", message)

func _run() -> void:
	var model := Model.instantiate()
	root.add_child(model)
	var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var animation_player := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var ragdoll := RagdollController.new()
	root.add_child(ragdoll)
	ragdoll.setup(skeleton, animation_player)
	ragdoll.start(Vector3(0, 0, 3))
	check(ragdoll.body_count() == RagdollController.BONES.size(), "cuerpos creados: %d" % ragdoll.body_count())
	check(ragdoll.is_active, "start() activa el ragdoll")
	await create_timer(0.5).timeout
	ragdoll.stop()
	check(not ragdoll.is_active, "stop() lo desactiva")

	# Músculos: con fuerza, las articulaciones conservan la pose del inicio al caer.
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = BoxShape3D.new()
	floor_shape.shape.size = Vector3(40, 1, 40)
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0, -0.5, 0)
	root.add_child(floor_body)
	var errors := []
	for muscles in [0.0, 1.0]:
		model.global_position = Vector3(0, 0.3, 0)
		animation_player.active = true
		# Aquí no hay animación que lo levante: sin esto, la segunda caída empezaría en
		# la postura arrugada de la primera y el resultado cambiaría según la máquina.
		skeleton.reset_bone_poses()
		await physics_frame
		await process_frame
		ragdoll.start(Vector3(2.5, 0, 0), Vector3(0, 0, 40), "mixamorig_Spine2", muscles)
		await create_timer(1.5).timeout
		errors.append(ragdoll.average_pose_error())
		check(ragdoll.body_for("mixamorig_Hips").global_position.y > -0.2, "El cuerpo queda sobre el suelo (músculos %.1f)" % muscles)
		ragdoll.stop(0.3)
		await create_timer(0.1).timeout
	print("RAGDOLL error de pose: pasivo %.1f°, con músculos %.1f°" % [rad_to_deg(errors[0]), rad_to_deg(errors[1])])
	check(errors[1] < errors[0] * 0.5, "Los músculos sostienen la pose (%.2f vs %.2f rad)" % [errors[1], errors[0]])
	# Tirado en el suelo, el peso dobla algo las piernas aunque haya músculos.
	check(errors[1] < deg_to_rad(25.0), "Con músculos el error medio queda bajo 25°")

	# Alguien camina sobre el caído y le aparta un muslo y el pecho: las articulaciones
	# físicas ceden, pero el modelo no se separa en trozos, ni en el suelo ni de pie.
	skeleton.reset_bone_poses()
	await process_frame
	var places := bone_places(skeleton)
	ragdoll.start()
	var stretch := 0.0
	for i in 30:
		ragdoll.body_for("mixamorig_LeftUpLeg").global_position += Vector3(0.3, 0.0, 0.0)
		ragdoll.body_for("mixamorig_Spine").global_position -= Vector3(0.2, 0.0, 0.0)
		await process_frame
		stretch = maxf(stretch, farthest(places, bone_places(skeleton)))
	check(stretch < 0.001, "Los huesos no se separan al tirar de una pieza (%.1f cm)" % (stretch * 100.0))
	ragdoll.stop()
	await process_frame
	check(farthest(places, bone_places(skeleton)) < 0.001, "Ni quedan separados al levantarse")
	print("RAGDOLL: ", "OK" if failures == 0 else "%d fallos" % failures)
	quit(failures)


## Posición de cada hueso respecto de su padre (m), sin la cadera, que sí se desplaza.
func bone_places(skeleton: Skeleton3D) -> Array[Vector3]:
	var places: Array[Vector3] = []
	var size := skeleton.global_basis.get_scale().x
	for i in skeleton.get_bone_count():
		if not skeleton.get_bone_name(i).ends_with("Hips"):
			places.append(skeleton.get_bone_pose_position(i) * size)
	return places


func farthest(a: Array[Vector3], b: Array[Vector3]) -> float:
	var worst := 0.0
	for i in a.size():
		worst = maxf(worst, a[i].distance_to(b[i]))
	return worst
