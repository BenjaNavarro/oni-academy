extends "res://tools/test_melee.gd"
## godot --headless --fixed-fps 60 --script tools/test_punch_pose.gd
## Medir el rig tras ambos modificadores, antes de que se restaure el clip.

func _run() -> void:
	fixture()
	await frames(12)
	for lead in [1, -1]:
		if lead < 0:
			tap(KEY_Q)
			await frames(24)
		await _measure_punch(Vector2.ZERO)
		check(player._melee.strike.side == lead, "Sale la mano adelantada")
		await _measure_punch(Vector2.ZERO)
		check(player._melee.strike.side == -lead, "El segundo directo sale de atrás")
		for move in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN, Vector2.UP,
				Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			await _measure_punch(move)
	await _punch_pair()
	await _links()
	key(KEY_C, true)
	await frames(36)
	await _measure_punch(Vector2.ZERO)
	await _measure_punch(Vector2.RIGHT)
	key(KEY_C, false)
	fixture()
	player.scale = Vector3.ONE * 2.0
	player.rotation.y = 1.2
	await frames(16)
	await _measure_punch(Vector2.ZERO)
	key(KEY_A, true)
	await frames(30)
	await _measure_punch(Vector2.LEFT, true)
	key(KEY_A, false)
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	await frames(30)
	await _measure_punch(Vector2.UP, true, true)
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	stage.free()
	await process_frame
	print("Poses de puñetazo. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _bone_local(rig: Skeleton3D, bone: String) -> Transform3D:
	return player.global_transform.affine_inverse() * rig.global_transform * rig.get_bone_global_pose(rig.find_bone("mixamorig_" + bone))


func _measure_punch(move: Vector2, moving := false, running := false) -> void:
	player.stamina = player.max_stamina
	var start: Vector3 = player.global_position
	player._melee.press(&"attack", move, running)
	var strike: Strike = player._melee.strike
	var front: bool = strike.side == player._melee.lead_side
	var hook := Catalog.travel_sign(strike.cut) != 0
	var low: bool = player.is_crouching
	var side := "Right" if strike.side > 0 else "Left"
	var other := "Left" if strike.side > 0 else "Right"
	var label := "%s %s " % [Catalog.cut_name(strike.cut), side]
	var pivot := side if hook or Catalog.vertical_sign(strike.cut) > 0 or not front else other
	var step := other if pivot == side else side
	var rig := player.get_node("visuals/mixamo_base/Armature/Skeleton3D") as Skeleton3D
	var data := {"error": 0.0, "turn": 0.0, "drift": 0.0, "lift": 0.0, "height": 0.0,
		"span": 0.0, "load": 0.0, "advance": 0.0, "heel": 0.0, "knee_step": 0.0}
	var measure := func() -> void:
		if not strike.is_busy():
			return
		var hips := _bone_local(rig, "Hips")
		var foot := _bone_local(rig, step + "Foot").origin
		var knee := _bone_local(rig, pivot + "Leg").origin
		if data.has("knee"):
			data.knee_step = maxf(data.knee_step, knee.distance_to(data.knee))
		data.knee = knee
		if strike.phase == Strike.Phase.WINDUP:
			data.load = hips.origin.y
			data.lift = maxf(data.lift, foot.y)
		if strike.phase != Strike.Phase.ACTIVE or strike.active_sweep() < 0.20:
			return
		var target := Catalog.limb_path(strike.tech, strike.side, strike.active_sweep())
		target.z *= -1.0
		var fist := _bone_local(rig, side + "HandMiddle1").origin
		var wrist := _bone_local(rig, side + "Hand").origin
		var toe := _bone_local(rig, pivot + "ToeBase").origin
		if not data.has("toe"):
			data.toe = toe
		var yaw := Vector3.FORWARD.signed_angle_to(hips.basis.z.slide(Vector3.UP), Vector3.UP)
		data.turn = maxf(data.turn, strike.side * yaw)
		data.height = hips.origin.y
		data.error = maxf(data.error, target.distance_to(fist))
		data.span = maxf(data.span, wrist.distance_to(_bone_local(rig, side + "Arm").origin))
		data.drift = maxf(data.drift, toe.distance_to(data.toe))
		data.heel = maxf(data.heel, _bone_local(rig, pivot + "Foot").origin.y)
		data.advance = maxf(data.advance, -foot.z)
	rig.skeleton_updated.connect(measure)
	await frames(52)
	rig.skeleton_updated.disconnect(measure)
	player._melee.release(&"attack")
	check(data.has("toe"), label + "alcanza la fase activa")
	check(data.error < strike.tech.radius, label + "nudillos dentro del contacto (%.3f m)" % data.error)
	check(data.knee_step < 0.25, label + "rodilla sin saltos (%.3f m)" % data.knee_step)
	check(player._melee_pose.punch.weight == 0.0, label + "vuelve a guardia")
	if moving:
		check(data.turn < deg_to_rad(80.0), label + "no duplica el giro de la marcha")
		return
	check(player.global_position.distance_to(start) < 0.01, label + "el paso no desplaza la cápsula")
	check(data.drift < 0.025, label + "pivote estable (%.3f m)" % data.drift)
	if low:
		check(data.turn < 0.4, label + "giro corto con la rodilla apoyada")
		return
	check(data.heel > 0.11, label + "despega el talón de impulso")
	check(data.lift > 0.11, label + "levanta el pie antes de plantarlo")
	var angle := 0.60 if hook else (0.23 if front else 0.43)
	check(data.turn > angle, label + "la cadera acompaña al puño")
	if strike.cut == Catalog.Cut.STRAIGHT:
		check(data.span > 0.52, label + "extiende el brazo")
		if front:
			check(data.advance > 0.33, label + "adelanta el pie de guardia")
	if strike.cut == Catalog.Cut.UP:
		check(data.height > data.load + 0.05, label + "empuja desde las piernas")
	if strike.cut == Catalog.Cut.DOWN:
		check(data.height < data.load - 0.035, label + "baja el peso al impactar")


## Una entrada anticipada comienza en el primer paso disponible de la
## recuperación, cuando el pie todavía está volviendo a la guardia.
func _punch_pair() -> void:
	player.stamina = player.max_stamina
	var rig := player.get_node("visuals/mixamo_base/Armature/Skeleton3D") as Skeleton3D
	var strike: Strike = player._melee.strike
	mouse(true)
	await frames(16)
	mouse(false)
	var first := strike.sequence
	var foot := "LeftFoot" if player._melee.lead_side < 0 else "RightFoot"
	var data := {"gap": INF, "turn": INF}
	var measure := func() -> void:
		var ankle := _bone_local(rig, foot).origin
		var hips := _bone_local(rig, "Hips").basis.z
		if strike.sequence == first:
			data.ankle = ankle
			data.hips = hips
		elif data.has("ankle") and data.gap == INF:
			data.gap = ankle.distance_to(data.ankle)
			data.turn = hips.angle_to(data.hips)
	rig.skeleton_updated.connect(measure)
	mouse(true)
	await frames(34)
	mouse(false)
	rig.skeleton_updated.disconnect(measure)
	check(strike.sequence == first + 1, "El segundo clic enlaza el cruzado")
	check(data.gap < 0.04, "El pie continúa el paso entre ambos directos")
	check(data.turn < 0.08, "La pelvis conserva su orientación al enlazar")
	await frames(12)


func _links() -> void:
	var pose = player._melee_pose.punch
	player.stamina = player.max_stamina
	player._melee.press(&"attack", Vector2.ZERO, false)
	await frames(3)
	player._melee.press(&"block-aim", Vector2.ZERO, false)
	player._melee.release(&"block-aim")
	await frames(4)
	check(player._melee.strike.feint and pose.weight > 0.0, "El amague insinúa el paso")
	player._melee.press(&"attack", Vector2.RIGHT, false)
	await frames(14)
	check(player._melee.strike.cut == Catalog.Cut.RIGHT and absf(pose.yaw) > 0.45, "El gancho retoma el apoyo")
	player._melee.cancel_strike()
	await frames(10)
	check(pose.weight == 0.0 and pose.hips.is_zero_approx() and pose.pivot.is_zero_approx(),
		"Interrumpir suelta ambos apoyos")
