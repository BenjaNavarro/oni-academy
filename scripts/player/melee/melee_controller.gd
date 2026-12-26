extends RefCounted
## Combate cuerpo a cuerpo de un personaje, con manos, pies y varas.
##
## - bow: cambia el hombro adelantado y el lado de la cámara.
## - attack: puñetazo o vara direccional. Una pulsación es un golpe, aunque se suelte.
## - kick: patada direccional, con las mismas direcciones que el puñetazo.
## - block-aim: guardia. Un toque desvía (parry); mantenida, bloquea. Durante la
##   preparación de un golpe de mano, amaga. Con `click_deflect`, atacar con la guardia
##   puesta justo antes del impacto también desvía, y ese golpe sigue como réplica.
## - offhand_strike: golpe con el arma de la mano secundaria.
## - shield_bash: con escudo, golpe con él; en carrera, carga.
##
## Con escudo (`shield`) el bloqueo cuesta menos, no deja pasar daño, detiene las
## balas y rechaza más al atacante. Las patadas y la vara larga lo castigan más.
##
## Player decide cuándo el personaje puede actuar y pone los costos; las reglas del
## combate viven aquí y solo hablan con él mediante `Context`.

const Audio = preload("res://scripts/player/melee/melee_audio.gd")
const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")
const Strike = preload("res://scripts/player/melee/melee_strike.gd")
const StaffFootwork = preload("res://scripts/player/melee/staff_footwork.gd")
const Guard = preload("res://scripts/player/melee/melee_guard.gd")
const CharacterStats = preload("res://scripts/stats/character_stats.gd")
const PosturePool = preload("res://scripts/stats/posture_pool.gd")
const STAIR_RAMP_LAYER := preload("res://scripts/stairs.gd").RAMP_LAYER

signal shoulder_changed(side: int)
signal strike_started(kind: int, cut: int)
signal feinted
## `result` es un Guard.Result del defensor.
signal hit_landed(target: Node3D, result: int)
signal parried
## Este personaje desvió un golpe, con el clic de ataque o con la guardia.
signal deflected(clicked: bool)
## La guardia va a cortar la recuperación del golpe propio.
signal recovery_cut
signal staggered
## El escudo detuvo un golpe o una bala.
signal shield_blocked

## Tiempo que se mantiene la guardia visible tras actuar.
const COMBAT_LINGER := 2.0
## Una única entrada anticipada. No cuesta estamina hasta iniciar el golpe.
const BUFFER_TIME := 0.38
## La guardia pulsada antes de tiempo sale en cuanto puede. Aturdido se guarda menos:
## hay que leer el siguiente golpe, no dejar el botón puesto.
const GUARD_BUFFER := 0.20
const GUARD_BUFFER_STUN := 0.10
## Fracción de la recuperación propia desde la que se puede cubrir.
const GUARD_FROM_CONTACT := 0.15
const GUARD_FROM_WHIFF := 0.35
const GUARD_FROM_FEINT := Strike.FEINT_PEAK
## Fracción de la recuperación desde la que sale el siguiente golpe.
const LINK_CONTACT := 0.19
const LINK_WHIFF := 0.56
## El puño sale más rápido y recupera más; con esto, enlazar cuesta lo mismo que antes.
const PUNCH_SNAP := 0.76
const LINK_PUNCH := 0.285
const FEINT_REFUND := 0.7
## Tras un desvío el siguiente golpe prepara más rápido y pega más fuerte.
const RIPOSTE_TIME := 0.7
const RIPOSTE_WINDUP := 0.6
const RIPOSTE_DAMAGE := 1.25
## Con la postura rota no hay defensa: el golpe hiere más.
const EXPOSED_DAMAGE := 1.5
## Desviar un golpe que arrolla deja pasar la mitad que bloquearlo.
const PARRY_TRAMPLE := 0.5
## Frenado de un cuerpo empujado (m/s²), aturdido o en guardia.
const RECOIL_BRAKE := 13.0
const PARRY_STAGGER := 0.55
const PARRY_POSTURE_LOSS := 22.0
## La postura que quita un desvío tarda más en volver: desviar varias veces la rompe.
const PARRY_POSTURE_DELAY := 1.5
## Con el desvío con clic, el toque de guardia solo salva: aturde poco y no abre réplica.
const TAP_STAGGER := 0.32
const TAP_POSTURE_LOSS := 14.0
const CLICK_STAGGER := 0.70
const CLICK_POSTURE_LOSS := 30.0
const BLOCK_TRAUMA := 0.2
const BLOCK_POSTURE := 0.6
const BLOCK_STAMINA := 0.25
const BLOCK_RECOIL := 0.08
## Parte de la estamina que devuelve un golpe que entra limpio.
const HIT_REFUND := 0.5
## Pausa del golpe al conectar: más peso, más pausa.
const PAUSE_LIGHT := 0.033
const PAUSE_MEDIUM := 0.050
const PAUSE_HEAVY := 0.070
## El silbido se adelanta al golpe para que su punto fuerte coincida con el contacto.
const SWING_LEAD := 0.06
## Lo que cuesta bloquear con el arma tomada con las dos manos.
const BOTH_HANDS_BLOCK := 0.7
## Con dos armas, la otra mano entra antes: fracción de la recuperación que espera.
const DUAL_LINK := 0.34
## Bloqueo con escudo: fracción de la postura del golpe que cuesta en estamina y postura.
const SHIELD_BLOCK_STAMINA := 0.16
const SHIELD_BLOCK_POSTURE := 0.3
## Patadas y vara larga empujan el escudo: cuestan más postura.
const SHIELD_HEAVY_POSTURE := 0.65
const SHIELD_PUSHBACK := 0.3
const SHIELD_RECOIL := 0.26
## Bala detenida: estamina y postura por punto de impulso del arma.
const SHIELD_SHOT_STAMINA := 2.2
const SHIELD_SHOT_POSTURE := 1.5
## Fracción de la velocidad permitida mientras se combate.
const SPEED_GUARD := 0.55
const SPEED_WINDUP := 0.95
const SPEED_ACTIVE := 0.85
const SPEED_RECOVER := 0.95
const SPEED_STAGGER := 0.3
## Un golpe solo alcanza lo que está delante (coseno del ángulo máximo).
const FRONT_COS := 0.15
## Más estrecho que la zona de daño. La punta recorre menos de un diámetro
## entre muestras, incluso con la vara larga en diagonal.
const ROD_CONTACT_RADIUS := 0.05
const ROD_SAMPLES := 52
## Un desvío lanza el arma hacia atrás con más fuerza que un bloqueo.
const PARRY_BOUNCE := 1.7


## Lo que el controlador necesita del personaje que lo usa.
class Context extends RefCounted:
	var body: CharacterBody3D
	var stats: CharacterStats
	## Transformación global de la empuñadura en la fase activa.
	var rod_grip: Callable
	var posture: PosturePool
	## (costo: float, accion: StringName) -> bool
	var spend_stamina: Callable
	## (cantidad: float, accion: StringName) -> void
	var refund_stamina: Callable
	## (trauma: float) -> void
	var take_damage: Callable
	## (lado: int) -> void. +1 cámara sobre el hombro derecho, -1 sobre el izquierdo.
	var set_camera_side: Callable
	var posture_delay := 1.0
	## (cantidad: float) -> void. El personaje decide si se cae.
	var lose_balance: Callable
	## () -> bool. En una esquiva o un paso: el golpe que se pida sale al terminar.
	var is_evading: Callable


## Un golpe en vuelo hacia un defensor.
class Hit extends RefCounted:
	var attacker: Node3D
	var source: RefCounted
	var kind := 0
	var cut := 0
	var direction := Vector3.ZERO
	var trauma := 0.0
	var posture := 0.0
	## Equilibrio que quita si entra limpio.
	var topple := 0.0
	## Parte del empuje y del desequilibrio que atraviesa la guardia (0..1).
	var trample := 0.0
	var knockback := 0.0
	var hitstun := 0.0
	var low := false
	var overhead := false
	var side := 1


## Arma en la mano principal. Decide los valores de los golpes con arma.
var weapon: StringName = &"unarmed"
## Arma corta en la mano secundaria (&"" si no hay): los golpes alternan de mano.
var off_weapon: StringName = &""
## El arma principal va tomada con las dos manos.
var both_hands := false
## Hombro adelantado: +1 derecho, -1 izquierdo.
var lead_side := 1
## Valor suavizado de lead_side (-1..1) para la pose.
var lead_blend := 1.0
## 0 relajado, 1 en postura de combate.
var readiness := 0.0
var strike := Strike.new()
## El arma rebotando en la guardia de otro. Es solo la imagen: los tiempos del golpe
## bloqueado y del aturdimiento no cambian.
var bounce := Strike.new()
## El golpe que se ve.
var shown: Strike:
	get:
		return bounce if bounce.is_busy() else strike
## Combate enlazado: el clic siempre golpea, las entradas esperan su turno, la guardia
## sale de la recuperación y atacar no frena ni agota. Falso, las reglas anteriores.
var fluid := true:
	set(value):
		fluid = value
		guard.fluid = value
## Atacar desde la guardia en el instante del impacto desvía. Solo en el combate enlazado.
var click_deflect := false
var staff_step := StaffFootwork.new()
var guard := Guard.new()
## Lleva un escudo en la mano secundaria.
var shield := false:
	set(value):
		shield = value
		guard.shield = value
## Sacudida del escudo al detener algo (1 → 0), para la pose.
var shield_impact := 0.0
var stagger_left := 0.0
var riposte_left := 0.0
var lunge_left := 0.0
var lunge_velocity := Vector3.ZERO
## Arrastre de un golpe que arrolla la guardia. Se retrocede sin bajarla.
var shove := Vector3.ZERO
var reaction := Vector3.ZERO
## Latigazo de la cabeza al recibir (x: hacia atrás +, y: giro hacia la izquierda +).
var head_snap := Vector2.ZERO
var impact_left := 0.0
var _air_allowed := false
var _air_used := false
var _crouched := false
var _swept_to := 0.0

var is_shoved: bool:
	get:
		return shove != Vector3.ZERO
var is_lunging: bool:
	get:
		return lunge_left > 0.0
## Postura rota: abierto a un contraataque.
var exposed: bool:
	get:
		return _ctx != null and _ctx.posture.is_broken
var is_busy: bool:
	get:
		return strike.is_busy() or stagger_left > 0.0

var _ctx: Context
var _free := false
var _combat_time := 0.0
var _alternate := 0
var _buffered_kind := -1
var _buffer_left := 0.0
var _buffered_cut := 0
var _buffered_move := Vector2.ZERO
var _buffered_low := false
var _buffered_off := false
var _swung := -1
var _whoosh: AudioStreamPlayer3D
var _lunge_total := 0.0
## Velocidad hacia delante al empezar la estocada: el impulso nunca baja de ella.
var _lunge_entry := 0.0
## Guardia pulsada que espera poder salir.
var _guard_wait := 0.0
## Cubrirse al recuperarse no adelanta el siguiente golpe: lo que faltaba para enlazarlo.
var _link_wait := 0.0
var _sweep_shape := SphereShape3D.new()
var _rod_shape := CapsuleShape3D.new()
var _solid_rod := CapsuleShape3D.new()


func setup(context: Context) -> void:
	_ctx = context


# =============================================================================
# ENTRADA
# =============================================================================

## Devuelve verdadero si la acción era de combate (aunque no se pudiera ejecutar).
func press(action: StringName, move: Vector2, running: bool, kind := Catalog.Kind.PUNCH) -> bool:
	match action:
		&"bow":
			_swap_shoulder()
		&"block-aim":
			_buffered_kind = -1
			_feint_attack()
			# Solo se cobra estamina al absorber un impacto en receive().
			var allowed := _free and not is_busy
			guard.press(allowed)
			guard.tick(0.0, allowed)
			if fluid and not allowed and (is_busy or _ctx.is_evading.call()):
				_guard_wait = GUARD_BUFFER_STUN if stagger_left > 0.0 else GUARD_BUFFER
				if strike.feint:
					# El amague termina de insinuarse antes de cubrirse.
					_guard_wait = maxf(_guard_wait, strike.time_until(GUARD_FROM_FEINT) + 0.03)
		&"attack":
			# El golpe sale igual, sin esperar a saber si desvía.
			var guarded := _deflects_by_click() and guard.active and guard.held
			var before := strike.sequence
			_request(kind, move, running)
			if guarded and (strike.sequence != before or _buffered_kind >= 0):
				guard.open_click()
		&"kick":
			_request(Catalog.Kind.KICK, move, running)
		&"offhand_strike":
			if off_weapon != &"":
				_request(Catalog.Kind.BATON, move, running, true)
		&"shield_bash":
			if shield:
				_request(Catalog.Kind.BASH, move, running)
		_:
			return false
	return true


func release(action: StringName) -> void:
	match action:
		&"attack":
			if fluid:
				return
			if _buffered_kind in [Catalog.Kind.PUNCH, Catalog.Kind.BATON, Catalog.Kind.STAFF]:
				# El siguiente ataque aún no empezó. Retirarlo no cuesta estamina.
				_buffered_kind = -1
			else:
				_feint_attack()
		&"block-aim":
			guard.release()


func _feint_attack() -> void:
	if strike.try_feint():
		guard.click_left = 0.0
		_hush()
		_ctx.refund_stamina.call(float(strike.tech.stamina) * FEINT_REFUND, strike.tech.action_id)
		feinted.emit()


func _swap_shoulder() -> void:
	# A mitad de un golpe cambiar de lado dejaría la mano equivocada golpeando.
	if strike.phase == Strike.Phase.WINDUP or strike.phase == Strike.Phase.ACTIVE:
		return
	lead_side = -lead_side
	_alternate = 0
	_ctx.set_camera_side.call(lead_side)
	shoulder_changed.emit(lead_side)


func _request(kind: int, move: Vector2, running: bool, off := false) -> void:
	var airborne := not _free and _air_allowed and kind == Catalog.Kind.KICK and not _air_used
	var waiting := must_wait()
	if waiting:
		airborne = false
	elif (not _free and not airborne) or stagger_left > 0.0:
		return
	# Manda lo último que se pidió.
	_guard_wait = 0.0
	var low := _crouched and not airborne
	var cut := Catalog.directed_cut(kind, move, running and not airborne, lead_side, low)
	if strike.is_busy() or waiting:
		if strike.is_busy() and (airborne or bool(strike.tech.aerial)):
			return
		_buffered_kind = kind
		_buffered_cut = cut
		_buffered_move = move
		_buffered_low = low
		_buffered_off = off
		_buffer_left = BUFFER_TIME
		return
	_start(kind, cut, low, move, airborne, off)


## Aturdido, esquivando o recién cubierto, el golpe pedido se guarda en vez de perderse.
func must_wait() -> bool:
	return fluid and (stagger_left > 0.0 or _link_wait > 0.0 or _ctx.is_evading.call())


## Olvida lo que estaba por salir (al cambiar de arma).
func forget_queued() -> void:
	_buffered_kind = -1
	_guard_wait = 0.0


func _deflects_by_click() -> bool:
	return fluid and click_deflect


## Cubrirse sin intentar el desvío.
func waive_parry() -> void:
	guard.parry_left = 0.0
	_guard_wait = 0.0


func _start(kind: int, cut: int, low: bool, move: Vector2, aerial := false, off := false) -> void:
	_buffered_kind = -1
	var rod := kind in [Catalog.Kind.BATON, Catalog.Kind.STAFF]
	if _combat_time <= 0.0:
		_alternate = 0
	off = rod and off_weapon != &"" and (off or _alternate % 2 == 1)
	if off and cut in [Catalog.Cut.LEFT, Catalog.Cut.RIGHT] and Catalog.classify(move, false) == Catalog.Cut.STRAIGHT:
		# Sin dirección, cada mano golpea hacia dentro.
		cut = Catalog.Cut.RIGHT if lead_side > 0 else Catalog.Cut.LEFT
	var tech := Catalog.technique(kind, cut, low, aerial, _ctx.stats, off_weapon if off else weapon)
	tech["off_hand"] = off
	tech["fluid"] = fluid
	if fluid and kind == Catalog.Kind.PUNCH:
		var saved := float(tech.active) * (1.0 - PUNCH_SNAP)
		tech["active"] -= saved
		tech["recover"] += saved
	if rod and (off or both_hands):
		var changes: Dictionary = Catalog.OFF_HAND if off else Catalog.BOTH_HANDS
		for field in changes:
			tech[field] *= changes[field]
	var action_id: StringName = &"melee_punch" if kind == Catalog.Kind.PUNCH else &"melee_kick"
	if rod:
		action_id = &"melee_weapon"
	if not _ctx.spend_stamina.call(float(tech.stamina), action_id):
		return
	tech["action_id"] = action_id
	var side := (-lead_side if off else lead_side) if rod else Catalog.limb_side(kind, cut, lead_side, _alternate)
	# El brazo del escudo es el contrario: solo él golpea con el escudo y no da puñetazos.
	if kind == Catalog.Kind.BASH:
		side = -lead_side
	elif shield and kind == Catalog.Kind.PUNCH:
		side = lead_side
	tech["riposte"] = riposte_left > 0.0
	riposte_left = 0.0
	_air_used = aerial
	bounce.interrupt()
	guard.active = false
	guard.parry_left = 0.0
	strike.begin(kind, cut, side, tech, RIPOSTE_WINDUP if tech.riposte else 1.0)
	staff_step.begin(strike, move)
	_combat_time = COMBAT_LINGER
	strike_started.emit(kind, cut)


# =============================================================================
# PASO DE FÍSICA
# =============================================================================

## Puede cambiar entre dos pasos de física (p. ej. C y V en el mismo instante).
func set_stance(free: bool, aerial: bool, crouched: bool) -> void:
	_free = free
	_air_allowed = aerial
	_crouched = crouched
	guard.low = crouched


func tick(delta: float) -> void:
	if _ctx.body.is_on_floor():
		_air_used = false
	if not _free and strike.is_busy() and not (_air_allowed and strike.tech.aerial):
		cancel_strike()
	if not _free:
		guard.click_left = 0.0
	stagger_left = maxf(0.0, stagger_left - delta)
	riposte_left = maxf(0.0, riposte_left - delta)
	shield_impact = maxf(0.0, shield_impact - delta * 5.0)
	# Sin el escudo en la mano el golpe con él no puede continuar.
	if not shield and strike.is_busy() and strike.kind == Catalog.Kind.BASH:
		cancel_strike()
	_combat_time = maxf(0.0, _combat_time - delta)
	# Durante el golpe propio la entrada espera lo que haga falta: un arma lenta tarda más
	# en enlazar, y ningún clic se pierde.
	if not (fluid and strike.is_busy()):
		_buffer_left = maxf(0.0, _buffer_left - delta)
	_link_wait = maxf(0.0, _link_wait - delta)
	_tick_guard_wait(delta)
	guard.tick(delta, _free and not is_busy)
	_tick_stance(delta)
	# Pausa local en el contacto. La cámara, la gravedad y el resto del mundo siguen.
	var advance := maxf(0.0, delta - impact_left)
	impact_left = maxf(0.0, impact_left - delta)
	reaction *= exp(-11.0 * advance)
	head_snap *= exp(-13.0 * advance)
	if advance > 0.0:
		bounce.tick(advance)
		_tick_strike(advance)
	_tick_lunge(delta)
	shove = shove.move_toward(Vector3.ZERO, RECOIL_BRAKE * delta)
	if _buffer_left <= 0.0:
		_buffered_kind = -1
	if _buffered_kind < 0 or not _free or stagger_left > 0.0 or _link_wait > 0.0:
		return
	if fluid and _ctx.is_evading.call():
		return
	if strike.is_busy():
		if strike.phase != Strike.Phase.RECOVER or strike.rebound_from >= 0.0:
			return
		if strike.progress() < _link_from():
			return
	_start(_buffered_kind, _buffered_cut, _buffered_low, _buffered_move, false, _buffered_off)


## Fracción de la recuperación desde la que sale el siguiente golpe.
func _link_from() -> float:
	if strike.feint:
		return Strike.FEINT_LINK
	if strike.blocked:
		# Un bloqueo quita la iniciativa, no corta el intercambio.
		return LINK_WHIFF if fluid else INF
	# El contacto adelanta la siguiente oportunidad, sin contar golpes.
	var from := LINK_WHIFF
	if not strike.hit_targets.is_empty():
		from = LINK_PUNCH if fluid and strike.kind == Catalog.Kind.PUNCH else LINK_CONTACT
	if off_weapon != &"" and strike.kind == Catalog.Kind.BATON:
		from = minf(from, DUAL_LINK)
	return from


## La guardia pedida a destiempo sale al acabar la esquiva o el aturdimiento, o corta la
## recuperación del golpe propio. La fase activa no se cancela. Pulsada poco antes, desvía;
## si solo se mantenía, bloquea.
func _tick_guard_wait(delta: float) -> void:
	if not fluid:
		return
	# Antes de descontar: pulsada en el último paso posible, todavía cuenta.
	var fresh := _guard_wait > 0.0
	_guard_wait = maxf(0.0, _guard_wait - delta)
	if not _free or stagger_left > 0.0 or _ctx.is_evading.call():
		return
	var parries := fresh and guard.lockout_left <= 0.0
	if strike.is_busy():
		# Con otro golpe en cola se sigue atacando, salvo que se acabe de pedir la guardia.
		if not (parries or guard.held) or (_buffered_kind >= 0 and not fresh):
			return
		if strike.phase != Strike.Phase.RECOVER or strike.rebound_from >= 0.0 or strike.progress() < _guard_from():
			return
		_link_wait = strike.time_until(minf(_link_from(), 1.0))
		var queued := _buffered_kind
		recovery_cut.emit()
		cancel_strike()
		_buffered_kind = queued
	if fresh:
		var held := guard.held
		guard.press(true)
		guard.held = held
		_guard_wait = 0.0


func _guard_from() -> float:
	if strike.feint:
		return GUARD_FROM_FEINT
	return GUARD_FROM_WHIFF if strike.hit_targets.is_empty() else GUARD_FROM_CONTACT


func _tick_stance(delta: float) -> void:
	lead_blend = move_toward(lead_blend, float(lead_side), delta * 6.0)
	var ready := guard.active or strike.is_busy() or (_free and (stagger_left > 0.0 or _combat_time > 0.0))
	readiness = move_toward(readiness, 1.0 if ready else 0.0, delta * 5.0)


func _tick_strike(delta: float) -> void:
	var was_active := strike.phase == Strike.Phase.ACTIVE
	var event := strike.tick(delta)
	if fluid and strike.phase == Strike.Phase.WINDUP and strike.time_until(1.0) <= SWING_LEAD:
		_swing_sound()
	if event == Strike.Event.STARTED_ACTIVE:
		_begin_active()
	if strike.phase == Strike.Phase.ACTIVE:
		_sweep(strike.active_sweep())
	elif was_active and strike.phase == Strike.Phase.RECOVER:
		_sweep(1.0)


## Una vez por golpe.
func _swing_sound() -> void:
	if _swung == strike.sequence:
		return
	_swung = strike.sequence
	_whoosh = Audio.swing(_ctx.body, strike.kind, fluid)


## El golpe no llegó a salir: callar su silbido.
func _hush() -> void:
	if is_instance_valid(_whoosh):
		_whoosh.queue_free()
	_whoosh = null


func _begin_active() -> void:
	# Un amague conserva la mano para poder completar el mismo directo.
	if strike.kind == Catalog.Kind.PUNCH and Catalog.travel_sign(strike.cut) == 0:
		_alternate = 1 - _alternate
	elif strike.kind == Catalog.Kind.BATON and off_weapon != &"":
		_alternate = 0 if strike.tech.off_hand else 1
	_swept_to = strike.entry_sweep
	_swing_sound()
	var lunge_time := float(strike.tech["lunge_time"])
	if lunge_time <= 0.0:
		return
	_lunge_total = lunge_time
	lunge_left = lunge_time
	_lunge_entry = maxf(0.0, _ctx.body.velocity.dot(_forward())) if fluid else 0.0
	lunge_velocity = _forward() * maxf(float(strike.tech["lunge_speed"]), _lunge_entry)


func _tick_lunge(delta: float) -> void:
	if lunge_left <= 0.0:
		lunge_velocity = Vector3.ZERO
		return
	lunge_left = maxf(0.0, lunge_left - delta)
	var fade := lunge_left / maxf(_lunge_total, 0.001)
	lunge_velocity = _forward() * maxf(float(strike.tech["lunge_speed"]) * fade, _lunge_entry)


## Factor de velocidad según lo que esté haciendo el personaje.
func speed_factor() -> float:
	if stagger_left > 0.0 or exposed:
		return SPEED_STAGGER
	match strike.phase:
		Strike.Phase.WINDUP: return SPEED_WINDUP if fluid else 0.78
		Strike.Phase.ACTIVE: return SPEED_ACTIVE if fluid else 0.62
		Strike.Phase.RECOVER: return SPEED_RECOVER if fluid else 0.80
	return SPEED_GUARD if guard.active else 1.0


func cancel_strike() -> void:
	if strike.phase == Strike.Phase.WINDUP:
		_hush()
	impact_left = 0.0
	staff_step.stop()
	strike.interrupt()
	bounce.interrupt()
	lunge_left = 0.0
	lunge_velocity = Vector3.ZERO
	_buffered_kind = -1


## Corta todo: golpe, guardia y aturdimiento (muerte, caída, pérdida de postura).
func cancel() -> void:
	cancel_strike()
	guard.break_guard()
	stagger_left = 0.0
	riposte_left = 0.0
	shield_impact = 0.0
	shove = Vector3.ZERO
	reaction = Vector3.ZERO
	head_snap = Vector2.ZERO
	readiness = 0.0
	_combat_time = 0.0
	_guard_wait = 0.0
	_link_wait = 0.0
	_free = false
	_air_allowed = false


func _forward() -> Vector3:
	var forward := -_ctx.body.global_basis.z
	forward.y = 0.0
	return forward.normalized()


# =============================================================================
# GOLPEAR
# =============================================================================

## Subdividir la trayectoria evita que la punta de la vara salte al otro
## lado de un objetivo pequeño entre dos pasos. Un impacto por blanco.
func _sweep(progress: float) -> void:
	# El arma ya rebotó en una guardia: no sigue hacia quien esté detrás.
	if bounce.is_busy():
		return
	var start := _swept_to
	_swept_to = progress
	var rod := strike.kind in [Catalog.Kind.BATON, Catalog.Kind.STAFF]
	var samples := maxi(1, ceili((progress - start) * (ROD_SAMPLES if rod else 18)))
	for i in range(1, samples + 1):
		var p := lerpf(start, progress, float(i) / samples)
		if rod or p >= 0.2:
			_contact(p)
		if not strike.is_busy() or strike.rebound_from >= 0.0 or bounce.is_busy():
			return


func _contact(progress: float) -> void:
	var body := _ctx.body
	var unit := body.global_basis.y.length()
	var forward := _forward()
	var heavy: bool = strike.cut == Catalog.Cut.THRUST or strike.tech.aerial \
		or strike.kind in [Catalog.Kind.STAFF, Catalog.Kind.BASH]
	var reach := float(strike.tech["reach"]) * unit
	var radius := float(strike.tech["radius"]) * unit
	var query := PhysicsShapeQueryParameters3D.new()
	var rod := strike.kind in [Catalog.Kind.BATON, Catalog.Kind.STAFF]
	if rod:
		# El eje largo de la cápsula (+Y) sigue el eje de la vara (-Z).
		var grip: Transform3D = _ctx.rod_grip.call(strike, progress)
		_rod_shape.radius = radius
		_rod_shape.height = reach + 2.0 * radius
		query.shape = _rod_shape
		query.transform = Transform3D(grip.basis.orthonormalized() * Basis(Vector3.RIGHT, -PI / 2.0),
			grip.origin - grip.basis.z.normalized() * reach * 0.5)
	else:
		_sweep_shape.radius = radius
		var center := Catalog.limb_path(strike.tech, strike.side, progress)
		var origin := body.to_global(Vector3(center.x, center.y, -center.z))
		query.shape = _sweep_shape
		query.transform = Transform3D(Basis.IDENTITY, origin)
	# Los balones están en su propia capa y también se pueden patear.
	query.collision_mask = body.collision_mask | (1 << 1)
	if rod:
		query.collision_mask &= ~STAIR_RAMP_LAYER
	query.exclude = [body.get_rid()]
	var space := body.get_world_3d().direct_space_state
	var contacts := space.intersect_shape(query, 8)
	if rod and not contacts.is_empty():
		# Una pared tiene prioridad aunque su origen esté detrás del jugador o el
		# motor devuelva primero a un personaje que se encuentra al otro lado.
		if _rod_obstacle(space, query, contacts, progress, unit, reach):
			return
	if progress < 0.2:
		return
	for found in contacts:
		var target := found.collider as Node3D
		if target == null or target in strike.hit_targets:
			continue
		if rod and is_hard_surface(target):
			continue
		var flat := target.global_position - body.global_position
		flat.y = 0.0
		var direction := forward if flat.length_squared() < 0.0001 else flat.normalized()
		if forward.dot(direction) < FRONT_COS:
			continue
		if not _has_clear_line(space, target, unit, query.transform.origin.y):
			continue
		# El empuje sigue al barrido sin alterar la comprobación de cobertura frontal.
		var travel := Catalog.travel_sign(strike.cut)
		if travel != 0:
			var lateral := forward.cross(Vector3.UP) * float(travel)
			direction = (direction + lateral * 0.45).normalized()
		if target.has_method(&"receive_melee_hit"):
			strike.hit_targets.append(target)
			var result: int = target.receive_melee_hit(_make_hit(direction))
			if fluid and result == Guard.Result.HIT and not strike.refunded and target is CharacterBody3D:
				strike.refunded = true
				_ctx.refund_stamina.call(float(strike.tech.stamina) * HIT_REFUND, strike.tech.action_id)
			if strike.is_busy():
				if fluid:
					var light: bool = strike.kind == Catalog.Kind.PUNCH and not heavy
					impact_left = PAUSE_HEAVY if heavy else (PAUSE_LIGHT if light else PAUSE_MEDIUM)
				else:
					impact_left = 0.055 if heavy else 0.033
			if rod and result != Guard.Result.HIT:
				_bounce_off(progress, target, result)
			Audio.contact(target, strike.kind, result, heavy)
			hit_landed.emit(target, result)
			if not strike.is_busy() or bounce.is_busy():
				return
		elif target is RigidBody3D:
			strike.hit_targets.append(target)
			_push_body(target as RigidBody3D, direction)
			Audio.contact(target, strike.kind, Guard.Result.HIT, heavy)
			hit_landed.emit(target, Guard.Result.HIT)


## La guardia rechaza el arma en el punto del arco donde tocó, como una pared.
func _bounce_off(progress: float, target: Node3D, result: int) -> void:
	var parry := result == Guard.Result.PARRIED
	# Desviado, el golpe ya se cortó: el arma vuelve mientras dura el aturdimiento.
	var seconds := stagger_left if parry else strike.remaining()
	if seconds <= 0.0:
		return
	var away := _ctx.body.global_position - target.global_position
	away.y = 0.0
	away = -_forward() if away.is_zero_approx() else away.normalized()
	bounce.echo(strike, progress, _ctx.body.global_basis.orthonormalized().inverse() * away,
		seconds, PARRY_BOUNCE if parry else 1.0)
	if parry:
		# La misma pausa que al dar en una pared. El rebote acaba justo después del
		# aturdimiento, y el arma no llega a soltarse.
		impact_left = maxf(impact_left, PAUSE_MEDIUM)
	if is_lunging:
		_ctx.body.velocity = _ctx.body.velocity.slide(_forward())
		lunge_left = 0.0
		lunge_velocity = Vector3.ZERO


static func is_hard_surface(target: Node3D) -> bool:
	return target != null and not (target is CharacterBody3D or target.is_in_group(&"throwable_ball"))


## La cápsula ancha permite conectar con personajes. Para rebotar exigimos
## contacto con la propia vara y usamos la normal de la superficie que tocó.
func _rod_obstacle(space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D,
		contacts: Array[Dictionary], progress: float, unit: float, reach: float) -> bool:
	var solid := false
	var exclude := query.exclude
	for found in contacts:
		var target := found.collider as Node3D
		if is_hard_surface(target):
			solid = true
		else:
			exclude.append(found.rid)
	if not solid:
		return false
	_solid_rod.radius = ROD_CONTACT_RADIUS * unit
	_solid_rod.height = reach + 2.0 * _solid_rod.radius
	query.shape = _solid_rod
	query.exclude = exclude
	var contact := space.get_rest_info(query)
	if contact.is_empty():
		return false
	var normal: Vector3 = contact.normal
	var point: Vector3 = contact.point
	if progress < 0.2 and strike.cut != Catalog.Cut.THRUST:
		# Al empezar un ascendente la punta larga puede estar saliendo del suelo.
		var grip: Transform3D = _ctx.rod_grip.call(strike, progress)
		var next: Transform3D = _ctx.rod_grip.call(strike, progress + 0.01)
		var motion := next * (grip.affine_inverse() * point) - point
		if motion.dot(normal) > 0.0:
			return false
	var obstacle := instance_from_id(contact.collider_id) as Node3D
	strike.rebound(progress, _ctx.body.global_basis.orthonormalized().inverse() * normal)
	impact_left = 0.045 if strike.kind == Catalog.Kind.STAFF else 0.035
	if is_lunging:
		_ctx.body.velocity = _ctx.body.velocity.slide(_forward())
		lunge_left = 0.0
	Audio.rebound(_ctx.body, point, strike.kind)
	# Las cajas reciben un impulso y los blancos del campo registran el impacto.
	if obstacle and obstacle.has_method(&"receive_melee_hit"):
		strike.hit_targets.append(obstacle)
		var result: int = obstacle.receive_melee_hit(_make_hit(-normal))
		hit_landed.emit(obstacle, result)
	elif obstacle is RigidBody3D:
		strike.hit_targets.append(obstacle)
		_push_body(obstacle, -normal)
		hit_landed.emit(obstacle, Guard.Result.HIT)
	return true


## Una pared entre el pecho y el objetivo impide el golpe.
func _has_clear_line(space: PhysicsDirectSpaceState3D, target: Node3D, unit: float, height: float) -> bool:
	var from := _ctx.body.global_position + Vector3.UP * (1.2 * unit)
	var to := target.global_position
	to.y = height
	var query := PhysicsRayQueryParameters3D.create(from, to, _ctx.body.collision_mask, [_ctx.body.get_rid()])
	var hit := space.intersect_ray(query)
	return hit.is_empty() or hit.collider == target


func _make_hit(direction: Vector3) -> Hit:
	var hit := Hit.new()
	hit.attacker = _ctx.body
	hit.source = self
	hit.kind = strike.kind
	hit.cut = strike.cut
	hit.direction = direction
	hit.low = strike.tech.low_attack
	hit.overhead = strike.tech.overhead
	hit.side = strike.side
	var bonus := RIPOSTE_DAMAGE if strike.riposte else 1.0
	hit.trauma = float(strike.tech["trauma"]) * bonus
	hit.posture = float(strike.tech["posture"]) * bonus
	hit.topple = float(strike.tech["topple"]) * bonus
	hit.knockback = float(strike.tech["knockback"])
	hit.trample = float(strike.tech["trample"])
	hit.hitstun = float(strike.tech["hitstun"])
	return hit


func _push_body(item: RigidBody3D, direction: Vector3) -> void:
	var strength := float(strike.tech["knockback"]) * clampf(item.mass, 0.5, 20.0)
	item.apply_central_impulse(direction * strength * 1.2 + Vector3.UP * strength * 0.15)


# =============================================================================
# RECIBIR
# =============================================================================

## Resuelve un golpe contra este personaje. Devuelve un Guard.Result.
func receive(hit: Hit) -> int:
	var body := _ctx.body
	var toward := hit.attacker.global_position - body.global_position
	toward.y = 0.0
	var facing := _forward()
	var toward_dir := facing if toward.length_squared() < 0.0001 else toward.normalized()
	var result := guard.resolve(facing, toward_dir, hit.low, hit.overhead)
	match result:
		Guard.Result.PARRIED:
			_link_wait = 0.0
			if guard.clicked:
				_counter()
				(hit.source as RefCounted).call(&"on_parried", CLICK_STAGGER, CLICK_POSTURE_LOSS)
			elif _deflects_by_click():
				(hit.source as RefCounted).call(&"on_parried", TAP_STAGGER, TAP_POSTURE_LOSS)
			else:
				riposte_left = RIPOSTE_TIME
				(hit.source as RefCounted).call(&"on_parried")
			deflected.emit(guard.clicked)
		Guard.Result.BLOCKED:
			if shield:
				result = _block_with_shield(hit)
			elif _ctx.spend_stamina.call(hit.posture * BLOCK_STAMINA * _block_cost(), &"melee_block"):
				_ctx.take_damage.call(hit.trauma * BLOCK_TRAUMA)
				_lose_posture(hit.posture * BLOCK_POSTURE * _block_cost())
				react(hit.direction, 0.28, hit.side)
				(hit.source as RefCounted).call(&"on_blocked")
			else:
				# Sin aguante la guardia cede y el golpe entra completo.
				guard.break_guard()
				result = Guard.Result.HIT
				_take_hit(hit)
		_:
			_take_hit(hit)
	# Con todo el cuerpo detrás, parar el golpe no para el empuje.
	if result == Guard.Result.BLOCKED:
		trample(hit.direction, hit.knockback, hit.topple, hit.trample)
	elif result == Guard.Result.PARRIED:
		trample(hit.direction, hit.knockback, hit.topple, hit.trample * PARRY_TRAMPLE)
	return result


## Desviado con el clic, el golpe que ya salió es la réplica. Si aún esperaba su turno,
## sale ahora.
func _counter() -> void:
	if strike.phase in [Strike.Phase.WINDUP, Strike.Phase.ACTIVE]:
		strike.riposte = true
		impact_left = maxf(impact_left, PAUSE_LIGHT)
	else:
		riposte_left = RIPOSTE_TIME
	Audio.clash(_ctx.body)


func _block_cost() -> float:
	return BOTH_HANDS_BLOCK if both_hands else 1.0


## Arrastra a quien aguantó la embestida y le quita equilibrio. `through` es la parte que
## pasa: con 0,4 retrocede el 40 % de lo que retrocedería sin defenderse (la distancia de
## frenado va con el cuadrado de la velocidad).
func trample(direction: Vector3, knockback: float, topple: float, through: float) -> void:
	if through <= 0.0:
		return
	_ctx.lose_balance.call(topple * through)
	var push := direction * knockback * sqrt(through)
	if push.length() > shove.length():
		shove = push
	_ctx.body.velocity += push
	react(direction, lerpf(0.4, 1.0, through), lead_side)


## El escudo absorbe todo el daño: cuesta estamina y algo de postura, empuja un poco
## hacia atrás y devuelve el arma del atacante.
func _block_with_shield(hit: Hit) -> int:
	if not _ctx.spend_stamina.call(hit.posture * SHIELD_BLOCK_STAMINA, &"melee_block"):
		guard.break_guard()
		_take_hit(hit)
		return Guard.Result.HIT
	var heavy := hit.kind in [Catalog.Kind.KICK, Catalog.Kind.STAFF]
	_lose_posture(hit.posture * (SHIELD_HEAVY_POSTURE if heavy else SHIELD_BLOCK_POSTURE))
	_shield_jolt(hit.direction, 0.14, hit.side)
	_ctx.body.velocity += hit.direction * hit.knockback * SHIELD_PUSHBACK
	(hit.source as RefCounted).call(&"on_blocked", SHIELD_RECOIL)
	return Guard.Result.BLOCKED


## Una bala que da en la plancha del escudo (lo que tapa lo decide la geometría, ver
## player.gd). Levantado, detenerla cuesta estamina y postura; sin ellas, la guardia
## se rompe y la bala pasa. Caído o a la espalda, la para sin más.
func stop_shot(direction: Vector3, impulse: float) -> bool:
	if not shield or not guard.active:
		return true
	if not _ctx.spend_stamina.call(impulse * SHIELD_SHOT_STAMINA, &"melee_block"):
		guard.break_guard()
		return false
	_shield_jolt(direction, 0.1, -lead_side)
	_lose_posture(impulse * SHIELD_SHOT_POSTURE)
	return true


func _shield_jolt(direction: Vector3, force: float, side: int) -> void:
	react(direction, force, side)
	shield_impact = 1.0
	shield_blocked.emit()


func _take_hit(hit: Hit) -> void:
	guard.click_left = 0.0
	_ctx.take_damage.call(hit.trauma * (EXPOSED_DAMAGE if exposed else 1.0))
	# Antes que la postura: el golpe que la rompe todavía no cuenta como remate.
	_ctx.lose_balance.call(hit.topple)
	_lose_posture(hit.posture)
	if strike.is_busy():
		cancel_strike()
	if hit.hitstun > stagger_left:
		stagger_left = hit.hitstun
		staggered.emit()
	var force := clampf(hit.posture / 24.0, 0.65, 1.4)
	react(hit.direction, force, hit.side)
	if fluid:
		_flinch(hit, force)
	shove = Vector3.ZERO
	_ctx.body.velocity += hit.direction * hit.knockback


## Inclinación local por impacto. También la usan los disparos.
func react(direction: Vector3, force: float, side: int) -> void:
	var local := _ctx.body.global_basis.orthonormalized().inverse() * direction
	reaction = Vector3(local.x, float(side), local.z) * force
	impact_left = 0.035


## El cuerpo cede según el golpe: el ascendente lo abre hacia atrás, el descendente lo
## dobla y los laterales le giran la cabeza hacia donde viajan.
func _flinch(hit: Hit, force: float) -> void:
	var vertical := float(Catalog.vertical_sign(hit.cut))
	if vertical > 0.0:
		reaction.z += force * 0.55
	elif vertical < 0.0:
		# Por la espalda el golpe ya lo dobla: no sumar las dos cosas.
		reaction.z = minf(reaction.z, -force * 0.5)
	head_snap = Vector2(0.45 + vertical * 0.55, 0.0) * force
	var travel := float(Catalog.travel_sign(hit.cut))
	if travel != 0.0:
		var forward := -hit.attacker.global_basis.z.normalized()
		var sweep := forward.cross(Vector3.UP) * travel
		# Hacia su derecha (+x local) la cara gira a la derecha: sentido negativo en Y.
		head_snap.y = -signf(_ctx.body.global_basis.x.dot(sweep)) * force


func _lose_posture(amount: float, delay := 0.0) -> void:
	if _ctx.posture.lose(amount, maxf(delay, _ctx.posture_delay)):
		guard.break_guard()


## El atacante fue desviado: pierde postura y queda aturdido.
func on_parried(stagger := PARRY_STAGGER, posture_loss := PARRY_POSTURE_LOSS) -> void:
	cancel_strike()
	guard.click_left = 0.0
	stagger_left = stagger
	_lose_posture(posture_loss, PARRY_POSTURE_DELAY if fluid else 0.0)
	parried.emit()
	staggered.emit()


## El atacante fue bloqueado: rebota y tarda más en recuperarse.
func on_blocked(recoil := BLOCK_RECOIL) -> void:
	strike.blocked = true
	strike.add_recovery(recoil if fluid else maxf(recoil, 0.12))
