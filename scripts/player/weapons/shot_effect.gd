extends Node3D
## Rastro breve en coordenadas del mundo. No acompaña al jugador al girar.

static var _sounds := {}


func play_shot(from: Vector3, to: Vector3, contact: bool, rifle: bool, quiet := false) -> void:
	top_level = true
	global_transform = Transform3D(Basis.IDENTITY, from)
	var length := from.distance_to(to)
	var light := OmniLight3D.new()
	light.light_color = Color("ffb95a")
	light.light_energy = 1.4
	light.omni_range = 1.3
	add_child(light)
	if length > 0.001:
		var trail := _glow((to - from) * 0.5, Vector3(0.007, 0.007, length))
		trail.look_at(to, Vector3.UP if absf(from.direction_to(to).y) < 0.99 else Vector3.RIGHT)
		var extent := minf(length, 0.155 if rifle else 0.105)
		for i in 5:
			var ray := trail.basis * Basis(Vector3.BACK, i * TAU / 5.0) * Basis(Vector3.RIGHT, 0.44)
			var size := extent * (1.0 if i % 2 else 0.65)
			var flare := _glow(-ray.z * size * 0.5, Vector3(0.015, 0.017, size))
			flare.basis = ray
	if contact:
		_glow(to - from, Vector3.ONE * 0.05)
	var audio := AudioStreamPlayer3D.new()
	if not _sounds.has(rifle):
		_sounds[rifle] = _report(rifle)
	audio.stream = _sounds[rifle]
	audio.volume_db = -9.0
	add_child(audio)
	if not quiet:
		audio.play()
	var tween := create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.033)
	tween.tween_callback(hide)
	tween.tween_interval(0.35)
	tween.tween_callback(queue_free)


## El rayo del riel: queda un momento en el aire, más grueso cuanto más cargado.
func play_beam(from: Vector3, to: Vector3, contact: bool, power: float) -> void:
	top_level = true
	global_transform = Transform3D(Basis.IDENTITY, from)
	const TINT := Color("69f4d9")
	var length := maxf(from.distance_to(to), 0.01)
	var way := from.direction_to(to)
	var parts: Array[MeshInstance3D] = []
	for layer in [[0.022, Color(0.93, 1.0, 0.98, 0.99)], [0.075, Color(TINT, 0.4)]]:
		var beam := _glow((to - from) * 0.5, Vector3(layer[0] * power, layer[0] * power, length), layer[1])
		beam.look_at(to, Vector3.UP if absf(way.y) < 0.99 else Vector3.RIGHT)
		parts.append(beam)
	parts.append(_glow(Vector3.ZERO, Vector3.ONE * 0.16 * power, Color(TINT, 0.6)))
	if contact:
		parts.append(_glow(to - from, Vector3.ONE * 0.22 * power, Color(TINT, 0.7)))
	var light := OmniLight3D.new()
	light.light_color = TINT
	light.light_energy = 3.0 * power
	light.omni_range = 4.0
	add_child(light)
	if not _sounds.has("beam"):
		_sounds.beam = _discharge()
	var audio := AudioStreamPlayer3D.new()
	audio.stream = _sounds.beam
	audio.volume_db = lerpf(-14.0, -5.0, power)
	audio.pitch_scale = lerpf(1.35, 1.0, power)
	add_child(audio)
	audio.play()
	var tween := create_tween().set_parallel()
	tween.tween_property(light, "light_energy", 0.0, 0.12)
	for part in parts:
		tween.tween_property((part.mesh as BoxMesh).material, "albedo_color:a", 0.0, 0.32).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.chain().tween_callback(hide)
	tween.tween_interval(0.4)
	tween.chain().tween_callback(queue_free)


## Un arma de cuerda: solo el chasquido.
func play_twang(at: Vector3, heavy: bool) -> void:
	top_level = true
	global_position = at
	var key := "twang%s" % heavy
	if not _sounds.has(key):
		_sounds[key] = _twang(heavy)
	var audio := AudioStreamPlayer3D.new()
	audio.stream = _sounds[key]
	audio.volume_db = -11.0
	add_child(audio)
	audio.play()
	audio.finished.connect(queue_free)


func _glow(at: Vector3, size: Vector3, color := Color(1.0, 0.82, 0.36)) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = mat
	part.mesh = mesh
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part


static func _report(rifle: bool) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var samples := PackedByteArray()
	var count := int(wav.mix_rate * 0.35)
	samples.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 123
	var bass := 0.0
	for i in count:
		var t := float(i) / wav.mix_rate
		var noise := rng.randf_range(-1.0, 1.0)
		bass = lerpf(bass, noise, 0.14)
		var thump := sin(TAU * (78.0 if rifle else 122.0) * t) * exp(-34.0 * t)
		var signal_value := noise * exp(-85.0 * t) + (bass * 2.2 + thump) * exp((-14.0 if rifle else -22.0) * t)
		samples.encode_s16(i * 2, int(clampf(signal_value, -1.0, 1.0) * 30000))
	wav.data = samples
	return wav


## Golpe grave con un silbido eléctrico que cae.
static func _discharge() -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var samples := PackedByteArray()
	var count := int(wav.mix_rate * 0.6)
	samples.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var phase := 0.0
	for i in count:
		var t := float(i) / wav.mix_rate
		phase += TAU * (180.0 + 2200.0 * exp(-13.0 * t)) / wav.mix_rate
		var value := 0.55 * sin(phase) * exp(-8.0 * t) + sin(TAU * 58.0 * t) * exp(-9.0 * t) + rng.randf_range(-1.0, 1.0) * exp(-45.0 * t)
		samples.encode_s16(i * 2, int(clampf(value * 0.8, -1.0, 1.0) * 30000))
	wav.data = samples
	return wav


static func _twang(heavy: bool) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var samples := PackedByteArray()
	var count := int(wav.mix_rate * 0.3)
	samples.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var pitch := 96.0 if heavy else 148.0
	for i in count:
		var t := float(i) / wav.mix_rate
		var hum := (sin(TAU * pitch * t) + 0.5 * sin(TAU * pitch * 2.02 * t) + 0.25 * sin(TAU * pitch * 3.1 * t)) * exp(-16.0 * t)
		var snap := rng.randf_range(-1.0, 1.0) * exp((-70.0 if heavy else -110.0) * t)
		samples.encode_s16(i * 2, int(clampf(hum * 0.55 + snap * 0.8, -1.0, 1.0) * 30000))
	wav.data = samples
	return wav
