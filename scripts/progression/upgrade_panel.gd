extends CanvasLayer
## Menú de mejoras de las arenas. Sale al caer si te alcanza para algo y pausa el juego
## mientras eliges, con el ratón o con las flechas y Enter; Esc lo cierra. Lo que no
## gastes queda para la próxima caída.

const Catalog = preload("res://scripts/progression/progression_catalog.gd")
const Progress = preload("res://scripts/progression/arena_progress.gd")
const UpgradeRow = preload("res://scripts/progression/upgrade_row.gd")
const MenuOption = preload("res://scripts/menu_option.gd")
const INK := Color("102136")
const MUTED := Color(1, 1, 1, 0.65)
## Al aparecer no hace caso de teclas ni clics (s): quien cae suele venir pulsando algo.
const GRACE := 0.5
const COLUMN_GAP := 16
## Van bajo los atributos y el combate: las que mueven el cuerpo sin elegirlas con la rueda.
const MOBILITY: Array[StringName] = [&"acrobatics", &"super_jump"]

var is_open := false
var continue_button: Button
## Gasta los puntos según tu perfil; sin uno elegido no sale.
var profile_button: Button
## Mejora -> su fila.
var rows := {}

var _progress: Progress
var _body: CharacterBody3D
## Lo que se esconde mientras está abierto.
var _hud: CanvasLayer
## Lo que se puede comprar en este modo.
var _offered: Array[StringName] = Catalog.ALL
var _score: Label
var _points: Label
var _grace := 0.0


func setup(progress: Progress, body: CharacterBody3D, hud: CanvasLayer, offered := Catalog.ALL) -> void:
	_progress = progress
	_body = body
	_hud = hud
	_offered = offered


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Encima del marcador y debajo de la pausa.
	layer = 50
	visible = false
	_build()


func _exit_tree() -> void:
	if is_open:
		get_tree().paused = false


func open(knockouts: int, falls: int) -> void:
	if is_open:
		return
	is_open = true
	_grace = GRACE
	_body.set_inventory_open(false)
	get_tree().paused = true
	_hud.visible = false
	visible = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_score.text = ("Derribos %d  −  caídas %d  =  %d" % [knockouts, falls, knockouts - falls]).replace("-", "−")
	_refresh()
	_focus_first()


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	_hud.visible = true
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func buy(id: StringName) -> bool:
	if not is_open or not _progress.buy(_body, id):
		return false
	_refresh()
	if not _progress.can_buy_any(_body, _offered):
		continue_button.grab_focus()
	return true


## Lo que compraría tu perfil con lo que tienes.
func buy_profile() -> void:
	if not is_open:
		return
	_progress.buy_profile(_body, Catalog.favorites(_body.look.get(&"profile", Catalog.BALANCED), _offered), _offered)
	_refresh()
	continue_button.grab_focus()


func _process(delta: float) -> void:
	_grace = maxf(0.0, _grace - delta)


func _input(event: InputEvent) -> void:
	if not is_open:
		return
	if _grace > 0.0:
		if event is InputEventKey or event is InputEventMouseButton:
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"freeze") and not event.is_echo():
		# Antes de cerrar: con el árbol en marcha, la misma tecla abriría la pausa.
		get_viewport().set_input_as_handled()
		close()


func _refresh() -> void:
	var points := _progress.available(_body)
	_points.text = "1 punto" if points == 1 else "%d puntos" % points
	for id: StringName in rows:
		var rank := _progress.rank(_body, id)
		var start := _progress.start_level(_body, id)
		var full := rank >= Catalog.max_rank(id)
		var cost := Catalog.cost(id)
		rows[id].refresh(rank,
			"Al máximo" if full else ("1 punto" if cost == 1 else "%d puntos" % cost),
			Catalog.effect(id, rank, start) if rank > 0 else Catalog.summary(id),
			"" if full else "→  " + Catalog.effect(id, rank + 1, start),
			_progress.can_buy(_body, id))
	if profile_button:
		profile_button.disabled = not _progress.can_buy_any(_body, _offered)


func _focus_first() -> void:
	for id: StringName in rows:
		if _progress.can_buy(_body, id):
			rows[id].grab_focus()
			return
	continue_button.grab_focus()


# --- CONSTRUCCIÓN ---

func _build() -> void:
	var screen := ColorRect.new()
	screen.color = Color(0, 0, 0, 0.6)
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(screen)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.add_child(center)
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(INK, 0.97)
	box.border_width_left = 4
	box.border_color = MenuOption.ACCENT
	box.set_content_margin_all(14)
	panel.add_theme_stylebox_override(&"panel", box)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 4)
	panel.add_child(column)

	var top := HBoxContainer.new()
	column.add_child(top)
	top.add_theme_constant_override(&"separation", 16)
	_add_label(top, "MEJORAS", 26, Color.WHITE)
	# En la misma línea: con todo lo que se puede ofrecer, no sobra alto.
	_add_label(top, "Los puntos salen de tu mejor marcador al caer. Lo que compres vale al reaparecer.", 13, MUTED).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_score = _add_label(top, "", 13, MUTED)
	_points = _add_label(top, "", 26, MenuOption.ACCENT)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", COLUMN_GAP)
	column.add_child(columns)
	var physical := _add_column(columns, "ATRIBUTOS", Catalog.ATTRIBUTES)
	var powers := Catalog.ABILITIES.filter(func(id: StringName) -> bool: return id not in MOBILITY and id in _offered)
	# Con habilidades, el sigilo va bajo ellas: a la izquierda no cabe.
	_add_group(physical, "COMBATE", Catalog.COMBAT if powers.is_empty() else Catalog.COMBAT.filter(func(id: StringName) -> bool: return id != &"sigilo"))
	_add_group(physical, "MOVIMIENTO", MOBILITY)
	if not powers.is_empty():
		_add_group(_add_column(columns, "HABILIDADES  ·  rueda arriba elige, F usa", powers), "SIGILO", [&"sigilo"] as Array[StringName])

	var bottom := HBoxContainer.new()
	column.add_child(bottom)
	var hint := _add_label(bottom, "Clic, o flechas y Enter  ·  Lo que no gastes queda para la próxima caída", 14, MUTED)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var profile: StringName = _body.look.get(&"profile", Catalog.BALANCED)
	if profile != Catalog.BALANCED:
		profile_button = MenuOption.create("Como %s" % String(Catalog.PROFILES[profile].name).to_lower())
		profile_button.custom_minimum_size.x = 220
		profile_button.pressed.connect(buy_profile)
		bottom.add_child(profile_button)
		bottom.add_theme_constant_override(&"separation", 8)
	continue_button = MenuOption.create("Continuar  ·  Esc")
	continue_button.custom_minimum_size.x = 220
	continue_button.pressed.connect(close)
	bottom.add_child(continue_button)


func _add_column(parent: Control, title: String, ids: Array[StringName]) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 4)
	parent.add_child(column)
	_add_label(column, title, 14, MUTED)
	_add_rows(column, ids)
	return column


## Otra lista en la misma columna; sin nada que ofrecer, ni el título.
func _add_group(column: VBoxContainer, title: String, ids: Array[StringName]) -> void:
	if ids.any(func(id: StringName) -> bool: return id in _offered):
		_add_label(column, title, 14, MUTED)
		_add_rows(column, ids)


func _add_rows(column: VBoxContainer, ids: Array[StringName]) -> void:
	for id in ids:
		if id not in _offered:
			continue
		var row := UpgradeRow.new()
		row.setup(Catalog.display_name(id), Catalog.max_rank(id), Catalog.color(id))
		row.pressed.connect(buy.bind(id))
		column.add_child(row)
		rows[id] = row


func _add_label(parent: Control, content: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = content
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	parent.add_child(label)
	return label
