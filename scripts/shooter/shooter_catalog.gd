extends RefCounted
## Lo que hay en el suelo de la arena de armas y de la arena con bots. Solo datos, para balancear en un sitio.

const Guns = preload("res://scripts/player/weapons/gun_catalog.gd")

enum Kind { WEAPON, ARMOR, HEALTH, AMMO, GRENADE, SHIELD, MELEE, PACK }

## `respawn`: segundos que tarda en volver. `armor`: puntos. `absorb`: parte del daño
## de balas y explosiones que detiene mientras quedan puntos. `heal`: vitalidad.
## `value`: cuánto le interesa a un bot. `weight`: lo que pesa puesto un blindaje (kg), solo
## con el inventario realista; lo demás pesa lo que diga item_catalog.gd.
const ITEMS := {
	&"knife": {"name": "Daga", "kind": Kind.MELEE, "respawn": 8.0, "color": Color("b9c4d0"), "value": 4.0},
	&"baton": {"name": "Maza", "kind": Kind.MELEE, "respawn": 8.0, "color": Color("3f8fd1"), "value": 5.0},
	&"staff": {"name": "Montante", "kind": Kind.MELEE, "respawn": 12.0, "color": Color("8a5cc9"), "value": 7.0},
	&"hammer": {"name": "Alabarda", "kind": Kind.MELEE, "respawn": 18.0, "color": Color("e0524a"), "value": 8.0},
	&"katana": {"name": "Katana", "kind": Kind.MELEE, "respawn": 18.0, "color": Color("69f4d9"), "value": 9.0},
	&"shotgun": {"name": "Escopeta", "kind": Kind.WEAPON, "respawn": 8.0, "color": Color("e3863a"), "value": 6.0},
	&"smg": {"name": "Subfusil", "kind": Kind.WEAPON, "respawn": 8.0, "color": Color("e3d23a"), "value": 5.0},
	&"rifle": {"name": "Rifle", "kind": Kind.WEAPON, "respawn": 8.0, "color": Color("6fbf5a"), "value": 6.0},
	&"launcher": {"name": "Lanzagranadas", "kind": Kind.WEAPON, "respawn": 14.0, "color": Color("e0524a"), "value": 9.0},
	&"rail": {"name": "Riel", "kind": Kind.WEAPON, "respawn": 14.0, "color": Color("69f4d9"), "value": 8.0},
	&"vest": {"name": "Chaleco", "kind": Kind.ARMOR, "respawn": 25.0, "color": Color("8fbf6a"), "value": 5.0,
		"armor": 50.0, "absorb": 0.5, "weight": 3.0},
	&"plate": {"name": "Coraza", "kind": Kind.ARMOR, "respawn": 30.0, "color": Color("d8a84a"), "value": 8.0,
		"armor": 100.0, "absorb": 0.7, "weight": 8.0},
	&"barrier": {"name": "Barrera de energía", "kind": Kind.ARMOR, "respawn": 55.0, "color": Color("7a8cff"), "value": 12.0,
		"armor": 150.0, "absorb": 1.0, "weight": 1.5},
	&"vial": {"name": "Ampolla", "kind": Kind.HEALTH, "respawn": 15.0, "color": Color("8fe0ff"), "value": 3.0, "heal": 20.0},
	&"medkit": {"name": "Botiquín", "kind": Kind.HEALTH, "respawn": 25.0, "color": Color("ff6f7a"), "value": 7.0, "heal": 60.0},
	&"grenades": {"name": "Granadas", "kind": Kind.GRENADE, "respawn": 15.0, "color": Color("7bbf3a"), "value": 5.0,
		"amount": 2, "limit": 4},
	&"shield": {"name": "Escudo", "kind": Kind.SHIELD, "respawn": 30.0, "color": Color("5a86c8"), "value": 6.0},
	&"ammo": {"name": "Munición", "kind": Kind.AMMO, "respawn": 18.0, "color": Color("b9c4d0"), "value": 3.0},
	# Solo con el inventario realista: suma capacidad.
	&"backpack": {"name": "Mochila", "kind": Kind.PACK, "respawn": 25.0, "color": Color("a8895c"), "value": 7.0},
}
