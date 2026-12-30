extends RefCounted
## En qué parte del cuerpo da una bala o un golpe, para saber qué pieza de armadura lo para.

const Armor = preload("res://scripts/player/armor/armor_catalog.gd")
const Slot = Armor.Slot

## Tramos del cuerpo: [zona, hueso, hueso, grosor (m)].
const SEGMENTS := [
	[Slot.CHEST, "Hips", "Neck", 0.17],
	[Slot.ARMS, "LeftArm", "LeftForeArm", 0.065], [Slot.ARMS, "LeftForeArm", "LeftHand", 0.055],
	[Slot.ARMS, "RightArm", "RightForeArm", 0.065], [Slot.ARMS, "RightForeArm", "RightHand", 0.055],
	[Slot.LEGS, "LeftUpLeg", "LeftLeg", 0.10], [Slot.LEGS, "LeftLeg", "LeftFoot", 0.08],
	[Slot.LEGS, "RightUpLeg", "RightLeg", 0.10], [Slot.LEGS, "RightLeg", "RightFoot", 0.08],
]


## Por dónde pasa la bala que va de `from` a `to`. Lo que toque el torso es del torso,
## aunque antes roce un brazo; si no toca nada, lo que le quede más cerca.
static func of_shot(rig: Skeleton3D, from: Vector3, to: Vector3) -> Slot:
	var unit := rig.global_basis.y.length() / 0.01
	var nearest := INF
	var zone := Slot.CHEST
	for segment in SEGMENTS:
		var a := _bone(rig, segment[1])
		var b := _bone(rig, segment[2])
		var closest := Geometry3D.get_closest_points_between_segments(from, to, a, b)
		var gap := closest[0].distance_to(closest[1]) - float(segment[3]) * unit
		if segment[0] == Slot.CHEST and gap <= 0.0:
			return Slot.CHEST
		if gap < nearest:
			nearest = gap
			zone = segment[0]
	return zone


## Un golpe por alto va a la cabeza, uno bajo a las piernas y los demás al torso.
static func of_blow(low: bool, overhead: bool) -> Slot:
	if low:
		return Slot.LEGS
	return Slot.HEAD if overhead else Slot.CHEST


static func _bone(rig: Skeleton3D, bone: String) -> Vector3:
	return (rig.global_transform * rig.get_bone_global_pose(rig.find_bone("mixamorig_" + bone))).origin
