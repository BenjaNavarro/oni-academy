extends RefCounted
## Agarre por la espalda: con R, pegado detrás de un rival que no mira, se le sujeta del
## cuello y se le mata. Con la daga es rápido; a manos limpias tarda mucho más. Los dos
## quedan trabados mientras dura, y cualquier golpe a quien agarra lo suelta.
##
## Cada personaje tiene uno: el que agarra lleva a su víctima en `victim` y el agarrado a
## su captor en `holder`.
##
## Desde la guardia, R agarra de frente y lanza al rival al suelo hacia donde pida WASD.
## La guardia no lo para, pero se puede fallar: si al cerrar las manos no hay nadie delante
## (o está esquivando) quien agarra queda vendido, y un golpe antes de lanzar lo suelta.

const Melee = preload("res://scripts/player/melee/melee_catalog.gd")
const Guard = preload("res://scripts/player/melee/melee_guard.gd")
const Audio = preload("res://scripts/player/melee/melee_audio.gd")

## Alcance (m), coseno para tenerlo delante y distancia a la que se queda detrás (m).
const REACH := 1.15
const FRONT := 0.6
const GAP := 0.40
const STAMINA := 20.0
## Tiempo en colocarse detrás (s).
const APPROACH := 0.18
## Lo que dura según con qué se mata (s), y en qué parte llega la muerte.
const TIMES := {&"knife": 0.9, &"cleaver": 1.1, &"katana": 1.4, &"vibro": 1.2, &"baton": 1.4, &"luma": 1.4, &"unarmed": 2.4}
const KILL_AT := 0.6

## Agarre de frente: alcance (m), coseno para tenerlo delante y distancia al sujetarlo.
const GRAB_REACH := 1.10
const GRAB_FRONT := 0.75
const GRAB_GAP := 0.55
const GRAB_STAMINA := 18.0
## Cuándo se cierran las manos, cuándo sale lanzado y cuánto dura todo (s).
const GRAB_CATCH := 0.22
const GRAB_THROW := 0.62
const GRAB_TIME := 0.90
## Lo que se tarda en recogerse tras un agarre al aire (s).
const GRAB_MISS := 0.65
## Lanzamiento: velocidad horizontal y vertical (m/s); por encima del hombro, más alto.
const THROW_SPEED := 4.6
const THROW_RISE := 2.0
const THROW_OVER_RISE := 4.4
const THROW_DAMAGE := 14.0
const THROW_POSTURE := 40.0

var body: CharacterBody3D
var victim: CharacterBody3D
var holder: CharacterBody3D
## Con qué mata, y si es con la mano secundaria.
var weapon: StringName = &"unarmed"
var off := false
var time := 0.0
var duration := 1.0
var killed := false
## Agarre de frente en curso (también mientras se recoge tras fallar).
var grabbing := false
## Las manos se cerraron sobre alguien, y ya lo lanzó.
var caught := false
var thrown := false
## Hacia dónde sale lanzado, en ejes del personaje (-Z adelante).
var way := Vector3.FORWARD
var _from := Vector3.ZERO
var _from_yaw := 0.0
var _health := 0.0


var active: bool:
	get:
		return victim != null or holder != null or killed or grabbing


## Con qué puede agarrar ahora: [arma, es de la secundaria], o vacío si no puede.
func method() -> Array:
	var main: StringName = body._weapons.equipped
	if body.has_shield() or body.held_object or body._weapons.switching:
		return []
	if main in body._weapons.GUNS or Melee.is_long(main):
		return []
	var other: StringName = body._off_hand.item
	if other in [&"knife", &"cleaver"] and main not in [&"knife", &"cleaver"]:
		return [other, true]
	if not body._off_hand.hand_free and not body._off_hand.is_blade(other):
		return []
	return [main, false] if TIMES.has(main) else []


## El rival más cercano al que puede tomar por la espalda, o null.
func find_target() -> CharacterBody3D:
	var unit := body.global_basis.y.length()
	var forward := _forward(body)
	var best: CharacterBody3D
	var nearest := REACH * unit
	for other: CharacterBody3D in body.get_tree().get_nodes_in_group(&"characters"):
		if other == body or not _can_be_taken(other):
			continue
		var gap := other.global_position - body.global_position
		if absf(gap.y) > 0.5 * unit:
			continue
		gap.y = 0.0
		var distance := gap.length()
		if distance > nearest or distance < 0.05:
			continue
		var toward := gap / distance
		if forward.dot(toward) < FRONT or not Guard.is_behind(_forward(other), -toward):
			continue
		if not _clear_to(other, unit):
			continue
		best = other
		nearest = distance
	return best


func _can_be_taken(other: CharacterBody3D) -> bool:
	return other.vitality.is_conscious() and not other.is_knocked_down and not other.is_getting_up \
		and other.is_on_floor() and not other.is_prone and not other.is_in_takedown \
		and not other.is_hidden_from(body) and not other.is_ogre


## Intenta empezar. Falso si no hay a quién, con qué o con qué aguante.
func try_start() -> bool:
	var how := method()
	if active or how.is_empty() or not body.is_on_floor():
		return false
	var target := find_target()
	if target == null or not body._spend_stamina(STAMINA, &"melee_weapon"):
		return false
	weapon = how[0]
	off = how[1]
	duration = TIMES[weapon]
	time = 0.0
	killed = false
	_from = body.global_position
	_from_yaw = body.rotation.y
	_health = body.vitality.available()
	body.hold_still()
	_take(target)
	return true


## Empieza un agarre de frente. Falso si no puede con lo que lleva o sin aguante; si no hay
## nadie delante sale igual, al aire.
func try_grab() -> bool:
	if active or not body.is_on_floor() or body.held_object or body._weapons.switching \
			or body._weapons.equipped in body._weapons.GUNS:
		return false
	if not body._spend_stamina(GRAB_STAMINA, &"melee_weapon"):
		return false
	weapon = body._weapons.equipped
	off = false
	time = 0.0
	duration = GRAB_MISS
	grabbing = true
	caught = false
	thrown = false
	way = Vector3.FORWARD
	body.hold_still()
	_health = body.vitality.available()
	return true


## El rival al que las manos alcanzan de frente, o null.
func find_front() -> CharacterBody3D:
	var unit := body.global_basis.y.length()
	var forward := _forward(body)
	var best: CharacterBody3D
	var nearest := GRAB_REACH * unit
	for other: CharacterBody3D in body.get_tree().get_nodes_in_group(&"characters"):
		# Quien esquiva se escurre del agarre.
		if other == body or other.is_dashing or not _can_be_taken(other):
			continue
		var gap := other.global_position - body.global_position
		if absf(gap.y) > 0.5 * unit:
			continue
		gap.y = 0.0
		var distance := gap.length()
		if distance > nearest or distance < 0.05 or forward.dot(gap / distance) < GRAB_FRONT \
				or not _clear_to(other, unit):
			continue
		best = other
		nearest = distance
	return best


## Un paso de física, para cualquiera de los dos.
func tick(delta: float) -> void:
	if holder != null:
		# Sujeto: no se mueve por su cuenta. Si quien lo sujeta ya no está, queda libre.
		if not is_instance_valid(holder) or holder._takedown.victim != body:
			holder = null
		_stand(delta, Vector3.ZERO)
		return
	time += delta
	if grabbing:
		_tick_grab(delta)
		return
	if killed:
		_stand(delta, Vector3.ZERO)
		if time >= duration:
			killed = false
		return
	if not is_instance_valid(victim) or victim._takedown.holder != body or victim.is_knocked_down \
			or not victim.vitality.is_conscious() or not body.is_on_floor() \
			or body.vitality.available() < _health - 0.5:
		cancel()
		return
	var t := smoothstep(0.0, 1.0, time / APPROACH)
	var goal := victim.global_position - _forward(victim) * GAP * body.global_basis.y.length()
	var at := _from.lerp(goal, t)
	var step := (at - body.global_position) / delta
	step.y = 0.0
	body.rotation.y = lerp_angle(_from_yaw, victim.rotation.y, t)
	_stand(delta, step)
	if time >= duration * KILL_AT:
		_kill()


func _tick_grab(delta: float) -> void:
	# Antes de lanzar, cualquier golpe o perder el suelo lo deshace.
	if not thrown and (not body.is_on_floor() or body.vitality.available() < _health - 0.5):
		cancel()
		return
	var motion := Vector3.ZERO
	if not caught and time >= GRAB_CATCH and time - delta < GRAB_CATCH:
		var target := find_front()
		if target != null:
			caught = true
			duration = GRAB_TIME
			_take(target)
	elif caught and not thrown:
		if not is_instance_valid(victim) or victim._takedown.holder != body or victim.is_knocked_down:
			cancel()
			return
		way = _wanted_way()
		# Ajustar la distancia y quedar de cara mientras lo sujeta.
		var gap := (victim.global_position - body.global_position).slide(Vector3.UP)
		var toward := gap.normalized()
		body.rotation.y = lerp_angle(body.rotation.y, atan2(-toward.x, -toward.z), 1.0 - exp(-14.0 * delta))
		motion = toward * (gap.length() - GRAB_GAP * body.global_basis.y.length()) * 8.0
		if time >= GRAB_THROW:
			_throw()
	_stand(delta, motion)
	if time >= duration:
		_end_grab()


## Hacia dónde pide lanzar: sin tecla, hacia delante.
func _wanted_way() -> Vector3:
	var move: Vector2 = body.movement_input.get_move_vector()
	if move.length() < Melee.MOVE_DEADZONE:
		return Vector3.FORWARD
	return Vector3(move.x, 0.0, move.y).normalized()


func _throw() -> void:
	var target := victim
	thrown = true
	_let_go()
	body.abilities.reveal()
	body._melee.hit_landed.emit(target, Guard.Result.HIT)
	Audio.contact(target, Melee.Kind.SHOVE, Guard.Result.HIT, true)
	var direction := (body.global_basis.orthonormalized() * way).slide(Vector3.UP).normalized()
	var over := smoothstep(0.3, 1.0, way.z)
	var launch := direction * THROW_SPEED + Vector3.UP * lerpf(THROW_RISE, THROW_OVER_RISE, over)
	var power: float = body.stats.melee_power_multiplier()
	target._blow_toward(body.global_position.direction_to(target.global_position))
	target.take_damage(THROW_DAMAGE * power)
	target.posture.lose(THROW_POSTURE * power, target.posture_recovery_delay)
	target.knock_down(launch)


## Termina el agarre de frente; con el botón de guardia aún puesto, vuelve a cubrirse.
func _end_grab() -> void:
	grabbing = false
	caught = false
	_let_go()
	if body.movement_input.is_held(&"block-aim"):
		body._sync_combat_stance()
		body._melee.press(&"block-aim", Vector2.ZERO, false)
		body._melee.waive_parry()


func _take(target: CharacterBody3D) -> void:
	target.hold_still()
	victim = target
	target._takedown.holder = body
	body.add_collision_exception_with(target)
	target.add_collision_exception_with(body)


func _clear_to(other: CharacterBody3D, unit: float) -> bool:
	var chest := Vector3.UP * unit
	var ray := PhysicsRayQueryParameters3D.create(body.global_position + chest, other.global_position + chest,
		body.collision_mask, [body.get_rid(), other.get_rid()])
	return body.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _stand(delta: float, motion: Vector3) -> void:
	var fall := 0.0 if body.is_on_floor() else body.velocity.y + body.get_gravity().y * delta
	body.velocity = Vector3(motion.x, fall, motion.z)
	body.move_and_slide()
	body.velocity.x = 0.0
	body.velocity.z = 0.0


func _kill() -> void:
	var target := victim
	killed = true
	_let_go()
	body.abilities.reveal()
	# Antes del daño: las arenas anotan a quién se le debe la baja.
	body._melee.hit_landed.emit(target, Guard.Result.HIT)
	var kind: int = Melee.Kind.PUNCH if weapon == &"unarmed" else Melee.Kind.BATON
	Audio.contact(target, kind, Guard.Result.HIT, false)
	target.take_damage(0.0, target.vitality.max_vitality)


## Suelta sin matar (o termina): lo llaman los derribos, la muerte y la reaparición.
func cancel() -> void:
	killed = false
	grabbing = false
	caught = false
	if holder != null:
		if is_instance_valid(holder) and holder._takedown.victim == body:
			holder._takedown._let_go()
		holder = null
	_let_go()


func _let_go() -> void:
	if victim == null:
		return
	if is_instance_valid(victim):
		body.remove_collision_exception_with(victim)
		victim.remove_collision_exception_with(body)
		if victim._takedown.holder == body:
			victim._takedown.holder = null
	victim = null


static func _forward(who: Node3D) -> Vector3:
	return (-who.global_basis.z).slide(Vector3.UP).normalized()
