extends Node3D
## Deja objetos sueltos en fila al empezar: suministros, o el equipo de un mapa donde
## el personaje aparece sin nada.
## Cada entrada de `items` es id -> cantidad. Los objetos ligeros salen en una sola
## pila; los pesados, de uno en uno, para poder guardarlos con E.

const ItemPickup = preload("res://scripts/inventory/item_pickup.gd")
const Catalog = preload("res://scripts/inventory/item_catalog.gd")
## Desde este peso por unidad (kg), cada unidad sale por separado.
const SINGLE_WEIGHT := 2.0

@export var items := {&"bandage": 6, &"medkit": 1, &"pistol_ammo": 45, &"rifle_ammo": 30, &"sandbag": 3}
## Separación entre objetos, a lo largo del eje X local.
@export var spacing := 0.55
## Giro que suma cada objeto respecto al anterior (rad). Con armas largas, 0: así
## quedan paralelas y no se enciman.
@export var turn := 0.4


func _ready() -> void:
	var index := 0
	for id in items:
		var amount: int = items[id]
		var piles := [amount]
		if Catalog.weight(id) >= SINGLE_WEIGHT:
			piles.resize(amount)
			piles.fill(1)
		for pile in piles:
			var item: RigidBody3D = ItemPickup.create(id, pile)
			item.position = position + basis * Vector3(index * spacing, 0.25, 0.0)
			item.rotation.y = rotation.y + turn * index
			# Lo alto y delgado, como el escudo, sale tumbado: de canto atravesaría el suelo.
			var size: Vector3 = item.get_node("CollisionShape3D").shape.size
			if size.y > size.z * 2.0:
				item.rotation.x = -PI / 2.0
			get_parent().add_child.call_deferred(item)
			index += 1
