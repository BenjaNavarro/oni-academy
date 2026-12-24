extends RefCounted
## Estado visual por personaje. Solo recibe una instantánea de lectura de este paso.
## La física y sus prioridades siguen coordinadas por Player.

const JUMP_CHARGE_RATE = preload("res://scripts/player/jump_action.gd").CHARGE_RATE
const SprintCycle = preload("res://scripts/player/animation/sprint_cycle.gd")
const MotionMatching = preload("res://scripts/player/animation/motion_matching.gd")
# Punto del ciclo en que el pie izquierdo está más adelantado, medido en estos clips.
const GAIT_PHASE_OFFSETS := {
	"walking": 0.2416667, "walking_backwards": 0.2416667,
	"running": 0.2833333, "running_backwards": 0.2833333, "jedi_sprint": 0.0,
	"jump_charge_walk": 0.2416667, "jump_charge_walk_backwards": 0.2416667,
	"jump_charge_run": 0.2833333, "jump_charge_run_backwards": 0.2833333,
	"jump_charge_strafe_left": 0.2416667, "jump_charge_strafe_right": 0.2416667,
	"crouch_walk": 0.0, "crouch_walk_backwards": 0.0, "crouch_run": 0.2833333, "crouch_run_backwards": 0.2833333,
	"strafe_left": 0.2416667, "strafe_right": 0.2416667,
	"running_strafe_left": 0.2833333, "running_strafe_right": 0.2833333,
	"crouch_strafe_left": 0.0, "crouch_strafe_right": 0.5,
}
const BEAM_WALKS := ["beam_walk", "beam_crouch_walk"]
const LADDER_CLIPS := ["ladder_climb", "ladder_slide"]
const REVERSED_GAITS := ["walking_backwards", "running_backwards", "jump_charge_walk_backwards", "jump_charge_run_backwards", "crouch_walk_backwards", "crouch_run_backwards", "crouch_strafe_right"]

class Frame extends RefCounted:
	var motion_settings: MotionMatching.Locomotion.Settings
	var motion_direction: Vector2
	var motion_speed: float
	var speed_base: float
	var speed_run: float
	var crouch_speed: float
	var prone_speed: float
	var dive_duration: float
	var slide_duration: float
	var roll_duration: float
	var air_flip_duration: float
	var air_flip_min_time: float
	var hard_landing_duration: float
	var dash_duration: float
	var dodge_duration: float
	var jedi_stride_duration: float
	var locomotion_blend_time: float
	var jedi_blend_time: float
	var stride_response: float
	var is_jedi_sprinting: bool
	## Dos pasos de carrera por salto, con los pies en el suelo.
	var sprinting: bool
	var sprint_speed: float
	## Demasiado rápido para correr: una zancada enorme por salto.
	var superhuman: bool
	var sprint_landing := INF
	var guard_steps: bool
	var is_crouching: bool
	var is_prone: bool
	var is_sliding: bool
	var is_rolling: bool
	var _roll_clip: String
	var is_air_flipping: bool
	var _air_flip_clip: String
	var _is_running_step_jump: bool
	var _running_step_clip: String
	var _running_step_duration: float
	var is_diving: bool
	var _dive_elapsed: float
	var _dive_lie_active: bool
	var _dive_flight_clip: String
	var _dive_lying_clip: String
	var is_dashing: bool
	var _dodge_action: StringName
	var is_dodging: bool
	var jump_charge: float
	var max_jump_charge: float
	var is_charging: bool
	var is_ledge_hanging: bool
	var ladder_time := -1.0
	var ladder_sliding := false
	var _ledge_reach_remaining: float
	var ledge_grabbing: bool
	var shimmy_rate: float
	var shimmy_phase: float
	var is_ledge_climbing: bool
	var vault_clip: String
	var balancing: bool
	var beam_pace: float
	var _ledge_climb_duration: float
	var wall_run_side: int
	var wall_run_phase: float
	var wall_run_step_time: float
	var _wall_jump_animation_remaining: float
	var _wall_jump_clip: String
	var is_hard_landing: bool
	var prone_transition_clip: String
	var prone_transition_duration: float
	## Levantarse tras un derribo: el personaje marca el avance del clip.
	var get_up_clip: String
	var get_up_progress: float
	var vertical_speed: float
	var _jedi_bound_started: bool
	var _jedi_bound_start_phase: float
	var _jedi_bound_elapsed: float
	var _jedi_bound_air_duration: float
	var _jedi_contact_phase: float
	var _jedi_launch_phase: float
	var grounded: bool
	var slope_multiplier: float
	var direction_factor := 1.0
	var crouch_run: bool
	var anticipates_landing: bool
	var landing_time: float

var _prone_turn := preload("res://scripts/player/animation/prone_turn.gd").new()
var motion := MotionMatching.new()
var sprint := SprintCycle.new()
var _local_velocity := Vector2.ZERO
var animation_player: AnimationPlayer
var active_model_animation: String = ""
var anim_speed_scale: float = 1.0
var kneel_blend_left := 0.0
var _stride_cycles_per_second: float = 0.0
var _moving_backwards: bool = false
var _strafe_direction: int = 0
var _diagonal_direction: int = 0
var _jedi_visual_hold: float = 0.0
## Pierna adelantada en el último salto en carrera: "right" es running_jump_right o
## una zancada de jedi_sprint desde la fase 0,5; "left", lo contrario.
var last_takeoff := ""
## Tiempo en el suelo desde el último aterrizaje. Si es corto, el salto encadena.
var _ground_time := INF
## Saltos con menos tiempo en el suelo que esto alternan el pie del anterior.
const CHAIN_GROUND_TIME := 0.3

func setup(animations: AnimationPlayer, rig: Skeleton3D) -> void:
	animation_player = animations
	_prone_turn.setup(animations, rig)
	motion.setup(animations, rig)
	if animations and animations.has_animation(SprintCycle.CLIP):
		sprint.setup(animations.get_animation(SprintCycle.CLIP))

func update_direction(velocity: Vector3, basis: Basis, h_speed: float) -> void:
	# Dirección local del desplazamiento, también válida con la cámara girada.
	_local_velocity = Vector2(velocity.dot(basis.x.normalized()), velocity.dot(basis.z.normalized()))
	var backwards_ratio: float = _local_velocity.y / maxf(h_speed, 0.001)
	_moving_backwards = h_speed > 0.1 and backwards_ratio > (0.12 if _moving_backwards else 0.28)
	var side_ratio: float = _local_velocity.x / maxf(h_speed, 0.001)
	# Dos umbrales por transición evitan alternar poses cerca de los límites.
	if h_speed > 0.1 and absf(side_ratio) > (0.75 if _strafe_direction != 0 else 0.82):
		_strafe_direction = 1 if side_ratio > 0.0 else -1
	else:
		_strafe_direction = 0
	if h_speed > 0.1 and _strafe_direction == 0 and absf(side_ratio) > (0.34 if _diagonal_direction != 0 else 0.42):
		_diagonal_direction = 1 if side_ratio > 0.0 else -1
	else:
		_diagonal_direction = 0

func _active_base_clip() -> String:
	return active_model_animation.get_slice("/", 1).get_slice("_diagonal_", 0)

func update(f: Frame, h_speed: float, delta: float) -> void:
	if animation_player == null or not animation_player.has_animation_library("runtime"):
		return
	kneel_blend_left = maxf(0.0, kneel_blend_left - delta)
	_ground_time = _ground_time + delta if f.grounded else 0.0
	var clip_name := _select_clip(f, h_speed)
	sprint.active = sprint.active and clip_name == "sprint"
	var animation_name := "runtime/" + clip_name
	if _diagonal_direction != 0 and clip_name in ["walking", "walking_backwards", "running", "running_backwards"]:
		animation_name += "_diagonal_left" if _diagonal_direction < 0 else "_diagonal_right"
	var previous_clip := _active_base_clip()
	if f.motion_settings and clip_name in MotionMatching.BASE_CLIPS:
		var entering := not motion.active
		var blend := _animation_blend_time(f, previous_clip, clip_name) if entering else 0.0
		if motion.update(delta, _local_velocity, f.motion_direction, f.motion_speed, f.motion_settings, blend):
			if entering:
				_prone_turn.begin(previous_clip, clip_name)
				kneel_blend_left = blend if previous_clip == "crouch_kneel" else 0.0
			# Los demás módulos consultan el estado lógico (p. ej. runtime/idle).
			# El AnimationPlayer reproduce la toma y el tiempo elegidos por C++.
			active_model_animation = animation_name
			anim_speed_scale = animation_player.speed_scale
			_stride_cycles_per_second = 0.0
			return
	_play_clip(f, clip_name, animation_name, previous_clip)
	_update_playback(f, clip_name, animation_name, previous_clip, h_speed, delta)

func _select_clip(f: Frame, h_speed: float) -> String:
	var clip_name := "idle"
	# La pendiente y la dirección cambian la velocidad real, pero caminar/correr se decide sin ese efecto.
	var gait_speed := h_speed / maxf(f.slope_multiplier * f.direction_factor, 0.1)
	if not f.get_up_clip.is_empty() and animation_player.has_animation("runtime/" + f.get_up_clip):
		clip_name = f.get_up_clip
	elif f.is_hard_landing:
		clip_name = "hard_landing"
	elif f.ladder_time >= 0.0:
		clip_name = "ladder_slide" if f.ladder_sliding else "ladder_climb"
	elif not f.prone_transition_clip.is_empty() and animation_player.has_animation("runtime/" + f.prone_transition_clip):
		clip_name = f.prone_transition_clip
	elif not f.vault_clip.is_empty():
		clip_name = f.vault_clip
	elif f.is_ledge_climbing:
		clip_name = "ledge_climb" if f.is_ledge_hanging else "running_jump_right"
	elif f.is_ledge_hanging:
		if f.ledge_grabbing:
			return "ledge_grab"
		if f.shimmy_rate != 0.0:
			var shimmy := "ledge_shimmy_left" if f.shimmy_rate < 0.0 else "ledge_shimmy_right"
			if animation_player.has_animation("runtime/" + shimmy):
				return shimmy
		clip_name = "ledge_hang" if animation_player.has_animation("runtime/ledge_hang") else "fall"
	elif f.is_diving:
		clip_name = f._dive_flight_clip if f._dive_elapsed <= f.dive_duration else f._dive_lying_clip
	elif f.is_dashing:
		clip_name = "dodge_" + f._dodge_action.trim_prefix("move_") if f.is_dodging else "dash"
	elif f.is_sliding:
		clip_name = "slide"
	elif f.is_rolling:
		clip_name = f._roll_clip
	elif f.is_air_flipping:
		clip_name = f._air_flip_clip
	elif f.wall_run_side != 0:
		clip_name = "wall_run_left" if f.wall_run_side < 0 else "wall_run_right"
	elif f._wall_jump_animation_remaining > 0.0 and not f.is_crouching and not f.is_prone:
		clip_name = f._wall_jump_clip
	elif f._ledge_reach_remaining > 0.0 and not f.is_crouching and not f.is_prone:
		clip_name = "ledge_reach"
	elif f.balancing:
		clip_name = "beam_crouch_" if f.is_crouching else "beam_"
		clip_name += "walk" if absf(f.beam_pace) > 0.05 else "idle"
	elif f.guard_steps:
		# El IK anima el paso sobre la misma base que el bloqueo quieto.
		clip_name = "idle"
	elif f.sprinting:
		clip_name = "sprint"
	elif f.superhuman and (f.is_jedi_sprinting or _jedi_visual_hold > 0.0):
		clip_name = "jedi_sprint"
	elif f.is_prone:
		clip_name = f._dive_lying_clip if f._dive_lie_active else "prone"
		if f.grounded and h_speed > 0.1:
			clip_name += "_crawl"
	elif not f.grounded:
		clip_name = "jump" if f.vertical_speed > 0.15 else "fall"
		# Bajar los pies justo antes del apoyo, sin empezar a rodar en el aire.
		if f.anticipates_landing:
			clip_name = "crouched"
		elif f.is_crouching and animation_player.has_animation("runtime/crouch_" + clip_name):
			clip_name = "crouch_" + clip_name
		elif f._is_running_step_jump:
			clip_name = f._running_step_clip
	elif f.is_crouching:
		if _strafe_direction == 0 and f.crouch_run:
			clip_name = "crouch_run_backwards" if _moving_backwards else "crouch_run"
		elif h_speed > 0.1:
			if _strafe_direction != 0:
				clip_name = "crouch_strafe_left" if _strafe_direction < 0 else "crouch_strafe_right"
			else:
				clip_name = "crouch_walk_backwards" if _moving_backwards else "crouch_walk"
		else:
			clip_name = "crouch_kneel"
	elif f.is_charging:
		clip_name = _locomotion_clip_for_speed(f, gait_speed, true) if h_speed > 0.1 else "jump_charge"
	elif h_speed > 0.1:
		clip_name = _locomotion_clip_for_speed(f, gait_speed, false)
	return clip_name

func _play_clip(f: Frame, clip_name: String, animation_name: String, previous_clip: String) -> void:
	var from_motion := motion.active
	if clip_name == "sprint" and not sprint.active:
		# Entrar con el mismo pie: el de la carrera, o el que recibe el salto anterior.
		sprint.begin(motion.phase if from_motion else (0.5 if last_takeoff == "right" else 0.0))
	if from_motion:
		motion.leave()
	if from_motion or active_model_animation != animation_name:
		var next_time := -1.0
		if clip_name == "jump_charge":
			# También permite retomar la pose si se dejó de agachar a media carga.
			var charge_ratio: float = clampf(f.jump_charge / maxf(f.max_jump_charge, 0.001), 0.0, 1.0)
			next_time = charge_ratio * animation_player.get_animation(animation_name).length
		elif clip_name.begins_with("dive") and previous_clip in ["prone", "prone_crawl"]:
			# Al lanzarse desde el suelo, evitar levantar el torso hasta la pose inicial.
			next_time = animation_player.get_animation(animation_name).length * 0.30
		elif clip_name in BEAM_WALKS and previous_clip in BEAM_WALKS:
			# Agacharse o levantarse a medio paso conserva el pie de apoyo.
			next_time = animation_player.current_animation_position
		elif not from_motion and GAIT_PHASE_OFFSETS.has(previous_clip) and GAIT_PHASE_OFFSETS.has(clip_name):
			var old_length := animation_player.get_animation(active_model_animation).length
			var phase := animation_player.current_animation_position / old_length
			if previous_clip in REVERSED_GAITS:
				phase = -phase
			phase = fposmod(phase - float(GAIT_PHASE_OFFSETS[previous_clip]), 1.0)
			var next_phase := phase + float(GAIT_PHASE_OFFSETS[clip_name])
			if clip_name in REVERSED_GAITS:
				next_phase = -next_phase
			next_time = fposmod(next_phase, 1.0) * animation_player.get_animation(animation_name).length
		var blend := _animation_blend_time(f, previous_clip, clip_name)
		if _prone_turn.begin(previous_clip, clip_name):
			# El giro mezcla desde la pose visible después de evaluar el nuevo clip.
			blend = 0.0
		# Al mezclar rotaciones, la punta del pie atrasado describe un arco bajo el suelo.
		var entering := clip_name == "crouch_kneel"
		var leaving := previous_clip == "crouch_kneel" and (clip_name == "idle" or GAIT_PHASE_OFFSETS.has(clip_name))
		kneel_blend_left = blend if entering or leaving else 0.0
		# En la escalera el paso de física fija la pose incluso al parar y bajar.
		animation_player.play(animation_name, blend, 0.0 if clip_name in LADDER_CLIPS else 1.0)
		if next_time >= 0.0:
			# Sin aplicar la pose de golpe: se conserva la mezcla con el clip saliente.
			animation_player.seek(next_time, false)
		active_model_animation = animation_name

func _update_playback(f: Frame, clip_name: String, animation_name: String, previous_clip: String, h_speed: float, delta: float) -> void:
	if clip_name in LADDER_CLIPS:
		_stride_cycles_per_second = 0.0
		anim_speed_scale = 0.0
		animation_player.speed_scale = 1.0
		animation_player.seek(f.ladder_time, true)
		return
	if clip_name == "sprint":
		var clip := animation_player.get_animation(animation_name)
		anim_speed_scale = sprint.advance(delta, f.sprint_speed, f.sprint_landing) * clip.length / float(clip.get_meta("cycles"))
		animation_player.speed_scale = anim_speed_scale
		animation_player.seek(sprint.position(clip), false)
		_stride_cycles_per_second = 0.0
		return
	if clip_name.begins_with("prone") and clip_name.ends_with("_crawl"):
		# El ciclo sigue la velocidad real y se recorre al revés al retroceder.
		anim_speed_scale = clampf(h_speed / maxf(f.prone_speed, 0.1), 0.5, 1.8)
		animation_player.speed_scale = -anim_speed_scale if _moving_backwards else anim_speed_scale
		_stride_cycles_per_second = 0.0
		return
	if clip_name in BEAM_WALKS:
		_stride_cycles_per_second = 0.0
		anim_speed_scale = absf(f.beam_pace) * animation_player.get_animation(animation_name).length
		animation_player.speed_scale = anim_speed_scale * signf(f.beam_pace)
		return
	if clip_name.begins_with("ledge_shimmy_"):
		var length := animation_player.get_animation(animation_name).length
		anim_speed_scale = absf(f.shimmy_rate) * length
		animation_player.speed_scale = anim_speed_scale
		animation_player.seek(f.shimmy_phase * length, false)
		_stride_cycles_per_second = 0.0
		return
	if clip_name.begins_with("wall_run_"):
		# Cada apoyo físico alterna el pie, incluso al anticipar o retrasar un toque.
		anim_speed_scale = animation_player.get_animation(animation_name).length / (2.0 * f.wall_run_step_time)
		animation_player.speed_scale = anim_speed_scale
		animation_player.seek(f.wall_run_phase * animation_player.get_animation(animation_name).length, false)
		_stride_cycles_per_second = 0.0
		return
	if not f.get_up_clip.is_empty():
		var clip := animation_player.get_animation(animation_name)
		anim_speed_scale = 0.0
		animation_player.speed_scale = 0.0
		animation_player.seek(f.get_up_progress * clip.length, false)
		_stride_cycles_per_second = 0.0
		return
	if clip_name.begins_with("prone_get_") or clip_name == "prone_spring_up":
		anim_speed_scale = animation_player.get_animation(animation_name).length / maxf(f.prone_transition_duration, 0.05)
		animation_player.speed_scale = anim_speed_scale
		_stride_cycles_per_second = 0.0
		return
	if clip_name == "hard_landing":
		anim_speed_scale = animation_player.get_animation(animation_name).length / f.hard_landing_duration
		animation_player.speed_scale = anim_speed_scale
		_stride_cycles_per_second = 0.0
		return
	if clip_name == "jump_charge":
		# Termina al alcanzar la carga máxima y mantiene la pose hasta soltar Espacio.
		anim_speed_scale = animation_player.get_animation(animation_name).length * JUMP_CHARGE_RATE / maxf(f.max_jump_charge, 0.001)
		animation_player.speed_scale = anim_speed_scale
		_stride_cycles_per_second = 0.0
		return
	if clip_name == "dash" or clip_name.begins_with("dodge_"):
		# Sincronizar el clip con la duración configurable del impulso físico.
		var duration: float = f.dodge_duration if f.is_dodging else f.dash_duration
		anim_speed_scale = animation_player.get_animation(animation_name).length / maxf(duration, 0.01)
		animation_player.speed_scale = anim_speed_scale
		_stride_cycles_per_second = 0.0
		return
	if clip_name.begins_with("dive"):
		anim_speed_scale = animation_player.get_animation(animation_name).length / maxf(f.dive_duration, 0.01)
		animation_player.speed_scale = anim_speed_scale
		_stride_cycles_per_second = 0.0
		return
	if clip_name == "slide":
		anim_speed_scale = animation_player.get_animation(animation_name).length / maxf(f.slide_duration, 0.01)
		animation_player.speed_scale = anim_speed_scale
		_stride_cycles_per_second = 0.0
		return
	if clip_name.begins_with("roll_"):
		anim_speed_scale = animation_player.get_animation(animation_name).length / maxf(f.roll_duration, 0.01)
		animation_player.speed_scale = anim_speed_scale
		_stride_cycles_per_second = 0.0
		return
	if clip_name.ends_with("_flip"):
		if previous_clip != clip_name:
			# En un salto corto, ajustar solo la reproducción al tiempo de vuelo restante.
			# El giro solo empieza con vuelo suficiente; el límite lo confirma.
			var landing_time := f.landing_time
			var playback_time := clampf(landing_time - delta, f.air_flip_min_time, f.air_flip_duration)
			anim_speed_scale = animation_player.get_animation(animation_name).length / playback_time
			animation_player.speed_scale = anim_speed_scale
		_stride_cycles_per_second = 0.0
		return
	if clip_name.begins_with("running_jump_"):
		var step_duration := f._ledge_climb_duration if f.is_ledge_climbing else f._running_step_duration
		anim_speed_scale = animation_player.get_animation(animation_name).length / maxf(step_duration, 0.01)
		animation_player.speed_scale = anim_speed_scale
		_stride_cycles_per_second = 0.0
		return
	if clip_name == "jedi_sprint" and f._jedi_bound_started:
		# Media vuelta visual por salto real; el pie llega al suelo al terminarla.
		var clip_length := animation_player.get_animation(animation_name).length
		var bound_progress := clampf(f._jedi_bound_elapsed / f._jedi_bound_air_duration, 0.0, 1.0)
		if f.grounded and f._jedi_bound_elapsed > 0.0:
			bound_progress = 1.0
		var bound_phase := lerpf(f._jedi_launch_phase, 0.5, bound_progress)
		if f.grounded and f._jedi_bound_elapsed > 0.0:
			# El pie que recibe el peso empuja hacia atrás en vez de quedarse quieto.
			bound_phase += f._jedi_contact_phase
		var phase := fposmod(f._jedi_bound_start_phase + bound_phase, 1.0)
		anim_speed_scale = clip_length / (2.0 * f._jedi_bound_air_duration)
		animation_player.speed_scale = 0.0 if f.grounded and f._jedi_bound_elapsed > 0.0 else anim_speed_scale
		animation_player.seek(phase * clip_length, false)
		_stride_cycles_per_second = 0.0
		return
	var target_scale := 1.0
	if clip_name == "jedi_sprint":
		# Cadencia propia: el bonus de desplazamiento no acelera los pies.
		target_scale = animation_player.get_animation(animation_name).length / maxf(f.jedi_stride_duration, 0.05)
	elif GAIT_PHASE_OFFSETS.has(clip_name):
		var target_speed: float = f.speed_base
		if clip_name in ["running", "running_backwards", "running_strafe_left", "running_strafe_right", "crouch_run", "crouch_run_backwards", "jump_charge_run", "jump_charge_run_backwards"]:
			target_speed = f.speed_run
		elif clip_name.begins_with("crouch_"):
			target_speed = f.crouch_speed
		var minimum_scale := (0.5 if clip_name in ["crouch_run", "crouch_run_backwards"] else 0.75) * minf(f.slope_multiplier, 1.0)
		if "strafe" in clip_name or "_diagonal_" in animation_name:
			# Al apuntar se camina más lento. Bajar la cadencia evita que los pies patinen.
			minimum_scale = minf(minimum_scale, 0.4)
		target_scale = clampf(h_speed / maxf(target_speed, 0.1), minimum_scale, 1.8)
	if GAIT_PHASE_OFFSETS.has(clip_name):
		var length := animation_player.get_animation(animation_name).length
		var target_rate := target_scale / length
		if _stride_cycles_per_second <= 0.0 or not GAIT_PHASE_OFFSETS.has(previous_clip):
			_stride_cycles_per_second = target_rate
		else:
			_stride_cycles_per_second = lerpf(_stride_cycles_per_second, target_rate, 1.0 - exp(-f.stride_response * delta))
		anim_speed_scale = _stride_cycles_per_second * length
	else:
		# Salto y caída conservan su propio tiempo y no reinician el clip terminado.
		_stride_cycles_per_second = 0.0
		anim_speed_scale = target_scale
	animation_player.speed_scale = anim_speed_scale

func _locomotion_clip_for_speed(f: Frame, h_speed: float, charging: bool) -> String:
	var running_active := _active_base_clip() in ["running", "running_backwards", "running_strafe_left", "running_strafe_right", "jump_charge_run", "jump_charge_run_backwards"]
	var run_threshold: float = f.speed_base * (1.02 if running_active else 1.12)
	var is_run := h_speed > run_threshold
	var base_clip: String
	if _strafe_direction != 0:
		base_clip = "strafe_left" if _strafe_direction < 0 else "strafe_right"
		if is_run and not charging:
			base_clip = "running_" + base_clip
	elif _moving_backwards:
		if charging:
			base_clip = "run_backwards" if is_run else "walk_backwards"
		else:
			base_clip = "running_backwards" if is_run else "walking_backwards"
	elif is_run:
		base_clip = "run" if charging else "running"
	else:
		base_clip = "walk" if charging else "walking"
	return ("jump_charge_" + base_clip) if charging else base_clip

func _animation_blend_time(f: Frame, previous_clip: String, next_clip: String) -> float:
	if previous_clip == "idle" and next_clip == "ladder_climb":
		return 0.04
	if next_clip in LADDER_CLIPS and previous_clip in LADDER_CLIPS:
		return 0.16
	if next_clip in LADDER_CLIPS or previous_clip in LADDER_CLIPS:
		return 0.12
	if next_clip.begins_with("vault_"):
		return 0.07
	if next_clip.begins_with("beam_"):
		if ("crouch" in previous_clip) != ("crouch" in next_clip):
			return 0.22
		return 0.16
	if next_clip == "hard_landing":
		return 0.06
	if next_clip.begins_with("wall_run_") or previous_clip.begins_with("wall_run_"):
		return 0.09
	if next_clip.begins_with("wall_jump_"):
		return 0.04
	if next_clip == "ledge_grab" or next_clip == "ledge_reach":
		return 0.06
	if next_clip == "ledge_climb":
		return 0.08
	if next_clip.begins_with("ledge_shimmy_") or previous_clip.begins_with("ledge_shimmy_"):
		return 0.10
	if previous_clip == "ledge_grab" and next_clip == "ledge_hang":
		# El enganche termina en la primera pose del colgado.
		return 0.05
	if previous_clip == "ledge_climb":
		# El último cuadro de la subida es la pose inicial de idle en el destino.
		return 0.0
	if not f.get_up_clip.is_empty():
		# Desde el ragdoll: la mezcla la hace RagdollController.
		return 0.0
	if previous_clip == "supine_get_up":
		return 0.14
	if (next_clip.begins_with("prone_get_up") or next_clip == "prone_spring_up") and previous_clip in ["prone", "prone_crawl"]:
		# El primer cuadro es la pose boca abajo.
		return 0.06
	if previous_clip.begins_with("prone_get_up") or previous_clip == "prone_spring_up":
		# Termina en la pose de pie o agachada.
		return 0.14
	if previous_clip.begins_with("prone_get_down"):
		# Termina en la pose boca abajo.
		return 0.06
	if next_clip.begins_with("prone_get_down"):
		return 0.10
	if previous_clip.begins_with("prone_s") or next_clip.begins_with("prone_s"):
		# Entrada o salida de una postura tumbada desde otra acción.
		return 0.22
	if next_clip.begins_with("dive"):
		return 0.08
	if previous_clip.begins_with("dive"):
		return 0.16
	if next_clip == "dash" or next_clip.begins_with("dodge_"):
		return 0.07
	if previous_clip.begins_with("dodge_"):
		return 0.10
	if (previous_clip == "roll_forward" and next_clip == "crouch_run"
		or previous_clip == "roll_back" and next_clip == "crouch_run_backwards"
		or previous_clip == "roll_left" and next_clip == "crouch_strafe_left"
		or previous_clip == "roll_right" and next_clip == "crouch_strafe_right"):
		# Cada rodada termina en el primer fotograma del desplazamiento agachado correspondiente.
		return 0.0
	if previous_clip in ["fall", "crouch_fall"] and (next_clip == "crouched" or next_clip.begins_with("roll_")):
		return 0.06
	if next_clip.begins_with("roll_"):
		return minf(0.10, f.roll_duration * 0.125)
	if next_clip == "slide":
		return 0.04
	if next_clip.ends_with("_flip"):
		return 0.06
	if previous_clip.ends_with("_flip"):
		return 0.12
	if previous_clip == "sprint" or next_clip == "sprint":
		return SprintCycle.BLEND
	if next_clip.begins_with("running_jump_"):
		return 0.08
	if previous_clip.begins_with("running_jump_"):
		return 0.12
	if previous_clip == "slide" or previous_clip.begins_with("roll_"):
		return 0.16
	if next_clip == "crouch_kneel":
		return 0.32 if previous_clip == "idle" else 0.22
	if previous_clip == "crouch_kneel" and next_clip == "idle":
		return 0.28
	if next_clip in ["crouch_run", "crouch_run_backwards"]:
		return 0.12
	if next_clip in ["jump", "fall", "crouch_jump", "crouch_fall"]:
		return 0.10
	if next_clip.begins_with("jump_charge") or previous_clip.begins_with("jump_charge"):
		return 0.12
	if previous_clip == "dash":
		return 0.12
	if previous_clip == "jedi_sprint" or next_clip == "jedi_sprint":
		return f.jedi_blend_time
	if GAIT_PHASE_OFFSETS.has(previous_clip) and GAIT_PHASE_OFFSETS.has(next_clip):
		return f.locomotion_blend_time
	return 0.20 if next_clip == "idle" else 0.15

func _next_step_jump_clip() -> String:
	return "running_jump_" + next_takeoff()


## En carrera, elegir el pie que estará adelantado al extender el arma.
## Leer la fase sin consumir la alternancia de saltos.
func stride_lead(seconds: float, fallback: int) -> int:
	if motion.active:
		return motion.leading_foot(seconds, fallback)
	if sprint.active:
		# Poco antes del contacto izquierdo, ese pie es el adelantado.
		var ahead := fposmod(sprint.phase + seconds * sprint.cadence(5.0) + 0.35, 1.0)
		return -1 if ahead < 0.5 else 1
	var clip := _active_base_clip()
	if not animation_player or clip not in ["walking", "running", "jedi_sprint"]:
		return fallback
	var length := animation_player.get_animation(active_model_animation).length
	var phase := animation_player.current_animation_position / length + seconds * anim_speed_scale / length
	var from_left := fposmod(phase - float(GAIT_PHASE_OFFSETS[clip]), 1.0)
	return 1 if from_left >= 0.25 and from_left < 0.75 else -1


## Elige y registra el pie del próximo despegue en carrera. Al encadenar saltos
## (bunny hop o zancadas), alterna con el anterior; si viene corriendo, sigue la
## fase de la carrera para despegar con el pie que toca.
func next_takeoff() -> String:
	var side := "right"
	var clip_name := _active_base_clip()
	if sprint.active:
		side = sprint.leading_side()
	elif last_takeoff != "" and _ground_time < CHAIN_GROUND_TIME:
		side = "left" if last_takeoff == "right" else "right"
	elif motion.active and clip_name == "running":
		side = "left" if motion.leading_foot(0.0, -1) == 1 else "right"
	elif animation_player and clip_name in ["running", "jump_charge_run", "jedi_sprint"]:
		var length := animation_player.get_animation(active_model_animation).length
		var phase := fposmod(animation_player.current_animation_position / maxf(length, 0.001) - float(GAIT_PHASE_OFFSETS[clip_name]), 1.0)
		side = "left" if phase >= 0.25 and phase < 0.75 else "right"
	last_takeoff = side
	return side
