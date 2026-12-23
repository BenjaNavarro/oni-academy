extends SceneTree
## Regresión de contratos: se ejecuta sobre la escena real con Godot 4.6.

const Pool = preload("res://scripts/player/stamina_pool.gd")
const Taps = preload("res://scripts/player/dodge_input.gd")
var failures := 0
var checks := 0

class BotInput extends MovementInput:
	var move := Vector2.ZERO
	var held: Array[StringName] = []
	var released: Array[StringName] = []
	func get_move_vector() -> Vector2:
		return move
	func is_held(action: StringName) -> bool:
		return action in held
	func just_released(action: StringName) -> bool:
		return action in released
	func get_strength(action: StringName) -> float:
		return 1.0 if action in held else 0.0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _run() -> void:
	var a := Pool.new(20.0)
	var b := Pool.new(70.0)
	check(a.try_spend(8.0, 1.0), "Gasto aceptado")
	check(a.current == 12.0 and b.current == 70.0, "Saldos independientes")
	a.tick(0.25, 8.0, 20.0)
	check(not a.try_spend(13.0, 1.0) and a.current == 12.0 and a.recovery_left == 0.75, "Rechazo no altera saldo/recuperación")
	check(a.try_spend(0.0, 1.0) and a.recovery_left == 0.75, "Costo cero no retrasa recuperación")
	a.tick(0.75, 8.0, 20.0)
	a.tick(2.0, 8.0, 20.0)
	check(a.current == 20.0, "Recuperación limitada al máximo")
	var taps := Taps.new()
	var other := Taps.new()
	taps.register_tap(&"move_left", 0.3, true)
	taps.register_tap(&"move_left", 0.3, true)
	check(taps.has_queued() and not other.has_queued(), "Colas independientes")
	check(taps.take_queued() == &"move_left" and not taps.has_queued(), "Cola se consume una vez")
	taps.register_tap(&"move_back", 0.3, true)
	taps.tick(0.31)
	taps.register_tap(&"move_back", 0.3, true)
	check(not taps.has_queued(), "Doble toque vencido")
	taps.register_tap(&"move_forward", 0.3, true)
	taps.register_tap(&"move_forward", 0.3, true)
	check(taps.take_queued() == &"move_forward", "Doble W entra en la misma cola que las demás esquivas")
	var scene := preload("res://scenes/movement_test.tscn").instantiate()
	var p = scene.get_node("Player")
	var bot := BotInput.new()
	p.movement_input = bot
	p.add_child(bot)
	var profile := CharacterProfile.new()
	profile.max_stamina = 57.0
	profile.walk_speed = 3.1
	p.profile = profile
	root.add_child(scene)
	for frame in 6:
		await physics_frame
	check(p.stamina == 57.0 and p.max_stamina == 57.0 and p.speed_base == 3.1, "Valores del perfil antes de ready")
	var camera_rotation: Vector3 = p.camera_mount.rotation
	var body_rotation: Vector3 = p.rotation
	var mouse := InputEventMouseMotion.new()
	mouse.relative = Vector2(100, 50)
	p._input(mouse)
	check(p.rotation == body_rotation and p.camera_mount.rotation == camera_rotation, "Ratón no controla bots")
	var library: AnimationLibrary = p.animation_player.get_animation_library("runtime")
	for clip in library.get_animation_list():
		var animation := library.get_animation(clip)
		print("CLIP ", clip, " ", animation.length, " ", animation.loop_mode, " ", animation.get_track_count())
	for clip in ["idle", "walking", "running"]:
		check(library.get_animation(clip).loop_mode == Animation.LOOP_LINEAR, "Bucle " + clip)
	bot.action_pressed.emit(&"move_left")
	bot.action_pressed.emit(&"move_left")
	await physics_frame
	check(p.is_dodging and p.active_model_animation == "runtime/dodge_left", "Bot ejecuta esquiva mediante MovementInput")
	check(is_equal_approx(p.stamina, 57.0 - p.dodge_stamina_cost), "Bot paga una vez")
	for frame in 30:
		await physics_frame
	p.set_physics_process(false)
	# Repetir exactamente la misma esquiva con recuperación cero reinicia el clip.
	p.dodge_recovery = 0.0
	p._start_dodge(&"move_left", 1.0 / 60.0)
	p.update_animation_parameters(1.0 / 60.0)
	p.animation_player.advance(0.10)
	check(p.animation_player.current_animation_position > 0.0, "Clip de esquiva avanzó")
	p._start_dodge(&"move_left", 1.0 / 60.0)
	check(is_zero_approx(p.animation_player.current_animation_position), "Esquiva repetida reinicia clip")
	p.is_dashing = false
	p.dash_timer = 0.0
	var hud = p.get_node("BhopDebugger")
	var f3 := InputEventKey.new()
	f3.keycode = KEY_F3
	f3.pressed = true
	hud._input(f3)
	check(hud.visible, "F3 conserva panel de depuración")
	hud._input(f3)
	# La misma fuente abstracta puede habilitar dispositivos solo para el jugador local.
	bot.uses_device_input = true
	p._turn_in_place.grounded_idle = true
	p._input(mouse)
	check(is_equal_approx(p.rotation.y, body_rotation.y - 100.0 * p.mouse_sensitivity), "Yaw físico conserva sensibilidad")
	check(p._turn_in_place.active, "Yaw se comunica a TurnInPlace")
	p._toggle_orbit_camera()
	var yaw: float = p.rotation.y
	p._input(mouse)
	check(p.rotation.y == yaw and p.camera_mount.rotation.y != 0.0, "Órbita no cambia rumbo del cuerpo")
	p._toggle_orbit_camera()
	for frame in 20:
		await process_frame
	check(is_zero_approx(p.camera_mount.rotation.y), "Retorno de órbita")
	p.rotation = Vector3.ZERO
	p.velocity = Vector3.ZERO
	p.is_crouching = true
	for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		p._start_roll(direction, 0.0)
		p.update_animation_parameters(1.0 / 60.0)
		var clip: String = {Vector2.UP: "roll_forward", Vector2.DOWN: "roll_back", Vector2.LEFT: "roll_left", Vector2.RIGHT: "roll_right"}[direction]
		check(p.is_rolling and p.active_model_animation == "runtime/" + clip, "Rodada " + clip)
		p.handle_movement_logic(1.0 / 60.0)
		check(Vector2(p.velocity.x, p.velocity.z).dot(direction) > 0.0, "Impulso de " + clip)
		p._stop_roll()
		check(p.is_crouching and not p.is_rolling, "Rodada termina agachado")
	# Un segundo personaje no comparte postura, cola ni saldo con el primero.
	var second = preload("res://scenes/player.tscn").instantiate()
	var second_input := BotInput.new()
	second.movement_input = second_input
	second.add_child(second_input)
	second.position = Vector3(40, 1, 0)
	root.add_child(second)
	second.set_physics_process(false)
	check(second.collision_shape.shape != p.collision_shape.shape, "Volumen físico independiente por personaje")
	p._spend_stamina(3.0)
	check(second.stamina == second.max_stamina and not second.has_queued_dodge(), "Jugador independiente de acciones del bot")
	var ceiling := StaticBody3D.new()
	var ceiling_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(5.0, 0.2, 5.0)
	ceiling_shape.shape = box
	ceiling.add_child(ceiling_shape)
	ceiling.position = p.global_position + Vector3.UP * ((p.default_height + p.crouch_height) * 0.5 * p.global_basis.y.length())
	root.add_child(ceiling)
	for frame in 3:
		await physics_frame
	check(not p.can_uncrouch() and p._can_fit_height(p.crouch_height), "Techo bloquea postura de pie, permite agachado")
	ceiling.queue_free()
	second.queue_free()
	scene.queue_free()
	await process_frame
	print("Pruebas de módulos. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)
