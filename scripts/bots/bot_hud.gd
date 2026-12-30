extends Control
## Marcador del mapa con bots: la clasificación y una barra sobre cada bot que tienes
## a la vista, lo último que recogiste, las armas que llevas y, si mejoras, tus puntos y la
## habilidad que lleves en la mano secundaria. Tu estado lo dibuja status_panel.gd.

const Brain = preload("res://scripts/bots/bot_brain.gd")
const StatusPanel = preload("res://scripts/status_panel.gd")
const INK := Color("102136")
const ACCENT := Color("7ff3de")
const HEALTH := StatusPanel.HEALTH
const POSTURE := StatusPanel.POSTURE
const BALANCE := StatusPanel.BALANCE
const EXPOSED := StatusPanel.EXPOSED
const Items = preload("res://scripts/inventory/item_catalog.gd")
const Controller = preload("res://scripts/player/abilities/ability_controller.gd")
const Abilities = Controller.Catalog
const DAZED := Color("d9b8ff")
## Etiquetas de los bandos cuando todos van contra el ogro.
const FOE := Color("ff8a7a")
const ALLY := Color("a6f5e6")
const REFUSALS := {
	Controller.Refusal.FULL_HEALTH: "Vida completa",
	Controller.Refusal.BUSY: "Ahora no puedes",
	Controller.Refusal.CONCENTRATION: "Falta concentración",
}
## Lo que dura el aviso de que una habilidad no salió (s).
const REFUSAL_TIME := 0.9
## Hueco (px) que ocupa abajo el estado del personaje.
const STATUS_BOTTOM := 232.0
## Hueco (px) que ocupa abajo el panel de las manos.
const WEAPONS_BOTTOM := 104.0
const TAG_RANGE := 26.0
const MESSAGE_TIME := 2.0
const WEAPON_KEYS := {&"baton": "3", &"staff": "4", &"quarterstaff": "4", &"knife": "5", &"katana": "6", &"hammer": "7",
	&"longsword": "4", &"luma": "3", &"cleaver": "5", &"vibro": "6", &"shield": "↑", &"riot_shield": "↑"}

@onready var arena = $"../.."
@onready var player = $"../../Player"

## Cuerpo -> opacidad de su etiqueta; aparece y se apaga suavemente.
var _tags := {}
var _message := ""
var _message_color := Color.WHITE
var _message_left := 0.0
var _refusal := ""
var _refusal_left := 0.0
## Cuál no salió.
var _refused: StringName = &""
## A quién iría la habilidad elegida.
var _aimed: CharacterBody3D


func _ready() -> void:
	player.abilities.refused.connect(func(why: int) -> void:
		_refusal = REFUSALS[why]
		_refused = player.abilities.selected
		_refusal_left = REFUSAL_TIME)
	player.abilities.cast.connect(func(_id: StringName) -> void: _refusal_left = 0.0)
	arena.picked_up.connect(func(text: String, color: Color) -> void:
		_message = text
		_message_color = color
		_message_left = MESSAGE_TIME)


func _physics_process(delta: float) -> void:
	_message_left -= delta
	_refusal_left -= delta
	_aimed = player.abilities.aimed_target() if player.vitality.is_conscious() else null
	var camera := _view()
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
	_draw_suspicion()
	_draw_score(font)
	_draw_points(font)
	if player.vitality.is_conscious():
		_draw_weapons(font)
		_draw_ability(font)
	if _message_left > 0.0:
		_draw_message(_message, size.y * 0.64, 22, _message_color, font)
	if arena.player_wait > 0.0:
		_draw_centered("FUERA DE COMBATE", size.y * 0.42, 34, font)
		_draw_centered("Vuelves en %d" % ceili(arena.player_wait), size.y * 0.42 + 34.0, 20, font)
	if arena.winner:
		_draw_centered(verdict(), size.y * 0.3, 44, font)
		_draw_centered("Nueva partida en %d" % ceili(arena.restart_left), size.y * 0.3 + 34.0, 20, font)


## Quién ganó. Contra el ogro gana el bando entero, hayas dado tú el golpe o no.
func verdict() -> String:
	var brain = arena.brain_of(arena.winner)
	if arena.teams:
		return "¡Ganó tu equipo!" if arena.teams.side(arena.winner) == 0 else "Ganó el equipo rojo"
	if arena.ogre == null:
		return "¡Ganaste!" if brain == null else "Ganó %s" % brain.label
	if arena.winner == arena.ogre:
		return "¡Ganaste!" if brain == null else "Ganó el %s" % _beast()
	return "El %s ha caído" % _beast() if arena.ogre == player else "¡Ganaron al %s!" % _beast()


## El grande de la partida: con armas de fuego es un juggernaut.
func _beast() -> String:
	return "juggernaut" if arena.ogre.is_juggernaut else "ogro"


## Cómo sale en el marcador.
func _name_of(body: CharacterBody3D) -> String:
	var brain: Brain = arena.brain_of(body)
	if brain:
		return brain.label
	return "Tú, el %s" % _beast() if body == arena.ogre else "Tú"


## La cámara que se ve.
func _view() -> Camera3D:
	return player.player_camera


## Arriba a la izquierda, del primero al último. Se apaga quien está en el suelo.
func _draw_score(font: Font) -> void:
	var order: Array[CharacterBody3D] = arena.ranking()
	var panel := Rect2(16, 14, 262, _score_height())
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
		var label := _name_of(body)
		draw_string(font, Vector2(panel.position.x + 36, y), label, HORIZONTAL_ALIGNMENT_LEFT, 92, 14, ink)
		var upgraded: int = arena.progress.total(body)
		if upgraded > 0:
			var after := minf(font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x, 78.0)
			draw_string(font, Vector2(panel.position.x + 41 + after, y), "+%d" % upgraded, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(ACCENT, alpha))
		draw_string(font, Vector2(knockouts_at, y), str(arena.knockouts[body]), HORIZONTAL_ALIGNMENT_CENTER, 62, 14, ink)
		draw_string(font, Vector2(falls_at, y), str(arena.falls[body]), HORIZONTAL_ALIGNMENT_CENTER, 58, 14, ink)


	if arena.ogre:
		_draw_sides(Vector2(panel.position.x + 15, y + 23), font)


func _score_height() -> float:
	return 34.0 + arena.fighters.size() * 20.0 + (24.0 if arena.ogre else 0.0)


## Lo que cuenta para ganar: los derribos del ogro y los de todos los demás juntos.
func _draw_sides(at: Vector2, font: Font) -> void:
	var hunters := 0
	for body: CharacterBody3D in arena.fighters:
		if body != arena.ogre:
			hunters = arena.tally(body)
			break
	draw_line(at + Vector2(0, -16), at + Vector2(232, -16), Color(1, 1, 1, 0.2), 1.0)
	draw_string(font, at, "%s %d" % [_beast().capitalize(), arena.tally(arena.ogre)], HORIZONTAL_ALIGNMENT_LEFT, 76, 14, FOE)
	draw_string(font, at + Vector2(76, 0), "Los demás %d" % hunters, HORIZONTAL_ALIGNMENT_LEFT, 104, 14, ALLY)
	draw_string(font, at + Vector2(176, 0), "a %d" % arena.frag_limit, HORIZONTAL_ALIGNMENT_RIGHT, 56, 12, Color(1, 1, 1, 0.65))


## Con cuántos puntos te quedarías si cayeras ahora.
func points_ahead() -> int:
	# Con la partida decidida, los puntos se borran antes de poder gastarlos.
	if not arena.progression or arena.winner:
		return 0
	return arena.progress.expected(player, arena.score_of(player) - (0 if arena.player_wait > 0.0 else 1))


## Bajo la clasificación, si hay alguno.
func _draw_points(font: Font) -> void:
	var points := points_ahead()
	if points <= 0:
		return
	var panel := Rect2(16, 14 + _score_height() + 6, 262, 24)
	draw_rect(panel, Color(INK, 0.82))
	draw_rect(Rect2(panel.position, Vector2(3, panel.size.y)), ACCENT)
	draw_string(font, panel.position + Vector2(15, 17), "%s para mejoras: %d" % ["Puntos" if arena.player_wait > 0.0 else "Al caer, puntos", points],
		HORIZONTAL_ALIGNMENT_LEFT, 240, 13, ACCENT)


## Encima de tu estado: la habilidad que lanza F, lo que cuesta y por qué no salió.
func _draw_ability(font: Font) -> void:
	var abilities: Controller = player.abilities
	var id := abilities.selected
	if id == &"" or not player.movement_input.uses_device_input:
		return
	var color: Color = Abilities.COLORS[id]
	var refused := _refusal_left > 0.0 and _refused == id
	var hidden := abilities.invisible and id == Abilities.INVISIBILITY
	var ready: bool = hidden or player.concentration >= abilities.needed(id)
	var row := Rect2(16, size.y - STATUS_BOTTOM - 34, 330, 34)
	draw_rect(row, Color(INK, 0.82))
	draw_rect(Rect2(row.position, Vector2(3, row.size.y)), HEALTH if refused else color)
	draw_string(font, row.position + Vector2(15, 22), "F", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, color)
	draw_string(font, row.position + Vector2(36, 22), _refusal if refused else _ability_label(id, hidden),
		HORIZONTAL_ALIGNMENT_LEFT, 150, 15, HEALTH if refused else Color(1, 1, 1, 1.0 if ready else 0.5))
	if not refused and not hidden:
		draw_string(font, row.position + Vector2(186, 22), _ability_price(id), HORIZONTAL_ALIGNMENT_RIGHT, 34, 14,
			StatusPanel.CONCENTRATION if ready else HEALTH)
	draw_string(font, row.position + Vector2(222, 22), "rueda ↑", HORIZONTAL_ALIGNMENT_RIGHT, 96, 13, Color(1, 1, 1, 0.65))
	if abilities.is_aimed() and not player.orbit_camera_active:
		if not _has_sight():
			draw_circle(size * 0.5, 3.5, INK, true, -1.0, true)
			draw_circle(size * 0.5, 2.0, Color.WHITE, true, -1.0, true)
		if is_instance_valid(_aimed):
			_draw_aimed(Color(color, 1.0 if ready else 0.4))


func _ability_price(id: StringName) -> String:
	match id:
		Abilities.HEAL:
			return "%d/s" % Abilities.HEAL_DRAIN
		Abilities.FORCE_SHIELD:
			return "%d/s" % player.abilities.values(id).drain
		Abilities.SUPER_DASH:
			var dash = player.abilities.dash
			return "%d" % ceili(dash.price(player.abilities.values(id), dash.charge))
	return "%d" % ceili(player.abilities.needed(id))


func _ability_label(id: StringName, hidden: bool) -> String:
	if hidden:
		return "Volver a ser visible"
	if id == Abilities.HEAL:
		return "Curándote" if player.abilities.healing else "Curación (mantén)"
	if id == Abilities.SUPER_DASH:
		return "Súper dash (mantén)"
	if id == Abilities.FORCE_SHIELD:
		return "Escudo · clic der."
	return Abilities.NAMES[id]


## Ya hay una mira en el centro: la de un arma de fuego o la de la telequinesis.
func _has_sight() -> bool:
	var hint := get_node_or_null(^"../ThrowHint")
	return player._weapons.equipped in player._weapons.GUNS or (hint != null and hint.telekinesis_sight())


## Cuatro esquinas alrededor de a quién alcanzaría.
func _draw_aimed(color: Color) -> void:
	var camera := _view()
	var chest := Controller.chest_of(_aimed)
	if camera.is_position_behind(chest):
		return
	var at := camera.unproject_position(chest)
	var reach := clampf(300.0 / maxf(camera.global_position.distance_to(chest), 1.0), 14.0, 60.0)
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var tip: Vector2 = at + corner * reach
		for way in [Vector2(-corner.x, 0), Vector2(0, -corner.y)]:
			draw_line(tip, tip + way * reach * 0.4, Color(INK, color.a * 0.8), 4.5)
			draw_line(tip, tip + way * reach * 0.4, color, 2.0)


## Alrededor del centro, hacia dónde está cada uno que te entrevé: el arco se llena hasta que
## te reconoce. El que ya te descubrió deja de salir: su etiqueta lo dice.
func _draw_suspicion() -> void:
	if not player.vitality.is_conscious():
		return
	var camera := _view()
	for brain: Brain in arena.brains:
		var suspicion := brain.suspicion_of(player)
		if suspicion < 0.08 or suspicion >= 1.0 or not brain.body.vitality.is_conscious():
			continue
		var gap: Vector3 = camera.global_basis.inverse() * (brain.body.global_position - player.global_position)
		var angle := atan2(gap.x, -gap.z) - PI / 2.0
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.2
		draw_arc(center, radius, angle - 0.2, angle + 0.2, 14, Color(INK, 0.7), 9.0, true)
		draw_arc(center, radius, angle - 0.2 * suspicion, angle + 0.2 * suspicion, 14, Color("ffe3a1").lerp(HEALTH, suspicion), 5.0, true)


## Va a por ti. En el suelo o en blanco no reacciona, pero si desapareces ya te perdió.
func is_after_player(brain: Brain) -> bool:
	return brain.state == Brain.State.FIGHT and brain.target == player and not player.is_hidden_from(brain.body)


func _draw_tag(brain: Brain, font: Font) -> void:
	var alpha: float = _tags.get(brain.body, 0.0)
	var camera := _view()
	var head := brain.body.global_position + Vector3.UP * 2.15 * brain.body.global_basis.y.length()
	if alpha <= 0.0 or camera.is_position_behind(head):
		return
	var at := camera.unproject_position(head)
	var width := clampf(420.0 / maxf(camera.global_position.distance_to(head), 1.0), 34.0, 84.0)
	var vitality = brain.body.vitality
	_draw_bar(Rect2(at.x - width * 0.5, at.y - 5, width, 5), vitality.available() / vitality.max_vitality, HEALTH, alpha)
	var exposed: bool = brain.body.is_exposed and not brain.body.is_knocked_down
	_draw_bar(Rect2(at.x - width * 0.5, at.y + 1, width, 3), brain.body.posture.ratio(), EXPOSED if exposed else POSTURE, alpha)
	_draw_bar(Rect2(at.x - width * 0.5, at.y + 5, width, 3), brain.body.balance.ratio(), BALANCE, alpha)
	var text := brain.label
	var color := Color.WHITE
	if arena.ogre or arena.teams:
		color = FOE if arena.are_rivals(player, brain.body) else ALLY
	if exposed:
		text = "ATURDIDO" if brain.body.is_dazed else "ABIERTO"
		color = DAZED if brain.body.is_dazed else Color("ffe066")
	elif is_after_player(brain):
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


## Abajo a la derecha, sobre lo que lleva cada mano: las armas recogidas y su tecla.
func _draw_weapons(font: Font) -> void:
	if not arena.scavenging:
		return
	var owned: Array = WEAPON_KEYS.keys().filter(func(id: StringName) -> bool: return player.inventory.has(id))
	var y := size.y - WEAPONS_BOTTOM - owned.size() * 26.0
	for id: StringName in owned:
		var held: bool = player.chosen_weapon() == id or player._off_hand.item == id
		var row := Rect2(size.x - 176, y, 160, 24)
		draw_rect(row, Color(INK, 0.9 if held else 0.65))
		if held:
			draw_rect(Rect2(row.position, Vector2(3, row.size.y)), ACCENT)
		draw_string(font, row.position + Vector2(10, 17), WEAPON_KEYS[id], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ACCENT)
		draw_string(font, row.position + Vector2(28, 17), Items.display_name(id), HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			Color.WHITE if held else Color(1, 1, 1, 0.65))
		y += 26.0


func _draw_message(text: String, y: float, font_size: int, color: Color, font: Font) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var origin := Vector2((size.x - width) * 0.5, y)
	draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 8, Color(INK, 0.9))
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
