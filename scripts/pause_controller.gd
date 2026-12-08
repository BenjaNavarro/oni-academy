extends CanvasLayer
## Pausa/congela el juego con la acción "freeze" (Escape).
## Corre siempre (PROCESS_MODE_ALWAYS) para poder reanudar mientras el árbol está pausado.

var _overlay: Control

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

	var label := Label.new()
	label.text = "PAUSA\nEsc para continuar"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.add_theme_font_size_override("font_size", 36)
	_overlay.add_child(label)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("freeze") and not event.is_echo():
		_set_frozen(not get_tree().paused)
		get_viewport().set_input_as_handled()

func _set_frozen(frozen: bool) -> void:
	get_tree().paused = frozen
	_overlay.visible = frozen
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if frozen else Input.MOUSE_MODE_CAPTURED)
