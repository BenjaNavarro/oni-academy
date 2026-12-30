extends Control
## Menú de inicio: elige en qué mapa jugar. Se maneja con el ratón o con las flechas
## y Enter. Se vuelve a él desde la pausa (Escape) de cualquier mapa.

const MenuOption = preload("res://scripts/menu_option.gd")
const ArenaRules = preload("res://scripts/arena/arena_rules.gd")
const ArenaSetup = preload("res://scripts/arena/arena_setup.gd")
const Look = preload("res://scripts/character/character_look.gd")
const LookMenu = preload("res://scripts/character/look_menu.gd")
const INK := Color("102136")
const ACCENT := Color("7ff3de")
## Para añadir un mapa al menú basta con otra entrada. Las que no tienen `scene` son modos de
## la arena (`mode`): abren su configuración, que decide el mapa.
const MAPS := [
	{
		"name": "Mapa de movimiento",
		"detail": "Sin bots. Obstáculos, muros y blancos para practicar.",
		"scene": "res://scenes/movement_test.tscn",
	},
	{
		"name": "Arena",
		"detail": "Contra bots y con tus reglas: armas, poderes, peso…",
		"mode": ArenaRules.Mode.FRAGS,
	},
	{
		"name": "Último en pie",
		"detail": "Una sola vida, un mapa enorme y una zona que se cierra.",
		"mode": ArenaRules.Mode.LAST,
	},
	{
		"name": "Arena en equipos",
		"detail": "Tu escuadra contra la suya, cada una con su capitán.",
		"mode": ArenaRules.Mode.TEAMS,
	},
	{
		"name": "Capturar la bandera",
		"detail": "Roba la suya y llévala a tu base, con la tuya en su sitio.",
		"mode": ArenaRules.Mode.FLAG,
	},
	{
		"name": "Carrera de tackles",
		"detail": "Por oleadas. Esquiva tackles y obstáculos hasta el torii.",
		"scene": "res://scenes/tackle_run.tscn",
	},
]

## Un botón por mapa, en el orden de MAPS.
var map_buttons: Array[Button] = []
var _quit_button: Button
var _title: Label
var _status: Label
## Configuración de la arena; ocupa el sitio de la lista de mapas.
var setup: ArenaSetup
## Los personajes, tú y los bots; también ocupa el sitio de la lista.
var looks: LookMenu
var looks_button: Button
var _list: VBoxContainer
## Botón desde el que se abrió la configuración.
var _opener: Button


func _ready() -> void:
	# Los mapas capturan el ratón.
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	ArenaRules.load_saved()
	Look.load_saved()
	_build()
	map_buttons[0].grab_focus()


func _build() -> void:
	var sky := TextureRect.new()
	var gradient := Gradient.new()
	gradient.set_color(0, INK.darkened(0.35))
	gradient.set_color(1, Color("5a4a63"))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_to = Vector2(0, 1)
	sky.texture = texture
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sky)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 12)
	center.add_child(column)

	_title = _add_label(column, "ONI ACADEMY", 44, Color.WHITE)
	_status = _add_label(column, "Elige un mapa", 17, ACCENT)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override(&"separation", 12)
	column.add_child(_list)
	_list.add_child(_gap(10))
	# De dos en dos: en una sola columna no caben.
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 12)
	grid.add_theme_constant_override(&"v_separation", 12)
	_list.add_child(grid)
	for map in MAPS:
		var button := MenuOption.create(map.name, map.detail)
		button.pressed.connect(open_map.bind(map.scene, map.name) if map.has("scene") else _configure.bind(map, button))
		grid.add_child(button)
		map_buttons.append(button)
	_list.add_child(_gap(10))
	var last := HBoxContainer.new()
	last.add_theme_constant_override(&"separation", 12)
	_list.add_child(last)
	looks_button = MenuOption.create("Personajes")
	looks_button.pressed.connect(show_looks.bind(true))
	_quit_button = MenuOption.create("Salir")
	_quit_button.pressed.connect(func() -> void: get_tree().quit())
	for button: Button in [looks_button, _quit_button]:
		last.add_child(button)
	setup = ArenaSetup.new()
	setup.visible = false
	setup.back.connect(show_setup.bind(false))
	setup.play.connect(func() -> void:
		ArenaRules.save()
		open_map(ArenaRules.scene(), "la arena"))
	column.add_child(setup)


## Abre los personajes o vuelve a la lista de mapas, guardándolos. El muñeco solo existe
## mientras se ve.
func show_looks(shown: bool) -> void:
	_list.visible = not shown
	_title.visible = not shown
	_status.visible = not shown
	if shown:
		looks = LookMenu.new()
		looks.back.connect(show_looks.bind(false))
		_list.get_parent().add_child(looks)
		looks.open()
	else:
		Look.save()
		looks.queue_free()
		looks = null
		looks_button.grab_focus()


func _configure(map: Dictionary, button: Button) -> void:
	_opener = button
	ArenaRules.use_mode(map.mode)
	show_setup(true)
	_status.text = "Configura: %s" % map.name


## Cambia entre la lista de mapas y la configuración de la arena.
func show_setup(shown: bool) -> void:
	setup.visible = shown
	_list.visible = not shown
	_title.visible = not shown
	if shown:
		setup.open()
	else:
		_status.text = "Elige un mapa"
		_opener.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if looks and event.is_action_pressed(&"freeze"):
		get_viewport().set_input_as_handled()
		show_looks(false)
		return
	if setup.visible and not setup.play_button.disabled and event.is_action_pressed(&"freeze"):
		get_viewport().set_input_as_handled()
		show_setup(false)


func _add_label(column: Control, content: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = content
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	column.add_child(label)
	return label


func _gap(height: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	return gap


func open_map(scene: String, map_name: String) -> void:
	_lock(true)
	_status.text = "Cargando %s…" % map_name
	# Cargar bloquea el juego un momento: dejar que el aviso llegue a la pantalla.
	await get_tree().process_frame
	await get_tree().process_frame
	if get_tree().change_scene_to_file(scene) != OK:
		_status.text = "No se pudo abrir %s" % map_name
		_lock(false)


func _lock(locked: bool) -> void:
	for button: Button in map_buttons + [_quit_button, looks_button, setup.play_button, setup.back_button] + setup.rows.values():
		button.disabled = locked
