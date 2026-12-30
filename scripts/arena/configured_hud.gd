extends "res://scripts/shooter/shooter_hud.gd"
## HUD de la arena configurable: el de las otras arenas, con las armas de las dos clases,
## el peso de cada una si cuenta y lo que F recogería del suelo.

const LoadPanel = preload("res://scripts/inventory_panel.gd")
const ALL_KEYS := {&"pistol": "1", &"rifle": "2", &"baton": "3", &"staff": "4", &"knife": "5", &"shotgun": "5",
	&"katana": "6", &"smg": "6", &"hammer": "7", &"launcher": "7", &"rail": "8",
	&"carbine": "2", &"lever": "2", &"quarterstaff": "4", &"crossbow": "8", &"longbow": "8",
	&"longsword": "4", &"luma": "3", &"cleaver": "5", &"vibro": "6", &"shield": "↑", &"riot_shield": "↑", &"grenade": "↑", &"medkit": "↑"}
const ROW := Vector2(200, 24)


func _draw() -> void:
	if arena.survival and not player.inventory_open:
		_draw_outside()
	super()
	if arena.survival and not player.inventory_open:
		_draw_survival(ThemeDB.fallback_font)
	if arena.teams and not player.inventory_open:
		_draw_command(ThemeDB.fallback_font)
		if arena.flags:
			_draw_flags(ThemeDB.fallback_font)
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
	if player.body_armor.total() <= 0.0:
		return
	var row := Rect2(16, size.y - STATUS_BOTTOM - 34 - 30, 330, 26)
	draw_rect(row, Color(INK, 0.82))
	draw_rect(Rect2(row.position, Vector2(3, row.size.y)), ARMOR)
	draw_string(font, row.position + Vector2(15, 18), "Blindaje", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	draw_string(font, row.position + Vector2(86, 18), str(ceili(player.body_armor.total())), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ARMOR)
	_draw_pieces(font, row.position + Vector2(122, 5), 48.0)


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


# =============================================================================
# ÚLTIMO EN PIE
# =============================================================================

const DANGER := Color("ff6b5e")
const Zone = preload("res://scripts/arena/safe_zone.gd")


func _view() -> Camera3D:
	return arena.survival.camera if arena.survival and arena.survival.watched else super()


## A quien se ve: tú o, si ya caíste, el que sigue la cámara.
func _seen() -> CharacterBody3D:
	return arena.survival.watched if arena.survival.watched else player


## Fuera de la zona, la pantalla se tiñe desde los bordes.
func _draw_outside() -> void:
	if arena.winner or arena.survival.watched or player in arena.survival.fallen or arena.survival.zone.margin(player.global_position) >= 0.0:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(Zone.COLOR, 0.16))
	var beat := 0.35 + 0.15 * sin(Time.get_ticks_msec() * 0.006)
	for i in 8:
		draw_rect(Rect2(Vector2.ZERO, size).grow(-i * 7.0 - 3.5), Color(Zone.COLOR, beat * (1.0 - i / 8.0)), false, 7.0)


func _draw_survival(font: Font) -> void:
	var survival = arena.survival
	if arena.winner == null and arena.is_ready:
		_draw_clock(font)
	if player in survival.fallen and arena.winner == null:
		if survival.watched == null:
			_draw_centered("ELIMINADO", size.y * 0.42, 34, font)
			var note := _fall_note()
			_draw_centered(note[0].to_upper() + note.substr(1), size.y * 0.42 + 34.0, 20, font)
		else:
			var brain = arena.brain_of(survival.watched)
			_draw_centered("Mirando a %s  ·  %s" % [brain.label if brain else "ti", _fall_note()], size.y - 62.0, 20, font)
			_draw_centered("Clic: mirar a otro  ·  Espacio: nueva partida", size.y - 34.0, 15, font)


## Tu puesto o, contra el ogro, que tu bando todavía puede ganar.
func _fall_note() -> String:
	if arena.ogre:
		return "los demás siguen contra el ogro"
	return "quedaste %d.º de %d" % [arena.survival.place_of(player), arena.fighters.size()]


## Arriba al centro: cuántos quedan y cuánto falta para que se mueva la zona.
func _draw_clock(font: Font) -> void:
	var zone: Zone = arena.survival.zone
	var left := ceili(maxf(zone.time_left, 0.0))
	var time := "%d:%02d" % [left / 60, left % 60]
	var text := "La zona se cierra en %s" % time
	var color := Color.WHITE
	if zone.is_closed:
		text = "Ya no queda zona"
		color = DANGER
	elif zone.closing:
		text = "Cerrándose  ·  %s" % time
		color = Color("ffe3a1")
	var place := _seen().global_position
	if zone.margin(place) < 0.0 and not zone.is_closed:
		text = "FUERA DE LA ZONA  ·  vuelve, a %d m" % ceili(-zone.margin(place))
		color = DANGER
	elif zone.next_margin(place) < 0.0 and not zone.is_closed:
		text += "  ·  la próxima, a %d m" % ceili(-zone.next_margin(place))
	var alive := "Quedan %d" % arena.survival.alive().size()
	var width := maxf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x, 150.0) + 30.0
	var panel := Rect2((size.x - width) * 0.5, 14, width, 52)
	draw_rect(panel, Color(INK, 0.85))
	draw_rect(Rect2(panel.position, Vector2(panel.size.x, 3)), Zone.COLOR)
	draw_string(font, panel.position + Vector2(0, 22), alive, HORIZONTAL_ALIGNMENT_CENTER, width, 15, ACCENT)
	draw_string(font, panel.position + Vector2(0, 42), text, HORIZONTAL_ALIGNMENT_CENTER, width, 16, color)


## Con una sola vida no hay caídas que contar: se tacha a quien ya no está.
func _draw_score(font: Font) -> void:
	if arena.teams:
		_draw_teams(font)
		return
	if arena.survival == null:
		super(font)
		return
	var order: Array[CharacterBody3D] = arena.ranking()
	var panel := Rect2(16, 14, 208, 34 + order.size() * 20)
	draw_rect(panel, Color(INK, 0.82))
	draw_rect(Rect2(panel.position, Vector2(3, panel.size.y)), ACCENT)
	var score_at := panel.position.x + 136.0
	var y := panel.position.y + 19.0
	draw_string(font, Vector2(score_at, y), "Derribos", HORIZONTAL_ALIGNMENT_CENTER, 62, 12, Color(1, 1, 1, 0.65))
	for body in order:
		y += 20.0
		var brain = arena.brain_of(body)
		var out: bool = body in arena.survival.fallen
		var alpha := 0.4 if out else 1.0
		var ink := Color(ACCENT if brain == null else Color.WHITE, alpha)
		if brain:
			draw_rect(Rect2(panel.position.x + 15, y - 11, 12, 12), Color(1, 1, 1, 0.35 * alpha))
			draw_rect(Rect2(panel.position.x + 16, y - 10, 10, 10), Color(brain.color, alpha))
		var label := _name_of(body)
		draw_string(font, Vector2(panel.position.x + 36, y), label, HORIZONTAL_ALIGNMENT_LEFT, 96, 14, ink)
		if out:
			draw_line(Vector2(panel.position.x + 34, y - 5), Vector2(panel.position.x + 38 + minf(font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x, 96.0), y - 5), ink, 1.0)
		draw_string(font, Vector2(score_at, y), str(arena.knockouts[body]), HORIZONTAL_ALIGNMENT_CENTER, 62, 14, ink)


# =============================================================================
# POR EQUIPOS
# =============================================================================

const HEADER := 24.0


func _score_height() -> float:
	return 30.0 + arena.fighters.size() * 20.0 + HEADER * 2.0 if arena.teams else super()


## Los dos equipos, cada uno con lo que lleva; el capitán, con un galón.
func _draw_teams(font: Font) -> void:
	var teams = arena.teams
	var panel := Rect2(16, 14, 262, _score_height())
	draw_rect(panel, Color(INK, 0.82))
	draw_rect(Rect2(panel.position, Vector2(3, panel.size.y)), ACCENT)
	var x := panel.position.x
	var y := panel.position.y + 19
	draw_string(font, Vector2(x + 128, y), "Derribos", HORIZONTAL_ALIGNMENT_CENTER, 62, 12, Color(1, 1, 1, 0.65))
	draw_string(font, Vector2(x + 196, y), "Caídas", HORIZONTAL_ALIGNMENT_CENTER, 58, 12, Color(1, 1, 1, 0.65))
	var order: Array[CharacterBody3D] = arena.ranking()
	for side in 2:
		y += HEADER
		var color: Color = teams.COLORS[side]
		draw_rect(Rect2(x + 3, y - 16, panel.size.x - 3, 21), Color(color, 0.28))
		draw_string(font, Vector2(x + 15, y), "%s%s" % [teams.NAMES[side], "  ·  tu equipo" if side == 0 else ""], HORIZONTAL_ALIGNMENT_LEFT, 130, 14, color.lightened(0.35))
		draw_string(font, Vector2(x + 150, y), _team_score(side), HORIZONTAL_ALIGNMENT_RIGHT, 98, 14, Color.WHITE)
		for body in order:
			if teams.side(body) != side:
				continue
			y += 20
			var brain: Brain = arena.brain_of(body)
			var alpha := 1.0 if body.vitality.is_conscious() else 0.4
			var ink := Color(ACCENT if brain == null else Color.WHITE, alpha)
			if brain and brain == teams.squads[side].captain and teams.commanded:
				for i in 2:
					var tip := Vector2(x + 21, y - 10 + i * 5)
					draw_polyline([tip + Vector2(-5, 4), tip, tip + Vector2(5, 4)], Color(color.lightened(0.35), alpha), 2.0)
			var label := _name_of(body)
			draw_string(font, Vector2(x + 36, y), label, HORIZONTAL_ALIGNMENT_LEFT, 92, 14, ink)
			var upgraded: int = arena.progress.total(body)
			if upgraded > 0:
				var after := minf(font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x, 78.0)
				draw_string(font, Vector2(x + 41 + after, y), "+%d" % upgraded, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(ACCENT, alpha))
			draw_string(font, Vector2(x + 128, y), str(arena.knockouts[body]), HORIZONTAL_ALIGNMENT_CENTER, 62, 14, ink)
			draw_string(font, Vector2(x + 196, y), str(arena.falls[body]), HORIZONTAL_ALIGNMENT_CENTER, 58, 14, ink)


func _team_score(side: int) -> String:
	if arena.flags:
		return "%d de %d" % [arena.flags.captures[side], arena.rules.captures]
	return "%d de %d" % [arena.tally(arena.teams.members(side)[0]), arena.frag_limit]


## Arriba al centro: qué ha mandado el capitán de los tuyos, para poder ir con ellos.
func command_text() -> String:
	var squad = arena.teams.squads[0]
	if squad.captain == null or not arena.teams.commanded:
		return ""
	if not squad.is_led():
		return "%s ha caído: la tropa sigue con lo último que mandó" % squad.captain.label
	return "%s ordena: %s" % [squad.captain.label, String(squad.order_name()).to_lower()]


func _draw_command(font: Font) -> void:
	var text := command_text()
	if text == "" or arena.winner or not arena.is_ready:
		return
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 30.0
	var panel := Rect2((size.x - width) * 0.5, 14, width, 28)
	draw_rect(panel, Color(INK, 0.82))
	draw_rect(Rect2(panel.position, Vector2(panel.size.x, 3)), arena.teams.COLORS[0])
	draw_string(font, panel.position + Vector2(0, 20), text, HORIZONTAL_ALIGNMENT_CENTER, width, 15, Color.WHITE)


## Dónde está cada bandera, también tras una pared; fuera de la vista, pegada al borde.
func _draw_flags(font: Font) -> void:
	var flags = arena.flags
	for side in 2:
		var color: Color = arena.teams.COLORS[side]
		if flags.carriers[side] == player:
			_draw_centered("Llevas la bandera: vuelve a tu base", size.y * 0.72, 20, font)
			_draw_marker(arena.teams.bases[0] + Vector3.UP * 1.0, arena.teams.COLORS[0], "TU BASE", font)
			continue
		var note := ""
		if flags.carriers[side]:
			note = "ROBADA" if side == 0 else "LA LLEVAN LOS TUYOS"
		elif not flags.is_home(side):
			note = "EN EL SUELO  %d" % ceili(flags.time_lying(side))
		_draw_marker(flags.place_of(side) + Vector3.UP * 2.3, color, note, font)


func _draw_marker(place: Vector3, color: Color, note: String, font: Font) -> void:
	var camera := _view()
	var away := camera.global_position.distance_to(place)
	var at := camera.unproject_position(place)
	var area := Rect2(Vector2.ZERO, size).grow(-34.0)
	if camera.is_position_behind(place):
		# Al revés de como la proyecta, y abajo: hay que girarse.
		at = Vector2(size.x - at.x, area.end.y)
	at = at.clamp(area.position, area.end)
	var tip: PackedVector2Array = [at + Vector2(0, -9), at + Vector2(8, 0), at + Vector2(0, 9), at + Vector2(-8, 0)]
	draw_colored_polygon(tip, color)
	draw_polyline(tip + PackedVector2Array([tip[0]]), Color(INK, 0.9), 2.0)
	var text := "%d m" % roundi(away) if note == "" else "%s  ·  %d m" % [note, roundi(away)]
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var from := Vector2(clampf(at.x - width * 0.5, 8.0, size.x - width - 8.0), at.y - 14)
	draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 5, Color(INK, 0.9))
	draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, color.lightened(0.4))
