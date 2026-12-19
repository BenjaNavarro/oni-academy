extends RigidBody3D
## Arma suelta en el escenario. Se lanza desde el inventario y vuelve a él con E.
## Mientras vuela, el primer golpe fuerte daña a quien pueda recibir daño.

const Catalog = preload("res://scripts/inventory/item_catalog.gd")
const Model = preload("res://scripts/player/weapons/weapon_model.gd")
const PICKUP := &"pickup"
## Velocidad relativa mínima para que el impacto cuente (m/s).
const IMPACT_SPEED := 4.0
## Trauma por kg·m/s de impulso.
const IMPACT_TRAUMA := 0.9

var item_id: StringName
var _thrower: Node3D
var _armed := false


static func create(id: StringName) -> RigidBody3D:
	var item := new()
	item.item_id = id
	item.name = "Thrown_%s" % id
	item.mass = maxf(Catalog.weight(id), 0.1)
	item.continuous_cd = true
	item.contact_monitor = true
	item.max_contacts_reported = 4
	item.add_to_group(PICKUP)
	var material := PhysicsMaterial.new()
	material.friction = 0.7
	material.bounce = 0.15
	item.physics_material_override = material
	var model := Model.new()
	model.name = "Visual"
	item.add_child(model)
	model.build(id)
	# La caja de colisión envuelve las piezas del modelo.
	var bounds := AABB()
	var first := true
	for part in model.get_children():
		if part is MeshInstance3D:
			var box: AABB = part.transform * part.mesh.get_aabb()
			bounds = box if first else bounds.merge(box)
			first = false
	var shape := BoxShape3D.new()
	shape.size = bounds.size.max(Vector3.ONE * 0.05)
	var collider := CollisionShape3D.new()
	collider.name = "CollisionShape3D"
	collider.shape = shape
	collider.position = bounds.get_center()
	item.add_child(collider)
	item.body_entered.connect(item._on_body_entered)
	return item


## Sale volando sin chocar con quien lo lanza durante `grace` segundos.
func launch(thrower: PhysicsBody3D, velocity: Vector3, spin: Vector3, grace := 0.25) -> void:
	_thrower = thrower
	_armed = true
	linear_velocity = velocity
	angular_velocity = spin
	add_collision_exception_with(thrower)
	get_tree().create_timer(grace, false, true).timeout.connect(func() -> void:
		if is_instance_valid(thrower) and is_instance_valid(self):
			remove_collision_exception_with(thrower))


func _on_body_entered(body: Node) -> void:
	if not _armed or body == _thrower:
		return
	var speed := linear_velocity.length()
	if body is PhysicsBody3D and "velocity" in body:
		speed = (linear_velocity - body.velocity).length()
	if speed < IMPACT_SPEED:
		_armed = false
		return
	_armed = false
	if body.has_method(&"take_damage"):
		body.take_damage(mass * speed * IMPACT_TRAUMA)
