extends Node3D
## Carrera de tackles: cruza la pista esquivando rivales y obstáculos, oleada tras
## oleada, hasta quedarte sin vidas. Monta cada oleada (ver wave_catalog.gd), reparte los
## tackles para que siempre haya salida y lleva la puntuación y el récord.

const Character = preload("res://scenes/player.tscn")
const BotKeys = preload("res://scripts/bots/bot_input.gd")
const BotArena = preload("res://scripts/bots/bot_arena.gd")
const Catalog = preload("res://scripts/tackle_run/wave_catalog.gd")
const Technique = preload("res://scripts/tackle_run/technique.gd")
const Brain = preload("res://scripts/tackle_run/tackler_brain.gd")
const Course = preload("res://scripts/tackle_run/run_course.gd")
const Abilities = preload("res://scripts/player/abilities/ability_catalog.gd")

## RUNNING: corriendo. FALLEN: te derribaron. CLEARED: meta. OVER: sin vidas.
enum State { RUNNING, FALLEN, CLEARED, OVER }

const WORLD := 1
const SPAWN := Vector3(0, 0, Catalog.START_Z + 4.0)
const MAX_CHAIN := 5
const CLASH_POINTS := 300
const CLASH_RANGE := 4.0
const GOAL_POINTS := 500
const GOAL_POINTS_PER_WAVE := 100
## Llegar antes de PAR_TIME suma por cada segundo que sobre.
const PAR_TIME := 30.0
const POINTS_PER_SECOND := 20
const WAVES_PER_LIFE := 5
const FADE_TIME := 0.35
## Espera antes de aceptar la tecla de repetir: la última pulsación suele ser un salto.
const RESTART_DELAY := 0.8

## Algo que anunciar: puntos de una esquiva, choque entre rivales, vida recuperada...
signal announced(text: String, points: int)
signal wave_started
signal run_ended

@export_range(1, 9) var starting_lives := 3
@export_range(1, 30) var starting_wave := 1
@export_range(0.5, 5.0, 0.1, "suffix:s") var fallen_time := 2.4
@export_range(0.5, 5.0, 0.1, "suffix:s") var cleared_time := 2.0
## Velocidad del juego al recibir un tackle y cuánto dura (s reales). 1 = sin cámara lenta.
@export_range(0.1, 1.0, 0.05) var slow_motion := 0.35
@export_range(0.0, 2.0, 0.05, "suffix:s") var slow_motion_time := 0.7
@export var record_path := "user://tackle_run.cfg"

@onready var runner: CharacterBody3D = $Player
@onready var _course: Course = $Course

var state := State.RUNNING
var wave_number := 1
var wave := {}
var lives := 3
var score := 0
var chain := 0
var best_score := 0
var best_wave := 0
var new_record := false
## Segundos corriendo en esta oleada. Empieza a contar al cruzar la salida.
var run_time := 0.0
## 0..1: oscuridad del cambio de oleada.
var fade := 1.0
var brains: Array[Brain] = []
var _last_technique: StringName = &""
## Puntos con los que empezó la oleada: al caer se vuelve a ellos.
var _banked := 0
var _state_time := 0.0
var _slow_left := 0.0


func _ready() -> void:
	_load_record()
	runner.knocked_down.connect(_on_runner_down)
	runner.tackle_resisted.connect(func(_other: CharacterBody3D) -> void: _on_dodged(&"ram"))
	runner.vitality.state_changed.connect(func(_state: int) -> void:
		if not runner.vitality.is_conscious():
			_on_runner_down())
	runner.player_camera.make_current()
	# Aquí no se compra nada: rodar, girar en el aire y correr por la pared puntúan desde el principio.
	runner.abilities.set_rank(Abilities.ACROBATICS, Abilities.max_rank(Abilities.ACROBATICS))
	restart()


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func is_running() -> bool:
	return state == State.RUNNING


## Partida nueva desde la primera oleada.
func restart() -> void:
	wave_number = starting_wave
	lives = starting_lives
	score = 0
	chain = 0
	_last_technique = &""
	new_record = false
	_start_wave()


# =============================================================================
# OLEADAS
# =============================================================================

func _start_wave() -> void:
	_set_slow_motion(0.0)
	wave = Catalog.wave(wave_number)
	_banked = score
	run_time = 0.0
	_course.build(wave.obstacles)
	for i in maxi(brains.size(), wave.tacklers.size()):
		if i == brains.size():
			_add_tackler()
		var body := brains[i].body
		var needed: bool = i < wave.tacklers.size()
		# Los que sobran salen de la simulación hasta que hagan falta.
		body.process_mode = Node.PROCESS_MODE_INHERIT if needed else Node.PROCESS_MODE_DISABLED
		body.visible = needed
		if not needed:
			continue
		var tackler: Dictionary = wave.tacklers[i]
		body.respawn(to_global(tackler.place), PI)
		BotArena.paint(body, Catalog.KINDS[tackler.kind].color)
		brains[i].reset(tackler, wave.sharpness)
	runner.respawn(to_global(SPAWN), 0.0)
	_enter(State.RUNNING)
	wave_started.emit()


func _add_tackler() -> void:
	var body: CharacterBody3D = Character.instantiate()
	body.name = "Rival%d" % (brains.size() + 1)
	body.scale = Vector3.ONE
	body.starting_items = {}
	body.get_node("camera_mount/CameraArm/Camera3D").current = false
	var keys := BotKeys.new()
	keys.name = "BotInput"
	body.add_child(keys)
	body.movement_input = keys
	$Tacklers.add_child(body)
	# El teclado del jugador no debe llegar a los rivales (panel F3, tecla K...).
	body.set_process_input(false)
	body.get_node("BhopDebugger").set_process_input(false)
	var brain := Brain.new()
	brain.name = "Brain"
	brain.setup(body, keys, self, runner)
	brain.dodged.connect(_on_dodged)
	brain.clashed.connect(_on_clashed.bind(brain))
	body.add_child(brain)
	brains.append(brain)


func _enter(next: State) -> void:
	state = next
	_state_time = 0.0


func _physics_process(delta: float) -> void:
	var real_delta := delta / maxf(Engine.time_scale, 0.01)
	_state_time += real_delta
	_set_slow_motion(maxf(0.0, _slow_left - real_delta))
	match state:
		State.RUNNING:
			fade = move_toward(fade, 0.0, real_delta / FADE_TIME)
			var z := to_local(runner.global_position).z
			if z < Catalog.START_Z:
				run_time += delta
			if z < Catalog.GOAL_Z:
				_clear_wave()
		State.FALLEN:
			_leave_after(fallen_time)
		State.CLEARED:
			_leave_after(cleared_time)


func _leave_after(time: float) -> void:
	fade = clampf((_state_time - time) / FADE_TIME + 1.0, 0.0, 1.0)
	if _state_time < time:
		return
	if state == State.CLEARED:
		wave_number += 1
	_start_wave()


func _clear_wave() -> void:
	_enter(State.CLEARED)
	var points := GOAL_POINTS + GOAL_POINTS_PER_WAVE * wave_number + time_bonus()
	score += points
	announced.emit("¡Meta!", points)
	if wave_number % WAVES_PER_LIFE == 0 and lives < starting_lives:
		lives += 1
		announced.emit("Vida recuperada", 0)
	_save_record(wave_number)


func time_bonus() -> int:
	return maxi(0, floori(PAR_TIME - run_time)) * POINTS_PER_SECOND


func _on_runner_down() -> void:
	if state != State.RUNNING:
		return
	lives -= 1
	# Al repetir la oleada se vuelve a puntuar: lo sumado en este intento no cuenta.
	score = _banked
	chain = 0
	_last_technique = &""
	_enter(State.OVER if lives <= 0 else State.FALLEN)
	_set_slow_motion(slow_motion_time)
	if state == State.OVER:
		run_ended.emit()


## Cámara lenta durante `left` segundos reales; al final vuelve poco a poco.
func _set_slow_motion(left: float) -> void:
	_slow_left = left
	Engine.time_scale = lerpf(1.0, slow_motion, clampf(left / 0.25, 0.0, 1.0))


func _unhandled_input(event: InputEvent) -> void:
	if state == State.OVER and _state_time > RESTART_DELAY and event.is_action_pressed(&"ui_accept") and not event.is_echo():
		fade = 1.0
		get_viewport().set_input_as_handled()
		restart()


# =============================================================================
# PUNTUACIÓN
# =============================================================================

## Cada maniobra distinta de la anterior sube la cadena, que multiplica los puntos.
func _on_dodged(technique: StringName) -> void:
	if state != State.RUNNING or technique == &"":
		return
	if technique != _last_technique:
		chain = mini(chain + 1, MAX_CHAIN)
	_last_technique = technique
	var move: Dictionary = Technique.MOVES[technique]
	var points: int = move.points * chain
	score += points
	announced.emit(move.name if chain < 2 else "%s  ×%d" % [move.name, chain], points)


func _on_clashed(_other: CharacterBody3D, brain: Brain) -> void:
	if state != State.RUNNING or brain.body.global_position.distance_to(runner.global_position) > CLASH_RANGE:
		return
	score += CLASH_POINTS
	announced.emit("Choque entre rivales", CLASH_POINTS)


func _load_record() -> void:
	var file := ConfigFile.new()
	if file.load(record_path) == OK:
		best_score = int(file.get_value("record", "score", 0))
		best_wave = int(file.get_value("record", "wave", 0))


func _save_record(cleared: int) -> void:
	if score <= best_score and cleared <= best_wave:
		return
	new_record = new_record or score > best_score
	best_score = maxi(best_score, score)
	best_wave = maxi(best_wave, cleared)
	var file := ConfigFile.new()
	file.set_value("record", "score", best_score)
	file.set_value("record", "wave", best_wave)
	if file.save(record_path) != OK:
		push_warning("No se pudo guardar el récord en %s" % record_path)


# =============================================================================
# LO QUE CONSULTAN LOS RIVALES
# =============================================================================

## Limita cuántos se lanzan a la vez, para que siempre quede por dónde salir.
func may_commit(brain: Brain) -> bool:
	var busy := 0
	for other in brains:
		if other != brain and other.body.visible and other.is_committed():
			busy += 1
	return busy < int(wave.attackers)


## Nada del escenario entre los dos puntos. Los personajes no tapan.
func clear_way(from: Vector3, to: Vector3) -> bool:
	var bodies: Array[RID] = [runner.get_rid()]
	for brain in brains:
		bodies.append(brain.body.get_rid())
	return get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, to, WORLD, bodies)).is_empty()
