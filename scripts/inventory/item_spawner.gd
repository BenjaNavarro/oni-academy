extends Node3D
## Deja objetos sueltos en fila al empezar, para probar el menú de inventario.
## Cada entrada de `items` es id -> cantidad de la pila.

const ItemPickup = preload("res://scripts/inventory/item_pickup.gd")

@export var items := {&"bandage": 6, &"medkit": 1, &"pistol_ammo": 45, &"rifle_ammo": 30}
## Separación entre objetos, a lo largo del eje X local.
@export var spacing := 0.55


func _ready() -> void:
	var index := 0
	for id in items:
		var item: RigidBody3D = ItemPickup.create(id, items[id])
		item.position = position + basis * Vector3(index * spacing, 0.25, 0.0)
		item.rotation.y = rotation.y + 0.4 * index
		get_parent().add_child.call_deferred(item)
		index += 1
