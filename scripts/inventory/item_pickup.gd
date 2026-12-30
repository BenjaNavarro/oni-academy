extends "res://scripts/foot_contact_body.gd"
## Objeto suelto en el escenario: un arma lanzada, una mochila soltada o una pila
## de suministros. Con F (mano libre) o desde el menú de inventario vuelve al inventario.
## Mientras vuela, el primer golpe fuerte daña a quien pueda recibir daño.

const Catalog = preload("res://scripts/inventory/item_catalog.gd")
const Models = preload("res://scripts/inventory/item_models.gd")
const ThrownImpact = preload("res://scripts/inventory/thrown_impact.gd")
const Melee = preload("res://scripts/player/melee/melee_catalog.gd")
const PICKUP := &"pickup"
## Grupo de los objetos de inventario sueltos, para el menú.
const ITEMS := &"inventory_items"
## Capa propia: el personaje no los pisa ni choca con ellos (no los usa como suelo
## ni como escalón), pero ellos sí chocan con el mundo, los personajes y los balones.
const LAYER := 1 << 4
## Velocidad relativa mínima para que el impacto cuente (m/s).
const IMPACT_SPEED := 4.0
## Trauma por kg·m/s de impulso.
const IMPACT_TRAUMA := 0.9

var item_id: StringName
## Unidades de la pila. Al llegar a 0 el objeto deja el escenario.
var count := 1:
	set(value):
		count = value
		mass = maxf(Catalog.weight(item_id) * maxi(count, 1), 0.1)
## Munición que trae el arma, si va aparte del cargador (arenas); -1 = no cuenta.
var rounds := -1
## Las que estaban en el cargador: soltarla y recogerla no la recarga.
var loaded := -1
## Puntos que le quedan a una pieza de armadura; -1 = entera.
var points := -1.0
var _thrower: Node3D
var _armed := false


static func create(id: StringName, amount := 1) -> RigidBody3D:
	var item := new()
	item.item_id = id
	item.count = amount
	item.name = "Item_%s" % id
	item.continuous_cd = true
	item.collision_layer = LAYER
	item.collision_mask = 1 | (1 << 1) | LAYER
	item.contact_monitor = true
	item.max_contacts_reported = 4
	item.add_to_group(PICKUP)
	item.add_to_group(ITEMS)
	var material := PhysicsMaterial.new()
	material.friction = 0.7
	material.bounce = 0.15
	item.physics_material_override = material
	var model := Models.build(id)
	model.name = "Visual"
	item.add_child(model)
	# La caja de colisión envuelve las piezas del modelo.
	var bounds := Models.bounds(model)
	var shape := BoxShape3D.new()
	shape.size = bounds.size.max(Vector3.ONE * 0.05)
	var collider := CollisionShape3D.new()
	collider.name = "CollisionShape3D"
	collider.shape = shape
	collider.position = bounds.get_center()
	item.add_child(collider)
	item.body_entered.connect(item._on_body_entered)
	return item


## Lo alto y delgado (el escudo, el arco) y las armas de mano van tumbados sobre su lado más
## fino: de canto atravesarían el suelo al dejarlos, o quedarían de pie sobre la guarda.
func lay_flat() -> void:
	var size: Vector3 = $CollisionShape3D.shape.size
	if size.y <= size.z * 2.0 and not (Melee.is_weapon(item_id) and size.y > size.x * 1.6):
		return
	if size.x < size.z:
		rotation.z = PI / 2.0
	else:
		rotation.x = -PI / 2.0


## La caja puede estar girada o descentrada respecto al origen del arma.
## Usa su extremo inferior para distinguir el suelo de un impacto en el torso.
func at_feet(body: CharacterBody3D) -> bool:
	var half_size: Vector3 = _shape.shape.size * 0.5
	var half_height := _shape.global_basis.transposed().y.abs().dot(half_size)
	return _shape.global_position.y - half_height <= body.global_position.y + 0.12


func display_name() -> String:
	var label := Catalog.display_name(item_id)
	return label if count <= 1 else "%s ×%d" % [label, count]


## Quita unidades de la pila; sin unidades, deja el escenario.
func take(amount: int) -> void:
	count -= amount
	if count <= 0:
		remove_from_group(ITEMS)
		remove_from_group(PICKUP)
		queue_free()


## Sale volando sin chocar con quien lo lanza durante `grace` segundos.
func launch(thrower: PhysicsBody3D, velocity: Vector3, spin: Vector3, grace := 0.25) -> void:
	_thrower = thrower
	_armed = true
	linear_velocity = velocity
	angular_velocity = spin
	add_collision_exception_with(thrower)
	if thrower is CharacterBody3D:
		ThrownImpact.arm(self, thrower)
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
	# Los personajes los cuenta thrown_impact.gd, que también tambalea y anota.
	if body.has_method(&"take_damage") and not body.has_method(&"receive_thrown"):
		body.take_damage(mass * speed * IMPACT_TRAUMA)
