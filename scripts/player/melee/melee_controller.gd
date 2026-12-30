extends RefCounted
## Combate cuerpo a cuerpo de un personaje, con manos, pies y armas.
##
## - bow: cambia el hombro adelantado y el lado de la cámara.
## - attack: puñetazo o golpe de arma direccional. Una pulsación es un golpe, aunque se suelte.
## - kick: patada direccional, con las mismas direcciones que el puñetazo.
## - block-aim: guardia. Pulsarla justo antes del impacto es un parry; mantenida, bloquea.
##   Durante la preparación de un golpe de mano, amaga. Mientras se bloquea no se ataca,
##   salvo patear y empujar (y agarrar, ver takedown.gd), que bajan la guardia mientras
##   duran: con `click_deflect`, el botón de ataque justo antes del impacto desvía el golpe.
##   Con escudo o con arma en la secundaria se ataca y se cubre a la vez (ver
##   `guards_while_striking`).
## - offhand_strike: golpe con el arma de la mano secundaria. Es la única forma de usarla:
##   attack golpea siempre con la principal.
## - free_punch: puñetazo con la mano libre, la que no lleva el arma.
## - weapon_shove: empujón con el arma tomada a dos manos.
## - shield_bash: con escudo, golpe con él; en carrera, carga.
##
## Con escudo (`shield`) la guardia casi no cede postura, pero cada golpe parado gasta
## mucha estamina; no deja pasar daño, detiene las balas y rechaza más al atacante. Con
## un arma en cada mano es al revés: gasta poca estamina y la postura se rompe pronto.
##
## Player decide cuándo el personaje puede actuar y pone los costos; las reglas del
## combate viven aquí y solo hablan con él mediante `Context`.

const Audio = preload("res://scripts/player/melee/melee_audio.gd")
const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")
const Ogre = preload("res://scripts/player/ogre/ogre_catalog.gd")
const Strike = preload("res://scripts/player/melee/melee_strike.gd")
const StaffFootwork = preload("res://scripts/player/melee/staff_footwork.gd")
const Guard = preload("res://scripts/player/melee/melee_guard.gd")
const Shields = preload("res://scripts/player/shield_catalog.gd")
const CharacterStats = preload("res://scripts/stats/character_stats.gd")
const PosturePool = preload("res://scripts/stats/posture_pool.gd")
const Abilities = preload("res://scripts/player/abilities/ability_catalog.gd")
const STAIR_RAMP_LAYER := preload("res://scripts/stairs.gd").RAMP_LAYER

signal shoulder_changed(side: int)
signal strike_started(kind: int, cut: int)
signal feinted
## `result` es un Guard.Result del defensor.
signal hit_landed(target: Node3D, result: int)
signal parried
## Este personaje paró un golpe a tiempo: con un parry, o con un desvío (`clicked`).
signal deflected(clicked: bool)
## Desvió el golpe de `attacker` con el botón de ataque: se puede buscar su espalda.
signal redirected(attacker: Node3D)
## La guardia va a cortar la recuperación del golpe propio.
signal recovery_cut
signal staggered
## El escudo detuvo un golpe o una bala.
signal shield_blocked
## La caída llegó al suelo en `point`; `force` crece con la velocidad (1..2).
signal slammed(point: Vector3, force: float)

## La guardia sigue al golpe que viene a esta velocidad, y aguanta un momento tras pararlo.
const COVER_RATE := 11.0
const COVER_HOLD := 0.40
const THREAT_HOLD := 0.12
## Un rival avisa de su golpe desde un poco más lejos de lo que alcanza (m).
const THREAT_MARGIN := 0.7
## Lo que no se puede hacer mientras se bloquea.
const ATTACKS: Array[StringName] = [&"attack", &"kick", &"offhand_strike", &"shield_bash", &"free_punch", &"weapon_shove"]
## De eso, lo que sale también desde la guardia, sin soltar el botón: no usa el arma.
const FROM_GUARD: Array[StringName] = [&"kick", &"weapon_shove"]
## Lo que sí se puede con escudo o con arma en la secundaria: golpear con una mano mientras
## la otra cubre.
const GUARDED_ATTACKS: Array[StringName] = [&"attack", &"offhand_strike", &"shield_bash"]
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
## Tras un parry el siguiente golpe prepara más rápido y pega más fuerte.
const RIPOSTE_TIME := 0.7
const RIPOSTE_WINDUP := 0.6
const RIPOSTE_DAMAGE := 1.25
## Con la postura rota no hay defensa: el golpe hiere más.
const EXPOSED_DAMAGE := 1.5
## Por la espalda, el golpe quita más vida, postura y equilibrio. Con el escudo en la mano,
## todavía más: su peso impide girarse a tiempo.
const BACK_DAMAGE := 1.5
const SHIELD_BACK_DAMAGE := 2.0
## Parte de ese recargo que alarga el aturdimiento, y la que llega con balas y objetos.
const BACK_STUN := 0.5
const BACK_RANGED := 0.5
## Parar a tiempo un golpe que arrolla deja pasar la mitad que bloquearlo.
const PARRY_TRAMPLE := 0.5
## Frenado de un cuerpo empujado (m/s²), aturdido o en guardia.
const RECOIL_BRAKE := 13.0
const PARRY_STAGGER := 0.65
const PARRY_POSTURE_LOSS := 30.0
## El desvío castiga menos que el parry y no abre réplica: lo que da es la posición.
const DEFLECT_STAGGER := 0.45
const DEFLECT_POSTURE_LOSS := 16.0
## La postura que quitan tarda más en volver: parar a tiempo varias veces la rompe.
const PARRY_POSTURE_DELAY := 1.5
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
## Cuesta abrirlo por postura; lo que se acaba es el aguante.
const SHIELD_BLOCK_STAMINA := 0.5
const SHIELD_BLOCK_POSTURE := 0.14
## Patadas y armas largas empujan el escudo: cuestan más postura.
const SHIELD_HEAVY_POSTURE := 0.3
## Bloqueo con un arma en cada mano, al revés que el escudo: la postura se rompe pronto.
const DUAL_BLOCK_STAMINA := 0.1
const DUAL_BLOCK_POSTURE := 0.9
const SHIELD_PUSHBACK := 0.3
const SHIELD_RECOIL := 0.26
## Bala detenida: estamina y postura por punto de impulso del arma.
const SHIELD_SHOT_STAMINA := Abilities.SHOT_STAMINA
const SHIELD_SHOT_POSTURE := 0.75
## Fracción de la velocidad permitida mientras se combate.
const SPEED_GUARD := 0.55
const SPEED_WINDUP := 0.95
const SPEED_ACTIVE := 0.85
const SPEED_RECOVER := 0.95
const SPEED_STAGGER := 0.3
## Un golpe solo alcanza lo que está delante (coseno del ángulo máximo).
const FRONT_COS := 0.15
## Más estrecho que la zona de daño. La punta recorre menos de un diámetro
## entre muestras, incluso con el montante o la alabarda en diagonal.
const ROD_CONTACT_RADIUS := 0.05
const ROD_SAMPLES := 60
## Medio grosor (m) del cuerpo que recibe: el arma lo toca antes de llegar a su centro.
const BODY_DEPTH := 0.15
## Por debajo de esta parte del daño, el golpe suena y se siente ligero.
const SOLID_EDGE := 0.7
## Fracción del arco en la que la punta de un arma larga puede estar saliendo del suelo.
const FLOOR_EXIT := 0.35
## Caída con un arma pesada: baja cuando falta esta parte de la fase activa para tocar
## suelo, y luego queda en él: ni guardia ni otro golpe hasta casi el final.
const PLUNGE_RELEASE := 0.75
const PLUNGE_LOCK := 0.70
const PLUNGE_GUARD := 0.74
const PLUNGE_LINK := 0.86
## Frenado al aterrizar con el arma clavada (m/s²).
const PLUNGE_BRAKE := 38.0
## Vuelo mínimo (s) para empezar una voltereta.
const FLIP_TIME := 0.5
## Lo que cede el impulso durante el giro (m/s²).
const FLIP_BRAKE := 6.0
## Parry y desvío lanzan el arma hacia atrás con más fuerza que un bloqueo.
const PARRY_BOUNCE := 1.7
## Tras acabar un golpe, cuánto se sigue contando como cadena.
const CHAIN_GRACE := 0.15
## Una patada da además tiempo a saltar: la siguiente, en el aire, sale con vuelta.
const AIR_CHAIN_GRACE := 0.6
## Velocidad que conserva una patada o un arma larga mientras da la vuelta.
const SPIN_SPEED_KICK := 0.4
const SPIN_SPEED_ROD := 0.7
## Frenado de la patada en carrera al plantar el pie (m/s²), y parte de la fase activa en
## la que empieza.
const KICK_BRAKE := 22.0
const KICK_BRAKE_FROM := 0.6
## Golpe lanzado: lo que cede el impulso hasta que acaba el arco (m/s²), con lo que se queda
## al dar a alguien, y desde qué parte de la recuperación se enlaza si falla.
const CHARGE_DRAG := 5.0
## Con lo que sale de la esquiva si el arco no ha terminado (m/s).
const CHARGE_PACE := 6.0
const CHARGE_STOP := 0.35
const LINK_CHARGE_WHIFF := 0.85
## La patada en el aire se lanza al frente a esto como mínimo (m/s) y sostiene el salto
## (m/s hacia arriba), más con vuelta. Cayendo más deprisa que AIR_KICK_FALL no sostiene.
const AIR_KICK_SPEED := 4.0
const AIR_KICK_RISE := 2.0
const AIR_SPIN_RISE := 3.0
const AIR_KICK_FALL := 4.0
## Al tocar el suelo, lo que le queda a la patada aérea pasa este tanto más deprisa.
const LANDING_HASTE := 2.4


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
	## (estamina: float) -> bool. Paga con concentración lo que para el escudo de energía.
	var spend_force: Callable
	## (trauma: float) -> void
	var take_damage: Callable
	## (trauma, bajo, por alto) -> lo que deja pasar la armadura.
	var soften: Callable
	## (lado: int) -> void. +1 cámara sobre el hombro derecho, -1 sobre el izquierdo.
	var set_camera_side: Callable
	var posture_delay := 1.0
	## (cantidad: float) -> void. El personaje decide si se cae.
	var lose_balance: Callable
	## () -> bool. En una esquiva o un paso: el golpe que se pida sale al terminar.
	var is_evading: Callable
	## (ventana: float) -> float. Segundos hasta tocar suelo, o INF si no llega en la ventana.
	var time_to_land: Callable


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
	## Parte de la armadura que se salta (0..1).
	var pierce := 0.0


## Arma en la mano principal. Decide los valores de los golpes con arma.
var weapon: StringName = &"unarmed"
## Arma corta en la mano secundaria (&"" si no hay): los golpes alternan de mano.
var off_weapon: StringName = &""
## El arma principal va tomada con las dos manos.
var both_hands := false
## Mano dominante: +1 derecha, -1 izquierda. Lleva el arma principal y nunca cambia en
## combate; la otra lleva el escudo o la segunda arma.
var main_side := 1
## Es un ogro: solo da zarpazos y mazazos, no se cubre y los golpes sueltos no lo cortan.
var brute := false
## Mano del próximo zarpazo sin dirección.
var _claw := 1
## Hombro adelantado y lado de la cámara: +1 derecho, -1 izquierdo. Q lo cambia.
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
## Atacar mientras se bloquea, en el instante del impacto, desvía. Solo en el combate enlazado.
var click_deflect := false
var staff_step := StaffFootwork.new()
var guard := Guard.new()
## Cuál escudo lleva (ver shield_catalog.gd); &"" si es el de energía.
var shield_type: StringName = &""
## Lleva un escudo en la mano secundaria.
var shield := false:
	set(value):
		shield = value
		guard.shield = value
## El escudo es de energía: no pesa ni cansa, y parar gasta concentración.
var ethereal := false
## El arma de la mano principal deja libre la otra, para cubrirse mientras golpea.
var hand_spare := true
## De dónde viene el golpe que cubre la guardia, visto por quien bloquea: x a su derecha
## (+) o izquierda (-), y arriba (+) o abajo (-). Solo para las poses.
var cover := Vector2.ZERO
var _cover_goal := Vector2.ZERO
var _cover_left := 0.0
var _threat_shape := SphereShape3D.new()
## Sacudida del escudo al detener algo (1 → 0), para la pose.
var shield_impact := 0.0
## Mantiene el botón de guardia: no ataca.
var blocking: bool:
	get:
		return guard.held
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
## Patadas dadas en este salto. Tras una primera patada cabe otra, con vuelta.
var _air_kicks := 0
## Golpes seguidos que cuentan para la vuelta, de qué tipo, y lo que dura aún la cadena.
var _chain := 0
var _chain_kind := -1
var _chain_idle := INF
## El salto en curso fue cargado: cada arma tiene su propio ataque desde ahí (Catalog.LEAPS).
var leaping := false
## Va lanzado: lo que se pida ahora sale con el impulso que lleva. Lo pone Player.
var momentum := false
## Hacia dónde va lanzado, como el movimiento del teclado, si no lo decide la marcha.
var momentum_move := Vector2.ZERO
## Lo más rápido que se avanzó o se cayó durante el golpe aéreo (m/s).
var _rush := 0.0
var _crouched := false
var _swept_to := 0.0

var is_shoved: bool:
	get:
		return shove != Vector3.ZERO
## En plena caída, o con el arma todavía clavada.
var plunging: bool:
	get:
		return strike.is_busy() and strike.tech.plunge \
			and not (strike.phase == Strike.Phase.RECOVER and strike.progress() > PLUNGE_LOCK)
## En plena voltereta sobre el rival.
var flipping: bool:
	get:
		return strike.is_busy() and strike.tech.flip and strike.phase != Strike.Phase.RECOVER
## Lanzado en un ataque de salto: ni se cambia de rumbo ni se hace otra cosa.
var committed: bool:
	get:
		return plunging or flipping
var is_lunging: bool:
	get:
		return lunge_left > 0.0
## La patada en carrera ya plantó el pie: el cuerpo frena, se pulse lo que se pulse.
var braking: bool:
	get:
		if charging and strike.phase == Strike.Phase.RECOVER:
			return true
		return strike.is_busy() and strike.kind == Catalog.Kind.KICK and strike.cut == Catalog.Cut.THRUST \
			and not strike.tech.aerial and (strike.phase == Strike.Phase.RECOVER
				or (strike.phase == Strike.Phase.ACTIVE and strike.progress() >= KICK_BRAKE_FROM))
## En un golpe lanzado: el cuerpo sigue con el impulso que traía.
var charging: bool:
	get:
		return strike.is_busy() and strike.tech.charge
## Lanzado en una patada aérea: conserva el rumbo hasta tocar suelo.
var flying_kick: bool:
	get:
		return strike.is_busy() and strike.kind == Catalog.Kind.KICK and strike.tech.aerial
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
## Se pidió para el aire: si acaba saliendo en el suelo, o al revés, cambia el corte.
var _buffered_air := false
var _swung := -1
var _slammed := -1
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
	if blocking and action in ATTACKS and action not in FROM_GUARD:
		if action == &"attack" and _deflects_by_click() and guard.active:
			guard.open_click()
		# El escudo de energía flota: golpea también con las dos manos en el arma.
		if not (action in GUARDED_ATTACKS and guards_while_striking()) and not (action == &"shield_bash" and ethereal):
			return true
	match action:
		&"bow":
			_swap_shoulder()
		&"block-aim":
			# Con la otra mano cubriendo no hace falta soltar el golpe para protegerse.
			if not guards_while_striking():
				_buffered_kind = -1
				_feint_attack()
			# Solo se cobra estamina al absorber un impacto en receive().
			var allowed := _can_guard()
			guard.press(allowed)
			guard.tick(0.0, allowed)
			if fluid and not allowed and (is_busy or _ctx.is_evading.call()):
				_guard_wait = GUARD_BUFFER_STUN if stagger_left > 0.0 else GUARD_BUFFER
				if strike.feint:
					# El amague termina de insinuarse antes de cubrirse.
					_guard_wait = maxf(_guard_wait, strike.time_until(GUARD_FROM_FEINT) + 0.03)
		&"attack":
			_request(kind, move, running)
		&"kick":
			if brute:
				_request_slam()
			else:
				_request(Catalog.Kind.KICK, move, running)
		&"offhand_strike":
			if off_weapon != &"":
				_request(Catalog.Kind.BATON, move, running, true)
		&"shield_bash":
			if shield:
				_request(Catalog.Kind.BASH, move, running)
		&"free_punch":
			_request(Catalog.Kind.PUNCH, move, running, true)
		&"weapon_shove":
			_request(Catalog.Kind.SHOVE, move, running)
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
		_break_chain()
		guard.click_left = 0.0
		_hush()
		_ctx.refund_stamina.call(float(strike.tech.stamina) * FEINT_REFUND, strike.tech.action_id)
		feinted.emit()


## El lado desde el que salen los golpes de las manos: con algo en ellas, el de la mano
## dominante; a puño limpio, el hombro adelantado.
func _hand_side() -> int:
	return main_side if weapon != &"unarmed" or shield or off_weapon != &"" else lead_side


## Cambia la cámara y el hombro adelantado. Las armas siguen en sus manos.
func _swap_shoulder() -> void:
	# A mitad de un golpe el cuerpo ya está girando.
	if strike.phase == Strike.Phase.WINDUP or strike.phase == Strike.Phase.ACTIVE:
		return
	lead_side = -lead_side
	_alternate = 0
	_ctx.set_camera_side.call(lead_side)
	shoulder_changed.emit(lead_side)


## El mazazo del ogro ocupa el lugar de la patada.
func _request_slam() -> void:
	if not _free or stagger_left > 0.0:
		return
	if not strike.is_busy():
		_start(Catalog.Kind.MAUL, Catalog.Cut.DOWN, false, Vector2.ZERO)
		return
	_buffered_kind = Catalog.Kind.MAUL
	_buffered_cut = Catalog.Cut.DOWN
	_buffered_move = Vector2.ZERO
	_buffered_low = false
	_buffered_off = false
	_buffered_air = false
	_buffer_left = BUFFER_TIME


func _request(kind: int, move: Vector2, running: bool, off := false) -> void:
	if brute:
		kind = Catalog.Kind.MAUL
		off = false
	if _request_charge(kind, move, off):
		return
	var airborne := _can_strike_in_air(kind)
	var waiting := must_wait()
	if waiting:
		airborne = false
	elif stagger_left > 0.0:
		return
	elif not _free and not airborne:
		# Gastado el golpe del salto, el siguiente sale al caer.
		if not (fluid and _air_allowed):
			return
		waiting = true
	# El empujón se apoya en los dos pies: en el aire no hay.
	if kind == Catalog.Kind.SHOVE and airborne:
		return
	# Manda lo último que se pidió.
	_guard_wait = 0.0
	var low := _crouched and not airborne
	var cut := Catalog.directed_cut(kind, move, running and not airborne, _hand_side(), low, airborne)
	if strike.is_busy() or waiting:
		if not fluid and strike.is_busy() and (airborne or bool(strike.tech.aerial)):
			return
		_buffered_kind = kind
		_buffered_cut = cut
		_buffered_move = move
		_buffered_low = low
		_buffered_off = off
		_buffered_air = airborne
		_buffer_left = BUFFER_TIME
		return
	_start(kind, cut, low, move, airborne, off)


## Lanzado, el golpe sale ya, en vez de esperar a que acabe la esquiva.
func _request_charge(kind: int, move: Vector2, off: bool) -> bool:
	if not (fluid and momentum) or kind in [Catalog.Kind.SHOVE, Catalog.Kind.MAUL] or strike.is_busy() or stagger_left > 0.0 or _link_wait > 0.0:
		return false
	var aerial := _air_allowed
	if aerial and not _can_strike_in_air(kind):
		return false
	if momentum_move != Vector2.ZERO:
		move = momentum_move
	_guard_wait = 0.0
	_start(kind, Catalog.directed_cut(kind, move, not aerial, _hand_side(), false, aerial), false, move, aerial, off, true)
	return true


## Un golpe por salto, con lo que sea; salvo la patada, que admite una segunda.
func _can_strike_in_air(kind: int) -> bool:
	return not brute and not _free and _air_allowed and (not _air_used or (kind == Catalog.Kind.KICK and _air_kicks == 1))


## Con escudo o con un arma en cada mano la guardia no baja al golpear.
func guards_while_striking() -> bool:
	return fluid and ((shield and hand_spare) or off_weapon != &"")


func _can_guard() -> bool:
	if brute or not _free or stagger_left > 0.0:
		return false
	return not strike.is_busy() or (guards_while_striking() and strike.kind != Catalog.Kind.KICK)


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


func _start(kind: int, cut: int, low: bool, move: Vector2, aerial := false, off := false, charge := false) -> void:
	_buffered_kind = -1
	var rod := kind in [Catalog.Kind.BATON, Catalog.Kind.STAFF]
	var free_hand := off and kind == Catalog.Kind.PUNCH
	# El gancho de la mano libre entra hacia dentro: hacia su propio lado sería un revés.
	if free_hand and Catalog.travel_sign(cut) == -_hand_side():
		cut = Catalog.mirrored(cut)
	if _combat_time <= 0.0:
		_alternate = 0
	if kind == Catalog.Kind.MAUL and cut != Catalog.Cut.DOWN:
		if cut == Catalog.Cut.STRAIGHT:
			cut = Catalog.Cut.LEFT if _claw > 0 else Catalog.Cut.RIGHT
		_claw = Catalog.travel_sign(cut)
	# El ataque de salto es del arma principal, aunque le tocara a la otra mano.
	var leaper := off_weapon if off and off_weapon != &"" else weapon
	var leaps: bool = rod and aerial and leaping and Catalog.can_leap(leaper, move) \
		and (not Catalog.LEAPS[leaper].has("flip") or _room_to_flip())
	off = rod and off and off_weapon != &""
	if off and cut in [Catalog.Cut.LEFT, Catalog.Cut.RIGHT] and Catalog.classify(move, false) == Catalog.Cut.STRAIGHT:
		# Sin dirección, cada mano golpea hacia dentro.
		cut = Catalog.Cut.RIGHT if main_side > 0 else Catalog.Cut.LEFT
	# La cadena: patadas seguidas, o laterales limpios (solo A o D) con un arma larga.
	var clean := Catalog.classify(move, false) in [Catalog.Cut.LEFT, Catalog.Cut.RIGHT]
	var counts := not low and (kind == Catalog.Kind.KICK or (kind == Catalog.Kind.STAFF and clean and not aerial))
	var link := 0
	if counts:
		var grace := AIR_CHAIN_GRACE if aerial and kind == Catalog.Kind.KICK else CHAIN_GRACE
		link = _chain + 1 if _chain_kind == kind and (strike.is_busy() or _chain_idle < grace) else 1
	var spins := link >= Catalog.SPIN_FROM
	if spins and kind == Catalog.Kind.KICK and Catalog.travel_sign(cut) == 0:
		# Sin A ni D, la vuelta sigue el sentido de la patada anterior.
		var travel := Catalog.travel_sign(strike.cut)
		cut = Catalog.turned(cut, travel if travel != 0 else strike.side)
	var tech := Catalog.technique(kind, cut, low, aerial, _ctx.stats, off_weapon if off else weapon)
	if spins:
		Catalog.to_spin(tech)
	if leaps:
		Catalog.to_leap(tech, leaper)
	elif charge:
		Catalog.to_charge(tech)
	tech["off_hand"] = off
	tech["free_hand"] = free_hand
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
	if rod or kind == Catalog.Kind.SHOVE:
		action_id = &"melee_weapon"
	if not _ctx.spend_stamina.call(float(tech.stamina), action_id):
		return
	tech["action_id"] = action_id
	var side := (-main_side if off else main_side) if rod else Catalog.limb_side(kind, cut, lead_side, _alternate)
	# El brazo del escudo es el contrario: solo él golpea con el escudo y no da puñetazos.
	if kind == Catalog.Kind.BASH:
		side = -main_side
		tech["knockback"] *= Shields.value(shield_type, "bash")
		tech["topple"] *= Shields.value(shield_type, "bash")
	elif shield and not (ethereal and not guard.active) and kind == Catalog.Kind.PUNCH:
		side = main_side
	if free_hand:
		side = -_hand_side()
	tech["riposte"] = riposte_left > 0.0
	riposte_left = 0.0
	_chain = link
	_chain_kind = kind
	_air_kicks = (_air_kicks + 1 if kind == Catalog.Kind.KICK else 2) if aerial else 0
	_air_used = aerial
	_rush = 0.0
	if leaps:
		_leap(tech.flip)
	elif aerial and kind == Catalog.Kind.KICK:
		_drive_air_kick(spins, move)
	bounce.interrupt()
	if not guards_while_striking():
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
		_air_kicks = 0
	_chain_idle = 0.0 if strike.is_busy() else _chain_idle + delta
	if not _free and strike.is_busy() and not (_air_allowed and _survives_takeoff()):
		cancel_strike()
	if strike.is_busy() and ((strike.tech.aerial and not _ctx.body.is_on_floor()) or (charging and strike.phase != Strike.Phase.RECOVER)):
		var speed := _ctx.body.velocity
		_rush = maxf(_rush, maxf(-speed.y, speed.dot(_forward())))
	if not _free:
		guard.click_left = 0.0
	stagger_left = maxf(0.0, stagger_left - delta)
	_cover_left = maxf(0.0, _cover_left - delta)
	cover = cover.move_toward(_cover_goal if _cover_left > 0.0 else Vector2.ZERO, COVER_RATE * delta)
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
	guard.tick(delta, _can_guard())
	_tick_stance(delta)
	# Pausa local en el contacto. La cámara, la gravedad y el resto del mundo siguen.
	var advance := maxf(0.0, delta - impact_left)
	impact_left = maxf(0.0, impact_left - delta)
	reaction *= exp(-11.0 * advance)
	head_snap *= exp(-13.0 * advance)
	if advance > 0.0:
		bounce.tick(advance)
		var landed := flying_kick and strike.phase == Strike.Phase.RECOVER and _ctx.body.is_on_floor()
		_tick_strike(advance * (LANDING_HASTE if landed else 1.0))
	_tick_lunge(delta)
	shove = shove.move_toward(Vector3.ZERO, RECOIL_BRAKE * delta)
	if _buffer_left <= 0.0:
		_buffered_kind = -1
	var airborne := _can_strike_in_air(_buffered_kind) and fluid
	if _buffered_kind < 0 or not (_free or airborne) or stagger_left > 0.0 or _link_wait > 0.0:
		return
	if fluid and _ctx.is_evading.call():
		return
	if strike.is_busy():
		if strike.phase != Strike.Phase.RECOVER or strike.rebound_from >= 0.0:
			return
		if strike.progress() < _link_from():
			return
	if airborne != _buffered_air:
		_buffered_cut = Catalog.directed_cut(_buffered_kind, _buffered_move, false, _hand_side(), _buffered_low and not airborne, airborne)
	_start(_buffered_kind, _buffered_cut, _buffered_low and not airborne, _buffered_move, airborne, _buffered_off)


## La patada en el aire lleva el cuerpo hacia delante y lo sostiene un momento. Con S
## no se lanza.
func _drive_air_kick(spin: bool, move: Vector2) -> void:
	var body := _ctx.body
	var forward := _forward()
	var flat := Vector3(body.velocity.x, 0.0, body.velocity.z)
	if move.y < Catalog.MOVE_DEADZONE:
		flat += forward * maxf(0.0, AIR_KICK_SPEED - flat.dot(forward))
	var rise := body.velocity.y
	if rise > -AIR_KICK_FALL:
		rise = maxf(rise, AIR_SPIN_RISE if spin else AIR_KICK_RISE)
	body.velocity = flat + Vector3.UP * rise


## Velocidad del golpe lanzado: conserva el impulso hasta acabar el arco y luego frena.
func charge_motion(velocity: Vector3, delta: float) -> Vector3:
	var flat := Vector2(velocity.x, velocity.z).move_toward(Vector2.ZERO, CHARGE_DRAG * delta)
	return Vector3(flat.x, velocity.y, flat.y)


## Velocidad mientras la patada en carrera frena.
func brake_motion(velocity: Vector3, delta: float) -> Vector3:
	var flat := Vector2(velocity.x, velocity.z).move_toward(Vector2.ZERO, KICK_BRAKE * delta)
	return Vector3(flat.x, velocity.y, flat.y)


## Lanzarse al frente, hacia donde mira. No busca a nadie, y ya no se cambia de rumbo.
func _leap(over: bool) -> void:
	var body := _ctx.body
	var forward := _forward()
	var speed := maxf(body.velocity.dot(forward), Catalog.LEAP_SPEED)
	var rise := body.velocity.y
	if over and _can_rise():
		rise = maxf(rise, Catalog.FLIP_RISE)
	body.velocity = forward * speed + Vector3.UP * rise


func _can_rise() -> bool:
	return _ctx.body.velocity.y > -Catalog.FLIP_FALL


## Cayendo deprisa y cerca del suelo ya no da tiempo a girar.
func _room_to_flip() -> bool:
	return _can_rise() or float(_ctx.time_to_land.call(FLIP_TIME)) > FLIP_TIME


## Velocidad durante el ataque de salto: en el aire se conserva y en el suelo frena en seco.
func leap_motion(velocity: Vector3, delta: float) -> Vector3:
	var flat := Vector2(velocity.x, velocity.z)
	if flipping:
		flat = flat.move_toward(flat.limit_length(Catalog.FLIP_SPEED), FLIP_BRAKE * delta)
	elif _ctx.body.is_on_floor():
		flat = flat.move_toward(Vector2.ZERO, PLUNGE_BRAKE * delta)
	return Vector3(flat.x, velocity.y, flat.y)


## Los puños y las armas siguen su arco aunque se despegue a mitad; la patada pierde el
## apoyo y una embestida, el suelo.
func _survives_takeoff() -> bool:
	return strike.tech.aerial or strike.tech.charge or (fluid and strike.kind in [Catalog.Kind.PUNCH, Catalog.Kind.BATON, Catalog.Kind.STAFF]
		and float(strike.tech.lunge_speed) <= 0.0)


## Fracción de la recuperación desde la que sale el siguiente golpe.
func _link_from() -> float:
	if strike.feint:
		return Strike.FEINT_LINK
	if strike.tech.plunge:
		return PLUNGE_LINK
	if strike.blocked:
		# Un bloqueo quita la iniciativa, no corta el intercambio.
		return LINK_WHIFF if fluid else INF
	# El contacto adelanta la siguiente oportunidad, sin contar golpes.
	var from := LINK_CHARGE_WHIFF if charging else LINK_WHIFF
	if not strike.hit_targets.is_empty():
		from = LINK_PUNCH if fluid and strike.kind == Catalog.Kind.PUNCH else LINK_CONTACT
	# Con un arma en cada mano, la otra no espera a que la primera termine.
	if off_weapon != &"" and strike.kind == Catalog.Kind.BATON and _buffered_kind == Catalog.Kind.BATON \
			and _buffered_off != bool(strike.tech.off_hand):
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
		# Ya cubre con la otra mano: no hay nada que cortar.
		if guards_while_striking() and guard.held:
			return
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
	if strike.tech.plunge:
		return PLUNGE_GUARD
	return GUARD_FROM_WHIFF if strike.hit_targets.is_empty() else GUARD_FROM_CONTACT


func _tick_stance(delta: float) -> void:
	lead_blend = move_toward(lead_blend, float(lead_side), delta * 6.0)
	var ready := not brute and (guard.active or strike.is_busy() or (_free and (stagger_left > 0.0 or _combat_time > 0.0)))
	readiness = move_toward(readiness, 1.0 if ready else 0.0, delta * 5.0)


func _tick_strike(delta: float) -> void:
	var was_active := strike.phase == Strike.Phase.ACTIVE
	if strike.is_busy() and strike.tech.plunge:
		var release := float(strike.tech.active) * PLUNGE_RELEASE
		strike.hanging = not _ctx.body.is_on_floor() and float(_ctx.time_to_land.call(release)) > release
	if flipping and _ctx.body.is_on_floor():
		strike.settle()
	var event := strike.tick(delta)
	if fluid and strike.phase == Strike.Phase.WINDUP and not strike.hanging and strike.time_until(1.0) <= SWING_LEAD:
		_swing_sound()
	if event == Strike.Event.STARTED_ACTIVE:
		_begin_active()
	if strike.phase in [Strike.Phase.WINDUP, Strike.Phase.ACTIVE]:
		_warn()
	if strike.phase == Strike.Phase.ACTIVE:
		_sweep(strike.active_sweep())
	elif was_active and strike.phase == Strike.Phase.RECOVER:
		_sweep(1.0)
		if strike.tech.get("quake", false):
			_quake()
	if strike.planted_at >= 0.0 and not strike.blocked and _ctx.body.is_on_floor() and _slammed != strike.sequence:
		# La punta no llegó a rozar el suelo, pero el cuerpo sí ha caído con ella.
		var grip := _grip_at(1.0)
		var tip := grip.origin - grip.basis.z.normalized() * float(strike.tech.reach) * _ctx.body.global_basis.y.length()
		_slam(Vector3(tip.x, _ctx.body.global_position.y, tip.z))


## Empuñadura en ese punto del arco, con la vuelta que lleve el cuerpo.
func _grip_at(progress: float) -> Transform3D:
	var grip: Transform3D = _ctx.rod_grip.call(strike, progress)
	return strike.spin_around(_ctx.body, progress) * grip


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
	if strike.kind == Catalog.Kind.PUNCH and Catalog.travel_sign(strike.cut) == 0 and not strike.tech.free_hand:
		_alternate = 1 - _alternate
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
	if braking:
		lunge_left = 0.0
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
	# Golpeando sin bajar la guardia se anda como en guardia.
	var cap := SPEED_GUARD if guard.active else 1.0
	if strike.is_busy() and strike.tech.spin:
		cap = minf(cap, SPEED_GUARD if guard.active else (SPIN_SPEED_KICK if strike.kind == Catalog.Kind.KICK else SPIN_SPEED_ROD))
	match strike.phase:
		Strike.Phase.WINDUP: return minf(cap, SPEED_WINDUP if fluid else 0.78)
		Strike.Phase.ACTIVE: return minf(cap, SPEED_ACTIVE if fluid else 0.62)
		Strike.Phase.RECOVER: return minf(cap, SPEED_RECOVER if fluid else 0.80)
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
	cover = Vector2.ZERO
	_cover_left = 0.0
	shove = Vector3.ZERO
	reaction = Vector3.ZERO
	head_snap = Vector2.ZERO
	readiness = 0.0
	_combat_time = 0.0
	_guard_wait = 0.0
	_link_wait = 0.0
	_free = false
	_air_allowed = false
	_break_chain()


func _break_chain() -> void:
	_chain = 0


func _forward() -> Vector3:
	var forward := -_ctx.body.global_basis.z
	forward.y = 0.0
	return forward.normalized()


# =============================================================================
# GOLPEAR
# =============================================================================

## Quien esté delante y al alcance ve venir el golpe: su guardia se coloca antes del impacto.
func _warn() -> void:
	var body := _ctx.body
	var unit := body.global_basis.y.length()
	var forward := _forward()
	_threat_shape.radius = (float(strike.tech.reach) + THREAT_MARGIN) * unit \
		+ float(strike.tech.lunge_speed) * float(strike.tech.lunge_time)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _threat_shape
	query.transform = Transform3D(Basis.IDENTITY, body.global_position + Vector3.UP * unit)
	query.collision_mask = body.collision_mask
	query.exclude = [body.get_rid()]
	for found in body.get_world_3d().direct_space_state.intersect_shape(query, 32):
		var target := found.collider as Node3D
		if target == null or not target.has_method(&"receive_threat"):
			continue
		var toward := (target.global_position - body.global_position).slide(Vector3.UP)
		if strike.tech.flip or strike.tech.spin or forward.dot(toward.normalized()) >= FRONT_COS:
			target.receive_threat(body, strike)


## Un golpe en camino: con la guardia puesta, cubrir ese lado.
func threaten(attacker: Node3D, incoming: Strike) -> void:
	var toward := (attacker.global_position - _ctx.body.global_position).slide(Vector3.UP).normalized()
	if not guard.held or not guard.covers(_forward(), toward):
		return
	_cover_goal = _source_of(attacker, incoming.kind, incoming.cut, incoming.side,
		incoming.tech.low_attack, incoming.tech.overhead)
	_cover_left = maxf(_cover_left, THREAT_HOLD)


## Desde dónde llega un golpe, en los ejes de quien lo recibe (ver `cover`).
func _source_of(attacker: Node3D, kind: int, cut: int, side: int, low: bool, overhead: bool) -> Vector2:
	if kind in [Catalog.Kind.SHOVE, Catalog.Kind.BASH] or cut == Catalog.Cut.THRUST:
		return Vector2(0.0, -0.2)
	var their_right := (-attacker.global_basis.z).slide(Vector3.UP).normalized().cross(Vector3.UP)
	var travel := Catalog.travel_sign(cut)
	# Un golpe lateral empieza en el lado contrario al que viaja; uno recto, en su mano.
	var from := their_right * (float(-travel) if travel != 0 else side * 0.45)
	var height := float(-Catalog.vertical_sign(cut))
	if low:
		height = -1.0
	elif overhead:
		height = 1.0
	elif height == 0.0:
		height = -0.4 if kind == Catalog.Kind.KICK else 0.1
	return Vector2(from.dot(_forward().cross(Vector3.UP)), height)


## Subdividir la trayectoria evita que la punta del arma salte al otro
## lado de un objetivo pequeño entre dos pasos. Un solo rival por ataque.
func _sweep(progress: float) -> void:
	# El arma ya rebotó en una guardia: no sigue hacia quien esté detrás.
	if bounce.is_busy():
		return
	var start := _swept_to
	var phase := strike.phase
	_swept_to = progress
	var rod := strike.kind in [Catalog.Kind.BATON, Catalog.Kind.STAFF]
	# Una vuelta entera recorre mucho más: más muestras para no saltarse a nadie.
	var density := ROD_SAMPLES if rod else 18
	if strike.tech.spin:
		density *= 2
	var samples := maxi(1, ceili((progress - start) * density))
	for i in range(1, samples + 1):
		var p := lerpf(start, progress, float(i) / samples)
		if rod or p >= 0.2:
			_contact(p)
		if not strike.is_busy() or strike.rebound_from >= 0.0 or strike.phase != phase or bounce.is_busy():
			return


func _contact(progress: float) -> void:
	var body := _ctx.body
	var unit := body.global_basis.y.length()
	var forward := _forward()
	var heavy: bool = strike.cut == Catalog.Cut.THRUST or strike.tech.aerial \
		or strike.kind in [Catalog.Kind.STAFF, Catalog.Kind.BASH, Catalog.Kind.SHOVE]
	var reach := float(strike.tech["reach"]) * unit
	var radius := float(strike.tech["radius"]) * unit
	var query := PhysicsShapeQueryParameters3D.new()
	var rod := strike.kind in [Catalog.Kind.BATON, Catalog.Kind.STAFF]
	var grip := Transform3D.IDENTITY
	if rod:
		# El eje largo de la cápsula (+Y) sigue el eje del arma (-Z).
		grip = _grip_at(progress)
		_rod_shape.radius = radius
		_rod_shape.height = reach + 2.0 * radius
		query.shape = _rod_shape
		query.transform = Transform3D(grip.basis.orthonormalized() * Basis(Vector3.RIGHT, -PI / 2.0),
			grip.origin - grip.basis.z.normalized() * reach * 0.5)
	else:
		_sweep_shape.radius = radius
		var center := Catalog.limb_path(strike.tech, strike.side, progress)
		var origin := strike.spin_around(body, progress) * body.to_global(Vector3(center.x, center.y, -center.z))
		query.shape = _sweep_shape
		query.transform = Transform3D(Basis.IDENTITY, origin)
	# Los balones están en su propia capa y también se pueden patear.
	query.collision_mask = body.collision_mask | (1 << 1)
	if rod:
		query.collision_mask &= ~STAIR_RAMP_LAYER
	query.exclude = [body.get_rid()]
	var space := body.get_world_3d().direct_space_state
	var contacts := space.intersect_shape(query, 8)
	# Girando en el aire el arma no rebota: nadie se queda cabeza abajo contra un muro.
	if rod and not strike.tech.flip and not contacts.is_empty():
		# Una pared tiene prioridad aunque su origen esté detrás del jugador o el
		# motor devuelva primero a un personaje que se encuentra al otro lado.
		if _rod_obstacle(space, query, contacts, progress, unit, reach, grip):
			return
	if progress < 0.2:
		return
	# Si toca a dos a la vez, el golpe es para el que está más cerca.
	contacts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _distance_to(a.collider) < _distance_to(b.collider))
	for found in contacts:
		var target := found.collider as Node3D
		if target == null or target in strike.hit_targets:
			continue
		var fighter := target.has_method(&"receive_melee_hit")
		if fighter and strike.landed and not (strike.tech.spin or strike.tech.get("cleave", false)):
			continue
		if rod and is_hard_surface(target) and not (strike.tech.flip and fighter):
			continue
		var flat := target.global_position - body.global_position
		flat.y = 0.0
		var direction := forward if flat.length_squared() < 0.0001 else flat.normalized()
		if strike.tech.flip:
			# Boca abajo la hoja barre contra la marcha: tira del rival hacia atrás.
			direction = -body.velocity.slide(Vector3.UP).normalized()
			if direction.is_zero_approx():
				direction = -forward
		elif not strike.tech.spin and forward.dot(direction) < FRONT_COS:
			continue
		if not _has_clear_line(space, target, unit, query.transform.origin.y):
			continue
		# El empuje sigue al barrido sin alterar la comprobación de cobertura frontal.
		var travel := Catalog.travel_sign(strike.cut)
		if travel != 0:
			# Dando la vuelta, el empuje es tangente a la posición del rival.
			var lateral := (direction if strike.tech.spin else forward).cross(Vector3.UP) * float(travel)
			direction = (direction + lateral * 0.45).normalized()
		if fighter:
			strike.hit_targets.append(target)
			strike.landed = true
			var edge := _edge_on(target, grip, unit) if rod else 1.0
			heavy = heavy and edge >= SOLID_EDGE
			var result: int = target.receive_melee_hit(_make_hit(direction, edge))
			# La carga con escudo no devuelve nada: es lo que más cansa.
			var charge: bool = strike.kind == Catalog.Kind.BASH and strike.cut == Catalog.Cut.THRUST
			if fluid and result == Guard.Result.HIT and not strike.refunded and not charge and target is CharacterBody3D:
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


func _distance_to(target: Object) -> float:
	return _ctx.body.global_position.distance_squared_to((target as Node3D).global_position) if target is Node3D else INF


## Parte del daño según con qué tramo del arma le da: la distancia del agarre a su cuerpo.
func _edge_on(target: Node3D, grip: Transform3D, unit: float) -> float:
	var from := target.global_position
	var near := Geometry3D.get_closest_point_to_segment(grip.origin, from, from + Vector3.UP * 1.8 * unit)
	return Catalog.edge_factor(strike.tech, grip.origin.distance_to(near) / unit - BODY_DEPTH)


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
## contacto con la propia arma y usamos la normal de la superficie que tocó.
func _rod_obstacle(space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D,
		contacts: Array[Dictionary], progress: float, unit: float, reach: float, grip: Transform3D) -> bool:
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
	if progress < FLOOR_EXIT and strike.cut != Catalog.Cut.THRUST:
		# Al empezar un ascendente la punta larga roza el suelo o está saliendo de él.
		var next := _grip_at(progress + 0.01)
		var motion := next * (grip.affine_inverse() * point) - point
		if motion.dot(normal) > -0.002 * unit:
			return false
	if strike.tech.plunge and normal.y > 0.7:
		# La espada se clava en vez de rebotar.
		if strike.phase == Strike.Phase.ACTIVE:
			strike.plant(progress)
		_slam(point)
		return false
	var obstacle := instance_from_id(contact.collider_id) as Node3D
	# La pose se calcula mirando al frente: deshacer el giro que lleve.
	strike.rebound(progress, _ctx.body.global_basis.orthonormalized().inverse() * normal.rotated(Vector3.UP, -strike.spin_angle(progress)))
	impact_left = 0.045 if strike.kind == Catalog.Kind.STAFF else 0.035
	if is_lunging:
		_ctx.body.velocity = _ctx.body.velocity.slide(_forward())
		lunge_left = 0.0
	Audio.rebound(_ctx.body, point, strike.kind)
	# Las cajas reciben un impulso y los blancos del campo registran el impacto.
	if obstacle and obstacle.has_method(&"receive_melee_hit"):
		if not strike.landed:
			strike.landed = true
			strike.hit_targets.append(obstacle)
			var edge := Catalog.edge_factor(strike.tech, grip.origin.distance_to(point) / unit)
			var result: int = obstacle.receive_melee_hit(_make_hit(-normal, edge))
			hit_landed.emit(obstacle, result)
	elif obstacle is RigidBody3D:
		strike.hit_targets.append(obstacle)
		_push_body(obstacle, -normal)
		hit_landed.emit(obstacle, Guard.Result.HIT)
	return true


func _slam(point: Vector3) -> void:
	if _slammed == strike.sequence:
		return
	_slammed = strike.sequence
	impact_left = maxf(impact_left, PAUSE_HEAVY)
	var force := Catalog.rush_factor(_rush, float(strike.tech.rush))
	Audio.slam(_ctx.body, point, force)
	slammed.emit(point, force)


## El mazazo sacude el suelo: aparta y desequilibra a quien lo pisa cerca, aunque se cubra.
func _quake() -> void:
	var body := _ctx.body
	var unit := body.global_basis.y.length()
	var fists := Catalog.limb_path(strike.tech, strike.side, 1.0)
	var point := body.to_global(Vector3(fists.x, 0.0, -fists.z))
	_slam(point)
	for other: CharacterBody3D in body.get_tree().get_nodes_in_group(&"characters"):
		if other == body or other in strike.hit_targets or not other.is_on_floor() or not other._can_lose_balance():
			continue
		var gap := other.global_position - point
		if absf(gap.y) > 0.6 * unit or gap.slide(Vector3.UP).length() > Ogre.QUAKE_RADIUS * unit:
			continue
		if not _has_clear_line(body.get_world_3d().direct_space_state, other, unit, body.global_position.y + unit):
			continue
		var away := (other.global_position - body.global_position).slide(Vector3.UP).normalized()
		if away.is_zero_approx():
			away = _forward()
		other.receive_shove(away * Ogre.QUAKE_PUSH, Ogre.QUAKE_BALANCE)


## Una pared entre el pecho y el objetivo impide el golpe.
func _has_clear_line(space: PhysicsDirectSpaceState3D, target: Node3D, unit: float, height: float) -> bool:
	var from := _ctx.body.global_position + Vector3.UP * (1.2 * unit)
	var to := target.global_position
	to.y = height
	var query := PhysicsRayQueryParameters3D.create(from, to, _ctx.body.collision_mask, [_ctx.body.get_rid()])
	var hit := space.intersect_ray(query)
	return hit.is_empty() or hit.collider == target


## `edge`: parte del daño según con qué tramo del arma se golpea.
func _make_hit(direction: Vector3, edge := 1.0) -> Hit:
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
	var rushing := 1.0
	if strike.tech.aerial or strike.tech.charge:
		rushing = Catalog.rush_factor(_rush, float(strike.tech.get("rush", Catalog.RUSH_BONUS)))
		bonus *= rushing
	var push := lerpf(edge, 1.0, Catalog.SHAFT_PUSH)
	hit.trauma = float(strike.tech["trauma"]) * bonus * edge
	hit.posture = float(strike.tech["posture"]) * bonus * push
	hit.topple = float(strike.tech["topple"]) * bonus * push
	hit.knockback = float(strike.tech["knockback"]) * push * (rushing if strike.tech.charge else 1.0)
	hit.trample = float(strike.tech["trample"])
	hit.hitstun = float(strike.tech["hitstun"]) * push
	hit.pierce = float(strike.tech.get("pierce", 0.0))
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
	if result != Guard.Result.HIT:
		_cover_goal = _source_of(hit.attacker, hit.kind, hit.cut, hit.side, hit.low, hit.overhead)
		_cover_left = COVER_HOLD
		cover = cover.lerp(_cover_goal, 0.7)
	match result:
		Guard.Result.PARRIED:
			_link_wait = 0.0
			if guard.clicked:
				(hit.source as RefCounted).call(&"on_parried", DEFLECT_STAGGER, DEFLECT_POSTURE_LOSS)
			else:
				riposte_left = RIPOSTE_TIME
				(hit.source as RefCounted).call(&"on_parried")
				Audio.clash(_ctx.body)
			deflected.emit(guard.clicked)
		Guard.Result.BLOCKED:
			if shield:
				result = _block_with_shield(hit)
			elif _ctx.spend_stamina.call(hit.posture * _block_stamina() * _block_cost(), &"melee_block"):
				_ctx.take_damage.call(hit.trauma * BLOCK_TRAUMA)
				_lose_posture(hit.posture * _block_posture() * _block_cost() * _ctx.stats.guard_loss_factor())
				react(hit.direction, 0.28, hit.side)
				(hit.source as RefCounted).call(&"on_blocked")
			else:
				# Sin aguante la guardia cede y el golpe entra completo.
				guard.break_guard()
				result = Guard.Result.HIT
				_take_hit(hit)
		_:
			_take_hit(hit, back_damage(toward_dir))
	# Con todo el cuerpo detrás, parar el golpe no para el empuje.
	if result == Guard.Result.BLOCKED:
		trample(hit.direction, hit.knockback, hit.topple, hit.trample)
	elif result == Guard.Result.PARRIED:
		trample(hit.direction, hit.knockback, hit.topple, hit.trample * PARRY_TRAMPLE)
		if guard.clicked:
			redirected.emit(hit.attacker)
	return result


func _block_stamina() -> float:
	return DUAL_BLOCK_STAMINA if off_weapon != &"" else BLOCK_STAMINA


func _block_posture() -> float:
	return DUAL_BLOCK_POSTURE if off_weapon != &"" else BLOCK_POSTURE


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
	if not _spend_shield(hit.posture * SHIELD_BLOCK_STAMINA * Shields.value(shield_type, "blow")):
		guard.break_guard()
		_take_hit(hit)
		return Guard.Result.HIT
	var heavy := hit.kind in [Catalog.Kind.KICK, Catalog.Kind.STAFF, Catalog.Kind.SHOVE]
	_lose_posture(hit.posture * (SHIELD_HEAVY_POSTURE if heavy else SHIELD_BLOCK_POSTURE) * _ctx.stats.guard_loss_factor())
	_shield_jolt(hit.direction, 0.14, hit.side)
	_ctx.body.velocity += hit.direction * hit.knockback * SHIELD_PUSHBACK
	(hit.source as RefCounted).call(&"on_blocked", SHIELD_RECOIL)
	return Guard.Result.BLOCKED


func _spend_shield(cost: float) -> bool:
	return _ctx.spend_force.call(cost) if ethereal else _ctx.spend_stamina.call(cost, &"melee_block")


## Una bala que da en la plancha del escudo (lo que tapa lo decide la geometría, ver
## player.gd). Levantado, detenerla cuesta estamina y postura; sin ellas, la guardia
## se rompe y la bala pasa. Caído o a la espalda, la para sin más.
func stop_shot(direction: Vector3, impulse: float) -> bool:
	if not shield or not guard.active:
		return true
	if not _spend_shield(impulse * SHIELD_SHOT_STAMINA * Shields.value(shield_type, "shot")):
		guard.break_guard()
		return false
	_shield_jolt(direction, 0.1, -main_side)
	_lose_posture(impulse * SHIELD_SHOT_POSTURE * Shields.value(shield_type, "shot"))
	return true


func _shield_jolt(direction: Vector3, force: float, side: int) -> void:
	react(direction, force, side)
	shield_impact = 1.0
	shield_blocked.emit()


## Cuánto se agrava un golpe que llega desde `toward` (horizontal y normalizado).
func back_damage(toward: Vector3) -> float:
	if not Guard.is_behind(_forward(), toward):
		return 1.0
	return SHIELD_BACK_DAMAGE if shield and not ethereal else BACK_DAMAGE


## Lo mismo para una bala o un objeto que viaja hacia `direction`.
func back_shot(direction: Vector3) -> float:
	return lerpf(1.0, back_damage((-direction).slide(Vector3.UP).normalized()), BACK_RANGED)


func _take_hit(hit: Hit, back := 1.0) -> void:
	_break_chain()
	guard.click_left = 0.0
	var trauma := hit.trauma * back * (EXPOSED_DAMAGE if exposed else 1.0)
	_ctx.take_damage.call(_ctx.soften.call(trauma, hit.low, hit.overhead, hit.pierce) if _ctx.soften.is_valid() else trauma)
	# Antes que la postura: el golpe que la rompe todavía no cuenta como remate.
	_ctx.lose_balance.call(hit.topple * back)
	_lose_posture(hit.posture * back)
	var steady := brute and not _ctx.posture.is_broken and hit.posture * back < Ogre.FLINCH_POSTURE
	if strike.is_busy() and not steady:
		cancel_strike()
	var stun := hit.hitstun * lerpf(1.0, back, BACK_STUN) * (Ogre.POISE if brute else 1.0)
	if steady:
		stun = 0.0
	if stun > stagger_left:
		stagger_left = stun
		staggered.emit()
	var force := clampf(hit.posture / 24.0, 0.65, 1.4)
	react(hit.direction, force, hit.side)
	if fluid:
		_flinch(hit, force)
	shove = Vector3.ZERO
	_ctx.body.velocity += hit.direction * hit.knockback * (Ogre.POISE if brute else 1.0)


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
	_break_chain()
	cancel_strike()
	guard.click_left = 0.0
	stagger_left = stagger * (Ogre.PARRY_STAGGER if brute else 1.0)
	_lose_posture(posture_loss, PARRY_POSTURE_DELAY if fluid else 0.0)
	parried.emit()
	staggered.emit()


## El atacante fue bloqueado: rebota y tarda más en recuperarse.
func on_blocked(recoil := BLOCK_RECOIL) -> void:
	# La mole no rebota: el mazazo llega al suelo igual.
	if brute:
		return
	strike.blocked = true
	strike.add_recovery(recoil if fluid else maxf(recoil, 0.12))
