extends AnimatableBody3D
## El bulto de un personaje de pie para los ragdolls. Su cápsula de movimiento mide un
## metro de ancho: contra ella, un cuerpo lanzado se detenía en el aire sin llegar a
## tocarlo. Esta es estrecha como un torso, sigue la altura de la postura y solo la notan
## las piezas de ragdoll, que a su vez ignoran la cápsula (ver RagdollController).

const LAYER := 1 << 5
const RADIUS := 0.21

var _collider: CollisionShape3D
var _shape := CapsuleShape3D.new()
var _own := CollisionShape3D.new()


func setup(collider: CollisionShape3D) -> void:
	name = "BodyCore"
	_collider = collider
	collision_layer = LAYER
	collision_mask = 0
	sync_to_physics = false
	_shape.radius = RADIUS
	_own.shape = _shape
	add_child(_own)
	_follow()


## El personaje cae: desde este mismo paso, lo que se toca es su ragdoll.
func give_way() -> void:
	_own.set_deferred(&"disabled", true)


func _physics_process(_delta: float) -> void:
	_follow()


func _follow() -> void:
	var shape := _collider.shape as CylinderShape3D
	if shape == null:
		return
	if _own.disabled != _collider.disabled:
		_own.set_deferred(&"disabled", _collider.disabled)
	# La cápsula sobresale unos 20 cm por encima de la cabeza.
	var height := maxf(shape.height * 0.9, RADIUS * 2.0)
	if not is_equal_approx(_shape.height, height):
		_shape.height = height
	_own.position = Vector3(0, _collider.position.y - (shape.height - height) * 0.5, 0)
