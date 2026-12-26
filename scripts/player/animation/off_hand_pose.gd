extends SkeletonModifier3D
## Brazo de la mano secundaria: pistola baja o apuntando, consumible en la palma o al
## usarlo, la palma hacia lo que sostiene con telequinesis y el gesto de lanzarlo. El
## escudo va caído, en guardia, levantado, golpeando o sacudido por un impacto. El
## objeto se coloca a partir de la mano ya resuelta.

const WeaponPose = preload("res://scripts/player/animation/weapon_pose.gd")
const ArmIK = preload("res://scripts/player/animation/arm_ik.gd")
const WeaponModel = preload("res://scripts/player/weapons/weapon_model.gd")
const ItemModels = preload("res://scripts/inventory/item_models.gd")
const OffHand = preload("res://scripts/player/off_hand.gd")
const Strike = preload("res://scripts/player/melee/melee_strike.gd")
const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")

const BLEND_TIME := 0.15
const AIM_RESPONSE := 14.0
## Muñeca respecto del modelo de la pistola (mismo agarre que en la mano principal).
const PISTOL_WRIST := Vector3(0.033, -0.008, 0.077)
## Consumible apoyado en la palma: +Y del hueso son los dedos y +Z la palma.
const PALM_OFFSET := Vector3(0.0, 0.075, 0.045)
const ITEM_SIZE := 0.16
## Tiempo en levantar o bajar el escudo (s).
const SHIELD_RAISE_TIME := 0.09

var hand: OffHand
## -1 = mano izquierda, +1 = derecha: la contraria al arma principal.
var side := -1
## Se puede mover el brazo (no en maniobras, con el menú abierto ni cargando algo).
var allowed := true
## Mostrar el objeto (oculto si las dos manos cargan algo o el menú está abierto).
var show_item := true
## Punto de mira en el espacio del cuerpo.
var aim_point := Vector3.FORWARD * 100.0
## Telequinesis: la palma apunta al objeto que flota (espacio del cuerpo).
var reaching := false
var reach_point := Vector3.ZERO
## Combate del personaje (melee_controller.gd): guardia y golpes con el escudo.
var melee: RefCounted
## Pose de la mano principal: calcula también el gesto de la segunda arma.
var weapon_pose: WeaponPose
## La mano principal lleva un arma de fuego: el escudo le deja sitio para asomar.
var gun_beside := false
## Cuánto está levantado el escudo (0..1).
var shield_raise := 0.0
var _shield_ready := 0.0
var _shield_low := 0.0
var weight := 0.0
var model: Node3D
var muzzle := Vector3.ZERO

## Postura tumbada (ver weapon_pose.gd), o vacía.
var lying: StringName = &""
## Altura mínima de la muñeca tumbado: sobre el suelo, o sobre el vientre boca arriba.
const LYING_WRIST := 0.10
const SUPINE_WRIST := 0.44
var _body: CharacterBody3D
var _rig: Skeleton3D
var _hands: Array[int] = []
var _shoulders: Array[int] = []
var _built: StringName = &""
var _built_side := 0
## Orientación del escudo posado, en ejes del personaje.
var _posed_facing := Basis()
var _aim := 0.0


func setup(body: CharacterBody3D, rig: Skeleton3D, off_hand: OffHand) -> void:
	_body = body
	_rig = rig
	hand = off_hand
	for prefix in ["mixamorig_Left", "mixamorig_Right"]:
		_hands.append(rig.find_bone(prefix + "Hand"))
		_shoulders.append(rig.find_bone(prefix + "Arm"))
	model = Node3D.new()
	model.name = "OffHandItem"
	body.add_child(model)
	# Derribado, lo que lleva sigue a la mano.
	set_meta(&"keep_with_ragdoll", true)
	rig.add_child(self)


func _index() -> int:
	return 0 if side < 0 else 1


func _shoulder() -> Vector3:
	return _body.to_local(_rig.to_global(_rig.get_bone_global_pose(_shoulders[_index()]).origin))


func _holds_blade() -> bool:
	return hand.item in OffHand.BLADES


## Posición del objeto en la mano: la pistola reproduce el agarre de la principal.
func _grip_in_hand() -> Transform3D:
	if _holds_blade():
		var palm := Vector3(-side, 0, 0)
		var axes := Basis(Vector3.DOWN.cross(palm), Vector3.DOWN, palm)
		return Transform3D(axes, weapon_pose.off_wrist()).affine_inverse()
	if hand.item == &"pistol":
		# Dedos (+Y) a lo largo del cañón (-Z del modelo); palma (+Z) hacia -side en X.
		var z := -Vector3.UP
		var x := Vector3.BACK * -side
		var grip_basis := Basis(x, z.cross(x), z)
		var wrist := Vector3(PISTOL_WRIST.x * side, PISTOL_WRIST.y, PISTOL_WRIST.z)
		return Transform3D(grip_basis, -(grip_basis * wrist))
	return Transform3D(Basis(), PALM_OFFSET)


func _rebuild() -> void:
	if _built == hand.item and _built_side == side:
		return
	_built = hand.item
	_built_side = side
	for child in model.get_children():
		child.queue_free()
	muzzle = Vector3.ZERO
	if hand.item == &"shield":
		model.add_child(ItemModels.shield())
	elif _holds_blade():
		var blade := WeaponModel.new()
		blade.build(hand.item)
		model.add_child(blade)
	elif hand.item == &"pistol":
		var gun := WeaponModel.new()
		gun.build(&"pistol")
		model.add_child(gun)
		muzzle = gun.muzzle
	elif OffHand.occupies(hand.item):
		var item := ItemModels.build(hand.item)
		if item:
			var bounds := ItemModels.bounds(item)
			var longest := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
			if longest > ITEM_SIZE:
				item.scale = Vector3.ONE * (ITEM_SIZE / longest)
			item.position = -bounds.get_center() * item.scale
			model.add_child(item)


## Muñeca objetivo (espacio del cuerpo), base de la mano y ejes de dedos y palma.
func _target(delta: float) -> Dictionary:
	var s := float(side)
	var shoulder := _shoulder()
	var forward := Vector3.FORWARD
	if hand.item == &"shield":
		return _shield_target(shoulder, delta)
	if _holds_blade():
		var grip := weapon_pose.off_grip()
		return {"wrist": grip * weapon_pose.off_wrist(), "frame": grip.basis, "fingers": Vector3.DOWN, "palm": Vector3(-s, 0, 0)}
	if hand.item == &"pistol":
		_aim = move_toward(_aim, 1.0 if hand.aim_left > 0.0 else 0.0, delta * 6.0)
		var aim_dir := shoulder.direction_to(aim_point)
		var low_dir := Vector3(s * 0.25, -0.55 if lying == &"" else -0.05, -0.8).normalized()
		var dir := low_dir.slerp(aim_dir, smoothstep(0.0, 1.0, _aim))
		var gun := Basis.looking_at(dir, Vector3.UP)
		var reach := lerpf(0.40, 0.52, _aim)
		var wrist := shoulder + dir * reach
		return {"wrist": wrist, "frame": gun, "fingers": Vector3.FORWARD, "palm": Vector3(-s, 0, 0)}
	_aim = 0.0
	if reaching and hand.cast_left <= 0.0:
		var to_item := shoulder.direction_to(reach_point)
		# Brazo extendido hacia el objeto, con un leve temblor de esfuerzo.
		var tremble := sin(Time.get_ticks_msec() * 0.031) * 0.006
		var wrist := shoulder + to_item * 0.5 + Vector3(0, tremble, 0)
		var palm_frame := Basis.looking_at(to_item, Vector3.UP)
		return {"wrist": wrist, "frame": palm_frame, "fingers": Vector3.UP, "palm": Vector3.FORWARD}
	if hand.cast_left > 0.0:
		var c := 1.0 - hand.cast_left / OffHand.CAST_TIME
		var thrust := sin(PI * minf(c * 1.3, 1.0))
		var wrist := shoulder + Vector3(s * 0.02, -0.06, 0.0) + forward * (0.22 + 0.34 * thrust)
		return {"wrist": wrist, "frame": Basis(), "fingers": Vector3.UP, "palm": Vector3.FORWARD}
	# Consumible: en la palma a un lado; al usarlo sube al pecho y se aplica.
	var hold := shoulder + (Vector3(s * 0.10, -0.40, -0.24) if lying == &"" else Vector3(s * 0.10, -0.15, -0.36))
	var use := hand.use_progress()
	var lift := smoothstep(0.0, 0.25, use) * (1.0 - smoothstep(0.85, 1.0, use))
	var apply := shoulder + Vector3(-s * 0.10, -0.20, -0.20) + Vector3(0, 0.02 * sin(TAU * 3.0 * use), 0)
	return {"wrist": hold.lerp(apply, lift), "frame": Basis(), "fingers": Vector3(0, 0.25, -1).normalized(), "palm": Vector3.UP}


## Caído junto al costado, en guardia o cubriendo el frente. `facing` es hacia donde
## mira la cara del escudo.
func _shield_target(shoulder: Vector3, delta: float) -> Dictionary:
	var s := float(side)
	var guard = melee.guard
	var strike: Strike = melee.strike
	var bashing: bool = strike.is_busy() and strike.kind == Catalog.Kind.BASH
	var extension := 0.0
	var wind := 0.0
	if bashing:
		var p := strike.progress()
		if strike.phase == Strike.Phase.WINDUP or strike.feint:
			wind = smoothstep(0.0, 1.0, strike.windup_progress()) * (1.0 - strike.feint_return())
		elif strike.phase == Strike.Phase.ACTIVE:
			extension = smoothstep(0.0, 0.6, lerpf(strike.entry_sweep, 1.0, p))
			wind = 1.0 - extension
		else:
			extension = 1.0 - smoothstep(0.1, 0.9, p)
	# Atacando con la otra mano, el escudo se queda a medio camino.
	var raised := 1.0 if guard.active or bashing else (0.3 if strike.is_busy() else 0.0)
	shield_raise = move_toward(shield_raise, raised, delta / SHIELD_RAISE_TIME)
	_shield_ready = move_toward(_shield_ready, 1.0 if melee.readiness > 0.3 else 0.0, delta * 5.0)
	_shield_low = move_toward(_shield_low, 1.0 if guard.low else 0.0, delta * 8.0)
	var up := smoothstep(0.0, 1.0, shield_raise)
	var guard_blend := smoothstep(0.0, 1.0, _shield_ready)

	var relaxed := Vector3(s * 0.15, -0.42, -0.10)
	var guarded := Vector3(s * 0.08, -0.32, -0.25)
	var covering := Vector3(-s * (0.09 if gun_beside else 0.15), -0.17 - 0.07 * _shield_low, -0.36)
	var offset := relaxed.lerp(guarded, guard_blend).lerp(covering, up)
	var facing := Vector3(s * 0.95, 0, -0.32).normalized().slerp(Vector3(s * 0.38, 0, -0.92).normalized(), guard_blend)
	facing = facing.slerp(Vector3(-s * 0.04, 0.02, -1).normalized(), up)
	# Golpe: recoger el brazo y lanzar la cara del escudo al frente.
	offset += Vector3(s * 0.04, -0.02, 0.15) * wind + Vector3(-s * 0.03, 0.03, -0.24) * extension
	# Desvío: barrido hacia fuera y arriba.
	var flash: float = guard.parry_flash
	offset += Vector3(s * 0.16, 0.08, -0.08) * flash
	facing = facing.slerp(Vector3(s * 0.6, 0.15, -0.78).normalized(), flash)
	# Impacto: el escudo retrocede contra el cuerpo y se inclina.
	var jolt: float = melee.shield_impact
	offset += Vector3(0, -0.03, 0.11) * jolt
	facing = facing.slerp(Vector3(0, 0.3, -0.95).normalized(), jolt * 0.6)

	var frame := Basis.looking_at(facing, Vector3.UP)
	var fingers := Vector3(-s * 0.45, -0.9, 0).normalized().slerp(Vector3(-s, 0, 0), maxf(guard_blend, up))
	return {"wrist": shoulder + offset, "frame": frame, "fingers": fingers, "palm": Vector3.FORWARD}


## Escudo sujeto al antebrazo, sin pose propia: sigue al hueso de la mano.
func _strapped(hand_xf: Transform3D) -> Transform3D:
	var bone := hand_xf.basis.orthonormalized()
	return Transform3D(Basis(-bone.x, -bone.y, bone.z), hand_xf.origin + bone.y * 0.05)


func _place_model(i: int) -> void:
	var hand_xf := (_rig.global_transform * _rig.get_bone_global_pose(_hands[i])).orthonormalized()
	if hand.item != &"shield":
		model.global_transform = hand_xf * _grip_in_hand()
		return
	var strapped := _strapped(hand_xf)
	if weight <= 0.0 or _posed_facing == Basis():
		model.global_transform = strapped
		return
	var posed := Transform3D((_body.global_basis.orthonormalized() * _posed_facing).orthonormalized(), hand_xf.origin)
	model.global_transform = strapped.interpolate_with(posed, smoothstep(0.0, 1.0, weight))


func _process_modification_with_delta(delta: float) -> void:
	if _body == null or hand == null:
		return
	_rebuild()
	# Con el ragdoll al mando no se mueve el brazo.
	if _body.is_knocked_down:
		weight = 0.0
		shield_raise = 0.0
		if model.visible:
			_place_model(_index())
		return
	var posing := OffHand.occupies(hand.item) or hand.cast_left > 0.0 or reaching
	weight = move_toward(weight, 1.0 if posing and allowed else 0.0, delta / BLEND_TIME)
	var i := _index()
	if weight > 0.0:
		var target := _target(delta)
		_posed_facing = target.frame if hand.item == &"shield" else Basis()
		var to_rig := _rig.global_transform.affine_inverse() * _body.global_transform
		var local: Vector3 = target.wrist
		if lying != &"":
			local.y = maxf(local.y, SUPINE_WRIST if lying == &"prone_supine" else LYING_WRIST)
		var wrist: Vector3 = to_rig * local
		var frame: Basis = to_rig.basis * (target.frame as Basis)
		var pole := to_rig.basis * (Vector3(0.95 * side, -0.6, 0.2) if hand.item == &"shield"
			else Vector3(0.7 * side, -0.9, 0.35))
		if lying != &"":
			pole = WeaponPose.lying_pole(_rig, _body, _hands[i], wrist)
		_solve_weighted(i, wrist, pole, frame, target.fingers, target.palm, smoothstep(0.0, 1.0, weight))
		_curl(i)
	model.visible = show_item and OffHand.occupies(hand.item)
	if model.visible:
		_place_model(i)


func _solve_weighted(i: int, wrist: Vector3, pole: Vector3, frame: Basis, fingers: Vector3, palm: Vector3, w: float) -> void:
	var bone := _hands[i]
	var elbow := _rig.get_bone_parent(bone)
	var bones := [_rig.get_bone_parent(elbow), elbow, bone]
	var before := []
	for b in bones:
		before.append(_rig.get_bone_pose_rotation(b))
	ArmIK.solve(_rig, bone, wrist, pole, frame, fingers, palm)
	if w >= 1.0:
		return
	for j in bones.size():
		var after := _rig.get_bone_pose_rotation(bones[j])
		_rig.set_bone_pose_rotation(bones[j], (before[j] as Quaternion).slerp(after, w))


## Cierra los dedos alrededor del objeto (abiertos al empujar).
func _curl(i: int) -> void:
	if not OffHand.occupies(hand.item):
		return
	var prefix := "mixamorig_Left" if i == 0 else "mixamorig_Right"
	for finger in ["Index", "Middle", "Ring", "Pinky"]:
		for joint in range(1, 4):
			var bone := _rig.find_bone(prefix + "Hand" + finger + str(joint))
			if bone < 0:
				continue
			var curl: float = [0.18, 1.0, 0.8][joint - 1] * (1.0 if hand.item == &"pistol" or _holds_blade() else 0.6)
			if hand.item == &"shield":
				curl = [1.0, 1.35, 0.9][joint - 1]
			var rest := _rig.get_bone_rest(bone).basis.get_rotation_quaternion()
			_rig.set_bone_pose_rotation(bone, rest * Quaternion(Vector3.RIGHT, curl))
