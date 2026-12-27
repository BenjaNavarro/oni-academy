extends Node3D
## Cohete: avanza en línea recta y estalla contra lo primero que toca. El daño cae
## con la distancia y las paredes lo tapan; a quien lo dispara también le llega.

const WORLD := 1
const LIFE := 5.0
## Parte del daño que llega en el borde de la explosión.
const EDGE := 0.2
## Daño propio: se puede usar cerca, pero cuesta.
const SELF_DAMAGE := 0.5

static var _boom: AudioStreamWAV

var _velocity := Vector3.ZERO
var _gun: Dictionary
var _shooter: CharacterBody3D
## Callable(objetivo) que avisa a quien disparó de que alcanzó a alguien.
var _landed: Callable
var _mask := WORLD
var _left := LIFE


func launch(shooter: CharacterBody3D, from: Vector3, to: Vector3, gun: Dictionary, mask: int, landed: Callable) -> void:
	_shooter = shooter
	_gun = gun
	_mask = mask
	_landed = landed
	top_level = true
	global_position = from
	_velocity = from.direction_to(to) * float(gun.rocket_speed)
	if absf(_velocity.normalized().y) < 0.99:
		look_at(from + _velocity)
	var body := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	var size := float(gun.get("rocket_size", 1.0))
	mesh.radius = 0.07 * size
	mesh.height = 0.42 * size
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("ffb45c")
	material.emission_enabled = true
	material.emission = Color("ff7a2a")
	material.emission_energy_multiplier = 2.5
	mesh.material = material
	body.mesh = mesh
	body.rotation.x = PI / 2.0
	add_child(body)
	var light := OmniLight3D.new()
	light.light_color = Color("ff9a3c")
	light.omni_range = 4.0
	add_child(light)


func _physics_process(delta: float) -> void:
	if _velocity == Vector3.ZERO:
		return
	_left -= delta
	var from := global_position
	var to := from + _velocity * delta
	var exclude: Array[RID] = []
	if is_instance_valid(_shooter):
		exclude.append(_shooter.get_rid())
	var query := PhysicsRayQueryParameters3D.create(from, to, _mask, exclude)
	query.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and _deflected(hit.collider, hit.position):
		return
	if not hit.is_empty():
		_explode(hit.position - _velocity.normalized() * 0.08, hit.collider)
	elif _left <= 0.0:
		_explode(to, null)
	else:
		global_position = to


## El Superreflejo lo manda de vuelta: desde ahí es de quien lo desvió.
func _deflected(target: Object, point: Vector3) -> bool:
	if not target.has_method(&"deflect_projectile"):
		return false
	# Lo propio que vuelve de un rebote solo se aparta.
	var source := _shooter if is_instance_valid(_shooter) and _shooter != target else null
	var away: Vector3 = target.deflect_projectile(_velocity.normalized(), point, float(_gun.impulse), source)
	if away == Vector3.ZERO:
		return false
	global_position = point + away * 0.1
	_turn(away, source)
	_shooter = target
	_landed = target._weapons.shot_landed.emit
	return true


func _turn(away: Vector3, _source: CharacterBody3D) -> void:
	_velocity = away * _velocity.length()
	_left = LIFE
	if absf(away.y) < 0.99:
		look_at(global_position + away)


func _explode(point: Vector3, direct: Object) -> void:
	_velocity = Vector3.ZERO
	global_position = point
	var radius := float(_gun.radius)
	var characters := get_tree().get_nodes_in_group(&"characters")
	var bodies: Array[RID] = []
	for body: CharacterBody3D in characters:
		bodies.append(body.get_rid())
	for body: CharacterBody3D in characters:
		var center := body.global_position + Vector3.UP * float(body.collision_shape.shape.height) * 0.5
		var distance := 0.0 if body == direct else maxf(0.0, point.distance_to(center) - 0.5)
		if distance >= radius or body.vitality.is_dead():
			continue
		if not get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(point, center, WORLD, bodies)).is_empty():
			continue
		var force := lerpf(1.0, EDGE, distance / radius)
		var damage := float(_gun.damage) * force * (SELF_DAMAGE if body == _shooter else 1.0)
		body.receive_blast((point.direction_to(center) + Vector3.UP * 0.4).normalized(), damage, float(_gun.impulse) * force)
		if _landed.is_valid() and is_instance_valid(_shooter):
			_landed.call(body)
	_blast_props(point, radius)
	_show_blast(radius)


## Empuja lo suelto y sacude los blancos.
func _blast_props(point: Vector3, radius: float) -> void:
	var shape := SphereShape3D.new()
	shape.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, point)
	query.collision_mask = WORLD | (1 << 1) | (1 << 4)
	var done := {}
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 32):
		var body: Node3D = hit.collider
		if done.has(body) or body is CharacterBody3D:
			continue
		done[body] = true
		if body is RigidBody3D and not body.freeze:
			var push := point.direction_to(body.global_position) + Vector3.UP * 0.5
			body.apply_central_impulse(push * float(_gun.impulse) * minf(body.mass, 6.0))
		elif body.has_method(&"take_damage"):
			body.take_damage(0.0, float(_gun.damage))


func _show_blast(radius: float) -> void:
	for child in get_children():
		child.queue_free()
	var ball := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.62, 0.22, 0.75)
	mesh.material = material
	ball.mesh = mesh
	ball.scale = Vector3.ONE * 0.3
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ball)
	var light := OmniLight3D.new()
	light.light_color = Color("ff9a3c")
	light.light_energy = 5.0
	light.omni_range = radius * 2.0
	add_child(light)
	var audio := AudioStreamPlayer3D.new()
	if _boom == null:
		_boom = _report()
	audio.stream = _boom
	audio.unit_size = 14.0
	add_child(audio)
	audio.play()
	var tween := create_tween().set_parallel()
	tween.tween_property(ball, "scale", Vector3.ONE * radius * 0.6, 0.22).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.28)
	tween.tween_property(light, "light_energy", 0.0, 0.3)
	tween.chain().tween_interval(0.6)
	tween.chain().tween_callback(queue_free)


static func _report() -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var samples := PackedByteArray()
	var count := int(wav.mix_rate * 0.8)
	samples.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var rumble := 0.0
	for i in count:
		var t := float(i) / wav.mix_rate
		rumble = lerpf(rumble, rng.randf_range(-1.0, 1.0), 0.07)
		var value := (rumble * 3.0 + sin(TAU * 48.0 * t) * 0.7) * exp(-6.0 * t)
		samples.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 30000))
	wav.data = samples
	return wav
