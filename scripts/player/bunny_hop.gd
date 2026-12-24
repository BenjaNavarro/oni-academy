extends RefCounted
## Ventanas, cadena, bonus y fase del bunny hop. Configuración de solo lectura por paso.

class Settings extends RefCounted:
	var speed_base: float
	var speed_run: float
	var jump_base_force: float
	var bhop_window_perfect: float
	var bhop_window_good: float
	var bhop_momentum_decay: float
	var bhop_speed_increment: float
	var bhop_max_speed: float
	var bhop_perfect_timing_multiplier: float
	var bhop_forward_threshold_full: float
	var bhop_forward_threshold_partial: float
	var bhop_partial_boost_factor: float
	var bhop_min_chain_for_boost: int
	var bhop_backward_threshold: float
	var bhop_penalty_decay_multiplier: float
	var bhop_partial_target_factor: float
	var bhop_partial_decay_multiplier: float

class Launch extends RefCounted:
	var velocity := Vector3.ZERO
	var flip_takeoff := Vector2.ZERO
	var running_step := false
	var feedback := false

var bhop_speed_bonus: float = 0.0
var bhop_chain_count: int = 0
var time_since_landed: float = 0.0
var was_in_air: bool = false
var bhop_window_active: bool = false
var last_bhop_time: float = 0.0
var _bhop_landing_queued: bool = false
var _bhop_queued_timing: String = "good"
var _jedi_bound_started: bool = false
var _jedi_bound_start_phase: float = 0.0
var _jedi_bound_elapsed: float = 0.0
var _jedi_bound_air_duration: float = 0.35
## Al tocar el suelo, la zancada sigue al mismo ritmo hasta que el pie de apoyo
## termina de empujar. Es la parte del ciclo de jedi_sprint con ese pie plantado.
const STANCE_PHASE := 0.12
## Fase recorrida en el apoyo actual, y la que ya traía el salto al despegar.
var _jedi_contact_phase := 0.0
var _jedi_launch_phase := 0.0
## El impulso del despegue entra en este tiempo (s), sin escalón de velocidad.
const BOOST_TIME := 0.1
var _boost := Vector3.ZERO
var _boost_left := 0.0
var _boost_speed := 0.0

func detect_landing(delta: float, grounded: bool, allow_window: bool, sprint_pending: bool, settings: Settings) -> bool:
	# Detectar transición AIRE → SUELO
	var is_in_air = not grounded
	var landed := was_in_air and not is_in_air

	if was_in_air and not is_in_air:
		# Aterrizar de una esquiva no cuenta como salto para el bunny hop.
		time_since_landed = 0.0
		bhop_window_active = allow_window
	elif is_in_air:
		bhop_window_active = false

	if grounded:
		time_since_landed += delta

		# La ventana se cierra después del timing "good"
		if time_since_landed > settings.bhop_window_good:
			bhop_window_active = false

			# Si estamos en el suelo y no hacemos bhop, perdemos momentum
			if bhop_speed_bonus > 0 and not sprint_pending:
				bhop_speed_bonus = move_toward(bhop_speed_bonus, 0.0, settings.bhop_momentum_decay * delta)
				if bhop_speed_bonus < 0.5:
					bhop_speed_bonus = 0.0
					bhop_chain_count = 0

	was_in_air = is_in_air
	return landed

func timing(grounded: bool, settings: Settings) -> String:
	if not grounded or not bhop_window_active:
		return "miss"
	if time_since_landed <= settings.bhop_window_perfect:
		return "perfect"
	if time_since_landed <= settings.bhop_window_good:
		return "good"
	return "miss"

func queue_landing(time_to_land: float, prelanding_window: float) -> void:
	_bhop_landing_queued = true
	_bhop_queued_timing = "perfect" if time_to_land <= prelanding_window * 0.5 else "good"

func launch(jump_timing: String, move: Vector2, sprinting: bool, basis: Basis, gravity: Vector3, settings: Settings, incoming_velocity: Vector3) -> Launch:
	var result := Launch.new()
	var velocity := Vector3.ZERO
	bhop_window_active = false
	_bhop_landing_queued = false

	# La cadena SIEMPRE sube si el timing fue bueno
	bhop_chain_count += 1

	# --- BONUS DE VELOCIDAD: solo hacia adelante ---
	var input_dir := move
	var forward_amount = -input_dir.y

	var boost = settings.bhop_speed_increment
	if jump_timing == "perfect":
		boost *= settings.bhop_perfect_timing_multiplier

	var bonus_to_add = 0.0
	var had_bonus_before = bhop_speed_bonus > 0  # Guardamos si teníamos bonus antes

	if forward_amount > settings.bhop_forward_threshold_full:
		bonus_to_add = boost
	elif forward_amount > settings.bhop_forward_threshold_partial:
		bonus_to_add = boost * settings.bhop_partial_boost_factor
	else:
		# Lateral o atrás: resetear bonus
		bonus_to_add = 0.0
		bhop_speed_bonus = 0.0

	var base_bhop_speed = settings.speed_run if sprinting else settings.speed_base
	if bonus_to_add > 0:
		bhop_speed_bonus = min(bhop_speed_bonus + bonus_to_add, max(0.0, settings.bhop_max_speed - base_bhop_speed))

	# --- DIRECCIÓN DEL SALTO ---
	var move_dir = (basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	if move_dir == Vector3.ZERO:
		move_dir = -basis.z

	var target_speed = base_bhop_speed
	if forward_amount > settings.bhop_forward_threshold_partial:
		target_speed += bhop_speed_bonus
	target_speed = min(target_speed, settings.bhop_max_speed)

	var horizontal := Vector3(incoming_velocity.x, 0.0, incoming_velocity.z)
	if horizontal.length() > 0.1:
		# El despegue conserva el rumbo heredado. Solo refuerza el impulso
		# alineado con el input; girar se resuelve mediante tracción/control aéreo.
		var alignment := maxf(horizontal.normalized().dot(move_dir), 0.0)
		var momentum_boost := maxf(target_speed - horizontal.length(), 0.0) * alignment
		horizontal = horizontal.normalized() * minf(horizontal.length() + momentum_boost, settings.bhop_max_speed)
	else:
		horizontal = move_dir * target_speed
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	velocity.y = settings.jump_base_force * 0.85
	var sprint_jump: bool = sprinting and input_dir.length() > 0.3 and target_speed > settings.speed_base * 1.3
	result.flip_takeoff = input_dir if sprint_jump else Vector2.ZERO
	result.running_step = sprint_jump and forward_amount > settings.bhop_forward_threshold_partial and bhop_chain_count < settings.bhop_min_chain_for_boost
	_jedi_bound_started = true
	_jedi_bound_start_phase = 0.0 if bhop_chain_count % 2 == 0 else 0.5
	_jedi_bound_elapsed = 0.0
	_jedi_launch_phase = _jedi_contact_phase
	_jedi_contact_phase = 0.0
	_jedi_bound_air_duration = maxf(0.15, 2.0 * velocity.y / maxf(-gravity.y, 0.01))

	# --- FEEDBACK: solo si hay bonus real ---
	# Si acumulamos bonus nuevo O ya teníamos bonus y seguimos yendo adelante/diagonal
	if bonus_to_add > 0 or (had_bonus_before and forward_amount > settings.bhop_forward_threshold_partial):
		result.feedback = true

	result.velocity = velocity
	return result

func advance_bound(delta: float, grounded: bool) -> void:
	if not _jedi_bound_started:
		_jedi_contact_phase = 0.0
	elif grounded:
		_jedi_contact_phase = minf(_jedi_contact_phase + 0.5 * delta / _jedi_bound_air_duration, STANCE_PHASE)
	else:
		_jedi_bound_elapsed += delta

## Repartir el impulso horizontal del despegue. El salto vertical es inmediato.
func begin_boost(launched: Vector3, incoming: Vector3) -> Vector3:
	_boost = Vector3(launched.x - incoming.x, 0.0, launched.z - incoming.z)
	_boost_left = BOOST_TIME
	_boost_speed = Vector2(launched.x, launched.z).length()
	return Vector3(incoming.x, launched.y, incoming.z)

func apply_boost(velocity: Vector3, delta: float) -> Vector3:
	# Las maniobras que cortan el salto apagan `_jedi_bound_started`.
	if _boost_left <= 0.0 or not _jedi_bound_started:
		_boost_left = 0.0
		return velocity
	var step := minf(delta, _boost_left)
	_boost_left -= step
	var horizontal := Vector2(velocity.x, velocity.z)
	var limit := maxf(horizontal.length(), _boost_speed)
	horizontal = (horizontal + Vector2(_boost.x, _boost.z) * (step / BOOST_TIME)).limit_length(limit)
	return Vector3(horizontal.x, velocity.y, horizontal.y)

func decay_direction(forward_amount: float, delta: float, settings: Settings) -> void:
	# --- PENALIZACIÓN DE BONUS BHOP ---
	if bhop_speed_bonus > 0:
		if forward_amount < settings.bhop_backward_threshold:
			bhop_speed_bonus = move_toward(bhop_speed_bonus, 0.0, settings.bhop_momentum_decay * delta * settings.bhop_penalty_decay_multiplier)
			if bhop_speed_bonus < 0.5:
				bhop_speed_bonus = 0.0
		elif forward_amount < settings.bhop_forward_threshold_partial:
			bhop_speed_bonus = move_toward(bhop_speed_bonus, 0.0, settings.bhop_momentum_decay * delta * settings.bhop_penalty_decay_multiplier)
			if bhop_speed_bonus < 0.5:
				bhop_speed_bonus = 0.0
		elif forward_amount < settings.bhop_forward_threshold_full:
			var target_bonus = bhop_speed_bonus * settings.bhop_partial_target_factor
			bhop_speed_bonus = move_toward(bhop_speed_bonus, target_bonus, settings.bhop_momentum_decay * delta * settings.bhop_partial_decay_multiplier)

func air_velocity(velocity: Vector3, direction: Vector3, forward_amount: float, sprinting: bool, delta: float, settings: Settings, air_response: float) -> Vector3:
	var base_bhop_speed = settings.speed_run if sprinting else settings.speed_base
	var target_speed = base_bhop_speed
	if forward_amount > settings.bhop_forward_threshold_partial:
		target_speed += bhop_speed_bonus
	target_speed = min(target_speed, settings.bhop_max_speed)

	var horizontal := Vector2(velocity.x, velocity.z)
	if direction != Vector3.ZERO:
		var target: Vector2 = Vector2(direction.x, direction.z) * target_speed
		horizontal = horizontal.lerp(target, 1.0 - exp(-air_response * delta))
	else:
		horizontal = horizontal.move_toward(Vector2.ZERO, settings.bhop_momentum_decay * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	return velocity

