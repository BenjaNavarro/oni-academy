extends Node
## Cerebro de un bot. Mira, decide y pulsa: todo pasa por BotInput, así que el bot
## se mueve, golpea, se cansa y cae con las mismas reglas que el jugador.
##
## Se defiende de cualquiera que lo ataque, no solo de su rival: casi siempre con el paso
## en guardia, que cuesta la mitad que la esquiva y sigue cubriendo.
##
## Ronda entre puntos del mapa; si ve, oye o siente a un rival, va a por él. Cuerpo a
## cuerpo espera su turno alrededor (BotArena reparte los turnos) y el tirador guarda
## la distancia. Al perder al rival busca donde lo vio por última vez.

const Look = preload("res://scripts/character/character_look.gd")
const Catalog = preload("res://scripts/bots/bot_catalog.gd")
const Shields = preload("res://scripts/player/shield_catalog.gd")
const BotKeys = preload("res://scripts/bots/bot_input.gd")
const Strike = preload("res://scripts/player/melee/melee_strike.gd")
const Powers = preload("res://scripts/bots/bot_powers.gd")
const Abilities = Powers.Abilities
const Guns = preload("res://scripts/player/weapons/gun_catalog.gd")
const Strikes = preload("res://scripts/player/melee/melee_catalog.gd")
const Guard = preload("res://scripts/player/melee/melee_guard.gd")

enum State { PATROL, SEARCH, FIGHT }

const SIGHT := 24.0
## Coseno del medio ángulo de visión. Muy cerca nota a cualquiera.
const SIGHT_COS := 0.35
const NEAR_SENSE := 3.0
const HEARING := 26.0
const SENSE_STEP := 0.12
## Un arco apenas suena: parte de la distancia a la que se oye un disparo.
const QUIET_GUNS := {&"longbow": 0.2, &"crossbow": 0.3}
## Lo que deja pasar una pared de cualquier ruido.
const MUFFLED := 0.5
## Hasta dónde se ve a quien va agachado o tumbado (parte de SIGHT) y con qué rapidez se le
## reconoce; quieto, todavía menos. De lejos cuesta más.
const LOW_SIGHT := 0.75
const PRONE_SIGHT := 0.5
const LOW_NOTICE := 0.4
const PRONE_NOTICE := 0.25
const STILL_NOTICE := 0.6
const FAR_NOTICE := 0.5
## Con esta parte de la atención ya va a mirar qué era.
const SUSPICIOUS := 0.5
## De oído no se sabe el sitio exacto: error (m) por cada metro de distancia.
const HEARING_ERROR := 0.15
## Tras perderlo de vista sigue su rastro este tiempo, y a partir de ahí va a ciegas.
const TRACK_TIME := 1.2
const GIVE_UP_TIME := 7.0
const SEARCH_TIME := 4.0
## Distancia a la que deja de seguir la ruta y pelea de frente.
const DUEL_DISTANCE := 4.2
const TURN_SPEED := 6.5
const REPATH_TIME := 0.4
const STUCK_TIME := 0.6
## Estamina (fracción) con la que se retira a descansar y con la que vuelve.
const TIRED := 0.2
const RESTED := 0.55
## Por debajo de esta fracción no alarga un combo: lo que queda es para defenderse.
const RESERVE := 0.35
## La esquiva larga cuesta el doble que el paso: solo si le sobra estamina.
const LONG_DODGE := 0.6
## Lo que se acercan ambos mientras se prepara el golpe (m).
const REACH_MARGIN := 0.3
## Lo que todavía avanza quien cae con el montante (m).
const LEAP_REACH := 1.4
## Lo que puede quedar más lejos de la distancia que busca sin corregirla (m).
const HOLD_SLACK := 0.12
## A esta distancia (m) más allá del alcance del rival ya conviene ir cubierto.
const WARY_MARGIN := 0.6
## Ataque de salto: lo que mantiene Espacio (s) y desde qué distancias llega (m), según caiga
## con un arma pesada, dé una voltereta por encima o patee en el aire.
const LEAP_CHARGE := 0.48
const LEAP_LIMIT := 2.4
const LEAP_PLUNGE := Vector2(2.4, 4.0)
const LEAP_FLIP := Vector2(1.7, 2.9)
const LEAP_KICK := Vector2(1.6, 2.5)
## A esta distancia (m) agarra o empuja desde la guardia, y lo que espera antes de repetirlo (s).
const CLINCH := 1.08
const CLINCH_LIMIT := 0.8
const CLINCH_FOLLOW := 2.0
const CLINCH_REST := Vector2(3.0, 6.0)
## El ogro: descanso entre agarres (s), con qué frecuencia agarra (y a quien se cubre), hasta
## dónde busca a otro para tirárselo (m) y cuánto espera a tenerlo en la mira (s).
const GRAB_REST := Vector2(5.0, 9.0)
const GRAB_CHANCE := 0.4
const GRAB_GUARDED := 0.7
const GRAB_MARK := 11.0
const GRAB_PATIENCE := 2.4
## Salto alto del ogro: lo que carga y lo que dura como mucho (s), a qué distancia de su rival
## quiere caer, el techo que necesita y el desnivel que salva (m).
const VAULT_CHARGE := 1.35
const VAULT_LIMIT := 4.5
const VAULT_SHORT := 1.9
const VAULT_ROOM := 7.5
const VAULT_RISE := 3.8
## Acercarse por la espalda: desde dónde se agacha (m) y cuánto insiste (s).
const SNEAK_FROM := 5.0
const SNEAK_TIME := 9.0
## Con el rival dentro de su arma, cuántas veces prefiere apartarlo de una patada.
const MAKE_ROOM := 0.6

var body: CharacterBody3D
var input: BotKeys
var arena: Node
var kind: Dictionary
## Cómo aparece en pantalla.
var label := ""
var color := Color.WHITE
var level: Dictionary
## Su comportamiento (character_look.gd): atención, acampar, moverse de lado, saltar.
var manner := Look.defaults()
## Acampado: no sale a buscar a quien pierde de vista.
var _camps := false
var _hop_left := 1.0
var state := State.PATROL
var target: CharacterBody3D
var can_see_target := false

var _awareness := 0.0
## A quien está viendo ahora, aunque todavía no lo haya reconocido.
var _glimpse: CharacterBody3D
var _sense_left := 0.0
var _unseen_time := 0.0
var _last_seen := Vector3.ZERO
var _last_health := 0.0
var _state_time := 0.0

var _path := PackedVector3Array()
var _path_index := 0
var _path_goal := Vector3.INF
var _repath_left := 0.0
var _goal := Vector3.INF
var _wait_left := 0.0
var _look_yaw := 0.0
var _stuck_left := STUCK_TIME
var _stuck_from := Vector3.ZERO
var _stuck_count := 0
var _sidestep_left := 0.0

var _strafe := 1.0
var _strafe_left := 0.0
var _pause_left := 0.0
var _guard_left := 0.0
var _dodge_left := 0.0
var _dodge_move := Vector2.ZERO
var _strike_action: StringName = &""
var _combo_left := 0
## Rival -> último golpe suyo al que ya respondió (o decidió no responder).
var _answered := {}
## En este acercamiento va con la guardia arriba.
var _wary := false
## Castiga la postura rota de su rival. Se decide una vez cada vez que se rompe.
var _punishing := false
var _saw_exposed := false
var _finished_strike := 0
var _tired := false
var _charging := false
var _was_far := true

var _aim_point := Vector3.ZERO
var _aim_time := 0.0
var _aim_error := Vector3.ZERO
var _shot_left := 0.0

## Lo que hace con sus poderes.
var powers := Powers.new()
## Va a saltar sobre su rival en este acercamiento.
var _leaping := false
## Segundos desde que empezó el salto; negativo si no está en ninguno.
var _leap_time := -1.0
var _leap_released := false
## Lado con el que encadena los golpes; así salen las vueltas. Cero, cualquiera.
var _flow := Vector2.ZERO
var _last_action: StringName = &""
## Lo que hará en cuanto la guardia esté arriba: agarrar o empujar.
var _clinch: StringName = &""
var _clinch_time := 0.0
var _clinch_sent := false
var _clinch_left := 0.0
## El ogro: descanso entre agarres (s) y la fuerza con la que quiere lanzar (0..1).
var _grab_left := 0.0
var _grab_power := 0.0
## Su salto alto: descanso hasta el siguiente (s) y segundos desde que empezó; negativo, en ninguno.
var _vault_left := 0.0
var _vault_time := -1.0
## Se acerca por la espalda, agachado.
var _sneak_left := 0.0
var _sneaks := false
## Avanza cubierto contra quien le dispara.
var _covers_fire := false
var _stumbled := false


func setup(owner_body: CharacterBody3D, owner_input: BotKeys, owner_arena: Node, bot_kind: int, bot_level: int) -> void:
	add_to_group(preload("res://scripts/player/noise.gd").LISTENERS)
	body = owner_body
	input = owner_input
	arena = owner_arena
	kind = Catalog.KINDS[bot_kind]
	level = Catalog.LEVELS[bot_level]
	if not body.look.is_empty():
		manner = body.look
		level = Look.temper(level, Catalog.beside(bot_level, -1), Catalog.beside(bot_level, 1), manner)
	if body.is_ogre:
		kind = kind.duplicate()
		kind.reach = Catalog.Ogre.REACH
		kind.ring = Catalog.Ogre.RING
		level = level.duplicate()
		level.merge(Catalog.Ogre.BOT_LEVEL, true)
	# Decidir antes de que el cuerpo lea la entrada en el mismo paso de física.
	process_physics_priority = -1
	_sense_left = randf() * SENSE_STEP
	powers.setup(self)


## Vuelve a empezar tras reaparecer.
func reset() -> void:
	input.release_all()
	arena.end_turn(self)
	state = State.PATROL
	target = null
	can_see_target = false
	_awareness = 0.0
	_glimpse = null
	_look_yaw = body.rotation.y
	_last_health = body.vitality.available()
	_goal = Vector3.INF
	_path.clear()
	_path_goal = Vector3.INF
	_wait_left = randf_range(0.2, 1.0)
	_strike_action = &""
	_combo_left = 0
	_guard_left = 0.0
	_dodge_left = 0.0
	_pause_left = 0.0
	_answered.clear()
	_punishing = false
	_saw_exposed = false
	_tired = false
	_was_far = true
	_stuck_count = 0
	_calm()
	powers.reset()
	body.camera_mount.rotation.x = 0.0
	body.equip(kind.weapon)
	if kind.items.keys().any(Shields.is_shield) and not body.has_shield():
		body.toggle_shield()


func is_gunner() -> bool:
	return kind.weapon == &"pistol"


func _physics_process(delta: float) -> void:
	if not arena.is_ready:
		return
	# Sin control: soltar todo y ceder el turno.
	if not body.vitality.is_conscious() or body.is_knocked_down or body.is_getting_up \
			or body.is_stumbling or body.is_exposed or body.is_in_takedown:
		powers.interrupt()
		input.release_all()
		_strike_action = &""
		_combo_left = 0
		_dodge_left = 0.0
		_calm()
		arena.end_turn(self)
		_recover_step()
		return
	_stumbled = false
	_state_time += delta
	_pause_left -= delta
	_guard_left -= delta
	_shot_left -= delta
	_clinch_left -= delta
	input.move = Vector2.ZERO
	_sense_left -= delta
	var vanished := _target_vanished()
	if vanished:
		_sense_left = 0.0
	if _sense_left <= 0.0:
		_sense_left += SENSE_STEP
		_sense()
	if vanished and _target_vanished():
		# Se esfumó delante de él y no hay otro a la vista: a buscarlo donde lo vio.
		_awareness = 0.0
		_glimpse = null
		_enter(State.SEARCH)
	if body.is_ogre and (_advance_grab(delta) or _advance_vault(delta)):
		return
	if _advance_dodge(delta) or _advance_leap(delta) or _advance_clinch(delta):
		return
	_advance_strike()
	if powers.think(delta):
		return
	match state:
		State.PATROL: _patrol(delta)
		State.SEARCH: _search(delta)
		State.FIGHT: _fight(delta)


# =============================================================================
# SENTIDOS
# =============================================================================

func _sense() -> void:
	var seen: CharacterBody3D
	var nearest := INF
	var heard: CharacterBody3D
	for other: CharacterBody3D in arena.rivals_of(body):
		var distance := body.global_position.distance_to(other.global_position)
		if distance < nearest and _sees(other, distance):
			seen = other
			nearest = distance
		if other._weapons.cooldown > 0.0 and other._weapons.equipped in other._weapons.GUNS \
				and distance < HEARING * _wariness() * float(QUIET_GUNS.get(other._weapons.equipped, 1.0)):
			heard = other
		elif state != State.FIGHT and heard == null and _hears(other.global_position, other.noise.radius):
			heard = other
	if seen == null and is_instance_valid(_glimpse) and state == State.PATROL and _awareness >= SUSPICIOUS:
		# Se le escapó antes de reconocerlo: va a ver qué era.
		investigate(_glimpse.global_position)
	_glimpse = seen
	can_see_target = target != null and seen != null and (seen == target or _sees(target, body.global_position.distance_to(target.global_position)))
	if seen:
		_awareness += SENSE_STEP / float(level.notice) * _notice_rate(seen, nearest)
	else:
		_awareness = maxf(0.0, _awareness - SENSE_STEP * 0.5)
	if state == State.FIGHT:
		# Cambiar de rival solo si el actual no está a la vista.
		if seen and not can_see_target:
			target = seen
			can_see_target = true
	elif seen and _awareness >= 1.0:
		_engage(seen)
	var health: float = body.vitality.available()
	if health < _last_health - 0.5:
		var attacker: CharacterBody3D = arena.attacker_of(body, SENSE_STEP * 2.0)
		# Un golpe perdido de un compañero no los enfrenta.
		if attacker and attacker not in arena.rivals_of(body):
			attacker = null
		if attacker and attacker.is_hidden_from(body):
			# Le pegó alguien a quien no ve: mira a su alrededor.
			investigate(body.global_position)
		elif state != State.FIGHT:
			if attacker == null:
				attacker = arena.nearest_rival(body)
			if attacker:
				_engage(attacker)
		elif attacker and attacker != target and _is_closer(attacker):
			# Le pega otro que está más cerca que su rival: se encara con él.
			_engage(attacker)
	elif heard:
		hear_steps(heard)
	_last_health = health


## Su rival se hizo invisible: lo pierde en el acto, no en el próximo vistazo.
func _target_vanished() -> bool:
	return state == State.FIGHT and is_instance_valid(target) and target.is_hidden_from(body)


func _is_closer(other: CharacterBody3D) -> bool:
	return not is_instance_valid(target) or body.global_position.distance_squared_to(other.global_position) \
		< body.global_position.distance_squared_to(target.global_position) * 1.2


func _sees(other: CharacterBody3D, distance: float) -> bool:
	var reach := PRONE_SIGHT if other.is_prone else LOW_SIGHT if other.is_crouching else 1.0
	if distance > SIGHT * lerpf(1.0, _wariness(), 0.4) * (1.0 if other == target else reach) or other.is_hidden_from(body):
		return false
	var toward := other.global_position - body.global_position
	toward.y = 0.0
	# Peleando sigue al rival con la mirada; el ángulo solo importa para descubrirlo. A quien
	# se acerca agachado y despacio no lo nota por la espalda ni estando encima.
	var sneaking: bool = other.is_crouching and not other.is_crouch_running
	if (distance > NEAR_SENSE or sneaking) and other != target and toward.normalized().dot(_forward()) < SIGHT_COS:
		return false
	var eyes := body.global_position + Vector3.UP * 1.6
	for height in [0.62, 0.92]:
		if arena.clear_view(eyes, _point_on(other, height)):
			return true
	return false


## Con qué rapidez reconoce a quien está viendo: 1 es lo normal.
func _notice_rate(other: CharacterBody3D, distance: float) -> float:
	var rate := 2.0 if distance < NEAR_SENSE * 2.0 else remap(minf(distance, SIGHT), NEAR_SENSE * 2.0, SIGHT, 1.0, FAR_NOTICE)
	if other.is_prone:
		rate *= PRONE_NOTICE
	elif other.is_crouching:
		rate *= LOW_NOTICE
	if other.velocity.length() < 0.3:
		rate *= STILL_NOTICE
	return rate * other.stats.notice_factor()


## Cuánto sospecha de él (0..1); 1, ya lo descubrió.
func suspicion_of(other: CharacterBody3D) -> float:
	if state == State.FIGHT:
		return 1.0 if target == other else 0.0
	return clampf(_awareness, 0.0, 0.99) if _glimpse == other else 0.0


func _hears(place: Vector3, radius: float) -> bool:
	var loud := radius * _wariness()
	var distance := body.global_position.distance_to(place)
	if distance > loud:
		return false
	return distance < loud * MUFFLED or arena.clear_view(body.global_position + Vector3.UP * 1.6, place + Vector3.UP * 0.8)


## Pasos de un rival: va hacia donde le parece que está.
func hear_steps(other: CharacterBody3D) -> void:
	var error := body.global_position.distance_to(other.global_position) * HEARING_ERROR
	var place := other.global_position + Vector3(randf_range(-error, error), 0.0, randf_range(-error, error))
	if state == State.PATROL:
		investigate(place)
	elif state == State.SEARCH and place.distance_to(_last_seen) > 2.0:
		_last_seen = place
		_wait_left = 0.0


## Un ruido suelto: alguien que cae o algo que golpea contra el suelo.
func hear(place: Vector3, radius: float, by: CharacterBody3D) -> void:
	if state != State.FIGHT and body.vitality.is_conscious() and by in arena.rivals_of(body) and _hears(place, radius):
		investigate(place)


## Cuánto más atento que lo normal (1), según su comportamiento.
func _wariness() -> float:
	return 0.5 + float(manner.alertness) / 10.0


## Punto del cuerpo de otro, a una fracción de su altura actual.
func _point_on(other: CharacterBody3D, fraction := 0.62) -> Vector3:
	return other.global_position + Vector3.UP * float(other.collision_shape.shape.height) * fraction


func _engage(other: CharacterBody3D) -> void:
	target = other
	can_see_target = true
	_unseen_time = 0.0
	_last_seen = other.global_position
	_aim_point = _point_on(other)
	_aim_error = _miss()
	_aim_time = 0.0
	_was_far = true
	_covers_fire = randf() < float(level.guard) + 0.2
	_sneaks = randf() < float(level.sneak)
	_sneak_left = SNEAK_TIME
	_camps = manner.camping > 0 and randf() < float(manner.camping) / 10.0
	_enter(State.FIGHT)
	arena.raise_alarm(self, other.global_position)


## Lo tumbó `other` o, si `won`, lo tumbó él.
func remember_fall(_other: CharacterBody3D, _won: bool) -> void:
	pass


# Lo que cambia quien aprende de sus rivales (arena_brain.gd).
## Lo que suma a desviar o esquivar el golpe que le lanzan.
func _reading(_foe: CharacterBody3D) -> float:
	return 0.0


## Con qué frecuencia agarra a su rival cuando se cubre.
func _grab_chance() -> float:
	return level.grab


## Un ruido o el aviso de un compañero: ir a mirar.
func investigate(place: Vector3) -> void:
	if state == State.FIGHT:
		return
	_last_seen = place
	_enter(State.SEARCH)


func _enter(next: State) -> void:
	state = next
	_state_time = 0.0
	_stuck_count = 0
	if next != State.FIGHT:
		_calm()
		target = null
		can_see_target = false
		arena.end_turn(self)
		input.release_all()
		_strike_action = &""
		_combo_left = 0
		_guard_left = 0.0


# =============================================================================
# RONDA Y BÚSQUEDA
# =============================================================================

## Si entrevé a alguien se para y se gira hacia él hasta reconocerlo.
func _stare(delta: float) -> bool:
	if not is_instance_valid(_glimpse):
		return false
	input.set_held(&"sprint", false)
	var gap := _glimpse.global_position - body.global_position
	_turn_to(atan2(-gap.x, -gap.z), delta, 4.0)
	return true


func _patrol(delta: float) -> void:
	_level_view(delta)
	if _stare(delta):
		return
	input.set_held(&"sprint", false)
	if _wait_left > 0.0:
		_wait_left -= delta
		if manner.camping > 0 and randf() < delta * 0.5:
			# Vigila a un lado y a otro.
			_look_yaw = body.rotation.y + randf_range(-1.4, 1.4)
		_turn_to(_look_yaw, delta, 1.6)
		return
	if _goal == Vector3.INF:
		_goal = arena.patrol_point(self)
	if _go_to(_goal, false, delta) or _stuck_count > 5:
		_goal = Vector3.INF
		_stuck_count = 0
		_wait_left = randf_range(0.8, 2.6) * (1.0 + float(manner.camping) * 0.9)
		_look_yaw = body.rotation.y + randf_range(-1.8, 1.8)


func _search(delta: float) -> void:
	_level_view(delta)
	if _stare(delta):
		return
	if _wait_left > 0.0 and _state_time < 0.2:
		_wait_left = 0.0
	if _wait_left <= 0.0:
		if not _camps and not _go_to(_last_seen, body.global_position.distance_to(_last_seen) > 5.0, delta) and _stuck_count < 5 and _state_time < 14.0:
			return
		_wait_left = SEARCH_TIME
		_look_yaw = body.rotation.y + 1.5
	input.set_held(&"sprint", false)
	_wait_left -= delta
	# Mira a un lado y al otro antes de volver a la ronda.
	if _wait_left < SEARCH_TIME * 0.5 and _wait_left + delta >= SEARCH_TIME * 0.5:
		_look_yaw -= 3.0
	_turn_to(_look_yaw, delta, 2.2)
	if _wait_left <= 0.0:
		_goal = Vector3.INF
		_enter(State.PATROL)


# =============================================================================
# PELEA
# =============================================================================

func _fight(delta: float) -> void:
	if not is_instance_valid(target) or not target.vitality.is_conscious():
		_goal = Vector3.INF
		_wait_left = randf_range(0.6, 1.6)
		_look_yaw = body.rotation.y
		_enter(State.PATROL)
		return
	_unseen_time = 0.0 if can_see_target else _unseen_time + delta
	if _unseen_time < TRACK_TIME:
		_last_seen = target.global_position
	elif _unseen_time > GIVE_UP_TIME or _flat(_last_seen - body.global_position).length() < 1.2:
		_enter(State.SEARCH)
		return
	var gap := _flat(_last_seen - body.global_position)
	var distance := gap.length()
	if _camps and not can_see_target and distance > DUEL_DISTANCE:
		# Lo espera donde está, sin quitar ojo de por donde se fue.
		input.set_held(&"attack", false)
		input.set_held(&"sprint", false)
		arena.end_turn(self)
		_level_view(delta)
		_turn_to(atan2(-gap.x, -gap.z), delta)
		return
	if body.is_ogre and _begin_vault(gap, distance):
		return
	var same_level := absf(_last_seen.y - body.global_position.y) < 1.0
	if is_gunner():
		_shoot_it_out(gap, distance, delta)
	elif can_see_target and same_level and distance < DUEL_DISTANCE:
		_duel(gap, distance, delta)
	else:
		_was_far = true
		_level_view(delta)
		arena.end_turn(self)
		if _stalk(distance, delta):
			return
		# Contra quien dispara avanza cubierto, si lo que lleva para balas.
		var covered := _covers_fire and _under_fire(distance)
		_set_guard(covered)
		_go_to(_last_seen, distance > 4.0 and not _tired and not covered, delta)


func _duel(gap: Vector3, distance: float, delta: float) -> void:
	_level_view(delta)
	_turn_to(atan2(-gap.x, -gap.z), delta)
	if _was_far:
		_was_far = false
		_charging = randf() < float(level.charge) and not _tired
		_leaping = not _charging and randf() < float(level.leap) and not _tired
		_wary = randf() < float(level.guard)
	_watch_opening()
	if _sneak_left > 0.0 and _stalk(distance, delta):
		return
	var strike: Strike = body._melee.strike
	if strike.is_busy() or _strike_action != &"":
		if not _covers_while_striking():
			_set_guard(false)
		# Acompañar el golpe hasta quedar a una distancia cómoda.
		if distance > float(kind.reach) * 0.85:
			input.move = Vector2.UP
		return
	_tired = body.stamina < body.max_stamina * (RESTED if _tired else TIRED)
	if _react():
		return
	if body.is_dashing:
		# A medio paso no se puede golpear, y bajar la guardia lo dejaría vendido.
		return
	var down: bool = target.is_knocked_down or target.is_getting_up
	var ready: bool = _punishing or (not _tired and _pause_left <= 0.0)
	var my_turn: bool = ready and not down and body._melee.stagger_left <= 0.0 and arena.take_turn(self)
	if _charging and my_turn:
		_set_guard(false)
		if distance < float(kind.reach) + 0.75:
			_charging = false
			_combo_left = 0
			# El escudero carga detrás del escudo: eso arrolla una guardia.
			_begin_strike(&"function" if _shielded() else &"attack", Vector2.UP)
			return
		input.set_held(&"sprint", true)
		input.move = Vector2.UP
		return
	_charging = false
	input.set_held(&"sprint", false)
	if _leaping and my_turn and _begin_leap(distance, gap):
		return
	if not my_turn and not down and distance < CLINCH + 0.15 and _facing(gap) > 0.9 and _begin_clinch(&"function", level.shove):
		return
	if my_turn and distance <= float(kind.reach) and _facing(gap) > 0.96:
		_combo_left = randi_range(0, int(level.combo) - 1)
		_flow = [Vector2.LEFT, Vector2.RIGHT].pick_random() if randf() < float(level.flow) else Vector2.ZERO
		_last_action = &""
		_attack(distance)
		return
	_set_guard(_guard_left > 0.0 or _tired or (_wary and not _punishing and _in_danger()))
	# Con su turno se para bien dentro del alcance: HOLD_SLACK no debe dejarlo fuera.
	var wanted: float = float(kind.reach) - HOLD_SLACK - 0.03 if my_turn else float(kind.ring) + (0.8 if _tired else 0.0)
	_hold_distance(distance, wanted, 0.0 if my_turn else 0.8, delta)


## Al rival se le rompe la postura: durante un par de segundos no puede defenderse.
func _watch_opening() -> void:
	var open: bool = (target.is_exposed or target.is_dazed) and not target.is_knocked_down
	if open and not _saw_exposed:
		_punishing = randf() < float(level.punish)
	elif not open:
		_punishing = false
	_saw_exposed = open


## Elige golpe según la distancia, la guardia y el equilibrio del rival.
func _attack(distance: float) -> void:
	if body.is_ogre:
		# A quien se cubre, la mano: la guardia no para un agarre.
		if _grab_left <= 0.0 and randf() < (GRAB_GUARDED if target._melee.guard.active else GRAB_CHANCE) and _begin_grab():
			return
		# El mazazo, contra quien se cubre o si lo rodean.
		var slams: bool = target._melee.guard.active or randf() < 0.3
		_begin_strike(&"kick" if slams else &"attack", [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT].pick_random())
		return
	var guarding: bool = target._melee.guard.active
	var low_guard: bool = target._melee.guard.low
	if guarding and distance < CLINCH + 0.35 and _begin_clinch(&"reload-grab", _grab_chance()):
		# La guardia no para un agarre.
		return
	if _flow != Vector2.ZERO and _last_action != &"" and _chain(distance):
		return
	if _punishing and distance < Catalog.KICK_REACH and (target.balance.ratio() < 0.65 or randf() < 0.5):
		# Abierto: los puños hieren más, pero una patada o el escudo lo tiran.
		_begin_strike(&"function" if _shielded() and distance < 1.3 else &"kick", Vector2.ZERO)
	elif guarding and _shielded() and distance < 1.3 and randf() < 0.5:
		_begin_strike(&"function", Vector2.ZERO)
	elif guarding and not low_guard and distance < Catalog.KICK_REACH and randf() < 0.55:
		# Una patada baja pasa por debajo de la guardia de pie.
		_begin_strike(&"kick", Vector2.UP)
	elif distance < Catalog.near_reach(kind.weapon) and distance < Catalog.KICK_REACH and randf() < MAKE_ROOM:
		# Demasiado cerca para su arma: lo aparta de una patada.
		_begin_strike(&"kick", Vector2.ZERO)
	elif kind.weapon == &"unarmed" and (distance > 1.3 or randf() < 0.3) and distance < Catalog.KICK_REACH:
		_begin_strike(&"kick", [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT].pick_random())
	else:
		var off_hand: bool = body._melee.off_weapon != &"" and randf() < 0.4
		var way: Vector2 = _flow if _flow != Vector2.ZERO and Strikes.is_long(kind.weapon) \
			else [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN].pick_random()
		_begin_strike(&"function" if off_hand else &"attack", way)


## Con escudo o dos armas, quien va prevenido golpea sin bajar la guardia.
func _covers_while_striking() -> bool:
	return _wary and body._melee.guards_while_striking()


## La dirección pulsada en ese instante decide la trayectoria.
func _begin_strike(action: StringName, direction: Vector2) -> void:
	if not (_covers_while_striking() and action != &"kick"):
		_set_guard(false)
	input.move = direction
	input.set_held(action, true)
	_strike_action = action
	_last_action = action


## Soltar el botón durante la preparación sería un amague: esperar al golpe, y
## encadenar el siguiente mientras se recupera.
func _advance_strike() -> void:
	var melee = body._melee
	var strike: Strike = melee.strike
	if _strike_action != &"":
		if strike.phase == Strike.Phase.WINDUP or melee._buffered_kind >= 0:
			return
		input.set_held(_strike_action, false)
		_strike_action = &""
	if strike.phase == Strike.Phase.RECOVER and _combo_left > 0:
		_combo_left -= 1
		var distance := _flat(target.global_position - body.global_position).length() if is_instance_valid(target) else INF
		var spare: bool = _punishing or body.stamina > body.max_stamina * RESERVE
		if spare and distance < float(kind.reach) + 0.15 and not strike.blocked and not target.is_knocked_down:
			_attack(distance)
		else:
			_combo_left = 0
	elif strike.phase == Strike.Phase.IDLE and arena.has_turn(self) and _pause_left <= 0.0 and strike.sequence != _finished_strike:
		_finished_strike = strike.sequence
		_rest_after_attack()


func _rest_after_attack() -> void:
	_pause_left = randf_range(level.pause[0], level.pause[1])
	arena.end_turn(self)
	_wary = randf() < float(level.guard)
	# El escudero espera cubierto casi siempre.
	if randf() < float(level.guard) + (0.4 if _shielded() else 0.0):
		_guard_left = _pause_left


## Responde una sola vez a cada golpe que le lanzan. Verdadero si esquiva.
func _react() -> bool:
	var foe := _incoming()
	if foe == null:
		return false
	_answered[foe] = foe._melee.strike.sequence
	var roll := randf()
	var reading := _reading(foe)
	var parry := float(level.parry) + reading * 0.5
	if roll < parry:
		# Pulsar la guardia justo antes del contacto desvía el golpe.
		_set_guard(false)
		_set_guard(true)
		_guard_left = 0.4
		return false
	# Cansado, un paso atrás sale más barato que aguantar el golpe.
	if roll < parry + (float(level.dodge) + reading * 0.5) * (1.4 if _tired else 1.0):
		return _evade(foe)
	return false


## El rival más cercano que prepara un golpe que lo va a alcanzar y que puede ver venir.
func _incoming() -> CharacterBody3D:
	var nearest: CharacterBody3D
	var nearest_distance := INF
	for other: CharacterBody3D in arena.rivals_of(body):
		if other.is_hidden_from(body):
			continue
		var strike: Strike = other._melee.strike
		if strike.phase != Strike.Phase.WINDUP or _answered.get(other, -1) == strike.sequence:
			continue
		var away := _flat(body.global_position - other.global_position)
		var distance := away.length()
		if distance >= nearest_distance or distance > _reach_of(strike) + REACH_MARGIN:
			continue
		away = away.normalized()
		if _flat(-other.global_basis.z).normalized().dot(away) < 0.5:
			continue
		# Por la espalda no lo ve venir.
		if other != target and _forward().dot(-away) < SIGHT_COS:
			continue
		nearest = other
		nearest_distance = distance
	return nearest


## Quien cae con un arma pesada o viene en voltereta todavía avanza: hay que verlo venir
## desde más lejos.
func _reach_of(strike: Strike) -> float:
	return (LEAP_REACH if strike.tech.plunge or strike.tech.flip else 0.0) + float(Catalog.WEAPON_REACH.get(strike.tech.get("weapon", &""), Catalog.STRIKE_REACH[strike.kind])) + float(strike.tech.lunge_speed) * float(strike.tech.lunge_time) * 0.5


## Tiene a alguien encarado y casi al alcance de sus golpes.
func _in_danger() -> bool:
	for other: CharacterBody3D in arena.rivals_of(body):
		if other.is_hidden_from(body):
			continue
		var gap := _flat(body.global_position - other.global_position)
		var reach: float = Catalog.Ogre.SLAM_REACH if other.is_ogre else Catalog.WEAPON_REACH.get(other._weapons.equipped, Catalog.KICK_REACH)
		if gap.length() < reach + WARY_MARGIN and _flat(-other.global_basis.z).normalized().dot(gap.normalized()) > 0.5:
			return true
	return false


## Sale del alcance con el paso en guardia, hacia atrás o en diagonal: de lado, un paso
## tan corto no libra el ancho del cuerpo. La esquiva larga la guarda para lo que el paso
## no resuelve: embestidas y patadas aéreas, que llegan más lejos, y las bajas, que
## pasan por debajo de la guardia.
func _evade(foe: CharacterBody3D) -> bool:
	var strike: Strike = foe._melee.strike
	var sides: Array[Vector2] = [Vector2.LEFT, Vector2.RIGHT]
	sides.shuffle()
	var back: Array[Vector2] = [Vector2(-1, 1), Vector2(1, 1), Vector2.DOWN]
	back.shuffle()
	var far_reaching: bool = strike.tech.aerial or float(strike.tech.lunge_speed) > 0.0
	if (far_reaching or strike.tech.low_attack) and body.stamina > body.max_stamina * LONG_DODGE:
		for way in (sides if far_reaching else back):
			if _dodge(way, false):
				return true
	for way in back + sides:
		if _dodge(way, true):
			return true
	return false


## Un toque de Espacio con dirección, como lo haría el jugador. Con `guarded` mantiene la
## guardia (o la mira): paso corto, a mitad de costo y cubierto.
func _dodge(direction: Vector2, guarded: bool) -> bool:
	var distance: float = body.defensive_step_distance if guarded else body.dodge_distance
	if body.stamina < body.action_cost(body.next_dodge_cost(guarded), &"dodge") or not body._can_dodge() or not _is_open(direction, distance):
		return false
	var covered: bool = body._melee.guard.held
	_set_guard(guarded)
	if guarded:
		_guard_left = maxf(_guard_left, 0.5)
		if not covered:
			# Cubrirse para dar el paso no regala un desvío: eso lo decide `parry`.
			body._melee.waive_parry()
	_dodge_move = direction
	_dodge_left = 0.05
	input.move = direction
	input.set_held(&"jump", true)
	return true


func _advance_dodge(delta: float) -> bool:
	if _dodge_left <= 0.0:
		return false
	_dodge_left -= delta
	input.move = _dodge_move
	if _dodge_left <= 0.0:
		input.set_held(&"jump", false)
	return true


func _set_guard(up: bool) -> void:
	# Con la guardia rota hay que volver a pulsar.
	if up and input.is_held(&"block-aim") and not body._melee.guard.held:
		input.set_held(&"block-aim", false)
	input.set_held(&"block-aim", up)


## Se acerca o se aleja hasta `wanted` y rodea al rival.
func _hold_distance(distance: float, wanted: float, strafe: float, delta: float) -> void:
	_strafe_left -= delta
	if _strafe_left <= 0.0:
		_strafe_left = randf_range(1.0, 2.6) / (0.5 + float(manner.strafing) / 10.0)
		_strafe = -_strafe if randf() < 0.6 else _strafe
	var move := Vector2(clampf(_strafe * strafe * float(manner.strafing) / 5.0, -1.0, 1.0), 0.0)
	if distance > wanted + HOLD_SLACK:
		# Quien acampa no sale a por nadie si puede dispararle desde ahí.
		move.y = 0.0 if _camps and is_gunner() else -1.0
	elif distance < wanted - 0.35:
		move.y = 1.0
	if move.x != 0.0 and not _is_open(Vector2(move.x, 0.0), 1.2):
		_strafe = -_strafe
		move.x = 0.0
	if move.y > 0.0 and not _is_open(Vector2.DOWN, 1.0):
		move.y = 0.0
	var apart: Vector3 = body.global_basis.inverse() * _separation()
	move += Vector2(apart.x, apart.z)
	input.move = move.limit_length(1.0)
	if manner.jumpy:
		_hop(delta)


## Saltarín: no deja de botar mientras pelea.
func _hop(delta: float) -> void:
	_hop_left -= delta
	if _hop_left > 0.0 or not body.is_on_floor() or body.is_ogre or body.stamina < body.max_stamina * TIRED:
		return
	_hop_left = randf_range(0.7, 2.0)
	input.tap(&"jump")


# =============================================================================
# TÉCNICAS: saltos, agarres, empujones y sigilo
# =============================================================================

## Olvida la técnica que tuviera a medias.
func _calm() -> void:
	_leaping = false
	_leap_time = -1.0
	_vault_time = -1.0
	_clinch = &""
	if input.is_held(&"crouch"):
		input.set_held(&"crouch", false)


## Con Acrobacias, un tropiezo se arregla rodando. Lo intenta una vez.
func _recover_step() -> void:
	if not body.is_stumbling or _stumbled:
		return
	_stumbled = true
	if body.abilities.can_perform(Abilities.Acrobatics.ROLL) and randf() < float(level.roll):
		input.tap(&"crouch")


## Se cubre con un escudo de acero o con el de energía.
func _shielded() -> bool:
	return body.has_shield() or body._melee.ethereal


## Con Empuje, chocar corriendo aparta al otro y no lo frena.
func _shoves_through() -> bool:
	return arena.free_for_all and body.abilities.rank(Abilities.SHOVE) > 0


## Encadena hacia el mismo lado: con un arma larga o a patadas, el segundo golpe da la vuelta.
func _chain(distance: float) -> bool:
	if _last_action == &"kick" and distance < Catalog.KICK_REACH:
		_begin_strike(&"kick", _flow)
	elif _last_action == &"attack" and Strikes.is_long(kind.weapon) and body._weapons.equipped == kind.weapon:
		_begin_strike(&"attack", _flow)
	else:
		return false
	return true


## Salta sobre su rival si está a la distancia del salto que le toca a su arma.
func _begin_leap(distance: float, gap: Vector3) -> bool:
	var reach := LEAP_KICK
	if Strikes.is_weapon(body._weapons.equipped):
		reach = LEAP_FLIP if Strikes.flips(body._weapons.equipped) else LEAP_PLUNGE
	if distance < reach.x:
		_leaping = false
		return false
	if distance > reach.y or _facing(gap) < 0.97 or not body.is_on_floor():
		return false
	_leaping = false
	_leap_time = 0.0
	_leap_released = false
	_set_guard(false)
	input.set_held(&"jump", true)
	return true


## Carga el salto, lo suelta hacia delante y golpea en el aire.
func _advance_leap(delta: float) -> bool:
	if _leap_time < 0.0:
		return false
	_leap_time += delta
	if not is_instance_valid(target) or _leap_time > LEAP_LIMIT or body._melee.stagger_left > 0.0:
		_end_leap()
		return false
	if not _leap_released:
		_face(target.global_position, delta)
		if _leap_time >= LEAP_CHARGE:
			input.move = Vector2.UP
			input.set_held(&"jump", false)
			_leap_released = true
		return true
	if body.is_on_floor() and body._melee.strike.phase in [Strike.Phase.WINDUP, Strike.Phase.ACTIVE]:
		# Ya cayó, pero el golpe sigue su arco: el turno es suyo hasta que acabe.
		return true
	input.move = Vector2.UP
	var action := &"attack" if Strikes.is_weapon(body._weapons.equipped) else &"kick"
	if body.is_on_floor():
		# Al volver al suelo, o si el salto no salió.
		if _leap_time > LEAP_CHARGE + 0.25:
			_end_leap()
			return false
	elif not input.is_held(action):
		input.set_held(action, true)
	return true


func _end_leap() -> void:
	_leap_time = -1.0
	for action in [&"jump", &"attack", &"kick"]:
		input.set_held(action, false)
	_rest_after_attack()


## Sube la guardia para agarrar (R) o empujar (F) desde ella. `chance`: lo que se anima.
func _begin_clinch(action: StringName, chance: float) -> bool:
	if _clinch_left > 0.0 or is_gunner() or body._melee.stagger_left > 0.0:
		return false
	_clinch_left = randf_range(CLINCH_REST.x, CLINCH_REST.y)
	# También cuenta como atacar: sin turno libre, no empuja.
	if randf() > chance or not arena.take_turn(self):
		return false
	_clinch = action
	_clinch_time = 0.0
	_clinch_sent = false
	_set_guard(true)
	return true


## El ogro alarga la mano hacia su rival.
func _begin_grab() -> bool:
	input.set_held(&"attack", false)
	input.tap(&"reload-grab")
	if not body._ogre_grab.busy:
		return false
	_grab_left = randf_range(GRAB_REST.x, GRAB_REST.y)
	_grab_power = randf_range(0.55, 1.0)
	return true


## Con alguien en la mano se encara con otro rival y se lo tira; sin nadie más, lo lanza al
## frente. Tarda lo suyo en girarse: es cuando se le puede quitar.
func _advance_grab(delta: float) -> bool:
	_grab_left -= delta
	var grab = body._ogre_grab
	if not grab.busy:
		return false
	if not grab.holding:
		if grab.victim == null and is_instance_valid(target):
			_face(target.global_position, delta)
		return true
	var mark: CharacterBody3D
	var nearest := GRAB_MARK
	for other: CharacterBody3D in arena.rivals_of(body):
		var distance := body.global_position.distance_to(other.global_position)
		if other != grab.victim and distance < nearest and other.vitality.is_conscious() and _sees_past(other):
			mark = other
			nearest = distance
	var error := 0.0
	if mark:
		error = _aim_at(_point_on(mark) + _aim_error * nearest, delta)
	else:
		_level_view(delta)
	# La fuerza se mide mientras termina de apuntar.
	if input.is_held(&"attack"):
		if grab.charge >= _grab_power and (error < 0.15 or grab.time > GRAB_PATIENCE):
			input.set_held(&"attack", false)
			_aim_error = _miss()
			_rest_after_attack()
	elif grab.time > 0.4 and (error < 0.7 or grab.time > GRAB_PATIENCE - 0.8):
		input.set_held(&"attack", true)
	return true


## El ogro se encoge para caer de un salto junto a quien tiene lejos o en alto, si hay techo
## de sobra y dónde pisar.
func _begin_vault(gap: Vector3, distance: float) -> bool:
	const Ogre := Catalog.Ogre
	if _vault_left > 0.0 or not can_see_target or distance < Ogre.LEAP_RANGE.x or distance > Ogre.LEAP_RANGE.y:
		return false
	if _facing(gap) < 0.95 or not body.is_on_floor() or not target.is_on_floor() or body._melee.is_busy \
			or body._melee.stagger_left > 0.0 or body.stamina < Ogre.LEAP_STAMINA * 2.5:
		return false
	var from := body.global_position
	var landing := target.global_position - gap.normalized() * VAULT_SHORT
	var top := from + Vector3.UP * VAULT_ROOM
	if absf(landing.y - from.y) > VAULT_RISE or not arena.is_walkable(landing) \
			or not arena.clear_view(from + Vector3.UP, top) or not arena.clear_view(top, landing + Vector3.UP * 2.0):
		# No es sitio: no lo vuelve a mirar en cada paso.
		_vault_left = 0.5
		return false
	_vault_left = randf_range(Ogre.LEAP_REST.x, Ogre.LEAP_REST.y)
	_vault_time = 0.0
	arena.end_turn(self)
	for action in [&"attack", &"sprint"]:
		input.set_held(action, false)
	input.set_held(&"jump", true)
	return true


## Carga a la vista de todos, salta y corrige en el aire hasta caer al lado.
func _advance_vault(delta: float) -> bool:
	_vault_left -= delta
	if _vault_time < 0.0:
		return false
	_vault_time += delta
	var landed: bool = not input.is_held(&"jump") and body.is_on_floor() and _vault_time > VAULT_CHARGE + 0.25
	if landed or not is_instance_valid(target) or _vault_time > VAULT_LIMIT or body._melee.stagger_left > 0.0:
		_vault_time = -1.0
		for action in [&"jump", &"sprint"]:
			input.set_held(action, false)
		return false
	_face(target.global_position, delta)
	if _vault_time >= VAULT_CHARGE:
		input.set_held(&"jump", false)
		if _flat(target.global_position - body.global_position).length() > VAULT_SHORT:
			input.set_held(&"sprint", true)
			input.move = Vector2.UP
	return true


## Lo tiene a la vista, mire hacia donde mire.
func _sees_past(other: CharacterBody3D) -> bool:
	return not other.is_hidden_from(body) and arena.clear_view(body.global_position + Vector3.UP * 1.6, _point_on(other))


func _advance_clinch(delta: float) -> bool:
	if _clinch == &"":
		return false
	_clinch_time += delta
	if _clinch_sent:
		# El turno es suyo hasta que termina.
		if (body._melee.is_busy or body._takedown.grabbing) and _clinch_time < CLINCH_FOLLOW:
			return true
		_clinch = &""
		_rest_after_attack()
		return false
	if not is_instance_valid(target) or _clinch_time > CLINCH_LIMIT:
		_clinch = &""
		arena.end_turn(self)
		return false
	# Si le viene un golpe antes de llegar, lo deja y se defiende.
	if _react():
		_clinch = &""
		arena.end_turn(self)
		return true
	_face(target.global_position, delta)
	# Las manos llegan a poco más de un metro: primero, el último paso.
	if _flat(target.global_position - body.global_position).length() > CLINCH:
		input.move = Vector2.UP
	elif body._melee.blocking:
		input.tap(_clinch)
		_clinch_sent = true
		_clinch_time = 0.0
	return true


## Su rival no lo mira: se acerca por detrás y, pegado a la espalda, lo agarra del cuello.
func _stalk(distance: float, delta: float) -> bool:
	_sneak_left -= delta
	if not (_sneaks or body.abilities.invisible) or _sneak_left <= 0.0 or is_gunner() or not can_see_target \
			or not _behind(target) or body._takedown.method().is_empty():
		input.set_held(&"crouch", false)
		return false
	_set_guard(false)
	if distance < body._takedown.REACH and _facing(target.global_position - body.global_position) > 0.8:
		input.set_held(&"crouch", false)
		input.tap(&"reload-grab")
		_sneak_left = 0.0
		return true
	# Invisible no hace falta agacharse.
	var low: bool = distance < SNEAK_FROM and not body.abilities.invisible
	input.set_held(&"crouch", low)
	if distance < DUEL_DISTANCE:
		_face(target.global_position, delta)
		input.move = Vector2.UP
	else:
		_go_to(target.global_position, not low and distance > SNEAK_FROM + 1.0, delta)
	return true


## Acaba de hacerse invisible: va a por la espalda de su rival.
func vanish() -> void:
	_sneak_left = SNEAK_TIME


func _behind(other: CharacterBody3D) -> bool:
	var away := _flat(body.global_position - other.global_position).normalized()
	return Guard.is_behind(_flat(-other.global_basis.z).normalized(), away)


## Le apuntan con un arma de fuego y tiene con qué parar las balas.
func _under_fire(distance: float) -> bool:
	if not can_see_target or not Guns.is_gun(target._weapons.equipped) or distance > SIGHT:
		return false
	var toward := _flat(body.global_position - target.global_position).normalized()
	if _flat(-target.global_basis.z).normalized().dot(toward) < 0.9:
		return false
	var reflex: bool = body.abilities.rank(Abilities.SUPER_REFLEX) > 0 and body.concentration > 20.0 \
		and not Strikes.is_long(body._weapons.equipped)
	return reflex or (_shielded() and body.stamina > body.max_stamina * RESERVE)


func _face(place: Vector3, delta: float) -> void:
	var gap := place - body.global_position
	_turn_to(atan2(-gap.x, -gap.z), delta)


# =============================================================================
# TIRADOR
# =============================================================================

func _shoot_it_out(gap: Vector3, distance: float, delta: float) -> void:
	var gun = body._weapons
	var strike: Strike = body._melee.strike
	if strike.is_busy() or _strike_action != &"":
		_turn_to(atan2(-gap.x, -gap.z), delta)
		return
	if not can_see_target:
		input.set_held(&"block-aim", false)
		_aim_time = 0.0
		_level_view(delta)
		_go_to(_last_seen, distance > 9.0, delta)
		return
	input.set_held(&"sprint", false)
	if distance < 1.5 and _pause_left <= 0.0 and body._melee.stagger_left <= 0.0 and not target.is_knocked_down and arena.take_turn(self):
		# Demasiado cerca: una patada para ganar distancia.
		input.set_held(&"block-aim", false)
		_begin_strike(&"kick", Vector2.ZERO)
		_turn_to(atan2(-gap.x, -gap.z), delta)
		return
	if _react():
		return
	if gun.equipped in gun.GUNS and gun.ammo[gun.equipped] == 0 and gun.reload_left <= 0.0:
		input.tap(&"reload-grab")
	var reloading: bool = gun.reload_left > 0.0
	# Recargar corta la mira: hay que volver a pulsarla.
	if input.is_held(&"block-aim") and not gun._aim_held and not reloading:
		input.set_held(&"block-aim", false)
	input.set_held(&"block-aim", not reloading and distance > 1.8)
	# La puntería persigue al rival con retraso: moverse ayuda a que falle.
	_aim_point = _aim_point.lerp(_point_on(target), 1.0 - exp(-5.0 * delta))
	var error := _aim_at(_aim_point + _aim_error * distance, delta)
	_aim_time = _aim_time + delta if gun.pose.aim > 0.8 else 0.0
	if _aim_time > float(level.aim) and _shot_left <= 0.0 and error < 0.03 and not reloading:
		if arena.clear_shot(body, target, _point_on(target)):
			input.tap(&"attack")
			_shot_left = randf_range(level.shots[0], level.shots[1])
			_aim_error = _miss()
		else:
			_strafe_left = minf(_strafe_left, 0.2)
			_shot_left = 0.3
	_hold_distance(distance, clampf(distance, 6.0, 13.0), 0.7 if not reloading else 1.0, delta)


## Desvío del próximo disparo, en metros por cada metro de distancia.
func _miss() -> Vector3:
	return Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1)).limit_length(1.0) * float(level.spread)


## Lleva la cámara del bot hacia un punto. Devuelve el ángulo que falta.
func _aim_at(point: Vector3, delta: float) -> float:
	var camera: Camera3D = body.player_camera
	var toward := camera.global_position.direction_to(point)
	var view := -camera.global_basis.z.normalized()
	var yaw := wrapf(atan2(-toward.x, -toward.z) - atan2(-view.x, -view.z), -PI, PI)
	var follow := 1.0 - exp(-12.0 * delta)
	var top: float = minf(TURN_SPEED, body.turn_limit()) * delta
	_turn(clampf(yaw * follow, -top, top))
	var pitch := asin(clampf(toward.y, -1.0, 1.0)) - asin(clampf(view.y, -1.0, 1.0))
	body.camera_mount.rotation.x = clampf(body.camera_mount.rotation.x + pitch * follow, -1.0, 1.0)
	return view.angle_to(toward)


func _level_view(delta: float) -> void:
	body.camera_mount.rotation.x = move_toward(body.camera_mount.rotation.x, 0.0, 2.0 * delta)


# =============================================================================
# DESPLAZAMIENTO
# =============================================================================

## Sigue la malla de navegación hasta `goal`. Verdadero al llegar.
func _go_to(goal: Vector3, run: bool, delta: float) -> bool:
	_repath_left -= delta
	if _path.is_empty() or (_repath_left <= 0.0 and _path_goal.distance_to(goal) > 0.8):
		_path = arena.find_path(body.global_position, goal)
		_path_goal = goal
		_path_index = 1
		_repath_left = REPATH_TIME
	if _path.is_empty():
		return false
	var here := body.global_position
	while _path_index < _path.size() - 1 and _flat(_path[_path_index] - here).length() < 0.55:
		_path_index += 1
	var next := _path[mini(_path_index, _path.size() - 1)]
	var toward := _flat(next - here)
	if _path_index >= _path.size() - 1 and toward.length() < 0.7:
		input.set_held(&"sprint", false)
		return true
	var direction := (toward.normalized() + _separation()).normalized()
	_turn_to(atan2(-direction.x, -direction.z), delta)
	var local := body.global_basis.orthonormalized().inverse() * direction
	input.move = Vector2(local.x, local.z).limit_length(1.0)
	# Correr solo de frente y sin nadie delante: un choque a la carrera tira a los dos.
	input.set_held(&"sprint", run and local.z < -0.85 and (_shoves_through() or not arena.someone_ahead(body, direction)))
	_watch_progress(delta)
	return false


## Si lleva un rato sin avanzar, recalcula la ruta, se aparta y acaba saltando.
func _watch_progress(delta: float) -> void:
	if _sidestep_left > 0.0:
		_sidestep_left -= delta
		input.move = Vector2(_strafe, 0.3)
	_stuck_left -= delta
	if _stuck_left > 0.0:
		return
	_stuck_left = STUCK_TIME
	var moved := body.global_position.distance_to(_stuck_from)
	_stuck_from = body.global_position
	if moved > 0.35:
		_stuck_count = 0
		return
	_stuck_count += 1
	_path.clear()
	if _stuck_count >= 2:
		_strafe = -_strafe
		_sidestep_left = 0.45
	if _stuck_count >= 4:
		input.tap(&"use")


## Empuje para no amontonarse con los demás.
func _separation() -> Vector3:
	var push := Vector3.ZERO
	for other: CharacterBody3D in arena.fighters:
		if other == body or other == target:
			continue
		var away := _flat(body.global_position - other.global_position)
		var distance := away.length()
		if distance > 0.05 and distance < 1.7:
			push += away / distance * (1.7 - distance)
	return push.limit_length(0.9)


## ¿Se puede ir en esa dirección local sin salirse de la malla?
func _is_open(direction: Vector2, distance: float) -> bool:
	var offset := body.global_basis.orthonormalized() * Vector3(direction.x, 0.0, direction.y).normalized() * distance
	return arena.is_walkable(body.global_position + offset)


func _turn_to(yaw: float, delta: float, speed := TURN_SPEED) -> void:
	speed = minf(speed, body.turn_limit())
	_turn(clampf(wrapf(yaw - body.rotation.y, -PI, PI), -speed * delta, speed * delta))


## Igual que el ratón del jugador: gira el cuerpo y avisa a los pasos de giro.
func _turn(yaw: float) -> void:
	if absf(yaw) < 0.0001:
		return
	body.rotate_y(yaw)
	body._turn_in_place.add_yaw(yaw)


func _forward() -> Vector3:
	return _flat(-body.global_basis.z).normalized()


func _facing(gap: Vector3) -> float:
	return _forward().dot(gap.normalized())


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
