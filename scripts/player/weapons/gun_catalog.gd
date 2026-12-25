extends RefCounted
## Armas de fuego. Solo datos, para balancear en un sitio.
## `long`: se toma con las dos manos, como el rifle. `auto`: dispara mientras se
## mantiene el clic. `capacity`: cargador; `reserve` y `pickup` solo valen en la arena
## de armas, donde no se recarga: el tope de munición y lo que da cada recogida.

const GUNS := {
	&"pistol": {"capacity": 10, "interval": 0.23, "reload": 1.05, "damage": 18.0, "impulse": 3.0},
	&"rifle": {"capacity": 5, "interval": 0.68, "reload": 1.55, "damage": 38.0, "impulse": 6.0,
		"long": true, "reserve": 30, "pickup": 10},
	&"smg": {"capacity": 30, "interval": 0.095, "reload": 1.3, "damage": 9.0, "impulse": 0.9,
		"long": true, "auto": true, "spread": 0.028, "reserve": 180, "pickup": 60},
	&"shotgun": {"capacity": 6, "interval": 0.9, "reload": 1.8, "damage": 11.0, "impulse": 0.9,
		"long": true, "pellets": 8, "spread": 0.06, "reserve": 30, "pickup": 8},
	&"launcher": {"capacity": 4, "interval": 1.05, "reload": 2.0, "damage": 95.0, "impulse": 9.0,
		"long": true, "rocket_speed": 24.0, "radius": 4.2, "reserve": 18, "pickup": 6},
	&"rail": {"capacity": 4, "interval": 1.5, "reload": 2.0, "damage": 85.0, "impulse": 8.0,
		"long": true, "zoom": 1.8, "reserve": 18, "pickup": 6},
}
## De mejor a peor, para elegir sola la que queda con munición.
const PRIORITY: Array[StringName] = [&"launcher", &"rail", &"rifle", &"shotgun", &"smg", &"pistol"]


static func is_gun(id: StringName) -> bool:
	return GUNS.has(id)


static func is_long(id: StringName) -> bool:
	return GUNS.has(id) and GUNS[id].get("long", false)
