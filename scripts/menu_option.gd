extends Button
## Botón del menú principal y de la pausa. Con `detail`, muestra una segunda línea.

const ROW := Color("1b3150")
const ROW_HOVER := Color("26456e")
const ACCENT := Color("7ff3de")


static func create(title: String, detail := "") -> Button:
	var button: Button = new()
	button._build(title, detail)
	return button


func _build(title: String, detail: String) -> void:
	custom_minimum_size = Vector2(440, 84 if detail else 46)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_theme_stylebox_override(&"normal", _style(ROW, false))
	add_theme_stylebox_override(&"hover", _style(ROW_HOVER, true))
	add_theme_stylebox_override(&"pressed", _style(ROW_HOVER.darkened(0.2), true))
	add_theme_stylebox_override(&"disabled", _style(ROW.darkened(0.3), false))
	# Se dibuja encima del estado normal: marca el elegido con el teclado.
	add_theme_stylebox_override(&"focus", _style(Color(ACCENT, 0.08), true))
	var lines := VBoxContainer.new()
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lines.offset_left = 22
	lines.offset_right = -16
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lines)
	_add_line(lines, title, 21 if detail else 18, Color.WHITE)
	if detail:
		_add_line(lines, detail, 14, Color(1, 1, 1, 0.65))


func _add_line(lines: Control, content: String, font_size: int, color: Color) -> void:
	var label := Label.new()
	label.text = content
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	lines.add_child(label)


func _style(color: Color, marked: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_width_left = 4 if marked else 0
	box.border_color = ACCENT
	return box
