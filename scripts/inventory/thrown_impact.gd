extends Node
## Acompaña a un objeto recién lanzado: el primer personaje que toque con velocidad
## recibe el golpe. Vale para balones, cajas, armas y lo lanzado con telequinesis.

const NAME := "ThrownImpact"
## Velocidad mínima relativa para que el golpe cuente (m/s).
const SPEED := 4.0
## Segundos que sigue siendo peligroso: alcanza para un rebote.
const LIFE := 2.5

var _thrower: CharacterBody3D
var _velocity := Vector3.ZERO
var _left := LIFE


static func arm(item: RigidBody3D, thrower: CharacterBody3D) -> void:
	var old := item.get_node_or_null(NAME)
	if old:
		old.free()
	var watch: Node = new()
	watch.name = NAME
	watch._thrower = thrower
	item.add_child(watch)


func _ready() -> void:
	var item := get_parent() as RigidBody3D
	item.contact_monitor = true
	item.max_contacts_reported = maxi(item.max_contacts_reported, 4)
	item.body_entered.connect(_on_body_entered)
	_velocity = item.linear_velocity


func _physics_process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		queue_free()
		return
	# La velocidad de antes del choque.
	_velocity = (get_parent() as RigidBody3D).linear_velocity


func _on_body_entered(body: Node) -> void:
	if is_queued_for_deletion() or body == _thrower or not body.has_method(&"receive_thrown"):
		return
	var item := get_parent() as RigidBody3D
	var relative: Vector3 = _velocity - body.velocity
	if relative.length() < SPEED or relative.dot(body.global_position + Vector3.UP - item.global_position) <= 0.0:
		return
	var thrower := _thrower if is_instance_valid(_thrower) else null
	var away: Vector3 = body.deflect_projectile(relative.normalized(), item.global_position, item.mass * relative.length(), thrower)
	if away != Vector3.ZERO:
		# Desviado, sigue siendo peligroso, ahora para los demás.
		item.linear_velocity = away * relative.length()
		_velocity = item.linear_velocity
		_thrower = body
		_left = LIFE
		return
	queue_free()
	body.receive_thrown(relative.normalized(), item.mass, relative.length())
	if thrower:
		thrower._weapons.shot_landed.emit(body)
