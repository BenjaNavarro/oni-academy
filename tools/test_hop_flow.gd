extends "res://tools/test_player_actions.gd"
## godot --headless --fixed-fps 60 --script tools/test_hop_flow.gd
## Continuidad del salto en carrera y del bunny hop: sin pose de carga en los toques,
## sin pose congelada al aterrizar y sin escalones de velocidad.

var _hips := Transform3D.IDENTITY


func _run() -> void:
	for tap in [2, 4, 7]:
		await _chain(tap)
	await _hold()
	await _ledge()
	await _superhuman()
	print("Continuidad del bunny hop. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _start() -> Node3D:
	var world := fixture()
	var p = world.get_node("Player")
	var rig: Skeleton3D = p.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	# Fuera de esta señal, la pose todavía no incluye la IK ni la flexión.
	rig.skeleton_updated.connect(func() -> void:
		_hips = rig.global_transform * rig.get_bone_global_pose(rig.find_bone("mixamorig_Hips")))
	for frame in 6:
		await physics_frame
	p.movement_input.move = Vector2.UP
	p.movement_input.held.assign([&"sprint", &"move_forward"])
	for frame in 60:
		await physics_frame
	return world


func _press(p, down: bool) -> void:
	if down:
		p.movement_input.held.append(&"jump")
		p.movement_input.action_pressed.emit(&"jump")
	else:
		p.movement_input.held.erase(&"jump")
		p.movement_input.released.append(&"jump")
		p.movement_input.action_released.emit(&"jump")


## Cinco saltos con toques de `tap` cuadros, y después seguir corriendo.
func _chain(tap: int) -> void:
	var world := await _start()
	var p = world.get_node("Player")
	var hops := 0
	var landed := 0
	var release := -1
	var charge_pose := false
	var biggest := 0.0
	var dodging := false
	var pace: float = p.get_horizontal_speed()
	var first_air := INF
	var frozen := 0
	var longest_freeze := 0
	var cursor := -1.0
	var standing := INF
	var best := 0
	var dip := INF
	for frame in 260:
		p.stamina = p.max_stamina
		if release == 0:
			_press(p, false)
		release -= 1
		if hops < 5 and release < 0 and p.is_on_floor() and landed == 2 or frame == 0:
			_press(p, true)
			release = tap
			hops += 1
		await physics_frame
		await process_frame
		p.movement_input.released.clear()
		landed = landed + 1 if p.is_on_floor() else 0
		best = maxi(best, p.bhop_chain_count)
		var speed: float = p.get_horizontal_speed()
		# El primer toque es la esquiva hacia delante: su empujón es a propósito.
		if not p.is_dodging and not dodging:
			biggest = maxf(biggest, absf(speed - pace))
		dodging = p.is_dodging
		pace = speed
		if hops == 1 and not p.is_on_floor():
			first_air = minf(first_air, speed)
		charge_pose = charge_pose or "jump_charge" in p.active_model_animation
		var now: float = p.animation_player.current_animation_position
		frozen = frozen + 1 if p.is_on_floor() and is_equal_approx(now, cursor) else 0
		longest_freeze = maxi(longest_freeze, frozen)
		cursor = now
		if p.bhop_chain_count >= 2 and p.active_model_animation == "runtime/sprint":
			var height: float = _hips.origin.y - p.global_position.y
			if landed == 1:
				standing = height
			elif landed > 1:
				dip = minf(dip, height - standing)
	check(hops == 5 and best >= 4, "Se completó la cadena con toques de %d cuadros" % tap)
	check(not charge_pose, "Un toque de %d cuadros no muestra la pose de carga" % tap)
	check(biggest < 0.6, "La velocidad no da escalones (%.2f m/s en un paso)" % biggest)
	check(first_air > p.speed_run * 0.97, "El salto conserva la carrera (%.2f m/s)" % first_air)
	check(longest_freeze <= 2, "La zancada no se congela en el suelo (%d cuadros)" % longest_freeze)
	check(dip < -0.02 and dip > -0.12, "La cadera cede al recibir el peso (%.3f m)" % dip)
	await dispose(world)


## Al salir de una plataforma no hay suelo que pisar: el último paso es un salto largo.
func _ledge() -> void:
	var world := fixture(Vector3(0, 1.51, 14))
	box(world, Vector3(0, 0.75, -3), Vector3(8, 1.5, 40))
	var p = world.get_node("Player")
	for frame in 6:
		await physics_frame
	p.movement_input.move = Vector2.UP
	p.movement_input.held.assign([&"sprint", &"move_forward"])
	for frame in 40:
		await physics_frame
	p.execute_bunny_hop("perfect")
	var grounded := 0
	var ran := false
	var wrong := ""
	var biggest := 0.0
	var height := 0.0
	for frame in 260:
		p.stamina = p.max_stamina
		await physics_frame
		await process_frame
		grounded = grounded + 1 if p.is_on_floor() else 0
		if grounded == 3 and p.global_position.y > 1.0:
			p.execute_bunny_hop("perfect")
		var clip: String = p.active_model_animation.trim_prefix("runtime/")
		ran = ran or clip == "sprint"
		if not p.is_on_floor() and p.global_position.z < -24.0 and p.global_position.y > 0.5 and clip == "sprint":
			wrong = clip
		if frame > 0:
			biggest = maxf(biggest, absf(p.visuals.position.y - height))
		height = p.visuals.position.y
		if p.global_position.y < 0.2 and grounded > 5:
			break
	check(ran and wrong.is_empty() and p.global_position.y < 0.2, "Sobre un desnivel se salta, no se corre en el aire")
	check(biggest < 0.045, "El modelo baja y sube sin saltos (%.3f m por cuadro)" % biggest)
	check(is_zero_approx(p.visuals.position.y), "En el suelo el modelo vuelve a su altura")
	await dispose(world)


## Cruzar el umbral cambia la postura sin reiniciar la zancada ni bajar la mirada.
func _superhuman() -> void:
	var world := await _start()
	var p = world.get_node("Player")
	p.bhop_max_speed = 13.0
	p.superhuman_speed = 12.5
	var rig: Skeleton3D = p.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	var neck := rig.find_bone("mixamorig_Neck")
	var head := rig.find_bone("mixamorig_Head")
	var skin: Skin = rig.get_node("Beta_Surface").skin
	var bind := Basis.IDENTITY
	for i in skin.get_bind_count():
		if skin.get_bind_name(i) == &"mixamorig_Head":
			bind = skin.get_bind_pose(i).basis
			break
	var pose := Vector2.ZERO
	var samples: Array[Vector2] = []
	rig.skeleton_updated.connect(func() -> void:
		var torso := rig.global_transform * rig.get_bone_global_pose(neck).origin - _hips.origin
		var gaze := rig.global_basis * rig.get_bone_global_pose(head).basis * bind
		samples.append(Vector2(atan2(-torso.z, torso.y), gaze.z.angle_to(Vector3.FORWARD))))
	var clips := []
	# Cuadros hasta terminar de inclinarse o de enderezarse.
	var settle := ceili(p.jedi_blend_time * Engine.physics_ticks_per_second) + 1
	var fast := 0
	var normal := 0
	var recovered := 0
	var max_step := 0.0
	var max_gaze := 0.0
	var min_lean := INF
	var max_upright := -INF
	var grounded := 3
	var hops := 0
	for frame in 260:
		p.stamina = p.max_stamina
		if grounded == 3 and hops < 7:
			p.execute_bunny_hop("perfect")
			hops += 1
		await physics_frame
		await process_frame
		grounded = grounded + 1 if p.is_on_floor() else 0
		var clip: String = p.active_model_animation.trim_prefix("runtime/")
		if hops >= 2 and p.get_horizontal_speed() > p.speed_run + 0.6 and (clips.is_empty() or clips[-1] != clip):
			clips.append(clip)
		if clip != "sprint" or samples.is_empty():
			continue
		var prev := pose
		pose = samples.back()
		if p.get_horizontal_speed() >= p.superhuman_speed:
			fast += 1
			max_step = maxf(max_step, absf(pose.x - prev.x))
			max_gaze = maxf(max_gaze, pose.y)
			if fast >= settle:
				min_lean = minf(min_lean, pose.x)
		elif fast == 0 and hops >= 3:
			normal += 1
			max_upright = maxf(max_upright, pose.x)
		elif fast > 0:
			recovered += 1
			max_step = maxf(max_step, absf(pose.x - prev.x))
			if recovered >= settle:
				max_upright = maxf(max_upright, pose.x)
	check(clips == ["sprint"], "Se mantiene el mismo sprint al acelerar y frenar: %s" % " ".join(clips))
	check(normal > 12 and fast > settle and recovered > settle, "Se probaron las dos transiciones")
	check(min_lean > max_upright + deg_to_rad(15.0), "El cuerpo se lanza hacia delante a velocidad sobrehumana y vuelve al frenar (%.1f° y %.1f°)" % [rad_to_deg(min_lean), rad_to_deg(max_upright)])
	check(max_step < deg_to_rad(7.0), "La inclinación entra y sale sin saltos (%.1f° por cuadro)" % rad_to_deg(max_step))
	print("Inclinación: %.1f° humano, %.1f° sobrehumano, %.1f° por cuadro. Mirada: %.1f°" % [rad_to_deg(max_upright), rad_to_deg(min_lean), rad_to_deg(max_step), rad_to_deg(max_gaze)])
	check(max_gaze < deg_to_rad(10.0), "La cabeza sigue mirando al frente en el sprint sobrehumano")
	await dispose(world)


## Mantener Espacio sigue siendo un salto cargado, con su pose.
func _hold() -> void:
	var world := await _start()
	var p = world.get_node("Player")
	# Alinear la pulsación con el siguiente paso de física.
	await process_frame
	_press(p, true)
	var shown := -1
	for frame in 30:
		await physics_frame
		await process_frame
		if shown < 0 and "jump_charge" in p.active_model_animation:
			shown = frame + 1
	var limit := roundi(p.sprint_jump_tap_max_time * Engine.physics_ticks_per_second)
	check(shown > limit and shown <= limit + 3, "La pose de carga aparece al dejar de ser un toque (cuadro %d)" % shown)
	_press(p, false)
	await physics_frame
	await process_frame
	check(p.velocity.y > p.jump_base_force, "El salto cargado conserva su fuerza")
	await dispose(world)
