extends AnimatableBody3D
## Obstáculo móvil de la pista de derribos: gira, oscila como un péndulo o empuja.
## Se mueve de forma cinemática, así que arrastra al personaje como una pared que
## avanza. Si la parte que toca al personaje va lo bastante rápido, lo derriba
## (`knock_down`), y el ragdoll activo hace el resto. Más lento, o si solo empuja
## la cápsula, lo hace trastabillar (`receive_push`).
##
## Las piezas visibles y las colisiones son hijos de este nodo; el detector de
## golpes (un Area3D con las mismas formas, algo más grandes) se crea solo. El
## detector solo preselecciona: el golpe cuenta si el cuerpo visible (los huesos del
## esqueleto) llega a tocar el obstáculo, no la cápsula, que es más ancha.

enum Motion { SPIN, SWING, PUSH, SLIDE }

@export var motion := Motion.SPIN
## Eje local del giro o del péndulo, o dirección del empuje.
@export var axis := Vector3.UP
## SPIN: velocidad (rad/s). SWING: amplitud (rad). PUSH: recorrido (m).
## SLIDE: vaivén lateral, a cada lado del reposo (m).
@export var amount := 1.4
## Duración de un ciclo completo de SWING, PUSH y SLIDE (s).
@export var period := 2.4
## Desfase del ciclo, de 0 a 1.
@export_range(0.0, 1.0, 0.01) var phase := 0.0
## Velocidad mínima del punto de contacto que derriba (m/s).
@export var knockdown_speed := 3.0
## Multiplica la velocidad del golpe que hereda el ragdoll.
@export var knockdown_boost := 1.4
## Velocidad de avance hacia el personaje que ya lo hace trastabillar (m/s).
@export var stagger_speed := 0.8
## Margen del detector alrededor de las colisiones (m). Solo preselecciona, así
## que es generoso: incluye brazos fuera de la cápsula.
const HIT_MARGIN := 0.3
## Distancia del obstáculo a la línea de un hueso que cuenta como contacto (m):
## más o menos el grosor de un miembro.
const LIMB_RADIUS := 0.1
## Tiempo sin volver a golpear al mismo cuerpo (s).
const HIT_COOLDOWN := 0.6
## Tiempo entre dos avisos de empujón al mismo cuerpo (s).
const PUSH_COOLDOWN := 0.2
## Holgura sobre el radio de la cápsula para considerar que empuja (m).
const TOUCH_MARGIN := 0.1

var _rest: Transform3D
var _time := 0.0
var _previous: Transform3D
var _detector: Area3D
var _cooldowns := {}
var _push_cooldowns := {}


func _ready() -> void:
	sync_to_physics = false
	_rest = transform
	_previous = global_transform
	_time = phase * period
	_detector = Area3D.new()
	_detector.name = "HitDetector"
	_detector.collision_layer = 0
	_detector.collision_mask = 1
	_detector.monitorable = false
	add_child(_detector)
	for child in get_children():
		if child is CollisionShape3D and child.shape is BoxShape3D:
			var shape := BoxShape3D.new()
			shape.size = child.shape.size + Vector3.ONE * HIT_MARGIN * 2.0
			var copy := CollisionShape3D.new()
			copy.shape = shape
			copy.transform = child.transform
			_detector.add_child(copy)


func _physics_process(delta: float) -> void:
	_previous = global_transform
	_time += delta
	transform = _rest * _offset(_time)
	for cooldowns in [_cooldowns, _push_cooldowns]:
		for body in cooldowns.keys():
			cooldowns[body] -= delta
			if cooldowns[body] <= 0.0 or not is_instance_valid(body):
				cooldowns.erase(body)
	for body in _detector.get_overlapping_bodies():
		if body == self or _cooldowns.has(body) or not body.has_method(&"knock_down"):
			continue
		var contact: Variant = _contact_point(body)
		if contact != null:
			var hit := point_velocity(contact, delta)
			if hit.length() >= knockdown_speed and body.knock_down(hit * knockdown_boost + Vector3.UP * 1.5):
				_cooldowns[body] = HIT_COOLDOWN
				continue
		if _push_cooldowns.has(body) or not body.has_method(&"receive_push"):
			continue
		var push := _push_on(body, delta)
		if push.length() >= stagger_speed and body.receive_push(push):
			_push_cooldowns[body] = PUSH_COOLDOWN


## Transformación del ciclo en el instante `t`, relativa a la de reposo.
func _offset(t: float) -> Transform3D:
	var direction := axis.normalized()
	match motion:
		Motion.SPIN:
			return Transform3D(Basis(direction, amount * t), Vector3.ZERO)
		Motion.SLIDE:
			return Transform3D(Basis.IDENTITY, direction * amount * sin(TAU * t / period))
		Motion.SWING:
			return Transform3D(Basis(direction, amount * sin(TAU * t / period)), Vector3.ZERO)
		_:
			# Golpe rápido hacia fuera y vuelta lenta.
			var cycle := fposmod(t / period, 1.0)
			var out := smoothstep(0.0, 0.18, cycle) * (1.0 - smoothstep(0.45, 1.0, cycle))
			return Transform3D(Basis.IDENTITY, direction * amount * out)


## Velocidad con la que el obstáculo avanza sobre la cápsula del cuerpo (horizontal,
## hacia el cuerpo), o cero si no la toca.
func _push_on(body: Node3D, delta: float) -> Vector3:
	var collider := body.get_node_or_null(^"CollisionShape3D") as CollisionShape3D
	if collider == null or not collider.shape is CylinderShape3D:
		return Vector3.ZERO
	var s := body.global_basis.y.length()
	var reach: float = collider.shape.radius * s + TOUCH_MARGIN
	var best := Vector3.ZERO
	for child in get_children():
		if not (child is CollisionShape3D and child.shape is BoxShape3D):
			continue
		var half: Vector3 = child.shape.size * 0.5
		for height in [0.3, 0.9, 1.5]:
			var axis: Vector3 = body.global_position + Vector3.UP * height * s
			var local: Vector3 = child.global_transform.affine_inverse() * axis
			var near: Vector3 = child.global_transform * local.clamp(-half, half)
			var away := Vector3(axis.x - near.x, 0.0, axis.z - near.z)
			if away.length() > reach or absf(axis.y - near.y) > 0.3 * s:
				continue
			var velocity := point_velocity(near, delta)
			velocity.y = 0.0
			# Con el eje ya dentro de la caja no hay "hacia el cuerpo": vale su avance.
			var toward := away.normalized() if away.length() > 0.01 else velocity.normalized()
			var closing := velocity.dot(toward)
			if closing > best.length():
				best = toward * closing
	return best


## Velocidad (m/s) del punto `point` (global) como parte rígida del obstáculo.
func point_velocity(point: Vector3, delta: float) -> Vector3:
	var before: Vector3 = _previous * (global_transform.affine_inverse() * point)
	return (point - before) / maxf(delta, 0.0001)


## Punto del cuerpo visible que toca el obstáculo, o null. Con esqueleto se prueban
## los huesos (cada uno como segmento hasta su padre); sin esqueleto basta con que
## el cuerpo esté dentro del detector y se usa su centro.
func _contact_point(body: Node3D) -> Variant:
	var skeletons := body.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return body.global_position + Vector3.UP * 0.9
	var skeleton: Skeleton3D = skeletons[0]
	var to_world := skeleton.global_transform
	var points: Array[Vector3] = []
	points.resize(skeleton.get_bone_count())
	for i in points.size():
		points[i] = to_world * skeleton.get_bone_global_pose(i).origin
	for child in get_children():
		if not (child is CollisionShape3D and child.shape is BoxShape3D):
			continue
		var into_shape: Transform3D = child.global_transform.affine_inverse()
		var half: Vector3 = child.shape.size * 0.5
		for i in points.size():
			var parent := skeleton.get_bone_parent(i)
			var a := into_shape * points[i]
			var b := into_shape * points[parent] if parent >= 0 else a
			# Tres muestras por hueso bastan: los miembros miden 0,3-0,45 m.
			for t in [0.0, 0.5, 1.0]:
				var p: Vector3 = a.lerp(b, t)
				if p.distance_to(p.clamp(-half, half)) <= LIMB_RADIUS:
					return child.global_transform * p
	return null
