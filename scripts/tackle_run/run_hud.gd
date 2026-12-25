extends Control
## Marcador de la carrera de tackles: oleada, vidas, puntos y cadena, cuánto falta para
## la meta, los avisos de cada esquiva y el final de la partida. El "!" sobre un rival
## es que está a punto de lanzarse. Tu estado lo dibuja status_panel.gd.

const Catalog = preload("res://scripts/tackle_run/wave_catalog.gd")
const Brain = preload("res://scripts/tackle_run/tackler_brain.gd")
const INK := Color("102136")
const ACCENT := Color("7ff3de")
const DANGER := Color("ff5a4a")
const GOLD := Color("ffd23f")
const DIM := Color(1, 1, 1, 0.65)
const BANNER_TIME := 3.2
const NOTICE_TIME := 1.6
const MAX_NOTICES := 4

@onready var run = $"../.."
@onready var player = $"../../Player"
@onready var _controls: Label = $"../Controls"

var _banner_left := 0.0
## [texto, puntos, segundos que le quedan], del más nuevo al más viejo.
var _notices: Array[Array] = []


func _ready() -> void:
	run.announced.connect(_on_announced)
	run.wave_started.connect(_on_wave_started)
	# La primera oleada empezó antes de que el marcador escuchara, o empieza justo después.
	_on_wave_started()


func _on_wave_started() -> void:
	_banner_left = BANNER_TIME
	_notices.clear()


func _on_announced(text: String, points: int) -> void:
	_notices.push_front([text, points, NOTICE_TIME])
	if _notices.size() > MAX_NOTICES:
		_notices.pop_back()


func _process(delta: float) -> void:
	# La cámara lenta no alarga los avisos.
	delta /= maxf(Engine.time_scale, 0.01)
	_banner_left = maxf(0.0, _banner_left - delta)
	for notice in _notices:
		notice[2] -= delta
	_notices = _notices.filter(func(notice: Array) -> bool: return notice[2] > 0.0)
	# Los controles solo estorban una vez aprendidos.
	_controls.visible = run.wave_number <= 2 and run.state != run.State.OVER
	queue_redraw()


func _draw() -> void:
	if run.wave.is_empty():
		return
	var font := ThemeDB.fallback_font
	for brain: Brain in run.brains:
		if brain.body.visible and brain.state == Brain.State.WINDUP:
			_draw_warning(brain.body, font)
	_draw_score(font)
	_draw_progress(font)
	_draw_notices(font)
	match run.state:
		run.State.RUNNING:
			if _banner_left > 0.0:
				var alpha := clampf(_banner_left / 0.5, 0.0, 1.0)
				_centered("OLEADA %d" % run.wave_number, size.y * 0.24, 40, font, Color(Color.WHITE, alpha))
				_centered(run.wave.title, size.y * 0.24 + 32.0, 22, font, Color(ACCENT, alpha))
				_centered(run.wave.tip, size.y * 0.24 + 60.0, 16, font, Color(Color.WHITE, alpha))
		run.State.FALLEN:
			_centered("DERRIBADO", size.y * 0.3, 44, font, DANGER)
			_centered("Te queda una vida" if run.lives == 1 else "Te quedan %d vidas" % run.lives, size.y * 0.3 + 34.0, 20, font)
		run.State.CLEARED:
			_centered("OLEADA %d SUPERADA" % run.wave_number, size.y * 0.3, 40, font, ACCENT)
			_centered("%.1f s   ·   +%d por tiempo" % [run.run_time, run.time_bonus()], size.y * 0.3 + 34.0, 20, font)
	if run.fade > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, run.fade))
	if run.state == run.State.OVER:
		_draw_over(font)


func _draw_score(font: Font) -> void:
	var panel := Rect2(16, 14, 236, 92)
	draw_rect(panel, Color(INK, 0.82))
	draw_rect(Rect2(panel.position, Vector2(3, panel.size.y)), ACCENT)
	draw_string(font, Vector2(31, 36), "Oleada %d" % run.wave_number, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, ACCENT)
	for i in run.starting_lives:
		var center := Vector2(panel.end.x - 18.0 - i * 18.0, 31)
		draw_circle(center, 6.0, DANGER if i < run.lives else Color(1, 1, 1, 0.18), true, -1.0, true)
	draw_string(font, Vector2(31, 68), str(run.score), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.WHITE)
	if run.chain > 1:
		draw_string(font, Vector2(panel.position.x, 68), "×%d" % run.chain, HORIZONTAL_ALIGNMENT_RIGHT, panel.size.x - 14.0, 24, GOLD)
	draw_string(font, Vector2(31, 94), "Récord %d  ·  oleada %d" % [run.best_score, run.best_wave], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, DIM)


## De la salida al torii, con los rivales que aún pueden lanzarse.
func _draw_progress(font: Font) -> void:
	var bar := Rect2(size.x * 0.5 - 150.0, 24, 300, 6)
	draw_rect(bar.grow(2.0), Color(INK, 0.82))
	var at := _along(player.global_position)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * at, bar.size.y)), ACCENT)
	for brain: Brain in run.brains:
		if brain.body.visible and brain.state != Brain.State.BEATEN:
			draw_circle(bar.position + Vector2(bar.size.x * _along(brain.body.global_position), 3), 3.5, brain.kind.color, true, -1.0, true)
	draw_circle(bar.position + Vector2(bar.size.x * at, 3), 6.0, Color.WHITE, true, -1.0, true)
	var left := maxf(0.0, run.to_local(player.global_position).z - Catalog.GOAL_Z)
	_centered("%d m" % ceili(left), 50, 14, font)


func _along(place: Vector3) -> float:
	return clampf(inverse_lerp(Catalog.START_Z, Catalog.GOAL_Z, run.to_local(place).z), 0.0, 1.0)


func _draw_notices(font: Font) -> void:
	for i in _notices.size():
		var alpha := clampf(float(_notices[i][2]) / 0.4, 0.0, 1.0)
		var text: String = _notices[i][0]
		if _notices[i][1] > 0:
			text = "%s   +%d" % [text, _notices[i][1]]
		_centered(text, size.y * 0.62 + i * 28.0, 24 if i == 0 else 18, font, Color(GOLD if i == 0 else Color.WHITE, alpha))


func _draw_warning(body: CharacterBody3D, font: Font) -> void:
	var camera: Camera3D = player.player_camera
	var head := body.global_position + Vector3.UP * 2.3
	if camera.is_position_behind(head):
		return
	var at := camera.unproject_position(head)
	draw_circle(at, 17.0, Color(INK, 0.85), true, -1.0, true)
	draw_circle(at, 15.0, DANGER, true, -1.0, true)
	draw_string(font, at + Vector2(-15, 9), "!", HORIZONTAL_ALIGNMENT_CENTER, 30, 26, Color.WHITE)


func _draw_over(font: Font) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(INK, 0.55))
	var y := size.y * 0.36
	_centered("FIN DE LA CARRERA", y, 42, font)
	_centered("%d puntos  ·  oleada %d" % [run.score, run.wave_number], y + 42.0, 24, font, ACCENT)
	if run.new_record:
		_centered("¡Nuevo récord!", y + 74.0, 20, font, GOLD)
	else:
		_centered("Récord: %d puntos  ·  oleada %d" % [run.best_score, run.best_wave], y + 74.0, 17, font, DIM)
	_centered("Enter   Repetir      ·      Esc   Pausa y menú", y + 118.0, 18, font)


func _centered(text: String, y: float, font_size: int, font: Font, color := Color.WHITE) -> void:
	if text.is_empty():
		return
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var origin := Vector2((size.x - width) * 0.5, y)
	draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, maxi(5, font_size / 4), Color(INK, 0.9 * color.a))
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
