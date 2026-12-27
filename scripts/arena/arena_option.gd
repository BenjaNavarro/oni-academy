extends Button
## Una fila del menú de la arena: qué se elige y su valor entre dos flechas. Clic, Enter o
## derecha pasan al siguiente; clic en la flecha izquierda, clic derecho o izquierda, al
## anterior.

const MenuOption = preload("res://scripts/menu_option.gd")
const SIZE := Vector2(560, 36)
## Dónde empieza el valor y ancho de cada flecha (px).
const VALUE_AT := 220.0
const ARROW := 34.0

signal stepped(dir: int)

var _value: Label
## Lo último que se pulsó sobre la fila: dónde hizo clic el ratón (px; negativo, fue el
## teclado) y si fue con el botón derecho.
var _clicked_at := -1.0
var _right := false


func setup(title: String) -> void:
	custom_minimum_size = SIZE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button_mask = MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT
	for state in [[&"normal", MenuOption.ROW, false], [&"hover", MenuOption.ROW_HOVER, true],
			[&"pressed", MenuOption.ROW_HOVER.darkened(0.2), true], [&"focus", Color(MenuOption.ACCENT, 0.08), true]]:
		add_theme_stylebox_override(state[0], _style(state[1], state[2]))
	_label(title, 18, 16.0, VALUE_AT, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.75))
	_label("‹", 22, VALUE_AT, VALUE_AT + ARROW, HORIZONTAL_ALIGNMENT_CENTER, MenuOption.ACCENT)
	_label("›", 22, SIZE.x - ARROW, SIZE.x, HORIZONTAL_ALIGNMENT_CENTER, MenuOption.ACCENT)
	_value = _label("", 18, VALUE_AT + ARROW, SIZE.x - ARROW, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)


func show_value(text: String) -> void:
	_value.text = text


func _pressed() -> void:
	# Con el teclado siempre avanza; con el ratón depende de dónde y con qué botón.
	var back := _right or (_clicked_at > VALUE_AT and _clicked_at < VALUE_AT + ARROW)
	_clicked_at = -1.0
	_right = false
	stepped.emit(-1 if back else 1)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_clicked_at = event.position.x
		_right = event.button_index == MOUSE_BUTTON_RIGHT
		return
	if not event is InputEventKey:
		return
	_clicked_at = -1.0
	_right = false
	for way in [[&"ui_left", -1], [&"ui_right", 1]]:
		if event.is_action_pressed(way[0], true):
			accept_event()
			stepped.emit(way[1])


func _label(content: String, font_size: int, from: float, to: float, align: HorizontalAlignment, color: Color) -> Label:
	var label := Label.new()
	label.text = content
	label.position = Vector2(from, 0)
	label.size = Vector2(to - from, SIZE.y)
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	add_child(label)
	return label


func _style(color: Color, marked: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_width_left = 4 if marked else 0
	box.border_color = MenuOption.ACCENT
	return box
