extends SkeletonModifier3D
## La pierna de la barrida: sale estirada por delante, a ras de suelo, y cruza de un lado al
## otro sobre la pose de slide.

const SlideKick = preload("res://scripts/player/melee/slide_kick.gd")

## Alcance por delante, cuánto se abre a los lados y altura del tobillo (m, escala 1).
const REACH := 0.92
const SPAN := 0.72
const HEIGHT := 0.13
const BLEND := 0.12

var _body: CharacterBody3D
var _kick: SlideKick
var _ground: RefCounted
var _legs := {}
var _weight := 0.0
var _progress := 0.0
var _side := 1


func setup(body: CharacterBody3D, rig: Skeleton3D, kick: SlideKick, ground: RefCounted) -> void:
	_body = body
	_kick = kick
	_ground = ground
	for way: int in [-1, 1]:
		var prefix := "mixamorig_" + ("Left" if way < 0 else "Right")
		_legs[way] = [rig.find_bone(prefix + "UpLeg"), rig.find_bone(prefix + "Leg"), rig.find_bone(prefix + "Foot")]
	rig.add_child(self)


func _process_modification_with_delta(delta: float) -> void:
	if _kick.busy:
		_side = _kick.side
		_progress = _kick.progress()
		_weight = minf(1.0, _weight + delta / BLEND)
	else:
		_weight = maxf(0.0, _weight - delta / BLEND)
	if _weight <= 0.0 or _body.is_knocked_down or not _body.is_sliding:
		return
	var rig := get_skeleton()
	# La pierna del lado desde el que arranca el barrido.
	var leg: Array = _legs[-_side]
	if -1 in leg:
		return
	var forward: Vector3 = _ground.slide_direction
	var across := forward.cross(Vector3.UP)
	var unit := _body.global_basis.y.length()
	var sweep := lerpf(-SPAN, SPAN, smoothstep(0.0, 1.0, _progress)) * float(_side)
	var goal_world := _body.global_position + (forward * REACH + across * sweep + Vector3.UP * HEIGHT) * unit
	var to_rig := rig.global_transform.affine_inverse()
	_solve(rig, leg, to_rig * goal_world, (to_rig.basis * Vector3.UP).normalized(), smoothstep(0.0, 1.0, _weight))


## IK de dos huesos con la rodilla hacia `pole`.
func _solve(rig: Skeleton3D, leg: Array, goal: Vector3, pole: Vector3, weight: float) -> void:
	var hip := rig.get_bone_global_pose(leg[0])
	var knee := rig.get_bone_global_pose(leg[1])
	var foot := rig.get_bone_global_pose(leg[2])
	var upper := hip.origin.distance_to(knee.origin)
	var lower := knee.origin.distance_to(foot.origin)
	var wanted := foot.origin.lerp(goal, weight)
	var axis := hip.origin.direction_to(wanted)
	if axis.is_zero_approx() or minf(upper, lower) < 0.0001:
		return
	var distance := clampf(hip.origin.distance_to(wanted), absf(upper - lower) + 0.001 * upper, (upper + lower) * 0.997)
	var along := (upper * upper - lower * lower + distance * distance) / (2.0 * distance)
	var bend := pole.slide(axis).normalized()
	var joint := hip.origin + axis * along + bend * sqrt(maxf(0.0, upper * upper - along * along))
	hip.basis = Basis(Quaternion(hip.origin.direction_to(knee.origin), hip.origin.direction_to(joint))) * hip.basis
	rig.set_bone_global_pose(leg[0], hip)
	knee = rig.get_bone_global_pose(leg[1])
	foot = rig.get_bone_global_pose(leg[2])
	var shin := knee.origin.direction_to(hip.origin + axis * distance)
	knee.basis = Basis(Quaternion(knee.origin.direction_to(foot.origin), shin)) * knee.basis
	rig.set_bone_global_pose(leg[1], knee)
