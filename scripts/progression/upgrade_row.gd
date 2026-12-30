extends Button
## Fila del menú de mejoras: nombre, niveles comprados, precio, lo que se nota ahora y lo
## que se notaría con uno más. Apagada cuando no alcanza, pero se puede recorrer igual.

const MenuOption = preload("res://scripts/menu_option.gd")
const SIZE := Vector2(520, 44)
const PIP_GAP := 17.0
const PRICE_WIDTH := 120.0

var _title := ""
var _color := Color.WHITE
var _rank := 0
var _max_rank := 1
var _price := ""
var _now := ""
var _next := ""
var _affordable := false


func _init() -> void:
	custom_minimum_size = SIZE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_theme_stylebox_override(&"normal", _style(MenuOption.ROW, false))
	add_theme_stylebox_override(&"hover", _style(MenuOption.ROW_HOVER, false))
	add_theme_stylebox_override(&"pressed", _style(MenuOption.ROW_HOVER.darkened(0.2), true))
	# Se dibuja encima del estado normal: marca la elegida con el teclado.
	add_theme_stylebox_override(&"focus", _style(Color(MenuOption.ACCENT, 0.10), true))


func setup(title: String, max_rank: int, color: Color) -> void:
	_title = title
	_max_rank = max_rank
	_color = color


func refresh(rank: int, price: String, now: String, next: String, affordable: bool) -> void:
	_rank = rank
	_price = price
	_now = now
	_next = next
	_affordable = affordable
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var full := _rank >= _max_rank
	var alpha := 1.0 if _affordable or full else 0.5
	draw_string(font, Vector2(18, 15), _title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, alpha))
	for i in _max_rank:
		var at := Vector2(190 + i * PIP_GAP, 10)
		draw_circle(at, 5.5, Color(_color, alpha if i < _rank else 0.25 * alpha))
	draw_string(font, Vector2(size.x - PRICE_WIDTH - 14, 14), _price, HORIZONTAL_ALIGNMENT_RIGHT, PRICE_WIDTH, 14,
		MenuOption.ACCENT if _affordable else Color(1, 1, 1, 0.5))
	var width := size.x - 32.0
	draw_string(font, Vector2(18, 28), _now, HORIZONTAL_ALIGNMENT_LEFT, width, 13, Color(1, 1, 1, 0.7 * alpha))
	draw_string(font, Vector2(18, 40), _next, HORIZONTAL_ALIGNMENT_LEFT, width, 13, Color(_color, alpha))


func _style(color: Color, marked: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_width_left = 4 if marked else 0
	box.border_color = MenuOption.ACCENT
	return box
