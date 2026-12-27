extends RefCounted
## Armas de fuego. Solo datos, para balancear en un sitio.
## `long`: se toma con las dos manos, como el rifle. `auto`: dispara mientras se
## mantiene el clic. `capacity`: cargador; `reserve` y `pickup` solo valen en las arenas:
## el tope de munición y lo que da cada recogida. Allí solo recarga la pistola, salvo con el
## inventario realista, donde recargan todas. `round`: lo que pesa entonces cada bala (kg).

const GUNS := {
	&"pistol": {"capacity": 10, "interval": 0.23, "reload": 1.05, "damage": 18.0, "impulse": 3.0},
	&"rifle": {"capacity": 5, "interval": 0.68, "reload": 1.55, "damage": 38.0, "impulse": 6.0,
		"long": true, "reserve": 30, "pickup": 10, "round": 0.025},
	&"smg": {"capacity": 30, "interval": 0.095, "reload": 1.3, "damage": 9.0, "impulse": 0.9,
		"long": true, "auto": true, "spread": 0.028, "reserve": 180, "pickup": 60, "round": 0.012},
	&"shotgun": {"capacity": 6, "interval": 0.9, "reload": 1.8, "damage": 11.0, "impulse": 0.9,
		"long": true, "pellets": 8, "spread": 0.06, "reserve": 30, "pickup": 8, "round": 0.045},
	# Lanzagranadas: las granadas vuelan en arco hacia la mira, rebotan y estallan a los
	# 2 s, o al dar de lleno en alguien.
	&"launcher": {"capacity": 6, "interval": 0.75, "reload": 2.4, "damage": 70.0, "impulse": 7.0,
		"long": true, "lob": true, "contact": true, "pace": 22.0, "reach": 40.0, "radius": 3.6,
		"reserve": 24, "pickup": 6, "round": 0.23},
	&"rail": {"capacity": 4, "interval": 1.5, "reload": 2.0, "damage": 85.0, "impulse": 8.0,
		"long": true, "zoom": 1.8, "reserve": 18, "pickup": 6, "round": 0.12},
	# Redentor: un misil lento que arrasa con todo lo que hay alrededor, incluido quien lo
	# dispara si está cerca.
	&"redeemer": {"capacity": 1, "interval": 2.0, "reload": 4.0, "damage": 260.0, "impulse": 14.0,
		"long": true, "rocket_speed": 14.0, "rocket_size": 2.4, "radius": 10.0, "reserve": 3, "pickup": 1},
	# Minigun: los cañones tardan `spin` segundos en girar antes de disparar.
	&"minigun": {"capacity": 150, "interval": 0.06, "reload": 3.5, "damage": 8.0, "impulse": 0.8,
		"long": true, "auto": true, "spin": 0.6, "spread": 0.045, "reserve": 450, "pickup": 150},
}
## De mejor a peor, para elegir sola la que queda con munición.
const PRIORITY: Array[StringName] = [&"redeemer", &"launcher", &"rail", &"minigun", &"rifle", &"shotgun", &"smg", &"pistol"]


static func is_gun(id: StringName) -> bool:
	return GUNS.has(id)


static func is_long(id: StringName) -> bool:
	return GUNS.has(id) and GUNS[id].get("long", false)
