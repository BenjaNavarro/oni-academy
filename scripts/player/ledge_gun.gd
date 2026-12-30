extends RefCounted
## Colgado con un arma de fuego de una mano: una mano se queda en el borde y la otra
## apunta. El cuerpo gira con la mira y, mirando hacia la pared, hay que auparse para
## asomar el cañón por encima del borde.
const Guns := preload("res://scripts/player/weapons/gun_catalog.gd")
const Ledge := preload("res://scripts/player/ledge_traversal.gd")
const Weapons := preload("res://scripts/player/weapons/weapon_controller.gd")

## Cuánto gira desde la pared hacia el lado del arma y hacia el de la mano que sujeta.
const TURN_OPEN := deg_to_rad(165.0)
const TURN_CROSS := deg_to_rad(80.0)
## Hasta aquí se considera que mira a la pared, y a partir de TUCK_END ya no.
const TUCK_START := deg_to_rad(80.0)
const TUCK_END := deg_to_rad(110.0)
## Entre estos giros la cámara pasa de ir detrás a arrimarse al hombro.
const CAMERA_START := deg_to_rad(75.0)
const CAMERA_END := deg_to_rad(125.0)
## Lo que sube al asomarse (m) y a qué velocidad (m/s).
const PEEK_LIFT := 0.55
const PEEK_SPEED := 1.9
## Segundos que sigue asomado tras el último disparo o al dejar de apuntar.
const PEEK_HOLD := 0.35
## Desplazarse con una sola mano es más lento.
const SHIMMY_FACTOR := 0.7

var active := false
## 0 = la mira va hacia la pared; 1 = de espaldas a ella. La cámara se arrima al hombro.
var away := 0.0
## 0 = colgado con el brazo estirado; 1 = aupado, asomando sobre el borde.
var peek := 0.0
var _peek_left := 0.0
var _body: CharacterBody3D
var _ledge: Ledge
var _weapons: Weapons


func setup(body: CharacterBody3D, ledge: Ledge, weapons: Weapons) -> void:
	_body = body
	_ledge = ledge
	_weapons = weapons


static func fits(weapon: StringName) -> bool:
	return Guns.is_gun(weapon) and not Guns.is_long(weapon)


## Rumbo del cuerpo cuando mira de frente a la pared.
func wall_yaw() -> float:
	var normal := _ledge._ledge_normal
	return atan2(normal.x, normal.z)


## Cuánto se ha girado desde la pared; positivo hacia la izquierda.
func turned() -> float:
	return wrapf(_body.global_rotation.y - wall_yaw(), -PI, PI)


## Lo que queda de un giro del ratón dentro de lo que permite el brazo.
func limit_yaw(yaw: float, side: int) -> float:
	var from := turned()
	var low := -TURN_OPEN if side > 0 else -TURN_CROSS
	var high := TURN_CROSS if side > 0 else TURN_OPEN
	# Al cambiar de mano puede quedar fuera del margen: desde ahí solo se vuelve.
	return clampf(from + yaw, minf(low, from), maxf(high, from)) - from


## A y D siguen la pantalla: de espaldas a la pared se invierten.
func steer(lateral: float) -> float:
	if not active:
		return lateral
	return lateral * SHIMMY_FACTOR * (-1.0 if cos(turned()) < -0.1 else 1.0)


func update(delta: float, enabled: bool) -> void:
	active = enabled
	_weapons.sight_from_body = active
	if not active:
		# `away` se conserva: la cámara se despega desde donde estaba.
		peek = 0.0
		_peek_left = 0.0
		_weapons.pose.tuck = 0.0
		return
	var facing_wall := 1.0 - smoothstep(TUCK_START, TUCK_END, absf(turned()))
	away = smoothstep(CAMERA_START, CAMERA_END, absf(turned()))
	_peek_left = maxf(0.0, _peek_left - delta)
	if facing_wall >= 0.5 and _weapons.wants_to_shoot():
		_peek_left = PEEK_HOLD
	_ledge.set_lift(PEEK_LIFT if _peek_left > 0.0 else 0.0, PEEK_SPEED * delta)
	peek = _ledge.lift / PEEK_LIFT
	# Sin asomarse, de cara a la pared el arma se baja junto a la cadera.
	_weapons.pose.tuck = facing_wall * (1.0 - smoothstep(0.35, 1.0, peek))
