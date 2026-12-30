extends "res://tools/test_object_carry.gd"
## godot --headless --fixed-fps 60 --script tools/test_prone_get_up.gd
## Tumbarse y levantarse: animaciones propias, sin desplazamiento mientras duran y apoyadas sobre el piso.

const GetUpPoses: AnimationLibrary = preload("res://assets/animations/get_up_poses.tres")
const PronePoses: AnimationLibrary = preload("res://assets/animations/prone_poses.tres")


func _run() -> void:
	_clip_shape()
	await _clips_stay_above_floor()
	await _stand_up()
	await _stand_up_to_crouch()
	await _crouch_key()
	await _inventory_lying()
	await _knockdown_interrupts()
	await _lie_down_animation()
	await _lie_down_from_crouch()
	await _dive_combo_still_works()
	await _spring_up()
	await _spring_up_after_dive()
	await _spring_up_fallbacks()
	stage.free()
	await process_frame
	print("Tumbarse y levantarse. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _hips_position(clip: Animation, time: float) -> Vector3:
	for track in clip.get_track_count():
		if clip.track_get_type(track) == Animation.TYPE_POSITION_3D and str(clip.track_get_path(track)).ends_with(":mixamorig_Hips"):
			return clip.position_track_interpolate(track, time)
	return Vector3.INF


## El primer cuadro continúa la pose boca abajo y el clip no se repite.
func _clip_shape() -> void:
	for name in ["prone_get_up", "prone_get_up_crouch"]:
		check(GetUpPoses.has_animation(name), "Existe el clip %s" % name)
		var clip := GetUpPoses.get_animation(name)
		check(clip.loop_mode == Animation.LOOP_NONE, "%s no se repite" % name)
		var start := _hips_position(clip, 0.0)
		var prone := _hips_position(PronePoses.get_animation("prone"), 0.0)
		check(start.distance_to(prone) < 2.0, "%s parte desde la cadera boca abajo (%.2f)" % [name, start.distance_to(prone)])
	var stand_end := _hips_position(GetUpPoses.get_animation("prone_get_up"), 1.0)
	var crouch_end := _hips_position(GetUpPoses.get_animation("prone_get_up_crouch"), 0.8)
	check(stand_end.y > crouch_end.y, "La variante agachada termina más baja que la de pie")
	# Tumbarse es el gesto inverso: empieza donde termina levantarse y acaba boca abajo.
	for suffix in ["", "_crouch"]:
		var up := GetUpPoses.get_animation("prone_get_up" + suffix)
		var down := GetUpPoses.get_animation("prone_get_down" + suffix)
		check(down.loop_mode == Animation.LOOP_NONE, "prone_get_down%s no se repite" % suffix)
		check(_hips_position(down, 0.0).is_equal_approx(_hips_position(up, up.length)), "prone_get_down%s parte de la pose final de levantarse" % suffix)
		check(_hips_position(down, down.length).is_equal_approx(_hips_position(up, 0.0)), "prone_get_down%s termina boca abajo" % suffix)
	var spring := GetUpPoses.get_animation("prone_spring_up")
	var get_up := GetUpPoses.get_animation("prone_get_up")
	check(spring.loop_mode == Animation.LOOP_NONE, "prone_spring_up no se repite")
	check(_hips_position(spring, 0.0).is_equal_approx(_hips_position(get_up, 0.0)), "prone_spring_up parte boca abajo")
	check(_hips_position(spring, spring.length).is_equal_approx(_hips_position(get_up, get_up.length)), "prone_spring_up termina de pie")


## Rodillas, puntas de pie y manos nunca atraviesan el piso.
func _clips_stay_above_floor() -> void:
	var model: Node3D = load("res://assets/models/mixamo_base.glb").instantiate()
	root.add_child(model)
	var animation_player: AnimationPlayer = model.get_node("AnimationPlayer")
	var skeleton: Skeleton3D = model.get_node("Armature/Skeleton3D")
	animation_player.add_animation_library("get_up", GetUpPoses)
	for name in ["prone_get_up", "prone_get_up_crouch", "prone_get_down", "prone_get_down_crouch", "prone_spring_up"]:
		animation_player.play("get_up/" + name)
		var lowest := INF
		var lowest_bone := ""
		for i in 41:
			animation_player.seek(animation_player.current_animation_length * i / 40.0, true)
			for bone in ["LeftLeg", "RightLeg", "LeftToe_End", "RightToe_End", "LeftHandMiddle4", "RightHandMiddle4"]:
				var y := (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("mixamorig_" + bone))).origin.y
				if y < lowest:
					lowest = y
					lowest_bone = bone
		check(lowest > -0.01, "%s queda sobre el piso (mínimo %.3f en %s)" % [name, lowest, lowest_bone])
	model.free()
	await process_frame


func _lie_down() -> void:
	fixture()
	await frames(6)
	player.movement_input.action_pressed.emit(&"prone")
	player.movement_input.action_released.emit(&"prone")
	await frames(int(player.prone_get_down_duration * 60.0) + 10)
	check(player.is_prone and not player.is_lying_down, "Se tumba boca abajo")


func _stand_up() -> void:
	await _lie_down()
	player.movement_input.action_pressed.emit(&"prone")
	player.movement_input.action_released.emit(&"prone")
	await physics_frame
	check(not player.is_prone and player.is_rising_from_prone, "Z inicia la animación de levantarse")
	await frames(2)
	check(player.active_model_animation == "runtime/prone_get_up", "Reproduce prone_get_up (%s)" % player.active_model_animation)
	var start: Vector3 = player.global_position
	key(KEY_W, true)
	player.movement_input.action_pressed.emit(&"jump")
	player.movement_input.action_released.emit(&"jump")
	await frames(int(player.prone_get_up_duration * 60.0) - 6)
	check(player.is_rising_from_prone, "Sigue levantándose durante el clip")
	var moved := Vector2(player.global_position.x - start.x, player.global_position.z - start.z).length()
	check(moved < 0.05, "No se desplaza mientras se levanta (%.3f m)" % moved)
	check(player.is_on_floor() and player.velocity.y <= 0.0, "Espacio no salta durante el clip")
	await frames(10)
	check(not player.is_rising_from_prone and not player.is_crouching, "Termina de pie")
	var before: Vector3 = player.global_position
	await frames(30)
	key(KEY_W, false)
	check(player.global_position.distance_to(before) > 0.3, "Recupera el control al terminar")
	await frames(20)
	check(not player.active_model_animation.begins_with("runtime/prone"), "Sale del clip al terminar (%s)" % player.active_model_animation)


func _stand_up_to_crouch() -> void:
	await _lie_down()
	key(KEY_C, true)
	await physics_frame
	player.movement_input.action_pressed.emit(&"prone")
	player.movement_input.action_released.emit(&"prone")
	await frames(3)
	check(player.is_crouching and player.active_model_animation == "runtime/prone_get_up_crouch", "Con C se levanta hasta agachado (%s)" % player.active_model_animation)
	await frames(int(player.prone_get_up_crouch_duration * 60.0) + 4)
	check(not player.is_rising_from_prone and player.is_crouching, "Queda agachado al terminar")
	key(KEY_C, false)
	await frames(10)


## C basta para pasar de tumbado a agachado, sin Z. Soltarla antes de acabar no corta el gesto.
func _crouch_key() -> void:
	await _lie_down()
	key(KEY_C, true)
	player.movement_input.action_pressed.emit(&"crouch")
	await frames(3)
	check(not player.is_prone and player.is_crouching and player.active_model_animation == "runtime/prone_get_up_crouch", "C sube de tumbado a agachado (%s)" % player.active_model_animation)
	await frames(int(player.prone_get_up_crouch_duration * 60.0) + 20)
	check(player.is_crouching and not player.is_prone, "Y ahí se queda mientras se mantiene")
	key(KEY_C, false)
	player.movement_input.action_released.emit(&"crouch")
	await frames(10)
	check(not player.is_crouching, "Al soltarla se pone de pie")
	await _lie_down()
	key(KEY_C, true)
	player.movement_input.action_pressed.emit(&"crouch")
	await frames(3)
	key(KEY_C, false)
	player.movement_input.action_released.emit(&"crouch")
	await frames(3)
	check(player.is_crouching and player.is_rising_from_prone, "Un toque no corta el gesto a medias")
	await frames(int(player.prone_get_up_crouch_duration * 60.0) + 10)
	check(not player.is_crouching and not player.is_prone, "Y después sigue hasta quedar de pie")


## Boca abajo se abre el inventario sin cambiar de postura.
func _inventory_lying() -> void:
	await _lie_down()
	check(player.can_open_inventory() and player.set_inventory_open(true), "Tumbado se abre el inventario")
	key(KEY_W, true)
	var start: Vector3 = player.global_position
	await frames(40)
	key(KEY_W, false)
	check(player.inventory_open and player.is_prone and not player.is_crouching, "Sigue abierto y sigue tumbado")
	check(player.global_position.distance_to(start) < 0.05, "Rebuscando no se arrastra")
	player.set_inventory_open(false)
	await frames(20)
	check(player.is_prone and not player.is_crouching, "Al cerrarlo sigue tumbado")


func _knockdown_interrupts() -> void:
	await _lie_down()
	player.movement_input.action_pressed.emit(&"prone")
	player.movement_input.action_released.emit(&"prone")
	await frames(10)
	check(player.is_rising_from_prone, "Levantándose antes del golpe")
	player.knock_down(Vector3(6, 2, 0))
	await physics_frame
	check(player.is_knocked_down and not player.is_rising_from_prone, "Un derribo corta la animación")


func _lie_down_animation() -> void:
	fixture()
	await frames(6)
	key(KEY_W, true)
	await frames(20)
	player.movement_input.action_pressed.emit(&"prone")
	player.movement_input.action_released.emit(&"prone")
	await physics_frame
	check(player.is_prone and player.is_lying_down, "Z de pie inicia la animación de tumbarse")
	await frames(2)
	check(player.active_model_animation == "runtime/prone_get_down", "Reproduce prone_get_down (%s)" % player.active_model_animation)
	var start: Vector3 = player.global_position
	await frames(int(player.prone_get_down_duration * 60.0) - 6)
	check(player.is_lying_down, "Sigue tumbándose durante el clip")
	var moved := Vector2(player.global_position.x - start.x, player.global_position.z - start.z).length()
	check(moved < 0.05, "No se arrastra mientras se tumba (%.3f m)" % moved)
	await frames(10)
	check(not player.is_lying_down and player.is_prone, "Termina tumbado")
	var before: Vector3 = player.global_position
	await frames(40)
	key(KEY_W, false)
	check(player.active_model_animation == "runtime/prone_crawl", "Luego se arrastra (%s)" % player.active_model_animation)
	check(player.global_position.distance_to(before) > 0.2, "Recupera el arrastre al terminar")


func _lie_down_from_crouch() -> void:
	fixture()
	await frames(6)
	key(KEY_C, true)
	await frames(20)
	check(player.is_crouching, "Agachado antes de tumbarse")
	player.movement_input.action_pressed.emit(&"prone")
	player.movement_input.action_released.emit(&"prone")
	await frames(3)
	check(player.active_model_animation == "runtime/prone_get_down_crouch", "Desde agachado usa la variante corta (%s)" % player.active_model_animation)
	key(KEY_C, false)
	await frames(int(player.prone_get_down_crouch_duration * 60.0) + 4)
	check(player.is_prone and not player.is_lying_down, "Termina tumbado desde agachado")


## Z y luego Espacio sigue lanzando la zambullida aunque el gesto de tumbarse haya empezado.
func _dive_combo_still_works() -> void:
	fixture()
	await frames(6)
	player.movement_input.action_pressed.emit(&"prone")
	await physics_frame
	player.movement_input.action_pressed.emit(&"jump")
	player.movement_input.action_released.emit(&"prone")
	player.movement_input.action_released.emit(&"jump")
	await frames(3)
	check(player.is_diving and not player.is_lying_down, "Z + Espacio sigue siendo zambullida")
	await frames(120)


## Fuera de la ventana de Z + Espacio (en tiempo real), para no lanzar la zambullida.
func _press_jump() -> void:
	OS.delay_msec(300)
	player.movement_input.action_pressed.emit(&"jump")
	player.movement_input.action_released.emit(&"jump")


func _spring_up() -> void:
	await _lie_down()
	var stamina_before: float = player.stamina
	var floor_y: float = player.global_position.y
	_press_jump()
	await physics_frame
	check(not player.is_prone and player.is_rising_from_prone, "Espacio tumbado inicia el salto para levantarse")
	check(player.stamina <= stamina_before - player.jump_stamina_cost + 0.01, "Cuesta lo mismo que un salto (%.1f → %.1f)" % [stamina_before, player.stamina])
	await frames(2)
	check(player.active_model_animation == "runtime/prone_spring_up", "Reproduce prone_spring_up (%s)" % player.active_model_animation)
	var highest := floor_y
	for f in int(player.prone_spring_up_duration * 60.0) - 6:
		await physics_frame
		highest = maxf(highest, player.global_position.y)
	check(highest - floor_y < 0.05, "El cuerpo no gana altura: el salto es solo el gesto (%.3f m)" % (highest - floor_y))
	check(player.prone_spring_up_duration < player.prone_get_up_duration, "Es más rápido que levantarse con Z")
	await frames(10)
	check(not player.is_rising_from_prone and not player.is_prone and not player.is_crouching, "Termina de pie")
	check(not player.is_charging and player.is_on_floor(), "No queda cargando un salto")


func _spring_up_after_dive() -> void:
	fixture()
	await frames(6)
	player._start_dive()
	check(player.is_diving, "Zambullida para la prueba")
	await frames(100)
	check(player.is_prone and not player.is_diving, "Tumbado tras la zambullida")
	_press_jump()
	await frames(3)
	check(not player.is_diving and player.active_model_animation == "runtime/prone_spring_up", "Tras zambullirse, Espacio también levanta de un salto (%s)" % player.active_model_animation)
	await frames(int(player.prone_spring_up_duration * 60.0) + 5)


## Sin estamina o bajo un techo, Espacio se levanta con el gesto normal.
func _spring_up_fallbacks() -> void:
	await _lie_down()
	player.stamina = 0.0
	_press_jump()
	await frames(3)
	check(player.active_model_animation == "runtime/prone_get_up", "Sin estamina se levanta normal (%s)" % player.active_model_animation)
	await _lie_down()
	box(Vector3(0, 1.6, 0), Vector3(3, 0.2, 3))
	await frames(2)
	_press_jump()
	await frames(3)
	check(player.is_crouching and player.active_model_animation == "runtime/prone_get_up_crouch", "Bajo un techo queda agachado (%s)" % player.active_model_animation)
