extends RefCounted
## Lo que hay en el suelo de la arena de armas y de la arena con bots. Solo datos, para balancear en un sitio.

const Guns = preload("res://scripts/player/weapons/gun_catalog.gd")

enum Kind { WEAPON, ARMOR, HEALTH, AMMO, GRENADE, SHIELD, MELEE, PACK, SUPPLY }

## `respawn`: segundos que tarda en volver. `heal`: vitalidad. `value`: cuánto le interesa a
## un bot. Lo que aguanta cada pieza de armadura está en armor_catalog.gd, y lo que pesa
## todo, en item_catalog.gd.
const ITEMS := {
	&"knife": {"name": "Daga", "kind": Kind.MELEE, "respawn": 8.0, "color": Color("b9c4d0"), "value": 4.0},
	&"baton": {"name": "Maza", "kind": Kind.MELEE, "respawn": 8.0, "color": Color("3f8fd1"), "value": 5.0},
	&"staff": {"name": "Montante", "kind": Kind.MELEE, "respawn": 12.0, "color": Color("8a5cc9"), "value": 7.0},
	&"quarterstaff": {"name": "Bastón", "kind": Kind.MELEE, "respawn": 10.0, "color": Color("c98a4a"), "value": 6.0},
	&"longsword": {"name": "Espada de dos manos", "kind": Kind.MELEE, "respawn": 15.0, "color": Color("d8dfe8"), "value": 8.5},
	&"luma": {"name": "Luma", "kind": Kind.MELEE, "respawn": 8.0, "color": Color("a8683a"), "value": 4.5},
	&"cleaver": {"name": "Cuchilla", "kind": Kind.MELEE, "respawn": 8.0, "color": Color("c9d4de"), "value": 5.5},
	&"vibro": {"name": "Vibrokatana", "kind": Kind.MELEE, "respawn": 25.0, "color": Color("b06bff"), "value": 10.0},
	&"hammer": {"name": "Alabarda", "kind": Kind.MELEE, "respawn": 18.0, "color": Color("e0524a"), "value": 8.0},
	&"katana": {"name": "Katana", "kind": Kind.MELEE, "respawn": 18.0, "color": Color("69f4d9"), "value": 9.0},
	# La segunda: con dos se lleva una en cada mano.
	&"pistol": {"name": "Pistola", "kind": Kind.WEAPON, "respawn": 8.0, "color": Color("9fb0bd"), "value": 1.6},
	&"shotgun": {"name": "Escopeta", "kind": Kind.WEAPON, "respawn": 8.0, "color": Color("e3863a"), "value": 6.0},
	&"smg": {"name": "Subfusil", "kind": Kind.WEAPON, "respawn": 8.0, "color": Color("e3d23a"), "value": 5.0},
	&"rifle": {"name": "Rifle", "kind": Kind.WEAPON, "respawn": 8.0, "color": Color("6fbf5a"), "value": 6.0},
	&"carbine": {"name": "Carabina", "kind": Kind.WEAPON, "respawn": 8.0, "color": Color("9fcf6a"), "value": 5.5},
	&"lever": {"name": "Carabina de palanca", "kind": Kind.WEAPON, "respawn": 8.0, "color": Color("c98a4a"), "value": 6.0},
	&"crossbow": {"name": "Ballesta", "kind": Kind.WEAPON, "respawn": 10.0, "color": Color("b58a5c"), "value": 5.5},
	&"longbow": {"name": "Arco", "kind": Kind.WEAPON, "respawn": 8.0, "color": Color("d8c49a"), "value": 4.5},
	&"launcher": {"name": "Lanzagranadas", "kind": Kind.WEAPON, "respawn": 14.0, "color": Color("e0524a"), "value": 9.0},
	&"rail": {"name": "Riel", "kind": Kind.WEAPON, "respawn": 14.0, "color": Color("69f4d9"), "value": 8.0},
	&"vest": {"name": "Chaleco", "kind": Kind.ARMOR, "respawn": 25.0, "color": Color("8fbf6a"), "value": 5.0},
	&"plate": {"name": "Coraza", "kind": Kind.ARMOR, "respawn": 30.0, "color": Color("d8a84a"), "value": 8.0},
	&"barrier": {"name": "Barrera de energía", "kind": Kind.ARMOR, "respawn": 55.0, "color": Color("7a8cff"), "value": 12.0},
	&"cap": {"name": "Casco ligero", "kind": Kind.ARMOR, "respawn": 25.0, "color": Color("8fbf6a"), "value": 3.0},
	&"bracers": {"name": "Brazales", "kind": Kind.ARMOR, "respawn": 25.0, "color": Color("8fbf6a"), "value": 2.0},
	&"kneepads": {"name": "Rodilleras", "kind": Kind.ARMOR, "respawn": 25.0, "color": Color("8fbf6a"), "value": 2.0},
	&"helm": {"name": "Yelmo", "kind": Kind.ARMOR, "respawn": 30.0, "color": Color("d8a84a"), "value": 5.0},
	&"pauldrons": {"name": "Hombreras", "kind": Kind.ARMOR, "respawn": 30.0, "color": Color("d8a84a"), "value": 3.5},
	&"greaves": {"name": "Grebas", "kind": Kind.ARMOR, "respawn": 30.0, "color": Color("d8a84a"), "value": 3.5},
	&"vial": {"name": "Ampolla", "kind": Kind.HEALTH, "respawn": 15.0, "color": Color("8fe0ff"), "value": 3.0, "heal": 20.0},
	&"medkit": {"name": "Botiquín", "kind": Kind.HEALTH, "respawn": 25.0, "color": Color("ff6f7a"), "value": 7.0, "heal": 60.0},
	&"grenades": {"name": "Granadas", "kind": Kind.GRENADE, "respawn": 15.0, "color": Color("7bbf3a"), "value": 5.0,
		"amount": 2, "limit": 4},
	&"shield": {"name": "Escudo", "kind": Kind.SHIELD, "respawn": 30.0, "color": Color("5a86c8"), "value": 6.0},
	&"riot_shield": {"name": "Escudo antidisturbios", "kind": Kind.SHIELD, "respawn": 30.0, "color": Color("8fd6ff"), "value": 6.0},
	# Un sitio de munición: la arena le va poniendo los tipos de las armas que hay en el mapa.
	&"ammo": {"name": "Munición", "kind": Kind.AMMO, "respawn": 18.0, "color": Color("b9c4d0"), "value": 3.0},
	&"pistol_ammo": {"name": "Munición de pistola", "kind": Kind.AMMO, "respawn": 18.0, "color": Color("e3d23a"), "value": 3.0},
	&"rifle_ammo": {"name": "Munición de rifle", "kind": Kind.AMMO, "respawn": 18.0, "color": Color("6fbf5a"), "value": 3.0},
	&"shells": {"name": "Cartuchos", "kind": Kind.AMMO, "respawn": 18.0, "color": Color("e3863a"), "value": 3.0},
	&"bolts": {"name": "Virotes", "kind": Kind.AMMO, "respawn": 18.0, "color": Color("b58a5c"), "value": 3.0},
	&"arrows": {"name": "Flechas", "kind": Kind.AMMO, "respawn": 18.0, "color": Color("d8c49a"), "value": 3.0},
	&"cells": {"name": "Celdas de riel", "kind": Kind.AMMO, "respawn": 18.0, "color": Color("69f4d9"), "value": 3.0},
	&"bombs": {"name": "Granadas de lanzador", "kind": Kind.AMMO, "respawn": 18.0, "color": Color("e0524a"), "value": 3.0},
	# Solo lo suelta quien lo llevaba.
	&"bandage": {"name": "Vendas", "kind": Kind.SUPPLY, "respawn": 25.0, "color": Color("eeeae0"), "value": 0.8, "amount": 2},
	# Solo con el inventario realista: suma capacidad.
	&"backpack": {"name": "Mochila", "kind": Kind.PACK, "respawn": 25.0, "color": Color("a8895c"), "value": 7.0},
}
