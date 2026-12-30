extends "res://scripts/bots/bot_hud.gd"
## HUD de la arena de armas, sobre el marcador: mira, vida y blindaje, armas con su
## munición, lo último que recogiste y el final de la partida.

const Guns = preload("res://scripts/player/weapons/gun_catalog.gd")
const Hint = preload("res://scripts/throw_hint.gd")
const Armor = preload("res://scripts/player/armor/armor_catalog.gd")
const ARMOR := Color("9fc0ff")
const KEYS := {&"pistol": "1", &"rifle": "2", &"shotgun": "5", &"smg": "6", &"launcher": "7", &"rail": "8",
	&"carbine": "2", &"lever": "2", &"crossbow": "8", &"longbow": "8"}
const NAMES := {&"pistol": "Pistola", &"rifle": "Rifle", &"shotgun": "Escopeta", &"smg": "Subfusil",
	&"launcher": "Lanzagranadas", &"rail": "Riel",
	&"carbine": "Carabina", &"lever": "C. de palanca", &"crossbow": "Ballesta", &"longbow": "Arco"}

var _hit_left := 0.0


func _ready() -> void:
	super()
	arena.ready.connect(func() -> void:
		player._weapons.shot_landed.connect(func(target: Node3D) -> void:
			if target == player:
				return
			_hit_left = 0.14
			if target.get(&"last_headshot"):
				_message = "¡A la cabeza!"
				_message_color = Color("ff6b5e")
				_message_left = 0.8))


func _physics_process(delta: float) -> void:
	_hit_left -= delta
	super(delta)


func _draw() -> void:
	if player.inventory_open:
		return
	super()
	var font := ThemeDB.fallback_font
	var middle := size * 0.5
	if player.vitality.is_conscious():
		_draw_crosshair(middle)
		_draw_vitals(font)
		if player._off_hand.item == Hint.OffHand.TELEKINESIS and player._tk.held == null:
			Hint.draw_lift_mark(self, player, INK, ACCENT)


func _has_sight() -> bool:
	return true


func _draw_crosshair(at: Vector2) -> void:
	var color := Color("ff6b5e") if _hit_left > 0.0 else Color(1, 1, 1, 0.9)
	draw_circle(at, 1.6, color)
	for way in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(at + way * 6.0, at + way * 12.0, Color(INK, 0.8), 4.0)
		draw_line(at + way * 6.0, at + way * 12.0, color, 2.0)
	Hint.draw_charge(self, player._weapons, at)


## Abajo al centro: vida y blindaje en grande.
func _draw_vitals(font: Font) -> void:
	var panel := Rect2(size.x * 0.5 - 110, size.y - 78, 220, 62)
	draw_rect(panel, Color(INK, 0.85))
	var health := ceili(player.vitality.available())
	var blocks := [["Vida", health, HEALTH], ["Blindaje", ceili(player.body_armor.total()), ARMOR]]
	for i in 2:
		var x := panel.position.x + i * 110.0
		draw_string(font, Vector2(x, panel.position.y + 34), str(blocks[i][1]), HORIZONTAL_ALIGNMENT_CENTER, 110, 30, blocks[i][2])
		draw_string(font, Vector2(x, panel.position.y + 53), blocks[i][0], HORIZONTAL_ALIGNMENT_CENTER, 110, 12, Color(1, 1, 1, 0.65))


## Lo que le queda a la pieza de cada zona, de la cabeza a las piernas; en gris, la que falta.
func _draw_pieces(font: Font, at: Vector2, width: float) -> void:
	for slot: int in Armor.SLOT_NAMES:
		var piece: Dictionary = player.body_armor.piece(slot)
		var label: String = Armor.SLOT_NAMES[slot]
		draw_string(font, at + Vector2(0, 10), label, HORIZONTAL_ALIGNMENT_LEFT, width, 11, Color(1, 1, 1, 0.8 if piece else 0.35))
		draw_rect(Rect2(at + Vector2(0, 13), Vector2(width - 6.0, 3)), Color(1, 1, 1, 0.18))
		if piece:
			draw_rect(Rect2(at + Vector2(0, 13), Vector2((width - 6.0) * minf(1.0, piece.points / float(piece.full)), 3)), Armor.PIECES[piece.id].color)
		at.x += width


## Abajo a la derecha: lo que llevas, con la munición.
func _draw_weapons(font: Font) -> void:
	var weapons = player._weapons
	var owned: Array = KEYS.keys().filter(func(id: StringName) -> bool: return player.inventory.has(id))
	var y := size.y - 16.0 - owned.size() * 26.0
	var grenades: int = player.inventory.count(&"grenade")
	var lifting: bool = player._off_hand.item == Hint.OffHand.TELEKINESIS
	if lifting or player.abilities.selected != &"":
		var above := 1 + int(grenades > 0) + int(Hint.OffHand.Shields.carried(player.inventory) != &"")
		var power := Rect2(size.x - 236, y - above * 28, 220, 24)
		draw_rect(power, Color(INK, 0.9))
		draw_rect(Rect2(power.position, Vector2(3, power.size.y)), ACCENT)
		draw_string(font, power.position + Vector2(10, 17), "F", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ACCENT)
		draw_string(font, power.position + Vector2(28, 17), Hint.OffHand.display_name(player._off_hand.item), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
		draw_string(font, power.position + Vector2(120, 17), "clic lanza" if player._tk.held else ("levanta" if lifting else "lanza"),
			HORIZONTAL_ALIGNMENT_RIGHT, 90, 13, Color(1, 1, 1, 0.65))
	if Hint.OffHand.Shields.carried(player.inventory) != &"":
		var line := Rect2(size.x - 236, y - (56 if grenades > 0 else 28), 220, 24)
		var raised: bool = player.has_shield()
		draw_rect(line, Color(INK, 0.9 if raised else 0.65))
		if raised:
			draw_rect(Rect2(line.position, Vector2(3, line.size.y)), ACCENT)
		draw_string(font, line.position + Vector2(10, 17), "↑", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ACCENT)
		draw_string(font, line.position + Vector2(28, 17), Hint.Items.display_name(Hint.OffHand.Shields.carried(player.inventory)).replace("antidisturbios", "antidist."), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
		draw_string(font, line.position + Vector2(120, 17), "en la mano" if raised else "a la espalda",
			HORIZONTAL_ALIGNMENT_RIGHT, 90, 13, Color(1, 1, 1, 0.65))
	if grenades > 0:
		var bar := Rect2(size.x - 236, y - 28, 220, 24)
		var ready: bool = player._off_hand.item == &"grenade"
		draw_rect(bar, Color(INK, 0.9 if ready else 0.65))
		if ready:
			draw_rect(Rect2(bar.position, Vector2(3, bar.size.y)), ACCENT)
		draw_string(font, bar.position + Vector2(10, 17), "F" if ready else "↑", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ACCENT)
		draw_string(font, bar.position + Vector2(28, 17), "Granadas", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
		draw_string(font, bar.position + Vector2(120, 17), str(grenades), HORIZONTAL_ALIGNMENT_RIGHT, 90, 14, Color.WHITE)
	for id in owned:
		var held: bool = player.chosen_weapon() == id
		var row := Rect2(size.x - 236, y, 220, 24)
		draw_rect(row, Color(INK, 0.9 if held else 0.65))
		if held:
			draw_rect(Rect2(row.position, Vector2(3, row.size.y)), ACCENT)
		var ink := Color.WHITE if held else Color(1, 1, 1, 0.65)
		draw_string(font, row.position + Vector2(10, 17), KEYS[id], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ACCENT)
		draw_string(font, row.position + Vector2(28, 17), NAMES[id], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink)
		var ammo := str(weapons.ammo[id])
		if id == &"pistol":
			ammo = "recargando" if held and weapons.reload_left > 0.0 else "%d / ∞" % weapons.ammo[id]
		draw_string(font, row.position + Vector2(120, 17), ammo, HORIZONTAL_ALIGNMENT_RIGHT, 90, 14, ink)
		y += 26.0
