@tool
extends RigidBody3D
## Contenedor grande con ruedas: no se puede recoger, solo empujar o arrastrar. El
## jugador lo empuja al caminar contra una de sus caras, o agarra un asa con F y tira
## de él (ver push_action.gd). Las ruedas no se simulan: el cuerpo desliza con poca
## fricción y frena solo al soltarlo. Rodando no vuelca; en el aire o apoyado sobre
## alguien cae y se inclina como cualquier caja, con el peso abajo para que vuelva a
## sus ruedas.
## El modelo y la colisión se construyen en código, también en el editor.

## Grupo que reconoce el jugador para empujar en vez de chocar.
const GROUP := &"pushable"

const BODY := Color("2f6b4a")
const BODY_DARK := Color("234f37")
const LID := Color("1f3a2a")
const METAL := Color("6b737d")
const RUBBER := Color("1b1d21")

## Ancho, alto y fondo de la caja, sin ruedas (m).
@export var size := Vector3(1.8, 1.2, 1.1):
	set(value):
		size = value
		_rebuild()
## Altura de las ruedas bajo la caja (m).
const WHEEL_HEIGHT := 0.14
## Freno (1/s) al rodar y en el aire, y del giro.
const ROLL_DAMP := Vector2(2.5, 4.0)
const AIR_DAMP := Vector2(0.05, 0.6)
## Tiempo sin tocar el suelo a partir del cual deja de rodar (s).
const AIRBORNE_TIME := 0.08
## Inclinación con la que vuelve a estar sobre sus ruedas (rad).
const LEVEL := 0.05
## Fuerza con la que se endereza (rad/s²) mientras lo sostiene la telequinesis.
const LEVEL_PULL := 14.0

## Sobre sus ruedas: rueda sin volcar.
var rolling := true
var _airborne := 0.0


func _ready() -> void:
	add_to_group(GROUP)
	if mass == 1.0:
		mass = 90.0
	_set_rolling(true)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, WHEEL_HEIGHT + size.y * 0.25, 0)
	can_sleep = true
	if physics_material_override == null:
		var surface := PhysicsMaterial.new()
		# Ruedas: sin rozamiento (en un suelo de triángulos, el roce frena más un
		# lado que otro y lo hace girar). Frena por amortiguación, como rodando.
		surface.friction = 0.0
		physics_material_override = surface
	_rebuild()


func _set_rolling(on: bool) -> void:
	rolling = on
	axis_lock_angular_x = on
	axis_lock_angular_z = on
	linear_damp = ROLL_DAMP.x if on else AIR_DAMP.x
	if not is_in_group(&"telekinesis_held"):
		angular_damp = ROLL_DAMP.y if on else AIR_DAMP.y


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if Engine.is_editor_hint():
		return
	var grounded := false
	for i in state.get_contact_count():
		var other := state.get_contact_collider_object(i)
		# Vale cualquier escenario (también CSG), pero no otro objeto ni una persona.
		if state.get_contact_local_normal(i).y > 0.8 and not (other is RigidBody3D or other is CharacterBody3D):
			grounded = true
	_airborne = 0.0 if grounded else _airborne + state.step
	var up := state.transform.basis.y.normalized()
	var tilt := up.angle_to(Vector3.UP)
	if rolling:
		if _airborne > AIRBORNE_TIME:
			_set_rolling.call_deferred(false)
	elif grounded and tilt < LEVEL and state.angular_velocity.length() < 1.0:
		# Asentado: terminar de nivelarlo y volver a rodar.
		state.transform.basis = Basis(Quaternion(up, Vector3.UP)) * state.transform.basis if tilt > 0.0001 else state.transform.basis
		_set_rolling.call_deferred(true)
	if is_in_group(&"telekinesis_held") and tilt > 0.01:
		state.angular_velocity += up.cross(Vector3.UP).normalized() * tilt * LEVEL_PULL * state.step


func _rebuild() -> void:
	if not is_inside_tree():
		return
	for child in get_children():
		if child.has_meta(&"generated"):
			remove_child(child)
			child.queue_free()
	var bottom := WHEEL_HEIGHT
	var center := Vector3(0, bottom + size.y * 0.5, 0)
	var shape := BoxShape3D.new()
	# La colisión llega al suelo: las ruedas son solo visuales.
	shape.size = Vector3(size.x, size.y + bottom, size.z)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = Vector3(0, (size.y + bottom) * 0.5, 0)
	_add(collider)
	_box(size, center, BODY)
	# Refuerzos verticales en las caras largas y un borde bajo la tapa.
	for x in [-0.33, 0.33]:
		for z in [-1.0, 1.0]:
			_box(Vector3(0.08, size.y - 0.1, 0.03), Vector3(x * size.x, center.y, z * (size.z * 0.5 + 0.015)), BODY_DARK)
	_box(Vector3(size.x + 0.06, 0.07, size.z + 0.06), Vector3(0, bottom + size.y - 0.035, 0), BODY_DARK)
	# Tapa en dos mitades, algo inclinada hacia delante.
	for x in [-0.25, 0.25]:
		var lid := _box(Vector3(size.x * 0.5 - 0.02, 0.05, size.z + 0.1), Vector3(x * size.x, bottom + size.y + 0.04, 0), LID)
		lid.rotation.x = -0.06
	# Barras de empuje en las dos caras largas y asas en los costados (ver handles()).
	for z in [-1.0, 1.0]:
		_box(Vector3(size.x * 0.7, 0.05, 0.05), Vector3(0, bottom + size.y - 0.18, z * (size.z * 0.5 + 0.1)), METAL)
		for x in [-0.32, 0.32]:
			_box(Vector3(0.05, 0.05, 0.1), Vector3(x * size.x, bottom + size.y - 0.18, z * (size.z * 0.5 + 0.05)), METAL)
	for x in [-1.0, 1.0]:
		_box(Vector3(0.05, 0.05, size.z * 0.5), Vector3(x * (size.x * 0.5 + 0.05), bottom + size.y * 0.6, 0), METAL)
	# Cuatro ruedas.
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			var wheel := MeshInstance3D.new()
			var mesh := CylinderMesh.new()
			mesh.top_radius = WHEEL_HEIGHT * 0.5
			mesh.bottom_radius = WHEEL_HEIGHT * 0.5
			mesh.height = 0.07
			mesh.material = _material(RUBBER)
			wheel.mesh = mesh
			wheel.rotation.z = PI * 0.5
			wheel.position = Vector3(x * (size.x * 0.5 - 0.15), WHEEL_HEIGHT * 0.5, z * (size.z * 0.5 - 0.15))
			_add(wheel)


## Asas para agarrar con F (espacio local): centro, normal hacia fuera y medio ancho
## entre las manos. Coinciden con las barras del modelo.
func handles() -> Array:
	var bar_y := WHEEL_HEIGHT + size.y - 0.18
	var side_y := WHEEL_HEIGHT + size.y * 0.6
	return [
		{"point": Vector3(0, bar_y, size.z * 0.5 + 0.1), "normal": Vector3.BACK, "spread": 0.24},
		{"point": Vector3(0, bar_y, -size.z * 0.5 - 0.1), "normal": Vector3.FORWARD, "spread": 0.24},
		{"point": Vector3(size.x * 0.5 + 0.05, side_y, 0), "normal": Vector3.RIGHT, "spread": 0.16},
		{"point": Vector3(-size.x * 0.5 - 0.05, side_y, 0), "normal": Vector3.LEFT, "spread": 0.16},
	]


func _box(box_size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = box_size
	mesh.material = _material(color)
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	_add(part)
	return part


func _add(node: Node3D) -> void:
	node.set_meta(&"generated", true)
	add_child(node)


static var _materials := {}


static func _material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.7
		_materials[color] = mat
	return _materials[color]
