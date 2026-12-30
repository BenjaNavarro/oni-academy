extends Control
## Menú de inventario del mapa de pruebas, al estilo de los shooters de supervivencia.
## Tab lo abre: el personaje se agacha y deja la mochila abierta en el suelo.
## Tres columnas: CERCA (objetos sueltos al alcance), MOCHILA (suministros y carga)
## y EQUIPO (mochila, armas y la armadura puesta). Clic recoge o equipa, clic derecho suelta, y los
## objetos se pueden arrastrar entre columnas. Tab o Esc lo cierran.

const Catalog = preload("res://scripts/inventory/item_catalog.gd")
const Armor = preload("res://scripts/player/armor/armor_catalog.gd")
const INK := Color("102136")
const ROW := Color("1b3150")
const ROW_HOVER := Color("26456e")
const ACCENT := Color("7ff3de")
const MUTED := Color(1, 1, 1, 0.6)
const LOAD_COLORS := {
	Catalog.Load.LIGHT: Color("7ff3de"),
	Catalog.Load.MEDIUM: Color("f3e27f"),
	Catalog.Load.HEAVY: Color("f3a35f"),
	Catalog.Load.OVERLOADED: Color("f36f6f"),
}
## Cada cuánto se revisa qué hay en el suelo con el menú abierto.
const NEARBY_REFRESH := 0.25
const WEAPON_KEYS := {&"pistol": "1", &"rifle": "2", &"baton": "3", &"staff": "4",
	&"knife": "5", &"katana": "6", &"hammer": "7",
	&"shotgun": "5", &"smg": "6", &"launcher": "7", &"rail": "8",
	&"carbine": "2", &"lever": "2", &"quarterstaff": "4", &"crossbow": "8", &"longbow": "8",
	&"longsword": "4", &"luma": "3", &"cleaver": "5", &"vibro": "6"}
## Sin hueco fijo: aparecen en EQUIPO solo cuando se llevan.
const EXTRA_WEAPONS: Array[StringName] = [&"knife", &"katana", &"hammer", &"shotgun", &"smg", &"launcher", &"rail",
	&"redeemer", &"minigun", &"carbine", &"lever", &"crossbow", &"longbow", &"quarterstaff",
	&"longsword", &"luma", &"cleaver", &"vibro"]
## Lo que se elige aquí para la mano secundaria.
const OFF_HAND: Array[StringName] = [&"shield", &"riot_shield", &"rope"]

enum Zone { NEARBY, PACK, GEAR }

@onready var player = $"../../Player"

var is_open := false
var _zones := {}  # Zone -> VBoxContainer con las filas
var _load_label: Label
var _load_bar: ProgressBar
var _effects_label: Label
var _refresh_left := 0.0
var _nearby_ids := []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build()
	player.inventory.changed.connect(_rebuild, CONNECT_DEFERRED)
	player.body_armor.changed.connect(_rebuild, CONNECT_DEFERRED)
	player.inventory_toggled.connect(_on_player_toggled)


func _input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if event.is_action_pressed(&"inventory"):
		toggle()
		get_viewport().set_input_as_handled()
	elif is_open and event.is_action_pressed(&"freeze"):
		close()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if is_open:
		close()
	else:
		open()


func open() -> bool:
	return player.set_inventory_open(true)


func close() -> void:
	player.set_inventory_open(false)


func _on_player_toggled(open_now: bool) -> void:
	is_open = open_now
	visible = open_now
	if player.movement_input.uses_device_input:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if open_now else Input.MOUSE_MODE_CAPTURED)
	_refresh_left = 0.0
	_rebuild()


func _process(delta: float) -> void:
	if not is_open:
		return
	if player.movement_input.uses_device_input and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE and not get_tree().paused:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = NEARBY_REFRESH
		var ids: Array = player.nearby_items().map(func(item: Node) -> int: return item.get_instance_id())
		if ids != _nearby_ids:
			_rebuild()


# --- ACCIONES (también las usan las pruebas) ---

## Recoge un objeto del suelo.
func take(item: Node) -> int:
	var added: int = player.pick_up(item)
	_rebuild.call_deferred()
	return added


## Suelta un objeto del inventario, con la pila entera, o se quita una pieza de armadura.
func drop(id: StringName) -> void:
	if player.body_armor.wears(id):
		player.take_off_armor(Armor.slot_of(id))
	else:
		player.drop_item(id, player.inventory.count(id))
	_rebuild.call_deferred()


## Elige el arma que irá a la mano al cerrar; repetirla deja las manos libres.
func equip(id: StringName) -> void:
	# El escudo y la cuerda van en la otra mano y conviven con el arma.
	if id in OFF_HAND:
		player.toggle_off_hand(id)
		_rebuild.call_deferred()
		return
	if Catalog.kind(id) != Catalog.Kind.WEAPON:
		return
	player.equip(&"unarmed" if player.chosen_weapon() == id else id)
	_rebuild.call_deferred()


## Lo que pasa al soltar en `zone` algo arrastrado desde otra columna.
func move_to(zone: Zone, data: Dictionary) -> void:
	if data.zone == Zone.NEARBY and zone != Zone.NEARBY:
		take(data.item)
	elif data.zone != Zone.NEARBY and zone == Zone.NEARBY:
		drop(data.id)
	elif data.zone == Zone.PACK and zone == Zone.GEAR:
		equip(data.id)


## Resumen de lo que la carga cambia, p. ej. "Velocidad −8 % · Salto −5 % · ...".
static func effects_text(ratio: float) -> String:
	var parts := []
	for row in [[Catalog.Effect.SPEED, "Velocidad"], [Catalog.Effect.JUMP, "Salto"],
			[Catalog.Effect.STAMINA_COST, "Costo de estamina"], [Catalog.Effect.STAMINA_RECOVERY, "Recuperación"]]:
		var percent := roundi((Catalog.load_effect(ratio, row[0]) - 1.0) * 100.0)
		if percent != 0:
			parts.append("%s %s%d %%" % [row[1], "+" if percent > 0 else "−", absi(percent)])
	if Catalog.load_level(ratio) == Catalog.Load.OVERLOADED:
		parts.append("sin esprint")
	return "Sin penalización por peso" if parts.is_empty() else " · ".join(parts)


# --- CONSTRUCCIÓN ---

func _build() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.04, 0.08, 0.35)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	_column(Zone.NEARBY, "CERCA", 0.0, 24.0, 250.0)
	var pack := _column(Zone.PACK, "MOCHILA", 0.0, 286.0, 250.0)
	_column(Zone.GEAR, "EQUIPO", 1.0, -324.0, 300.0)

	# Carga bajo el título de la mochila.
	var header: VBoxContainer = pack.get_child(0).get_child(0)
	_load_label = Label.new()
	_load_label.add_theme_font_size_override("font_size", 13)
	header.add_child(_load_label)
	_load_bar = ProgressBar.new()
	_load_bar.show_percentage = false
	_load_bar.custom_minimum_size = Vector2(0, 6)
	_load_bar.max_value = 1.0
	_load_bar.add_theme_stylebox_override("background", _flat(Color(1, 1, 1, 0.15)))
	header.add_child(_load_bar)
	_effects_label = _label("", 12, MUTED)
	_effects_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(_effects_label)

	var hint := Label.new()
	hint.text = "Clic: recoger o equipar · Clic derecho: soltar · Arrastra entre columnas · Tab o Esc: cerrar"
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.offset_left = -400
	hint.offset_right = 400
	hint.offset_top = -40
	hint.offset_bottom = -16
	add_child(hint)


## Columna anclada a la izquierda (anchor 0) o a la derecha (anchor 1).
func _column(zone: Zone, title: String, anchor: float, left: float, width: float) -> DropZone:
	var column := DropZone.new()
	column.menu = self
	column.zone = zone
	column.anchor_left = anchor
	column.anchor_right = anchor
	column.anchor_bottom = 1.0
	column.offset_left = left
	column.offset_right = left + width
	column.offset_top = 24
	column.offset_bottom = -56
	column.add_theme_stylebox_override("panel", _flat(Color(INK, 0.86), 10))
	add_child(column)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(body)
	var header := VBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(header)
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", ACCENT)
	header.add_child(label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	body.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 4)
	rows.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(rows)
	_zones[zone] = rows
	return column


func _rebuild() -> void:
	if not is_open or _zones.is_empty():
		return
	var inventory = player.inventory
	var nearby: Array = player.nearby_items()
	_nearby_ids = nearby.map(func(item: Node) -> int: return item.get_instance_id())

	var level: int = Catalog.load_level(player.load_ratio())
	_load_label.text = "%.1f / %.1f kg · %s" % [player.carried_weight(), inventory.total_capacity(), Catalog.load_name(level)]
	_load_label.add_theme_color_override("font_color", LOAD_COLORS[level])
	_load_bar.value = minf(player.load_ratio(), 1.0)
	_load_bar.add_theme_stylebox_override("fill", _flat(LOAD_COLORS[level]))
	_effects_label.text = effects_text(player.load_ratio())

	for zone in _zones:
		for row in _zones[zone].get_children():
			_zones[zone].remove_child(row)
			row.queue_free()

	for item in nearby:
		var full: bool = inventory.count(item.item_id) >= Catalog.stack_limit(item.item_id)
		var tag := "lleno" if full else ""
		if Armor.has(item.item_id):
			tag = "cambiar" if player.body_armor.piece(Armor.slot_of(item.item_id)) else "ponérsela"
		elif not full and player.must_hold(item.item_id):
			tag = "a las manos"
		_row(Zone.NEARBY, item.item_id, item.count, item, tag)
	if nearby.is_empty():
		_empty(Zone.NEARBY, "Nada al alcance")

	var supplies := 0
	for id in inventory.items():
		if not Catalog.is_equipment(id) and id not in EXTRA_WEAPONS and id not in OFF_HAND:
			_row(Zone.PACK, id, inventory.count(id))
			supplies += 1
	if supplies == 0:
		_empty(Zone.PACK, "Sin suministros")

	var chosen: StringName = player.chosen_weapon()
	for slot in Catalog.EQUIPMENT:
		var id: StringName = slot[0]
		if inventory.has(id):
			var tag: String = "elegida" if id == chosen or id == player._off_hand.item else WEAPON_KEYS.get(id, "")
			_row(Zone.GEAR, id, inventory.count(id), null, tag, slot[1])
		else:
			_empty(Zone.GEAR, "%s · vacío" % slot[1])
	for id in EXTRA_WEAPONS:
		if inventory.has(id):
			_row(Zone.GEAR, id, inventory.count(id), null, "elegida" if id == chosen else WEAPON_KEYS.get(id, ""), "Arma extra")
	for id in OFF_HAND:
		if inventory.has(id) and not Catalog.is_equipment(id):
			_row(Zone.GEAR, id, 1, null, "elegida" if id == player._off_hand.item else "", "Mano secundaria")
	for piece: Dictionary in player.body_armor.pieces():
		_row(Zone.GEAR, piece.id, 1, null, "%d / %d" % [ceili(piece.points), roundi(Armor.PIECES[piece.id].armor)],
			"Armadura · %s" % Armor.SLOT_NAMES[Armor.slot_of(piece.id)].to_lower())
	if player.body_armor.pieces().is_empty():
		_empty(Zone.GEAR, "Armadura · nada puesto")


func _row(zone: Zone, id: StringName, amount: int, item: Node = null, tag := "", caption := "") -> void:
	var row := ItemRow.new()
	row.menu = self
	row.zone = zone
	row.id = id
	row.item = item
	row.add_theme_stylebox_override("panel", _flat(ROW, 6))
	row.custom_minimum_size = Vector2(0, 44 if zone == Zone.GEAR else 34)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)

	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_theme_constant_override("separation", 0)
	line.add_child(text)
	if caption:
		text.add_child(_label(caption, 11, MUTED))
	var title := Catalog.display_name(id)
	if amount > 1:
		title += "  ×%d" % amount
	text.add_child(_label(title, 15, ACCENT if tag == "elegida" else Color.WHITE))

	var right := VBoxContainer.new()
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(right)
	if tag:
		right.add_child(_label(tag, 11, ACCENT if tag == "elegida" else MUTED, HORIZONTAL_ALIGNMENT_RIGHT))
	right.add_child(_label("%.2f kg" % (Catalog.weight(id) * amount), 12, MUTED, HORIZONTAL_ALIGNMENT_RIGHT))
	_zones[zone].add_child(row)


func _empty(zone: Zone, text: String) -> void:
	var label := _label(text, 13, Color(1, 1, 1, 0.35))
	label.custom_minimum_size = Vector2(0, 34)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_zones[zone].add_child(label)


func _label(text: String, font_size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _flat(color: Color, margin := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(4)
	box.set_content_margin_all(margin)
	return box


## Fila de un objeto: clic, clic derecho y origen de arrastre.
class ItemRow extends PanelContainer:
	var menu
	var zone: int
	var id: StringName
	var item: Node

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(func() -> void: self_modulate = Color(1.35, 1.35, 1.35))
		mouse_exited.connect(func() -> void: self_modulate = Color.WHITE)

	func _gui_input(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click == null or not click.pressed:
			return
		if click.button_index == MOUSE_BUTTON_LEFT:
			if zone == Zone.NEARBY:
				menu.take(item)
			elif zone == Zone.GEAR:
				menu.equip(id)
		elif click.button_index == MOUSE_BUTTON_RIGHT and zone != Zone.NEARBY:
			menu.drop(id)

	func _get_drag_data(_at: Vector2) -> Variant:
		var preview := Label.new()
		preview.text = Catalog.display_name(id)
		preview.add_theme_color_override("font_color", ACCENT)
		set_drag_preview(preview)
		return {"zone": zone, "id": id, "item": item}

	# Soltar sobre una fila cuenta como soltar sobre su columna.
	func _can_drop_data(at: Vector2, data: Variant) -> bool:
		var column: DropZone = _column()
		return column != null and column._can_drop_data(at, data)

	func _drop_data(at: Vector2, data: Variant) -> void:
		_column()._drop_data(at, data)

	func _column() -> DropZone:
		var node := get_parent()
		while node and not node is DropZone:
			node = node.get_parent()
		return node


## Columna que acepta objetos arrastrados desde otra columna.
class DropZone extends PanelContainer:
	var menu
	var zone: int

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.has("zone") and data.zone != zone

	func _drop_data(_at: Vector2, data: Variant) -> void:
		menu.move_to(zone, data)
