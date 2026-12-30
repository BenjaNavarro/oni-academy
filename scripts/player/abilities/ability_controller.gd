extends RefCounted
## Habilidades del personaje: se eligen en la mano secundaria (off_hand.gd), sin ocuparla,
## y F lanza la elegida. Gastan concentración. Sin ninguna comprada, no hace nada.

const Catalog = preload("res://scripts/player/abilities/ability_catalog.gd")
const ItemCatalog = preload("res://scripts/inventory/item_catalog.gd")
const Effects = preload("res://scripts/player/abilities/ability_effects.gd")
const Ghost = preload("res://scripts/player/abilities/ghost.gd")
const Melee = preload("res://scripts/player/melee/melee_catalog.gd")
const Shove = preload("res://scripts/player/abilities/shove.gd")
const SuperDash = preload("res://scripts/player/abilities/super_dash.gd")

## Por qué no salió la que se pidió.
enum Refusal { NONE, BUSY, CONCENTRATION, FULL_HEALTH }

const WORLD := 1
## Pedirla un poco antes de poder lanzarla también sirve (s).
const BUFFER := 0.3
## Altura del pecho, de donde sale y a donde llega lo que se lanza: parte de la que tiene el
## cuerpo de pie, agachado o tumbado y, derribado, metros.
const CHEST := 0.62
const LYING_CHEST := 0.3
## Cuánto puede quedar la mira del pecho del rival: metros, y por cada metro de lejanía.
const AIM_RADIUS := 0.9
const AIM_SPREAD := 0.09
## La invisibilidad no se enciende si no va a durar al menos esto (s).
const LEAST_INVISIBLE := 1.0
## Vida (puntos) que hay que perder de una vez para que un golpe corte la curación. El
## sangrado no la corta.
const HEAL_BREAK := 0.5
## Cada cuánto sube un aro mientras te curas (s).
const HEAL_PULSE := 0.8

signal cast(id: StringName)
signal refused(why: Refusal)

## La que lanza F: la de la mano secundaria, o &"" si lleva otra cosa.
var selected: StringName:
	get:
		var id: StringName = _body._off_hand.item
		return id if id != Catalog.TELEKINESIS and id in Catalog.ACTIVE and rank(id) > 0 else &""
## El poder que se ve en la mano (hand_aura.gd), o &"".
var aura: StringName:
	get:
		var id: StringName = _body._off_hand.item
		var seen: bool = id in Catalog.ACTIVE and rank(id) > 0 and not (invisible or _body.is_knocked_down \
			or _body.inventory_open or _body.held_object or _body._push.active)
		return id if seen and _body.vitality.is_conscious() else &""
## Se está usando ahora mismo.
var aura_active: bool:
	get:
		return healing or shield_raised or dash.charging or dash.active or _body._off_hand.cast_left > 0.0 or _body._tk.held != null
## El escudo de energía puede cubrirle: lo tiene elegido y le queda concentración.
var shields: bool:
	get:
		if selected != Catalog.FORCE_SHIELD or _body.is_exposed:
			return false
		return _body.concentration > (0.0 if shield_raised else needed(Catalog.FORCE_SHIELD))
## Lo tiene levantado, en guardia o golpeando con él.
var shield_raised: bool:
	get:
		var melee: RefCounted = _body._melee
		return melee.ethereal and (melee.guard.active or (melee.strike.is_busy() and melee.strike.kind == Melee.Kind.BASH))
## Los demás te pierden de vista (ver is_hidden_from en player.gd).
var invisible := false
## Curándose: dura mientras se mantiene F.
var healing := false
## Empuje al correr, esquivar y encadenar saltos.
var shove := Shove.new()
var dash := SuperDash.new()

var _body: CharacterBody3D
var _ghost := Ghost.new()
var _ranks := {}
var _request_left := 0.0
## La que se pidió: si cambia antes de salir, ya no se lanza.
var _requested: StringName = &""
## Vida que quedó en el paso anterior de la curación.
var _healed_to := 0.0
var _pulse_left := 0.0
var _was_raised := false


func setup(body: CharacterBody3D) -> void:
	_body = body


## No sabe ninguna ni puede aprenderlas (el ogro).
var sealed := false

func rank(id: StringName) -> int:
	return 0 if sealed else int(_ranks.get(id, 0))


func can_perform(move: Catalog.Acrobatics) -> bool:
	return rank(Catalog.ACROBATICS) >= move


## Los valores del nivel que tiene.
func values(id: StringName) -> Dictionary:
	return Catalog.values(id, rank(id))


func set_rank(id: StringName, value: int) -> void:
	if value == rank(id):
		return
	_ranks[id] = clampi(value, 0, Catalog.max_rank(id))
	if id == Catalog.INVISIBILITY and rank(id) == 0:
		reveal()
	if id == Catalog.TELEKINESIS:
		_body._tk.upgrade = values(id) if rank(id) > 0 else {}
	_body._off_hand.learned = owned()


## Las que puede lanzar, en el orden en que las recorre la rueda.
func owned() -> Array[StringName]:
	return Catalog.ACTIVE.filter(func(id: StringName) -> bool: return rank(id) > 0)


## Parar algo que con un escudo de acero costaría `stamina`. Si no alcanza, el de energía
## se deshace y lo que venía pasa.
func pay_block(stamina: float) -> bool:
	if _body._spend_concentration(stamina * float(values(Catalog.FORCE_SHIELD).cost)):
		Effects.barrier(_body, Effects.Barrier.HIT)
		return true
	_drop_shield()
	return false


## Cobra un golpe dado con él: lo que quede, si no alcanza.
func pay_bash() -> void:
	_body._spend_concentration(minf(Catalog.FORCE_BASH * float(values(Catalog.FORCE_SHIELD).cost), _body.concentration))


func _drop_shield() -> void:
	_body._melee.guard.break_guard()
	Effects.barrier(_body, Effects.Barrier.BREAK)
	refused.emit(Refusal.CONCENTRATION)


## Mantenerlo en alto gasta. Se ve de lejos, así que te devuelve a la vista.
func _tick_shield(delta: float) -> void:
	var raised := shield_raised
	if raised and not _was_raised:
		reveal()
		Effects.barrier(_body, Effects.Barrier.RAISE)
	_was_raised = raised
	if raised and _body._melee.guard.active \
			and not _body._spend_concentration(float(values(Catalog.FORCE_SHIELD).drain) * delta):
		_drop_shield()


## F. Invisible, la misma tecla te devuelve a la vista.
func press() -> void:
	if selected in [&"", Catalog.FORCE_SHIELD]:
		return
	if selected == Catalog.INVISIBILITY and invisible:
		reveal()
	else:
		_requested = selected
		_request_left = BUFFER


## Olvida lo pedido y te devuelve a la vista: al caer, al reaparecer.
func cancel() -> void:
	_request_left = 0.0
	dash.cancel()
	stop_healing()
	reveal()


func reveal() -> void:
	if not invisible:
		return
	invisible = false
	_ghost.stop()
	Effects.veil(_body, false)


func tick(delta: float) -> void:
	if invisible:
		# Sin conciencia, sin postura o sin concentración no se sostiene.
		if _body.is_knocked_down or not _body._spend_concentration(float(values(Catalog.INVISIBILITY).drain) * delta):
			reveal()
		else:
			_ghost.cover()
	_tick_shield(delta)
	if healing:
		_tick_healing(delta)
	if dash.charging:
		_tick_dash(delta)
	if _request_left <= 0.0:
		return
	# Soltar F mientras la curación espera su turno también la anula.
	if selected != _requested or (_requested == Catalog.HEAL and _request_left < BUFFER and not _body.movement_input.is_held(&"function")):
		_request_left = 0.0
		return
	var why := _try_cast(_requested)
	_request_left -= delta
	if why == Refusal.NONE:
		_request_left = 0.0
	elif why in [Refusal.CONCENTRATION, Refusal.FULL_HEALTH] or _request_left <= 0.0:
		_request_left = 0.0
		refused.emit(why)


## Concentración que hay que tener para lanzarla.
func needed(id: StringName) -> float:
	var cost := float(Catalog.COSTS[id])
	return cost + float(values(id).drain) * LEAST_INVISIBLE if id == Catalog.INVISIBILITY else cost


## Queda concentración para usarla. La telequinesis no tiene mínimo: basta con un resto.
func is_affordable(id: StringName) -> bool:
	return _body.concentration > 1.0 if id == Catalog.TELEKINESIS else _body.concentration >= needed(id)


## La elegida va hacia la mira. Sin nadie en ella sale igual, y se pierde.
func is_aimed() -> bool:
	return selected in [Catalog.LIGHTNING, Catalog.MIND_TRICK]


## El rival al que iría la elegida si saliera ahora, o null.
func aimed_target() -> CharacterBody3D:
	return _aimed_within(float(values(selected).range)) if is_aimed() else null


## A quién mira de los que están a menos de `reach` metros.
func _aimed_within(reach: float) -> CharacterBody3D:
	if _body.orbit_camera_active:
		return null
	var eyes: Vector3 = _body.player_camera.global_position
	var look: Vector3 = -_body.player_camera.global_basis.z.normalized()
	var from := chest_of(_body)
	var best: CharacterBody3D
	var best_miss := INF
	for other: Node in _body.get_tree().get_nodes_in_group(&"characters"):
		if other == _body or not other is CharacterBody3D or not _affects(other):
			continue
		var center := chest_of(other)
		if from.distance_to(center) > reach or (center - from).dot(look) <= 0.0:
			continue
		var depth := maxf(0.0, (center - eyes).dot(look))
		var miss := (eyes + look * depth).distance_to(center)
		if miss < best_miss and miss < maxf(AIM_RADIUS, depth * AIM_SPREAD) and _clear(from, center):
			best = other
			best_miss = miss
	return best


## Superreflejo: con la guardia arriba, aparta lo que llega por donde ella cubre. Devuelve
## hacia dónde sale, o Vector3.ZERO si no lo desvía. Desde el nivel 2 vuelve a `source`.
func deflect(direction: Vector3, point: Vector3, impulse: float, source: CharacterBody3D) -> Vector3:
	var guard: RefCounted = _body._melee.guard
	if rank(Catalog.SUPER_REFLEX) == 0 or not guard.active:
		return Vector3.ZERO
	var facing := (-_body.global_basis.z).slide(Vector3.UP).normalized()
	var toward := (-direction).slide(Vector3.UP).normalized()
	if not guard.covers(facing, facing if toward == Vector3.ZERO else toward):
		return Vector3.ZERO
	var row := values(Catalog.SUPER_REFLEX)
	if not _body._spend_concentration(impulse * float(row.cost)):
		return Vector3.ZERO
	reveal()
	guard.parry_flash = 1.0
	_body._melee.react(direction, 0.1, _body._melee.lead_side)
	var away: Vector3
	if source and float(row.returns) > 0.0:
		away = point.direction_to(chest_of(source))
	else:
		var side := 1.0 if randf() < 0.5 else -1.0
		away = (toward.rotated(Vector3.UP, side * randf_range(0.6, 1.2)) + Vector3.UP * randf_range(0.3, 0.8)).normalized()
	Effects.deflect(_body, point)
	return away


## Una bala. Verdadero si no llega al cuerpo. Con un arma pesada en las manos no se
## bloquean: no da tiempo a moverla.
func deflect_shot(direction: Vector3, point: Vector3, wound: float, impulse: float, shooter: CharacterBody3D) -> bool:
	if ItemCatalog.is_heavy(_body._weapons.equipped):
		return false
	var away := deflect(direction, point, impulse, shooter)
	if away == Vector3.ZERO:
		return false
	var returns := float(values(Catalog.SUPER_REFLEX).returns)
	if shooter and returns > 0.0:
		# Cuando quien disparó termine su turno: la bala puede derribarlo.
		_return_shot.call_deferred(point, away, {"damage": wound * returns, "impulse": impulse * returns, "returned": true})
	else:
		Effects.ricochet(_body, point, away)
	return true


func _return_shot(point: Vector3, away: Vector3, bullet: Dictionary) -> void:
	if _body.is_inside_tree():
		_body._weapons.fire_line(point, point, point + away * _body._weapons.RANGE, bullet, false, true)


## Pecho de un personaje (global).
static func chest_of(body: CharacterBody3D) -> Vector3:
	var height: float = LYING_CHEST if body.is_knocked_down else float(body.collision_shape.shape.height) * CHEST
	return body.global_position + Vector3.UP * height


func _affects(other: CharacterBody3D) -> bool:
	if not other.vitality.is_conscious():
		return false
	return selected != Catalog.MIND_TRICK or other.can_be_dazed()


func _try_cast(id: StringName) -> Refusal:
	if not _can_cast() or (id == Catalog.SUPER_DASH and not _can_dash()):
		return Refusal.BUSY
	if id == Catalog.HEAL and _body.vitality.available() >= _body.vitality.max_vitality:
		return Refusal.FULL_HEALTH
	if _body.concentration < needed(id):
		return Refusal.CONCENTRATION
	var target := aimed_target()
	# La curación gasta a medida que cura, y el dash, al salir.
	if id not in [Catalog.HEAL, Catalog.SUPER_DASH] and not _body._spend_concentration(float(Catalog.COSTS[id])):
		return Refusal.CONCENTRATION
	match id:
		Catalog.HEAL:
			reveal()
			healing = true
			_healed_to = _body.vitality.available()
			_pulse_left = HEAL_PULSE
			_body._off_hand.channeling = true
			Effects.heal(_body)
			cast.emit(id)
			return Refusal.NONE
		Catalog.SUPER_DASH:
			dash.begin()
			return Refusal.NONE
		Catalog.LIGHTNING:
			_strike(target)
		Catalog.MIND_TRICK:
			reveal()
			Effects.wave(_body, _hand_point(), chest_of(target) if target else _aim_end(float(values(id).range)))
			if target:
				target.receive_daze(float(values(id).time))
				Effects.daze(target)
				_body._weapons.shot_landed.emit(target)
		Catalog.INVISIBILITY:
			invisible = true
			_ghost.start(_body)
			Effects.veil(_body, true)
	_body._off_hand.start_throw()
	cast.emit(id)
	return Refusal.NONE


## Con las manos libres para el gesto y sin otra cosa entre ellas.
func _can_cast() -> bool:
	return not (_body._off_hand.busy or healing) and _hands_ready()


func _hands_ready() -> bool:
	return _body._can_handle_weapons() and not _body.inventory_open and not _body._push.active \
		and not (_body._tk.held or _body._weapons.switching or _body._weapons.throw_charge >= 0.0 \
			or _body.is_reloading() or _body._melee.is_busy or _body.is_charging)


## Convierte concentración en vida poco a poco, hasta soltar F, sanar del todo o quedarse
## sin ella. Atacar, esquivar, saltar o recibir un golpe la cortan.
func _tick_healing(delta: float) -> void:
	var life: RefCounted = _body.vitality
	var struck: bool = _healed_to - life.available() > HEAL_BREAK + life.bleed_rate * delta or _body._melee.stagger_left > 0.0
	var jumping: bool = not _body.is_on_floor() and _body.velocity.y > 0.5
	var missing: float = life.max_vitality - life.available()
	if struck or jumping or missing <= 0.0 or selected != Catalog.HEAL or not _hands_ready() \
			or not _body.movement_input.is_held(&"function"):
		stop_healing()
		return
	var rate := float(values(Catalog.HEAL).rate)
	var amount := minf(rate * delta, missing)
	if not _body._spend_concentration(amount / rate * Catalog.HEAL_DRAIN):
		stop_healing()
		refused.emit(Refusal.CONCENTRATION)
		return
	life.heal(amount)
	_healed_to = life.available()
	_pulse_left -= delta
	if _pulse_left <= 0.0:
		_pulse_left = HEAL_PULSE
		Effects.heal(_body, true)


## Carga mientras se mantenga F; al soltarla, sale. Sin concentración para más, no pasa de ahí.
func _tick_dash(delta: float) -> void:
	if selected != Catalog.SUPER_DASH or not _can_dash():
		dash.cancel()
		return
	var row := values(Catalog.SUPER_DASH)
	if _body.movement_input.is_held(&"function"):
		var before := dash.charge
		dash.build(delta)
		if SuperDash.price(row, dash.charge) > _body.concentration:
			dash.charge = before
		return
	if not _body._spend_concentration(minf(SuperDash.price(row, dash.charge), _body.concentration)):
		dash.cancel()
		refused.emit(Refusal.CONCENTRATION)
		return
	_body.start_super_dash(row)
	cast.emit(Catalog.SUPER_DASH)


func _can_dash() -> bool:
	return not healing and _hands_ready() and _body.can_super_dash()


func stop_healing() -> void:
	if not healing:
		return
	healing = false
	_body._off_hand.channeling = false


## De donde sale lo que se lanza: delante del pecho.
func _hand_point() -> Vector3:
	return _body.to_global(_body._weapons.pose.chest()) - _body.global_basis.z.normalized() * 0.45


## Hasta dónde llega lo que se lanza sin nadie en la mira: `reach` metros desde el pecho
## hacia el centro de la cámara, o el obstáculo que haya antes.
func _aim_end(reach: float) -> Vector3:
	var space: PhysicsDirectSpaceState3D = _body.get_world_3d().direct_space_state
	var eyes: Vector3 = _body.player_camera.global_position
	var look: Vector3 = -_body.player_camera.global_basis.z.normalized()
	if _body.orbit_camera_active:
		look = -_body.global_basis.z.normalized()
		eyes = chest_of(_body)
	var from := chest_of(_body)
	var seen := space.intersect_ray(PhysicsRayQueryParameters3D.create(eyes, eyes + look * (reach + eyes.distance_to(from)), WORLD, [_body.get_rid()]))
	var end: Vector3 = seen.get("position", eyes + look * (reach + eyes.distance_to(from)))
	# Lo que la cámara ve por encima de un murete, el pecho puede no alcanzarlo.
	end = from + (end - from).limit_length(reach)
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, end, WORLD, [_body.get_rid()])).get("position", end)


## El rayo alcanza al primero y salta a los que tenga cerca, cada vez con menos fuerza.
func _strike(target: CharacterBody3D) -> void:
	reveal()
	var row := values(Catalog.LIGHTNING)
	if target == null:
		Effects.lightning(_body, PackedVector3Array([_hand_point(), _aim_end(float(row.range))]))
		return
	var struck: Array[CharacterBody3D] = [target]
	while struck.size() <= int(row.jumps):
		var near := _nearest_to(struck)
		if near == null:
			break
		struck.append(near)
	var path := PackedVector3Array([_hand_point()])
	for other in struck:
		path.append(chest_of(other))
	Effects.lightning(_body, path)
	var force := 1.0
	for i in struck.size():
		struck[i].receive_spell(path[i].direction_to(path[i + 1]), float(row.damage) * force, float(row.posture) * force, float(row.stun) * force)
		if struck[i].is_dazed:
			Effects.stun(struck[i])
		_body._weapons.shot_landed.emit(struck[i])
		force *= Catalog.JUMP_FACTOR


## A quién salta el rayo desde el último alcanzado.
func _nearest_to(struck: Array[CharacterBody3D]) -> CharacterBody3D:
	var from := chest_of(struck.back())
	var best: CharacterBody3D
	var best_distance := Catalog.JUMP_RADIUS
	for other: Node in _body.get_tree().get_nodes_in_group(&"characters"):
		if other == _body or not other is CharacterBody3D or other in struck or not other.vitality.is_conscious():
			continue
		var distance := from.distance_to(chest_of(other))
		if distance < best_distance and _clear(from, chest_of(other)):
			best = other
			best_distance = distance
	return best


## Los cuerpos no lo tapan; el escenario y las cajas, sí.
func _clear(from: Vector3, to: Vector3) -> bool:
	var bodies: Array[RID] = []
	for other: Node in _body.get_tree().get_nodes_in_group(&"characters"):
		if other is CollisionObject3D:
			bodies.append(other.get_rid())
	return _body.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, to, WORLD, bodies)).is_empty()
