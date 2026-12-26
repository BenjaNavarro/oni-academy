extends RefCounted
## Luces y sonidos de las habilidades. Nada de esto decide a quién alcanzan; sin pantalla
## no se crea nada.

const Bolt = preload("res://scripts/player/abilities/lightning_bolt.gd")
const DazeHalo = preload("res://scripts/player/abilities/daze_halo.gd")

enum Sound { ZAP, HUM, VEIL }

const VEIL_TIME := 0.35

static var _clips := {}


static func _muted() -> bool:
	return DisplayServer.get_name() == "headless"


## Rayo que pasa por todos los puntos (globales) de `path`.
static func lightning(caster: Node3D, path: PackedVector3Array) -> void:
	if _muted():
		return
	var bolt := Bolt.new()
	caster.get_parent().add_child(bolt)
	bolt.play(path)
	for i in range(1, path.size()):
		_play(caster, Sound.ZAP, 1.0 + 0.12 * i, path[i], -4.0 - 3.0 * (i - 1))


static func daze(target: CharacterBody3D) -> void:
	if _muted():
		return
	var halo := DazeHalo.new()
	target.add_child(halo)
	halo.follow(target)
	_play(target, Sound.HUM, 1.0, target.global_position + Vector3.UP * 1.6, -6.0)


## Un aro que sube al hacerse invisible y baja al volver.
static func veil(body: Node3D, hiding: bool) -> void:
	if _muted() or not body.is_inside_tree():
		return
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.48
	torus.outer_radius = 0.52
	ring.mesh = torus
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_color = Color(0.50, 0.95, 0.87, 0.9)
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(ring)
	var low := Vector3.UP * 0.05
	var high := Vector3.UP * 1.9
	ring.position = low if hiding else high
	var tween := ring.create_tween().set_parallel()
	tween.tween_property(ring, "position", high if hiding else low, VEIL_TIME)
	tween.tween_property(material, "albedo_color:a", 0.0, VEIL_TIME).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(ring.queue_free)
	_play(body, Sound.VEIL, 1.15 if hiding else 0.8, body.global_position + Vector3.UP, -8.0)


static func _play(body: Node3D, sound: Sound, pitch: float, point: Vector3, volume: float) -> void:
	if not _clips.has(sound):
		_clips[sound] = _synthesize(sound)
	var voice := AudioStreamPlayer3D.new()
	voice.stream = _clips[sound]
	voice.pitch_scale = pitch
	voice.volume_db = volume
	voice.unit_size = 14.0
	voice.top_level = true
	body.add_child(voice)
	voice.global_position = point
	voice.finished.connect(voice.queue_free)
	voice.play()


static func _synthesize(sound: Sound) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var rng := RandomNumberGenerator.new()
	rng.seed = 90 + sound
	var length: float = [0.45, 0.9, 0.5][sound]
	var count := int(wav.mix_rate * length)
	var samples := PackedByteArray()
	samples.resize(count * 2)
	var low := 0.0
	var gate := 1.0
	for i in count:
		var t := float(i) / wav.mix_rate
		var noise := rng.randf_range(-1.0, 1.0)
		var value := 0.0
		match sound:
			Sound.ZAP:
				# Chasquidos sueltos sobre un zumbido que se apaga.
				if i % 130 == 0:
					gate = 1.0 if rng.randf() < 0.55 else 0.15
				low = lerpf(low, noise, 0.5)
				value = (low * 1.3 * gate + 0.35 * signf(sin(TAU * 96.0 * t))) * exp(-7.0 * t)
			Sound.HUM:
				var drop := 220.0 - 90.0 * t
				value = (sin(TAU * drop * t) + sin(TAU * (drop + 5.0) * t)) * 0.4 * sin(PI * t / length)
			Sound.VEIL:
				low = lerpf(low, noise, lerpf(0.05, 0.35, t / length))
				value = low * 1.6 * sin(PI * t / length)
		samples.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 30000))
	wav.data = samples
	return wav
