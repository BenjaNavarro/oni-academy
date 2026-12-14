extends CharacterBody3D

const CHARACTER_POSES: AnimationLibrary = preload("res://assets/animations/character_poses.tres")
const JEDI_POSES: AnimationLibrary = preload("res://assets/animations/jedi_poses.tres")
const CROUCH_POSES: AnimationLibrary = preload("res://assets/animations/crouch_poses.tres")
const PRONE_POSES: AnimationLibrary = preload("res://assets/animations/prone_poses.tres")
const SLIDE_POSES: AnimationLibrary = preload("res://assets/animations/slide_poses.tres")
const ROLL_POSES: AnimationLibrary = preload("res://assets/animations/roll_poses.tres")
const DODGE_POSES: AnimationLibrary = preload("res://assets/animations/dodge_poses.tres")
const DODGE_DIRECTIONS := {
	&"move_left": Vector3.LEFT,
	&"move_right": Vector3.RIGHT,
	&"move_back": Vector3.BACK,
}
const DIVE_POSES: AnimationLibrary = preload("res://assets/animations/dive_poses.tres")
const JUMP_CHARGE_POSES: AnimationLibrary = preload("res://assets/animations/jump_charge_poses.tres")
const RUNNING_JUMP_POSES: AnimationLibrary = preload("res://assets/animations/running_jump_poses.tres")
const RUNNING_BACKWARDS_POSES: AnimationLibrary = preload("res://assets/animations/running_backwards_poses.tres")
# Se genera con tools/build_character_poses.gd --diagonal-only.
const DIAGONAL_POSES: AnimationLibrary = preload("res://assets/animations/diagonal_poses.tres")
# Piernas recogidas y giros aéreos. Se generan con tools/build_character_poses.gd --crouch-air-only.
const CROUCH_AIR_POSES_PATH := "res://assets/animations/crouch_air_poses.tres"
# Agarre, colgado y subida de bordes. Se generan con tools/build_character_poses.gd --ledge-only.
const LEDGE_POSES_PATH := "res://assets/animations/ledge_poses.tres"
# Se genera con tools/build_character_poses.gd --wall-jump-only.
const WALL_JUMP_POSES: AnimationLibrary = preload("res://assets/animations/wall_jump_poses.tres")
const WALL_JUMP_CONTROL_LOCK: float = 0.16
# Se genera con tools/build_character_poses.gd --hard-landing-only.
const HARD_LANDING_POSES: AnimationLibrary = preload("res://assets/animations/hard_landing_poses.tres")
const JUMP_CHARGE_RATE: float = 1.5
const LEDGE_CLEARANCE: float = 0.045
const LOW_LEDGE_CLIMB_DURATION: float = 0.43
# Altura de la cara superior del borde sobre los pies al colgar, en unidades del modelo (se multiplica por
# la escala del jugador). Debe coincidir con LEDGE_TOP del generador de poses: las manos quedan sobre el borde.
const LEDGE_HANG_DEPTH: float = 1.88
const DIVE_COMBO_WINDOW_MSEC: int = 180
const SPRINT_GRACE_TIME := 0.18
# Permite completar Shift + C + una dirección en varios pasos de física al salir del reposo.
const ROLL_START_WINDOW := 0.10
# Punto del ciclo en que el pie izquierdo está más adelantado, medido en estos clips.
const GAIT_PHASE_OFFSETS := {
	"walking": 0.2416667, "walking_backwards": 0.2416667,
	"running": 0.2833333, "running_backwards": 0.2833333, "jedi_sprint": 0.0,
	"jump_charge_walk": 0.2416667, "jump_charge_walk_backwards": 0.2416667,
	"jump_charge_run": 0.2833333, "jump_charge_run_backwards": 0.2833333,
	"jump_charge_strafe_left": 0.0, "jump_charge_strafe_right": 0.5,
	"crouch_walk": 0.0, "crouch_walk_backwards": 0.0, "crouch_run": 0.2833333, "crouch_run_backwards": 0.2833333,
	"prone_crawl": 0.0,
	"strafe_left": 0.0, "strafe_right": 0.5,
	"crouch_strafe_left": 0.0, "crouch_strafe_right": 0.5,
}
const REVERSED_GAITS := ["walking_backwards", "running_backwards", "jump_charge_walk_backwards", "jump_charge_run_backwards", "crouch_walk_backwards", "crouch_run_backwards", "strafe_right", "jump_charge_strafe_right", "crouch_strafe_right"]

# --- PERFIL DEL PERSONAJE ---
@export var profile: CharacterProfile
## Fuente de entrada de movimiento. Vacía = teclado (PlayerInput).
@export var movement_input: MovementInput

# --- ESTADÍSTICAS BASE ---
@export var speed_base = 2.5
@export var speed_run = 5.0
@export var crouch_speed = 1.5
@export_range(0.5, 0.95, 0.05) var crouch_run_speed_factor: float = 0.7
@export var prone_speed = 0.8
@export var mouse_sensitivity: float = 0.002

@export_group("Salto lanzado")
@export var dive_speed: float = 7.0
@export var dive_upward_force: float = 3.4
@export_range(0.3, 1.2, 0.05, "suffix:s") var dive_duration: float = 0.70
@export var dive_cooldown_max: float = 0.8
## Impulso vertical mínimo al lanzarse desde el aire (pulsar Z durante un salto).
@export var dive_air_upward_force: float = 1.5
## Tras la zambullida el cuerpo queda en la dirección del lanzamiento; la pose depende de hacia dónde mira el jugador.
## Ángulo (desde el frente del cuerpo) a partir del cual se apoya sobre un hombro.
@export_range(20.0, 80.0, 1.0, "suffix:°") var dive_side_angle: float = 45.0
## Ángulo a partir del cual se voltea boca arriba.
@export_range(100.0, 170.0, 1.0, "suffix:°") var dive_back_angle: float = 135.0
## Margen para no alternar entre poses cerca de un límite.
@export_range(0.0, 20.0, 1.0, "suffix:°") var dive_pose_hysteresis: float = 10.0
@export_group("")

@export_group("Slide")
@export_range(0.2, 1.2, 0.05, "suffix:s") var slide_duration: float = 0.9
@export_range(1.0, 15.0, 0.5) var slide_deceleration: float = 4.0
@export_group("Roll")
@export_range(0.2, 1.2, 0.05, "suffix:s") var roll_duration: float = 0.8
@export_range(1.0, 15.0, 0.5) var roll_deceleration: float = 4.0
@export_group("Air Flip")
@export_range(0.25, 1.0, 0.05, "suffix:s") var air_flip_duration: float = 0.50
@export_group("Sprint Jump")
## Con Shift pulsado, Espacio decide al soltarse: un toque (hasta este tiempo) ejecuta el salto de sprint / bunny hop; mantenerlo carga el salto.
@export_range(0.05, 0.4, 0.01, "suffix:s") var sprint_jump_tap_max_time: float = 0.15
@export_group("Running Jump")
## Carga máxima (0..1) para considerar el salto corriendo como un toque rápido con paso al frente.
@export_range(0.05, 0.5, 0.05) var running_tap_jump_max_charge: float = 0.30
@export_group("")

@export_group("Ledge Grab")
## Alcance horizontal extra más allá del radio del personaje.
@export_range(0.1, 0.8, 0.05, "suffix:m") var ledge_grab_reach: float = 0.4
@export_group("")

@export_group("Wall Jump")
## Distancia adicional desde el borde del cilindro hasta la pared.
@export_range(0.1, 0.5, 0.01, "suffix:m") var wall_jump_reach: float = 0.25
@export_range(1.0, 9.0, 0.1, "suffix:m/s") var wall_jump_push_speed: float = 6.2
@export_range(1.0, 9.0, 0.1, "suffix:m/s") var wall_jump_up_speed: float = 5.2
@export_group("")

@export_group("Aterrizaje fuerte")
## Velocidad vertical de caída necesaria al tocar el suelo.
@export_range(5.5, 20.0, 0.1, "suffix:m/s") var hard_landing_min_speed: float = 8.5
@export_range(0.4, 2.0, 0.05, "suffix:s") var hard_landing_duration: float = 0.8
## Tiempo antes del impacto en que un toque de agacharse permite amortiguar la caída.
@export_range(0.05, 0.5, 0.01, "suffix:s") var landing_roll_window: float = 0.30
@export_group("")

@export_group("Pendientes")
## Pendiente (en grados) por debajo de la cual el suelo cuenta como plano.
@export_range(0.0, 20.0, 0.5, "suffix:°") var slope_min_angle: float = 4.0
## Multiplicador de velocidad al subir la pendiente más inclinada que admite el suelo (floor_max_angle).
@export_range(0.3, 1.0, 0.05) var slope_uphill_speed_factor: float = 0.6
## Velocidad extra (fracción) al bajar la pendiente más inclinada que admite el suelo.
@export_range(0.0, 0.5, 0.05) var slope_downhill_speed_bonus: float = 0.25
## Inclinación del cuerpo en la pendiente más inclinada: hacia delante al subir, hacia atrás al bajar.
@export_range(0.0, 30.0, 0.5, "suffix:°") var slope_lean_max: float = 14.0
## Rapidez con que velocidad e inclinación siguen los cambios de pendiente.
@export_range(2.0, 20.0, 0.5) var slope_response: float = 8.0
## Distancia de adherencia al suelo; evita despegar (y mostrar la caída) al bajar rampas rápido.
@export_range(0.1, 0.6, 0.05, "suffix:m") var slope_floor_snap: float = 0.25
@export_group("")
# -1 = bajada máxima, +1 = subida máxima, según el rumbo del desplazamiento / hacia donde mira el cuerpo.
var _slope_speed_ratio: float = 0.0
var _slope_lean_ratio: float = 0.0

# --- DASH ---
@export var dash_speed = 25.0
@export var dash_duration = 0.2
@export var dash_cooldown_max = 1.0
@export var double_tap_window = 0.3

@export_group("Esquiva lateral y hacia atrás")
## Se descuenta una vez al iniciar cada esquiva, incluidas las encadenadas.
@export_range(0.0, 100.0, 1.0) var dodge_stamina_cost := 8.0
@export_range(1.0, 25.0, 0.5, "suffix:m/s") var dodge_speed := 12.0
## Duración del impulso y del salto corto sobre suelo plano.
@export_range(0.15, 0.50, 0.01, "suffix:s") var dodge_duration := 0.30
@export_range(0.0, 0.4, 0.01, "suffix:s") var dodge_recovery := 0.06
## Cuánto antes de terminar se acepta el siguiente doble toque.
@export_range(0.0, 0.3, 0.01, "suffix:s") var dodge_buffer := 0.18
@export_group("")

# --- SALTO PROTOTYPE ---
@export var jump_base_force = 2.0
@export var air_control = 0.3
@export var long_jump_boost = 5.0
@export var bunny_hop_boost = 2.0
@export var push_force = 1.0

# --- BUNNY HOP SYSTEM (UT99 Style) ---
@export var bhop_enabled: bool = true
@export var bhop_window_perfect: float = 0.12   # Timing perfecto al aterrizar
@export var bhop_window_good: float = 0.22      # Timing aceptable
@export_range(0.04, 0.2, 0.01, "suffix:s") var bhop_prelanding_window: float = 0.12 # Pulsación anticipada al contacto
@export var bhop_speed_increment: float = 1.0   # Cuánto suma cada hop exitoso (crecimiento progresivo)
@export var bhop_max_speed: float = 9.5         # Velocidad tope controlada (evita salir disparado)
@export var bhop_stamina_cost: float = 8.0     # Stamina consumida por hop
@export var bhop_momentum_decay: float = 4.0    # Pérdida de velocidad extra por segundo en suelo
@export var bhop_min_chain_for_boost: int = 2   # Saltos seguidos necesarios para sentir el boost

# --- BUNNY HOP: UMBRALES DE DIRECCIÓN (antes "magic numbers") ---
@export_group("Bhop Direction Tuning")
@export var bhop_forward_threshold_full: float = 0.7    # A partir de aquí se considera "adelante pleno"
@export var bhop_forward_threshold_partial: float = 0.3 # A partir de aquí se considera "adelante parcial"
@export var bhop_backward_threshold: float = -0.2       # Por debajo de aquí se considera "hacia atrás"
@export var bhop_perfect_timing_multiplier: float = 1.5 # Multiplicador de boost en timing "perfect"
@export var bhop_partial_boost_factor: float = 0.4      # Fracción del boost cuando el forward es parcial
@export var bhop_penalty_decay_multiplier: float = 5.0  # Qué tan rápido decae el bonus al ir atrás/lateral
@export var bhop_partial_decay_multiplier: float = 2.0  # Qué tan rápido decae el bonus hacia el target parcial
@export var bhop_partial_target_factor: float = 0.6     # A qué fracción del bonus actual converge en forward parcial
@export var air_control_lerp_multiplier: float = 5.0    # Multiplicador del lerp de air control
@export var ground_deceleration_multiplier: float = 2.0 # Qué tan rápido frena en el suelo sin input
@export_group("Speed Smoothing")
## Aceleración (m/s²) al arrancar desde parado hasta la velocidad de caminar.
@export_range(5.0, 80.0, 1.0, "suffix:m/s²") var ground_acceleration: float = 30.0
## Aceleración (m/s²) al pasar de caminar a correr / sprint. Más bajo = transición más gradual.
@export_range(2.0, 40.0, 0.5, "suffix:m/s²") var sprint_acceleration: float = 10.0
## Frenado (m/s²) cuando la velocidad objetivo baja con input activo (soltar Shift, quedarse sin estamina, aterrizar de un bhop).
@export_range(1.0, 30.0, 0.5, "suffix:m/s²") var speed_decay_rate: float = 6.0
@export_group("")

# --- STAMINA ---
@export var max_stamina: float = 100.0
## Costo mínimo al saltar sin carga.
@export_range(0.0, 100.0, 1.0) var jump_stamina_cost: float = 4.0
## Costo al saltar con la carga máxima.
@export_range(0.0, 100.0, 1.0) var charged_jump_stamina_cost: float = 10.0
@export var stamina_recover_rate: float = 8.0   # Por segundo
## Multiplicador de recarga mientras el personaje corre.
@export_range(0.0, 1.0, 0.05) var running_stamina_recover_multiplier: float = 0.5
@export var stamina_recover_delay: float = 1.0  # Segundos tras dejar de gastar

# --- NODOS ---
@onready var collision_shape = $CollisionShape3D
@onready var visuals = $visuals
@onready var camera_mount = $camera_mount
@onready var camera_arm: SpringArm3D = $camera_mount/CameraArm
@onready var player_camera: Camera3D = $camera_mount/CameraArm/Camera3D
@onready var animation_tree: AnimationTree = get_node_or_null("AnimationTree")
@onready var animation_player: AnimationPlayer = get_node_or_null("visuals/mixamo_base/AnimationPlayer")
@onready var _turn_in_place := preload("res://scripts/turn_in_place.gd").new()

# --- JEDI SPRINT & ANIMACIÓN ---
@export_group("Jedi Sprint Animation")
## Cadencia de respaldo cuando el clip no está sincronizado con un salto real.
@export_range(0.3, 2.0, 0.05, "suffix:s") var jedi_stride_duration: float = 0.9
@export_group("Animation Transitions")
@export_range(0.1, 0.5, 0.01, "suffix:s") var locomotion_blend_time: float = 0.24
@export_range(0.1, 0.5, 0.01, "suffix:s") var jedi_blend_time: float = 0.14
@export_range(4.0, 20.0, 0.5) var stride_response: float = 8.0
@export_group("")
var is_jedi_sprinting: bool = false
var anim_speed_scale: float = 1.0
var active_model_animation: String = ""
var _stride_cycles_per_second: float = 0.0
var _moving_backwards: bool = false
var _strafe_direction: int = 0
var _diagonal_direction: int = 0
var _jedi_visual_hold: float = 0.0
var _base_camera_fov: float = 65.0
var _camera_fov_tween: Tween
var orbit_camera_active: bool = false
var _orbit_return_tween: Tween

# --- VARIABLES DE ESTADO ---
var is_crouching = false
var is_prone = false
var default_height = 2.0
var crouch_height = 1.45
var prone_height = 0.7
var _stance_tween: Tween
var is_sliding: bool = false
var _slide_time_left: float = 0.0
var _slide_speed: float = 0.0
var _slide_direction: Vector3 = Vector3.ZERO
var is_rolling: bool = false
var _roll_time_left: float = 0.0
var _roll_speed: float = 0.0
var _roll_direction: Vector3 = Vector3.ZERO
var _roll_clip := ""
var _roll_start_window_left := 0.0
var is_air_flipping: bool = false
var _air_flip_time_left: float = 0.0
# El despegue habilita un solo giro. La dirección se fija al pulsar C.
var _air_flip_takeoff := Vector2.ZERO
var _air_flip_request := Vector2.ZERO
var _air_flip_clip := ""
var _is_running_step_jump: bool = false
var _running_step_clip: String = "running_jump_right"
var _running_step_elapsed: float = 0.0
var _running_step_duration: float = 0.50
var is_diving: bool = false
var dive_cooldown: float = 0.0
var _dive_elapsed: float = 0.0
# Prone quieto: el modelo queda fijo (en la dirección del lanzamiento tras una zambullida) y gira sobre los hombros según la mirada.
var _dive_lie_active: bool = false
# Tras la zambullida se queda en prone sin mantener Z; Espacio lo levanta.
var _prone_locked: bool = false
var _dive_body_yaw: float = 0.0
var _dive_flight_clip: String = "dive"
var _dive_lying_clip: String = "prone"
var _last_jump_press_msec: int = -1000000
var _last_prone_press_msec: int = -1000000
var _recent_sprint_input := Vector2.ZERO
var _recent_sprint_input_time := 0.0
var _recent_sprint_time: float = 0.0
var _recent_sprint_velocity: Vector3 = Vector3.ZERO

var dash_timer = 0.0
var dash_cooldown = 0.0
var last_forward_tap = -1.0
var is_dashing = false
var _dodge_action := &""
var is_dodging: bool:
	get:
		return is_dashing and _dodge_action != &""
var _dodge_tap := &""
var _dodge_tap_left := 0.0
var _queued_dodge := &""
var _dodge_recovery_left := 0.0

# Salto Prototype
var jump_charge = 0.0
var max_jump_charge = 1.0
var is_charging = false
var jump_cooldown = 0.0

# Agarre de bordes
var is_ledge_hanging: bool = false
var _ledge_use_requested: bool = false
var _ledge_reach_remaining: float = 0.0
var _ledge_drop_requested: bool = false
var _ledge_wall: Node3D
var _ledge_edge: Vector3
var _ledge_normal: Vector3
var _ledge_hang_time: float = 0.0
var is_ledge_climbing: bool = false
var _ledge_climb_elapsed: float = 0.0
var _ledge_climb_duration: float = 1.1
var _ledge_climb_from: Vector3
var _ledge_climb_to: Vector3

# Salto de pared
var _air_jump_requested: bool = false
var _wall_jump_control_remaining: float = 0.0
var _wall_jump_animation_remaining: float = 0.0
var _wall_jump_clip: String = "wall_jump_front"
var _wall_jump_model_yaw: float = 0.0
var _last_wall_jump_normal: Vector3 = Vector3.ZERO
var _last_wall_jump_point: Vector3 = Vector3.ZERO

var _hard_landing_remaining: float = 0.0
var _landing_roll_time_left := 0.0
var is_hard_landing: bool:
	get:
		return _hard_landing_remaining > 0.0

# Bunny Hop
var bhop_speed_bonus: float = 0.0           # Velocidad extra acumulada
var bhop_chain_count: int = 0               # Cuántos hops llevamos seguidos
var time_since_landed: float = 0.0          # Cronómetro desde que tocamos suelo
var was_in_air: bool = false                # Para detectar aterrizaje
var bhop_window_active: bool = false        # Estamos en la ventana de timing
var last_bhop_time: float = 0.0             # Para evitar spam
var _bhop_landing_queued: bool = false
# Espacio pulsado con Shift en la ventana del bhop: se decide al soltar (toque = bhop, mantener = salto cargado).
var _sprint_jump_pending: bool = false
var _sprint_jump_timing: String = "good"
var _bhop_queued_timing: String = "good"
var _jedi_bound_started: bool = false
var _jedi_bound_start_phase: float = 0.0
var _jedi_bound_elapsed: float = 0.0
var _jedi_bound_air_duration: float = 0.35

# Stamina
var stamina: float = 100.0
var stamina_recover_timer: float = 0.0

# Crouch Jump
var is_crouch_jumping = false
var wants_uncrouch = false
@export var crouch_jump_boost = 2.5

func _spend_stamina(cost: float) -> bool:
	var amount := maxf(cost, 0.0)
	if stamina < amount:
		return false
	if amount > 0.0:
		stamina -= amount
		stamina_recover_timer = stamina_recover_delay
	return true

func _is_running_for_stamina_recovery() -> bool:
	if is_dashing or is_diving or is_prone or is_sliding or is_rolling or is_ledge_hanging or is_ledge_climbing or is_hard_landing:
		return false
	if is_jedi_sprinting:
		return true
	var gait_speed := get_horizontal_speed() / maxf(_slope_speed_multiplier(), 0.1)
	return is_on_floor() and movement_input.get_move_vector().length_squared() > 0.01 and gait_speed > speed_base * 1.12

func _ready():
	# Sin fuente de entrada asignada, el personaje se controla con el teclado.
	if movement_input == null:
		movement_input = PlayerInput.new()
		movement_input.name = "PlayerInput"
		add_child(movement_input)
	movement_input.action_pressed.connect(_on_action_pressed)
	movement_input.action_released.connect(_on_action_released)
	if movement_input.uses_device_input:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	default_height = collision_shape.shape.height
	# La cámara se acerca a obstáculos, pero no choca contra su propio personaje.
	camera_arm.add_excluded_object(get_rid())
	_base_camera_fov = player_camera.fov
	floor_snap_length = slope_floor_snap
	_setup_character_animations()
	_turn_in_place.setup(self, $visuals/mixamo_base/Armature/Skeleton3D)

	# DEBUG: Ver qué valores tiene REALMENTE al iniciar
	print("=== VALORES INICIALES ===")
	print("speed_base (script): ", speed_base)
	print("speed_run (script): ", speed_run)
	print("crouch_speed: ", crouch_speed)
	print("=========================")

	if profile:
		speed_base = profile.walk_speed
		print("PROFILE ACTIVO: walk_speed = ", profile.walk_speed)
		max_stamina = profile.max_stamina if "max_stamina" in profile else 100.0
		stamina = max_stamina

func _input(event):
	# La cámara con ratón solo aplica a un jugador real; un bot no la usa.
	if not movement_input.uses_device_input:
		return
	if event.is_action_pressed("free_cam") and not event.is_echo():
		_toggle_orbit_camera()
		return

	# --- CÁMARA ---
	if event is InputEventMouseMotion:
		if orbit_camera_active:
			camera_mount.rotation.y = wrapf(camera_mount.rotation.y - event.relative.x * mouse_sensitivity, -PI, PI)
		elif not is_ledge_hanging and not is_ledge_climbing:
			var yaw := -float(event.relative.x) * mouse_sensitivity
			rotate_y(yaw)
			_turn_in_place.add_yaw(yaw)
		camera_mount.rotation.x = clampf(camera_mount.rotation.x - event.relative.y * mouse_sensitivity, -1.2, 1.2)

# Acciones de movimiento: llegan de MovementInput (teclado, bot...), no del InputEvent.
func _on_action_pressed(action: StringName) -> void:
	if is_hard_landing:
		return
	if action == &"use":
		_ledge_use_requested = not is_ledge_climbing and (is_ledge_hanging or not is_on_floor())
		return

	if is_ledge_hanging or is_ledge_climbing:
		if action == &"move_back" and not is_ledge_climbing:
			_ledge_drop_requested = true
		return

	if action in DODGE_DIRECTIONS:
		_register_dodge_tap(action)
		return
	if action in [&"jump", &"prone", &"crouch"]:
		_queued_dodge = &""
		_dodge_tap = &""
		if is_dodging and action == &"jump":
			return

	# --- DASH (doble W, ignorando la repetición al mantener la tecla) ---
	if action == &"move_forward":
		_dodge_tap = &""
		var current_time = Time.get_ticks_msec() / 1000.0

		if current_time - last_forward_tap < double_tap_window and dash_cooldown <= 0 and not is_dashing:
			start_dash()

		last_forward_tap = current_time

	# Espacio + Z en cualquier orden, incluso si se pulsan con una breve separación.
	var jump_pressed: bool = action == &"jump"
	var prone_pressed: bool = action == &"prone"
	# Tumbado tras una zambullida: Espacio solo levanta (sin saltar ni encadenar otra zambullida).
	if jump_pressed and _prone_locked and not is_diving:
		if is_on_floor():
			_stand_up_from_prone()
		return
	if jump_pressed or prone_pressed:
		var press_time := Time.get_ticks_msec()
		if jump_pressed:
			_last_jump_press_msec = press_time
		if prone_pressed:
			_last_prone_press_msec = press_time
		var combo_active: bool = (jump_pressed and (movement_input.is_held(&"prone") or press_time - _last_prone_press_msec <= DIVE_COMBO_WINDOW_MSEC)) or (prone_pressed and (movement_input.is_held(&"jump") or press_time - _last_jump_press_msec <= DIVE_COMBO_WINDOW_MSEC))
		if combo_active and _start_dive():
			return
		# Z durante un salto (p. ej. corriendo y saltando): lanzarse sin exigir Espacio a la vez.
		if prone_pressed and not is_on_floor() and not is_prone and _start_dive():
			return

	# --- CROUCH ---
	if action == &"crouch" and not is_prone and not is_diving:
		wants_uncrouch = false
		if is_rolling:
			return
		var input_dir := movement_input.get_move_vector()
		var keeps_sprinting_forward := movement_input.is_held(&"sprint") and input_dir.y < -0.3
		# El slide nace al pulsar C tras esprintar de pie y soltar Shift o el avance.
		var can_slide := not is_crouching and is_on_floor() and not is_dashing and _recent_sprint_time > 0.0 and not keeps_sprinting_forward
		is_crouching = true
		apply_crouch(true)
		if not is_on_floor():
			if velocity.y < 0.0:
				_landing_roll_time_left = landing_roll_window
			if _air_flip_takeoff != Vector2.ZERO:
				_air_flip_request = input_dir if input_dir.length() > 0.3 else _air_flip_takeoff
		elif can_slide:
			_start_slide()

	# Los saltos en el aire se resuelven en física para consultar la pared.
	if action == &"jump" and not is_diving:
		if is_on_floor():
			try_bunny_hop()
		else:
			_air_jump_requested = true

func _on_action_released(action: StringName) -> void:
	if is_hard_landing or is_ledge_hanging or is_ledge_climbing:
		return
	if action == &"crouch" and not is_prone and not is_diving:
		if is_sliding or is_rolling or is_air_flipping:
			wants_uncrouch = true
		elif can_uncrouch():
			wants_uncrouch = false
			is_crouching = false
			apply_crouch(false)
		else:
			wants_uncrouch = true

func _toggle_orbit_camera() -> void:
	orbit_camera_active = not orbit_camera_active
	if _orbit_return_tween and _orbit_return_tween.is_valid():
		_orbit_return_tween.kill()
	if not orbit_camera_active:
		# Volver suavemente a la vista alineada con el personaje.
		_orbit_return_tween = create_tween().set_trans(Tween.TRANS_SINE)
		_orbit_return_tween.tween_property(camera_mount, "rotation:y", 0.0, 0.2)

func _can_dodge() -> bool:
	return not (is_crouching or is_prone or is_diving or is_rolling or is_sliding or is_charging
		or is_air_flipping or is_ledge_hanging or is_ledge_climbing or is_hard_landing)

func _register_dodge_tap(action: StringName) -> void:
	if not _can_dodge() or (is_dashing and not is_dodging):
		_dodge_tap = &""
		return
	if action != _dodge_tap or _dodge_tap_left <= 0.0:
		_dodge_tap = action
		_dodge_tap_left = double_tap_window
		return
	# Consumir el par completo evita que un tercer toque vuelva a disparar la esquiva.
	_dodge_tap = &""
	# El primer toque puede hacerse en el aire. Solo otra esquiva admite anticipar el segundo.
	if (is_dodging and dash_timer <= dodge_buffer) or (not is_dodging and is_on_floor()):
		_queued_dodge = action

func _start_dodge(action: StringName, delta: float) -> void:
	if not _spend_stamina(dodge_stamina_cost):
		return
	# El segundo toque manda incluso si se mantiene otra dirección o se gira el ratón.
	var direction: Vector3 = global_basis * DODGE_DIRECTIONS[action]
	velocity = direction.slide(Vector3.UP).normalized() * dodge_speed
	# El primer paso sale del suelo sin gravedad. Ajustar el arco al paso de física.
	velocity.y = maxf(-get_gravity().y, 0.0) * maxf(dodge_duration - delta, 0.0) * 0.5
	_dodge_action = action
	if animation_player and active_model_animation == "runtime/dodge_" + action.trim_prefix("move_"):
		# Si se configura recuperación cero puede repetirse el mismo clip sin pasar por idle.
		animation_player.seek(0.0, false)
	is_dashing = true
	dash_timer = dodge_duration
	_recent_sprint_time = 0.0
	_recent_sprint_input_time = 0.0
	_air_flip_takeoff = Vector2.ZERO
	_is_running_step_jump = false
	_clear_bhop_for_dash()

func _clear_bhop_for_dash() -> void:
	bhop_speed_bonus = 0.0
	bhop_chain_count = 0
	bhop_window_active = false
	_bhop_landing_queued = false
	_sprint_jump_pending = false
	_jedi_bound_started = false
	_jedi_visual_hold = 0.0

func _finish_dodge() -> void:
	# Evitar que el frenado gradual prolongue el impulso al caminar o correr.
	var exit_speed := 0.0
	if not movement_input.get_move_vector().is_zero_approx():
		exit_speed = speed_run if movement_input.is_held(&"sprint") else speed_base
	var horizontal := Vector2(velocity.x, velocity.z).limit_length(exit_speed)
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	_dodge_recovery_left = dodge_recovery

func _update_dash(delta: float) -> void:
	dash_cooldown = maxf(0.0, dash_cooldown - delta)
	_dodge_tap_left = maxf(0.0, _dodge_tap_left - delta)
	_dodge_recovery_left = maxf(0.0, _dodge_recovery_left - delta)
	if is_dashing and is_zero_approx(dash_timer):
		if is_dodging:
			_finish_dodge()
		is_dashing = false
	if _queued_dodge != &"" and not is_dashing and is_zero_approx(_dodge_recovery_left):
		if is_on_floor() and _can_dodge():
			_start_dodge(_queued_dodge, delta)
		_queued_dodge = &""
	dash_timer = maxf(0.0, dash_timer - delta)

func start_dash():
	# Guarda: si no estamos en el suelo, no hacemos nada
	if not is_on_floor() or is_prone or is_diving:
		return
	_stop_slide()
	_stop_roll()
	_stop_air_flip()
	_is_running_step_jump = false

	_queued_dodge = &""
	_dodge_action = &""
	is_dashing = true
	dash_timer = dash_duration
	dash_cooldown = dash_cooldown_max

	_clear_bhop_for_dash()

	var input_dir = movement_input.get_move_vector()
	var dir = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	if dir == Vector3.ZERO:
		dir = -transform.basis.z

	velocity.x = dir.x * dash_speed
	velocity.z = dir.z * dash_speed
	velocity.y = 0  # Dash puramente horizontal en el suelo

func _start_dive() -> bool:
	if is_diving or dive_cooldown > 0.0 or is_sliding or is_rolling:
		return false
	var was_grounded := is_on_floor()
	var vertical_speed := velocity.y
	# Lanzarse hacia donde ya se iba: la velocidad actual manda; el input solo si casi no hay movimiento.
	var horizontal_velocity := Vector3(velocity.x, 0.0, velocity.z)
	var input_dir := movement_input.get_move_vector()
	var direction := Vector3.ZERO
	if horizontal_velocity.length() > speed_base * 0.5:
		direction = horizontal_velocity.normalized()
	else:
		direction = (global_basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	if direction == Vector3.ZERO:
		direction = -global_basis.z.normalized()
	# Conservar el impulso de la carrera o del bhop si supera la velocidad base de la zambullida.
	var launch_speed := dive_speed if is_dodging else clampf(horizontal_velocity.length(), dive_speed, maxf(dive_speed, bhop_max_speed))
	# El salto lanzado también puede interrumpir el impulso del doble toque de W.
	is_dashing = false
	dash_timer = 0.0
	_stop_air_flip()
	_is_running_step_jump = false
	is_diving = true
	_landing_roll_time_left = 0.0
	dive_cooldown = dive_cooldown_max
	_dive_elapsed = 0.0
	_last_jump_press_msec = -1000000
	_last_prone_press_msec = -1000000
	is_prone = true
	is_crouching = false
	wants_uncrouch = false
	is_charging = false
	is_crouch_jumping = false
	jump_charge = 0.0
	bhop_speed_bonus = 0.0
	bhop_chain_count = 0
	_bhop_landing_queued = false
	_jedi_bound_started = false
	_jedi_visual_hold = 0.0
	# El cuerpo vuela con la cabeza hacia el lanzamiento; el clip depende de hacia dónde mira el jugador.
	_dive_body_yaw = atan2(-direction.x, -direction.z)
	_dive_lie_active = true
	_dive_lying_clip = _lying_clip_for_view("")
	_dive_flight_clip = {"prone": "dive", "prone_side_left": "dive_side_left", "prone_side_right": "dive_side_right", "prone_supine": "dive_back"}[_dive_lying_clip]
	velocity = direction * launch_speed
	velocity.y = dive_upward_force if was_grounded else maxf(vertical_speed, dive_air_upward_force)
	_apply_stance(prone_height, prone_height * 0.5, 0.9)
	return true

func _finish_dive() -> void:
	is_diving = false
	is_prone = true
	_prone_locked = true
	var horizontal_velocity := Vector2(velocity.x, velocity.z).limit_length(prone_speed)
	velocity.x = horizontal_velocity.x
	velocity.z = horizontal_velocity.y
	_apply_stance(prone_height, prone_height * 0.5, 0.55)

# Ángulo entre la mirada (yaw del jugador) y el cuerpo tumbado. Positivo = mira a la izquierda del cuerpo.
func _dive_view_angle() -> float:
	return rad_to_deg(wrapf(rotation.y - _dive_body_yaw, -PI, PI))

# Mirar al frente: boca abajo; a la izquierda: sobre el hombro derecho; a la derecha: sobre el izquierdo;
# hacia atrás: boca arriba. La pose actual se mantiene dentro del margen de histéresis.
func _lying_clip_for_view(current: String) -> String:
	var angle := _dive_view_angle()
	var magnitude := absf(angle)
	var side_limit := dive_side_angle
	var back_limit := dive_back_angle
	match current:
		"prone":
			side_limit += dive_pose_hysteresis
		"prone_side_left", "prone_side_right":
			side_limit -= dive_pose_hysteresis
			back_limit += dive_pose_hysteresis
		"prone_supine":
			back_limit -= dive_pose_hysteresis
	if magnitude >= back_limit:
		return "prone_supine"
	if magnitude >= side_limit:
		return "prone_side_right" if angle > 0.0 else "prone_side_left"
	return "prone"

# Mantener el modelo en la dirección del lanzamiento aunque el jugador gire la cámara.
func _update_dive_body_yaw(delta: float) -> void:
	if not is_diving:
		var moving := movement_input.get_move_vector() != Vector2.ZERO
		# Levantarse o arrastrarse orienta el cuerpo con la cámara.
		if not is_prone or moving:
			_dive_lie_active = false
		elif not _dive_lie_active and is_on_floor():
			# Quieto en prone (con o sin zambullida): el cuerpo queda fijo donde está y
			# mirar alrededor lo hace girar sobre los hombros en vez de rotar todo el cuerpo.
			_dive_lie_active = true
			_dive_body_yaw = wrapf(rotation.y + visuals.rotation.y, -PI, PI)
			_dive_lying_clip = "prone"
	if _dive_lie_active:
		visuals.rotation.y = wrapf(_dive_body_yaw - rotation.y, -PI, PI)
	elif _wall_jump_animation_remaining > 0.0 and not is_crouching and not is_prone:
		visuals.rotation.y = wrapf(_wall_jump_model_yaw - rotation.y, -PI, PI)
	elif visuals.rotation.y != 0.0:
		visuals.rotation.y = lerp_angle(visuals.rotation.y, 0.0, 1.0 - exp(-10.0 * delta))
		if absf(visuals.rotation.y) < 0.002:
			visuals.rotation.y = 0.0

func _physics_process(delta):
	# Timers
	_update_dash(delta)
	if dive_cooldown > 0: dive_cooldown -= delta
	if jump_cooldown > 0: jump_cooldown -= delta
	_update_recent_sprint(delta)

	# Stamina recovery
	if stamina_recover_timer > 0:
		stamina_recover_timer -= delta
	else:
		var recover_multiplier := running_stamina_recover_multiplier if _is_running_for_stamina_recovery() else 1.0
		stamina = minf(stamina + stamina_recover_rate * recover_multiplier * delta, max_stamina)

	if _update_hard_landing(delta):
		update_animation_parameters(delta)
		return

	_wall_jump_control_remaining = maxf(_wall_jump_control_remaining - delta, 0.0)
	_wall_jump_animation_remaining = maxf(_wall_jump_animation_remaining - delta, 0.0)
	var air_jump_requested := _air_jump_requested
	_air_jump_requested = false
	if _update_ledge_grab(delta):
		update_animation_parameters(delta)
		return
	if air_jump_requested and not _try_wall_jump():
		# Conserva el salto anticipado de bunny hop si no hay pared disponible.
		try_bunny_hop()

	if _air_flip_request != Vector2.ZERO:
		_start_air_flip(_air_flip_request)
		_air_flip_request = Vector2.ZERO

	# Gravedad
	if not is_on_floor():
		velocity += get_gravity() * delta
	if is_diving:
		_dive_elapsed += delta
		if _dive_elapsed > dive_duration:
			velocity.x = move_toward(velocity.x, 0.0, dive_speed * delta)
			velocity.z = move_toward(velocity.z, 0.0, dive_speed * delta)

	_update_prone_state()
	_update_slide_state(delta)
	_update_roll_state(delta)
	_update_air_flip_state(delta)
	_update_slope(delta)

	# Si queríamos levantarnos y ahora hay espacio
	if wants_uncrouch and is_crouching and not is_sliding and not is_rolling and not is_air_flipping and can_uncrouch():
		is_crouching = false
		wants_uncrouch = false
		apply_crouch(false)
		if not is_on_floor() and is_crouch_jumping:
			velocity.y += crouch_jump_boost
			is_crouch_jumping = false

	# Estados y movimiento
	handle_states(delta)
	handle_jump_charge(delta)
	# handle_movement_logic(delta)
	if not is_dashing and not is_diving and _wall_jump_control_remaining <= 0.0:
		handle_movement_logic(delta)

	# Limitar velocidad horizontal máxima para evitar salir disparado (excepto durante dash)
	if not is_dashing and not is_diving:
		var h_vel = Vector2(velocity.x, velocity.z)
		if h_vel.length() > bhop_max_speed:
			h_vel = h_vel.normalized() * bhop_max_speed
			velocity.x = h_vel.x
			velocity.z = h_vel.y

	# move_and_slide borra la velocidad vertical al tocar el suelo.
	var falling_speed := -velocity.dot(up_direction) if not is_on_floor() else 0.0
	move_and_slide()
	# Al terminar el arco puede quedar el margen de colisión entre los pies y el suelo.
	# Resolver ese contacto ahora para que no abra una ventana de bhop un paso después.
	if is_dodging and is_zero_approx(dash_timer) and not is_on_floor() and velocity.y <= 0.0:
		apply_floor_snap()
		if is_on_floor():
			velocity.y = 0.0
	if is_on_floor():
		_ledge_reach_remaining = 0.0
		_wall_jump_animation_remaining = 0.0
		_wall_jump_control_remaining = 0.0
		_last_wall_jump_normal = Vector3.ZERO
	if is_diving and is_on_floor():
		_finish_dive()
	if _jedi_bound_started and not is_on_floor():
		_jedi_bound_elapsed += delta
	if _is_running_step_jump and not is_on_floor():
		_running_step_elapsed += delta
		if _running_step_elapsed > _running_step_duration + 0.25:
			_is_running_step_jump = false
	# Se usa el contacto de este mismo paso físico, no el del paso anterior.
	handle_landing_detection(delta)
	_try_hard_landing(falling_speed)
	_landing_roll_time_left = 0.0 if is_on_floor() else maxf(0.0, _landing_roll_time_left - delta)
	if _bhop_landing_queued and is_on_floor():
		_bhop_landing_queued = false
		if bhop_enabled and bhop_window_active and movement_input.is_held(&"sprint") and not is_crouching and not is_prone and not is_dashing and stamina >= bhop_stamina_cost:
			if movement_input.is_held(&"jump"):
				# Espacio sigue pulsado al aterrizar: puede ser una carga; se decide al soltar.
				_begin_sprint_jump_pending(_bhop_queued_timing)
			else:
				execute_bunny_hop(_bhop_queued_timing)
	handle_box_pushing()
	update_animation_parameters(delta)

# =============================================================================
# SALTO DE PARED
# =============================================================================

func _try_wall_jump() -> bool:
	if is_on_floor() or is_diving or is_prone or is_crouching or is_dashing or is_air_flipping:
		return false
	if _wall_jump_control_remaining > 0.0 or (_stance_tween and _stance_tween.is_running()):
		return false
	var wall := _find_wall_jump_surface()
	if wall.is_empty():
		return false
	if not _spend_stamina(jump_stamina_cost):
		return false

	_last_wall_jump_normal = wall.normal
	_last_wall_jump_point = wall.position
	var away := Vector3(_last_wall_jump_normal.x, 0.0, _last_wall_jump_normal.z).normalized()
	var input_direction := movement_input.get_move_vector()
	# Mide la dirección de entrada contra la cara real, aunque el personaje esté de lado.
	var world_input := global_basis.x.normalized() * input_direction.x + global_basis.z.normalized() * input_direction.y
	var jump_straight_up := world_input.dot(away) < -0.5
	var incoming := Vector3(velocity.x, 0.0, velocity.z)
	_reset_air_movement()
	_ledge_reach_remaining = 0.0
	velocity = Vector3.UP * wall_jump_up_speed
	_wall_jump_control_remaining = WALL_JUMP_CONTROL_LOCK
	_wall_jump_model_yaw = rotation.y

	if jump_straight_up:
		_wall_jump_clip = "wall_jump_up"
		_wall_jump_animation_remaining = CHARACTER_POSES.get_animation("jump").length
		return true

	var tangent := (incoming.slide(away) * 0.5).limit_length(wall_jump_push_speed * 0.5)
	velocity += away * wall_jump_push_speed + tangent
	var wall_direction := global_basis.inverse() * -away
	if absf(wall_direction.x) > absf(wall_direction.z):
		_wall_jump_clip = "wall_jump_left" if wall_direction.x < 0.0 else "wall_jump_right"
	else:
		_wall_jump_clip = "wall_jump_front" if wall_direction.z < 0.0 else "wall_jump_back"
	_wall_jump_animation_remaining = WALL_JUMP_POSES.get_animation(_wall_jump_clip).length
	return true

func _find_wall_jump_surface() -> Dictionary:
	var origin: Vector3 = collision_shape.global_position
	var radius: float = collision_shape.shape.radius * global_basis.x.length()
	var reach := radius + wall_jump_reach
	var nearest := {}
	var nearest_distance := INF

	# Busca alrededor del torso para que funcione de lado sin girar la cámara.
	for index in range(8):
		var angle := TAU * index / 8.0
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var hit := _cast_movement_ray(origin, origin + direction * reach)
		if hit.is_empty() or not _is_static_traversal_surface(hit.collider):
			continue
		var normal: Vector3 = hit.normal
		var point: Vector3 = hit.position
		if absf(normal.y) > 0.14:
			continue
		# La misma cara no da otro impulso aunque esté formada por varios cuerpos.
		if normal.dot(_last_wall_jump_normal) > 0.95 and absf(_last_wall_jump_normal.dot(point - _last_wall_jump_point)) < 0.25:
			continue
		var distance := origin.distance_squared_to(point)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = hit
	return nearest

# =============================================================================
# AGARRE DE BORDES
# =============================================================================

func _update_ledge_grab(delta: float) -> bool:
	_ledge_reach_remaining = maxf(_ledge_reach_remaining - delta, 0.0)
	var use_requested := _ledge_use_requested
	_ledge_use_requested = false
	if is_ledge_climbing:
		_update_ledge_climb(delta)
		return true
	if not is_ledge_hanging:
		if not use_requested or not _can_attempt_ledge_grab():
			return false
		if _try_grab_ledge():
			_ledge_reach_remaining = 0.0
			return true
		if _ledge_reach_remaining <= 0.0 and animation_player and animation_player.has_animation("runtime/ledge_reach"):
			_ledge_reach_remaining = animation_player.get_animation("runtime/ledge_reach").length
		return false
	_ledge_hang_time += delta

	if _ledge_drop_requested or not is_instance_valid(_ledge_wall):
		_ledge_drop_requested = false
		_ledge_wall = null
		is_ledge_hanging = false
		return false

	if use_requested:
		_try_climb_ledge()
	return true

func _can_attempt_ledge_grab() -> bool:
	if is_on_floor() or is_dashing or is_diving or is_crouching or is_prone or is_air_flipping:
		return false
	return not (_stance_tween and _stance_tween.is_running())

func _try_grab_ledge() -> bool:
	var shape := collision_shape.shape as CylinderShape3D
	var height := shape.height * global_basis.y.length()
	var radius := shape.radius * global_basis.x.length()
	var ledge := _find_ledge(radius, height * 0.55, height * 1.125)
	if not ledge.is_empty() and _try_hang_from_ledge(ledge, radius):
		return true

	# Los escalones bajos necesitan un sondeo cerca de los pies y una subida directa.
	var low_max_height := height * 0.90
	if ledge.is_empty():
		ledge = _find_ledge(radius, maxf(LEDGE_CLEARANCE * 1.5, height * 0.04), low_max_height)
	if ledge.is_empty():
		return false
	var edge: Vector3 = ledge.edge
	if edge.y - global_position.y > low_max_height:
		return false
	var wall: Node3D = ledge.wall
	var normal: Vector3 = ledge.normal
	var landing := _ledge_landing_position(edge, normal, radius)
	if not _has_ledge_climb_clearance(landing, wall):
		return false

	_ledge_wall = wall
	global_rotation.y = atan2(normal.x, normal.z)
	_reset_air_movement()
	_start_ledge_climb(landing, LOW_LEDGE_CLIMB_DURATION)
	return true

func _find_ledge(radius: float, min_height: float, max_height: float) -> Dictionary:
	var forward := -global_basis.z.normalized()
	var probe := global_position + Vector3.UP * (min_height - LEDGE_CLEARANCE)
	var wall_hit := _cast_movement_ray(probe, probe + forward * (radius + ledge_grab_reach))
	if wall_hit.is_empty():
		return {}

	var wall := wall_hit.collider as Node3D
	if not _is_static_traversal_surface(wall):
		return {}
	var normal: Vector3 = wall_hit.normal
	if absf(normal.y) > 0.15 or normal.dot(-forward) < 0.65:
		return {}
	normal.y = 0.0
	normal = normal.normalized()

	# La cara superior debe pertenecer a la pared que tocó el rayo frontal.
	var top_sample: Vector3 = wall_hit.position - normal * 0.10
	top_sample.y = global_position.y + max_height + LEDGE_CLEARANCE
	var top_end := top_sample
	top_end.y = global_position.y + min_height
	var top_hit := _cast_movement_ray(top_sample, top_end)
	if top_hit.is_empty() or top_hit.collider != wall or top_hit.normal.y < 0.94:
		return {}
	var edge: Vector3 = wall_hit.position
	edge.y = top_hit.position.y
	if edge.y - global_position.y > max_height:
		return {}

	return {"wall": wall, "edge": edge, "normal": normal}

func _try_hang_from_ledge(ledge: Dictionary, radius: float) -> bool:
	var edge: Vector3 = ledge.edge
	var normal: Vector3 = ledge.normal
	var hang_position := edge + normal * (radius + LEDGE_CLEARANCE)
	hang_position.y = edge.y - LEDGE_HANG_DEPTH * global_basis.y.length()
	if test_move(global_transform, hang_position - global_position):
		return false

	global_position = hang_position
	global_rotation.y = atan2(normal.x, normal.z)
	_ledge_wall = ledge.wall
	_ledge_edge = edge
	_ledge_normal = normal
	is_ledge_hanging = true
	_ledge_hang_time = 0.0
	_reset_air_movement()
	return true

func _reset_air_movement() -> void:
	velocity = Vector3.ZERO
	_landing_roll_time_left = 0.0
	_wall_jump_control_remaining = 0.0
	_wall_jump_animation_remaining = 0.0
	_jedi_visual_hold = 0.0
	was_in_air = true
	is_charging = false
	jump_charge = 0.0
	is_crouch_jumping = false
	_sprint_jump_pending = false
	_bhop_landing_queued = false
	bhop_window_active = false
	bhop_speed_bonus = 0.0
	bhop_chain_count = 0
	_jedi_bound_started = false
	_stop_air_flip()
	_is_running_step_jump = false
	_recent_sprint_time = 0.0
	_recent_sprint_input_time = 0.0

func _try_climb_ledge() -> void:
	var radius: float = collision_shape.shape.radius * global_basis.x.length()
	var landing := _ledge_landing_position(_ledge_edge, _ledge_normal, radius)
	if not _has_ledge_climb_clearance(landing, _ledge_wall):
		return

	if animation_player and animation_player.has_animation("runtime/ledge_climb"):
		_start_ledge_climb(landing, animation_player.get_animation("runtime/ledge_climb").length)
	else:
		_finish_ledge_climb(landing)

func _ledge_landing_position(edge: Vector3, normal: Vector3, radius: float) -> Vector3:
	return edge - normal * (radius + LEDGE_CLEARANCE) + Vector3.UP * LEDGE_CLEARANCE

func _has_ledge_climb_clearance(landing: Vector3, wall: Node3D) -> bool:
	var support := _cast_movement_ray(landing, landing - Vector3.UP * LEDGE_CLEARANCE * 3.0)
	if support.is_empty() or support.collider != wall or support.normal.y < 0.94:
		return false

	# Comprueba todo el volumen del personaje al subir y al pasar sobre la repisa.
	var raised := global_transform
	raised.origin.y = landing.y
	if test_move(global_transform, raised.origin - global_position):
		return false
	return not test_move(raised, landing - raised.origin)

func _start_ledge_climb(landing: Vector3, duration: float) -> void:
	_ledge_drop_requested = false
	_ledge_climb_from = global_position
	_ledge_climb_to = landing
	_ledge_climb_elapsed = 0.0
	_ledge_climb_duration = duration
	is_ledge_climbing = true

func _update_ledge_climb(delta: float) -> void:
	_ledge_climb_elapsed += delta
	var p := clampf(_ledge_climb_elapsed / maxf(_ledge_climb_duration, 0.01), 0.0, 1.0)
	var travel := _ledge_climb_to - _ledge_climb_from
	var horizontal := Vector3(travel.x, 0.0, travel.z)
	if is_ledge_hanging:
		# Estas curvas coinciden con ledge_climb_body() en el generador de la animación.
		global_position = _ledge_climb_from + horizontal * smoothstep(0.45, 1.0, p) + Vector3.UP * travel.y * smoothstep(0.0, 0.8, p)
	else:
		# Pasa hacia delante cuando los pies ya están por encima del escalón.
		var next_position := _ledge_climb_from + Vector3.UP * travel.y * smoothstep(0.0, 0.55, p) + horizontal * smoothstep(0.55, 1.0, p)
		if not is_instance_valid(_ledge_wall) or move_and_collide(next_position - global_position):
			_ledge_wall = null
			is_ledge_climbing = false
			return

	if p >= 1.0:
		_finish_ledge_climb(_ledge_climb_to)

func _finish_ledge_climb(landing: Vector3) -> void:
	global_position = landing
	velocity = Vector3.ZERO
	_ledge_wall = null
	is_ledge_hanging = false
	is_ledge_climbing = false
	was_in_air = false
	apply_floor_snap()
	if is_on_floor():
		_last_wall_jump_normal = Vector3.ZERO

func _is_static_traversal_surface(collider: Object) -> bool:
	return (collider is StaticBody3D or collider is CSGShape3D) and not collider is AnimatableBody3D

func _cast_movement_ray(from: Vector3, to: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(from, to, collision_mask, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray)

# =============================================================================
# BUNNY HOP SYSTEM
# =============================================================================

func handle_landing_detection(delta):
	# Detectar transición AIRE → SUELO
	var is_in_air = not is_on_floor()

	if was_in_air and not is_in_air:
		# Aterrizar de una esquiva no cuenta como salto para el bunny hop.
		time_since_landed = 0.0
		bhop_window_active = not is_dodging and _dodge_recovery_left <= 0.0
		_stop_air_flip()
		_is_running_step_jump = false
	elif is_in_air:
		bhop_window_active = false

	if is_on_floor():
		if velocity.y <= 0.0:
			_is_running_step_jump = false
			_air_flip_takeoff = Vector2.ZERO
		time_since_landed += delta

		# La ventana se cierra después del timing "good"
		if time_since_landed > bhop_window_good:
			bhop_window_active = false

			# Si estamos en el suelo y no hacemos bhop, perdemos momentum
			if bhop_speed_bonus > 0 and not _sprint_jump_pending:
				bhop_speed_bonus = move_toward(bhop_speed_bonus, 0.0, bhop_momentum_decay * delta)
				if bhop_speed_bonus < 0.5:
					bhop_speed_bonus = 0.0
					bhop_chain_count = 0

	was_in_air = is_in_air

func try_bunny_hop():
	if is_diving or is_prone or movement_input.is_held(&"prone"):
		return
	# Bunny Hop requiere: Shift presionado + timing correcto + stamina + no agachado
	var is_sprint_held = movement_input.is_held(&"sprint")

	if not bhop_enabled or is_crouching or not is_sprint_held:
		# No intentamos bhop, salto normal/carga
		handle_normal_jump_start()
		return

	if stamina < bhop_stamina_cost:
		# Sin stamina: salto normal sin boost
		handle_normal_jump_start()
		return
	# La pulsación en el último instante del vuelo queda preparada para el contacto.
	if not is_on_floor():
		var time_to_land := _time_until_landing(bhop_prelanding_window)
		if time_to_land <= bhop_prelanding_window:
			_bhop_landing_queued = true
			_bhop_queued_timing = "perfect" if time_to_land <= bhop_prelanding_window * 0.5 else "good"
			return

	# Evaluar timing
	var timing = get_bhop_timing()

	if timing == "perfect" or timing == "good":
		# Bunny hop válido: se ejecuta al soltar Espacio si fue un toque; si se mantiene, es un salto cargado.
		_begin_sprint_jump_pending(timing)
	else:
		# Timing fallido: salto normal, rompemos cadena
		bhop_speed_bonus = 0.0
		bhop_chain_count = 0
		handle_normal_jump_start()

func _begin_sprint_jump_pending(timing: String) -> void:
	_sprint_jump_pending = true
	_sprint_jump_timing = timing
	handle_normal_jump_start()

func _time_until_landing(window: float, include_ascent: bool = false) -> float:
	if is_on_floor() or (velocity.y >= 0.0 and not include_ascent):
		return INF
	var gravity_strength := -get_gravity().y
	if gravity_strength <= 0.0:
		return INF
	var fall_distance := -velocity.y * window + 0.5 * gravity_strength * window * window
	if fall_distance <= 0.0:
		return INF
	var landing_offset := Vector3(velocity.x, 0.0, velocity.z) * window
	var from := global_position + landing_offset + Vector3.UP * 0.1
	var to := global_position + landing_offset + Vector3.DOWN * (fall_distance + 0.1)
	var query := PhysicsRayQueryParameters3D.create(from, to, collision_mask)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or hit.normal.dot(Vector3.UP) < cos(floor_max_angle):
		return INF
	var height: float = global_position.y - float(hit.position.y)
	if height < -0.03:
		return INF
	return (velocity.y + sqrt(velocity.y * velocity.y + 2.0 * gravity_strength * maxf(height, 0.0))) / gravity_strength

func get_bhop_timing() -> String:
	if not is_on_floor() or not bhop_window_active:
		return "miss"
	if time_since_landed <= bhop_window_perfect:
		return "perfect"
	if time_since_landed <= bhop_window_good:
		return "good"
	return "miss"

func execute_bunny_hop(timing: String):
	if not _spend_stamina(bhop_stamina_cost):
		return
	bhop_window_active = false
	_bhop_landing_queued = false

	# La cadena SIEMPRE sube si el timing fue bueno
	bhop_chain_count += 1

	# --- BONUS DE VELOCIDAD: solo hacia adelante ---
	var input_dir = movement_input.get_move_vector()
	var forward_amount = -input_dir.y

	var boost = bhop_speed_increment
	if timing == "perfect":
		boost *= bhop_perfect_timing_multiplier

	var bonus_to_add = 0.0
	var had_bonus_before = bhop_speed_bonus > 0  # Guardamos si teníamos bonus antes

	if forward_amount > bhop_forward_threshold_full:
		bonus_to_add = boost
	elif forward_amount > bhop_forward_threshold_partial:
		bonus_to_add = boost * bhop_partial_boost_factor
	else:
		# Lateral o atrás: resetear bonus
		bonus_to_add = 0.0
		bhop_speed_bonus = 0.0

	var base_bhop_speed = speed_run if movement_input.is_held(&"sprint") else speed_base
	if bonus_to_add > 0:
		bhop_speed_bonus = min(bhop_speed_bonus + bonus_to_add, max(0.0, bhop_max_speed - base_bhop_speed))

	# --- DIRECCIÓN DEL SALTO ---
	var move_dir = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	if move_dir == Vector3.ZERO:
		move_dir = -transform.basis.z

	var target_speed = base_bhop_speed
	if forward_amount > bhop_forward_threshold_partial:
		target_speed += bhop_speed_bonus
	target_speed = min(target_speed, bhop_max_speed)

	velocity.x = move_dir.x * target_speed
	velocity.z = move_dir.z * target_speed
	velocity.y = jump_base_force * 0.85
	var sprint_jump: bool = movement_input.is_held(&"sprint") and input_dir.length() > 0.3 and target_speed > speed_base * 1.3
	_air_flip_takeoff = input_dir if sprint_jump else Vector2.ZERO
	if sprint_jump and forward_amount > bhop_forward_threshold_partial and bhop_chain_count < bhop_min_chain_for_boost:
		_start_running_step_jump()
	else:
		_is_running_step_jump = false
	_jedi_bound_started = true
	_jedi_bound_start_phase = 0.0 if bhop_chain_count % 2 == 0 else 0.5
	_jedi_bound_elapsed = 0.0
	_jedi_bound_air_duration = maxf(0.15, 2.0 * velocity.y / maxf(-get_gravity().y, 0.01))

	# --- FEEDBACK: solo si hay bonus real ---
	# Si acumulamos bonus nuevo O ya teníamos bonus y seguimos yendo adelante/diagonal
	if bonus_to_add > 0 or (had_bonus_before and forward_amount > bhop_forward_threshold_partial):
		play_bhop_feedback(timing)

	is_crouch_jumping = false

func play_bhop_feedback(timing: String):
	if timing == "perfect" and player_camera != null:
		if _camera_fov_tween and _camera_fov_tween.is_valid():
			_camera_fov_tween.kill()
		_camera_fov_tween = create_tween()
		var boost_fov: float = _base_camera_fov + 10.0 + minf(bhop_chain_count * 2.0, 10.0)
		_camera_fov_tween.tween_property(player_camera, "fov", boost_fov, 0.1)
		_camera_fov_tween.tween_property(player_camera, "fov", _base_camera_fov, 0.3)

	if camera_mount != null:
		var cam_bump = create_tween()
		var start_y = camera_mount.position.y
		var target_y = 1.5 if not is_crouching else 1.2

		cam_bump.tween_property(camera_mount, "position:y", start_y - 0.1, 0.05)
		cam_bump.tween_property(camera_mount, "position:y", target_y, 0.1)  # ← DESCOMENTA ESTA

# =============================================================================
# SALTO NORMAL / CARGA (Prototype)
# =============================================================================

func handle_normal_jump_start():
	if is_diving or is_prone:
		return
	if is_on_floor() and stamina < jump_stamina_cost:
		return
	_stop_slide()
	_stop_roll()
	_stop_air_flip()
	_is_running_step_jump = false
	# Si estamos en el suelo, iniciar carga (Prototype)
	if is_on_floor():
		if is_crouching:
			# Crouch Jump: saltar agachado
			if not _spend_stamina(jump_stamina_cost):
				return
			is_crouch_jumping = true
			velocity.y = jump_base_force * 0.9
			return

		is_charging = true
		jump_charge = 0.0
		# La anticipación tiene su propio clip, sincronizado con la fuerza acumulada.

func handle_jump_charge(delta):
	if not is_charging:
		_sprint_jump_pending = false
		return

	if is_on_floor() and movement_input.is_held(&"jump"):
		jump_charge += delta * JUMP_CHARGE_RATE
		jump_charge = min(jump_charge, max_jump_charge)
		# Pasado el toque, es un salto cargado: se pierde el impulso del bunny hop.
		if _sprint_jump_pending and jump_charge / JUMP_CHARGE_RATE > sprint_jump_tap_max_time:
			_sprint_jump_pending = false
			bhop_speed_bonus = 0.0
			bhop_chain_count = 0
	elif movement_input.just_released(&"jump") and is_charging:
		if _sprint_jump_pending:
			# Toque corto: ejecutar el salto de sprint / bunny hop.
			_sprint_jump_pending = false
			if movement_input.is_held(&"sprint") and bhop_enabled and not is_crouching and not is_prone and stamina >= bhop_stamina_cost:
				is_charging = false
				jump_charge = 0.0
				execute_bunny_hop(_sprint_jump_timing)
				return
			bhop_speed_bonus = 0.0
			bhop_chain_count = 0
		release_jump_charge()
	else:
		# Si se cancela (ej: caída, stun)
		is_charging = false
		_sprint_jump_pending = false
		jump_charge = 0.0

func release_jump_charge():
	is_charging = false
	var charge_ratio: float = clampf(jump_charge / maxf(max_jump_charge, 0.001), 0.0, 1.0)
	var extra_cost: float = maxf(charged_jump_stamina_cost - jump_stamina_cost, 0.0)
	var charge_cost: float = minf(extra_cost * charge_ratio, maxf(stamina - jump_stamina_cost, 0.0))
	if extra_cost > 0.0:
		charge_ratio = charge_cost / extra_cost
	if not _spend_stamina(jump_stamina_cost + charge_cost):
		jump_charge = 0.0
		return

	# Calcular fuerza
	var force = jump_base_force + (charge_ratio * 3.0)

	# Long jump (si el perfil lo permite)
	var input_dir = movement_input.get_move_vector()
	var is_moving_forward = input_dir.y < -0.5

	var used_long_jump: bool = profile != null and profile.can_long_jump and is_moving_forward and charge_ratio > 0.5
	if used_long_jump:
		var horizontal = profile.long_jump_force * charge_ratio
		var h_vel = Vector3(velocity.x, 0, velocity.z)
		h_vel += -transform.basis.z * horizontal
		h_vel = h_vel.limit_length(speed_base * 2.5)
		velocity.x = h_vel.x
		velocity.z = h_vel.z
		velocity.y = force * 0.6
	else:
		velocity.y = force

	_air_flip_takeoff = _recent_sprint_input if _recent_sprint_input_time > 0.0 else Vector2.ZERO
	if _air_flip_takeoff.y < -0.3 and charge_ratio <= running_tap_jump_max_charge and not used_long_jump:
		_start_running_step_jump()
	else:
		_is_running_step_jump = false
	jump_charge = 0.0

# =============================================================================
# MOVIMIENTO
# =============================================================================

func handle_states(delta):
	# Sprint "clásico" solo si no estamos en bunny hop
	# (El bhop reemplaza al sprint normal)
	if bhop_speed_bonus <= 0 and not is_crouching:
		# Sprint simple manteniendo Shift + adelante (para movimiento base)
		pass  # Opcional: mantener sprint clásico para no-bhop

func handle_movement_logic(delta):
	var input_dir = movement_input.get_move_vector()
	var direction = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	var forward_amount = -input_dir.y
	if is_sliding:
		_slide_speed = move_toward(_slide_speed, crouch_speed, slide_deceleration * delta)
		velocity.x = _slide_direction.x * _slide_speed
		velocity.z = _slide_direction.z * _slide_speed
		return
	if is_rolling:
		# El primer cuarto da impulso aunque el jugador suelte las teclas enseguida.
		if _roll_time_left > roll_duration * 0.75 or _is_crouch_run_input_active():
			_roll_speed = move_toward(_roll_speed, speed_run * crouch_run_speed_factor, ground_acceleration * delta)
		else:
			_roll_speed = move_toward(_roll_speed, crouch_speed, roll_deceleration * delta)
		velocity.x = _roll_direction.x * _roll_speed
		velocity.z = _roll_direction.z * _roll_speed
		return

	# --- PENALIZACIÓN DE BONUS BHOP ---
	if bhop_speed_bonus > 0:
		if forward_amount < bhop_backward_threshold:
			bhop_speed_bonus = move_toward(bhop_speed_bonus, 0.0, bhop_momentum_decay * delta * bhop_penalty_decay_multiplier)
			if bhop_speed_bonus < 0.5:
				bhop_speed_bonus = 0.0
		elif forward_amount < bhop_forward_threshold_partial:
			bhop_speed_bonus = move_toward(bhop_speed_bonus, 0.0, bhop_momentum_decay * delta * bhop_penalty_decay_multiplier)
			if bhop_speed_bonus < 0.5:
				bhop_speed_bonus = 0.0
		elif forward_amount < bhop_forward_threshold_full:
			var target_bonus = bhop_speed_bonus * bhop_partial_target_factor
			bhop_speed_bonus = move_toward(bhop_speed_bonus, target_bonus, bhop_momentum_decay * delta * bhop_partial_decay_multiplier)

	# --- BHOP EN EL AIRE ---
	if bhop_speed_bonus > 0 and not is_on_floor():
		var base_bhop_speed = speed_run if movement_input.is_held(&"sprint") else speed_base
		var target_speed = base_bhop_speed
		if forward_amount > bhop_forward_threshold_partial:
			target_speed += bhop_speed_bonus
		target_speed = min(target_speed, bhop_max_speed)

		if direction != Vector3.ZERO:
			velocity.x = direction.x * target_speed
			velocity.z = direction.z * target_speed
		else:
			velocity.x = move_toward(velocity.x, 0, bhop_momentum_decay * delta)
			velocity.z = move_toward(velocity.z, 0, bhop_momentum_decay * delta)
		return

	# --- MOVIMIENTO EN EL SUELO ---
	var current_speed = speed_base

	if is_prone:
		current_speed = prone_speed
	elif _is_crouch_run_input_active():
		current_speed = speed_run * crouch_run_speed_factor
	elif is_crouching:
		current_speed = crouch_speed
	elif movement_input.is_held(&"sprint") and is_on_floor():
		current_speed = speed_run

	if is_on_floor():
		# El impulso del bunny hop se conserva al aterrizar y decae con bhop_momentum_decay,
		# en vez de caer de golpe a speed_run en cuanto se toca el suelo.
		if bhop_speed_bonus > 0.0 and current_speed >= speed_run and forward_amount > bhop_forward_threshold_partial:
			current_speed = minf(current_speed + bhop_speed_bonus, bhop_max_speed)
		current_speed *= _slope_speed_multiplier()
		if direction:
			# La dirección responde al instante; solo se suaviza la magnitud de la velocidad.
			var h_speed := Vector2(velocity.x, velocity.z).length()
			var new_speed := move_toward(h_speed, current_speed, _speed_change_rate(h_speed, current_speed) * delta)
			velocity.x = direction.x * new_speed
			velocity.z = direction.z * new_speed
		else:
			velocity.x = move_toward(velocity.x, 0, current_speed * ground_deceleration_multiplier * delta)
			velocity.z = move_toward(velocity.z, 0, current_speed * ground_deceleration_multiplier * delta)
	else:
		# Air control normal
		if direction:
			velocity.x = lerp(velocity.x, direction.x * current_speed, air_control * delta * air_control_lerp_multiplier)
			velocity.z = lerp(velocity.z, direction.z * current_speed, air_control * delta * air_control_lerp_multiplier)

# =============================================================================
# CROUCH, PRONE & CROUCH JUMP
# =============================================================================

func _speed_change_rate(current: float, target: float) -> float:
	if target < current:
		return speed_decay_rate
	return ground_acceleration if current < speed_base else sprint_acceleration

func _is_side_sprinting(input_dir: Vector2) -> bool:
	return (absf(input_dir.x) > 0.6 and absf(input_dir.y) < 0.3
		and movement_input.is_held(&"sprint") and get_horizontal_speed() > speed_base * 1.3
		and absf(velocity.dot(global_basis.x.normalized())) > speed_base * 0.8)

func _update_recent_sprint(delta: float) -> void:
	_recent_sprint_time = maxf(0.0, _recent_sprint_time - delta)
	_recent_sprint_input_time = maxf(0.0, _recent_sprint_input_time - delta)
	if is_dodging or is_crouching or not is_on_floor() or not movement_input.is_held(&"sprint") or get_horizontal_speed() <= speed_base * 1.3:
		return
	var input_dir := movement_input.get_move_vector()
	var along_z := velocity.dot(global_basis.z.normalized())
	var sprinting_back := input_dir.y > 0.3 and along_z > speed_base * 0.8
	# Solo la carrera hacia delante habilita el slide. Las demás direcciones permiten giros aéreos.
	if input_dir.y < -0.3 and along_z < -speed_base * 0.8:
		_recent_sprint_time = SPRINT_GRACE_TIME
		_recent_sprint_velocity = Vector3(velocity.x, 0.0, velocity.z)
	elif not sprinting_back and not _is_side_sprinting(input_dir):
		return
	_recent_sprint_input = input_dir
	_recent_sprint_input_time = SPRINT_GRACE_TIME

func _is_crouch_run_input_active() -> bool:
	if not is_crouching or not is_on_floor() or is_dashing or is_prone or not movement_input.is_held(&"sprint"):
		return false
	var input_dir := movement_input.get_move_vector()
	return (input_dir.y < -0.3
		or (input_dir.y > 0.3 and absf(input_dir.x) < 0.3)
		or (absf(input_dir.y) < 0.3 and absf(input_dir.x) > 0.3))

func _update_slide_state(delta: float) -> void:
	if not is_sliding:
		return
	if not is_on_floor() or is_prone or is_dashing:
		_stop_slide()
		return
	_slide_time_left -= delta
	if _slide_time_left <= 0.0:
		_stop_slide()

func _start_slide() -> void:
	if is_sliding or is_rolling or not is_crouching or not is_on_floor() or is_dashing or is_prone:
		return
	var slide_velocity := Vector3(velocity.x, 0.0, velocity.z)
	if _recent_sprint_time > 0.0 and slide_velocity.length() < speed_base * 1.3:
		slide_velocity = _recent_sprint_velocity
	if slide_velocity.length() <= speed_base:
		return
	is_sliding = true
	_slide_time_left = slide_duration
	_slide_speed = slide_velocity.length()
	_slide_direction = slide_velocity.normalized()
	_recent_sprint_time = 0.0
	_apply_stance(crouch_height, crouch_height * 0.5, 0.9)

func _stop_slide() -> void:
	if is_sliding and is_crouching and not is_prone:
		apply_crouch(true)
	is_sliding = false
	_slide_time_left = 0.0
	_slide_speed = 0.0

func _update_roll_state(delta: float) -> void:
	if not is_rolling:
		_check_roll_start(delta)
		return
	if not is_on_floor() or is_prone or is_dashing:
		_stop_roll()
		return
	_roll_time_left -= delta
	if _roll_time_left <= 0.0:
		_stop_roll()

func _check_roll_start(delta: float) -> void:
	if not is_on_floor() or is_prone or is_dashing or is_sliding or is_charging or velocity.y > 0.0:
		_roll_start_window_left = 0.0
		return
	var input_dir := movement_input.get_move_vector()
	# Solo el reposo sin dirección rearma el giro, incluso si ya se mantiene C.
	# Así, empujar contra una pared o mantener las teclas al aterrizar no lo repite.
	if input_dir.is_zero_approx():
		_roll_start_window_left = ROLL_START_WINDOW if get_horizontal_speed() < 0.1 else 0.0
		return
	if _roll_start_window_left <= 0.0:
		return
	var longitudinal := absf(input_dir.y) > 0.3 and absf(input_dir.x) < 0.3
	var sideways := absf(input_dir.x) > 0.3 and absf(input_dir.y) < 0.3
	if not (longitudinal or sideways) or get_horizontal_speed() > speed_base:
		_roll_start_window_left = 0.0
	elif not (is_crouching and movement_input.is_held(&"crouch") and movement_input.is_held(&"sprint")):
		_roll_start_window_left = maxf(0.0, _roll_start_window_left - delta)
	else:
		_start_roll(input_dir, get_horizontal_speed())

func _start_roll(input_dir: Vector2, speed: float) -> void:
	_roll_start_window_left = 0.0
	is_rolling = true
	_roll_time_left = roll_duration
	_roll_speed = speed
	if absf(input_dir.x) > absf(input_dir.y):
		_roll_clip = "roll_left" if input_dir.x < 0.0 else "roll_right"
		_roll_direction = global_basis.x.normalized() * signf(input_dir.x)
	else:
		_roll_clip = "roll_forward" if input_dir.y < 0.0 else "roll_back"
		_roll_direction = global_basis.z.normalized() * signf(input_dir.y)
	_apply_stance(crouch_height * 0.75, crouch_height * 0.375, 0.9)

func _stop_roll() -> void:
	if is_rolling and is_crouching and not is_prone:
		apply_crouch(true)
	is_rolling = false
	_roll_time_left = 0.0
	_roll_speed = 0.0
	_roll_clip = ""

func _start_air_flip(direction: Vector2) -> void:
	if is_air_flipping or is_on_floor() or is_prone or is_diving or is_dashing or _air_flip_takeoff == Vector2.ZERO:
		return
	# Reservar C para una rodada si el aterrizaje fuerte es inminente.
	if _anticipates_hard_landing(_landing_roll_time_left):
		return
	# En las diagonales de teclado se conserva el avance o retroceso, como en la carrera.
	if absf(direction.x) > absf(direction.y):
		_air_flip_clip = "left_flip" if direction.x < 0.0 else "right_flip"
	else:
		_air_flip_clip = "front_flip" if direction.y < 0.0 else "back_flip"
	is_air_flipping = true
	_air_flip_time_left = air_flip_duration
	_is_running_step_jump = false
	_air_flip_takeoff = Vector2.ZERO
	is_jedi_sprinting = false
	_jedi_visual_hold = 0.0

func _start_running_step_jump() -> void:
	_is_running_step_jump = true
	_running_step_clip = _next_step_jump_clip()
	_running_step_elapsed = 0.0
	_running_step_duration = clampf(2.0 * velocity.y / maxf(-get_gravity().y, 0.01), 0.35, 0.65)

func _next_step_jump_clip() -> String:
	var clip_name := _active_base_clip()
	if animation_player and clip_name in ["running", "jump_charge_run"]:
		var length := animation_player.get_animation(active_model_animation).length
		var phase := fposmod(animation_player.current_animation_position / maxf(length, 0.001) - float(GAIT_PHASE_OFFSETS[clip_name]), 1.0)
		return "running_jump_left" if phase >= 0.25 and phase < 0.75 else "running_jump_right"
	return "running_jump_right"

func _stop_air_flip() -> void:
	is_air_flipping = false
	_air_flip_request = Vector2.ZERO
	_air_flip_takeoff = Vector2.ZERO
	_air_flip_clip = ""
	_air_flip_time_left = 0.0

func _update_air_flip_state(delta: float) -> void:
	if not is_air_flipping:
		return
	if is_on_floor() or is_prone or is_dashing or is_diving:
		_stop_air_flip()
		return
	_air_flip_time_left -= delta
	if _air_flip_time_left <= 0.0:
		_stop_air_flip()

func apply_crouch(crouched: bool):
	var target_height = crouch_height if crouched else default_height
	var target_pos = target_height * 0.5
	var cam_y = 1.2 if crouched else 1.5
	_apply_stance(target_height, target_pos, cam_y)

func _apply_stance(height: float, center_y: float, camera_y: float) -> void:
	if _stance_tween and _stance_tween.is_valid():
		_stance_tween.kill()
	_stance_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	_stance_tween.tween_property(collision_shape.shape, "height", height, 0.1)
	_stance_tween.tween_property(collision_shape, "position:y", center_y, 0.1)
	_stance_tween.tween_property(camera_mount, "position:y", camera_y, 0.1)

func _update_prone_state() -> void:
	if is_diving:
		return
	if movement_input.is_held(&"prone"):
		if not is_prone:
			# Z en el aire lanza la zambullida, sin importar si este paso llegó antes que _input.
			if not is_on_floor() and _start_dive():
				return
			is_prone = true
			_stop_slide()
			_stop_roll()
			_stop_air_flip()
			_is_running_step_jump = false
			is_crouching = false
			wants_uncrouch = false
			is_dashing = false
			is_charging = false
			is_crouch_jumping = false
			jump_charge = 0.0
			bhop_speed_bonus = 0.0
			bhop_chain_count = 0
			if is_on_floor():
				var horizontal_velocity := Vector2(velocity.x, velocity.z).limit_length(prone_speed)
				velocity.x = horizontal_velocity.x
				velocity.z = horizontal_velocity.y
			_apply_stance(prone_height, prone_height * 0.5, 0.55)
		return
	if not is_prone:
		_prone_locked = false
		return
	# Tras la zambullida no se levanta al soltar Z: espera a que se pulse Espacio.
	if _prone_locked:
		return
	_stand_up_from_prone()

# Salir de prone: agachado si se mantiene C o no cabe de pie; de pie si hay espacio.
func _stand_up_from_prone() -> void:
	if movement_input.is_held(&"crouch") and _can_fit_height(crouch_height):
		is_prone = false
		is_crouching = true
		apply_crouch(true)
	elif can_uncrouch():
		is_prone = false
		is_crouching = false
		apply_crouch(false)
	elif _can_fit_height(crouch_height):
		is_prone = false
		is_crouching = true
		wants_uncrouch = true
		apply_crouch(true)
	if not is_prone:
		_prone_locked = false

func can_uncrouch() -> bool:
	return _can_fit_height(default_height)

func _can_fit_height(height: float) -> bool:
	var target_shape := CylinderShape3D.new()
	target_shape.radius = collision_shape.shape.radius * global_basis.x.length()
	target_shape.height = height * global_basis.y.length()
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = target_shape
	query.transform = Transform3D(Basis.IDENTITY, global_position + global_basis.y * (height * 0.5) + Vector3.UP * 0.02)
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

# =============================================================================
# FÍSICAS & EFECTOS
# =============================================================================

func handle_box_pushing():
	for i in get_slide_collision_count():
		var collision = get_slide_collision(i)
		var collider = collision.get_collider()

		if collider is RigidBody3D:
			# 1. Solo empujar con velocidad horizontal (ignorar caídas verticales)
			var horizontal_vel = Vector3(velocity.x, 0, velocity.z)
			var speed = horizontal_vel.length()

			# 2. Si no hay movimiento horizontal, no empujar
			if speed < 0.5:
				continue

			# 3. Dirección del empuje: la normal de la colisión
			var direction = -collision.get_normal()

			# 4. Factor de masa: cajas ligeras reciben menos impulso bruto
			# (evita que una caja de 1kg se vaya al infinito)
			var mass = collider.mass
			var mass_factor = clamp(mass / 10.0, 0.2, 3.0)  # Entre 0.2 y 3.0

			# 5. Calcular impulso con límite máximo
			var raw_impulse = direction * push_force * speed * mass_factor
			var max_impulse = 8.0  # Límite máximo de fuerza
			var impulse = raw_impulse.limit_length(max_impulse)

			# 6. Punto de aplicación: ligeramente arriba del centro para que no se atasque
			var push_point = collider.global_position + Vector3.UP * 0.3

			collider.apply_impulse(impulse, push_point - collider.global_position)

# Esta predicción solo elige la pose. El contacto real decide si se amortigua.
func _anticipates_hard_landing(window: float) -> bool:
	if window <= 0.0:
		return false
	var time_to_land := _time_until_landing(window)
	if time_to_land > window:
		return false
	# La gravedad se aplica un paso antes de comprobar el contacto.
	var impact_speed := -velocity.y - get_gravity().y * (time_to_land + get_physics_process_delta_time())
	return impact_speed >= hard_landing_min_speed

func _landing_roll_direction() -> Vector2:
	var input_dir := movement_input.get_move_vector()
	if input_dir.length() > 0.3:
		return input_dir
	# Sin dirección, seguir el impulso horizontal o rodar de frente si la caída es vertical.
	if get_horizontal_speed() > 0.1:
		var local_velocity := global_basis.orthonormalized().inverse() * velocity
		return Vector2(local_velocity.x, local_velocity.z)
	return Vector2.UP

func _try_hard_landing(falling_speed: float) -> void:
	if not is_on_floor() or falling_speed < hard_landing_min_speed or is_diving or is_prone:
		return

	var roll_dir := _landing_roll_direction() if not is_zero_approx(_landing_roll_time_left) else Vector2.ZERO
	_reset_air_movement()
	was_in_air = false
	_ledge_use_requested = false
	_air_jump_requested = false
	is_crouching = true
	if roll_dir != Vector2.ZERO:
		wants_uncrouch = not movement_input.is_held(&"crouch")
		_start_roll(roll_dir, speed_run * crouch_run_speed_factor)
		velocity = _roll_direction * _roll_speed
		return

	wants_uncrouch = false
	_hard_landing_remaining = hard_landing_duration
	apply_crouch(true)

func _update_hard_landing(delta: float) -> bool:
	if not is_hard_landing:
		return false
	_hard_landing_remaining = maxf(_hard_landing_remaining - delta, 0.0)
	if not is_hard_landing or not is_on_floor():
		_hard_landing_remaining = 0.0
		if not movement_input.is_held(&"crouch"):
			if can_uncrouch():
				is_crouching = false
				apply_crouch(false)
			else:
				wants_uncrouch = true
		return false

	# Conserva el contacto con el suelo durante la recuperación.
	velocity = Vector3.ZERO
	move_and_slide()
	return true

# =============================================================================
# PENDIENTES
# =============================================================================

# Pendiente del suelo en la dirección dada: +1 = subida en el ángulo máximo caminable, -1 = bajada.
# Los ángulos menores que slope_min_angle cuentan como plano.
func _slope_ratio_along(direction: Vector3) -> float:
	if not is_on_floor():
		return 0.0
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.0001:
		return 0.0
	var tangent := flat.normalized().slide(get_floor_normal())
	if tangent.length_squared() < 0.0001:
		return 0.0
	var rise := tangent.normalized().y
	var min_rise := sin(deg_to_rad(slope_min_angle))
	var max_rise := maxf(sin(floor_max_angle), min_rise + 0.01)
	if absf(rise) <= min_rise:
		return 0.0
	return signf(rise) * clampf((absf(rise) - min_rise) / (max_rise - min_rise), 0.0, 1.0)

func _update_slope(delta: float) -> void:
	var move_direction := Vector3(velocity.x, 0.0, velocity.z)
	if move_direction.length() < 0.1:
		var input_dir := movement_input.get_move_vector()
		move_direction = global_basis * Vector3(input_dir.x, 0.0, input_dir.y)
	var target := _slope_ratio_along(move_direction)
	_slope_speed_ratio = lerpf(_slope_speed_ratio, target, 1.0 - exp(-slope_response * delta))

# Subir resta velocidad y bajar suma; solo afecta al movimiento en suelo.
func _slope_speed_multiplier() -> float:
	if _slope_speed_ratio >= 0.0:
		return lerpf(1.0, slope_uphill_speed_factor, _slope_speed_ratio)
	return 1.0 - _slope_speed_ratio * slope_downhill_speed_bonus

# Inclina el modelo según la pendiente que tiene delante; quieto o en otras poses vuelve a vertical.
func _update_slope_lean(h_speed: float, delta: float) -> void:
	var target := 0.0
	var can_lean := is_on_floor() and not (is_sliding or is_rolling or is_diving or is_prone or is_dashing or is_ledge_hanging or is_ledge_climbing or is_hard_landing or is_charging)
	if can_lean:
		target = _slope_ratio_along(-global_basis.z) * clampf(h_speed / maxf(speed_base, 0.1), 0.0, 1.0)
	_slope_lean_ratio = lerpf(_slope_lean_ratio, target, 1.0 - exp(-slope_response * delta))
	# Rotar sobre X hacia -Z inclina la parte alta hacia delante (el jugador mira a -Z).
	visuals.rotation.x = -deg_to_rad(slope_lean_max) * _slope_lean_ratio

func get_horizontal_speed() -> float:
	return Vector3(velocity.x, 0, velocity.z).length()

# =============================================================================
# ANIMACIÓN & TIMING JEDI SPRINT
# =============================================================================

func update_animation_parameters(delta: float):
	var h_speed = get_horizontal_speed()
	# Dirección local del desplazamiento, también válida con la cámara girada.
	var backwards_ratio: float = velocity.dot(global_basis.z.normalized()) / maxf(h_speed, 0.001)
	_moving_backwards = h_speed > 0.1 and backwards_ratio > (0.12 if _moving_backwards else 0.28)
	var side_ratio: float = velocity.dot(global_basis.x.normalized()) / maxf(h_speed, 0.001)
	# Dos umbrales por transición evitan alternar poses cerca de los límites.
	if h_speed > 0.1 and absf(side_ratio) > (0.75 if _strafe_direction != 0 else 0.82):
		_strafe_direction = 1 if side_ratio > 0.0 else -1
	else:
		_strafe_direction = 0
	if h_speed > 0.1 and _strafe_direction == 0 and absf(side_ratio) > (0.34 if _diagonal_direction != 0 else 0.42):
		_diagonal_direction = 1 if side_ratio > 0.0 else -1
	else:
		_diagonal_direction = 0

	# Condición para Jedi Sprint:
	# Requiere cadena mínima de bhop y haber superado la velocidad de carrera estándar
	var should_jedi_sprint = bhop_chain_count >= bhop_min_chain_for_boost and h_speed > (speed_run + 0.2) and (not is_on_floor() or bhop_window_active or velocity.y > 0.0) and not is_crouching and not is_prone and not is_charging and not is_dashing and not is_air_flipping and not _moving_backwards and _strafe_direction == 0
	is_jedi_sprinting = should_jedi_sprint
	# Evitar un parpadeo de carrera normal durante el breve contacto entre bhops.
	# Esta tolerancia solo afecta a la pose; no altera velocidad, stamina ni timing.
	if is_jedi_sprinting:
		_jedi_visual_hold = 0.12
	elif bhop_chain_count >= bhop_min_chain_for_boost and bhop_speed_bonus > 0.5 and h_speed > speed_base and movement_input.is_held(&"sprint") and movement_input.get_strength(&"move_forward") > 0.3 and not _moving_backwards and _strafe_direction == 0 and not is_crouching and not is_prone and not is_charging and not is_dashing:
		_jedi_visual_hold = maxf(0.0, _jedi_visual_hold - delta)
	else:
		_jedi_visual_hold = 0.0
	_update_dive_body_yaw(delta)
	_update_slope_lean(h_speed, delta)
	# Elegir el clip después de calcular el estado y la cadencia de este frame.
	_update_model_animation(h_speed, delta)
	# La anticipación de una caída también usa "crouched", pero aún no hay apoyo.
	_turn_in_place.grounded_idle = is_on_floor() and active_model_animation in ["runtime/idle", "runtime/crouched"]

	# Si existe AnimationTree configurado, sincronizamos parámetros de forma segura
	if animation_tree and animation_tree.active:
		set_anim_param("parameters/conditions/is_jedi_sprint", is_jedi_sprinting)
		set_anim_param("parameters/conditions/is_running", h_speed > speed_base and not is_jedi_sprinting)
		set_anim_param("parameters/conditions/is_idle", h_speed < 0.1)
		set_anim_param("parameters/conditions/is_on_floor", is_on_floor())
		set_anim_param("parameters/conditions/is_in_air", not is_on_floor())

		# TimeScale para acelerar la animación orgánicamente
		set_anim_param("parameters/SprintTimeScale/scale", anim_speed_scale)
		set_anim_param("parameters/TimeScale/scale", anim_speed_scale)

		# Factor de mezcla (0.0 = run normal, 1.0 = sprint máximo)
		var blend_factor = clamp((h_speed - speed_run) / max(0.1, bhop_max_speed - speed_run), 0.0, 1.0)
		set_anim_param("parameters/blend_sprint", blend_factor)

func set_anim_param(param_path: String, value: Variant):
	if animation_tree and param_path in animation_tree:
		animation_tree.set(param_path, value)

func _setup_character_animations() -> void:
	if animation_player == null:
		return
	# El árbol vacío también escribe poses: dejar un solo controlador del esqueleto.
	if animation_tree:
		animation_tree.active = false
	var runtime_library := AnimationLibrary.new()
	var source_library := animation_player.get_animation_library("")
	if source_library == null:
		return
	for clip_name in ["idle", "walking", "running"]:
		if not source_library.has_animation(clip_name):
			continue
		var clip: Animation = source_library.get_animation(clip_name).duplicate()
		clip.loop_mode = Animation.LOOP_LINEAR
		runtime_library.add_animation(clip_name, clip)
	for clip_name in CHARACTER_POSES.get_animation_list():
		runtime_library.add_animation(clip_name, CHARACTER_POSES.get_animation(clip_name))
	for clip_name in JEDI_POSES.get_animation_list():
		if runtime_library.has_animation(clip_name):
			runtime_library.remove_animation(clip_name)
		runtime_library.add_animation(clip_name, JEDI_POSES.get_animation(clip_name))
	for clip_name in CROUCH_POSES.get_animation_list():
		if runtime_library.has_animation(clip_name):
			runtime_library.remove_animation(clip_name)
		runtime_library.add_animation(clip_name, CROUCH_POSES.get_animation(clip_name))
	for clip_name in PRONE_POSES.get_animation_list():
		runtime_library.add_animation(clip_name, PRONE_POSES.get_animation(clip_name))
	for clip_name in SLIDE_POSES.get_animation_list():
		runtime_library.add_animation(clip_name, SLIDE_POSES.get_animation(clip_name))
	for clip_name in ROLL_POSES.get_animation_list():
		runtime_library.add_animation(clip_name, ROLL_POSES.get_animation(clip_name))
	for clip_name in DODGE_POSES.get_animation_list():
		runtime_library.add_animation(clip_name, DODGE_POSES.get_animation(clip_name))
	for clip_name in DIVE_POSES.get_animation_list():
		runtime_library.add_animation(clip_name, DIVE_POSES.get_animation(clip_name))
	for clip_name in JUMP_CHARGE_POSES.get_animation_list():
		if runtime_library.has_animation(clip_name):
			runtime_library.remove_animation(clip_name)
		runtime_library.add_animation(clip_name, JUMP_CHARGE_POSES.get_animation(clip_name))
	for clip_name in RUNNING_JUMP_POSES.get_animation_list():
		if runtime_library.has_animation(clip_name):
			runtime_library.remove_animation(clip_name)
		runtime_library.add_animation(clip_name, RUNNING_JUMP_POSES.get_animation(clip_name))
	for clip_name in RUNNING_BACKWARDS_POSES.get_animation_list():
		if runtime_library.has_animation(clip_name):
			runtime_library.remove_animation(clip_name)
		runtime_library.add_animation(clip_name, RUNNING_BACKWARDS_POSES.get_animation(clip_name))
	for clip_name in DIAGONAL_POSES.get_animation_list():
		runtime_library.add_animation(clip_name, DIAGONAL_POSES.get_animation(clip_name))
	runtime_library.add_animation("hard_landing", HARD_LANDING_POSES.get_animation("hard_landing"))
	for clip_name in WALL_JUMP_POSES.get_animation_list():
		runtime_library.add_animation(clip_name, WALL_JUMP_POSES.get_animation(clip_name))
	# La variante vertical usa la pose de salto con un nombre propio para reiniciar el gesto.
	runtime_library.add_animation("wall_jump_up", CHARACTER_POSES.get_animation("jump"))
	if ResourceLoader.exists(LEDGE_POSES_PATH):
		var ledge_library := load(LEDGE_POSES_PATH) as AnimationLibrary
		if ledge_library:
			for clip_name in ledge_library.get_animation_list():
				if runtime_library.has_animation(clip_name):
					runtime_library.remove_animation(clip_name)
				runtime_library.add_animation(clip_name, ledge_library.get_animation(clip_name))
	if ResourceLoader.exists(CROUCH_AIR_POSES_PATH):
		var crouch_air_library := load(CROUCH_AIR_POSES_PATH) as AnimationLibrary
		if crouch_air_library:
			for clip_name in crouch_air_library.get_animation_list():
				if runtime_library.has_animation(clip_name):
					runtime_library.remove_animation(clip_name)
				runtime_library.add_animation(clip_name, crouch_air_library.get_animation(clip_name))
	if not runtime_library.get_animation_list().is_empty():
		if animation_player.has_animation_library("runtime"):
			animation_player.remove_animation_library("runtime")
		animation_player.add_animation_library("runtime", runtime_library)

# Las diagonales conservan la fase y el sentido del ciclo base, con su propia duración.
func _active_base_clip() -> String:
	return active_model_animation.get_slice("/", 1).get_slice("_diagonal_", 0)

func _update_model_animation(h_speed: float, delta: float) -> void:
	if animation_player == null or not animation_player.has_animation_library("runtime"):
		return
	var clip_name := "idle"
	# La pendiente cambia la velocidad real, pero caminar/correr se decide por la velocidad sin ese efecto.
	var gait_speed := h_speed / maxf(_slope_speed_multiplier(), 0.1)
	if is_hard_landing:
		clip_name = "hard_landing"
	elif is_ledge_climbing:
		clip_name = "ledge_climb" if is_ledge_hanging else "running_jump_right"
	elif is_ledge_hanging:
		if animation_player.has_animation("runtime/ledge_grab") and _ledge_hang_time < animation_player.get_animation("runtime/ledge_grab").length:
			clip_name = "ledge_grab"
		elif animation_player.has_animation("runtime/ledge_hang"):
			clip_name = "ledge_hang"
		else:
			clip_name = "fall"
	elif is_diving:
		_dive_lying_clip = _lying_clip_for_view(_dive_lying_clip)
		clip_name = _dive_flight_clip if _dive_elapsed <= dive_duration else _dive_lying_clip
	elif is_dashing:
		clip_name = "dodge_" + _dodge_action.trim_prefix("move_") if is_dodging else "dash"
	elif is_sliding:
		clip_name = "slide"
	elif is_rolling:
		clip_name = _roll_clip
	elif is_air_flipping:
		clip_name = _air_flip_clip
	elif _wall_jump_animation_remaining > 0.0 and not is_crouching and not is_prone:
		clip_name = _wall_jump_clip
	elif _ledge_reach_remaining > 0.0 and not is_crouching and not is_prone:
		clip_name = "ledge_reach"
	elif is_jedi_sprinting or _jedi_visual_hold > 0.0:
		clip_name = "jedi_sprint"
	elif is_prone and _dive_lie_active:
		_dive_lying_clip = _lying_clip_for_view(_dive_lying_clip)
		clip_name = _dive_lying_clip
	elif is_prone:
		clip_name = "prone_crawl" if is_on_floor() and h_speed > 0.1 else "prone"
	elif not is_on_floor():
		clip_name = "jump" if velocity.y > 0.15 else "fall"
		# Bajar los pies justo antes del apoyo, sin empezar a rodar en el aire.
		if _anticipates_hard_landing(minf(_landing_roll_time_left, 0.1)):
			clip_name = "crouched"
		elif is_crouching and animation_player.has_animation("runtime/crouch_" + clip_name):
			clip_name = "crouch_" + clip_name
		elif _is_running_step_jump:
			clip_name = _running_step_clip
	elif is_crouching:
		if _strafe_direction == 0 and _is_crouch_run_input_active():
			clip_name = "crouch_run_backwards" if _moving_backwards else "crouch_run"
		elif h_speed > 0.1:
			if _strafe_direction != 0:
				clip_name = "crouch_strafe_left" if _strafe_direction < 0 else "crouch_strafe_right"
			else:
				clip_name = "crouch_walk_backwards" if _moving_backwards else "crouch_walk"
		else:
			clip_name = "crouched"
	elif is_charging:
		clip_name = _locomotion_clip_for_speed(gait_speed, true) if h_speed > 0.1 else "jump_charge"
	elif h_speed > 0.1:
		clip_name = _locomotion_clip_for_speed(gait_speed, false)
	var animation_name := "runtime/" + clip_name
	if _diagonal_direction != 0 and clip_name in ["walking", "walking_backwards", "running", "running_backwards"]:
		animation_name += "_diagonal_left" if _diagonal_direction < 0 else "_diagonal_right"
	var previous_clip := _active_base_clip()
	if active_model_animation != animation_name:
		var next_time := -1.0
		if clip_name == "jump_charge":
			# También permite retomar la pose si se dejó de agachar a media carga.
			var charge_ratio: float = clampf(jump_charge / maxf(max_jump_charge, 0.001), 0.0, 1.0)
			next_time = charge_ratio * animation_player.get_animation(animation_name).length
		elif clip_name.begins_with("dive") and previous_clip in ["prone", "prone_crawl"]:
			# Al lanzarse desde el suelo, evitar levantar el torso hasta la pose inicial.
			next_time = animation_player.get_animation(animation_name).length * 0.30
		elif GAIT_PHASE_OFFSETS.has(previous_clip) and GAIT_PHASE_OFFSETS.has(clip_name):
			var old_length := animation_player.get_animation(active_model_animation).length
			var phase := animation_player.current_animation_position / old_length
			if previous_clip in REVERSED_GAITS:
				phase = -phase
			phase = fposmod(phase - float(GAIT_PHASE_OFFSETS[previous_clip]), 1.0)
			var next_phase := phase + float(GAIT_PHASE_OFFSETS[clip_name])
			if clip_name in REVERSED_GAITS:
				next_phase = -next_phase
			next_time = fposmod(next_phase, 1.0) * animation_player.get_animation(animation_name).length
		animation_player.play(animation_name, _animation_blend_time(previous_clip, clip_name))
		if next_time >= 0.0:
			# Sin aplicar la pose de golpe: se conserva la mezcla con el clip saliente.
			animation_player.seek(next_time, false)
		active_model_animation = animation_name
	if clip_name == "hard_landing":
		anim_speed_scale = animation_player.get_animation(animation_name).length / hard_landing_duration
		animation_player.speed_scale = anim_speed_scale
		_stride_cycles_per_second = 0.0
		return
	if clip_name == "jump_charge":
		# Termina al alcanzar la carga máxima y mantiene la pose hasta soltar Espacio.
		anim_speed_scale = animation_player.get_animation(animation_name).length * JUMP_CHARGE_RATE / maxf(max_jump_charge, 0.001)
		animation_player.speed_scale = anim_speed_scale
		_stride_cycles_per_second = 0.0
		return
	if clip_name == "dash" or clip_name.begins_with("dodge_"):
		# Sincronizar el clip con la duración configurable del impulso físico.
		var duration: float = dodge_duration if is_dodging else dash_duration
		anim_speed_scale = animation_player.get_animation(animation_name).length / maxf(duration, 0.01)
		animation_player.speed_scale = anim_speed_scale
		_stride_cycles_per_second = 0.0
		return
	if clip_name.begins_with("dive"):
		anim_speed_scale = animation_player.get_animation(animation_name).length / maxf(dive_duration, 0.01)
		animation_player.speed_scale = anim_speed_scale
		_stride_cycles_per_second = 0.0
		return
	if clip_name == "slide":
		anim_speed_scale = animation_player.get_animation(animation_name).length / maxf(slide_duration, 0.01)
		animation_player.speed_scale = anim_speed_scale
		_stride_cycles_per_second = 0.0
		return
	if clip_name.begins_with("roll_"):
		anim_speed_scale = animation_player.get_animation(animation_name).length / maxf(roll_duration, 0.01)
		animation_player.speed_scale = anim_speed_scale
		_stride_cycles_per_second = 0.0
		return
	if clip_name.ends_with("_flip"):
		if previous_clip != clip_name:
			# En un salto corto, ajustar solo la reproducción al tiempo de vuelo restante.
			# El límite evita un giro instantáneo si se pulsa C justo al aterrizar.
			var landing_time := _time_until_landing(air_flip_duration, true)
			var playback_time := clampf(landing_time - delta, 0.20, air_flip_duration)
			anim_speed_scale = animation_player.get_animation(animation_name).length / playback_time
			animation_player.speed_scale = anim_speed_scale
		_stride_cycles_per_second = 0.0
		return
	if clip_name.begins_with("running_jump_"):
		var step_duration := _ledge_climb_duration if is_ledge_climbing else _running_step_duration
		anim_speed_scale = animation_player.get_animation(animation_name).length / maxf(step_duration, 0.01)
		animation_player.speed_scale = anim_speed_scale
		_stride_cycles_per_second = 0.0
		return
	if clip_name == "jedi_sprint" and _jedi_bound_started:
		# Media vuelta visual por salto real; el pie llega al suelo al terminarla.
		var clip_length := animation_player.get_animation(animation_name).length
		var bound_progress := clampf(_jedi_bound_elapsed / _jedi_bound_air_duration, 0.0, 1.0)
		if is_on_floor() and _jedi_bound_elapsed > 0.0:
			bound_progress = 1.0
		var phase := fposmod(_jedi_bound_start_phase + 0.5 * bound_progress, 1.0)
		anim_speed_scale = clip_length / (2.0 * _jedi_bound_air_duration)
		animation_player.speed_scale = 0.0 if is_on_floor() and _jedi_bound_elapsed > 0.0 else anim_speed_scale
		animation_player.seek(phase * clip_length, false)
		_stride_cycles_per_second = 0.0
		return
	var target_scale := 1.0
	if clip_name == "jedi_sprint":
		# Cadencia propia: el bonus de desplazamiento no acelera los pies.
		target_scale = animation_player.get_animation(animation_name).length / maxf(jedi_stride_duration, 0.05)
	elif GAIT_PHASE_OFFSETS.has(clip_name):
		var target_speed: float = speed_base
		if clip_name in ["running", "running_backwards", "crouch_run", "crouch_run_backwards", "jump_charge_run", "jump_charge_run_backwards"]:
			target_speed = speed_run
		elif clip_name.begins_with("crouch_"):
			target_speed = crouch_speed
		elif clip_name == "prone_crawl":
			target_speed = prone_speed
		var minimum_scale := (0.5 if clip_name in ["crouch_run", "crouch_run_backwards"] else 0.75) * minf(_slope_speed_multiplier(), 1.0)
		target_scale = clampf(h_speed / maxf(target_speed, 0.1), minimum_scale, 1.8)
	if GAIT_PHASE_OFFSETS.has(clip_name):
		var length := animation_player.get_animation(animation_name).length
		var target_rate := target_scale / length
		if _stride_cycles_per_second <= 0.0 or not GAIT_PHASE_OFFSETS.has(previous_clip):
			_stride_cycles_per_second = target_rate
		else:
			_stride_cycles_per_second = lerpf(_stride_cycles_per_second, target_rate, 1.0 - exp(-stride_response * delta))
		anim_speed_scale = _stride_cycles_per_second * length
	else:
		# Salto y caída conservan su propio tiempo y no reinician el clip terminado.
		_stride_cycles_per_second = 0.0
		anim_speed_scale = target_scale
	animation_player.speed_scale = anim_speed_scale

func _locomotion_clip_for_speed(h_speed: float, charging: bool) -> String:
	var running_active := _active_base_clip() in ["running", "running_backwards", "jump_charge_run", "jump_charge_run_backwards"]
	var run_threshold: float = speed_base * (1.02 if running_active else 1.12)
	var is_run := h_speed > run_threshold
	var base_clip: String
	if _strafe_direction != 0:
		base_clip = "strafe_left" if _strafe_direction < 0 else "strafe_right"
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

func _animation_blend_time(previous_clip: String, next_clip: String) -> float:
	if next_clip == "hard_landing":
		return 0.06
	if next_clip.begins_with("wall_jump_"):
		return 0.04
	if next_clip == "ledge_grab" or next_clip == "ledge_reach":
		return 0.06
	if next_clip == "ledge_climb":
		return 0.08
	if previous_clip == "ledge_grab" and next_clip == "ledge_hang":
		# El enganche termina en la primera pose del colgado.
		return 0.05
	if previous_clip == "ledge_climb":
		# El último cuadro de la subida es la pose inicial de idle en el destino.
		return 0.0
	if previous_clip.begins_with("prone_s") or next_clip.begins_with("prone_s"):
		# Girar entre boca abajo, de lado y boca arriba sin saltos.
		return 0.22
	if next_clip.begins_with("dive"):
		return 0.08
	if previous_clip.begins_with("dive"):
		return 0.16
	if next_clip == "dash" or next_clip.begins_with("dodge_"):
		return 0.025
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
		return 0.10
	if next_clip == "slide":
		return 0.04
	if next_clip.ends_with("_flip"):
		return 0.06
	if previous_clip.ends_with("_flip"):
		return 0.12
	if next_clip.begins_with("running_jump_"):
		return 0.08
	if previous_clip.begins_with("running_jump_"):
		return 0.12
	if previous_clip == "slide" or previous_clip.begins_with("roll_"):
		return 0.16
	if next_clip in ["crouch_run", "crouch_run_backwards"]:
		return 0.12
	if next_clip in ["jump", "fall", "crouch_jump", "crouch_fall"]:
		return 0.10
	if next_clip.begins_with("jump_charge") or previous_clip.begins_with("jump_charge"):
		return 0.12
	if previous_clip == "dash":
		return 0.12
	if previous_clip == "jedi_sprint" or next_clip == "jedi_sprint":
		return jedi_blend_time
	if GAIT_PHASE_OFFSETS.has(previous_clip) and GAIT_PHASE_OFFSETS.has(next_clip):
		return locomotion_blend_time
	return 0.20 if next_clip == "idle" else 0.15
