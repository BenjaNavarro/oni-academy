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
	print("RAGDOLL: ", "OK" if failures == 0 else "%d fallos" % failures)
	quit(failures)
