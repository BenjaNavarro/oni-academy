extends RefCounted
## El agarre del ogro: con R alarga una mano, levanta por el pecho a quien pille delante y lo
## lanza hacia donde mira. El clic mantenido mide la fuerza y soltarlo lanza. Puede fallar dos
## veces: la mano, si el rival se aparta a tiempo, y el tiro. Se le quita rompiéndole la
## postura, derribándolo o esperando: no lo sostiene para siempre.
##
## El rival pasa a ragdoll, como con la telequinesis, y vuela con las reglas de siempre.

const Melee = preload("res://scripts/player/melee/melee_catalog.gd")
const Guard = preload("res://scripts/player/melee/melee_guard.gd")
const Audio = preload("res://scripts/player/melee/melee_audio.gd")

enum Phase { IDLE, REACH, HOLD, THROW }

const STAMINA := 18.0
## Cuándo cierra la mano (s) y lo que dura el gesto entero si no pilla a nadie.
const CATCH := 0.34
const MISS := 1.05
## Hasta dónde llega la mano entre centros (m, escala 1) y el coseno del medio ángulo.
const REACH := 1.45
const FRONT := 0.72
## Lo que lo sostiene como mucho (s), y lo que tarda el clic en llenar la fuerza.
const HOLD := 3.5
const CHARGE := 0.8
## El brazo sale en WHIP segundos y el gesto termina en THROWN.
const WHIP := 0.17
const THROWN := 0.65
## Velocidad de salida (m/s) con un toque y con toda la fuerza, y lo que se le suma hacia arriba.
const SLOW := 5.0
const FAST := 15.0
const LOFT := 1.2
## Andando con alguien en la mano, respecto de lo normal.
const WALK := 0.7
## Cómo sigue el cuerpo a la mano (1/s) y a qué velocidad máxima (m/s).
const FOLLOW := 16.0
const MAX_SPEED := 14.0
## Al lanzarlo el brazo no lo deja atrás.
const WHIP_FOLLOW := 34.0
## Del hombro a la mano, lo que el pecho del agarrado queda más allá de la muñeca (m, escala
## 1): los dedos cierran por delante, no lo atraviesan.
const SHOULDER := Vector3(0.24, 1.38, 0.0)
const PALM := 0.27
const LIMB_GRAVITY := 0.35
## Por dónde lo sujeta, y segundos que el lanzado no choca con quien lo lanzó.
const CHEST := "mixamorig_Spine2"
const CLEAR := 0.5

var phase := Phase.IDLE
var time := 0.0
var victim: CharacterBody3D
## Fuerza medida (0..1); negativa si no se está cargando.
var charge := -1.0
var _body: CharacterBody3D
var _power := 0.0
var _aim := Vector3.ZERO
var _clearing: Array[RigidBody3D] = []
var _clear_left := 0.0

var busy: bool:
	get:
		return phase != Phase.IDLE
var holding: bool:
	get:
		return phase == Phase.HOLD


func setup(body: CharacterBody3D) -> void:
	_body = body


## La mano que agarra: la que no lleva el arma.
func side() -> int:
	return -_body._melee.main_side


## Alguien a quien la mano alcanzaría ahora.
func find() -> CharacterBody3D:
	var unit := _body.global_basis.y.length()
	var forward := -_body.global_basis.z.normalized()
	var best: CharacterBody3D
	var nearest := REACH * unit
	for other: CharacterBody3D in _body.get_tree().get_nodes_in_group(&"characters"):
		# Quien esquiva, rueda o salta se escurre.
		if other == _body or other.is_ogre or other.is_dashing or other.is_rolling or not other.can_be_lifted() \
				or other.vitality.is_dead() or other.is_hidden_from(_body):
			continue
		var gap := other.global_position - _body.global_position
		if absf(gap.y) > 0.8 * unit:
			continue
		gap.y = 0.0
		var distance := gap.length()
		if distance > nearest or distance > 0.05 and forward.dot(gap / distance) < FRONT or not _clear_to(other):
			continue
		best = other
		nearest = distance
	return best


## Alarga la mano, haya o no a quién agarrar.
func press() -> bool:
	if busy or not _body._can_melee() or _body._melee.is_busy or _body._melee.stagger_left > 0.0 \
			or not _body._spend_stamina(STAMINA, &"melee_weapon"):
		return false
	phase = Phase.REACH
	time = 0.0
	charge = -1.0
	Audio.swing(_body, Melee.Kind.MAUL)
	return true


## Clic o G: empieza a medir la fuerza. Clic derecho: lo suelta.
func command(action: StringName) -> void:
	if phase != Phase.HOLD:
		return
	if action in [&"attack", &"throw_object"]:
		charge = maxf(charge, 0.0)
	elif action == &"block-aim":
		release()


func let_go(action: StringName) -> void:
	if phase == Phase.HOLD and charge >= 0.0 and action in [&"attack", &"throw_object"]:
		_power = charge
		phase = Phase.THROW
		time = 0.0


func tick(delta: float) -> void:
	_update_clearing(delta)
	if phase == Phase.IDLE:
		return
	time += delta
	if _body.is_knocked_down or _body.is_exposed or not _body.vitality.is_conscious() or _body._melee.stagger_left > 0.0:
		release()
		return
	match phase:
		Phase.REACH:
			if victim == null and time >= CATCH and time - delta < CATCH:
				_catch()
			elif time >= MISS:
				phase = Phase.IDLE
		Phase.HOLD:
			if charge >= 0.0:
				charge = minf(1.0, charge + delta / CHARGE)
			if not _still_held() or time >= HOLD:
				release()
			else:
				_carry(delta)
		Phase.THROW:
			if victim != null:
				if not _still_held():
					release()
					return
				_carry(delta)
				if time >= WHIP:
					_throw()
			elif time >= THROWN:
				phase = Phase.IDLE


## Lo suelta sin lanzarlo, o deja el gesto a medias.
func release() -> void:
	_let_go()
	phase = Phase.IDLE
	charge = -1.0


## Dónde va la muñeca ahora, en ejes del cuerpo a escala 1. La pose y el agarrado la siguen.
func hand() -> Vector3:
	var s := float(side())
	var held := Vector3(s * 0.26, 1.50, -0.66)
	match phase:
		Phase.REACH:
			var back := Vector3(s * 0.48, 1.05, 0.12)
			var front := Vector3(s * 0.08, 1.12, -0.92)
			if time < CATCH:
				return back.lerp(front, smoothstep(0.55, 1.0, time / CATCH))
			return front.lerp(Vector3(s * 0.05, 0.85, -0.70), smoothstep(CATCH, MISS, time))
		Phase.HOLD:
			var at := Vector3(s * 0.08, 1.12, -0.92).lerp(held, smoothstep(0.0, 0.35, time))
			return at.lerp(Vector3(s * 0.62, 1.52, 0.06), smoothstep(0.0, 1.0, maxf(charge, 0.0)))
	var cocked := held.lerp(Vector3(s * 0.62, 1.52, 0.06), smoothstep(0.0, 1.0, _power))
	return cocked.lerp(Vector3(-s * 0.02, 1.42, -0.95), smoothstep(0.0, WHIP, time))


## Cuánto manda el gesto sobre el brazo (0..1).
func grip() -> float:
	match phase:
		Phase.REACH:
			return smoothstep(0.0, CATCH * 0.5, time) * (1.0 - smoothstep(MISS * 0.65, MISS, time))
		Phase.HOLD:
			return 1.0
		Phase.THROW:
			return 1.0 - smoothstep(WHIP * 2.0, THROWN, time)
	return 0.0


func _catch() -> void:
	var target := find()
	if target == null or target.telekinesis_lift() == null:
		return
	victim = target
	phase = Phase.HOLD
	time = 0.0
	for piece in victim._ragdoll.bodies():
		piece.gravity_scale = LIMB_GRAVITY
		piece.sleeping = false
		piece.add_collision_exception_with(_body._core)
	_body._loose.ignore_bodies = HOLD
	Audio.contact(victim, Melee.Kind.SHOVE, Guard.Result.HIT, true)
	_body._melee.hit_landed.emit(victim, Guard.Result.HIT)


func _still_held() -> bool:
	return is_instance_valid(victim) and victim.is_lifted and victim._ragdoll.is_active


## Lleva el pecho del agarrado a la mano. Todas las piezas a la vez, para no tirar de las
## articulaciones.
func _carry(delta: float) -> void:
	_body._loose.ignore_bodies = maxf(_body._loose.ignore_bodies, CLEAR)
	var chest: RigidBody3D = victim._ragdoll.body_for(CHEST)
	if chest == null:
		release()
		return
	var wrist := hand()
	var out := wrist - Vector3(SHOULDER.x * side(), SHOULDER.y, SHOULDER.z)
	out.y = minf(out.y, 0.0) * 0.5 - 0.12
	var goal := _body.to_global(wrist + out.normalized() * PALM)
	var follow := WHIP_FOLLOW if phase == Phase.THROW else FOLLOW
	var wanted := ((goal - chest.global_position) * follow).limit_length(MAX_SPEED) + _body.velocity
	var push := (wanted - chest.linear_velocity) * minf(1.0, delta * (40.0 if phase == Phase.THROW else 20.0))
	for piece: RigidBody3D in victim._ragdoll.bodies():
		piece.sleeping = false
		piece.linear_velocity += push


## Hacia donde mira la cámara: nadie corrige el tiro.
func _throw() -> void:
	var thrown := victim
	var chest: RigidBody3D = thrown._ragdoll.body_for(CHEST)
	var camera: Camera3D = _body.player_camera
	var from := camera.global_position
	var to := from - camera.global_basis.z.normalized() * 40.0
	var exclude: Array[RID] = [_body.get_rid(), thrown.get_rid()]
	var hit := _body.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, _body.collision_mask, exclude))
	var way := chest.global_position.direction_to(hit.get("position", to))
	# Algo pegado a la cámara, por detrás de la mano, no le da la vuelta al tiro.
	if way.dot(-_body.global_basis.z) <= 0.0:
		way = -camera.global_basis.z.normalized()
	var speed := lerpf(SLOW, FAST, _power) * minf(1.25, sqrt(_body.stats.melee_power_multiplier()))
	_let_go()
	for piece: RigidBody3D in thrown._ragdoll.bodies():
		piece.linear_velocity = way * speed + Vector3.UP * LOFT
	charge = -1.0
	Audio.swing(_body, Melee.Kind.MAUL)
	_body._melee.hit_landed.emit(thrown, Guard.Result.HIT)


func _let_go() -> void:
	if is_instance_valid(victim):
		for piece: RigidBody3D in victim._ragdoll.bodies():
			piece.gravity_scale = 1.0
			_clearing.append(piece)
		if victim.is_lifted:
			victim.telekinesis_drop()
	_clear_left = CLEAR
	victim = null


func _update_clearing(delta: float) -> void:
	if _clearing.is_empty():
		return
	_clear_left -= delta
	if _clear_left > 0.0:
		return
	for piece in _clearing:
		if is_instance_valid(piece):
			piece.remove_collision_exception_with(_body._core)
	_clearing.clear()


func _clear_to(other: CharacterBody3D) -> bool:
	var from := _body.global_position + Vector3.UP
	var query := PhysicsRayQueryParameters3D.create(from, other.global_position + Vector3.UP * 0.8, 1, [_body.get_rid(), other.get_rid()])
	var hit := _body.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.collider is CharacterBody3D or hit.collider is RigidBody3D
