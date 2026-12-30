extends CanvasLayer
## Rueda de inventario. Se mantiene el botón central del ratón: el juego sigue a su ritmo,
## el ratón apunta a un sector (la cámara no gira) y al soltar se elige. Con la rueda se
## cambia de página (arma, mano secundaria, poderes) y el clic derecho o Esc cancelan.
## La crea Player cuando lo controla una persona. Elegir sigue las mismas reglas que la
## rueda del ratón: ver choose_main_hand y choose_off_hand en player.gd.

const Catalog = preload("res://scripts/inventory/item_catalog.gd")
const ItemModels = preload("res://scripts/inventory/item_models.gd")
const OffHand = preload("res://scripts/player/off_hand.gd")
const Abilities = preload("res://scripts/player/abilities/ability_catalog.gd")

const ACTION := &"weapon_wheel"
const INK := Color("102136")
const ACCENT := Color("7ff3de")
const MUTED := Color(1, 1, 1, 0.6)
const WARNING := Color("f3a35f")

enum Page { MAIN, OFF, POWERS }
const PAGE_NAMES := {Page.MAIN: "ARMA", Page.OFF: "MANO SECUNDARIA", Page.POWERS: "PODERES"}

## Radios del anillo a 720 px de alto.
const INNER := 128.0
const OUTER := 272.0
## Cuánto hay que mover el ratón desde el centro para apuntar a un sector.
const DEAD_ZONE := 34.0
const REACH := 120.0
const ICON_SIZE := Vector2i(256, 128)
## Desde dónde se miran los objetos que no van en silueta, si no sirve el tres cuartos.
const ICON_VIEWS := {&"shield": Vector3(0.25, 0.1, -1.0), &"riot_shield": Vector3(0.25, 0.1, -1.0), &"rope": Vector3(0.0, 1.0, 0.35), &"grenade": Vector3(0.3, 0.25, 1.0)}

var is_open := false
var page := Page.MAIN
## Sector apuntado; -1 = ninguno, y soltar no cambia nada.
var hovered := -1
var pointer := Vector2.ZERO
## Sectores de la página: {id, name, detail, reason, chosen}. `reason` vacío = se puede elegir.
var entries: Array[Dictionary] = []

var player
var _view: Control
var _icons := {}  # id -> SubViewport


func _init(owner_player = null) -> void:
	player = owner_player
	layer = 50


func _ready() -> void:
	# También en pausa, para cerrarse.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_view = Control.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.visible = false
	_view.draw.connect(_draw_wheel)
	add_child(_view)


# Fuera de la ventana no llega la suelta del botón.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		close(false)


func _input(event: InputEvent) -> void:
	if not is_open:
		if InputMap.has_action(ACTION) and event.is_action_pressed(ACTION) and not event.is_echo() and open():
			get_viewport().set_input_as_handled()
		return
	if event.is_action_released(ACTION):
		close(true)
	elif event is InputEventMouseMotion:
		aim(event.relative)
	elif event is InputEventMouseButton:
		# Las sueltas pasan: quien venía bloqueando o apuntando no se queda enganchado.
		if not event.pressed:
			return
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				turn_page(-1)
			MOUSE_BUTTON_WHEEL_DOWN:
				turn_page(1)
			MOUSE_BUTTON_RIGHT:
				close(false)
	elif event.is_action_pressed(&"freeze"):
		close(false)
	else:
		return
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not is_open:
		return
	if not _can_stay_open():
		close(false)
		return
	_fill()
	_view.queue_redraw()


## Abre en la última página usada. Devuelve false si ahora no se puede.
func open() -> bool:
	if is_open or not _can_stay_open():
		return false
	is_open = true
	pointer = Vector2.ZERO
	hovered = -1
	if page not in pages():
		page = Page.MAIN
	_fill()
	_view.visible = true
	_view.queue_redraw()
	return true


## Cierra; con `apply`, elige el sector apuntado.
func close(apply := false) -> void:
	if not is_open:
		return
	_fill()
	is_open = false
	_view.visible = false
	if apply and hovered >= 0 and hovered < entries.size() and entries[hovered].reason == "":
		select(entries[hovered].id)


func select(id: StringName) -> bool:
	if page == Page.MAIN:
		return player.choose_main_hand(id)
	return player.choose_off_hand(id)


## Las páginas con algo que mostrar. Poderes solo si ya aprendió alguno.
func pages() -> Array:
	var list := [Page.MAIN, Page.OFF]
	if not player._off_hand.learned.is_empty():
		list.append(Page.POWERS)
	return list


func turn_page(step: int) -> void:
	var list := pages()
	page = list[posmod(list.find(page) + step, list.size())]
	_fill()
	_update_hovered()
	_view.queue_redraw()


## Mueve el puntero virtual; el ratón sigue capturado.
func aim(relative: Vector2) -> void:
	pointer = (pointer + relative).limit_length(REACH)
	_update_hovered()


func _update_hovered() -> void:
	if pointer.length() < DEAD_ZONE or entries.is_empty():
		hovered = -1
		return
	# El primer sector queda centrado arriba; siguen en el sentido del reloj.
	var turn := fposmod(pointer.angle() + PI * 0.5 + PI / entries.size(), TAU)
	hovered = mini(int(turn / TAU * entries.size()), entries.size() - 1)


func _can_stay_open() -> bool:
	return player != null and player.movement_input.uses_device_input and not get_tree().paused \
		and not player.inventory_open and not player.is_knocked_down and not player.is_getting_up \
		and player.vitality.is_conscious() and not player.is_in_takedown


# --- CONTENIDO ---

func _fill() -> void:
	entries.clear()
	var inventory = player.inventory
	var weapons = player._weapons
	var hand = player._off_hand
	var main: StringName = player._main_hand()
	match page:
		Page.MAIN:
			for id in weapons.SLOTS:
				if not weapons.owns(id):
					continue
				var detail := ""
				if id in weapons.GUNS:
					detail = weapons.count_text(id)
				if OffHand.two_handed(id):
					detail += ("  ·  " if detail else "") + "Dos manos"
				_add(id, "Puños" if id == &"unarmed" else Catalog.display_name(id), detail,
					player.main_hand_blocker(id), id == main)
		Page.OFF:
			for id in OffHand.CHOICES:
				if id in Abilities.ACTIVE:
					continue
				if id == OffHand.GRIP:
					if not OffHand.GRIPPABLE.any(func(weapon: StringName) -> bool: return inventory.has(weapon)):
						continue
				elif id != OffHand.FREE and not inventory.has(id):
					continue
				var detail := ""
				if id == &"pistol":
					detail = "%d / %s" % [hand.ammo, "∞" if weapons.stock(id) < 0 else str(weapons.stock(id))]
				elif id in [&"medkit", &"bandage", &"grenade"]:
					detail = "×%d" % inventory.count(id)
				_add(id, OffHand.display_name(id), detail, player.off_hand_blocker(id), id == hand.item)
		Page.POWERS:
			_add(OffHand.FREE, "Sin poder", "Mano libre", "", hand.item not in Abilities.ACTIVE)
			for id in OffHand.CHOICES:
				if id in Abilities.ACTIVE and id in hand.learned:
					var cost: float = Abilities.COSTS.get(id, 0.0)
					var detail := "Concentración %d" % roundi(cost) if cost > 0.0 else "Cuesta según el peso"
					_add(id, OffHand.display_name(id), detail, "", id == hand.item)
	if hovered >= entries.size():
		hovered = -1


func _add(id: StringName, title: String, detail: String, reason: String, chosen: bool) -> void:
	entries.append({"id": id, "name": title, "detail": detail, "reason": reason, "chosen": chosen})


## Armas: silueta blanca de costado. El resto va con sus colores, que es lo que lo distingue.
## Cada una se dibuja una vez y se guarda.
func _icon(id: StringName) -> Texture2D:
	if not Catalog.has(id):
		return null
	if not _icons.has(id):
		_icons[id] = _render_icon(id)
	return _icons[id].get_texture()


func _render_icon(id: StringName) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = ICON_SIZE
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	var model: Node3D = ItemModels.build(id)
	viewport.add_child(model)
	var box: AABB = ItemModels.bounds(model)
	var view: Basis
	if _is_silhouette(id):
		var white := StandardMaterial3D.new()
		white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for mesh in model.find_children("*", "MeshInstance3D", true, false):
			mesh.material_override = white
		# Se mira por el lado más delgado, con el largo acostado.
		var order := [0, 1, 2]
		order.sort_custom(func(a: int, b: int) -> bool: return box.size[a] > box.size[b])
		var right := Vector3.ZERO
		right[order[0]] = -1.0 if order[0] == 2 else 1.0
		var up := Vector3.ZERO
		up[order[1]] = 1.0
		view = Basis(right, up, right.cross(up))
	else:
		# En tres cuartos; el escudo, casi de frente (-Z es su cara).
		var from: Vector3 = ICON_VIEWS.get(id, Vector3(0.45, 0.7, 1.0))
		view = Basis.looking_at(-from.normalized())
		var light := DirectionalLight3D.new()
		light.light_energy = 1.4
		viewport.add_child(light)
		light.basis = view * Basis.from_euler(Vector3(-0.5, -0.4, 0.0))
		var ambient := WorldEnvironment.new()
		ambient.environment = Environment.new()
		ambient.environment.background_mode = Environment.BG_CLEAR_COLOR
		ambient.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		ambient.environment.ambient_light_color = Color.WHITE
		ambient.environment.ambient_light_energy = 0.7
		viewport.add_child(ambient)
	# Encuadre con lo que ocupa el modelo visto desde ahí.
	var seen: AABB = Transform3D(view.inverse(), Vector3.ZERO) * box
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var aspect := float(ICON_SIZE.x) / ICON_SIZE.y
	camera.size = maxf(seen.size.y, seen.size.x / aspect) * 1.08
	camera.far = 20.0
	viewport.add_child(camera)
	camera.transform = Transform3D(view, box.get_center() + view.z * 5.0)
	return viewport


func _is_silhouette(id: StringName) -> bool:
	return Catalog.kind(id) == Catalog.Kind.WEAPON and not OffHand.is_shield(id)


# --- DIBUJO ---

func _draw_wheel() -> void:
	var size := _view.size
	var scale := minf(size.x / 1280.0, size.y / 720.0)
	var center := size * 0.5
	var font := ThemeDB.fallback_font
	_view.draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.04, 0.08, 0.45))
	_view.draw_set_transform(center, 0.0, Vector2.ONE * scale)

	var count := entries.size()
	var step := TAU / maxi(count, 1)
	for i in count:
		var entry: Dictionary = entries[i]
		var middle := -PI * 0.5 + step * i
		var gap := 0.012 if count > 1 else 0.0
		var over := i == hovered
		var outer := OUTER + (8.0 if over else 0.0)
		var fill := Color(INK, 0.86)
		if over:
			fill = Color("2f5f74", 0.96) if entry.reason == "" else Color("4a3340", 0.96)
		_sector(INNER, outer, middle - step * 0.5 + gap, middle + step * 0.5 - gap, fill)
		if entry.chosen:
			_view.draw_arc(Vector2.ZERO, outer - 3.0, middle - step * 0.5 + gap, middle + step * 0.5 - gap, 32, ACCENT, 5.0, true)
		_draw_entry(entry, Vector2.from_angle(middle) * (INNER + OUTER) * 0.5, count, font)

	_view.draw_circle(Vector2.ZERO, INNER - 8.0, Color(INK, 0.92))
	if pointer.length() >= DEAD_ZONE:
		var direction := pointer.normalized()
		_view.draw_arc(Vector2.ZERO, INNER - 8.0, direction.angle() - 0.2, direction.angle() + 0.2, 16, ACCENT, 4.0, true)
	_draw_center(font)
	_draw_pages(font)
	# Sobre el aviso de recoger que pueda haber debajo.
	_view.draw_rect(Rect2(-250.0, OUTER + 40.0, 500.0, 28.0), Color(INK, 0.95))
	_text(font, Vector2(0, OUTER + 59.0), "Suelta: elegir  ·  Rueda: cambiar de página  ·  Clic derecho: cancelar", 14, MUTED, 700.0)


func _sector(inner: float, outer: float, from: float, to: float, color: Color) -> void:
	var points := PackedVector2Array()
	var parts := maxi(4, ceili((to - from) * 24.0))
	for i in parts + 1:
		points.append(Vector2.from_angle(lerpf(from, to, float(i) / parts)) * outer)
	for i in parts + 1:
		points.append(Vector2.from_angle(lerpf(to, from, float(i) / parts)) * inner)
	_view.draw_colored_polygon(points, color)
	points.append(points[0])
	_view.draw_polyline(points, Color(1, 1, 1, 0.14), 1.0, true)


func _draw_entry(entry: Dictionary, at: Vector2, count: int, font: Font) -> void:
	var tint := Color.WHITE if entry.reason == "" else Color(1, 1, 1, 0.3)
	if entry.chosen:
		tint = Color(ACCENT, tint.a)
	# Lo que va con sus colores no se tiñe.
	var icon_tint := tint if _is_silhouette(entry.id) else Color(1, 1, 1, tint.a)
	# Con muchos sectores, iconos y letra más chicos.
	var width := clampf(TAU * at.length() / maxi(count, 1) * 0.84, 60.0, 112.0)
	var texture := _icon(entry.id)
	if texture:
		var icon := Vector2(width, width * 0.5)
		_view.draw_texture_rect(texture, Rect2(at - Vector2(icon.x * 0.5, icon.y * 0.72), icon), false, icon_tint)
		_text(font, at + Vector2(0, width * 0.14 + 14.0), _short(entry), 11 if count > 9 else 13, tint, width + 10.0)
		return
	var color: Color = Abilities.COLORS.get(entry.id, Color.WHITE)
	if entry.id in Abilities.ACTIVE:
		_view.draw_circle(at - Vector2(0, 14), 13.0, Color(color, tint.a))
	else:
		_view.draw_arc(at - Vector2(0, 14), 12.0, 0.0, TAU, 32, tint, 2.5, true)
	_text(font, at + Vector2(0, 22), entry.name, 12 if count > 9 else 14, tint, width + 24.0)


## En el sector va el nombre corto y la cantidad; el completo, al centro.
func _short(entry: Dictionary) -> String:
	var title: String = entry.name
	match entry.id:
		&"rifle":
			title = "Rifle"
		&"lever":
			title = "Palanca"
		&"launcher":
			title = "Lanzagran."
		&"rope":
			title = "Cuerda"
		&"longsword":
			title = "Espada"
		&"riot_shield":
			title = "Antidist."
		&"pistol_ammo":
			title = "Munición"
	if entry.detail.begins_with("×"):
		title += " " + entry.detail
	return title


func _draw_center(font: Font) -> void:
	var index := hovered
	if index < 0:
		for i in entries.size():
			if entries[i].chosen:
				index = i
				break
	if index < 0:
		_text(font, Vector2(0, 6), PAGE_NAMES[page], 15, ACCENT, 200.0)
		return
	var entry: Dictionary = entries[index]
	_text(font, Vector2(0, -22), entry.name, 19, Color.WHITE, 222.0)
	if entry.detail:
		_text(font, Vector2(0, 4), entry.detail, 14, MUTED, 222.0)
	if Catalog.has(entry.id):
		_text(font, Vector2(0, 26), "%.1f kg" % Catalog.weight(entry.id), 13, MUTED, 222.0)
	if entry.reason:
		_view.draw_multiline_string(font, Vector2(-95, 50), entry.reason, HORIZONTAL_ALIGNMENT_CENTER, 190.0, 13, 3, WARNING)
	elif entry.chosen:
		_text(font, Vector2(0, 52), "En la mano", 13, ACCENT, 200.0)


func _draw_pages(font: Font) -> void:
	var list := pages()
	var width := 190.0
	var left := -width * list.size() * 0.5
	for i in list.size():
		var active: bool = list[i] == page
		var rect := Rect2(left + width * i + 3.0, -OUTER - 52.0, width - 6.0, 30.0)
		_view.draw_rect(rect, Color(INK, 0.95 if active else 0.6))
		if active:
			_view.draw_rect(Rect2(rect.position + Vector2(0, rect.size.y - 3.0), Vector2(rect.size.x, 3.0)), ACCENT)
		_text(font, rect.get_center() + Vector2(0, 5), PAGE_NAMES[list[i]], 14, ACCENT if active else MUTED, rect.size.x)


## Texto centrado en `at` (línea base), recortado a `width`.
func _text(font: Font, at: Vector2, text: String, font_size: int, color: Color, width: float) -> void:
	_view.draw_string(font, at - Vector2(width * 0.5, 0), text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)
