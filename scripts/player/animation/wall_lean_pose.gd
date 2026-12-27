extends RefCounted
## Inclina el cuerpo entero hacia la pared, girando sobre los pies, hasta que la
## toca lo primero que sobresale: hombro, espalda, mochila o arma guardada.
## Lo aplica foot_ik.gd, que mueve la cadera y mantiene los pies plantados.

const WallLean = preload("res://scripts/player/wall_lean.gd")
const BodyGear = preload("res://scripts/player/animation/body_gear.gd")

const BLEND_TIME := 0.35
const ANGLE_RESPONSE := 10.0
const MAX_ANGLE := deg_to_rad(20.0)
## Al inclinarse, la cadera del lado de fuera se eleva. Bajarla evita estirar la pierna.
const HIP_SAG := 0.035
## Parte de la inclinación que recupera el cuello para mirar derecho.
const NECK_LEVEL := 0.55
## Hueso -> grosor del cuerpo alrededor de él (m).
const BODY_POINTS := {
	"LeftArm": 0.075, "RightArm": 0.075, "LeftForeArm": 0.05, "RightForeArm": 0.05,
	"Spine2": 0.13, "Hips": 0.14, "Head": 0.11,
}

var lean: WallLean
var gear: BodyGear
var weight := 0.0
## Inclinación ya suavizada (rad).
var angle := 0.0
var _toward := Vector3.ZERO
var _points := {}
var _neck := -1
var _applied := 0.0


func setup(rig: Skeleton3D) -> void:
	for bone in BODY_POINTS:
		_points[rig.find_bone("mixamorig_" + bone)] = BODY_POINTS[bone]
	_neck = rig.find_bone("mixamorig_Neck")


func reset() -> void:
	weight = 0.0
	angle = 0.0
	_applied = 0.0
	if gear:
		gear.staff_upright = 0.0


## Medir con el rig todavía sin inclinar.
func advance(delta: float, body: Node3D, rig: Skeleton3D) -> void:
	_applied = 0.0
	if lean == null or (not lean.active and weight <= 0.0):
		return
	if lean.active:
		_toward = -lean.normal
	weight = move_toward(weight, 1.0 if lean.active else 0.0, delta / BLEND_TIME)
	var blend := smoothstep(0.0, 1.0, weight)
	if gear:
		# El arma larga cruzada chocaría con la pared antes que el hombro.
		gear.staff_upright = blend * smoothstep(0.2, 0.7, absf(_toward.dot(body.global_basis.x.normalized())))
	if lean.active:
		var target := _contact_angle(body, rig)
		angle = target if weight * BLEND_TIME <= delta * 1.01 else lerpf(angle, target, 1.0 - exp(-ANGLE_RESPONSE * delta))
	if weight <= 0.0:
		angle = 0.0
	_applied = angle * blend


## Giro rígido (global) alrededor de los pies.
func tilt_hips(hips: Transform3D, body: Node3D, w: float) -> Transform3D:
	if _applied * w <= 0.0:
		return hips
	var pivot := body.global_position
	var turn := Basis(Vector3.UP.cross(_toward).normalized(), _applied * w)
	var sag := HIP_SAG * body.global_basis.y.length() * smoothstep(0.0, 1.0, weight) * w
	return Transform3D(turn * hips.basis, pivot + turn * (hips.origin - pivot) + Vector3.DOWN * sag)


func level_neck(rig: Skeleton3D, w: float) -> void:
	if _applied * w <= 0.0 or _neck < 0:
		return
	var axis := (rig.global_basis.inverse() * Vector3.UP.cross(_toward)).normalized()
	var pose := rig.get_bone_global_pose(_neck)
	pose.basis = Basis(axis, -_applied * NECK_LEVEL * w) * pose.basis
	rig.set_bone_global_pose(_neck, pose)


## Un punto a altura h y a distancia x hacia la pared acaba en x·cos + h·sen.
## El menor ángulo que llega a la pared es el del primer contacto.
func _contact_angle(body: Node3D, rig: Skeleton3D) -> float:
	var s := body.global_basis.y.length()
	var result := MAX_ANGLE
	for bone: int in _points:
		if bone >= 0:
			result = minf(result, _reach_angle(rig.to_global(rig.get_bone_global_pose(bone).origin) - body.global_position, _points[bone] * s))
	if gear:
		for point in gear.contact_points():
			result = minf(result, _reach_angle(body.to_global(point) - body.global_position, 0.0))
	return maxf(result, 0.0)


func _reach_angle(offset: Vector3, thickness: float) -> float:
	var x := offset.dot(_toward)
	var h := offset.y
	var radius := Vector2(x, h).length()
	var room := lean.distance - thickness
	if radius <= room or h <= 0.0:
		return MAX_ANGLE
	return asin(clampf(room / radius, -1.0, 1.0)) - atan2(x, h)
