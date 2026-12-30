extends "res://scripts/bots/melee_brain.gd"
## Bot de la arena de armas: parte con pistola, va a por lo que le falta, elige arma
## según la distancia y dispara como corresponde a cada una.

## Distancia (m) que intenta mantener con cada arma.
const RANGES := {
	&"pistol": Vector2(6.0, 13.0), &"smg": Vector2(5.0, 11.0), &"shotgun": Vector2(3.0, 7.0),
	&"rifle": Vector2(9.0, 18.0), &"launcher": Vector2(8.0, 15.0), &"rail": Vector2(12.0, 22.0),
	&"carbine": Vector2(6.0, 15.0), &"lever": Vector2(7.0, 16.0), &"crossbow": Vector2(7.0, 17.0), &"longbow": Vector2(9.0, 20.0),
	&"redeemer": Vector2(14.0, 24.0), &"minigun": Vector2(5.0, 13.0),
}
## Más cerca, la granada le estallaría encima.
const ROCKET_MIN := 4.5

## Más cerca de esto (m), el juggernaut deja de disparar: pisa o agarra.
const OGRE_CLOSE := 2.0

var _burst_left := 0.0
var _grenade_left := 3.0
## Distancias (m) entre las que un bot tira granadas.
const GRENADE_RANGE := Vector2(6.0, 17.0)


func setup(owner_body: CharacterBody3D, owner_input: BotKeys, owner_arena: Node, bot_kind: int, bot_level: int) -> void:
	super(owner_body, owner_input, owner_arena, bot_kind, bot_level)
	_min_worth = 0.0


func is_gunner() -> bool:
	return true


## Mientras dispara recoge de camino, sin dejar de apuntar.
func _should_fetch() -> bool:
	return false


func reset() -> void:
	super()
	_burst_left = 0.0


func _physics_process(delta: float) -> void:
	if _burst_left > 0.0:
		_burst_left -= delta
		if _burst_left <= 0.0:
			input.set_held(&"attack", false)
	super(delta)


func _choose_weapon() -> void:
	if not body.vitality.is_conscious() or body.is_dazed or body._weapons.switching or body._melee.strike.is_busy() or powers.casting:
		return
	_draw_gun(_best_gun())


## La que mejor va a esta distancia de las que tienen munición.
func _best_gun() -> StringName:
	var gun = body._weapons
	var distance := _target_distance()
	var best: StringName = &"pistol"
	var best_score := 0.0
	for i in Guns.PRIORITY.size():
		var id: StringName = Guns.PRIORITY[i]
		if not gun.owns(id) or (id != &"pistol" and gun.rounds(id) == 0) or (id == &"launcher" and distance < ROCKET_MIN):
			continue
		var ideal: Vector2 = RANGES[id]
		var score := float(Guns.PRIORITY.size() - i)
		if distance < ideal.x * 0.7 or distance > ideal.y:
			score *= 0.5
		if body.favors(id):
			score += Guns.PRIORITY.size()
		if score > best_score:
			best = id
			best_score = score
	return best


func _target_distance() -> float:
	return body.global_position.distance_to(target.global_position) if is_instance_valid(target) else 10.0


func _draw_gun(best: StringName) -> void:
	if best != body._weapons.equipped:
		input.set_held(&"attack", false)
		body._make_room_for(best)
		body._weapons.select(best, true)


func _shoot_it_out(gap: Vector3, distance: float, delta: float) -> void:
	var gun = body._weapons
	var strike: Strike = body._melee.strike
	if strike.is_busy() or _strike_action != &"":
		_turn_to(atan2(-gap.x, -gap.z), delta)
		return
	if not can_see_target:
		input.set_held(&"block-aim", false)
		input.set_held(&"attack", false)
		_aim_time = 0.0
		# Sin nadie a la vista, aprovecha para rellenar el cargador.
		if gun.magazines and gun.reload_left <= 0.0 and gun.can_reload(gun.equipped) and gun.ammo[gun.equipped] <= gun.magazine(gun.equipped) / 2:
			input.tap(&"reload-grab")
		_level_view(delta)
		_go_to(_wanted.global_position if _has_goal() else _last_seen, true, delta)
		return
	input.set_held(&"sprint", false)
	if distance < (OGRE_CLOSE if body.is_ogre else 1.5) and _pause_left <= 0.0 and body._melee.stagger_left <= 0.0 and not target.is_knocked_down and arena.take_turn(self):
		input.set_held(&"block-aim", false)
		input.set_held(&"attack", false)
		if not (body.is_ogre and _grab_left <= 0.0 and randf() < GRAB_GUARDED and _begin_grab()):
			_begin_strike(&"kick", Vector2.ZERO)
		_turn_to(atan2(-gap.x, -gap.z), delta)
		return
	if _react():
		return
	var id: StringName = gun.equipped
	if not Guns.is_gun(id):
		_turn_to(atan2(-gap.x, -gap.z), delta)
		return
	var data: Dictionary = Guns.GUNS[id]
	if gun.ammo[id] == 0 and gun.can_reload(id) and gun.reload_left <= 0.0:
		input.tap(&"reload-grab")
	var reloading: bool = gun.reload_left > 0.0
	if input.is_held(&"block-aim") and not gun._aim_held and not reloading:
		input.set_held(&"block-aim", false)
	input.set_held(&"block-aim", not reloading and distance > 1.8)
	var point := _point_on(target)
	if data.has("rocket_speed"):
		# Adelantarse al rival y apuntar a los pies, para que la explosión alcance.
		if target.is_on_floor():
			point = _point_on(target, 0.12)
		point += _flat(target.velocity) * distance / float(data.rocket_speed) * 0.8
		_aim_point = point
	elif data.has("arrow"):
		# Lo que cae y lo que tarda en llegar.
		var time := distance / float(data.pace)
		point += _flat(target.velocity) * time * 0.7 + Vector3.UP * 4.9 * Guns.ARROW_DROP * time * time
		_aim_point = _aim_point.lerp(point, 1.0 - exp(-7.0 * delta))
	else:
		_aim_point = _aim_point.lerp(point, 1.0 - exp(-5.0 * delta))
	var error := _aim_at(_aim_point + _aim_error * distance, delta)
	_aim_time = _aim_time + delta if gun.pose.aim > 0.8 else 0.0
	if _aim_time > float(level.aim) and error < 0.05 and not reloading and _shot_left <= 0.0 \
			and not (data.has("rocket_speed") and distance < ROCKET_MIN):
		if not arena.clear_shot(body, target, _point_on(target)):
			input.set_held(&"attack", false)
			_strafe_left = minf(_strafe_left, 0.2)
			_shot_left = 0.3
		elif Guns.charge_time(id) > 0.0:
			# Tensa o carga hasta el tope y suelta.
			_burst_left = Guns.charge_time(id) + randf_range(0.05, 0.3)
			input.set_held(&"attack", true)
			_shot_left = _burst_left + randf_range(level.shots[0], level.shots[1]) * 0.6
			_aim_error = _miss()
		elif data.get("auto", false):
			# Ráfagas cortas; la ametralladora primero tiene que coger vueltas, y la del
			# juggernaut no afloja tan pronto.
			_burst_left = randf_range(1.2, 2.6) if body.is_ogre else randf_range(0.4, 0.9)
			_burst_left += float(data.get("spin", 0.0)) * (1.0 - gun.spin)
			input.set_held(&"attack", true)
			_shot_left = _burst_left + float(level.shots[0]) * 0.5
			_aim_error = _miss()
		else:
			input.tap(&"attack")
			_shot_left = maxf(float(data.interval), randf_range(level.shots[0], level.shots[1]) * 0.7)
			_aim_error = _miss()
	_grenade_left -= delta
	if _grenade_left <= 0.0 and error < 0.12 and body.inventory.has(&"grenade") \
			and distance > GRENADE_RANGE.x and distance < GRENADE_RANGE.y:
		body.throw_grenade()
		_grenade_left = randf_range(3.0, 7.0)
	var ideal: Vector2 = Catalog.Ogre.FIRE_RANGE if body.is_ogre else RANGES[id]
	_hold_distance(distance, clampf(distance, ideal.x, ideal.y), 0.8, delta)
	if _has_goal():
		# Sin dejar de apuntar, se desplaza hacia lo que le falta.
		var toward := body.global_basis.orthonormalized().inverse() * _flat(_wanted.global_position - body.global_position).normalized()
		input.move = Vector2(toward.x, toward.z).limit_length(1.0)
