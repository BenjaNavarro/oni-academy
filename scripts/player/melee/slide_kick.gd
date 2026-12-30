extends RefCounted
## Barrida: un golpe con las piernas desde el slide, a ras de suelo y con el impulso que se
## trae. Hay que medirlo: la ventana es corta, hay un intento por slide y no busca a nadie.
## Se salta por encima o se para cubriéndose agachado.

const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")
const Controller = preload("res://scripts/player/melee/melee_controller.gd")
const Guard = preload("res://scripts/player/melee/melee_guard.gd")
const Audio = preload("res://scripts/player/melee/melee_audio.gd")

const WINDUP := 0.08
const ACTIVE := 0.30
const STAMINA := 10.0
## Caja que barren las piernas, por delante del cuerpo (m, escala 1). Queda baja: quien
## salta a tiempo pasa por encima.
const BOX := Vector3(1.1, 0.45, 1.15)
const AHEAD := 0.65
const TRAUMA := 12.0
const POSTURE := 30.0
## Equilibrio que quita yendo despacio y a toda velocidad: de cerca del tope, derriba.
const TOPPLE_SLOW := 80.0
const TOPPLE_FAST := 125.0
const SLOW := 4.0
const FAST := 8.0
## Parte de la velocidad del slide que queda al dar a alguien y al toparse con una guardia.
const HIT_BRAKE := 0.6
const BLOCK_BRAKE := 0.2

## Segundos desde que se pidió; negativo, sin barrida.
var elapsed := -1.0
## Lado hacia el que barre la pierna: cambia en cada una.
var side := 1
var _used := false
var _speed := 0.0
var _hit: Array = []
var _body: CharacterBody3D
var _ground: RefCounted
var _shape := BoxShape3D.new()

var busy: bool:
	get:
		return elapsed >= 0.0


func setup(body: CharacterBody3D, ground: RefCounted) -> void:
	_body = body
	_ground = ground


## Avance 0..1 de la pierna por su recorrido.
func progress() -> float:
	return clampf((elapsed - WINDUP) / ACTIVE, 0.0, 1.0)


## Pide la barrida. Falso si no está deslizándose o ya la gastó en este slide.
func press() -> bool:
	if not _body.is_sliding or _used or _body.held_object or not _body._spend_stamina(STAMINA, &"melee_kick"):
		return false
	_used = true
	elapsed = 0.0
	side = -side
	_hit.clear()
	_body.abilities.reveal()
	Audio.swing(_body, Catalog.Kind.KICK)
	return true


func tick(delta: float) -> void:
	if not _body.is_sliding:
		# Al acabar el slide se corta, haya dado o no.
		elapsed = -1.0
		_used = false
		return
	if elapsed < 0.0:
		return
	elapsed += delta
	if elapsed > WINDUP + ACTIVE:
		elapsed = -1.0
	elif elapsed >= WINDUP:
		_sweep()


func _sweep() -> void:
	var forward: Vector3 = _ground.slide_direction
	var unit := _body.global_basis.y.length()
	_shape.size = BOX * unit
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _shape
	query.transform = Transform3D(Basis.looking_at(forward, Vector3.UP),
		_body.global_position + forward * (AHEAD * unit) + Vector3.UP * (BOX.y * 0.5 * unit + 0.02))
	query.collision_mask = _body.collision_mask
	query.exclude = [_body.get_rid()]
	for found in _body.get_world_3d().direct_space_state.intersect_shape(query, 16):
		var target := found.collider as Node3D
		if target == null or target in _hit or not _clear_to(target, unit):
			continue
		if target.has_method(&"receive_melee_hit"):
			if target is CharacterBody3D and target.is_knocked_down:
				continue
			_hit.append(target)
			_strike(target, forward)
		elif target is RigidBody3D:
			_hit.append(target)
			target.apply_central_impulse((forward + Vector3.UP * 0.2) * _ground.slide_speed * clampf(target.mass, 0.5, 20.0) * 0.5)
		if not _body.is_sliding:
			return


func _strike(target: Node3D, forward: Vector3) -> void:
	_speed = maxf(_speed if _hit.size() > 1 else 0.0, _ground.slide_speed)
	var force: float = _body.stats.melee_power_multiplier()
	var hit := Controller.Hit.new()
	hit.attacker = _body
	hit.source = self
	hit.kind = Catalog.Kind.KICK
	hit.cut = Catalog.Cut.RIGHT if side > 0 else Catalog.Cut.LEFT
	hit.direction = forward
	hit.low = true
	hit.side = side
	hit.trauma = TRAUMA * force
	hit.posture = POSTURE * force * _body.stats.posture_damage_multiplier()
	hit.topple = lerpf(TOPPLE_SLOW, TOPPLE_FAST, clampf(inverse_lerp(SLOW, FAST, _speed), 0.0, 1.0)) * force
	hit.knockback = _speed * 0.25
	hit.hitstun = 0.35
	hit.trample = 0.25
	var result: int = target.receive_melee_hit(hit)
	if result == Guard.Result.HIT and target is CharacterBody3D:
		_brake(HIT_BRAKE)
	Audio.contact(target, Catalog.Kind.KICK, result, true)
	_body._melee.hit_landed.emit(target, result)


func _brake(keep: float) -> void:
	_ground.slide_speed *= keep
	_body.velocity.x *= keep
	_body.velocity.z *= keep
	_body._collision.cancel()


func _clear_to(target: Node3D, unit: float) -> bool:
	var from := _body.global_position + Vector3.UP * (0.3 * unit)
	var to := target.global_position
	to.y = from.y
	var query := PhysicsRayQueryParameters3D.create(from, to, _body.collision_mask, [_body.get_rid()])
	var hit := _body.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.collider == target


## Cubierto a tiempo: las piernas chocan con la guardia y el impulso se muere ahí.
func on_blocked(_recoil := 0.0) -> void:
	_brake(BLOCK_BRAKE)


## Desviado: el slide se corta y queda aturdido donde está.
func on_parried(stagger := Controller.PARRY_STAGGER, posture_loss := Controller.PARRY_POSTURE_LOSS) -> void:
	_brake(0.0)
	elapsed = -1.0
	_body._stop_slide()
	_body._melee.on_parried(stagger, posture_loss)
