extends Control
## Marcador del mapa con bots: la clasificación, tu estado y una barra sobre cada bot
## que tienes a la vista.

const Brain = preload("res://scripts/bots/bot_brain.gd")
const INK := Color("102136")
const ACCENT := Color("7ff3de")
const HEALTH := Color("f0605f")
const POSTURE := Color("f3c95f")
const STAMINA := Color("7ff3de")
const TAG_RANGE := 26.0

@onready var arena = $"../.."
@onready var player = $"../../Player"

## Cuerpo -> opacidad de su etiqueta; aparece y se apaga suavemente.
var _tags := {}


func _physics_process(delta: float) -> void:
	var camera: Camera3D = player.player_camera
	var eyes := camera.global_position
	for brain: Brain in arena.brains:
		var body := brain.body
		var chest := body.global_position + Vector3.UP * 1.4
		var visible_now: bool = body.vitality.is_conscious() and eyes.distance_to(chest) < TAG_RANGE \
			and not camera.is_position_behind(chest) and arena.clear_view(eyes, chest)
		_tags[body] = move_toward(_tags.get(body, 0.0), 1.0 if visible_now else 0.0, delta * 5.0)
	queue_redraw()


func _draw() -> void:
	if player.inventory_open:
		return
	var font := ThemeDB.fallback_font
	for brain: Brain in arena.brains:
		_draw_tag(brain, font)
	_draw_score(font)
	_draw_status(font)
	if arena.player_wait > 0.0:
		_draw_centered("FUERA DE COMBATE", size.y * 0.42, 34, font)
		_draw_centered("Vuelves en %d" % ceili(arena.player_wait), size.y * 0.42 + 34.0, 20, font)


## Arriba a la izquierda, del primero al último. Se apaga quien está en el suelo.
func _draw_score(font: Font) -> void:
	var order: Array[CharacterBody3D] = arena.ranking()
	var panel := Rect2(16, 14, 262, 34 + order.size() * 20)
	draw_rect(panel, Color(INK, 0.82))
	draw_rect(Rect2(panel.position, Vector2(3, panel.size.y)), ACCENT)
	var knockouts_at := panel.position.x + 128
	var falls_at := panel.position.x + 196
	var y := panel.position.y + 19
	draw_string(font, Vector2(knockouts_at, y), "Derribos", HORIZONTAL_ALIGNMENT_CENTER, 62, 12, Color(1, 1, 1, 0.65))
	draw_string(font, Vector2(falls_at, y), "Caídas", HORIZONTAL_ALIGNMENT_CENTER, 58, 12, Color(1, 1, 1, 0.65))
	for body in order:
		y += 20
		var brain: Brain = arena.brain_of(body)
		var alpha := 1.0 if body.vitality.is_conscious() else 0.4
		var ink := Color(ACCENT if brain == null else Color.WHITE, alpha)
		if brain:
			draw_rect(Rect2(panel.position.x + 15, y - 11, 12, 12), Color(1, 1, 1, 0.35 * alpha))
			draw_rect(Rect2(panel.position.x + 16, y - 10, 10, 10), Color(brain.color, alpha))
		draw_string(font, Vector2(panel.position.x + 36, y), brain.label if brain else "Tú", HORIZONTAL_ALIGNMENT_LEFT, 92, 14, ink)
		draw_string(font, Vector2(knockouts_at, y), str(arena.knockouts[body]), HORIZONTAL_ALIGNMENT_CENTER, 62, 14, ink)
		draw_string(font, Vector2(falls_at, y), str(arena.falls[body]), HORIZONTAL_ALIGNMENT_CENTER, 58, 14, ink)


## Encima de la barra de carga, abajo a la izquierda.
func _draw_status(font: Font) -> void:
	var rows := [
		["Vitalidad", player.vitality.available() / player.vitality.max_vitality, HEALTH],
		["Postura", player.posture.ratio(), POSTURE],
		["Estamina", player.stamina / maxf(player.max_stamina, 1.0), STAMINA],
	]
	var panel := Rect2(16, size.y - 180, 330, 78)
	draw_rect(panel, Color(INK, 0.82))
	draw_rect(Rect2(panel.position, Vector2(3, panel.size.y)), ACCENT)
	for i in rows.size():
		var y := panel.position.y + 21 + i * 22
		draw_string(font, Vector2(panel.position.x + 15, y), rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
		_draw_bar(Rect2(panel.position.x + 95, y - 10, 220, 10), rows[i][1], rows[i][2], 1.0)


func _draw_tag(brain: Brain, font: Font) -> void:
	var alpha: float = _tags.get(brain.body, 0.0)
	var camera: Camera3D = player.player_camera
	var head := brain.body.global_position + Vector3.UP * 2.15
	if alpha <= 0.0 or camera.is_position_behind(head):
		return
	var at := camera.unproject_position(head)
	var width := clampf(420.0 / maxf(camera.global_position.distance_to(head), 1.0), 34.0, 84.0)
	var vitality = brain.body.vitality
	_draw_bar(Rect2(at.x - width * 0.5, at.y - 5, width, 5), vitality.available() / vitality.max_vitality, HEALTH, alpha)
	_draw_bar(Rect2(at.x - width * 0.5, at.y + 1, width, 3), brain.body.posture.ratio(), POSTURE, alpha)
	var text := brain.label
	var color := Color.WHITE
	if brain.state == Brain.State.FIGHT and brain.target == player:
		text = "!  " + text
		color = Color("ffb1a6")
	elif brain.state == Brain.State.SEARCH:
		text = "?  " + text
		color = Color("ffe3a1")
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var origin := Vector2(at.x - text_width * 0.5, at.y - 10)
	draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 5, Color(INK, alpha * 0.9))
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(color, alpha))


func _draw_bar(rect: Rect2, ratio: float, color: Color, alpha: float) -> void:
	draw_rect(rect.grow(1.0), Color(INK, 0.75 * alpha))
	draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(ratio, 0.0, 1.0), rect.size.y)), Color(color, alpha))


func _draw_centered(text: String, y: float, font_size: int, font: Font) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var origin := Vector2((size.x - width) * 0.5, y)
	draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 10, Color(INK, 0.9))
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
