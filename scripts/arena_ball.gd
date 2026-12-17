extends RigidBody3D
## El balón puede rebotar contra el torso. Bajo los pies, el cilindro del
## personaje lo aplastaría contra el suelo, así que solo lo desviamos de lado.

const LAYER := 1 << 1

@onready var _shape: CollisionShape3D = $CollisionShape3D
var _probe := PhysicsShapeQueryParameters3D.new()
var _feet: Array[CharacterBody3D] = []


func _ready() -> void:
	# Consultar la posición final de los personajes antes de integrar el balón.
	process_physics_priority = 10
	_probe.shape = _shape.shape
	_probe.collision_mask = 1
	_probe.margin = 0.02


func at_feet(body: CharacterBody3D) -> bool:
	var diameter: float = 2.0 * _shape.shape.radius * _shape.global_basis.y.length()
	return global_position.y - body.global_position.y <= diameter


func _physics_process(_delta: float) -> void:
	if freeze or collision_layer == 0:
		_clear_contacts()
		return
	_probe.transform = _shape.global_transform
	var contacts: Array[CharacterBody3D] = []
	for hit in get_world_3d().direct_space_state.intersect_shape(_probe):
		var body := hit.collider as CharacterBody3D
		if not body or body in contacts:
			continue
		if body in _feet:
			contacts.append(body)
			continue
		if not at_feet(body) or body in get_collision_exceptions():
			continue
		if self in body.get_collision_exceptions():
			continue
		# Solo este par y solo mientras se superponen. El agarre administra
		# sus propias excepciones desde el lado del balón.
		body.add_collision_exception_with(self)
		contacts.append(body)
		_deflect(body)
	_clear_contacts(contacts)


func _deflect(body: CharacterBody3D) -> void:
	var normal := (global_position - body.global_position).slide(Vector3.UP).normalized()
	if normal.is_zero_approx():
		normal = -body.global_basis.z.slide(Vector3.UP).normalized()
	var travel: Vector3 = body.get_roll_direction() if body.has_method(&"get_roll_direction") else Vector3.ZERO
	if not travel.is_zero_approx():
		# Abrir la trayectoria hacia el costado más cercano para que el
		# jugador no arrastre el balón bajo el cuerpo durante toda la rodada.
		var side := travel.cross(Vector3.UP).normalized()
		if side.dot(normal) < 0.0:
			side = -side
		normal = (normal + side).normalized()
	var speed := clampf(2.0 + 0.7 * body.velocity.dot(normal) - 0.2 * body.velocity.y, 2.0, 5.0)
	var missing := speed - linear_velocity.dot(normal)
	if missing > 0.0:
		apply_central_impulse(normal * (mass * missing))


func _clear_contacts(keep: Array[CharacterBody3D] = []) -> void:
	for body in _feet:
		if is_instance_valid(body) and body not in keep:
			body.remove_collision_exception_with(self)
	_feet = keep


func _exit_tree() -> void:
	_clear_contacts()
