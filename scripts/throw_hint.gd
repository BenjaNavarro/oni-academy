extends Control
## Ayuda contextual exclusiva del mapa de pruebas. No instala HUD en Player.

const ItemCatalog = preload("res://scripts/inventory/item_catalog.gd")
const ItemPickup = preload("res://scripts/inventory/item_pickup.gd")
const PushAction = preload("res://scripts/player/push_action.gd")
const Abilities = preload("res://scripts/player/abilities/ability_catalog.gd")
const SwingHook = preload("res://scripts/player/swing_hook.gd")
const Ladder = preload("res://scripts/obstacles/hand_ladder.gd")

## Muestra la lista de controles (el nodo Controls) con las manos libres.
@export var show_controls := true
## Recuerda cómo se usa el arma al sacarla.
@export var show_weapon_tips := true

@onready var player = $"../../Player"
@onready var ladder := get_node_or_null("../../Map/HandLadder") as Ladder


var _last_slot: StringName = &"unarmed"
var _hint_left := 0.0


func _process(delta: float) -> void:
	if _last_slot != player._weapons.equipped:
		_last_slot = player._weapons.equipped
		_hint_left = 4.0
	# La lista de controles solo con las manos libres y sin el menú de inventario.
	$"../Controls".visible = show_controls and _last_slot == &"unarmed" and not player.inventory_open
	_hint_left = maxf(0.0, _hint_left - delta)
	queue_redraw()


func _draw() -> void:
	if not player.movement_input.uses_device_input or player.inventory_open:
		return
	_draw_hands()
	var carry = player._carry
	var font := ThemeDB.fallback_font
	var ink := Color("102136")
	var accent := Color("7ff3de")
	var label := ""
	var weapons = player._weapons
	if player.is_on_ladder:
		_draw_label("W/S   Subir y bajar   ·   Shift + W   Subir rápido   ·   Shift + S   Deslizarse   ·   E   Soltarse", font, ink, accent)
		return
	if player.is_swinging:
		_draw_label("Mantén F   Subir   ·   C   Bajar   ·   Espacio   Soltarse", font, ink, accent)
		return
	if player._hook.latched:
		_draw_label("Mantén F   Subir   ·   C   Soltar el gancho", font, ink, accent)
		return
	if player._hook.missed:
		_draw_label("Falló: recogiendo la cuerda", font, ink, accent)
		return
	if player.abilities.dash.charging:
		var dash = player.abilities.dash
		_draw_charge_aim(font, ink, accent, dash.charge, ["Impulso %d %%" % roundi(dash.charge * 100.0),
			"Distancia %d m" % roundi(dash.reach(player.abilities.values(Abilities.SUPER_DASH), dash.charge))], "Suelta F   Salir hacia la mira")
		return
	if player._hook.aiming:
		_draw_hook_aim(font, ink, accent)
		return
	if player._ogre_grab and player._ogre_grab.holding:
		var grab = player._ogre_grab
		if grab.charge > 0.0:
			_draw_charge_aim(font, ink, accent, grab.charge, ["Fuerza %d %%" % roundi(grab.charge * 100.0)], "Suelta   Lanzar hacia la mira")
		else:
			_draw_label("Clic izq.   Mantén para cargar y suelta para lanzar    ·    Clic der.   Soltar", font, ink, accent)
		return
	if is_instance_valid(ladder) and player.can_grab_ladder():
		var entry := ladder.entry_for(player)
		if entry != Ladder.Entry.NONE:
			label = "E   Bajar por la escalera" if entry == Ladder.Entry.PLATFORM else "E   Agarrarse a la escalera"
			_draw_label(label, font, ink, accent)
			return
	if telekinesis_sight():
		_draw_sight(ink)
	if player._tk.held:
		_draw_label("F   Soltar      ·      G o clic izquierdo   Lanzar hacia la mira", font, ink, accent)
		return
	if player._off_hand.item == OffHand.TELEKINESIS and not is_instance_valid(carry.held) and draw_lift_mark(self, player, ink, accent):
		_draw_label("F   Telequinesis", font, ink, accent)
		return
	if player._push.grabbing:
		_draw_label("F   Soltar asa      ·      S   Tirar      ·      W   Empujar      ·      A / D   Girar", font, ink, accent)
		return
	if weapons.equipped != &"unarmed":
		if not weapons.pose.gripping():
			return
		if weapons.throw_charge >= 0.0:
			var middle := size * 0.5
			draw_arc(middle, 7.0, 0, TAU, 40, Color(ink, 0.7), 3.8, true)
			draw_arc(middle, 7.0, 0, TAU, 40, Color.WHITE, 1.6, true)
			draw_arc(middle, 11.0, -PI / 2, -PI / 2 + TAU * weapons.throw_charge, 48, accent, 3.0, true)
			_draw_label("Suelta G para lanzar el arma", font, ink, accent)
			return
		if weapons.equipped in weapons.GUNS:
			if not player.orbit_camera_active:
				_draw_sight(ink)
			if weapons.reload_left > 0.0:
				label = "Recargando…"
			elif weapons.ammo[weapons.equipped] == 0:
				label = "Sin munición    ·    R   Recargar" if weapons.can_reload(weapons.equipped) else "Sin %s" % Items.display_name(Guns.ammo_of(weapons.equipped)).to_lower()
			elif weapons.pose.aim > 0.0 or _hint_left == 0.0 or not show_weapon_tips:
				return
			elif Guns.charge_time(weapons.equipped) > 0.0:
				label = "Clic izq.   Mantén para cargar y suelta para disparar    ·    Clic der.   Apuntar    ·    R   Recargar    ·    G   Lanzar"
			else:
				label = "Clic izq.   Disparar    ·    Clic der.   Apuntar    ·    R   Recargar    ·    G   Lanzar    ·    Q   Cambiar hombro    ·    0   Guardar"
		elif _hint_left == 0.0 or not show_weapon_tips:
			return
		else:
			label = "Clic izq.   Golpear    ·    Clic der.   Guardia    ·    Q   Cambiar hombro    ·    G   Lanzar    ·    0   Guardar"
	elif is_instance_valid(carry.held):
		var center := size * 0.5
		var radius := 7.0
		draw_arc(center, radius, 0, TAU, 40, Color(ink, 0.7), 3.8, true)
		draw_arc(center, radius, 0, TAU, 40, Color.WHITE, 1.6, true)
		if carry.charge > 0.0:
			draw_arc(center, radius + 4.0, -PI / 2, -PI / 2 + TAU * carry.charge, 48, accent, 3.0, true)
		if not carry.holding_ball():
			label = "F   Soltar      ·      G   Lanzar      ·      Mantén para cargar"
		elif carry.aiming:
			draw_circle(center, 2.0, accent, true, -1.0, true)
			label = "Clic izq.   Mantén para cargar y suelta (toque: amagar)"
		else:
			label = "Clic izq.   Lanzar (toque: amagar)    ·    Clic der.   Apuntar    ·    F   Soltar"
	elif is_instance_valid(carry.candidate):
		var target: Vector3 = carry.candidate.global_position
		var camera: Camera3D = player.player_camera
		if camera.is_position_behind(target):
			return
		var pos := camera.unproject_position(target)
		draw_circle(pos, 9, ink, true, -1.0, true)
		draw_circle(pos, 6, accent, false, 2.4, true)
		if carry.candidate is ItemPickup and player.inventory.count(carry.candidate.item_id) < ItemCatalog.stack_limit(carry.candidate.item_id):
			label = "F   Guardar %s" % carry.candidate.display_name()
		else:
			label = "F   Recoger balón" if carry.candidate.is_in_group(&"throwable_ball") else "F   Recoger objeto"
	elif player._off_hand.hand_free and player.is_on_floor() and not player.is_pushing:
		var handle := PushAction.find_handle(player)
		if handle.is_empty():
			return
		var target: Vector3 = handle["body"].to_global(handle["handle"]["point"])
		var camera: Camera3D = player.player_camera
		if camera.is_position_behind(target):
			return
		var pos := camera.unproject_position(target)
		draw_circle(pos, 9, ink, true, -1.0, true)
		draw_circle(pos, 6, accent, false, 2.4, true)
		label = "F   Agarrar asa"
	else:
		return
	_draw_label(label, font, ink, accent)


## Con la telequinesis elegida se apunta siempre desde el centro, con o sin arma.
## Llevando algo en brazos, el centro lo ocupa el círculo de lanzamiento.
func telekinesis_sight() -> bool:
	return player._off_hand.item == OffHand.TELEKINESIS and not is_instance_valid(player._carry.held)


func _draw_sight(ink: Color) -> void:
	var center := size * 0.5
	draw_circle(center, 3.5, ink, true, -1.0, true)
	draw_circle(center, 2.0, Color.WHITE, true, -1.0, true)
	draw_charge(self, player._weapons, center)


## Alrededor de la mira, lo cargado que está el arco o el riel. En blanco todavía no saldría.
static func draw_charge(on: Control, weapons: RefCounted, at: Vector2) -> void:
	if weapons.bend <= 0.0:
		return
	var color := Color(1, 1, 1, 0.8)
	if weapons.bend >= 1.0:
		color = Color("f2b04a")
	elif weapons.bend >= weapons.least_charge():
		color = Color("7ff3de")
	on.draw_arc(at, 18.0, 0.0, TAU, 48, Color(0.06, 0.13, 0.21, 0.6), 5.0, true)
	on.draw_arc(at, 18.0, -PI / 2.0, -PI / 2.0 + TAU * weapons.bend, 48, color, 3.0, true)


## Mira y medidor de fuerza del gancho. No señala ningún blanco: solo cuánto se ha
## cargado y a qué altura llegaría con esa inclinación.
func _draw_hook_aim(font: Font, ink: Color, accent: Color) -> void:
	var charge: float = player._hook.charge
	_draw_charge_aim(font, ink, accent, charge, ["Fuerza %d %%" % roundi(charge * 100.0),
		"Altura %d m" % roundi(SwingHook.reach_height(player, player.player_camera, charge))], "Suelta F   Lanzar   ·   Clic der.   Cancelar")


## Cruz en el centro y, debajo, el medidor de lo que se está cargando con uno o dos textos.
func _draw_charge_aim(font: Font, ink: Color, accent: Color, charge: float, texts: Array, label: String) -> void:
	var center := size * 0.5
	for i in 4:
		var way := Vector2.RIGHT.rotated(TAU * i / 4.0)
		draw_line(center + way * 7.0, center + way * 16.0, ink, 5.0, true)
		draw_line(center + way * 7.0, center + way * 16.0, Color.WHITE, 2.0, true)
	draw_circle(center, 3.5, ink, true, -1.0, true)
	draw_circle(center, 2.0, Color.WHITE, true, -1.0, true)
	var bar := Rect2(center + Vector2(-90, 44), Vector2(180, 12))
	draw_rect(bar.grow(3.0), Color(ink, 0.88))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * charge, bar.size.y)), accent.lerp(Color("f29436"), smoothstep(0.5, 1.0, charge)))
	for i in range(1, 4):
		var x := bar.position.x + bar.size.x * i / 4.0
		draw_line(Vector2(x, bar.position.y), Vector2(x, bar.end.y), Color(1, 1, 1, 0.55), 1.0)
	for i in texts.size():
		var at := bar.position + Vector2(0, 32)
		var align := HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		draw_string_outline(font, at, texts[i], align, bar.size.x, 14, 5, ink)
		draw_string(font, at, texts[i], align, bar.size.x, 14, Color.WHITE)
	_draw_label(label, font, ink, accent)


## Marca en `on` lo que levantaría la telequinesis de `who`. Devuelve false si no hay nada.
static func draw_lift_mark(on: Control, who: CharacterBody3D, ink: Color, accent: Color) -> bool:
	if not who._off_hand_usable() or who._off_hand.cooldown > 0.0:
		return false
	var camera: Camera3D = who.player_camera
	var target: PhysicsBody3D = who.Telekinesis.find(who, camera)
	if target == null:
		return false
	var point: Vector3 = who.Telekinesis.mark_point(target)
	if camera.is_position_behind(point):
		return false
	var pos := camera.unproject_position(point)
	on.draw_circle(pos, 11, ink, false, 3.0, true)
	on.draw_circle(pos, 9, accent, false, 2.0, true)
	on.draw_circle(on.size * 0.5, 2.5, accent, true, -1.0, true)
	return true


func _draw_label(label: String, font: Font, ink: Color, accent: Color) -> void:
	var font_size := 16 if size.x > 790 else 12
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var left := (size.x - width) * 0.5
	var y := size.y - 48.0
	var panel := Rect2(left - 15, y - 23, width + 30, 34)
	draw_rect(panel, Color(ink, 0.88))
	draw_rect(Rect2(panel.position, Vector2(3, 34)), accent)
	draw_string(font, Vector2(left, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)


const OffHand = preload("res://scripts/player/off_hand.gd")
const Guns = preload("res://scripts/player/weapons/gun_catalog.gd")
const Items = preload("res://scripts/inventory/item_catalog.gd")
const WEAPON_NAMES := {&"unarmed": "Mano libre", &"pistol": "Pistola", &"rifle": "Rifle", &"baton": "Maza", &"staff": "Montante",
	&"knife": "Daga", &"katana": "Katana", &"hammer": "Alabarda",
	&"shotgun": "Escopeta", &"smg": "Subfusil", &"launcher": "Lanzagranadas", &"rail": "Riel",
	&"redeemer": "Redentor", &"minigun": "Minigun", &"carbine": "Carabina", &"lever": "C. de palanca",
	&"crossbow": "Ballesta", &"longbow": "Arco", &"quarterstaff": "Bastón",
	&"longsword": "Espada a dos manos", &"luma": "Luma", &"cleaver": "Cuchilla", &"vibro": "Vibrokatana"}


## Qué lleva cada mano, abajo a la derecha. La rueda cambia la secundaria (arriba) o la principal (abajo).
func _draw_hands() -> void:
	var font := ThemeDB.fallback_font
	var font_size := 14 if size.x > 790 else 11
	var ink := Color("102136")
	var accent := Color("7ff3de")
	var weapons = player._weapons
	var hand = player._off_hand
	var main: StringName = player._main_hand()
	var main_text: String = WEAPON_NAMES.get(main, str(main))
	if main in weapons.GUNS:
		main_text += "  " + weapons.count_text(main).replace(" ", "")
	if OffHand.two_handed(main):
		main_text += " (dos manos)"
	var off_text := OffHand.display_name(hand.item)
	if OffHand.two_handed(main) and hand.item == OffHand.FREE:
		off_text = "—"
	elif hand.item == &"pistol":
		var left: int = weapons.stock(&"pistol")
		off_text += "  %d/%s" % [hand.ammo, "∞" if left < 0 else str(left)]
		if hand.reload_left > 0.0:
			off_text += "  recargando"
	elif hand.item in [&"medkit", &"bandage", &"grenade"]:
		off_text += "  ×%d" % player.inventory.count(hand.item)
	elif hand.item == OffHand.TELEKINESIS and player._tk.held:
		off_text += "  · sosteniendo"
	var keys := "Rueda ↑ secundaria  ·  ↓ principal  ·  F usar"
	if OffHand.is_blade(hand.item):
		keys = "Clic golpea con la principal  ·  F con la otra  ·  Rueda ↑↓"
	elif hand.item == &"pistol" and main == &"pistol":
		keys = "Clic dispara la que esté lista  ·  F la otra  ·  R recarga las dos"
	elif OffHand.is_shield(hand.item):
		keys = "Clic derecho bloquear  ·  F golpear  ·  Rueda ↑↓"
	elif hand.item == OffHand.ROPE:
		keys = "Mantén F cargar  ·  Suéltala lanzar  ·  Rueda ↑↓"
	var lines := ["Mano secundaria  ·  %s" % off_text, "Mano principal  ·  %s" % main_text, keys]
	var width := 0.0
	for line in lines:
		width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	var line_height := font_size + 8.0
	var panel := Rect2(size.x - width - 46.0, size.y - 24.0 - line_height * lines.size() - 12.0, width + 30.0, line_height * lines.size() + 12.0)
	draw_rect(panel, Color(ink, 0.82))
	draw_rect(Rect2(panel.position, Vector2(3, panel.size.y)), accent)
	for i in lines.size():
		var color := Color.WHITE if i < 2 else Color(1, 1, 1, 0.6)
		draw_string(font, panel.position + Vector2(15, 6 + line_height * (i + 1) - 6), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	# Progreso del consumible en uso.
	var progress: float = hand.use_progress()
	if progress > 0.0:
		var center := size * 0.5 + Vector2(0, 40)
		draw_arc(center, 12.0, 0, TAU, 40, Color(ink, 0.7), 4.0, true)
		draw_arc(center, 12.0, -PI / 2, -PI / 2 + TAU * progress, 48, accent, 3.0, true)
