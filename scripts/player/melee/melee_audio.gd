extends RefCounted
## Efectos cortos generados una vez. El sonido se queda en el lugar del golpe.

const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")
const Guard = preload("res://scripts/player/melee/melee_guard.gd")
enum Sound { SWING, PUNCH, KICK, WOOD, BLOCK, PARRY, REBOUND }
static var _clips := {}


static func contact(body: Node3D, kind: int, result: int, heavy: bool) -> void:
	# Lo que un escudo detiene suena a metal (ver shield()).
	if result == Guard.Result.BLOCKED and body.has_method(&"has_shield") and body.has_shield():
		shield(body)
		return
	var sound := Sound.WOOD
	if result == Guard.Result.PARRIED:
		sound = Sound.PARRY
	elif result == Guard.Result.BLOCKED:
		sound = Sound.BLOCK
	elif kind == Catalog.Kind.PUNCH:
		sound = Sound.PUNCH
	elif kind in [Catalog.Kind.KICK, Catalog.Kind.BASH, Catalog.Kind.SHOVE, Catalog.Kind.MAUL]:
		sound = Sound.KICK
	_play(body, sound, 0.85 if heavy else 1.0, body.global_position + Vector3.UP)


static func swing(body: Node3D, kind: int, strong := true) -> AudioStreamPlayer3D:
	return _play(body, Sound.SWING, 1.2 if kind in [Catalog.Kind.PUNCH, Catalog.Kind.BATON] else 0.86,
		body.global_position + Vector3.UP, -14.0 if strong else -19.0)


## Parry: un tañido agudo sobre el golpe parado, para distinguirlo del desvío.
static func clash(body: Node3D) -> void:
	_play(body, Sound.PARRY, 1.45, body.global_position + Vector3.UP * 1.2, -7.0)


## Golpe o bala contra un escudo.
static func shield(body: Node3D) -> void:
	_play(body, Sound.REBOUND, 0.62, body.global_position + Vector3.UP * 1.2)


static func rebound(body: Node3D, point: Vector3, kind: int) -> void:
	_play(body, Sound.REBOUND, 0.83 if kind == Catalog.Kind.STAFF else 1.08, point)


## La espada clavándose: un golpe sordo y grave con el tañido del acero encima.
static func slam(body: Node3D, point: Vector3, force: float) -> void:
	_play(body, Sound.KICK, 0.50, point, -8.0 + 5.0 * force)
	_play(body, Sound.REBOUND, 0.58, point, -12.0)


static func _play(body: Node3D, sound: Sound, pitch: float, point: Vector3, volume := -10.0) -> AudioStreamPlayer3D:
	# Las simulaciones sin salida de audio no necesitan voces 3D.
	if DisplayServer.get_name() == "headless":
		return null
	if not _clips.has(sound):
		_clips[sound] = _synthesize(sound)
	var voice := AudioStreamPlayer3D.new()
	voice.stream = _clips[sound]
	voice.pitch_scale = pitch
	voice.volume_db = volume
	voice.top_level = true
	body.add_child(voice)
	voice.global_position = point
	voice.finished.connect(voice.queue_free)
	voice.play()
	return voice


static func _synthesize(sound: Sound) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var rng := RandomNumberGenerator.new()
	rng.seed = 44 + sound
	var samples := PackedByteArray()
	var count := int(wav.mix_rate * 0.22)
	samples.resize(count * 2)
	var low := 0.0
	var mid := 0.0
	var base: float = [0.0, 123.0, 76.0, 310.0, 177.0, 930.0, 535.0][sound]
	for i in count:
		var t := float(i) / wav.mix_rate
		var noise := rng.randf_range(-1.0, 1.0)
		mid = lerpf(mid, noise, 0.36)
		low = lerpf(low, mid, 0.10)
		var wave := sin(TAU * (base * t + 1.5 * (1.0 - exp(-42.0 * t))))
		var value := (wave * 0.64 + low) * exp(-29.0 * t) + noise * exp(-107.0 * t)
		match sound:
			Sound.SWING:
				value = (mid - low) * sin(PI * i / count) * sin(PI * i / count) * 1.3
			Sound.BLOCK:
				value = (wave * 0.46 + mid) * exp(-40.0 * t)
			Sound.PARRY:
				value = (noise + 0.65 * sin(TAU * 480.0 * t)) * exp(-60.0 * t) + 0.44 * wave * exp(-22.0 * t)
			Sound.REBOUND:
				value = (noise + 0.6 * mid) * exp(-145.0 * t) + 0.62 * wave * exp(-34.0 * t)
				value += 0.24 * sin(TAU * 1580.0 * t) * exp(-23.0 * t)
		samples.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 30000))
	wav.data = samples
	return wav
