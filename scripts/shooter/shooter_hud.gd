extends "res://scripts/bots/bot_hud.gd"
## HUD de la arena de armas, sobre el marcador: mira, vida y blindaje, armas con su
## munición, lo último que recogiste y el final de la partida.

const Guns = preload("res://scripts/player/weapons/gun_catalog.gd")
const ARMOR := Color("9fc0ff")
const KEYS := {&"pistol": "1", &"rifle": "2", &"shotgun": "5", &"smg": "6", &"launcher": "7", &"rail": "8"}
const NAMES := {&"pistol": "Pistola", &"rifle": "Rifle", &"shotgun": "Escopeta", &"smg": "Subfusil",
	&"launcher": "Lanzacohetes", &"rail": "Riel"}
const MESSAGE_TIME := 2.0

var _message := ""
var _message_color := Color.WHITE
var _message_left := 0.0
var _hit_left := 0.0


func _ready() -> void:
	arena.picked_up.connect(func(text: String, color: Color) -> void:
		_message = text
		_message_color = color
		_message_left = MESSAGE_TIME)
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
	_message_left -= delta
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
		_draw_weapons(font)
	if _message_left > 0.0:
		_draw_message(_message, size.y * 0.64, 22, _message_color, font)
	if arena.winner:
		var brain = arena.brain_of(arena.winner)
		var text: String = "¡Ganaste!" if brain == null else "Ganó %s" % brain.label
		_draw_centered(text, size.y * 0.3, 44, font)
		_draw_centered("Nueva partida en %d" % ceili(arena.restart_left), size.y * 0.3 + 34.0, 20, font)


func _draw_crosshair(at: Vector2) -> void:
	var color := Color("ff6b5e") if _hit_left > 0.0 else Color(1, 1, 1, 0.9)
	draw_circle(at, 1.6, color)
	for way in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(at + way * 6.0, at + way * 12.0, Color(INK, 0.8), 4.0)
		draw_line(at + way * 6.0, at + way * 12.0, color, 2.0)


## Abajo al centro: vida y blindaje en grande.
func _draw_vitals(font: Font) -> void:
	var panel := Rect2(size.x * 0.5 - 110, size.y - 78, 220, 62)
	draw_rect(panel, Color(INK, 0.85))
	var health := ceili(player.vitality.available())
	var blocks := [["Vida", health, HEALTH], ["Blindaje", ceili(player.armor), ARMOR]]
	for i in 2:
		var x := panel.position.x + i * 110.0
		draw_string(font, Vector2(x, panel.position.y + 34), str(blocks[i][1]), HORIZONTAL_ALIGNMENT_CENTER, 110, 30, blocks[i][2])
		draw_string(font, Vector2(x, panel.position.y + 53), blocks[i][0], HORIZONTAL_ALIGNMENT_CENTER, 110, 12, Color(1, 1, 1, 0.65))


## Abajo a la derecha: lo que llevas, con la munición.
func _draw_weapons(font: Font) -> void:
	var weapons = player._weapons
	var owned: Array = KEYS.keys().filter(func(id: StringName) -> bool: return player.inventory.has(id))
	var y := size.y - 16.0 - owned.size() * 26.0
	var grenades: int = player.inventory.count(&"grenade")
	if player.inventory.has(&"shield"):
		var line := Rect2(size.x - 236, y - (56 if grenades > 0 else 28), 220, 24)
		var raised: bool = player.has_shield()
		draw_rect(line, Color(INK, 0.9 if raised else 0.65))
		if raised:
			draw_rect(Rect2(line.position, Vector2(3, line.size.y)), ACCENT)
		draw_string(font, line.position + Vector2(10, 17), "↑", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ACCENT)
		draw_string(font, line.position + Vector2(28, 17), "Escudo", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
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


func _draw_message(text: String, y: float, font_size: int, color: Color, font: Font) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var origin := Vector2((size.x - width) * 0.5, y)
	draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 8, Color(INK, 0.9))
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
