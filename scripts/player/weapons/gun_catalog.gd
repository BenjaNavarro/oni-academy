extends RefCounted
## Armas de fuego. Solo datos, para balancear en un sitio.
## `long`: se toma con las dos manos, como el rifle. `auto`: dispara mientras se
## mantiene el clic. `capacity`: cargador; `reserve` y `pickup` solo valen en las arenas:
## el tope de munición y lo que da cada recogida. Allí solo recarga la pistola, salvo con el
## inventario realista, donde recargan todas. `round`: lo que pesa entonces cada bala (kg).
## `arrow`: dispara algo que vuela y cae, a `pace` m/s (ver arrow.gd). `draw`: se tensa
## manteniendo el clic esos segundos y sale al soltar. `charge`: lo mismo, pero lo que carga
## son las bobinas; `least` es la carga mínima para que salga. `single`: cabe en una mano, y entonces
## se abre y salta `single` veces más. `ammo`: la munición que gasta, un id de item_catalog.gd.

## Parte de la gravedad con que caen flechas y virotes.
const ARROW_DROP := 0.6

const GUNS := {
	&"pistol": {"ammo": &"pistol_ammo", "capacity": 10, "interval": 0.23, "reload": 1.05, "damage": 18.0, "impulse": 3.0},
	&"rifle": {"ammo": &"rifle_ammo", "capacity": 5, "interval": 0.68, "reload": 1.55, "damage": 38.0, "impulse": 6.0,
		"long": true, "reserve": 30, "pickup": 10, "round": 0.025},
	&"smg": {"ammo": &"pistol_ammo", "capacity": 30, "interval": 0.095, "reload": 1.3, "damage": 9.0, "impulse": 0.9,
		"long": true, "auto": true, "single": 2.6, "spread": 0.028, "reserve": 180, "pickup": 60, "round": 0.012},
	# Corta y viva: menos golpe que el rifle, pero no da tregua.
	&"carbine": {"ammo": &"rifle_ammo", "capacity": 12, "interval": 0.2, "reload": 1.35, "damage": 21.0, "impulse": 2.6,
		"long": true, "spread": 0.006, "reserve": 72, "pickup": 24, "round": 0.015},
	# De palanca: cada tiro pide su tiempo, y duele casi como el rifle.
	&"lever": {"ammo": &"rifle_ammo", "capacity": 8, "interval": 0.5, "reload": 1.9, "damage": 32.0, "impulse": 5.0,
		"long": true, "reserve": 40, "pickup": 12, "round": 0.022},
	# Un virote rápido y seco, y a volver a montarla: casi todo el intervalo es tirar de la cuerda.
	&"crossbow": {"ammo": &"bolts", "capacity": 6, "interval": 1.35, "reload": 1.7, "damage": 64.0, "impulse": 6.0,
		"long": true, "arrow": true, "pace": 52.0, "length": 0.42, "zoom": 1.25, "reserve": 20, "pickup": 6, "round": 0.05},
	# Cuanto más se tensa, más lejos, más recta y más fuerte sale.
	&"longbow": {"ammo": &"arrows", "capacity": 12, "interval": 0.42, "reload": 1.6, "damage": 58.0, "impulse": 5.0,
		"long": true, "arrow": true, "draw": 0.8, "pace": 46.0, "length": 0.72, "zoom": 1.2, "reserve": 36, "pickup": 12, "round": 0.03},
	&"shotgun": {"ammo": &"shells", "capacity": 6, "interval": 0.9, "reload": 1.8, "damage": 11.0, "impulse": 0.9,
		"long": true, "pellets": 8, "spread": 0.06, "reserve": 30, "pickup": 8, "round": 0.045},
	# Lanzagranadas: las granadas vuelan en arco hacia la mira, rebotan y estallan a los
	# 2 s, o al dar de lleno en alguien.
	&"launcher": {"ammo": &"bombs", "capacity": 6, "interval": 0.75, "reload": 2.4, "damage": 70.0, "impulse": 7.0,
		"long": true, "lob": true, "contact": true, "pace": 22.0, "reach": 40.0, "radius": 3.6,
		"reserve": 24, "pickup": 6, "round": 0.23},
	# Riel: hay que cargarlo, y a media carga pega mucho menos.
	&"rail": {"ammo": &"cells", "capacity": 4, "interval": 0.9, "reload": 2.0, "damage": 115.0, "impulse": 11.0,
		"long": true, "charge": 1.1, "least": 0.4, "zoom": 1.8, "reserve": 18, "pickup": 6, "round": 0.12},
	# Redentor: un misil lento que arrasa con todo lo que hay alrededor, incluido quien lo
	# dispara si está cerca.
	&"redeemer": {"ammo": &"missiles", "capacity": 1, "interval": 2.0, "reload": 4.0, "damage": 260.0, "impulse": 14.0,
		"long": true, "breech": true, "rocket_speed": 14.0, "rocket_size": 2.4, "radius": 10.0, "reserve": 3, "pickup": 1},
	# Minigun: los cañones tardan `spin` segundos en girar antes de disparar.
	&"minigun": {"ammo": &"belt", "capacity": 150, "interval": 0.06, "reload": 3.5, "damage": 8.0, "impulse": 0.8,
		"long": true, "hip": true, "auto": true, "spin": 0.6, "spread": 0.045, "reserve": 450, "pickup": 150},
}
## De mejor a peor, para elegir sola la que queda con munición.
const PRIORITY: Array[StringName] = [&"redeemer", &"launcher", &"rail", &"minigun", &"rifle", &"lever", &"carbine", &"shotgun", &"crossbow", &"smg", &"longbow", &"pistol"]


static func ammo_of(id: StringName) -> StringName:
	return GUNS[id].ammo


static func is_gun(id: StringName) -> bool:
	return GUNS.has(id)


## Se lleva colgando de las dos manos, a la altura de la cadera, también al apuntar.
static func is_hip(id: StringName) -> bool:
	return GUNS.has(id) and GUNS[id].get("hip", false)


## Se tensa manteniendo el clic.
static func is_drawn(id: StringName) -> bool:
	return GUNS.has(id) and GUNS[id].has("draw")


## Segundos de clic mantenido hasta tenerla a tope, sea cuerda o bobina; 0, dispara al pulsar.
static func charge_time(id: StringName) -> float:
	return float(GUNS[id].get("draw", GUNS[id].get("charge", 0.0))) if GUNS.has(id) else 0.0


## De las largas, la que también se puede llevar en una mano.
static func is_single(id: StringName) -> bool:
	return GUNS.has(id) and GUNS[id].has("single")


static func is_long(id: StringName) -> bool:
	return GUNS.has(id) and GUNS[id].get("long", false)
