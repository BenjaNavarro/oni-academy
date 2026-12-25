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


func _glow(at: Vector3, size: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.82, 0.36)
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
