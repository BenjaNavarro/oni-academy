extends Control
## Ayuda contextual exclusiva del mapa de pruebas. No instala HUD en Player.

const ItemCatalog = preload("res://scripts/inventory/item_catalog.gd")
const ItemPickup = preload("res://scripts/inventory/item_pickup.gd")

@onready var player = $"../../Player"


var _last_slot: StringName = &"unarmed"
var _hint_left := 0.0


func _process(delta: float) -> void:
	if _last_slot != player._weapons.equipped:
		_last_slot = player._weapons.equipped
		_hint_left = 4.0
	# La lista de controles solo con las manos libres y sin el menú de inventario.
	$"../Controls".visible = _last_slot == &"unarmed" and not player.inventory_open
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
				var center := size * 0.5
				draw_circle(center, 3.5, ink, true, -1.0, true)
				draw_circle(center, 2.0, Color.WHITE, true, -1.0, true)
			if weapons.reload_left > 0.0:
				label = "Recargando…"
			elif weapons.ammo[weapons.equipped] == 0:
				label = "Sin munición    ·    R   Recargar"
			elif weapons.pose.aim > 0.0 or _hint_left == 0.0:
				return
			else:
				label = "Clic izq.   Disparar    ·    Clic der.   Apuntar    ·    R   Recargar    ·    G   Lanzar    ·    Q   Cambiar mano    ·    0   Guardar"
		elif _hint_left == 0.0:
			return
		else:
			label = "Clic izq.   Golpear    ·    Clic der.   Guardia    ·    Q   Cambiar mano    ·    G   Lanzar    ·    0   Guardar"
	elif is_instance_valid(carry.held):
		var center := size * 0.5
		var radius := 7.0
		draw_arc(center, radius, 0, TAU, 40, Color(ink, 0.7), 3.8, true)
		draw_arc(center, radius, 0, TAU, 40, Color.WHITE, 1.6, true)
		if carry.charge > 0.0:
			draw_arc(center, radius + 4.0, -PI / 2, -PI / 2 + TAU * carry.charge, 48, accent, 3.0, true)
		var key := "G o clic izquierdo" if carry.held.is_in_group(&"throwable_ball") else "G"
		label = "F   Soltar      ·      %s   Lanzar      ·      Mantén para cargar" % key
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
	else:
		return
	_draw_label(label, font, ink, accent)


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
const WEAPON_NAMES := {&"unarmed": "Mano libre", &"pistol": "Pistola", &"rifle": "Rifle", &"baton": "Vara corta", &"staff": "Vara larga"}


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
	if OffHand.two_handed(main):
		main_text += " (dos manos)"
	elif main in weapons.GUNS:
		main_text += "  %d/%d" % [weapons.ammo[main], weapons.GUNS[main].capacity]
	var off_text: String = OffHand.NAMES.get(hand.item, str(hand.item))
	if OffHand.two_handed(main):
		off_text = "—"
	elif hand.item == &"pistol":
		off_text += "  %d/%d" % [hand.ammo, OffHand.GUN.capacity]
		if hand.reload_left > 0.0:
			off_text += "  recargando"
	elif hand.item in [&"medkit", &"bandage"]:
		off_text += "  ×%d" % player.inventory.count(hand.item)
	elif hand.item == OffHand.FORCE_PUSH and hand.cooldown > 0.0:
		off_text += "  %.1f s" % hand.cooldown
	var lines := ["Mano secundaria  ·  %s" % off_text, "Mano principal  ·  %s" % main_text, "Rueda ↑ secundaria  ·  ↓ principal  ·  F usar"]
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
