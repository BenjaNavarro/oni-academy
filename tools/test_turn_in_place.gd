extends "res://tools/test_player_actions.gd"
## Ejecutar con --headless --fixed-fps 60 --script tools/test_turn_in_place.gd.

var _skeleton: Skeleton3D
var _samples := 0
var _lowest_head := INF
var _step_height := 0.0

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
	print("Giro de pie: %d comprobaciones, %d fallos" % [checks, failures])
	quit(1 if failures else 0)
