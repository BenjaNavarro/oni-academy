extends RefCounted
## Construye la biblioteca runtime por personaje; respeta el orden de reemplazo de poses.

const CHARACTER_POSES: AnimationLibrary = preload("res://assets/animations/character_poses.tres")
const JEDI_POSES: AnimationLibrary = preload("res://assets/animations/jedi_poses.tres")
const CROUCH_POSES: AnimationLibrary = preload("res://assets/animations/crouch_poses.tres")
const PRONE_POSES: AnimationLibrary = preload("res://assets/animations/prone_poses.tres")
const SLIDE_POSES: AnimationLibrary = preload("res://assets/animations/slide_poses.tres")
const ROLL_POSES: AnimationLibrary = preload("res://assets/animations/roll_poses.tres")
const DODGE_POSES: AnimationLibrary = preload("res://assets/animations/dodge_poses.tres")
const DIVE_POSES: AnimationLibrary = preload("res://assets/animations/dive_poses.tres")
const JUMP_CHARGE_POSES: AnimationLibrary = preload("res://assets/animations/jump_charge_poses.tres")
const RUNNING_JUMP_POSES: AnimationLibrary = preload("res://assets/animations/running_jump_poses.tres")
const RUNNING_BACKWARDS_POSES: AnimationLibrary = preload("res://assets/animations/running_backwards_poses.tres")
const DIAGONAL_POSES: AnimationLibrary = preload("res://assets/animations/diagonal_poses.tres")
const CROUCH_AIR_POSES_PATH := "res://assets/animations/crouch_air_poses.tres"
const LEDGE_POSES_PATH := "res://assets/animations/ledge_poses.tres"
const LADDER_POSES: AnimationLibrary = preload("res://assets/animations/ladder_poses.tres")
const BOX_POSES: AnimationLibrary = preload("res://assets/animations/box_poses.tres")
const TRAVERSAL_POSES: AnimationLibrary = preload("res://assets/animations/traversal_poses.tres")
const WALL_RUN_POSES: AnimationLibrary = preload("res://assets/animations/wall_run_poses.tres")
const WALL_JUMP_POSES: AnimationLibrary = preload("res://assets/animations/wall_jump_poses.tres")
const HARD_LANDING_POSES: AnimationLibrary = preload("res://assets/animations/hard_landing_poses.tres")
const SPRINT_POSES: AnimationLibrary = preload("res://assets/animations/sprint_poses.res")
const GET_UP_POSES: AnimationLibrary = preload("res://assets/animations/get_up_poses.tres")

static func install(animation_player: AnimationPlayer, animation_tree: AnimationTree) -> void:
	if animation_player == null:
		return
	# El árbol vacío también escribe poses: dejar un solo controlador del esqueleto.
	if animation_tree:
		animation_tree.active = false
	var runtime_library := AnimationLibrary.new()
	var source_library := animation_player.get_animation_library("")
	if source_library == null:
		return
	for clip_name in ["idle", "walking", "running"]:
		if not source_library.has_animation(clip_name):
			continue
		var clip: Animation = source_library.get_animation(clip_name).duplicate()
		clip.loop_mode = Animation.LOOP_LINEAR
		runtime_library.add_animation(clip_name, clip)
	for clip_name in CHARACTER_POSES.get_animation_list():
		runtime_library.add_animation(clip_name, CHARACTER_POSES.get_animation(clip_name))
	for clip_name in JEDI_POSES.get_animation_list():
		if runtime_library.has_animation(clip_name):
			runtime_library.remove_animation(clip_name)
		runtime_library.add_animation(clip_name, JEDI_POSES.get_animation(clip_name))
	for clip_name in CROUCH_POSES.get_animation_list():
		if runtime_library.has_animation(clip_name):
			runtime_library.remove_animation(clip_name)
		runtime_library.add_animation(clip_name, CROUCH_POSES.get_animation(clip_name))
	for clip_name in PRONE_POSES.get_animation_list():
		runtime_library.add_animation(clip_name, PRONE_POSES.get_animation(clip_name))
	for clip_name in SLIDE_POSES.get_animation_list():
		runtime_library.add_animation(clip_name, SLIDE_POSES.get_animation(clip_name))
	for clip_name in ROLL_POSES.get_animation_list():
		runtime_library.add_animation(clip_name, ROLL_POSES.get_animation(clip_name))
	for clip_name in DODGE_POSES.get_animation_list():
		runtime_library.add_animation(clip_name, DODGE_POSES.get_animation(clip_name))
	for clip_name in DIVE_POSES.get_animation_list():
		runtime_library.add_animation(clip_name, DIVE_POSES.get_animation(clip_name))
	for clip_name in JUMP_CHARGE_POSES.get_animation_list():
		if runtime_library.has_animation(clip_name):
			runtime_library.remove_animation(clip_name)
		runtime_library.add_animation(clip_name, JUMP_CHARGE_POSES.get_animation(clip_name))
	for clip_name in RUNNING_JUMP_POSES.get_animation_list():
		if runtime_library.has_animation(clip_name):
			runtime_library.remove_animation(clip_name)
		runtime_library.add_animation(clip_name, RUNNING_JUMP_POSES.get_animation(clip_name))
	for clip_name in RUNNING_BACKWARDS_POSES.get_animation_list():
		if runtime_library.has_animation(clip_name):
			runtime_library.remove_animation(clip_name)
		runtime_library.add_animation(clip_name, RUNNING_BACKWARDS_POSES.get_animation(clip_name))
	for clip_name in DIAGONAL_POSES.get_animation_list():
		if runtime_library.has_animation(clip_name):
			runtime_library.remove_animation(clip_name)
		runtime_library.add_animation(clip_name, DIAGONAL_POSES.get_animation(clip_name))
	runtime_library.add_animation("sprint", SPRINT_POSES.get_animation("sprint"))
	runtime_library.add_animation("hard_landing", HARD_LANDING_POSES.get_animation("hard_landing"))
	for clip_name in LADDER_POSES.get_animation_list():
		runtime_library.add_animation(clip_name, LADDER_POSES.get_animation(clip_name))
	for clip_name in GET_UP_POSES.get_animation_list():
		runtime_library.add_animation(clip_name, GET_UP_POSES.get_animation(clip_name))
	for clip_name in BOX_POSES.get_animation_list():
		runtime_library.add_animation(clip_name, BOX_POSES.get_animation(clip_name))
	for clip_name in TRAVERSAL_POSES.get_animation_list():
		runtime_library.add_animation(clip_name, TRAVERSAL_POSES.get_animation(clip_name))
	for clip_name in WALL_RUN_POSES.get_animation_list():
		runtime_library.add_animation(clip_name, WALL_RUN_POSES.get_animation(clip_name))
	for clip_name in WALL_JUMP_POSES.get_animation_list():
		runtime_library.add_animation(clip_name, WALL_JUMP_POSES.get_animation(clip_name))
	# La variante vertical usa la pose de salto con un nombre propio para reiniciar el gesto.
	runtime_library.add_animation("wall_jump_up", CHARACTER_POSES.get_animation("jump"))
	if ResourceLoader.exists(LEDGE_POSES_PATH):
		var ledge_library := load(LEDGE_POSES_PATH) as AnimationLibrary
		if ledge_library:
			for clip_name in ledge_library.get_animation_list():
				if runtime_library.has_animation(clip_name):
					runtime_library.remove_animation(clip_name)
				runtime_library.add_animation(clip_name, ledge_library.get_animation(clip_name))
	if ResourceLoader.exists(CROUCH_AIR_POSES_PATH):
		var crouch_air_library := load(CROUCH_AIR_POSES_PATH) as AnimationLibrary
		if crouch_air_library:
			for clip_name in crouch_air_library.get_animation_list():
				if runtime_library.has_animation(clip_name):
					runtime_library.remove_animation(clip_name)
				runtime_library.add_animation(clip_name, crouch_air_library.get_animation(clip_name))
	if not runtime_library.get_animation_list().is_empty():
		if animation_player.has_animation_library("runtime"):
			animation_player.remove_animation_library("runtime")
		animation_player.add_animation_library("runtime", runtime_library)

