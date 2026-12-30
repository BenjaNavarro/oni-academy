extends SceneTree
## godot --headless --fixed-fps 60 --script tools/test_main_menu.gd
## Menú principal: abre cada mapa con el ratón o el teclado y vuelve desde la pausa.

const MainMenu = preload("res://scripts/main_menu.gd")
const Pause = preload("res://scripts/pause_controller.gd")
const Rules = preload("res://scripts/arena/arena_rules.gd")
const Look = preload("res://scripts/character/character_look.gd")

var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(11)
	# Sin leer ni pisar la arena que tenga configurada quien juega.
	Rules.path = "user://arena_menu_test.cfg"
	Look.path = "user://personajes_menu_test.cfg"
	# En headless la ventana mide 64 × 64 y los botones quedarían fuera.
	root.size = Vector2i(1152, 648)
	# Si un paso falla y el resto no puede seguir, terminar igualmente.
	create_timer(90.0).timeout.connect(func() -> void:
		push_error("La prueba no terminó")
		quit(1))
	var main: String = ProjectSettings.get_setting("application/run/main_scene")
	check(main == Pause.MAIN_MENU, "El juego arranca en el menú")
	for map in MainMenu.MAPS:
		check(not map.has("scene") or ResourceLoader.exists(map.scene), "Existe el mapa %s" % map.name)
	change_scene_to_file(main)
	check(await until(in_menu, 2.0), "Se abre el menú")
	check(current_scene.map_buttons[0].has_focus(), "El teclado empieza en el primer mapa")

	await click(current_scene.map_buttons[0])
	check(await arrives(MainMenu.MAPS[0].scene), "Un clic abre el mapa de movimiento")
	check(current_scene.get_node_or_null("Bots") == null, "Sin bots")
	await back_to_menu()

	# Flecha derecha y Enter: la arena.
	tap(KEY_RIGHT)
	await frames(2)
	check(current_scene.map_buttons[1].has_focus(), "Las flechas cambian de mapa")
	tap(KEY_ENTER)
	await frames(2)
	var setup = current_scene.setup
	check(setup.is_visible_in_tree() and setup.play_button.has_focus(), "Enter abre la configuración de la arena")
	tap(KEY_ESCAPE)
	await frames(2)
	check(not setup.visible and current_scene.map_buttons[1].is_visible_in_tree(), "Escape vuelve a los mapas")
	await click(current_scene.map_buttons[1])
	await frames(2)
	for row in setup.rows.values() + [setup.play_button, setup.back_button]:
		check(Rect2(Vector2.ZERO, Vector2(root.size)).encloses(row.get_global_rect()), "%s cabe en la ventana" % row.name)
	# Con el ratón: la fila avanza, y su flecha izquierda o el botón derecho retroceden.
	await click(setup.rows[&"bots"])
	check(Rules.current.bots == 6, "Un clic pasa al siguiente valor")
	await click(setup.rows[&"bots"], MOUSE_BUTTON_RIGHT)
	check(Rules.current.bots == 5, "El clic derecho, al anterior")
	await click(setup.rows[&"bots"], MOUSE_BUTTON_LEFT, Vector2(237, 18))
	check(Rules.current.bots == 4, "La flecha izquierda, también")
	# Con el teclado.
	setup.rows[&"bots"].grab_focus()
	tap(KEY_LEFT)
	await frames(1)
	check(Rules.current.bots == 3, "Flecha izquierda, uno menos")
	tap(KEY_RIGHT)
	await frames(1)
	check(Rules.current.bots == 4 and setup.rows[&"bots"].has_focus(), "Flecha derecha, uno más, sin cambiar de fila")
	tap(KEY_UP)
	await frames(1)
	check(setup.rows[&"armor"].has_focus(), "Arriba cambia de fila")
	await click(setup.rows[setup.PRESET])
	check(Rules.preset() == 1 and Rules.current.bots == 4, "La combinación cambia las reglas y respeta los bots")
	await click(setup.play_button)
	check(await arrives(Rules.SCENES[Rules.Place.TOWER]), "Jugar abre el mapa elegido")
	check(current_scene.brains.size() == 4 and current_scene.has_guns, "Con lo que se eligió")
	await bots_move()
	# Continuar no sale del mapa.
	var arena := current_scene
	var pause := await pause_game()
	await click(pause.resume_button)
	await frames(3)
	check(not paused and current_scene == arena, "Continuar reanuda la partida")
	await back_to_menu()

	# Otra vez la arena: la malla del mapa anterior no debe estorbar.
	await click(current_scene.map_buttons[1])
	await frames(2)
	check(Rules.current.bots == 4, "Recuerda lo elegido")
	await click(current_scene.setup.rows[&"place"])
	await click(current_scene.setup.play_button)
	check(await arrives(Rules.SCENES[Rules.Place.PAGODA]), "La arena se puede volver a abrir en otro mapa")
	await bots_move()
	await back_to_menu()

	# Último en pie: las mismas filas, menos las que no le tocan, y sus propias reglas.
	await click(current_scene.map_buttons[2])
	await frames(2)
	setup = current_scene.setup
	check(Rules.current.mode == Rules.Mode.LAST and Rules.current.bots == 5, "Último en pie se configura aparte")
	check(not setup.rows[&"frags"].visible and not setup.rows[&"progression"].visible, "Sin meta de derribos ni progresión")
	for row in setup.rows.values() + [setup.play_button, setup.back_button]:
		check(not row.visible or Rect2(Vector2.ZERO, Vector2(root.size)).encloses(row.get_global_rect()), "%s cabe en la ventana" % row.name)
	tap(KEY_ESCAPE)
	await frames(2)
	check(current_scene.map_buttons[2].has_focus(), "Escape vuelve a su sitio de la lista")
	await click(current_scene.map_buttons[2])
	await click(setup.play_button)
	check(await arrives(Rules.SCENES[Rules.Place.CITADEL]), "Se juega en la Ciudadela")
	check(current_scene.survival != null and current_scene.brains.size() == 5, "Con la zona y cinco bots")
	await bots_move()
	await back_to_menu()

	# Por equipos: cada modo con sus filas, y todo dentro de la ventana.
	for button in current_scene.map_buttons + [current_scene.looks_button]:
		check(Rect2(Vector2.ZERO, Vector2(root.size)).encloses(button.get_global_rect()), "%s cabe en la ventana" % button.name)
	for entry in [[3, Rules.Mode.TEAMS], [4, Rules.Mode.FLAG]]:
		await click(current_scene.map_buttons[entry[0]])
		await frames(2)
		setup = current_scene.setup
		check(Rules.current.mode == entry[1] and setup.rows[&"size"].visible and not setup.rows[&"bots"].visible, "Se configura el equipo, no los bots")
		check(setup.rows[&"captures"].visible == (entry[1] == Rules.Mode.FLAG), "Las capturas, solo con banderas")
		for row in setup.rows.values() + [setup.play_button, setup.back_button]:
			check(not row.visible or Rect2(Vector2.ZERO, Vector2(root.size)).encloses(row.get_global_rect()), "%s cabe en la ventana" % row.name)
		tap(KEY_ESCAPE)
		await frames(2)
	await click(current_scene.map_buttons[4])
	await click(current_scene.setup.play_button)
	check(await arrives(Rules.scene()), "Se juega a capturar la bandera")
	check(current_scene.flags != null and current_scene.teams != null, "Con sus dos equipos y sus banderas")
	await back_to_menu()

	# La carrera de tackles, y salir en plena cámara lenta.
	await click(current_scene.map_buttons[5])
	check(await arrives(MainMenu.MAPS[5].scene), "Un clic abre la carrera de tackles")
	check(current_scene.is_running() and current_scene.lives == 3, "Y empieza la primera oleada")
	current_scene.runner.knock_down(Vector3.ZERO)
	await back_to_menu()
	check(Engine.time_scale == 1.0, "Al volver, el juego va a su velocidad")
	current_scene.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Rules.path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Look.path))
	await process_frame
	print("Menú. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func frames(n: int) -> void:
	for i in n:
		await process_frame


## Espera a que se cumpla la condición. Devuelve false si se agota el tiempo (s).
func until(condition: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if condition.call():
			return true
		await process_frame
	return condition.call()


func in_menu() -> bool:
	return current_scene is MainMenu and current_scene.is_node_ready()


func arrives(scene: String) -> bool:
	return await until(func() -> bool: return current_scene != null and current_scene.scene_file_path == scene, 3.0)


func bots_move() -> void:
	check(await until(func() -> bool: return current_scene.is_ready, 3.0), "La malla queda lista")
	for brain in current_scene.brains:
		var start: Vector3 = brain.body.global_position
		check(await until(func() -> bool: return brain.body.global_position.distance_to(start) > 1.0, 8.0), "%s se mueve" % brain.label)


func pause_game() -> Pause:
	await frames(5)
	tap(KEY_ESCAPE)
	await frames(3)
	var pause: Pause = current_scene.get_node("PauseController")
	check(paused and pause.resume_button.is_visible_in_tree(), "Escape abre la pausa")
	return pause


func back_to_menu() -> void:
	var pause := await pause_game()
	await click(pause.menu_button)
	check(await until(in_menu, 3.0), "La pausa vuelve al menú")
	check(not paused, "Y el juego no se queda en pausa")
	await frames(3)


## Un clic de verdad en el centro del botón: también falla si algo lo tapa.
func click(button: Button, which := MOUSE_BUTTON_LEFT, at := Vector2(-1, -1)) -> void:
	# Los contenedores colocan los botones al final del cuadro.
	await frames(2)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = which
		event.pressed = down
		event.position = button.get_global_rect().get_center() if at.x < 0.0 else button.get_global_rect().position + at
		event.global_position = event.position
		root.push_input(event)


func tap(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event)
