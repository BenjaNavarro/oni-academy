extends SceneTree
# Genera los saltos lanzados. Cada clip termina en una postura tumbada de prone_poses.tres.
# El modelo vuela con la cabeza hacia la dirección del lanzamiento (+Z del rig); el despegue
# parte mirando hacia donde miraba el jugador (launch_yaw) y el cuerpo gira hasta caer.
# clip: [pose final, giro del despegue en grados sobre Y]
const DIVES := {
	"dive": ["prone", 0.0],
	"dive_side_left": ["prone_side_left", -90.0],
	"dive_side_right": ["prone_side_right", 90.0],
	"dive_back": ["prone_supine", 180.0],
}

const CLIP_LENGTH := 0.70
const OUTPUT_PATH := "res://assets/animations/dive_poses.tres"

func _initialize() -> void:
	call_deferred("build")

func _sample_pose(animator: AnimationPlayer, skeleton: Skeleton3D, animation_name: String) -> Array[Transform3D]:
	animator.play(animation_name)
	animator.seek(0.0, true)
	animator.pause()
	var poses: Array[Transform3D] = []
	for bone in range(skeleton.get_bone_count()):
		poses.append(skeleton.get_bone_pose(bone))
	return poses

func build() -> void:
	var model: Node3D = load("res://assets/models/mixamo_base.glb").instantiate()
	root.add_child(model)
	var skeleton: Skeleton3D = model.get_node("Armature/Skeleton3D")
	var animator: AnimationPlayer = model.get_node("AnimationPlayer")
	var source: Animation = animator.get_animation("idle")
	animator.add_animation_library("dive_crouch", load("res://assets/animations/crouch_poses.tres"))
	animator.add_animation_library("dive_prone", load("res://assets/animations/prone_poses.tres"))
	var hips := skeleton.find_bone("mixamorig_Hips")
	var library := AnimationLibrary.new()
	for clip_name in DIVES:
		var landing_pose := _sample_pose(animator, skeleton, "dive_prone/" + str(DIVES[clip_name][0]))
		var launch_pose := _sample_pose(animator, skeleton, "dive_crouch/crouched")
		# Girar el despegue sobre el eje vertical del mundo (la cadera es el hueso raíz).
		var to_world := skeleton.global_basis.orthonormalized().get_rotation_quaternion()
		var yaw := to_world.inverse() * Quaternion(Vector3.UP, deg_to_rad(float(DIVES[clip_name][1]))) * to_world
		launch_pose[hips] = Transform3D(Basis(yaw * launch_pose[hips].basis.get_rotation_quaternion()), yaw * launch_pose[hips].origin)
		library.add_animation(clip_name, _bake(source, skeleton, hips, launch_pose, landing_pose, clip_name))
	var args := OS.get_cmdline_user_args()
	var output: String = args[0] if not args.is_empty() else OUTPUT_PATH
	var err := ResourceSaver.save(library, output)
	print("Dive animations saved: ", output, " error=", err)
	model.free()
	quit(err)

func _bake(source: Animation, skeleton: Skeleton3D, hips: int, launch_pose: Array[Transform3D], landing_pose: Array[Transform3D], clip_name: String) -> Animation:
	var clip: Animation = source.duplicate()
	clip.resource_name = clip_name
	clip.length = CLIP_LENGTH
	clip.loop_mode = Animation.LOOP_NONE
	var static_values := []
	for track in range(clip.get_track_count()):
		static_values.append(source.track_get_key_value(track, 0))
		clip.track_set_imported(track, false)
		while clip.track_get_key_count(track) > 0:
			clip.track_remove_key(track, 0)
	var steps := int(ceil(CLIP_LENGTH * 30.0))
	for frame in range(steps + 1):
		var progress := float(frame) / float(steps)
		var weight := smoothstep(0.0, 0.38, progress)
		var lift := 0.14 * sin(PI * progress)
		for bone in range(skeleton.get_bone_count()):
			var start: Transform3D = launch_pose[bone]
			var finish: Transform3D = landing_pose[bone]
			var position := start.origin.lerp(finish.origin, weight)
			if bone == hips:
				position += skeleton.global_basis.inverse() * Vector3.UP * lift
			skeleton.set_bone_pose_position(bone, position)
			skeleton.set_bone_pose_rotation(bone, start.basis.get_rotation_quaternion().slerp(finish.basis.get_rotation_quaternion(), weight))
		for track in range(clip.get_track_count()):
			var path := clip.track_get_path(track)
			var value = static_values[track]
			if path.get_subname_count() == 1 and str(path).begins_with("Armature/Skeleton3D:"):
				var bone := skeleton.find_bone(path.get_subname(0))
				if bone >= 0:
					match clip.track_get_type(track):
						Animation.TYPE_POSITION_3D: value = skeleton.get_bone_pose_position(bone)
						Animation.TYPE_ROTATION_3D: value = skeleton.get_bone_pose_rotation(bone)
						Animation.TYPE_SCALE_3D: value = skeleton.get_bone_pose_scale(bone)
			clip.track_insert_key(track, CLIP_LENGTH * progress, value)
	return clip
