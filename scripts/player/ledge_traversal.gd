extends RefCounted
## Agarre, colgado, subida y salida. Player llama update en su orden de física.
const TraversalQueries = preload("res://scripts/player/traversal_queries.gd")
const LEDGE_CLEARANCE = TraversalQueries.LEDGE_CLEARANCE
const LOW_LEDGE_CLIMB_DURATION := 0.43
const MIN_BOX_HEIGHT := 0.30
const MAX_BOX_HEIGHT := 1.45
const LEDGE_HANG_DEPTH := 1.88
## Distancia local de un ciclo completo de las dos manos, compartida con el generador.
const SHIMMY_STRIDE := 0.40
const SHIMMY_HAND_CLEARANCE := 0.41
## Ciclos por segundo con signo. Cero cuando se detiene o pierde el agarre.
var shimmy_rate := 0.0
var shimmy_phase := 0.0
## Multiplica lo que dura subir: con equipo encima se trepa más despacio.
var time_scale := 1.0
var _body: CharacterBody3D
var collision_shape: CollisionShape3D
var animation_player: AnimationPlayer
var _queries: TraversalQueries
var _reset_air: Callable
var _finished: Callable
var is_ledge_hanging: bool = false
var _ledge_use_requested: bool = false
var _ledge_reach_remaining: float = 0.0
var _ledge_drop_requested: bool = false
var _ledge_wall: Node3D
var _ledge_edge: Vector3
var _ledge_normal: Vector3
## Normal de la cara de arriba: en una rampa, el borde también está inclinado.
var _ledge_slope := Vector3.UP
var grab_remaining := 0.0
var is_ledge_climbing: bool = false
var _ledge_climb_elapsed: float = 0.0
var _ledge_climb_duration: float = 1.1
var _ledge_climb_from: Vector3
var _ledge_climb_to: Vector3
var vault_clip := ""
var vaulting: bool:
	get:
		return not vault_clip.is_empty()
var vault_offset := Vector3.ZERO
var camera_drop := 0.0
## Lo que se ha aupado sobre la altura de colgado (ver ledge_gun.gd).
var lift := 0.0
var _exit_speed := 0.0
var _land_on_top := false

# El origen está en el labio delantero y +Z apunta al otro lado. Cambian la
# flexión de las piernas y el alcance de los brazos según la altura inicial.
const VAULT_START := {
	"vault_box_step": Vector3(0.0, -0.35, -0.62),
	"vault_box_hurdle": Vector3(0.0, -0.60, -0.62),
	"vault_box_mid": Vector3(0.0, -0.85, -0.62),
	"vault_box_low": Vector3(0.0, -1.10, -0.62),
	"vault_box_fence": Vector3(0.0, -1.34, -0.62),
	"vault_hurdle": Vector3(0.0, -0.72, -0.62),
	"vault_low": Vector3(0.0, -1.05, -0.62),
	"vault_fence": Vector3(0.0, -1.34, -0.62),
	"vault_hang": Vector3(0.0, -LEDGE_HANG_DEPTH, -0.545),
}
const VAULT_END := Vector3(0.0, LEDGE_CLEARANCE, 0.78)

# El rig planta las suelas en la cara superior. Solo el cilindro conserva el margen físico.
const BOX_END := Vector3(0.0, 0.0, 0.545)

static func vault_root(start: Vector3, finish: Vector3, p: float, hanging: bool, on_top := false) -> Vector3:
	# El cilindro avanza solo cuando su base ha librado el obstáculo.
	var lift := 0.50 if hanging else 0.38
	var up := Vector3(start.x, finish.y, start.z)
	var t := clampf((p - lift) / (1.0 - lift), 0.0, 1.0)
	# Sobre una caja se frena para plantar los pies. Al cruzar se conserva el impulso.
	var advance := smoothstep(0.0, 1.0, t) if on_top else t * t * (2.0 - t)
	return start.lerp(up, smoothstep(0.0, lift, p)) + (finish - up) * advance


func setup(body: CharacterBody3D, shape: CollisionShape3D, animations: AnimationPlayer, queries: TraversalQueries, reset_air: Callable, finished: Callable) -> void:
	_body = body
	collision_shape = shape
	animation_player = animations
	_queries = queries
	_reset_air = reset_air
	_finished = finished

func update(delta: float, can_attempt: bool, reach: float, lateral_speed: float, cross_over := false) -> bool:
	_ledge_reach_remaining = maxf(_ledge_reach_remaining - delta, 0.0)
	var use_requested := _ledge_use_requested
	_ledge_use_requested = false
	if is_ledge_climbing:
		_update_ledge_climb(delta)
		return true
	if not is_ledge_hanging:
		if not use_requested or not can_attempt:
			return false
		if _body.is_on_floor():
			return _try_low_vault(reach)
		if _try_grab_ledge(reach, cross_over):
			_ledge_reach_remaining = 0.0
			return true
		if _ledge_reach_remaining <= 0.0 and animation_player and animation_player.has_animation("runtime/ledge_reach"):
			_ledge_reach_remaining = animation_player.get_animation("runtime/ledge_reach").length
		return false
	grab_remaining = maxf(grab_remaining - delta, 0.0)

	if _ledge_drop_requested or not is_instance_valid(_ledge_wall):
		_ledge_drop_requested = false
		_ledge_wall = null
		is_ledge_hanging = false
		grab_remaining = 0.0
		shimmy_rate = 0.0
		return false

	if use_requested:
		_try_climb_ledge(cross_over)
	if not is_ledge_climbing and grab_remaining <= 0.0:
		_update_shimmy(delta, lateral_speed)
	return true

func _update_shimmy(delta: float, lateral_speed: float) -> void:
	var previous_rate := shimmy_rate
	shimmy_rate = 0.0
	if is_zero_approx(lateral_speed):
		return
	var scale_x := _body.global_basis.x.length()
	var direction := Vector3.UP.cross(_ledge_normal) * signf(lateral_speed)
	direction = (direction + Vector3.UP * TraversalQueries.rise(_ledge_slope, direction)).normalized()
	var motion := direction * absf(lateral_speed) * delta
	var edge := _ledge_edge + motion
	# La mano que avanza necesita apoyo incluso cuando el centro todavía tiene pared.
	var hand := edge + direction * SHIMMY_HAND_CLEARANCE * scale_x
	if not _queries.ledge_support(hand, _ledge_normal):
		return
	var wall := _queries.ledge_support(edge, _ledge_normal)
	if not wall or _body.test_move(_body.global_transform, motion):
		return
	_body.global_position += motion
	_ledge_edge = edge
	_ledge_wall = wall
	shimmy_rate = lateral_speed / (SHIMMY_STRIDE * scale_x)
	if signf(previous_rate) != signf(shimmy_rate):
		shimmy_phase = 0.0
	shimmy_phase = fposmod(shimmy_phase + absf(shimmy_rate) * delta, 1.0)

func _try_low_vault(reach: float) -> bool:
	var s := _body.global_basis.x.length()
	var radius: float = collision_shape.shape.radius * s
	var ledge := _queries.find_ledge(radius, MIN_BOX_HEIGHT * s, MAX_BOX_HEIGHT * s, reach)
	if ledge.is_empty():
		return false
	var width := _queries.top_width(ledge.edge, ledge.normal, ledge.wall)
	if width > TraversalQueries.LOW_VAULT_WIDTH:
		return _try_box(ledge, width, radius)
	if ledge.edge.y - _body.global_position.y < 0.50 * s:
		return false
	return _try_vault(ledge.edge, ledge.normal, ledge.wall, width, radius)

func _try_box(ledge: Dictionary, width: float, radius: float) -> bool:
	var landing := _queries.landing_position(ledge.edge, ledge.normal, radius, width, ledge.slope)
	if not _queries.has_box_support(landing, ledge.normal, ledge.wall, ledge.slope):
		return false
	return _start_vault(ledge.edge, ledge.normal, ledge.wall, landing, true)

func _try_grab_ledge(reach: float, cross_over: bool) -> bool:
	var shape := collision_shape.shape as CylinderShape3D
	var height := shape.height * _body.global_basis.y.length()
	var radius := shape.radius * _body.global_basis.x.length()
	var ledge := _queries.find_ledge(radius, height * 0.55, height * 1.125, reach)
	if not ledge.is_empty() and _try_hang_from_ledge(ledge, radius):
		return true

	# Los escalones bajos necesitan un sondeo cerca de los pies y una subida directa.
	var low_max_height := height * 0.90
	if ledge.is_empty():
		ledge = _queries.find_ledge(radius, maxf(LEDGE_CLEARANCE * 1.5, height * 0.04), low_max_height, reach)
	if ledge.is_empty():
		return false
	var edge: Vector3 = ledge.edge
	if edge.y - _body.global_position.y > low_max_height:
		return false
	var wall: Node3D = ledge.wall
	var normal: Vector3 = ledge.normal
	var width := _queries.top_width(edge, normal, wall)
	var rise := (edge.y - _body.global_position.y) / _body.global_basis.y.length()
	if width > TraversalQueries.MAX_BEAM and rise >= MIN_BOX_HEIGHT and rise <= MAX_BOX_HEIGHT:
		return _try_box(ledge, width, radius)
	if width < TraversalQueries.MIN_BEAM or (cross_over and is_finite(width)):
		return _try_vault(edge, normal, wall, width, radius)
	var landing := _queries.landing_position(edge, normal, radius, width, ledge.slope)
	if not _queries.has_clearance(landing, wall, ledge.slope):
		return false

	_ledge_wall = wall
	_body.global_rotation.y = atan2(normal.x, normal.z)
	_reset_air.call()
	_start_ledge_climb(landing, LOW_LEDGE_CLIMB_DURATION)
	return true

func _try_hang_from_ledge(ledge: Dictionary, radius: float) -> bool:
	var edge: Vector3 = ledge.edge
	var normal: Vector3 = ledge.normal
	var hang_position := edge + normal * (radius + LEDGE_CLEARANCE)
	hang_position.y = edge.y - LEDGE_HANG_DEPTH * _body.global_basis.y.length()
	if _body.test_move(_body.global_transform, hang_position - _body.global_position):
		return false

	_body.global_position = hang_position
	_body.global_rotation.y = atan2(normal.x, normal.z)
	_ledge_wall = ledge.wall
	_ledge_edge = edge
	_ledge_normal = normal
	_ledge_slope = ledge.slope
	is_ledge_hanging = true
	lift = 0.0
	grab_remaining = 0.0
	if animation_player and animation_player.has_animation("runtime/ledge_grab"):
		grab_remaining = animation_player.get_animation("runtime/ledge_grab").length
	_reset_air.call()
	return true

## Sube o baja el cuerpo colgado hacia `target` metros sobre la altura de agarre.
func set_lift(target: float, step: float) -> void:
	var next := move_toward(lift, target, step)
	var motion := Vector3.UP * (next - lift)
	if motion.is_zero_approx() or _body.test_move(_body.global_transform, motion):
		return
	_body.global_position += motion
	lift = next

func _try_vault(edge: Vector3, normal: Vector3, wall: Node3D, width: float, radius: float) -> bool:
	var exit: Variant = _queries.vault_exit(edge, normal, width, radius)
	if exit == null:
		return false
	return _start_vault(edge, normal, wall, exit, false)

func _start_vault(edge: Vector3, normal: Vector3, wall: Node3D, target: Vector3, on_top: bool) -> bool:
	var height := (edge.y - _body.global_position.y) / _body.global_basis.y.length()
	var variant := "low"
	if is_ledge_hanging:
		variant = "hang"
	elif on_top:
		if height < 0.475:
			variant = "step"
		elif height < 0.725:
			variant = "hurdle"
		elif height < 0.975:
			variant = "mid"
		elif height > 1.22:
			variant = "fence"
	elif height < 0.88:
		variant = "hurdle"
	elif height > 1.20:
		variant = "fence"
	var clip := ("vault_box_" if on_top else "vault_") + variant
	if not animation_player or not animation_player.has_animation("runtime/" + clip):
		return false
	_ledge_edge = edge
	_ledge_normal = normal
	_ledge_wall = wall
	_exit_speed = clampf(-normal.dot(_body.velocity), 1.45, 3.2)
	_body.global_rotation.y = atan2(normal.x, normal.z)
	_reset_air.call()
	_land_on_top = on_top
	_start_ledge_climb(target, animation_player.get_animation("runtime/" + clip).length)
	vault_clip = clip
	return true

func _try_climb_ledge(cross_over: bool) -> void:
	var radius: float = collision_shape.shape.radius * _body.global_basis.x.length()
	var width := _queries.top_width(_ledge_edge, _ledge_normal, _ledge_wall)
	if width < TraversalQueries.MIN_BEAM or (cross_over and is_finite(width)):
		_try_vault(_ledge_edge, _ledge_normal, _ledge_wall, width, radius)
		return
	var landing := _queries.landing_position(_ledge_edge, _ledge_normal, radius, width, _ledge_slope)
	if not _queries.has_clearance(landing, _ledge_wall, _ledge_slope):
		return

	if animation_player and animation_player.has_animation("runtime/ledge_climb"):
		_start_ledge_climb(landing, animation_player.get_animation("runtime/ledge_climb").length)
	else:
		_finish_ledge_climb(landing)

func _start_ledge_climb(landing: Vector3, duration: float) -> void:
	_ledge_drop_requested = false
	grab_remaining = 0.0
	shimmy_rate = 0.0
	# Las animaciones de subida parten de colgado con el brazo estirado.
	if is_ledge_hanging:
		_body.global_position.y -= lift
	lift = 0.0
	_ledge_climb_from = _body.global_position
	_ledge_climb_to = landing
	_ledge_climb_elapsed = 0.0
	_ledge_climb_duration = duration * time_scale
	is_ledge_climbing = true

func _update_ledge_climb(delta: float) -> void:
	_ledge_climb_elapsed += delta
	var p := clampf(_ledge_climb_elapsed / maxf(_ledge_climb_duration, 0.01), 0.0, 1.0)
	if vaulting:
		_update_vault(p)
		return
	var travel := _ledge_climb_to - _ledge_climb_from
	var horizontal := Vector3(travel.x, 0.0, travel.z)
	if is_ledge_hanging:
		# Estas curvas coinciden con ledge_climb_body() en el generador de la animación.
		_body.global_position = _ledge_climb_from + horizontal * smoothstep(0.45, 1.0, p) + Vector3.UP * travel.y * smoothstep(0.0, 0.8, p)
	else:
		# Pasa hacia delante cuando los pies ya están por encima del escalón.
		var next_position := _ledge_climb_from + Vector3.UP * travel.y * smoothstep(0.0, 0.55, p) + horizontal * smoothstep(0.55, 1.0, p)
		if not is_instance_valid(_ledge_wall) or _body.move_and_collide(next_position - _body.global_position):
			_ledge_wall = null
			is_ledge_climbing = false
			return

	if p >= 1.0:
		_finish_ledge_climb(_ledge_climb_to)

func _update_vault(p: float) -> void:
	var next := vault_root(_ledge_climb_from, _ledge_climb_to, p, is_ledge_hanging, _land_on_top)
	var blocked := not is_instance_valid(_ledge_wall) or _body.move_and_collide(next - _body.global_position) != null
	if not blocked and p < 1.0:
		# La cámara acompaña al torso mientras el cilindro ya ha subido.
		var rise := _ledge_climb_to.y - _ledge_climb_from.y
		var actual := _body.global_position.y - _ledge_climb_from.y
		camera_drop = minf(0.0, rise * smoothstep(0.10, 0.96, p) - actual) / _body.global_basis.y.length()
		# Corregir la separación real para que la mano coincida con el borde.
		var origin: Vector3 = VAULT_START[vault_clip]
		var ref := vault_root(origin, BOX_END if _land_on_top else VAULT_END, p, is_ledge_hanging, _land_on_top)
		var local := _body.to_local(_ledge_edge) + Vector3(ref.x, ref.y, -ref.z)
		vault_offset = local * smoothstep(0.0, 0.30, p) * (1.0 - smoothstep(0.70, 1.0, p))
		# En la preparación, los pies permanecen a la altura real del suelo.
		if not is_ledge_hanging:
			var initial_height := (_ledge_edge.y - _ledge_climb_from.y) / _body.global_basis.y.length()
			var lift_end := 0.35 if _land_on_top else 0.42
			vault_offset.y = local.y - (initial_height + origin.y) * (1.0 - smoothstep(0.21, lift_end, p))
		return
	vault_offset = Vector3.ZERO
	camera_drop = 0.0
	vault_clip = ""
	if _land_on_top:
		_land_on_top = false
		if not blocked:
			# El desplazamiento por tramos conserva el contacto anterior de is_on_floor.
			# Actualizarlo antes de ajustar al suelo para evitar una caída ficticia.
			_body.velocity = Vector3.ZERO
			_body.move_and_slide()
			_finish_ledge_climb(_body.global_position)
			return
	_ledge_wall = null
	is_ledge_hanging = false
	is_ledge_climbing = false
	# move_and_collide no actualiza is_on_floor. Soltar en el aire para que gravedad,
	# impacto y rodada de aterrizaje sigan el flujo normal.
	_body.velocity = Vector3.ZERO
	_body.move_and_slide()
	if not blocked:
		_body.velocity = -_ledge_normal * _exit_speed

func _finish_ledge_climb(landing: Vector3) -> void:
	_body.global_position = landing
	_body.velocity = Vector3.ZERO
	_ledge_wall = null
	is_ledge_hanging = false
	is_ledge_climbing = false
	_finished.call()
