extends SkeletonModifier3D
## Lanzar por encima del hombro, con cualquiera de las dos manos: el brazo carga atrás, pasa
## como un látigo junto a la cabeza, suelta delante y sigue de largo cruzando el cuerpo. El
## tronco se abre al cargar y acompaña el tiro.
##
## `at` recorre el gesto: 0 a 1 carga, 1 a 2 lanza (en 2 sale el objeto) y 2 a 3 lo termina.
## Este modificador gira el tronco, antes de colocar armas y manos; throw_arm.gd lleva después
## el brazo principal cuando ya no tiene arma.

## Segundos de cada tramo, y lo que tarda el cuerpo en volver a lo suyo.
const COCK_TIME := 0.15
const WHIP_TIME := 0.10
const FOLLOW_TIME := 0.24
const BLEND := 0.14
## Lo que pasa desde que se pide hasta que el objeto sale.
const RELEASE := COCK_TIME + WHIP_TIME
const SPINE: Array[StringName] = [&"mixamorig_Spine", &"mixamorig_Spine1", &"mixamorig_Spine2"]

## Mano que lanza (+1 derecha) y punto del gesto; negativo, no lanza.
var side := 1
var at := -1.0
## El objeto ya salió de la mano principal: el brazo termina solo.
var _left := 0.0
var _weight := 0.0
var _last := 0.0
var _body: CharacterBody3D
var _rig: Skeleton3D
var _spine: Array[int] = []
var _neck := -1


func setup(body: CharacterBody3D, rig: Skeleton3D) -> void:
	_body = body
	_rig = rig
	for bone in SPINE:
		_spine.append(rig.find_bone(bone))
	_neck = rig.find_bone("mixamorig_Neck")
	rig.add_child(self)


## El arma acaba de salir de la mano principal.
func let_go(main_side: int) -> void:
	side = main_side
	_left = FOLLOW_TIME


## Avanza el final del gesto. `hand_at` y `off_at` son los de cada mano mientras lanzan.
func tick(delta: float, main_side: int, hand_at: float, off_at: float) -> void:
	if hand_at >= 0.0:
		_left = 0.0
		side = main_side
		at = hand_at
	elif off_at >= 0.0:
		_left = 0.0
		side = -main_side
		at = off_at
	elif _left > 0.0:
		_left = maxf(0.0, _left - delta)
		at = 3.0 - _left / FOLLOW_TIME
	else:
		at = -1.0


## La mano principal sigue su camino sin nada en ella.
func finishing() -> bool:
	return _left > 0.0


## Muñeca respecto de su hombro, en ejes del personaje.
static func wrist(u: float, s: int) -> Vector3:
	var back := Vector3(s * 0.25, 0.17, 0.23)
	var out := Vector3(s * 0.02, 0.21, -0.48)
	if u <= 1.0:
		# Sube por fuera, sin pasar por delante de la cara.
		return Vector3(s * 0.26, -0.22, -0.14).lerp(back, smoothstep(0.0, 1.0, u)) + Vector3(s * 0.06, 0, 0) * sin(PI * clampf(u, 0.0, 1.0))
	if u <= 2.0:
		return _curve(back, Vector3(s * 0.16, 0.58, -0.06), out, u - 1.0)
	return _curve(out, Vector3(-s * 0.02, 0.0, -0.60), Vector3(-s * 0.26, -0.36, -0.28), smoothstep(0.0, 1.0, u - 2.0))


## Hacia dónde apunta lo que se lleva: detrás de la cabeza, y al frente al soltarlo.
static func pointing(u: float, s: int) -> Vector3:
	var back := Vector3(s * 0.12, 0.72, 0.68)
	if u <= 1.0:
		return Vector3(s * 0.25, 0.75, -0.6).normalized().slerp(back.normalized(), smoothstep(0.0, 1.0, u))
	return back.normalized().slerp(Vector3(0.0, 0.35, -0.94).normalized(), clampf((u - 1.0) * 1.1 - 0.1, 0.0, 1.0))


static func elbow(u: float, s: int) -> Vector3:
	var back := Vector3(s * 1.0, -0.15, 0.15)
	if u <= 1.0:
		return Vector3(s * 0.7, -0.8, 0.4).lerp(back, u)
	return back.lerp(Vector3(s * 0.7, -0.7, 0.1), clampf(u - 1.0, 0.0, 1.0))


static func _curve(a: Vector3, b: Vector3, c: Vector3, t: float) -> Vector3:
	return a.lerp(b, t).lerp(b.lerp(c, t), t)


func _process_modification_with_delta(delta: float) -> void:
	_weight = move_toward(_weight, 1.0 if at >= 0.0 else 0.0, delta / BLEND)
	if at >= 0.0:
		_last = at
	if _weight <= 0.0 or _body.is_knocked_down:
		return
	var cocked := smoothstep(0.0, 1.0, minf(_last, 1.0))
	var thrown := smoothstep(0.0, 1.0, clampf(_last - 1.0, 0.0, 1.0))
	var past := clampf(_last - 2.0, 0.0, 1.0)
	var w := smoothstep(0.0, 1.0, _weight)
	var yaw := side * (lerpf(-0.55 * cocked, 0.42, thrown) + 0.18 * past) * w
	var lean := (lerpf(0.13 * cocked, -0.24, thrown) - 0.08 * past) * w
	var to_rig := (_rig.global_transform.affine_inverse() * _body.global_transform).basis.orthonormalized()
	var turn := to_rig * Basis(Vector3.UP, yaw / 3.0) * Basis(Vector3.RIGHT, lean / 3.0) * to_rig.inverse()
	for bone in _spine:
		_rotate(bone, turn)
	# La cabeza sigue mirando adonde va.
	_rotate(_neck, to_rig * Basis(Vector3.RIGHT, -lean * 0.8) * Basis(Vector3.UP, -yaw * 0.9) * to_rig.inverse())


func _rotate(bone: int, turn: Basis) -> void:
	var pose := _rig.get_bone_global_pose(bone)
	pose.basis = turn * pose.basis
	_rig.set_bone_global_pose(bone, pose)

