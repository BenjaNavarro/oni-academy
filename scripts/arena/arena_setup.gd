extends VBoxContainer
## Pantalla del menú para configurar la arena: una combinación hecha o cada regla por
## separado. Lo elegido queda en arena_rules.gd y se guarda al jugar.

const Rules = preload("res://scripts/arena/arena_rules.gd")
const OptionRow = preload("res://scripts/arena/arena_option.gd")
const MenuOption = preload("res://scripts/menu_option.gd")
const PRESET := &"preset"

signal play
signal back

## Opción -> su fila. La de las combinaciones es PRESET.
var rows := {}
var play_button: Button
var back_button: Button
var _detail: Label


func _ready() -> void:
	add_theme_constant_override(&"separation", 4)
	_add_row(PRESET, "Combinación").stepped.connect(func(dir: int) -> void:
		Rules.step_preset(dir)
		refresh(PRESET))
	add_child(_gap(4))
	for option: Dictionary in Rules.OPTIONS:
		_add_row(option.id, option.name).stepped.connect(func(dir: int) -> void:
			Rules.step(option, dir)
			refresh(option.id))
	_detail = Label.new()
	_detail.custom_minimum_size = Vector2(OptionRow.SIZE.x, 30)
	_detail.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_detail.add_theme_font_size_override(&"font_size", 15)
	_detail.add_theme_color_override(&"font_color", Color(1, 1, 1, 0.75))
	add_child(_detail)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override(&"separation", 8)
	add_child(buttons)
	back_button = _add_button(buttons, "Volver  ·  Esc", back.emit)
	play_button = _add_button(buttons, "Jugar", play.emit)


func open() -> void:
	refresh(PRESET)
	play_button.grab_focus()


## Pone los valores al día y explica el de la fila `id`.
func refresh(id: StringName) -> void:
	var preset := Rules.preset()
	rows[PRESET].show_value(Rules.CUSTOM if preset < 0 else Rules.presets()[preset].name)
	for option: Dictionary in Rules.OPTIONS:
		rows[option.id].show_value(Rules.choice(option)[1])
		rows[option.id].visible = Rules.applies(option.id)
	_explain(id)


func _explain(id: StringName) -> void:
	_detail.text = "Cambia lo que quieras: clic, o flechas izquierda y derecha."
	for option: Dictionary in Rules.OPTIONS:
		if option.id == id:
			_detail.text = Rules.choice(option)[2]


func _add_row(id: StringName, title: String) -> OptionRow:
	var row := OptionRow.new()
	row.setup(title)
	row.focus_entered.connect(_explain.bind(id))
	row.mouse_entered.connect(_explain.bind(id))
	add_child(row)
	rows[id] = row
	return row


func _add_button(parent: Control, title: String, action: Callable) -> Button:
	var button := MenuOption.create(title)
	button.custom_minimum_size.x = (OptionRow.SIZE.x - 8) * 0.5
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _gap(height: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	return gap
