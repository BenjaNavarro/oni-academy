extends RefCounted
## Braceo de la carrera lateral. Neutral_SR se grabó con los brazos estirados y
## casi quietos: los brazos se toman del clip de correr del juego, siguiendo la
## fase que mueve los apoyos.

const SOURCE := "runtime/running"
const TARGET := "SR"
const BONES := [
	"LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
	"RightShoulder", "RightArm", "RightForeArm", "RightHand",
]
## Punto del clip (0..1) que corresponde a la fase 0 de los apoyos, para que
## cada brazo vaya adelante junto con la pierna contraria.
const OFFSET := 0.2
const BLEND_TIME := 0.2

var weight := 0.0
var _clip: Animation
var _bones := PackedInt32Array()
var _tracks := PackedInt32Array()

func setup(rig: Skeleton3D, clip: Animation) -> void:
	_clip = clip
	_bones.clear()
	_tracks.clear()
	for bone: String in BONES:
		var idx := rig.find_bone("mixamorig_" + bone)
		var track := clip.find_track(NodePath("Armature/Skeleton3D:mixamorig_" + bone),
			Animation.TYPE_ROTATION_3D)
		if idx >= 0 and track >= 0:
			_bones.append(idx)
			_tracks.append(track)

## Desde un SkeletonModifier3D: mezcla el braceo sobre la pose de la captura.
func apply(rig: Skeleton3D, take: String, phase: float, allowed: bool, delta: float) -> void:
	weight = move_toward(weight, 1.0 if allowed and take == TARGET else 0.0, delta / BLEND_TIME)
	if weight <= 0.0 or _clip == null:
		return
	var time := fposmod(phase + OFFSET, 1.0) * _clip.length
	var blend := smoothstep(0.0, 1.0, weight)
	for i in _bones.size():
		var goal := _clip.rotation_track_interpolate(_tracks[i], time)
		var current := rig.get_bone_pose_rotation(_bones[i])
		rig.set_bone_pose_rotation(_bones[i], current.slerp(goal, blend))
