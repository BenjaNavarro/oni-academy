extends "res://tools/test_object_carry.gd"
## godot --headless --fixed-fps 60 --script tools/test_get_up.gd
## Levantarse tras un derribo: animación según cómo quedó el cuerpo y orientación.

const BotInput = preload("res://tools/test_player_modules.gd").BotInput


func _run() -> void:
	var seen := {}
	# Golpes de frente, por detrás y de lado, para caer de distintas formas.
	for hit in [Vector3(0, 2, 6), Vector3(0, 1, -6), Vector3(6, 2, 0), Vector3(-6, 2, 0), Vector3(0, 6, 3)]:
		seen[await _get_up_after(hit)] = true
	check(seen.has("supine_get_up") and seen.has("prone_get_up"), "Hay caídas de ambos tipos (%s)" % [seen.keys()])
	await _against_wall()
	stage.free()
	await process_frame
	print("Levantarse. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _stage() -> void:
	if stage:
		stage.free()
	stage = Node3D.new()
	box(Vector3(0, -0.5, 0), Vector3(40, 1, 40))
	player = PlayerScene.instantiate()
	player.scale = Vector3.ONE
	var bot := BotInput.new()
	player.movement_input = bot
	player.add_child(bot)
	stage.add_child(player)
	root.add_child(stage)


func _bone(bone: String) -> Vector3:
	var rig: Skeleton3D = player.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	return (rig.global_transform * rig.get_bone_global_pose(rig.find_bone("mixamorig_" + bone))).origin


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


## Derriba, espera a que empiece a levantarse y sigue la animación. Devuelve el clip.
func _get_up_after(hit: Vector3) -> String:
	_stage()
	await frames(10)
	var yaw: float = player.rotation.y
	player.knock_down(hit)
	var hips := Vector3.ZERO
	var head := Vector3.ZERO
	var waited := 0
	while player.is_knocked_down and waited < 400:
		await physics_frame
		waited += 1
		if player.is_knocked_down and player._ragdoll.is_active:
			hips = player._ragdoll.body_for("mixamorig_Hips").global_position
			head = player._ragdoll.body_for("mixamorig_Head").global_position
	var label := "golpe %s" % hit
	check(player.is_getting_up, label + ": empieza a levantarse")
	var clip: String = player._get_up_clip
	await frames(6)
	check(player.animation_player.current_animation == "runtime/" + clip,
		label + ": reproduce %s (%s)" % [clip, player.animation_player.current_animation])
	var drift := _flat(_bone("Hips") - hips).length()
	check(drift < 0.25, label + ": la cadera sigue donde cayó (%.2f m)" % drift)
	check(_bone("Head").y < 0.7, label + ": arranca tumbado (cabeza a %.2f m)" % _bone("Head").y)
	var lying := _flat(head - hips)
	if lying.length() > 0.3:
		var now := _flat(_bone("Head") - _bone("Hips"))
		check(now.normalized().dot(lying.normalized()) > 0.8, label + ": misma orientación que el cuerpo (%.2f)"
			% now.normalized().dot(lying.normalized()))
	# Sube de forma continua: sin saltos de cabeza entre cuadros.
	var previous := _bone("Head")
	var worst := 0.0
	var n := 0
	while player.is_getting_up and n < 300:
		await physics_frame
		n += 1
		var next := _bone("Head")
		worst = maxf(worst, next.distance_to(previous))
		previous = next
	var total := n / 60.0 + 0.1
	check(absf(total - player.knockdown_get_up_time) < 0.15, label + ": dura lo configurado (%.2f s)" % total)
	check(worst < 0.12, label + ": sin saltos (máx. %.3f m por cuadro)" % worst)
	await frames(20)
	check(_bone("Head").y > 1.4, label + ": acaba de pie (cabeza a %.2f m)" % _bone("Head").y)
	check(absf(player.visuals.rotation.y) < 0.01 and is_equal_approx(player.rotation.y, yaw),
		label + ": acaba mirando hacia donde mira el jugador")
	check(Vector2(player.camera_mount.position.x, player.camera_mount.position.z).length() < 0.01, label + ": la cámara vuelve a su sitio")
	check(player._model_animation.active_model_animation == "runtime/idle" and player._get_up_clip.is_empty(),
		label + ": vuelve a la locomoción (%s)" % player._model_animation.active_model_animation)
	return clip


## Junto a una pared, adelantar el cuerpo no lo mete dentro.
func _against_wall() -> void:
	_stage()
	box(Vector3(0, 1, 1.6), Vector3(6, 2, 0.4))
	await frames(10)
	player.knock_down(Vector3(0, 2, 7))
	var waited := 0
	while (player.is_knocked_down or player.is_getting_up) and waited < 600:
		await physics_frame
		waited += 1
	check(not player.is_getting_up and player.global_position.z < 1.4 - 0.45,
		"Contra una pared se levanta fuera de ella (z %.2f)" % player.global_position.z)
