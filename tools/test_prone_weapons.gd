extends "res://tools/test_melee.gd"
## godot --headless --fixed-fps 60 --script tools/test_prone_weapons.gd

const VIEWS := {"boca abajo": 0.0, "costado derecho": PI / 2, "costado izquierdo": -PI / 2, "boca arriba": PI}
const ARM_BONES := ["LeftForeArm", "RightForeArm", "LeftHand", "RightHand"]
var rig: Skeleton3D
## Pose final, en ejes del personaje.
var _final := {}
var _lowest := INF
var _lowest_part := ""


func _run() -> void:
	for view in VIEWS:
		await _shoot(view)
	await _look_down()
	await _crawl()
	await _switching()
	await _off_hand()
	await _throwing()
	await _limits()
	stage.free()
	await process_frame
	print("Armas tumbado. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _lie(yaw := 0.0) -> void:
	fixture()
	rig = player.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	rig.skeleton_updated.connect(_snapshot)
	await frames(8)
	tap(KEY_Z)
	await frames(60)
	if yaw != 0.0:
		player.rotate_y(yaw)
		await frames(40)
	_lowest = INF


func _snapshot() -> void:
	for bone in ARM_BONES + ["LeftArm", "RightArm", "Head"]:
		_final[bone] = player.to_local(rig.to_global(rig.get_bone_global_pose(rig.find_bone("mixamorig_" + bone)).origin))
	var heights := {}
	for bone in ARM_BONES:
		heights[bone] = _final[bone].y
	var pose = player._weapons.pose
	if pose.active and pose.gripping():
		heights["boca"] = (pose.model.transform * pose.model.muzzle).y
	for part in heights:
		if heights[part] < _lowest:
			_lowest = heights[part]
			_lowest_part = part


func _pitch(angle: float) -> void:
	player.camera_mount.rotation.x = angle


func _shoot(view: String) -> void:
	for slot in [KEY_1, KEY_2]:
		await _lie(VIEWS[view])
		var ahead: Vector3 = player.global_basis * Vector3(0, 0, -6)
		var target := _dummy(ahead)
		var gun := &"pistol" if slot == KEY_1 else &"rifle"
		var label := "%s, %s" % [gun, view]
		await frames(4)
		tap(slot)
		await frames(30)
		var w = player._weapons
		check(player.is_prone and w.equipped == gun and w.pose.gripping(), "Encara el arma tumbado (%s)" % label)
		# La cámara queda algo desplazada: mirar al blanco desde ella.
		var origin: Vector3 = player.player_camera.global_position
		var to: Vector3 = target.global_position + Vector3.UP * 0.9 - origin
		player.rotation.y += (-player.player_camera.global_basis.z).signed_angle_to(Vector3(to.x, 0, to.z), Vector3.UP)
		_pitch(player.camera_mount.rotation.x + atan2(to.y, Vector2(to.x, to.z).length()) - asin(-player.player_camera.global_basis.z.y))
		await frames(20)
		_button(MOUSE_BUTTON_RIGHT, true)
		await frames(15)
		check(w.pose.aim == 1.0, "Apunta tumbado (%s)" % label)
		var capacity: int = w.ammo[gun]
		_click()
		await frames(6)
		check(w.ammo[gun] == capacity - 1, "Dispara tumbado (%s)" % label)
		check(target.vitality.wounds > 0.0, "El disparo llega al blanco (%s)" % label)
		var bore: Vector3 = -w.pose.model.basis.z
		check(bore.z < -0.9, "El cañón mira al frente (%s): %s" % [label, bore])
		await frames(40)
		var main: Vector3 = _final["RightHand"]
		var wrist: Vector3 = w.pose.model.transform * w.pose._wrist(true)
		var support: Vector3 = w.pose.model.transform * w.pose._wrist(false)
		check(main.distance_to(wrist) < 0.03, "La mano principal sujeta el arma (%s): %.3f" % [label, main.distance_to(wrist)])
		check(_final["LeftHand"].distance_to(support) < 0.04, "La otra mano la sostiene (%s): %.3f" % [label, _final["LeftHand"].distance_to(support)])
		check(_lowest > 0.03, "Nada entra en el suelo (%s): %.3f %s" % [label, _lowest, _lowest_part])
		tap(KEY_R)
		await frames(110)
		check(w.ammo[gun] == capacity, "Recarga tumbado (%s)" % label)
		_button(MOUSE_BUTTON_RIGHT, false)
		print(label, ": más bajo ", snappedf(_lowest, 0.001), " ", _lowest_part, " · arma ", w.pose.model.position.snappedf(0.01))


func _click() -> void:
	mouse(true)
	mouse(false)


func _look_down() -> void:
	for view in VIEWS:
		await _lie(VIEWS[view])
		tap(KEY_2)
		await frames(20)
		_lowest = INF
		for angle in [-0.4, -0.8, -1.2]:
			_pitch(angle)
			await frames(20)
		check(_lowest > 0.03, "Mirando al suelo no hunde el arma (%s): %.3f %s" % [view, _lowest, _lowest_part])


func _crawl() -> void:
	await _lie()
	tap(KEY_1)
	await frames(20)
	key(KEY_W, true)
	await frames(60)
	var w = player._weapons
	check(player.active_model_animation.ends_with("_crawl") and w.pose.loose == 1.0 and w.pose.model.visible, "Al arrastrarse el arma va en la mano")
	var ammo: int = w.ammo.pistol
	_click()
	await frames(14)
	check(w.ammo.pistol == ammo - 1 and w.pose.gripping(), "Un clic la encara y dispara sin parar de avanzar")
	await frames(70)
	check(w.pose.loose == 1.0 and w.ammo.pistol == ammo - 1, "Después vuelve al arrastre")
	key(KEY_W, false)
	await frames(40)
	check(w.pose.gripping(), "Quieto vuelve a encararla")


func _switching() -> void:
	await _lie()
	var w = player._weapons
	key(KEY_1, true)
	key(KEY_1, false)
	await frames(4)
	check(w.switching and w.equipped == &"pistol", "Tumbado también se saca con animación")
	await frames(40)
	check(not w.switching and w.pose.gripping(), "Y termina encarada")
	key(KEY_2, true)
	key(KEY_2, false)
	await frames(75)
	check(w.equipped == &"rifle" and w.pose.gripping(), "Cambia de arma tumbado")
	tap(KEY_Q)
	await frames(30)
	check(player._melee.lead_side == -1 and w.pose.side == 1, "Q cambia la cámara tumbado, no la mano")
	check(_lowest > 0.0, "Sacar y cambiar no hunde los brazos: %.3f %s" % [_lowest, _lowest_part])
	tap(KEY_Z)
	await frames(10)
	check(w.pose.loose_target, "Al levantarse no se usa")
	await frames(80)
	check(not player.is_prone and w.pose.lying == &"" and w.pose.gripping(), "De pie recupera el agarre normal")


func _off_hand() -> void:
	await _lie()
	player._off_hand.choose(&"pistol")
	await frames(20)
	var ammo: int = player._off_hand.ammo
	tap(KEY_F)
	await frames(30)
	check(player._off_hand.ammo == ammo - 1 and player._off_hand_pose.weight == 1.0, "La pistola secundaria dispara tumbado")
	check(_lowest > 0.03, "Su brazo no entra en el suelo: %.3f %s" % [_lowest, _lowest_part])


func _throwing() -> void:
	for slot in [KEY_1, KEY_4]:
		await _lie()
		tap(slot)
		await frames(20)
		var id: StringName = player._weapons.equipped
		key(KEY_G, true)
		await frames(20)
		key(KEY_G, false)
		await frames(4)
		check(player._weapons.equipped == &"unarmed" and not player.inventory.has(id), "Se puede lanzar tumbado (%s)" % id)


func _limits() -> void:
	await _lie()
	for slot in [KEY_0, KEY_3, KEY_4]:
		tap(slot)
		await frames(10)
		mouse(true)
		await frames(10)
		check(not player._melee.strike.is_busy(), "Tumbado no se golpea (%s)" % player._weapons.equipped)
		mouse(false)
	check(player._weapons.equipped == &"staff" and player._weapons.pose.model.visible, "La vara sigue en la mano")
