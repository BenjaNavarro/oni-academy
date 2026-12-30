extends RefCounted
## Una pierna. El tobillo se guía en el marco del personaje (+Z al frente),
## no desde una altura supuesta de la cadera. El otro pie prepara el apoyo
## antes de que la rodilla suba y lo conserva hasta que se recoge la pierna.

const Strike = preload("res://scripts/player/melee/melee_strike.gd")
const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")

## Medidas del apoyo del rig Mixamo en metros, antes de aplicar la escala.
const ANKLE_HEIGHT := 0.087
const TOE_FORWARD := 0.107
const ARC_JOIN := 0.44

var weight := 0.0
var plant := 0.0
var pivot := 0.0
var hip_yaw := 0.0
var hip_advance := 0.0
var extension := 0.0
var circular := false
var crouched := false
## Frenada de la patada en carrera (0..1): la pierna que golpeó cae delante, la cadera
## baja y el pie de apoyo derrapa detrás.
var brake := 0.0
var _foot_offset := Vector3.ZERO
var _preparing := false
var _plant_lead := 0.0
var _ankle := Vector3.ZERO
var _roll := 0.0
var _flex := 0.0
var _sequence := -1
var _from_ankle := Vector3.ZERO
var _from_weight := 0.0
var _from_plant := 0.0
var _from_pivot := 0.0
var _from_yaw := 0.0
var _from_roll := 0.0
var _from_flex := 0.0


func reset() -> void:
	_sequence = -1
	weight = 0.0
	plant = 0.0
	brake = 0.0
	_foot_offset = Vector3.ZERO


func update(delta: float, strike: Strike, kicking: bool) -> void:
	if not kicking:
		# Un impacto o el enlace a otro ataque pueden cortar la recuperación.
		weight = move_toward(weight, 0.0, delta * 9.0)
		plant = move_toward(plant, 0.0, delta * 8.0)
		brake = move_toward(brake, 0.0, delta * 8.0)
		return
	var s := float(strike.side)
	var vertical := float(Catalog.vertical_sign(strike.cut))
	crouched = strike.tech.crouched
	var aerial: bool = strike.tech.aerial
	circular = Catalog.travel_sign(strike.cut) != 0 or (crouched and strike.tech.low_attack)
	var running := strike.cut == Catalog.Cut.THRUST
	if _sequence != strike.sequence:
		_sequence = strike.sequence
		_from_weight = weight
		_from_plant = plant
		_from_pivot = pivot
		_from_yaw = hip_yaw
		_from_ankle = _ankle
		_from_roll = _roll
		_from_flex = _flex

	var p := strike.progress()
	_preparing = strike.phase == Strike.Phase.WINDUP
	_plant_lead = strike.tech.active * 0.50
	var recovery := strike.phase == Strike.Phase.RECOVER
	var lift := smoothstep(0.06, 1.0, p) if _preparing else 1.0
	var fold := smoothstep(0.0, 0.54, p) if recovery else 0.0
	var lower := smoothstep(0.32, 1.0, p) if recovery else 0.0
	weight = lerpf(_from_weight, 1.0, lift) * (1.0 - lower)
	plant = lerpf(_from_plant, 1.0, smoothstep(0.0, 0.82, p)) if _preparing else 1.0 - lower
	if aerial:
		plant = 0.0

	# Recoger el talón debajo de la rodilla. En la circular la tibia sale
	# desde fuera y la rodilla ya apunta en el sentido del barrido.
	var height := 0.64 + 0.10 * vertical
	if crouched:
		height = 0.32 + 0.12 * maxf(vertical, 0.0)
	elif aerial:
		height = 0.55 + 0.11 * vertical
	var chamber := Vector3(s * 0.13, height, 0.30)
	if circular:
		chamber = Vector3(s * 0.53, height + 0.01, 0.18)
	elif running:
		chamber.z = 0.20
	var sweep := 0.0
	if not _preparing:
		sweep = 1.0 if recovery else strike.active_sweep()
	extension = smoothstep(0.0, 0.48 if circular else 0.62, sweep) * (1.0 - fold)
	var contact := _contact(strike, chamber, sweep, vertical)
	_ankle = chamber.lerp(contact, smoothstep(0.0, 0.10 if circular else 0.40, sweep))
	if recovery:
		# El pie vuelve por debajo de la salida, sin deshacer el barrido.
		var tucked := Vector3(s * 0.17, height * 0.82, 0.28)
		_ankle = contact.lerp(tucked, fold)
		_ankle.z += sin(PI * fold) * (0.15 if circular else 0.04)
		_ankle.y -= 0.08 * sin(PI * lower)

	# La planta empuja en las frontales. En las circulares se alinea el
	# empeine con la tibia y la rodilla gira hacia el interior del arco.
	_roll = -s * (0.68 + 0.55 * extension) if circular else s * 0.09
	_flex = lerpf(0.66, 0.25 if circular else 0.96, extension)
	if _preparing and _from_weight > 0.001:
		_ankle = _from_ankle.lerp(_ankle, lift)
		_roll = lerpf(_from_roll, _roll, lift)
		_flex = lerpf(_from_flex, _flex, lift)

	var turn := smoothstep(0.0, 0.74, sweep) * (1.0 - smoothstep(0.06, 0.75, p) if recovery else 1.0)
	hip_yaw = s * (0.18 + 1.04 * turn if circular else 0.13 + 0.32 * extension)
	pivot = s * (0.52 + 0.68 * turn if circular else 0.25 + 0.16 * extension)
	hip_advance = 0.015 + extension * (0.10 if running else 0.025)
	if circular:
		hip_advance -= 0.07 * turn
	elif vertical > 0.0:
		hip_advance += 0.07 * extension
	if crouched:
		hip_yaw *= 0.65
		pivot = s * (1.10 + 0.60 * turn)
		hip_advance *= 0.5
	if _preparing and _from_plant > 0.001:
		pivot = lerpf(_from_pivot, pivot, lift)
		hip_yaw = lerpf(_from_yaw, hip_yaw, lift)

	brake = 0.0
	if running and not aerial and not crouched and not _preparing:
		_skid(s, p, recovery, contact)


## La patada en carrera no recoge la pierna: la planta delante, hunde la cadera y deja que
## el cuerpo frene sobre los dos pies antes de volver a la guardia.
func _skid(s: float, p: float, recovery: bool, contact: Vector3) -> void:
	if not recovery:
		brake = 0.3 * smoothstep(0.6, 1.0, p)
		return
	var down := smoothstep(0.0, 0.34, p)
	var release := 1.0 - smoothstep(0.72, 1.0, p)
	brake = lerpf(0.3, 1.0, down) * release
	weight = release
	plant = release
	_ankle = contact.lerp(Vector3(s * 0.12, ANKLE_HEIGHT, 0.46), down)
	_ankle.y += 0.07 * sin(PI * down)
	_roll = s * 0.09
	_flex = lerpf(0.96, 0.35, down)
	extension = 1.0 - smoothstep(0.0, 0.5, p)
	# El apoyo se abre de lado, como el pie que frena un derrape.
	pivot = lerpf(pivot, s * 1.15, down)
	hip_yaw = lerpf(hip_yaw, s * 0.30, down)
	hip_advance = lerpf(hip_advance, -0.08, down)


## Frenar sobre los dos pies sin haber dado una patada: la pierna `side` va delante.
func skid(amount: float, side: int) -> void:
	var s := float(side)
	var w := smoothstep(0.0, 1.0, amount)
	weight = w
	plant = w
	brake = w
	crouched = false
	circular = false
	extension = 0.0
	_preparing = false
	_ankle = Vector3(s * 0.12, ANKLE_HEIGHT, 0.46)
	_roll = s * 0.09
	_flex = 0.35
	pivot = s * 1.15
	hip_yaw = s * 0.30
	hip_advance = -0.08


func _contact(strike: Strike, chamber: Vector3, sweep: float, vertical: float) -> Vector3:
	# El catálogo describe el centro del golpe. Descontar el empeine para
	# que el pie coincida con el contacto sin estirar la pierna.
	var contact := Catalog.limb_path(strike.tech, strike.side, sweep)
	var reach := Vector3(contact.x, 0.0, contact.z).normalized()
	if circular and sweep < ARC_JOIN:
		# Suavizar la salida del arco antes de cruzar el centro. Después
		# se sigue directamente la trayectoria de contacto hasta el final.
		var mid := Catalog.limb_path(strike.tech, strike.side, ARC_JOIN)
		var control := Vector3(chamber.x * 1.25, mid.y, mid.z * 0.82)
		var t := sweep / ARC_JOIN
		contact = chamber.lerp(control, t).lerp(control.lerp(mid, t), t)
	contact -= reach * (0.08 if circular else 0.035)
	contact.y -= 0.05 if vertical > 0.0 else 0.015
	return contact


## Al dar el paso se adelanta el apoyo. Después se descuenta el recorrido
## real del cuerpo, limitado al alcance de la pierna también en carrera.
func track_support(body: CharacterBody3D) -> void:
	if plant <= 0.0:
		_foot_offset = Vector3.ZERO
		return
	# Derrapando, el apoyo resbala con el cuerpo en vez de quedarse atrás.
	if brake >= 0.3:
		_foot_offset = _foot_offset.move_toward(Vector3.ZERO, body.get_physics_process_delta_time() * 2.0)
		return
	var delta := body.get_physics_process_delta_time()
	var motion := body.global_basis.inverse() * (body.get_position_delta() - body.get_platform_velocity() * delta)
	motion.y = 0.0
	if _preparing:
		_foot_offset = motion * (_plant_lead / delta)
	else:
		_foot_offset -= motion
	_foot_offset = _foot_offset.limit_length(0.18)


## El metatarso hace de pivote. Al barrer desde una rodilla, abrir el apoyo
## por fuera de la trayectoria de la pierna que cruza.
func support_ankle(side: int, local: Vector3) -> Vector3:
	var ball := Vector3(side * 0.18, ANKLE_HEIGHT, -0.16)
	if crouched:
		ball = Vector3(side * 0.29, ANKLE_HEIGHT, 0.06)
	ball.z = lerpf(ball.z, 0.20, brake)
	var heel := Vector3.BACK.rotated(Vector3.UP, pivot) * TOE_FORWARD
	return local.lerp(ball + heel + _foot_offset, plant)


## Mezclar el destino del tobillo antes de resolver ambos huesos. Interpolar
## muslo y tibia por separado puede invertir la rodilla o hundir el pie.
func apply(rig: Skeleton3D, leg: Array, frame: Transform3D) -> void:
	if weight <= 0.001 or -1 in leg:
		return
	var hip := rig.get_bone_global_pose(leg[0])
	var knee := rig.get_bone_global_pose(leg[1])
	var foot := rig.get_bone_global_pose(leg[2])
	var upper := hip.origin.distance_to(knee.origin)
	var lower := knee.origin.distance_to(foot.origin)
	var goal := frame * _ankle - hip.origin
	var to_ankle := (foot.origin - hip.origin).lerp(goal, weight)
	if goal.is_zero_approx() or to_ankle.is_zero_approx() or minf(upper, lower) < 0.0001:
		return
	var axis := to_ankle.normalized()
	var distance := clampf(to_ankle.length(), absf(upper - lower) + 0.001 * upper, (upper + lower) * 0.997)
	var along := (upper * upper - lower * lower + distance * distance) / (2.0 * distance)
	var height := sqrt(maxf(0.0, upper * upper - along * along))
	var right := frame.basis.x.normalized()
	var up := frame.basis.y.normalized()
	# Transportar el plano de flexión original hasta el nuevo eje. Proyectar
	# la rodilla anterior sobre el eje nuevo la invierte al pasar por encima.
	var old_axis := hip.origin.direction_to(foot.origin)
	if old_axis.is_zero_approx():
		return
	var initial := (knee.origin - hip.origin).slide(old_axis).normalized()
	initial = Quaternion(old_axis, axis) * initial
	var desired := goal.normalized()
	var bend := right.cross(desired).normalized()
	if circular:
		bend = up.slide(desired).normalized()
	if bend.is_zero_approx():
		bend = initial
	else:
		bend = Quaternion(desired, axis) * bend.rotated(desired, _roll)
	if not initial.is_zero_approx() and weight < 1.0:
		bend = initial.rotated(axis, initial.signed_angle_to(bend, axis) * weight)
	if bend.is_zero_approx():
		return
	var thigh := axis * along + bend * height
	var shin := axis * distance - thigh
	var hinge := axis.cross(bend).normalized()
	_aim(rig, leg[0], hip, thigh.normalized(), hinge)
	_aim(rig, leg[1], rig.get_bone_global_pose(leg[1]), shin.normalized(), hinge)
	var ankle := rig.get_bone_global_pose(leg[2])
	var wanted := rig.get_bone_global_pose(leg[1]).basis.orthonormalized() * Basis(Vector3.RIGHT, _flex)
	ankle.basis = foot.basis.orthonormalized().slerp(wanted, weight).scaled(foot.basis.get_scale())
	rig.set_bone_global_pose(leg[2], ankle)


## En este rig +Y apunta al siguiente hueso y +X es el eje de flexión.
func _aim(rig: Skeleton3D, bone: int, pose: Transform3D, dir: Vector3, hinge: Vector3) -> void:
	var aligned := Basis(Quaternion(pose.basis.y.normalized(), dir)) * pose.basis.orthonormalized()
	var target := Basis(hinge, dir, hinge.cross(dir)).orthonormalized()
	pose.basis = aligned.slerp(target, weight).scaled(pose.basis.get_scale())
	rig.set_bone_global_pose(bone, pose)
