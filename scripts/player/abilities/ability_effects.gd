extends RefCounted
## Luces y sonidos de las habilidades. Nada de esto decide a quién alcanzan; sin pantalla
## no se crea nada.

const Bolt = preload("res://scripts/player/abilities/lightning_bolt.gd")
const StunArcs = preload("res://scripts/player/abilities/stun_arcs.gd")
const DazeHalo = preload("res://scripts/player/abilities/daze_halo.gd")
const Shot = preload("res://scripts/player/weapons/shot_effect.gd")

enum Sound { ZAP, HUM, VEIL, PING }
## Lo que le pasa al escudo de energía.
enum Barrier { RAISE, HIT, BREAK }

const VEIL_TIME := 0.35
const SPARK_TIME := 0.16
const WAVE_TIME := 0.32
const WAVE_GAP := 0.07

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


## Chispas por todo el cuerpo mientras un relámpago lo tiene aturdido.
static func stun(target: CharacterBody3D) -> void:
	if _muted():
		return
	var arcs := StunArcs.new()
	target.add_child(arcs)
	arcs.follow(target)


## Anillos violetas que viajan de la mano a `to`, acierte o no.
static func wave(body: Node3D, from: Vector3, to: Vector3) -> void:
	if _muted() or not body.is_inside_tree():
		return
	for i in 3:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.46
		torus.outer_radius = 0.5
		ring.mesh = torus
		var material := _glow(Color(0.72, 0.45, 1.0, 0.85))
		ring.material_override = material
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.top_level = true
		body.add_child(ring)
		# El toro mira hacia +Y: tumbarlo hacia donde viaja.
		ring.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, from.direction_to(to))) if from.distance_to(to) > 0.05 else Basis(), from)
		ring.scale = Vector3.ONE * 0.15
		var tween := ring.create_tween()
		tween.tween_interval(WAVE_GAP * i)
		tween.tween_property(ring, "global_position", to, WAVE_TIME)
		tween.parallel().tween_property(ring, "scale", Vector3.ONE * 1.5, WAVE_TIME)
		tween.parallel().tween_property(material, "albedo_color:a", 0.0, WAVE_TIME).set_ease(Tween.EASE_IN)
		tween.tween_callback(ring.queue_free)
	_play(body, Sound.HUM, 1.35, from, -10.0)


static func _glow(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_color = color
	return material


## Aros que se quedan atrás al salir disparado hacia `direction`.
static func burst(body: Node3D, direction: Vector3) -> void:
	if _muted() or not body.is_inside_tree():
		return
	for i in 2:
		_hoop(body, direction, Color(1.0, 0.72, 0.38, 0.9), 0.35, 1.9 - 0.7 * i, 0.30 + 0.08 * i)
	_play(body, Sound.VEIL, 2.1, body.global_position + Vector3.UP, -4.0)


## La estela mientras dura.
static func wake(body: Node3D, direction: Vector3) -> void:
	if not _muted() and body.is_inside_tree():
		_hoop(body, direction, Color(1.0, 0.72, 0.38, 0.45), 0.75, 0.30, 0.28)


static func _hoop(body: Node3D, direction: Vector3, color: Color, from: float, to: float, time: float) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.47
	torus.outer_radius = 0.5
	ring.mesh = torus
	var material := _glow(color)
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.top_level = true
	body.add_child(ring)
	ring.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, direction)) if direction.y > -0.99 else Basis(), body.global_position + Vector3.UP)
	ring.scale = Vector3.ONE * from
	var tween := ring.create_tween().set_parallel()
	tween.tween_property(ring, "scale", Vector3.ONE * to, time).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.0, time)
	tween.chain().tween_callback(ring.queue_free)


## Al empezar a curarse y, más flojo (`soft`), mientras dura.
static func heal(body: Node3D, soft := false) -> void:
	if _muted() or not body.is_inside_tree():
		return
	_ring(body, true, Color(0.35, 1.0, 0.25, 0.45 if soft else 0.95))
	_play(body, Sound.VEIL, 1.6 if soft else 1.45, body.global_position + Vector3.UP, -17.0 if soft else -8.0)


## Un aro que sube al hacerse invisible y baja al volver.
static func veil(body: Node3D, hiding: bool) -> void:
	if _muted() or not body.is_inside_tree():
		return
	_ring(body, hiding, Color(0.50, 0.95, 0.87, 0.9))
	_play(body, Sound.VEIL, 1.15 if hiding else 0.8, body.global_position + Vector3.UP, -8.0)


## El escudo de energía: se abre, para algo o se deshace.
static func barrier(body: Node3D, what: Barrier) -> void:
	if _muted() or not body.is_inside_tree():
		return
	var point := body.global_position + Vector3.UP * 1.2
	match what:
		Barrier.RAISE:
			_play(body, Sound.HUM, 2.2, point, -15.0)
		Barrier.HIT:
			_play(body, Sound.PING, randf_range(0.42, 0.5), point, -7.0)
		Barrier.BREAK:
			_play(body, Sound.ZAP, 0.7, point, -7.0)
			_ring(body, false, Color(0.45, 0.60, 1.0, 0.9))


## Destello y silbido donde el Superreflejo desvía algo.
static func deflect(body: Node3D, point: Vector3) -> void:
	if _muted() or not body.is_inside_tree():
		return
	var spark := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	spark.mesh = ball
	var material := _glow(Color(1.0, 0.60, 0.76, 0.9))
	spark.material_override = material
	spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spark.top_level = true
	body.add_child(spark)
	spark.global_position = point
	spark.scale = Vector3.ONE * 0.08
	var tween := spark.create_tween().set_parallel()
	tween.tween_property(spark, "scale", Vector3.ONE * 0.45, SPARK_TIME).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.0, SPARK_TIME)
	tween.chain().tween_callback(spark.queue_free)
	_play(body, Sound.PING, randf_range(0.92, 1.12), point, -8.0)


## La bala apartada se pierde a lo lejos.
static func ricochet(body: Node3D, point: Vector3, away: Vector3) -> void:
	if _muted() or not body.is_inside_tree():
		return
	var trail := Shot.new()
	body.add_child(trail)
	trail.play_shot(point, point + away * 12.0, false, false, true)


static func _ring(body: Node3D, hiding: bool, color: Color) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.48
	torus.outer_radius = 0.52
	ring.mesh = torus
	var material := _glow(color)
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
	var length: float = [0.45, 0.9, 0.5, 0.4][sound]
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
			Sound.PING:
				# Rebote metálico que baja de tono al alejarse.
				value = sin(TAU * (2300.0 * t - 1500.0 * t * t)) * 0.5 * exp(-11.0 * t) + noise * exp(-120.0 * t)
		samples.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 30000))
	wav.data = samples
	return wav
