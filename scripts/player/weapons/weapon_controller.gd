extends RefCounted
## Selección rápida para el mapa de pruebas. La entrada solo pide disparar,
## las consultas de colisión se resuelven en el siguiente paso de física.

const Pose = preload("res://scripts/player/animation/weapon_pose.gd")
const Melee = preload("res://scripts/player/melee/melee_controller.gd")
const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")
const Shot = preload("res://scripts/player/weapons/shot_effect.gd")
const Rocket = preload("res://scripts/player/weapons/rocket.gd")
const Guns = preload("res://scripts/player/weapons/gun_catalog.gd")
const Inventory = preload("res://scripts/inventory/inventory.gd")
const SLOTS := [&"unarmed", &"pistol", &"rifle", &"baton", &"staff", &"knife", &"katana", &"hammer", &"shotgun", &"smg", &"launcher", &"rail"]
const GUNS := Guns.GUNS
const RANGE := 100.0
## Segundos para cargar el lanzamiento al máximo.
const THROW_CHARGE_TIME := 0.7
## Fracción que se acerca la cámara al apuntar.
const AIM_ZOOM := 0.34
## Duración de sacar un arma del cuerpo y de guardarla (s).
const DRAW_TIME := 0.55
const HOLSTER_TIME := 0.45

## El arma sale de las manos. Player la retira del inventario y la lanza.
signal thrown(weapon: StringName, from: Transform3D, power: float)
## Un disparo propio alcanzó a algo que puede recibir daño.
signal shot_landed(target: Node3D)
## Disparó, acierte o no.
signal fired

var equipped: StringName = &"unarmed"
## Arma que sale cuando termine de guardarse la actual (&"" = ninguna en espera).
var _pending: StringName = &""
## Sacando o guardando un arma: mientras tanto no dispara, apunta ni golpea.
var switching: bool:
	get:
		return _pending != &"" or pose.draw < 1.0
var ammo := {}
var pose: Pose
var reload_left := 0.0
## Arena de armas: solo la pistola recarga (sin límite); las demás gastan lo recogido.
var pooled := false
## Clic mantenido, para las automáticas.
var _trigger := false
var cooldown := 0.0
var _last_gun: StringName
## Carga 0..1 del lanzamiento; negativa si no se está preparando.
var throw_charge := -1.0
var _throw_released := false
var _body: CharacterBody3D
var _camera: Camera3D
var _melee: Melee
## Aceptar un clic ligeramente anticipado, sin repetir por mantener pulsado.
const FIRE_BUFFER := 0.085
var _fire_requested := false
## Arrastrándose tumbado: los brazos avanzan y el arma solo se encara para usarla.
var crawling := false
## Segundos que el arma sigue encarada tras usarla durante el arrastre.
const CRAWL_HOLD := 0.6
var _crawl_hold := 0.0
var _aim_held := false
var _arm: SpringArm3D
var _arm_length: float
var _inventory: Inventory


func setup(body: CharacterBody3D, rig: Skeleton3D, camera: Camera3D, arm: SpringArm3D, melee: Melee, inventory: Inventory = null) -> void:
	_inventory = inventory
	if inventory:
		inventory.changed.connect(_on_inventory_changed)
	_body = body
	_camera = camera
	_arm = arm
	_arm_length = arm.spring_length
	_melee = melee
	pose = Pose.new()
	pose.setup(body, rig, melee.strike)
	pose.bounce = melee.bounce
	melee.strike_started.connect(pose.begin_swing)
	melee.recovery_cut.connect(pose.cut_recovery)
	for gun in GUNS:
		ammo[gun] = magazine(gun)


## Lo que cabe en el arma.
func magazine(gun: StringName) -> int:
	return int(GUNS[gun].reserve if pooled and gun != &"pistol" else GUNS[gun].capacity)


## La mejor arma de fuego que lleva y puede disparar.
func best_gun() -> StringName:
	for gun in Guns.PRIORITY:
		if owns(gun) and (ammo[gun] > 0 or gun == &"pistol"):
			return gun
	return &"unarmed"


## Cambia de arma. Con `animate`, guarda la actual en su sitio del cuerpo y saca la
## nueva; sin él (inventario, derribo, muerte...) el cambio es inmediato.
func select(slot: StringName, animate := false) -> void:
	if not animate:
		_pending = &""
		pose.draw = 1.0
		_equip(slot)
		return
	if _pending != &"":
		# A medio guardar: cambiar de idea vuelve a sacar la misma, o cambia la siguiente.
		_pending = &"" if slot == equipped else slot
		return
	if equipped == slot:
		return
	if equipped == &"unarmed":
		_equip(slot)
		pose.draw = 0.0
		return
	cancel()
	_melee.forget_queued()
	_pending = slot


## El arma elegida: la que está por salir, o la que lleva en la mano.
func selected() -> StringName:
	return _pending if _pending != &"" else equipped


func _equip(slot: StringName) -> void:
	if equipped == slot:
		return
	cancel()
	pose.set_drawn(false)
	_melee.cancel_strike()
	_melee.guard.break_guard()
	equipped = slot
	_melee.weapon = slot
	pose.weapon = slot
	pose.model.build(slot)


## Sin inventario, todas las armas están disponibles.
func owns(slot: StringName) -> bool:
	return slot == &"unarmed" or _inventory == null or _inventory.has(slot)


func _on_inventory_changed() -> void:
	if not owns(equipped):
		select(&"unarmed")


func cancel() -> void:
	_fire_requested = false
	_trigger = false
	_aim_held = false
	throw_charge = -1.0
	_throw_released = false
	reload_left = 0.0
	pose.aim = 0.0
	pose.recoil = 0.0
	pose.reload_blend = 0.0
	pose.block = 0.0
	pose.staff_low = 0.0
	_arm.spring_length = _arm_length


func press(action: StringName, allowed: bool, move: Vector2, running := false) -> bool:
	if action in SLOTS:
		if not _melee.is_busy and (action == &"unarmed" or (allowed and owns(action))):
			select(action, true)
		return true
	if equipped == &"unarmed":
		return false
	if switching:
		return true
	if action == &"throw_object":
		if allowed and throw_charge < 0.0 and not _melee.is_busy and reload_left <= 0.0 and not _fire_requested:
			throw_charge = 0.0
			_throw_released = false
			_aim_held = false
		return true
	# Preparando el lanzamiento, el resto de acciones del arma esperan.
	if throw_charge >= 0.0 and action in [&"attack", &"block-aim", &"reload-grab", &"bow", &"kick"]:
		return true
	if action == &"bow":
		return _melee.is_busy or reload_left > 0.0
	if action == &"kick":
		return cooldown > 0.0 or reload_left > 0.0 or _fire_requested
	if equipped not in GUNS:
		if action != &"attack":
			return false
		if allowed or _melee.must_wait():
			_melee.press(action, move, running, Catalog.WEAPONS[equipped].kind)
		return true
	var ready := allowed and not _melee.is_busy and reload_left <= 0.0
	match action:
		&"block-aim":
			_aim_held = allowed
		&"attack":
			_trigger = ready
			if ready and cooldown <= FIRE_BUFFER and ammo[equipped] > 0:
				_fire_requested = true
		&"reload-grab":
			if ready and not _fire_requested and ammo[equipped] < magazine(equipped) \
					and (not pooled or equipped == &"pistol"):
				reload_left = GUNS[equipped].reload
		_:
			return false
	return true


func release(action: StringName) -> void:
	if action == &"throw_object" and throw_charge >= 0.0:
		_throw_released = true
	if action == &"block-aim":
		_aim_held = false
	if action == &"attack":
		_trigger = false


## Acerca la cámara al apuntar (0..1), con un arma o con el balón.
func zoom(amount: float) -> void:
	_arm.spring_length = _arm_length * (1.0 - AIM_ZOOM * amount)


## Usar la pulsación desde el primer cuadro, sin depender de la mezcla visual.
func aiming(orbit: bool) -> bool:
	return _aim_held and equipped in GUNS and _gun_ready(orbit)


func _gun_ready(orbit: bool) -> bool:
	return not orbit and not _melee.is_busy and reload_left <= 0.0


func tick(delta: float, allowed: bool, orbit: bool, stowed := false) -> void:
	cooldown = maxf(0.0, cooldown - delta)
	_advance_switch(delta, allowed)
	if equipped == &"unarmed":
		return
	if stowed:
		cancel()
		pose.set_drawn(false)
		return
	pose.side = _melee.lead_side
	# Durante una maniobra el arma sigue en la mano, pero no se usa.
	var blocked := not allowed or _melee.stagger_left > 0.0
	# Desviada, el arma rebota en las manos en vez de seguir al brazo aturdido.
	pose.loose_target = blocked and not (allowed and _melee.bounce.is_busy())
	pose.set_drawn(true)
	if pose.lying != &"":
		_crawl_hold = maxf(0.0, _crawl_hold - delta)
		if _aim_held or _fire_requested or cooldown > 0.0 or reload_left > 0.0 or throw_charge >= 0.0 or switching:
			_crawl_hold = CRAWL_HOLD
		# Tumbado las varas no golpean: van en la mano y solo se pueden lanzar.
		pose.loose_target = blocked or equipped not in GUNS or (crawling and _crawl_hold <= 0.0)
	if blocked or switching:
		cancel()
		if _melee.bounce.is_busy():
			_update_rod_clearance()
		return
	var block_rate := 1.0 / Pose.STAFF_GUARD_TIME if Catalog.is_long(equipped) else 9.0
	# Con escudo bloquea el otro brazo: el arma se queda en su sitio.
	var blocking := _melee.guard.active and not _melee.shield
	pose.block = move_toward(pose.block, 1.0 if blocking else 0.0, block_rate * delta)
	if Catalog.is_long(equipped):
		pose.staff_side = _melee.lead_blend
		var low := 1.0 if _melee.guard.low else 0.0
		pose.staff_low = low if is_zero_approx(pose.block) else move_toward(pose.staff_low, low, block_rate * delta)
	if equipped not in GUNS and pose.lying == &"":
		_update_rod_clearance()
	if throw_charge >= 0.0:
		throw_charge = minf(1.0, throw_charge + delta / THROW_CHARGE_TIME)
		pose.aim = move_toward(pose.aim, 0.0, delta * 6.0)
		zoom(pose.aim)
		if _throw_released and (pose.gripping() or (pose.lying != &"" and equipped not in GUNS)):
			var weapon := equipped
			var power := throw_charge
			throw_charge = -1.0
			_throw_released = false
			thrown.emit(weapon, pose.model.global_transform, power)
		return
	if equipped not in GUNS:
		return
	var gun: Dictionary = GUNS[equipped]
	if pooled and ammo[equipped] == 0 and cooldown <= 0.0 and reload_left <= 0.0:
		# Sin munición: la pistola recarga sola y las demás se cambian por otra.
		if equipped == &"pistol":
			reload_left = gun.reload
		else:
			select(best_gun(), true)
			return
	if reload_left > 0.0:
		reload_left = maxf(0.0, reload_left - delta)
		pose.reload_blend = sin(PI * reload_left / gun.reload)
		if reload_left == 0.0:
			ammo[equipped] = magazine(equipped)
	var ready := _gun_ready(orbit)
	pose.aim = move_toward(pose.aim, 1.0 if _aim_held and ready else 0.0, delta * 6.0)
	zoom(pose.aim * float(gun.get("zoom", 1.0)))
	# Primero sale el disparo, después sube el cañón.
	var elapsed := float(gun.interval) - cooldown
	pose.recoil = smoothstep(0.018, 0.065, elapsed) * (1.0 - smoothstep(0.065, 0.22, elapsed)) if _last_gun == equipped else 0.0
	if orbit:
		pose.aim_point = Vector3.FORWARD * RANGE
	else:
		var origin := _camera.global_position
		var end := origin - _camera.global_basis.z.normalized() * RANGE
		var sight := _ray(origin, end)
		pose.aim_point = _body.to_local(sight.get("position", end))
		# Una cámara al volver de la órbita puede mirar detrás del hombro.
		if pose.aim_point.z >= 0.0:
			pose.aim_point = Vector3.FORWARD * RANGE
			ready = false
	if _trigger and gun.get("auto", false) and cooldown <= 0.0 and ammo[equipped] > 0:
		_fire_requested = true
	if not ready:
		_fire_requested = false
	elif _fire_requested and cooldown <= 0.0 and (pose.lying == &"" or pose.gripping()):
		_fire(gun)
		_fire_requested = false


## Termina de golpe el cambio en curso (para pruebas, o si algo lo interrumpe).
func finish_switch() -> void:
	if _pending != &"":
		var next := _pending if owns(_pending) else &"unarmed"
		_pending = &""
		_equip(next)
	pose.draw = 1.0


## Avanza el gesto de sacar o guardar. Si empieza una maniobra a medias, el cambio
## se completa de golpe, como antes de tener la animación.
func _advance_switch(delta: float, allowed: bool) -> void:
	if not switching:
		return
	var instant := not allowed or _melee.stagger_left > 0.0 or (pose.lying != &"" and equipped not in GUNS)
	if _pending != &"":
		pose.draw = 0.0 if instant else move_toward(pose.draw, 0.0, delta / HOLSTER_TIME)
		if pose.draw > 0.0:
			return
		var next := _pending if owns(_pending) else &"unarmed"
		_pending = &""
		_equip(next)
		pose.draw = 1.0 if next == &"unarmed" or instant else 0.0
		return
	pose.draw = 1.0 if instant else move_toward(pose.draw, 1.0, delta / DRAW_TIME)


## Al volver del rebote, la guardia también tiene que caber frente a la pared.
## Se consulta la pose libre para no alternar entre tocar y soltar la superficie.
func _update_rod_clearance() -> void:
	var grip := pose.rod_grip(_melee.shown)
	# Este sondeo precede a la flexión de piernas y al giro de hombros del rig.
	# Anticipar el plano del suelo sin ampliar la consulta de daño.
	var margin := 0.30 if _melee.shown.is_busy() and grip.basis.z.y > 0.0 else 0.08
	var hit := _ray(grip.origin, grip.origin - grip.basis.z * (pose.model.rod_length + margin))
	pose.rod_plane = Plane()
	if not hit.is_empty() and hit.normal != Vector3.ZERO and Melee.is_hard_surface(hit.collider):
		pose.rod_plane = _body.global_transform.affine_inverse() * Plane(hit.normal, hit.position)


## Punto global que mira la cámara (hasta RANGE), para apuntar sin arma principal.
func sight_point() -> Vector3:
	var origin := _camera.global_position
	var end := origin - _camera.global_basis.z.normalized() * RANGE
	return _ray(origin, end).get("position", end)


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	# Las rampas invisibles de escalera no detienen las balas; los peldaños sí.
	var mask: int = (_body.collision_mask & ~preload("res://scripts/stairs.gd").RAMP_LAYER) | 2
	var query := PhysicsRayQueryParameters3D.create(from, to, mask, [_body.get_rid()])
	query.hit_from_inside = true
	return _body.get_world_3d().direct_space_state.intersect_ray(query)


func _fire(gun: Dictionary) -> void:
	fired.emit()
	ammo[equipped] -= 1
	cooldown = gun.interval
	_last_gun = equipped
	var muzzle := _body.to_global(pose.firearm_grip() * pose.model.muzzle)
	var chest := _body.to_global(pose.chest())
	var point := _body.to_global(pose.aim_point)
	var heavy: bool = Guns.is_long(equipped) and not gun.get("auto", false)
	if gun.has("rocket_speed"):
		_fire_rocket(muzzle, chest, point, gun)
		return
	var spread := float(gun.get("spread", 0.0))
	for i in int(gun.get("pellets", 1)):
		fire_line(muzzle, chest, _scatter(muzzle, point, spread), gun, heavy, i > 0)


## Desvía el tiro al azar dentro de un cono.
func _scatter(muzzle: Vector3, point: Vector3, spread: float) -> Vector3:
	if spread <= 0.0:
		return point
	var forward := muzzle.direction_to(point)
	var side := forward.cross(Vector3.UP if absf(forward.y) < 0.99 else Vector3.RIGHT).normalized()
	var off := side.rotated(forward, randf() * TAU) * tan(spread) * sqrt(randf())
	return muzzle + (forward + off).normalized() * RANGE


func _fire_rocket(muzzle: Vector3, chest: Vector3, point: Vector3, gun: Dictionary) -> void:
	# Con la boca del arma dentro de una pared, sale desde el pecho.
	if not _ray(chest, muzzle).is_empty() or (point - muzzle).dot(-_body.global_basis.z) <= 0.0:
		muzzle = chest
	var rocket := Rocket.new()
	_body.get_parent().add_child(rocket)
	var mask: int = (_body.collision_mask & ~preload("res://scripts/stairs.gd").RAMP_LAYER) | 2
	rocket.launch(_body, muzzle, point, gun, mask, shot_landed.emit)
	var flash := Shot.new()
	_body.add_child(flash)
	flash.play_shot(muzzle, muzzle, false, true)


## Traza un disparo desde la boca del arma hacia `point` (global) y aplica el impacto.
## También lo usa la pistola de la mano secundaria.
func fire_line(muzzle: Vector3, chest: Vector3, point: Vector3, gun: Dictionary, heavy := false, quiet := false) -> void:
	# La cámara puede ver por encima del obstáculo, o el cañón atravesarlo.
	# Comprobar el tramo interior antes de trazar desde la boca del arma.
	var hit := _ray(chest, muzzle)
	if not hit.is_empty():
		muzzle = chest
	elif (point - muzzle).dot(-_body.global_basis.z) > 0.0:
		hit = _ray(muzzle, point + muzzle.direction_to(point) * 0.02)
	else:
		muzzle = chest
		hit = _ray(chest, point + chest.direction_to(point) * 0.02)
	if not hit.is_empty():
		point = hit.position
		var target: Node3D = hit.collider
		if target.has_method(&"receive_shot"):
			# Un escudo detiene la bala antes del cuerpo.
			var stopped: Variant = target.call(&"receive_shot", muzzle.direction_to(point), point, gun.damage, gun.impulse)
			if stopped != null:
				point = stopped
			shot_landed.emit(target)
		elif target.has_method(&"take_damage"):
			target.take_damage(0.0, gun.damage)
			shot_landed.emit(target)
		if target is RigidBody3D:
			target.apply_impulse(muzzle.direction_to(point) * gun.impulse, point - target.global_position)
	var effect := Shot.new()
	_body.add_child(effect)
	effect.play_shot(muzzle, point, not hit.is_empty(), heavy, quiet)
