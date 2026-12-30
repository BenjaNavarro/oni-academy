extends RefCounted
## El mismo cuerpo físico se recoge, acompaña al jugador y vuelve al escenario.
## Las señales solo registran intenciones. Player resuelve la cornisa antes de tick.
##
## Con el balón:
## - attack: un toque amaga; mantenido, lanza. Sin apuntar sale solo y siempre con
##   la misma potencia. Apuntando, carga mientras se mantiene y lanza al soltar.
## - block-aim: apunta. Soltarlo durante una carga la cancela.
## - throw_object: lanzamiento con carga, también para las cajas.

const CarryPose = preload("res://scripts/player/animation/carry_pose.gd")
const PickupPose = preload("res://scripts/player/animation/pickup_pose.gd")
const CLAIM := &"_carried_by"
const BALL := &"throwable_ball"
const ArenaBall = preload("res://scripts/arena_ball.gd")
const ThrownImpact = preload("res://scripts/inventory/thrown_impact.gd")
const ItemPickup = preload("res://scripts/inventory/item_pickup.gd")
const PICKUP := &"pickup"
const HANDOFF_TIME := 0.32
## Desnivel máximo entre la cintura y el objeto para recogerlo (m).
const MAX_RISE := 1.3
## Gesto de recoger y dejar en el suelo: duración (s) para un objeto a la altura
## del pecho y para uno en el suelo. La mano lo toma (o lo suelta) a la mitad.
const PICK_TIME := Vector2(0.3, 0.5)
const SET_TIME := Vector2(0.35, 0.6)
## Cuánto baja la cadera para un objeto en el suelo (m).
const DIP_LOW := 0.34
## Al recoger, el personaje da un paso hasta tener el objeto a esta distancia
## horizontal (m) y a lo sumo a esta velocidad (m/s).
const STEP_TO := 0.62
const STEP_SPEED := 1.8
## Distancia del cuerpo a la que se deja un objeto (m, más medio objeto).
const SET_DISTANCE := 0.55
enum Gesture { NONE, PICK, SET }
## Soltar el clic antes de este tiempo (s) amaga; mantenerlo más, lanza.
const FEINT_TIME := 0.16
## Segundos que tarda el brazo en extenderse al lanzar.
const DELIVERY_TIME := 0.065
## El amague extiende el brazo hasta esta fracción del pase y lo recoge en este tiempo (s).
const FEINT_REACH := 0.6
const FEINT_RETURN := 0.16
## Rapidez con la que se entra y se sale de la mira, igual que con las armas.
const AIM_RATE := 6.0
## Saltando, tropezando y un instante después, lo que se lleva no se engancha en el
## escenario ni se suelta (s).
const CLEAR_TIME := 0.4
const WORLD := 1
## Trabado pero aplastado contra el cuerpo, a menos de esto del pecho (m), sigue en la mano.
const KEEP_CLOSE := 0.7

## Lo que llevaba sale lanzado de las manos.
signal thrown
## El mismo aviso, ya en el aire y con lo que lanzó.
signal launched(item: RigidBody3D)

var held: RigidBody3D
var candidate: RigidBody3D
var use_requested := false
var charge := 0.0
## Apuntando con el balón (clic derecho mantenido).
var aiming := false
## Mezcla 0..1 de la mira, para la cámara y la velocidad.
var aim_blend := 0.0
var _press_time := 0.0
## Pase sin apuntar: usa la potencia fija en vez de la carga.
var _quick := false
var _quick_power := 0.4
var _feinting := false
var _button: StringName = &""
var _throw_pending := false
var _carrier: CharacterBody3D
var _camera: Camera3D
var _pose: CarryPose
var _reach := 2.0
var _charge_time := 0.7
var _weight_limit := 15.0
var _search := PhysicsShapeQueryParameters3D.new()
var _saved_layer: int
var _saved_mask: int
var _clear_left := 0.0
var _saved_gravity: float
var _saved_rotation: bool
var _saved_ccd: bool
var _had_exception: bool
var _size: Vector3
var _obstructed := 0.0
var _lift_time := 0.0
var _windup := 0.0
var _target_hand := 1.0
var _released: RigidBody3D
var _release_grace := 0.0
var _release_shape: CollisionShape3D
var _turning := false
var _spin_basis: Basis
var _skin: Node3D
## Gesto en curso: recoger del suelo o dejar en él.
var gesture := Gesture.NONE
## Mano que se estira al recoger: -1 izquierda, +1 derecha.
var reach_side := 1
var _gesture_pose: PickupPose
var _g_time := 0.0
var _g_duration := 1.0
var _g_item: RigidBody3D
var _g_low := 0.0
var _g_contact := false
var _bend := 0.0
var _set_target := Vector3.ZERO
var _set_blend := 0.0
## Guarda en el inventario lo que se recoge en vez de llevarlo en brazos.
## Recibe el cuerpo y devuelve true si lo guardó.
var stow := Callable()
## Callable(cuerpo) -> bool: cabe en el inventario, así que el límite de peso no cuenta.
var stowable := Callable()


func setup(body: CharacterBody3D, camera: Camera3D, rig: Skeleton3D, reach: float, charge_time: float, limit: float, quick_power: float) -> void:
	_carrier = body
	_camera = camera
	_reach = reach
	_charge_time = charge_time
	_weight_limit = limit
	_quick_power = quick_power
	var sphere := SphereShape3D.new()
	# La búsqueda abarca también lo que está en el suelo o en alto; el alcance se
	# mide después en horizontal.
	sphere.radius = _reach + MAX_RISE
	_search.shape = sphere
	_search.exclude = [body.get_rid()]
	# Nunca heredar el giro ni el impulso del balón como plataforma móvil.
	body.platform_floor_layers &= ~ArenaBall.LAYER
	body.platform_wall_layers &= ~ArenaBall.LAYER
	# Recoger también balones y objetos sueltos, aunque el personaje nunca los pise.
	_search.collision_mask = body.collision_mask | ArenaBall.LAYER | ItemPickup.LAYER
	_gesture_pose = PickupPose.new()
	_gesture_pose.setup(body, rig)
	_pose = CarryPose.new()
	_pose.setup(body, rig)


func switch_ball_hand() -> void:
	# Una vez soltado el botón de pase, completar el gesto ya elegido.
	if holding_ball() and not _throw_pending:
		_target_hand = 1.0 - _target_hand


func holding_ball() -> bool:
	return is_instance_valid(held) and held.is_in_group(BALL)


func press(action: StringName) -> void:
	if action == &"block-aim":
		aiming = holding_ball()
		return
	if not is_instance_valid(held) or _button != &"":
		return
	if action == &"throw_object" or (action == &"attack" and holding_ball()):
		_button = action
		_press_time = 0.0


func release(action: StringName) -> void:
	if action == &"block-aim":
		aiming = false
		# Sin apuntar no hay potencia que elegir: la carga a medias se pierde.
		if _button == &"attack" and charge > 0.0 and not _throw_pending:
			_button = &""
			charge = 0.0
		return
	if _button == &"" or action != _button or _throw_pending:
		return
	if action == &"attack" and (_press_time < FEINT_TIME or gesture == Gesture.SET):
		_button = &""
		_feinting = gesture != Gesture.SET
		return
	_throw_pending = true


## Clic mantenido: pasado el margen del amague, carga si apunta o lanza si no.
func _advance_click(delta: float) -> void:
	_press_time += delta
	if _press_time < FEINT_TIME:
		return
	if aiming:
		charge = minf(1.0, charge + delta / _charge_time)
	else:
		_quick = true
		_throw_pending = true


## Avanza la mezcla de la mira. Verdadero si la cámara tiene que seguirla.
func update_aim(delta: float) -> bool:
	var before := aim_blend
	aim_blend = move_toward(aim_blend, 1.0 if aiming else 0.0, delta * AIM_RATE)
	return before > 0.0 or aim_blend > 0.0


func reset_aim() -> void:
	aiming = false
	aim_blend = 0.0


func cancel_charge() -> void:
	_button = &""
	_throw_pending = false
	_quick = false
	_feinting = false
	charge = 0.0
	_pose.delivery = 0.0


func _visible_from(origin: Vector3, item: RigidBody3D) -> bool:
	var query := PhysicsRayQueryParameters3D.create(origin, item.global_position,
		_carrier.collision_mask, [_carrier.get_rid(), item.get_rid()])
	query.hit_from_inside = true
	return _carrier.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _find_candidate(origin: Vector3, strength: float) -> RigidBody3D:
	_search.transform = Transform3D(Basis.IDENTITY, origin)
	var best: RigidBody3D
	var best_score := INF
	var forward := -_camera.global_basis.z.normalized()
	for hit in _carrier.get_world_3d().direct_space_state.intersect_shape(_search):
		var item := hit.collider as RigidBody3D
		if not item or item.freeze or not item.is_in_group(PICKUP) or item.has_meta(CLAIM):
			continue
		if item == _released or (item.mass > _weight_limit * (1.0 + strength) and not (stowable.is_valid() and stowable.call(item))) or item.is_queued_for_deletion():
			continue
		var offset := item.global_position - origin
		var distance := offset.length()
		# Hay que estar cerca: el alcance es horizontal, a la distancia de un brazo y
		# medio paso, sin importar si el objeto está en el suelo o a la altura del pecho.
		var flat := Vector2(offset.x, offset.z).length()
		if flat > _reach or absf(offset.y) > MAX_RISE or offset.dot(_carrier.global_basis.z.normalized()) > 0.08:
			continue
		var alignment := forward.dot(_camera.global_position.direction_to(item.global_position))
		if alignment < 0.69:
			continue
		# Prima el centro de la vista. A igual ángulo gana el objeto más cercano.
		var score := (1.0 - alignment) * 10.0 + 0.32 * distance
		if score < best_score and _visible_from(origin, item) and _visible_from(_camera.global_position, item):
			best_score = score
			best = item
	return best


## Lo que recogería ahora mismo la mano libre (sin recogerlo).
func find(height: float, strength: float) -> RigidBody3D:
	if is_instance_valid(held):
		return null
	return _find_candidate(_carrier.global_position + _carrier.global_basis.y * (height * 0.51), strength)


func _grab(item: RigidBody3D) -> void:
	held = item
	held.set_meta(CLAIM, _carrier.get_instance_id())
	held.tree_exiting.connect(_on_item_exiting, CONNECT_ONE_SHOT)
	_saved_layer = held.collision_layer
	_saved_mask = held.collision_mask
	_clear_left = 0.0
	_saved_gravity = held.gravity_scale
	_saved_rotation = held.lock_rotation
	_saved_ccd = held.continuous_cd
	var shape := held.get_node_or_null("CollisionShape3D") as CollisionShape3D
	_size = Vector3.ONE * 0.4
	if shape and shape.shape is SphereShape3D:
		_size = Vector3.ONE * (2.0 * shape.shape.radius) * shape.global_basis.get_scale()
	elif shape and shape.shape is BoxShape3D:
		_size = shape.shape.size * shape.global_basis.get_scale()
	held.sleeping = false
	held.gravity_scale = 0.0
	held.angular_velocity = Vector3.ZERO
	held.lock_rotation = true
	held.continuous_cd = true
	# Conserva su máscara contra el escenario. No tapa rayos de trepado ni de cámara.
	held.collision_layer = 0
	_had_exception = _carrier in held.get_collision_exceptions()
	if not _had_exception:
		held.add_collision_exception_with(_carrier)
	_lift_time = 0.0
	_windup = 0.0
	_target_hand = 1.0
	_pose.hand_blend = _target_hand
	_obstructed = 0.0
	candidate = null


func _on_item_exiting() -> void:
	_detach()


func _detach(grace := 0.0) -> void:
	var close_to_body := held.is_in_group(BALL)
	if close_to_body:
		grace = maxf(grace, 0.13)
	_pose.let_go()
	if held.tree_exiting.is_connected(_on_item_exiting):
		held.tree_exiting.disconnect(_on_item_exiting)
	held.remove_meta(CLAIM)
	held.gravity_scale = _saved_gravity
	held.lock_rotation = _saved_rotation
	held.continuous_cd = _saved_ccd
	_restore_world()
	held.collision_layer = _saved_layer
	if grace > 0.0 and not _had_exception:
		# Deja que el objeto salga del volumen del portador antes de volver a colisionar.
		finish_release()
		_released = held
		_release_grace = grace
		if close_to_body:
			_release_shape = held.get_node_or_null("CollisionShape3D") as CollisionShape3D
	elif not _had_exception:
		held.remove_collision_exception_with(_carrier)
	_end_turn()
	held.sleeping = false
	held = null
	aiming = false
	cancel_charge()


func finish_release() -> void:
	if is_instance_valid(_released):
		_released.remove_collision_exception_with(_carrier)
	_released = null
	_release_shape = null
	_release_grace = 0.0


func advance_release(delta: float) -> void:
	if not is_instance_valid(_released):
		return
	_release_grace -= delta
	if _release_grace > 0.0:
		return
	# Si el portador se detuvo en seco, la pelota puede quedar dentro del
	# cilindro indefinidamente. A esta altura ya la resuelve el contacto de pies.
	if _released is ArenaBall and _released.at_feet(_carrier):
		finish_release()
		return
	# En plena vuelta, el pase puede salir desde detrás del cilindro del jugador.
	# Restituir el contacto solo cuando el balón haya salido por completo.
	if is_instance_valid(_release_shape) and _release_shape.is_inside_tree():
		var probe := PhysicsShapeQueryParameters3D.new()
		probe.shape = _release_shape.shape
		# El jugador todavía tiene que ejecutar move_and_slide en este paso.
		probe.margin = _carrier.velocity.length() * delta + 0.01
		probe.transform = _release_shape.global_transform
		probe.collision_mask = _carrier.collision_layer
		for hit in _carrier.get_world_3d().direct_space_state.intersect_shape(probe):
			if hit.collider == _carrier:
				return
	finish_release()


## Vuelve a chocar con el escenario. Si quedó metido en algo, primero vuelve al
## pecho, donde el cuerpo garantiza que hay sitio.
func _restore_world() -> void:
	if held.collision_mask == _saved_mask:
		return
	var shape := held.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape and shape.is_inside_tree() and _carrier.is_inside_tree():
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape.shape
		query.transform = shape.global_transform
		query.collision_mask = WORLD
		query.exclude = [_carrier.get_rid(), held.get_rid()]
		if not _carrier.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			held.global_position = _carrier.global_position + _carrier.global_basis.y
	held.collision_mask = _saved_mask


func drop(grace := 0.0) -> void:
	_stop_gesture()
	# Soltar de golpe (derribo, obstáculo): el cuerpo sale del gesto.
	_bend = 0.0
	_gesture_pose.amount = 0.0
	_gesture_pose.reach_weight = 0.0
	use_requested = false
	candidate = null
	cancel_charge()
	if is_instance_valid(held):
		held.linear_velocity = _carrier.velocity
		_detach(grace)


func _aim() -> Vector3:
	var view := -_camera.global_basis.z.normalized()
	var start := _camera.global_position
	var end := start + view * 18.0
	var ray := PhysicsRayQueryParameters3D.create(start, end, _carrier.collision_mask,
		[_carrier.get_rid(), held.get_rid()])
	var hit := _carrier.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty() and (hit.position - held.global_position).dot(view) > 0.5:
		end = hit.position
	return held.global_position.direction_to(end)


func _throw(strength: float, spend: Callable) -> void:
	var power := _quick_power if _quick else charge
	var cost := (5.0 + 0.7 * held.mass) * power
	# Con la estamina agotada aún se puede hacer el pase corto.
	if cost > 0.0 and not spend.call(cost, &"throw_object"):
		power = 0.0
	var ball := held.is_in_group(BALL)
	var speed := lerpf(8.0, 18.0, power) if ball else lerpf(6.0, 13.5, power)
	speed *= (1.0 + 0.30 * strength) / sqrt(1.0 + 0.20 * maxf(held.mass - 0.6, 0.0))
	thrown.emit()
	var item := held
	var aim := _aim()
	_pose.follow_through(aim)
	_detach(0.13)
	item.linear_velocity = aim * speed + _carrier.velocity
	ThrownImpact.arm(item, _carrier)
	launched.emit(item)
	if not item.lock_rotation:
		item.angular_velocity = _carrier.global_basis.x.normalized() * (lerpf(5.0, 12.0, power) if ball else -2.5)


func _move_in_turn(lift: float) -> Vector3:
	var basis := _carrier.global_basis.orthonormalized()
	if not _turning:
		_turning = true
		_spin_basis = basis.transposed() * held.global_basis
		_skin = held.get_node_or_null("Visual") as Node3D
		held.linear_velocity = Vector3.ZERO
		held.freeze = true
	var grip := _pose.ball_grip(lift)
	var center := _carrier.to_global(grip.origin)
	# Si el barrido choca, las manos siguen la posición donde se detuvo el balón.
	var hit := held.move_and_collide(center - held.global_position)
	held.global_basis = basis * _pose.turn_basis() * _spin_basis
	_pose.clear_alignment()
	_pose.align_ball(grip.basis, null if hit else _skin, _spin_basis)
	return center - held.global_position


func _end_turn() -> void:
	if not _turning:
		return
	_turning = false
	_pose.roll_clearance = 0.0
	_pose.clear_alignment()
	_skin = null
	held.freeze = false
	held.sleeping = false


func tick(delta: float, height: float, strength: float, spend: Callable, show_hint: bool,
		flipping: bool, rolling: bool) -> void:
	var turning := flipping or rolling
	var use := use_requested
	use_requested = false
	var up := _carrier.global_basis.y
	var base := _carrier.global_position
	var origin := base + up * (height * 0.51)
	var progress := _advance_gesture(delta)
	if gesture == Gesture.PICK and not _g_contact:
		if not _can_reach(_g_item):
			_stop_gesture()
			return
		_gesture_pose.reach_point = _top_of(_g_item)
		_step_toward(_g_item, delta)
		if progress < 0.5:
			return
		# La mano llega al objeto: se guarda o se toma.
		_g_contact = true
		if stow.is_valid() and stow.call(_g_item):
			return
		_grab(_g_item)
	if not is_instance_valid(held):
		if gesture != Gesture.NONE:
			return
		candidate = _find_candidate(origin, strength) if use or show_hint else null
		if not use or not candidate:
			return
		# En el suelo hay gesto de agacharse; en el aire (recibir un pase) es inmediato.
		if _carrier.is_on_floor():
			_begin_gesture(Gesture.PICK, candidate, candidate.global_position.y - base.y)
			candidate = null
			return
		if stow.is_valid() and stow.call(candidate):
			candidate = null
			return
		_grab(candidate)
	else:
		# Sincronizar el último fotograma visible antes de soltar o aterrizar.
		if _turning and (use or not turning):
			_move_in_turn(smoothstep(0.0, 1.0, _windup))
		# También mientras se incorpora tras recoger: dejarlo empieza desde ahí.
		if use and gesture != Gesture.SET:
			# Con un pase preparándose, F lo cancela y suelta al instante.
			var passing := _button != &"" or _throw_pending or _feinting or charge > 0.0
			var spot := _set_point() if _carrier.is_on_floor() and not turning and not passing else {}
			if spot.is_empty():
				drop()
				return
			cancel_charge()
			_begin_gesture(Gesture.SET, held, (spot["point"] as Vector3).y - base.y)
			progress = 0.0

	if not _carrier.is_on_floor() or _carrier.is_charging or _carrier.is_stumbling:
		_clear_left = CLEAR_TIME
	else:
		_clear_left = maxf(0.0, _clear_left - delta)
	if _clear_left > 0.0:
		held.collision_mask = _saved_mask & ~WORLD
	else:
		_restore_world()
	_lift_time += delta
	var setting := gesture == Gesture.SET
	if setting:
		var spot := _set_point()
		if progress >= 0.5 or spot.is_empty():
			# Apoyado en el suelo (o ya no hay dónde): se suelta quieto.
			_g_contact = true
			held.linear_velocity = Vector3.ZERO
			held.angular_velocity = Vector3.ZERO
			_detach()
			return
		_set_target = spot["point"]
		_set_blend = smoothstep(0.0, 0.5, progress)
	if _button != &"" and not _throw_pending and not setting:
		if _button == &"attack":
			_advance_click(delta)
		else:
			charge = minf(1.0, charge + delta / _charge_time)
	var ball := held.is_in_group(BALL)
	var lift := smoothstep(0.0, 1.0, charge)
	var offset: Vector3
	if ball:
		_pose.hand_blend = move_toward(_pose.hand_blend, _target_hand, delta / HANDOFF_TIME)
		# La preparación del brazo es independiente de la potencia. Un toque
		# rápido completa el gesto sin sumar carga después de soltar el botón.
		var duration := 0.10 if _throw_pending or _feinting else 0.22
		# Si se soltó el botón en el cruce, la carga ya quedó fija. Esperar a la mano receptora.
		var raised := is_equal_approx(_windup, 1.0) and is_equal_approx(_pose.hand_blend, _target_hand)
		if _throw_pending:
			_feinting = false
			if raised:
				_pose.delivery = minf(1.0, _pose.delivery + delta / DELIVERY_TIME)
		elif _feinting:
			# El amague sale igual que el pase, pero el brazo frena a medio camino.
			if raised:
				_pose.delivery = move_toward(_pose.delivery, FEINT_REACH, delta / DELIVERY_TIME)
				_feinting = _pose.delivery < FEINT_REACH
		else:
			_pose.delivery = move_toward(_pose.delivery, 0.0, delta / FEINT_RETURN)
		var up_high := _button != &"" or _feinting or _pose.delivery > 0.0 or (aiming and not setting)
		_windup = move_toward(_windup, 1.0 if up_high else 0.0, delta / duration)
		lift = smoothstep(0.0, 1.0, _windup)
	if ball and turning:
		_pose.roll_clearance = (_size.y * 0.5 + 0.035) / up.length() if rolling else 0.0
		offset = _move_in_turn(lift)
	else:
		_end_turn()
		if ball:
			var grip := _pose.ball_grip(lift)
			offset = _carrier.to_global(grip.origin) - held.global_position
			_pose.align_ball(grip.basis, null, Basis.IDENTITY)
		else:
			var point := Vector3(0.0, height * 0.575 + 0.14 * lift, -0.51 - _size.z * 0.5)
			point.y = maxf(point.y, _size.y * 0.5 + 0.055)
			offset = _carrier.to_global(point) - held.global_position
		if setting:
			# Al dejarlo, el objeto baja desde las manos hasta su sitio en el suelo.
			offset = (held.global_position + offset).lerp(_set_target, _set_blend) - held.global_position
		# El agarre normal conserva la inercia del objeto.
		var response := 54.0 if ball else 22.0
		held.linear_velocity = (offset * minf(response, 1.0 / delta) + _carrier.velocity * 0.65).limit_length(14.0)
	_obstructed = _obstructed + delta if offset.length() > 0.60 and not setting and _clear_left <= 0.0 else 0.0
	if (_obstructed > 0.32 and held.global_position.distance_to(origin) > KEEP_CLOSE) or (_clear_left <= 0.0 and not _visible_from(origin, held)):
		drop()
		return
	_pose.place(held.global_position, _size, ball, lift)
	if _throw_pending and _lift_time >= 0.10 and (not ball or _pose.delivery >= 1.0):
		_throw(strength, spend)


## Empieza a agacharse para recoger `item` o dejar lo que lleva. `height` es la
## altura del objeto (o de su sitio) sobre los pies.
func _begin_gesture(kind: Gesture, item: RigidBody3D, height: float) -> void:
	gesture = kind
	_g_item = item
	_g_time = 0.0
	_g_contact = false
	_g_low = clampf((1.1 - height) / 0.95, 0.0, 1.0)
	var times := PICK_TIME if kind == Gesture.PICK else SET_TIME
	_g_duration = lerpf(times.x, times.y, _g_low)


## Avanza el gesto y la pose. Devuelve el progreso (0..1) del gesto en curso.
func _advance_gesture(delta: float) -> float:
	var progress := 0.0
	var target := 0.0
	if gesture != Gesture.NONE:
		_g_time += delta
		progress = minf(_g_time / _g_duration, 1.0)
		# Baja hasta la mitad (donde la mano llega) y vuelve a subir.
		target = smoothstep(0.0, 0.5, progress) if progress < 0.5 else 1.0 - smoothstep(0.5, 1.0, progress)
		if progress >= 1.0 and (gesture == Gesture.SET or _g_contact):
			gesture = Gesture.NONE
			_g_item = null
			progress = 0.0
	# Suavizado: un gesto cancelado no salta de golpe.
	_bend = move_toward(_bend, target, delta / 0.12)
	_gesture_pose.amount = _bend
	_gesture_pose.low = _g_low
	_gesture_pose.side = reach_side
	_gesture_pose.reach_weight = _bend if gesture == Gesture.PICK else move_toward(_gesture_pose.reach_weight, 0.0, delta / 0.12)
	return progress


func _stop_gesture() -> void:
	gesture = Gesture.NONE
	_g_item = null


## Cuánto baja la cadera ahora (m), para foot_ik.gd.
func gesture_dip() -> float:
	return DIP_LOW * _g_low * smoothstep(0.0, 1.0, _bend)


## Sigue al alcance mientras la mano baja: si se aleja, otro lo toma o el
## personaje deja el suelo, el gesto se cancela.
func _can_reach(item: RigidBody3D) -> bool:
	if not is_instance_valid(item) or not item.is_inside_tree() or item.is_queued_for_deletion():
		return false
	if item.has_meta(CLAIM) or item.freeze or not _carrier.is_on_floor():
		return false
	var offset := item.global_position - _carrier.global_position
	return Vector2(offset.x, offset.z).length() <= _reach + 0.5


## Punto de agarre: la parte de arriba del objeto.
func _top_of(item: RigidBody3D) -> Vector3:
	var top := 0.1
	var shape := item.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape and shape.shape is SphereShape3D:
		top = shape.shape.radius
	elif shape and shape.shape is BoxShape3D:
		top = shape.shape.size.y * 0.5
	return item.global_position + Vector3.UP * (top * 0.8 + 0.03)


## Dónde se deja lo que se lleva: delante, apoyado en el suelo. {} si no hay suelo.
func _set_point() -> Dictionary:
	var forward := -_carrier.global_basis.z
	forward.y = 0.0
	if forward.length() < 0.01:
		return {}
	forward = forward.normalized()
	var at := _carrier.global_position + forward * (SET_DISTANCE + maxf(_size.x, _size.z) * 0.5)
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.8, at + Vector3.DOWN * 0.5,
		_carrier.collision_mask, [_carrier.get_rid(), held.get_rid()])
	var hit := _carrier.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or hit.normal.y < 0.7:
		return {}
	return {"point": hit.position + Vector3.UP * (_size.y * 0.5 + 0.01)}


## Paso corto hacia el objeto mientras se agacha, para que la mano llegue.
func _step_toward(item: RigidBody3D, delta: float) -> void:
	var offset := item.global_position - _carrier.global_position
	offset.y = 0.0
	var gap := offset.length() - STEP_TO
	if gap <= 0.0:
		return
	_carrier.move_and_collide(offset.normalized() * minf(gap, STEP_SPEED * delta))
