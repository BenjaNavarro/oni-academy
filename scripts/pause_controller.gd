extends CanvasLayer
## Pausa/congela el juego con la acción "freeze" (Escape).
## Corre siempre (PROCESS_MODE_ALWAYS) para poder reanudar mientras el árbol está pausado.
## Desde la pausa se puede volver al menú principal para cambiar de mapa.

const MenuOption = preload("res://scripts/menu_option.gd")
const MAIN_MENU := "res://scenes/main_menu.tscn"

var _overlay: Control
var resume_button: Button
var menu_button: Button

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	_build_overlay()
	_overlay.visible = false

func _build_overlay() -> void:
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	center.add_child(column)

	var label := Label.new()
	label.text = "PAUSA"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 36)
	column.add_child(label)

	resume_button = MenuOption.create("Continuar  ·  Esc")
	resume_button.pressed.connect(_set_frozen.bind(false))
	column.add_child(resume_button)
	menu_button = MenuOption.create("Menú principal")
	menu_button.pressed.connect(_go_to_menu)
	column.add_child(menu_button)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("freeze") and not event.is_echo():
		_set_frozen(not get_tree().paused)
		get_viewport().set_input_as_handled()

func _set_frozen(frozen: bool) -> void:
	get_tree().paused = frozen
	_overlay.visible = frozen
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if frozen else Input.MOUSE_MODE_CAPTURED)
	if frozen:
		resume_button.grab_focus()

func _go_to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_MENU)
