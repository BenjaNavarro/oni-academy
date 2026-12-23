extends "res://tools/test_player_actions.gd"
## Ejecutar con --headless --fixed-fps 60 --script tools/test_turn_in_place.gd.

var _skeleton: Skeleton3D
var _samples := 0
var _lowest_head := INF
var _step_height := 0.0
var _lowest_toe := INF

# Leer la pose modificada antes de que Skeleton3D restaure los huesos.
func _sample_turn() -> void:
	_samples += 1
	_lowest_head = minf(_lowest_head, _joint_position(_skeleton, "Head").y)
	var left := _joint_position(_skeleton, "LeftFoot").y
	var right := _joint_position(_skeleton, "RightFoot").y
	_step_height = maxf(_step_height, absf(left - right))

func _run() -> void:
	var world := fixture()
	var p = world.get_node("Player")
	p.movement_input.uses_device_input = true
	_skeleton = p._turn_in_place.get_parent()
	for frame in 12:
		await physics_frame
	var standing_height := _joint_position(_skeleton, "Head").y
	var hips := _skeleton.find_bone("mixamorig_Hips")
	var spine := _skeleton.find_bone("mixamorig_Spine")
	var hips_scale := _skeleton.get_bone_pose_scale(hips)
	var spine_scale := _skeleton.get_bone_pose_scale(spine)
	var mouse := InputEventMouseMotion.new()
	for frame in 1300:
		if frame in [70, 270, 370, 630, 720, 1050]:
			_tap_prone(p)
		p.movement_input.move = Vector2.DOWN if p.is_prone and frame % 64 < 32 else Vector2.ZERO
		if frame == 1080:
			# Dar medio segundo al personaje para terminar de levantarse.
			p._turn_in_place.modification_processed.connect(_sample_turn)
		mouse.relative = Vector2(18.0 if frame % 220 < 110 else -19.5, 0.0)
		p._input(mouse)
		await physics_frame
	check(_skeleton.get_bone_pose_scale(hips) == hips_scale, "El giro tumbado conserva la escala de la cadera")
	check(_skeleton.get_bone_pose_scale(spine) == spine_scale, "El giro tumbado conserva la escala de la columna")
	check(_samples > 100 and _step_height > 0.045, "Los pies dan pasos al volver a girar de pie")
	check(_lowest_head > standing_height - 0.08, "El torso sigue erguido durante los pasos de giro")
	await dispose(world)
	await _test_kneel()
	for weapon in [&"unarmed", &"baton", &"staff"]:
		await _test_guard_pivot(weapon)
	print("Giro de pie y apoyo de rodilla: %d comprobaciones, %d fallos" % [checks, failures])
	quit(1 if failures else 0)

func _sample_feet() -> void:
	for bone in ["LeftToeBase", "LeftToe_End", "RightToeBase", "RightToe_End"]:
		_lowest_toe = minf(_lowest_toe, _joint_position(_skeleton, bone).y)

func _test_kneel() -> void:
	var world := fixture()
	var p = world.get_node("Player")
	p.movement_input.uses_device_input = true
	_skeleton = p._turn_in_place.get_parent()
	for frame in 12:
		await physics_frame
	_skeleton.skeleton_updated.connect(_sample_feet)
	p.movement_input.held.assign([&"crouch"])
	p.movement_input.action_pressed.emit(&"crouch")
	for frame in 30:
		await physics_frame
	check(p.active_model_animation == "runtime/crouch_kneel", "C en reposo apoya una rodilla")
	var mouse := InputEventMouseMotion.new()
	var supported := true
	for frame in 180:
		mouse.relative = Vector2(12 if frame < 90 else -12, 0)
		p._input(mouse)
		await physics_frame
		# El centro de la articulación queda a un radio del suelo.
		var knee := _joint_position(_skeleton, "RightLeg").y
		supported = supported and absf(knee - 0.061) < 0.005 and _joint_position(_skeleton, "LeftLeg").y > 0.45
	check(supported, "La respiración y el giro mantienen el apoyo de una sola rodilla")
	p.movement_input.move = Vector2.UP
	for frame in 38:
		await physics_frame
	check(p.active_model_animation == "runtime/crouch_walk", "La rodilla se despega al caminar")
	p.movement_input.move = Vector2.ZERO
	for frame in 65:
		await physics_frame
	check(absf(_joint_position(_skeleton, "RightLeg").y - 0.061) < 0.005, "Recupera el apoyo al detenerse")
	p.movement_input.held.clear()
	p.movement_input.action_released.emit(&"crouch")
	for frame in 28:
		await physics_frame
	check(p.active_model_animation == "runtime/idle" and _joint_position(_skeleton, "RightLeg").y > 0.45, "Se levanta al soltar C")
	check(_lowest_toe > -0.005 and _lowest_toe < 0.01, "Las puntas de los pies respetan el suelo durante la transición")
	await dispose(world)


func _test_guard_pivot(weapon: StringName) -> void:
	var world := fixture()
	var p = world.get_node("Player")
	p.movement_input.uses_device_input = true
	_skeleton = p._turn_in_place.get_parent()
	var pose := {}
	# Leer después de ambos modificadores para medir los apoyos visibles.
	_skeleton.skeleton_updated.connect(func():
		for joint in ["Hips", "LeftFoot", "RightFoot", "LeftToeBase", "RightToeBase"]:
			pose[joint] = p.to_local(_joint_position(_skeleton, joint))
	)
	for frame in 12:
		await physics_frame
	p._weapons.select(weapon)
	check(p._weapons.equipped == weapon, "Equipo de la prueba de giro en guardia: %s" % weapon)
	p.movement_input.emit_action(&"block-aim", true)
	var mouse := InputEventMouseMotion.new()
	for side in [1, -1]:
		var front: int = -side if weapon == &"staff" else side
		if side == -1:
			p.movement_input.emit_action(&"bow", true)
		for frame in 30:
			await physics_frame
		var rest: Vector3 = pose.RightFoot - pose.LeftFoot
		var height: float = pose.Hips.y
		var start: Vector3 = p.position
		var fixed: Vector3 = p.to_global(pose.LeftFoot)
		var stable := true
		var planted := true
		var lifted := Vector2.ZERO
		for frame in 180:
			# Corrección de 10°, giro amplio y cambio de sentido sin WASD.
			var degrees := 0.0
			if frame < 10:
				degrees = 1.0
			elif frame >= 36 and frame < 80:
				degrees = -2.0
			elif frame >= 80 and frame < 116:
				degrees = 2.5
			mouse.relative = Vector2(-deg_to_rad(degrees) / p.mouse_sensitivity, 0.0)
			p._input(mouse)
			await physics_frame
			if frame == 9:
				check(fixed.distance_to(p.to_global(pose.LeftFoot)) < 0.005, "Un ajuste pequeño deja el pie plantado")
			var gap: Vector3 = pose.RightFoot - pose.LeftFoot
			stable = stable and -gap.z * front > 0.28 and gap.x > 0.035 and absf(pose.Hips.y - height) < 0.025
			planted = planted and minf(pose.LeftToeBase.y, pose.RightToeBase.y) < 0.015
			lifted.x = maxf(lifted.x, pose.LeftToeBase.y)
			lifted.y = maxf(lifted.y, pose.RightToeBase.y)
		check(stable and p._melee.guard.active, "El giro conserva la altura y la pierna adelantada de la guardia")
		check(planted and minf(lifted.x, lifted.y) > 0.02, "Ambos pies dan pasos de giro manteniendo un apoyo")
		check(p.position.distance_to(start) < 0.001, "Pivotar en guardia no desplaza la cápsula")
		check(rest.distance_to(pose.RightFoot - pose.LeftFoot) < 0.005, "Al parar recupera la base de guardia")
	await dispose(world)
