extends "res://tools/test_object_carry.gd"
## godot --headless --fixed-fps 60 --script tools/test_stairs.gd

const BotInput = preload("res://tools/test_player_modules.gd").BotInput
const StairsScene = preload("res://scenes/stairs.tscn")

var stairs


func _run() -> void:
	await _geometry()
	for sprint in [false, true]:
		await _cross(sprint)
	await _ball()
	stage.free()
	await process_frame
	print("Escalera. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


## Escalera desde z=0 hacia -Z, jugador `start` metros antes.
func _course(start: float) -> BotInput:
	if stage:
		stage.free()
	stage = Node3D.new()
	box(Vector3(0, -0.5, 0), Vector3(60, 1, 60))
	stairs = StairsScene.instantiate()
	stage.add_child(stairs)
	player = PlayerScene.instantiate()
	player.scale = Vector3.ONE
	player.position = Vector3(0, 0, start)
	var bot := BotInput.new()
	player.movement_input = bot
	player.add_child(bot)
	stage.add_child(player)
	root.add_child(stage)
	return bot


func _geometry() -> void:
	_course(3.0)
	await frames(2)
	check(is_equal_approx(stairs.top(), 1.62) and is_equal_approx(stairs.length(), 7.2), "Nueve escalones de 18 cm, descanso y bajada")
	var space: PhysicsDirectSpaceState3D = stage.get_world_3d().direct_space_state
	# A media huella, la rampa queda sobre el peldaño y solo la ve el jugador.
	var from := Vector3(0, 3, -0.45)
	var all := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 4, 0xFFFF))
	var world := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 4, 1))
	check(not all.is_empty() and not world.is_empty() and all.position.y > world.position.y + 0.05, "La rampa del jugador pasa por encima de la huella")
	check(is_equal_approx(world.position.y, 0.36), "El segundo peldaño es sólido para el resto del mundo (%.2f)" % world.position.y)
	check(player.collision_mask & stairs.RAMP_LAYER != 0, "El jugador pisa las rampas de escalera")


func _cross(sprint: bool) -> void:
	var label := "corriendo" if sprint else "caminando"
	var bot := _course(2.0)
	await frames(5)
	bot.move = Vector2.UP
	bot.held.assign([&"move_forward"] + ([&"sprint"] if sprint else []))
	var peak := 0.0
	var stuck := 0
	var last_z: float = player.global_position.z
	var feet_on_steps := 0
	var feet_samples := 0
	var rig: Skeleton3D = player.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	for f in 600:
		await physics_frame
		var pos: Vector3 = player.global_position
		peak = maxf(peak, pos.y)
		stuck = stuck + 1 if absf(pos.z - last_z) < 0.002 else 0
		last_z = pos.z
		if stuck > 20 or pos.z < -9.5:
			break
		# En plena subida, algún pie apoya cerca de una huella real.
		if pos.z < -0.3 and pos.z > -2.2 and player.is_on_floor() and player._foot_ik.probed:
			feet_samples += 1
			if player._foot_ik.supported.has(true):
				feet_on_steps += 1
	bot.held.clear()
	bot.move = Vector2.ZERO
	check(peak > 1.55, "Sube hasta el descanso %s (%.2f m)" % [label, peak])
	check(stuck <= 20, "No se traba en ningún escalón %s (z %.2f)" % [label, player.global_position.z])
	check(player.global_position.z < -7.5 and player.global_position.y < 0.05, "Baja por el otro lado %s" % label)
	check(feet_samples > 0 and feet_on_steps > feet_samples * 0.8, "Los pies encuentran apoyo en los peldaños %s (%d/%d)" % [label, feet_on_steps, feet_samples])
	check(not player.is_hard_landing, "Bajar la escalera no cuenta como caída %s" % label)


func _ball() -> void:
	_course(5.0)
	# Los balones no ven la rampa del jugador: se apoyan y chocan con los peldaños.
	var item := ball(Vector3(0, 2.4, -3.6))
	var side := ball(Vector3(0, 0.15, 0.6))
	side.linear_velocity = Vector3(0, 0, -4.0)
	await frames(90)
	check(item.global_position.y > 1.62 + 0.1, "Un balón se apoya en el descanso (%.2f)" % item.global_position.y)
	check(side.global_position.z > -0.05, "Un balón lanzado contra el primer escalón rebota en él (z %.2f)" % side.global_position.z)
