extends RefCounted
## Locomoción de pie. Los datos son compartidos, el cursor es de cada personaje.
## La trayectoria se predice en espacio local sin mover el cuerpo ni la cámara.

const Locomotion = preload("res://scripts/player/locomotion.gd")
const RESOURCE := "res://assets/animations/neutral.res"
const EXTENSION := "res://native/motion_matching/motion.gdextension"
const WIDTH := 28
const FPS := 30
const SEARCH_PERIOD := 1.0 / 15.0
## Sin avanzar este tiempo (s) se está quieto aunque se pida moverse: hay algo delante.
const BLOCKED_TIME := 0.08
## Resto de fundido (s) que ya se puede interrumpir.
const BLEND_TAIL := 0.035
const BASE_CLIPS := [
	"idle", "walking", "walking_backwards", "running", "running_backwards",
	"strafe_left", "strafe_right", "running_strafe_left", "running_strafe_right",
]

var active := false
var arms := preload("res://scripts/player/animation/motion_arms.gd").new()
var phase := 0.0
var cadence := 0.0
## Sin dirección pedida: los pies pueden empezar a asentarse.
var stopping := false
var _phases := PackedFloat32Array()
var take := ""
var searches := 0
var transitions := 0
var _player: AnimationPlayer
var _rig: Skeleton3D
var _source: AnimationLibrary
var _feet := PackedInt32Array()
var _to_body: Transform3D
var _db := PackedFloat32Array()
var _query := PackedFloat32Array()
var _offsets := PackedInt32Array()
var _takes := PackedStringArray()
var _start := 0
var _end := 0
var _count := 0
var _time_left := 0.0
var _blend_left := 0.0
## Tiempo seguido sin avanzar.
var _still := 0.0
var _last_target := Vector2.ZERO
var _locomotion := Locomotion.new()

func setup(player: AnimationPlayer, rig: Skeleton3D) -> void:
	_player = player
	_rig = rig
	# El editor puede estar abierto cuando se instala la extensión por primera vez.
	if not ClassDB.class_exists(&"OniMotionSearch") and ResourceLoader.exists(EXTENSION):
		GDExtensionManager.load_extension(EXTENSION)
	if not ClassDB.class_exists(&"OniMotionSearch") or not ResourceLoader.exists(RESOURCE):
		return
	# Mantener una referencia para que el ResourceLoader comparta también el índice.
	_source = load(RESOURCE) as AnimationLibrary
	if not _source or _source.get_meta("fps", 0) != FPS:
		return
	_offsets = _source.get_meta("offsets")
	_takes = _source.get_meta("takes")
	var features: PackedFloat32Array = _source.get_meta("features")
	if _takes.is_empty() or _offsets.size() != _takes.size() or features.size() % WIDTH != 0:
		return
	# Dos nombres para una misma toma permiten fundir dos tiempos distintos
	# de esa toma. Las pistas y los 28 valores de cada pose no se duplican.
	var bank := AnimationLibrary.new()
	var expected := 0
	for i in _takes.size():
		var code := _takes[i]
		if not _source.has_animation(code) or _offsets[i] != expected:
			return
		var clip := _source.get_animation(code)
		expected += roundi(clip.length * FPS) + 1
		bank.add_animation(code, clip)
		bank.add_animation(code + "_b", clip)
	_phases = _source.get_meta("phases", PackedFloat32Array())
	if expected * WIDTH != features.size() or expected != _phases.size():
		return
	_feet = PackedInt32Array([rig.find_bone("mixamorig_LeftFoot"), rig.find_bone("mixamorig_RightFoot")])
	if -1 in _feet:
		return
	var armature := rig.get_parent() as Node3D
	_to_body = armature.get_parent().transform * armature.transform * rig.transform
	_query.resize(WIDTH)
	_count = expected
	_db = features
	if player.has_animation(arms.SOURCE):
		arms.setup(rig, player.get_animation(arms.SOURCE))
	player.add_animation_library(&"neutral", bank)

func leave() -> void:
	active = false
	stopping = false
	cadence = 0.0
	take = ""
	_time_left = 0.0
	_blend_left = 0.0

func _cursor(ahead := 0.0) -> int:
	if not active or not _player.is_playing() or not _player.current_animation.begins_with("neutral/"):
		return -1
	var t := _player.current_animation_position + ahead * _player.speed_scale
	return mini(_start + roundi(t * FPS), _end - 1)

func leading_foot(ahead: float, fallback: int) -> int:
	var row := _cursor(ahead)
	if row < 0:
		return fallback
	var diff := _db[row * WIDTH + 14] - _db[row * WIDTH + 17]
	return fallback if absf(diff) < 0.01 else (1 if diff > 0.0 else -1)

func update(delta: float, velocity: Vector2, direction: Vector2, speed: float,
		settings: Locomotion.Settings, blend: float) -> bool:
	if _db.is_empty() or not settings:
		return false
	stopping = direction.is_zero_approx()
	var current := _cursor()
	var target := direction * speed
	var changed := target.distance_to(_last_target) > 0.45 * settings.speed_base
	_time_left -= delta
	_blend_left -= delta
	_still = _still + delta if velocity.length() <= 0.1 else 0.0
	# El reposo se consulta con menos frecuencia, pero no retiene a quien ya avanza.
	var ending := current < 0 or _db[current * WIDTH + 27] == 0.0 or (take == "ID" and _still == 0.0)
	# Un fundido nuevo sobre otro a medias da un tirón en las manos: el cambio de
	# rumbo espera a que casi termine.
	if ending or (changed and _blend_left <= BLEND_TAIL) or (_time_left <= 0.0 and _blend_left <= 0.0):
		_fill_query(current, velocity, direction, speed, settings)
		var best: int = ClassDB.class_call_static(&"OniMotionSearch", &"nearest", _db, _query, current)
		searches += 1
		if best < 0:
			return false
		_last_target = target
		_time_left = 0.25 if _query[26] == 0.0 else SEARCH_PERIOD
		if best != current:
			_jump_to(best, 0.13 if active else blend)
	# Una velocidad distinta a la del actor no debe acelerar los pies sin límite.
	var rate := 1.0
	if take != "ID":
		var nominal: float = _player.get_animation(_player.current_animation).get_meta("speed")
		rate = clampf(velocity.length() / maxf(nominal, 0.1), 0.8, 1.7 if _query[26] == 1.0 else 1.5)
	var k := 1.0 - exp(-12.0 * delta)
	_player.speed_scale = lerpf(maxf(0.0, _player.speed_scale), rate, k)
	_sync_phase(delta, velocity.length())
	return true

## Seguir el apoyo de la captura también cuando la búsqueda cambia de toma.
## La fase avanza siempre hacia delante, sin reiniciar los pies en cada mezcla.
func _sync_phase(delta: float, speed: float) -> void:
	if take == "ID":
		cadence = 0.0
		return
	var sample := clampf(_player.current_animation_position * FPS + _start, _start, _end - 1)
	var row := floori(sample)
	var next := mini(row + 1, _end - 1)
	var goal := lerpf(_phases[row], _phases[next], sample - row)
	var a := maxi(row - 6, _start)
	var b := mini(row + 6, _end - 1)
	var rate := (_phases[b] - _phases[a]) * FPS * _player.speed_scale / maxf(b - a, 1)
	# Si la toma se frena antes de un giro, el pie apoyado no puede
	# quedarse atrás más de lo que alcanza la pierna.
	var max_stride := lerpf(2.0, 2.9, smoothstep(2.5, 5.0, speed))
	var minimum := clampf(speed / max_stride, 0.65, 1.85)
	rate = clampf(rate, minimum, 2.25)
	if cadence == 0.0:
		phase = fposmod(goal, 1.0)
		cadence = rate
		return
	# La cadencia mínima manda ya mismo: con una más baja, la zancada pedida
	# supera el alcance de la pierna y el pie se arrastra.
	cadence = maxf(lerpf(cadence, rate, 1.0 - exp(-8.0 * delta)), minimum)
	var predicted := phase + cadence * delta
	var error := wrapf(goal - predicted, -0.5, 0.5)
	var corrected := clampf(cadence + 6.0 * error, minimum, minf(2.35, cadence * 1.22))
	phase = fposmod(phase + corrected * delta, 1.0)

func _jump_to(row: int, blend: float) -> void:
	var index := _offsets.bsearch(row, false) - 1
	_start = _offsets[index]
	_end = _offsets[index+1] if index+1 < _takes.size() else _count
	take = _takes[index]
	var name := "neutral/" + take
	if _player.current_animation == name:
		name += "_b"
	if not active:
		_player.speed_scale = 1.0
	_player.play(name, blend)
	_player.seek(float(row - _start) / FPS, false)
	_blend_left = blend
	transitions += 1
	active = true

func _fill_query(current: int, velocity: Vector2, direction: Vector2, speed: float,
		settings: Locomotion.Settings) -> void:
	var walk := maxf(settings.speed_base, 0.1)
	var v := Vector3(velocity.x, 0.0, velocity.y)
	var wish := Vector3(direction.x, 0.0, direction.y)
	var displacement := Vector3.ZERO
	# Misma aceleración, tracción y frenado que Player, sin integrar colisiones.
	for i in 3:
		for step in 4:
			v = _locomotion.move(v, wish, speed, true, 0.05, settings)
			displacement += v * 0.05
		var avg := displacement / (walk * 0.2 * (i + 1))
		_query[2*i] = avg.x
		_query[2*i+1] = avg.z
		# La cámara fija el frente, también durante desplazamientos laterales.
		_query[6+2*i] = 0.0
		_query[7+2*i] = -1.0
	for i in 2:
		var foot := _to_body * _rig.get_bone_global_pose(_feet[i]).origin
		for j in 3:
			var k := 3*i+j
			_query[12+k] = foot[j]
			_query[18+k] = _db[current * WIDTH + 18+k] if current >= 0 else 0.0
	_query[24] = velocity.x / walk
	_query[25] = velocity.y / walk
	# Al invertir la marcha se pasa por velocidad cero sin llegar a pararse.
	var resting := velocity.length() <= 0.1 and (direction.is_zero_approx() or _still > BLOCKED_TIME)
	_query[26] = 0.0 if resting else (2.0 if v.length() > walk * 1.12 else 1.0)
