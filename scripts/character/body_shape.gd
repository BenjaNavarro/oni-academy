extends SkeletonModifier3D
## Medidas del cuerpo. Los anchos ensanchan la malla alrededor de cada hueso cambiando la piel
## (Skin), así que ni pesan ni se heredan de un hueso a otro; los largos separan las
## articulaciones, antes que cualquier pose. La altura es la escala del personaje (player.gd).

const Person = preload("res://scripts/character/person.gd")

## Lo que cambia cada medida en su tope (±5).
const HEAD := 0.16
const NECK_LENGTH := 0.45
const NECK_WIDTH := 0.28
const SHOULDER_HEIGHT := 0.18
const SHOULDER_WIDTH := 0.22
const CHEST := 0.18
const WAIST := 0.22
const ARM_SIZE := 0.30
const ARM_LENGTH := 0.10
const LEG_LENGTH := 0.09
const THIGH := 0.24
const CALF := 0.26
## Altura del tobillo sobre el suelo (m): es lo que no se estira de la pierna.
const ANKLE := 0.09

var _body: CharacterBody3D
var _hips := -1
var _leg := 1.0
var _unit := 0.01
## Hueso -> factor de su distancia al padre.
var _reach := {}
## Hombro -> lo que sube respecto del pecho (unidades del esqueleto).
var _raise := {}


## `body`: null en el muñeco del menú.
func setup(body: CharacterBody3D, rig: Skeleton3D, look: Dictionary) -> void:
	_body = body
	name = "BodyShape"
	# Los largos valen también en el suelo; no se mueve de su sitio, el primero.
	set_meta(&"shapes_body", true)
	rig.add_child(self)
	rig.move_child(self, 0)
	_unit = rig.global_basis.x.length() / (body.global_basis.x.length() if body else 1.0)
	refit(look)


## ¿Hace falta?
static func changes(look: Dictionary) -> bool:
	var plain := preload("res://scripts/character/character_look.gd").defaults()
	for id in [&"weight", &"fat", &"head_height", &"head_width", &"neck_length", &"neck_width", &"shoulder_height", &"shoulder_width",
			&"chest", &"waist", &"arm_size", &"arm_length", &"leg_length", &"thigh", &"calf", &"height"]:
		if look[id] != plain[id]:
			return true
	return false


func refit(look: Dictionary) -> void:
	var rig := get_skeleton()
	_hips = rig.find_bone("mixamorig_Hips")
	_leg = _by(look, &"leg_length", LEG_LENGTH)
	var arm := _by(look, &"arm_length", ARM_LENGTH)
	var wide := _wide(look)
	_reach.clear()
	_raise.clear()
	_reach[rig.find_bone("mixamorig_Head")] = _by(look, &"neck_length", NECK_LENGTH)
	for side in ["mixamorig_Left", "mixamorig_Right"]:
		_reach[rig.find_bone(side + "Arm")] = wide
		_reach[rig.find_bone(side + "ForeArm")] = arm
		_reach[rig.find_bone(side + "Hand")] = arm
		_reach[rig.find_bone(side + "Leg")] = _leg
		_reach[rig.find_bone(side + "Foot")] = _leg
		_raise[rig.find_bone(side + "Shoulder")] = (_by(look, &"shoulder_height", SHOULDER_HEIGHT) - 1.0) * 0.17 / _unit
	_wear(rig, look)


static func _by(look: Dictionary, id: StringName, amount: float) -> float:
	return 1.0 + float(look[id]) / 5.0 * amount


## Separación de los hombros. Un cuerpo gordo aparta los brazos: si no, se le hundirían.
static func _wide(look: Dictionary) -> float:
	return _by(look, &"shoulder_width", SHOULDER_WIDTH) * (1.0 + 0.20 * float(look.fat) / 10.0)


## Lo que ensancha el peso por igual: el volumen que pide a esa altura.
static func _bulk(look: Dictionary) -> float:
	const Look = preload("res://scripts/character/character_look.gd")
	var tall := Look.size_of(look)
	return clampf(sqrt(float(look.weight) / Look.WEIGHT / (tall * tall * tall)), 0.82, 1.30)


## Cuánto se ensancha la malla alrededor de cada hueso: x de lado, y a lo largo, z de fondo.
static func _swell(look: Dictionary) -> Dictionary:
	var bulk := _bulk(look)
	var fat := float(look.fat) / 10.0
	var soft := lerpf(1.0, bulk, 0.35)
	var chest := _by(look, &"chest", CHEST) * bulk
	var waist := _by(look, &"waist", WAIST) * bulk
	var arm := _by(look, &"arm_size", ARM_SIZE) * bulk * (1.0 + 0.14 * fat)
	var arm_length := _by(look, &"arm_length", ARM_LENGTH)
	var leg := _by(look, &"leg_length", LEG_LENGTH)
	var thigh := _by(look, &"thigh", THIGH) * bulk * (1.0 + 0.16 * fat)
	var calf := _by(look, &"calf", CALF) * bulk * (1.0 + 0.06 * fat)
	var neck := _by(look, &"neck_width", NECK_WIDTH) * bulk * (1.0 + 0.16 * fat)
	var wide := _wide(look)
	var head := _by(look, &"head_width", HEAD) * lerpf(1.0, bulk, 0.12) * (1.0 + 0.05 * fat)
	var hips := lerpf(waist, thigh, 0.5) * (1.0 + 0.06 * fat)
	return {
		&"Hips": Vector3(hips, 1.0, hips * (1.0 + 0.10 * fat)),
		&"Spine": Vector3(waist * (1.0 + 0.24 * fat), 1.0, waist * (1.0 + 0.50 * fat)),
		&"Spine1": Vector3(lerpf(waist, chest, 0.5) * (1.0 + 0.16 * fat), 1.0, lerpf(waist, chest, 0.5) * (1.0 + 0.36 * fat)),
		&"Spine2": Vector3(chest * lerpf(1.0, wide, 0.4) * (1.0 + 0.06 * fat), 1.0, chest * (1.0 + 0.26 * fat)),
		&"Neck": Vector3(neck, _by(look, &"neck_length", NECK_LENGTH), neck),
		&"Head": Vector3(head, _by(look, &"head_height", HEAD), head),
		&"Shoulder": Vector3(lerpf(1.0, arm, 0.6), wide, lerpf(1.0, arm, 0.6)),
		&"Arm": Vector3(arm, arm_length, arm),
		&"ForeArm": Vector3(lerpf(1.0, arm, 0.85), arm_length, lerpf(1.0, arm, 0.85)),
		&"Hand": Vector3.ONE * lerpf(1.0, arm, 0.3),
		&"UpLeg": Vector3(thigh, leg, thigh),
		&"Leg": Vector3(calf, leg, calf),
		&"Foot": Vector3.ONE * soft,
	}


## Cuánto se ensancha lo que va puesto sobre un hueso, en ejes del personaje.
static func fit(look: Dictionary, bone: StringName) -> Vector3:
	return _swell(look).get(StringName(String(bone).trim_prefix("mixamorig_")), Vector3.ONE)


## Lo mismo en un solo número, para la armadura.
static func girth(look: Dictionary, bone: StringName) -> float:
	var name := String(bone).trim_prefix("mixamorig_").trim_prefix("Left").trim_prefix("Right")
	var swell: Vector3 = _swell(look).get(StringName(name), Vector3.ONE)
	return maxf(1.0, (swell.x + swell.z) * 0.5)


func _wear(rig: Skeleton3D, look: Dictionary) -> void:
	var swell := _swell(look)
	# Las prendas comparten las medidas de enlace: basta hacer una vez cada una.
	var made := {}
	for mesh in Person.pieces(rig):
		# La medida recuerda la del modelo: volver a medir parte siempre de ella.
		var plain: Skin = mesh.skin.get_meta(&"plain", mesh.skin)
		if made.has(plain):
			mesh.skin = made[plain]
			continue
		var skin := plain.duplicate() as Skin
		for i in skin.get_bind_count():
			var bone := String(skin.get_bind_name(i)).trim_prefix("mixamorig_")
			var limb := StringName(bone.trim_prefix("Left").trim_prefix("Right"))
			if limb.begins_with("Hand") and limb != &"Hand":
				# Los dedos crecen con la mano, desde la muñeca.
				limb = &"Hand"
				var wrist := rig.get_bone_global_rest(rig.find_bone("mixamorig_" + bone.substr(0, bone.find("Hand") + 4)))
				var finger := rig.get_bone_global_rest(rig.find_bone(skin.get_bind_name(i)))
				var from := finger.affine_inverse() * wrist.origin
				var by: float = swell[limb].x
				skin.set_bind_pose(i, Transform3D(Basis.from_scale(Vector3.ONE * by), from * (1.0 - by)) * plain.get_bind_pose(i))
			elif limb == &"ToeBase":
				skin.set_bind_pose(i, Transform3D(Basis.from_scale(swell[&"Foot"]), Vector3.ZERO) * plain.get_bind_pose(i))
			elif swell.has(limb):
				skin.set_bind_pose(i, Transform3D(Basis.from_scale(swell[limb]), _shift(limb, look)) * plain.get_bind_pose(i))
		skin.set_meta(&"plain", plain)
		made[plain] = skin
		mesh.skin = skin


## La barriga crece hacia delante, no hacia los dos lados (unidades del esqueleto).
func _shift(limb: StringName, look: Dictionary) -> Vector3:
	var fat := float(look.fat) / 10.0
	match limb:
		&"Spine":
			return Vector3(0.0, 0.0, 0.035 * fat / _unit)
		&"Spine1":
			return Vector3(0.0, 0.0, 0.026 * fat / _unit)
	return Vector3.ZERO


func _process_modification_with_delta(_delta: float) -> void:
	var rig := get_skeleton()
	for bone: int in _reach:
		if _reach[bone] != 1.0:
			rig.set_bone_pose_position(bone, rig.get_bone_pose_position(bone) * float(_reach[bone]))
	for bone: int in _raise:
		if _raise[bone] != 0.0:
			rig.set_bone_pose_position(bone, rig.get_bone_pose_position(bone) + Vector3.UP * float(_raise[bone]))
	# Las piernas más largas levantan la cadera; tirado en el suelo, manda la física.
	if _leg != 1.0 and not (_body and _body._ragdoll.is_active):
		var at := rig.get_bone_pose_position(_hips)
		# En el esqueleto, arriba es -Z.
		var high := -at.z * _unit
		if high > ANKLE:
			at.z = -(ANKLE + (high - ANKLE) * _leg) / _unit
			rig.set_bone_pose_position(_hips, at)
