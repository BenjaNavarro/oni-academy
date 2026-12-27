extends "res://scripts/shooter/shooter_hud.gd"
## HUD de la arena configurable: el de las otras arenas, con las armas de las dos clases,
## el peso de cada una si cuenta y lo que F recogería del suelo.

const LoadPanel = preload("res://scripts/inventory_panel.gd")
const ALL_KEYS := {&"pistol": "1", &"rifle": "2", &"baton": "3", &"staff": "4", &"knife": "5", &"shotgun": "5",
	&"katana": "6", &"smg": "6", &"hammer": "7", &"launcher": "7", &"rail": "8", &"shield": "↑", &"grenade": "↑", &"medkit": "↑"}
const ROW := Vector2(200, 24)


func _draw() -> void:
	super()
	if not player.inventory_open and is_instance_valid(arena.offer) and player.vitality.is_conscious():
		_draw_offer(ThemeDB.fallback_font)


func _has_sight() -> bool:
	return player._weapons.equipped in player._weapons.GUNS or player._off_hand.item == Hint.OffHand.TELEKINESIS


## La cruz es de quien dispara; a golpes no hace falta apuntar a un punto.
func _draw_crosshair(at: Vector2) -> void:
	if player._weapons.equipped in player._weapons.GUNS:
		super(at)


## La vida ya está en tu estado: aquí solo el blindaje, si llevas.
func _draw_vitals(font: Font) -> void:
	if player.armor <= 0.0:
		return
	var row := Rect2(16, size.y - STATUS_BOTTOM - 34 - 30, 330, 26)
	draw_rect(row, Color(INK, 0.82))
	draw_rect(Rect2(row.position, Vector2(3, row.size.y)), ARMOR)
	draw_string(font, row.position + Vector2(15, 18), "Blindaje", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	draw_string(font, row.position + Vector2(120, 18), "%d  ·  detiene el %d %%" % [ceili(player.armor), roundi(player.armor_absorb * 100.0)],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ARMOR)


## Sobre el panel de las manos: todo lo que llevas, con su tecla y su munición o su peso.
func _draw_weapons(font: Font) -> void:
	var owned: Array = ALL_KEYS.keys().filter(func(id: StringName) -> bool: return player.inventory.has(id))
	var y := size.y - WEAPONS_BOTTOM - owned.size() * 26.0
	for id: StringName in owned:
		var held: bool = player.chosen_weapon() == id or player._off_hand.item == id
		var row := Rect2(Vector2(size.x - 16 - ROW.x, y), ROW)
		var ink := Color.WHITE if held else Color(1, 1, 1, 0.65)
		draw_rect(row, Color(INK, 0.9 if held else 0.65))
		if held:
			draw_rect(Rect2(row.position, Vector2(3, row.size.y)), ACCENT)
		draw_string(font, row.position + Vector2(10, 17), ALL_KEYS[id], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ACCENT)
		draw_string(font, row.position + Vector2(28, 17), Items.display_name(id).trim_suffix(" semiautomático"), HORIZONTAL_ALIGNMENT_LEFT, 108, 14, ink)
		draw_string(font, row.position + Vector2(110, 17), _amount(id), HORIZONTAL_ALIGNMENT_RIGHT, 80, 13, ink)
		y += 26.0


func _amount(id: StringName) -> String:
	var weapons = player._weapons
	if weapons.magazines and weapons.equipped == id and weapons.reload_left > 0.0:
		return "recargando"
	if id == &"pistol":
		return "%d / ∞" % weapons.ammo[id]
	if weapons.magazines and id in weapons.GUNS:
		return "%d / %d" % [weapons.ammo[id], weapons.spare.get(id, 0)]
	if id in weapons.GUNS:
		return str(weapons.ammo[id])
	var many: int = player.inventory.count(id)
	if many > 1:
		return "×%d" % many
	return "%.1f kg" % Items.weight(id) if arena.realistic else ""


## Lo que hay a tus pies y lo que te costaría cargarlo.
func _draw_offer(font: Font) -> void:
	var pickup = arena.offer
	var after: float = pickup.load_after(player)
	var level := Items.load_level(after)
	var text := "F   Recoger %s" % String(pickup.data.name)
	var extra: float = pickup.extra_weight(player)
	if extra > 0.05:
		text += "  ·  %.1f kg" % extra
	if level != Items.load_level(player.load_ratio()):
		text += "  ·  carga %s" % Items.load_name(level).to_lower() if level != Items.Load.OVERLOADED else "  ·  te sobrecarga"
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var panel := Rect2((size.x - width) * 0.5 - 15, size.y - 124, width + 30, 34)
	draw_rect(panel, Color(INK, 0.88))
	draw_rect(Rect2(panel.position, Vector2(3, panel.size.y)), LoadPanel.LOAD_COLORS[level])
	draw_string(font, panel.position + Vector2(15, 23), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
