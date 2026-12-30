extends HBoxContainer
## Pantalla del menú para cambiar a cada personaje: tú y los bots. Las filas a la izquierda y
## el muñeco a la derecha. Lo elegido queda en character_look.gd y se guarda al salir.

const Look = preload("res://scripts/character/character_look.gd")
const Bots = preload("res://scripts/bots/bot_catalog.gd")
const OptionRow = preload("res://scripts/arena/arena_option.gd")
const MenuOption = preload("res://scripts/menu_option.gd")
const Preview = preload("res://scripts/character/look_preview.gd")
const SIDE := 460.0
## Filas que no son barras. [id, nombre, página].
const CHOICES := [
	[&"skin", "Skin", Look.Page.LOOK], [&"cloth", "Color de la ropa", Look.Page.LOOK], [&"hair", "Peinado", Look.Page.LOOK],
	[&"hair_color", "Color del pelo", Look.Page.LOOK], [&"hand", "Mano favorita", Look.Page.LOOK], [&"weapon", "Arma favorita", Look.Page.LOOK],
	[&"profile", "Perfil de progreso", Look.Page.LOOK], [&"sex", "Sexo", Look.Page.BODY], [&"tone", "Tono de piel", Look.Page.BODY],
	[&"build", "Tipo de cuerpo", Look.Page.BODY],
	[&"style", "Estilo de pelea", Look.Page.BEHAVIOR], [&"jumpy", "Saltarín", Look.Page.BEHAVIOR],
]
const HINTS := {
	&"who": "Cada uno guarda lo suyo. Los bots salen en este orden.",
	&"page": "Izquierda y derecha cambian de página.",
	&"cloth": "La camiseta, el chaleco, el mono o el traje. «El de siempre»: el de la skin y, en un bot, el suyo.",
	&"hair": "Bajo una capucha no se ve.",
	&"hand": "Con cuál empuñas. La otra lleva el escudo o la segunda arma.",
	&"weapon": "Al recogerla pasa sola a la mano. Los bots van a por ella.",
	&"sex": "Las medidas se suman a la forma de cada cuerpo.",
	&"build": "Pone peso, gordura y medidas de una vez. Luego puedes retocarlas.",
	&"jumpy": "No deja de saltar mientras pelea.",
}

signal back

var who := Look.PLAYER
var page := Look.Page.LOOK
## Opción -> su fila.
var rows := {}
var preview: Preview
var back_button: Button
var reset_button: Button
var _hint: Label
var _about: StringName = &"who"


func _ready() -> void:
	add_theme_constant_override(&"separation", 16)
	var left := VBoxContainer.new()
	left.add_theme_constant_override(&"separation", 4)
	# Las páginas tienen distinto largo: el menú no cambia de sitio al pasar de una a otra.
	left.custom_minimum_size.y = 15 * (OptionRow.SIZE.y + 4) + 4
	add_child(left)
	_add_row(left, &"who", "Personaje")
	_add_row(left, &"page", "Página")
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	left.add_child(gap)
	for choice in CHOICES:
		_add_row(left, choice[0], choice[1])
	for bar in Look.SLIDERS:
		_add_row(left, bar[0], bar[1])

	var right := VBoxContainer.new()
	right.add_theme_constant_override(&"separation", 8)
	add_child(right)
	preview = Preview.new()
	preview.custom_minimum_size = Vector2(SIDE, 0)
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(preview)
	_hint = Label.new()
	_hint.custom_minimum_size = Vector2(SIDE, 44)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override(&"font_size", 15)
	_hint.add_theme_color_override(&"font_color", Color(1, 1, 1, 0.75))
	right.add_child(_hint)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override(&"separation", 8)
	right.add_child(buttons)
	reset_button = _add_button(buttons, "Como al principio", func() -> void:
		Look.reset(who)
		refresh(&"who"))
	back_button = _add_button(buttons, "Volver  ·  Esc", back.emit)


func open() -> void:
	refresh(&"who")
	rows[&"who"].grab_focus()


static func name_of(who_is: int) -> String:
	return "Tú" if who_is == Look.PLAYER else "Bot %d  ·  %s" % [who_is, Bots.COLORS[who_is - 1].name]


## Páginas que tiene: tu comportamiento lo pones tú.
func pages() -> Array:
	return Look.PAGE_NAMES.keys().filter(func(id: Look.Page) -> bool: return who != Look.PLAYER or id != Look.Page.BEHAVIOR)


func step(id: StringName, dir: int) -> void:
	var look := Look.of(who)
	match id:
		&"who":
			who = posmod(who + dir, Look.BOTS + 1)
			if page not in pages():
				page = Look.Page.LOOK
		&"page":
			page = _next(pages(), page, dir)
		&"skin":
			look.skin = _next(Look.Skins.choices(), look.skin, dir)
		&"sex":
			look.sex = _next(Look.SEXES, look.sex, dir)
		&"tone":
			look.tone = _next(Look.Person.TONES.keys(), look.tone, dir)
		&"hair":
			look.hair = _next(Look.Person.HAIRS.keys(), look.hair, dir)
		&"hair_color":
			look.hair_color = _next(Look.Person.HAIR_COLORS.keys(), look.hair_color, dir)
		&"cloth":
			look.cloth = _next(Look.Person.CLOTHS.keys(), look.cloth, dir)
		&"profile":
			look.profile = _next(Look.Upgrades.PROFILES.keys(), look.profile, dir)
		&"hand":
			look.left_handed = not look.left_handed
		&"weapon":
			look.weapon = _next(Look.weapons(), look.weapon, dir)
		&"style":
			look.style = _next(Look.STYLES, look.style, dir)
		&"jumpy":
			look.jumpy = not look.jumpy
		&"build":
			var at := Look.build_of(look)
			# A medida no es ninguno: hacia delante va al primero y hacia atrás, al último.
			Look.use_build(look, posmod(at + dir, Look.BUILDS.size()) if at >= 0 else (0 if dir > 0 else Look.BUILDS.size() - 1))
		_:
			Look.step(who, id, dir)
	refresh(id)


static func _next(list: Array, now: Variant, dir: int) -> Variant:
	return list[posmod(list.find(now) + dir, list.size())]


func refresh(id: StringName) -> void:
	var look := Look.of(who)
	rows[&"who"].show_value(name_of(who))
	rows[&"page"].show_value(Look.PAGE_NAMES[page])
	rows[&"skin"].show_value(Look.Skins.SKINS[look.skin].name)
	rows[&"cloth"].show_value(Look.Person.CLOTHS[look.cloth][0])
	rows[&"hair"].show_value(Look.Person.HAIRS[look.hair])
	rows[&"hair_color"].show_value(Look.Person.HAIR_COLORS[look.hair_color][0])
	rows[&"tone"].show_value(Look.Person.TONES[look.tone])
	rows[&"sex"].show_value(Look.SEX_NAMES[look.sex])
	rows[&"profile"].show_value(Look.Upgrades.PROFILES[look.profile].name)
	rows[&"hand"].show_value("Izquierda" if look.left_handed else "Derecha")
	rows[&"weapon"].show_value(Look.weapon_name(look.weapon))
	rows[&"style"].show_value(Look.STYLE_NAMES[look.style])
	rows[&"jumpy"].show_value("Sí" if look.jumpy else "No")
	var build := Look.build_of(look)
	rows[&"build"].show_value(Look.CUSTOM_BUILD if build < 0 else Look.BUILDS[build][0])
	for choice in CHOICES:
		rows[choice[0]].visible = choice[2] == page
	for bar in Look.SLIDERS:
		rows[bar[0]].visible = bar[2] == page
		rows[bar[0]].show_value(_reading(bar, look[bar[0]]), inverse_lerp(bar[3], bar[4], look[bar[0]]))
	preview.show_look(look, Color.TRANSPARENT if who == Look.PLAYER else Bots.COLORS[who - 1].color)
	_explain(id)


static func _reading(bar: Array, value: int) -> String:
	match bar[0]:
		&"height":
			return "%d,%02d m" % [value / 100, value % 100]
		&"weight":
			return "%d kg" % value
	# Las medidas van de menos a más desde lo normal.
	return ("+%d" % value if value > 0 else str(value).replace("-", "−")) if bar[3] < 0 else str(value)


func _explain(id: StringName) -> void:
	_about = id
	var look := Look.of(who)
	match id:
		&"skin":
			_hint.text = Look.Skins.SKINS[look.skin].hint
		&"profile":
			_hint.text = Look.Upgrades.PROFILES[look.profile].hint
		&"style":
			_hint.text = Look.STYLE_HINTS[look.style]
		_:
			var bar := Look.slider(id)
			_hint.text = bar[7] if bar else HINTS.get(id, "")
			if _hint.text == "":
				_hint.text = "Arrastra el muñeco para girarlo."


func _add_row(parent: Control, id: StringName, title: String) -> void:
	var row := OptionRow.new()
	row.setup(title)
	row.stepped.connect(func(dir: int) -> void: step(id, dir))
	row.focus_entered.connect(_explain.bind(id))
	row.mouse_entered.connect(_explain.bind(id))
	parent.add_child(row)
	rows[id] = row


func _add_button(parent: Control, title: String, action: Callable) -> Button:
	var button := MenuOption.create(title)
	button.custom_minimum_size.x = (SIDE - 8) * 0.5
	button.pressed.connect(action)
	parent.add_child(button)
	return button
