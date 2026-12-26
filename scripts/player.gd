extends CharacterBody3D
## Coordinador: conserva los ajustes del inspector, las prioridades y un solo
## ciclo de física. Los módulos poseen su estado y no leen campos de Player.

const MeleeCatalog = preload("res://scripts/player/melee/melee_catalog.gd")
const Locomotion = preload("res://scripts/player/locomotion.gd")
var _locomotion := Locomotion.new()

var _carry := preload("res://scripts/player/object_carry.gd").new()
var held_object: RigidBody3D:
	get:
		return _carry.held

var _traversal := preload("res://scripts/player/traversal_queries.gd").new()
var _wall := preload("res://scripts/player/wall_jump.gd").new()
var _ledge := preload("res://scripts/player/ledge_traversal.gd").new()
var _beam := preload("res://scripts/player/beam_balance.gd").new()
var _ladder := preload("res://scripts/player/ladder_climb.gd").new()
var is_on_ladder: bool:
	get:
		return _ladder.is_climbing()

var _landing := preload("res://scripts/player/landing.gd").new()
@onready var _roll_takeoff_y: float = global_position.y
var _skip_low_roll := false

const DiveAction = preload("res://scripts/player/dive_action.gd")
var _dive := DiveAction.new()
@onready var _tackle_pose := preload("res://scripts/player/animation/tackle_pose.gd").new()
## Combate cuerpo a cuerpo: hombro adelantado, golpes, patadas y guardia.
const MeleeController = preload("res://scripts/player/melee/melee_controller.gd")
var _melee := MeleeController.new()
var _weapons := preload("res://scripts/player/weapons/weapon_controller.gd").new()
## Objetos que lleva el personaje y su peso. Las armas solo se equipan si están aquí.
const Inventory = preload("res://scripts/inventory/inventory.gd")
var inventory := Inventory.new()
const ItemCatalog = preload("res://scripts/inventory/item_catalog.gd")
const ItemPickup = preload("res://scripts/inventory/item_pickup.gd")
const ThrownImpact = preload("res://scripts/inventory/thrown_impact.gd")
const Grenade = preload("res://scripts/player/weapons/grenade.gd")
const ItemModels = preload("res://scripts/inventory/item_models.gd")
## Empujar cuerpos pesados, como el contenedor con ruedas (grupo "pushable").
const PushAction = preload("res://scripts/player/push_action.gd")
var _push := PushAction.new()
var _push_pose := preload("res://scripts/player/animation/push_pose.gd").new()
## Q junto a una pared: apoyar el hombro o la espalda en ella.
var _wall_lean := preload("res://scripts/player/wall_lean.gd").new()
var is_wall_leaning: bool:
	get:
		return _wall_lean.active
## Desequilibrio por enganchar un pie, un empujón o un choque; ver stumble.gd.
const Stumble = preload("res://scripts/player/stumble.gd")
var _stumble := Stumble.new()
var _stumble_pose := preload("res://scripts/player/animation/stumble_pose.gd").new()
var is_stumbling: bool:
	get:
		return _stumble.active
## Un tropiezo (o la caída que provoca), con la velocidad de entrada en m/s.
signal stumbled(speed: float)
## Mano secundaria (rueda hacia arriba la cambia, F la usa) y su pose.
const OffHand = preload("res://scripts/player/off_hand.gd")
const MeleeAudio = preload("res://scripts/player/melee/melee_audio.gd")
var _off_hand := OffHand.new()
var _off_hand_pose := preload("res://scripts/player/animation/off_hand_pose.gd").new()
## Una sola E para la escalera, los bordes, las cajas y las vallas.
var _climb_requested := false
## F con la pistola secundaria o la habilidad: se resuelve en el paso de física.
var _off_hand_shot := false
## Granada pedida: sale en el paso de física.
var _grenade_requested := false
var _grenade_wait := 0.0
## Segundos entre granada y granada.
const GRENADE_INTERVAL := 0.9
var _cast_requested := false
## Telequinesis: el objeto que flota delante del personaje.
const Telekinesis = preload("res://scripts/player/telekinesis.gd")
var _tk := Telekinesis.new()
## Habilidades compradas en las arenas: se eligen en la mano secundaria y F las lanza.
const AbilityController = preload("res://scripts/player/abilities/ability_controller.gd")
var abilities := AbilityController.new()
## En blanco por el truco mental: quieto y sin defensa hasta recuperar la postura.
var is_dazed := false
## F frente al asa de un cuerpo empujable: agarrarla en el paso de física.
var _grab_requested := false
## Estamina por segundo empujando 100 kg.
@export var push_stamina_per_second := 4.0
## Empujando un cuerpo pesado: manos apoyadas y paso lento.
var is_pushing: bool:
	get:
		return _push.active
## Mochila y armas guardadas, visibles sobre el cuerpo.
var _gear := preload("res://scripts/player/animation/body_gear.gd").new()
var _base_carry_capacity := 25.0
@onready var _melee_pose := preload("res://scripts/player/animation/melee_pose.gd").new()
## IK de pies: apoyo en desniveles y orillas. Va después de los pasos de giro y
## antes del melee, para que la patada mande sobre la pierna que golpea.
@onready var _foot_ik := preload("res://scripts/player/animation/foot_ik.gd").new()
## Con los dos pies sobre el vacío el personaje cae de la orilla.
var _edge_slip := preload("res://scripts/player/edge_slip.gd").new()
## Primer contacto del tackle. La reacción física corresponde al sistema de impactos.
signal tackle_connected(other: CharacterBody3D)
## Aguantó corriendo agachado el tackle de `other`, que sale despedido.
signal tackle_resisted(other: CharacterBody3D)

var _air := preload("res://scripts/player/air_maneuvers.gd").new()

const BunnyHop = preload("res://scripts/player/bunny_hop.gd")
## Tiempo (s) en el suelo que dura el apoyo de una zancada de bunny hop.
const JEDI_CONTACT_TIME := 0.1
## Parte del arco del salto que la cámara no sigue durante el sprint. El resto queda
## como vaivén y ayuda a sentir cuándo se toca el suelo.
const SPRINT_CAMERA_FOLLOW := 0.8
var _bhop := BunnyHop.new()

const JumpAction = preload("res://scripts/player/jump_action.gd")
var _jump := JumpAction.new()

var _stance := preload("res://scripts/player/stance_controller.gd").new()

var _ground := preload("res://scripts/player/ground_actions.gd").new()

var _dash := preload("res://scripts/player/dash_action.gd").new()

var _camera_controller := preload("res://scripts/player/player_camera.gd").new()
var orbit_camera_active: bool:
	get:
		return _camera_controller.orbit_active

const ModelAnimation = preload("res://scripts/player/animation/model_animation.gd")
var _model_animation := ModelAnimation.new()
var active_model_animation: String:
	get:
		return _model_animation.active_model_animation
var anim_speed_scale: float:
	get:
		return _model_animation.anim_speed_scale

const PoseLibrary = preload("res://scripts/player/animation/pose_library.gd")

const JUMP_CHARGE_RATE: float = JumpAction.CHARGE_RATE
# --- PERFIL DEL PERSONAJE ---
@export var profile: CharacterProfile
## Fuente de entrada de movimiento. Vacía = teclado (PlayerInput).
@export var movement_input: MovementInput
## Selección nativa de poses de 100STYLE Neutral al andar y correr de pie.
@export var motion_matching_enabled := true
var _motion_speed := 0.0
## La marcha actual depende de la dirección (de pie, sin guardia ni impulso de bhop).
var _directional_speed := false

@export_group("Inventario")
## Kilogramos que se cargan sin sobrecarga, antes del bonus de Fuerza.
@export_range(1.0, 200.0, 0.5, "suffix:kg") var carry_capacity: float = 25.0
## Objetos iniciales (id -> cantidad). Ver scripts/inventory/item_catalog.gd.
@export var starting_items: Dictionary = {&"pistol": 1, &"rifle": 1, &"baton": 1, &"staff": 1, &"shield": 1, &"backpack": 1}
@export_group("")

# --- ESTADÍSTICAS BASE ---
@export var speed_base = 2.5
@export var speed_run = 5.0
## Parte de la velocidad de pie que se conserva de lado y hacia atrás, al andar
## y al correr. Las diagonales quedan entre ambas. Agachado y en guardia no cambia.
@export_range(0.4, 1.0, 0.05) var strafe_speed_factor := 0.8
@export_range(0.4, 1.0, 0.05) var backward_speed_factor := 0.7
@export var crouch_speed = 1.5
@export_range(0.5, 0.95, 0.05) var crouch_run_speed_factor: float = 0.7
@export var prone_speed = 0.8
## Duración de la animación para ponerse de pie (o agachado) desde boca abajo (s).
@export_range(0.3, 2.0, 0.05, "suffix:s") var prone_get_up_duration := 0.9
@export_range(0.3, 2.0, 0.05, "suffix:s") var prone_get_up_crouch_duration := 0.7
## Duración de la animación para tumbarse desde de pie (o agachado) (s).
@export_range(0.3, 2.0, 0.05, "suffix:s") var prone_get_down_duration := 0.75
@export_range(0.3, 2.0, 0.05, "suffix:s") var prone_get_down_crouch_duration := 0.55
## Espacio tumbado: se levanta de un salto, más rápido que con Z. Cuesta lo mismo que un salto.
@export_range(0.2, 1.5, 0.05, "suffix:s") var prone_spring_up_duration := 0.5
@export var mouse_sensitivity: float = 0.002
## Parte de la velocidad al andar y correr que se conserva mientras se recarga.
@export_range(0.3, 1.0, 0.05) var reload_speed_factor := 0.7

@export_group("Agarre y lanzamiento")
## Distancia horizontal máxima al objeto para recogerlo con la mano.
@export_range(0.6, 4.0, 0.05, "suffix:m") var pickup_reach := 1.2
@export_range(1.0, 60.0, 0.5, "suffix:kg") var pickup_mass_limit := 15.0
@export_range(0.1, 2.0, 0.05, "suffix:s") var throw_charge_time := 0.70
## Potencia fija del pase con clic izquierdo sin apuntar (0 = pase corto, 1 = carga completa).
@export_range(0.0, 1.0, 0.05) var quick_throw_power := 0.40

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
## Altura de la cápsula durante el slide. Con el cuerpo casi a ras de suelo se pasa por debajo de una zambullida o un tackle.
@export_range(0.4, 1.2, 0.05, "suffix:m") var slide_height: float = 0.7
@export_group("Roll")
@export_range(0.2, 1.2, 0.05, "suffix:s") var roll_duration: float = 0.8
@export_range(1.0, 15.0, 0.5) var roll_deceleration: float = 4.0
## Al agacharse en carrera lateral, impulso inicial y duración del giro completo.
@export_range(3.0, 9.5, 0.01, "suffix:m/s") var sprint_roll_speed := 5.72
@export_range(0.2, 0.8, 0.05, "suffix:s") var sprint_roll_duration := 0.60
@export_group("Air Flip")
@export_range(0.25, 1.0, 0.05, "suffix:s") var air_flip_duration: float = 0.50
## Vuelo mínimo que debe quedar para empezar el giro. Con menos, C solo agacha para
## aterrizar: un giro tan corto se vería acelerado.
@export_range(0.15, 0.6, 0.01, "suffix:s") var air_flip_min_time: float = 0.30
@export_group("Sprint Jump")
## Duración máxima de un toque de Espacio. Con A, D o S permite esquivar. Con Shift hacia
## adelante es una esquiva al correr y un bunny hop justo al aterrizar.
## Mantener Espacio más tiempo carga el salto.
@export_range(0.05, 0.4, 0.01, "suffix:s") var sprint_jump_tap_max_time: float = 0.15
@export_group("Running Jump")
## Carga máxima (0..1) para considerar el salto corriendo como un toque rápido con paso al frente.
@export_range(0.05, 0.5, 0.05) var running_tap_jump_max_charge: float = 0.30
@export_group("")

@export_group("Ledge Grab")
## Alcance horizontal extra más allá del radio del personaje.
@export_range(0.1, 0.8, 0.05, "suffix:m") var ledge_grab_reach: float = 0.4
## Velocidad al desplazarse de lado mientras se mantiene el agarre.
@export_range(0.1, 1.5, 0.05, "suffix:m/s") var ledge_shimmy_speed := 0.65
@export_range(0.3, 2.0, 0.05, "suffix:m/s") var ladder_climb_speed := 0.9
## Con Shift, los apoyos se aceleran al subir y las manos frenan en los largueros al bajar.
@export_range(1.0, 2.5, 0.05) var ladder_sprint_multiplier := 1.6
@export_range(2.0, 6.0, 0.1, "suffix:m/s") var ladder_slide_speed := 3.6
## Velocidad máxima de los pasos en línea sobre superficies estrechas.
@export_range(0.4, 2.5, 0.05, "suffix:m/s") var beam_speed := 1.15
@export_range(0.2, 1.5, 0.05, "suffix:m/s") var beam_crouch_speed := 0.75
@export_group("")

@export_group("Wall Jump")
## Distancia adicional desde awwel borde del cilindro hasta la pared.
@export_range(0.1, 0.5, 0.01, "suffix:m") var wall_jump_reach: float = 0.25
@export_range(1.0, 9.0, 0.1, "suffix:m/s") var wall_jump_push_speed: float = 6.2
@export_range(1.0, 9.0, 0.1, "suffix:m/s") var wall_jump_up_speed: float = 5.2
@export_group("")

@export_group("Wall Run")
## Con avance y sprint en el aire, a la misma distancia que el salto de pared.
@export_range(0.5, 8.0, 0.1, "suffix:m/s") var wall_run_min_speed := 3.0
@export_range(1.0, 12.0, 0.1, "suffix:m/s") var wall_run_speed := 6.0
## Intervalo entre apoyos. Usa las ventanas y el aumento de velocidad del bunny hop.
@export_range(0.3, 0.6, 0.01, "suffix:s") var wall_run_step_time := 0.40
@export_range(0.0, 1.0, 0.01) var wall_run_gravity_scale := 0.60
## Se cobra una vez al entrar y otra por cada paso encadenado.
@export_range(0.0, 60.0, 0.5) var wall_run_step_cost := 8.0
@export_group("")

@export_group("Aterrizaje fuerte")
## Velocidad vertical de caída necesaria al tocar el suelo.
@export_range(5.5, 20.0, 0.1, "suffix:m/s") var hard_landing_min_speed: float = 8.5
@export_range(0.4, 2.0, 0.05, "suffix:s") var hard_landing_duration: float = 0.8
## Tiempo antes del impacto en que un toque de agacharse permite amortiguar la caída.
@export_range(0.05, 0.5, 0.01, "suffix:s") var landing_roll_window: float = 0.30
## Desnivel mínimo entre el último apoyo y el suelo de llegada. No modifica el daño.
@export_range(0.05, 1.5, 0.05, "suffix:m") var landing_roll_min_drop: float = 0.25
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

# --- DASH ---
@export var dash_speed = 25.0
@export var dash_duration = 0.2
@export var dash_cooldown_max = 1.0
## Se descuenta al iniciar el dash hacia adelante. Sin stamina suficiente no se ejecuta.
@export_range(0.0, 100.0, 1.0) var dash_stamina_cost := 8.0

@export_group("Esquiva direccional")
## Se descuenta una vez al iniciar cada esquiva, incluidas las encadenadas.
@export_range(0.0, 100.0, 1.0) var dodge_stamina_cost := 8.0
## Recorrido de la esquiva. La velocidad sube tras el empujón y baja hasta la de salida.
@export_range(1.0, 6.0, 0.1, "suffix:m") var dodge_distance := 3.6
## Duración del impulso y del salto corto sobre suelo plano.
@export_range(0.15, 0.50, 0.01, "suffix:s") var dodge_duration := 0.35
## Velocidad que deja sobre la carrera la esquiva hacia delante con Shift. Entra como
## impulso del bunny hop: se pierde al fallar el timing y no se acumula al repetirla.
@export_range(0.0, 6.0, 0.25, "suffix:m/s") var sprint_dodge_boost := 3.0
## Paso a ras de suelo al bloquear o apuntar. Comparte la recuperación.
@export_range(0.0, 100.0, 1.0) var defensive_step_stamina_cost := 4.0
@export_range(0.25, 1.5, 0.05, "suffix:m") var defensive_step_distance := 1.30
@export_range(0.15, 0.40, 0.01, "suffix:s") var defensive_step_duration := 0.26
@export_range(0.0, 0.4, 0.01, "suffix:s") var dodge_recovery := 0.06
## Cuánto antes de terminar se acepta la siguiente esquiva.
@export_range(0.0, 0.3, 0.01, "suffix:s") var dodge_buffer := 0.18
@export_group("")

# --- SALTO PROTOTYPE ---
@export var jump_base_force = 2.0
## Tras dejar el suelo con Espacio mantenido (pasar la orilla, resbalar del borde),
## soltar dentro de este margen todavía salta. Más tarde, la carga se cancela.
@export_range(0.0, 0.3, 0.01, "suffix:s") var jump_coyote_time: float = 0.12
var _jump_coyote_left := 0.0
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
@export var bhop_max_speed: float = 13         # Velocidad tope controlada (evita salir disparado)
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
## Tracción para girar o invertir la marcha. Más bajo = mayor inercia; a mayor velocidad se necesita más tiempo para cambiar de rumbo.
@export_range(2.0, 40.0, 0.5, "suffix:m/s²") var ground_turn_acceleration: float = 12.0
## Frenado (m/s²) cuando la velocidad objetivo baja con input activo (soltar Shift, quedarse sin estamina, aterrizar de un bhop).
@export_range(1.0, 30.0, 0.5, "suffix:m/s²") var speed_decay_rate: float = 6.0
@export_group("")

# --- STAMINA ---
@export var max_stamina: float = 100.0
## Costo mínimo al saltar sin carga.
@export_range(0.0, 100.0, 1.0) var jump_stamina_cost: float = 4.0
## Costo al saltar con la carga máxima.
@export_range(0.0, 100.0, 1.0) var charged_jump_stamina_cost: float = 10.0
@export var stamina_recover_rate: float = 14.0   # Por segundo
## Multiplicador de recarga mientras el personaje corre.
@export_range(0.0, 1.0, 0.05) var running_stamina_recover_multiplier: float = 0.5
@export var stamina_recover_delay: float = 1.0  # Segundos tras dejar de gastar
## Lo mismo tras un golpe o un bloqueo. No acorta la espera pendiente de otra acción.
@export var melee_stamina_recover_delay: float = 0.45

# --- COMBATE ---
@export_group("Combate")
## Combate enlazado: el clic siempre golpea, nada se pierde al esquivar o recibir un
## golpe y la guardia sale de la recuperación. Apagado, las reglas anteriores.
@export var fluid_combat := true:
	set(value):
		fluid_combat = value
		_melee.fluid = value
## Prueba: con la guardia mantenida, el clic de ataque justo antes del impacto desvía y ese
## golpe sigue como réplica. A cambio, el toque de guardia aturde menos y no abre réplica.
## Solo para quien juega; los bots desvían como siempre. Necesita el combate enlazado.
@export var click_deflect := true:
	set(value):
		click_deflect = value
		_apply_click_deflect()
## Segundos antes del impacto en que vale ese clic.
@export_range(0.05, 0.30, 0.01) var click_deflect_window := 0.15:
	set(value):
		click_deflect_window = value
		_melee.guard.click_window = value
## Grados que se cierra el campo de visión al conectar un golpe (el doble al desviar).
## Nunca mueve la mira. 0 lo apaga.
@export_range(0.0, 4.0, 0.25) var hit_fov_pulse := 1.5
@export_group("")

# --- VITALIDAD ---
@export_group("Vitalidad")
@export var max_vitality: float = 100.0
## Trauma recuperado por segundo (el daño por heridas solo se cura con tratamiento).
@export var trauma_recovery_rate: float = 0.5
@export_group("")

# --- CONCENTRACIÓN ---
@export_group("Concentración")
## Recurso de las habilidades (hoy, la telequinesis). No gasta estamina ni le afecta la carga.
@export var max_concentration: float = 100.0
@export var concentration_recover_rate: float = 8.0   # Por segundo
@export var concentration_recover_delay: float = 1.0  # Segundos tras dejar de usar una habilidad

# --- POSTURA ---
@export_group("Postura")
@export var max_posture: float = 100.0
## Postura recuperada por segundo, tras la espera.
@export var posture_recovery_rate: float = 25.0
@export var posture_recovery_delay: float = 1.0
## Expuesto (postura rota) se recupera a este múltiplo, para que dure unos 2 s.
@export_range(1.0, 4.0, 0.25) var exposed_recovery_multiplier: float = 2.0
@export_group("")

# --- EQUILIBRIO ---
@export_group("Equilibrio")
## Lo que mantiene en pie. Al agotarse el personaje se cae (ragdoll).
@export var max_balance: float = 100.0
## Equilibrio recuperado por segundo, tras la espera.
@export var balance_recovery_rate: float = 25.0
@export var balance_recovery_delay: float = 1.0
## Expuesto, cada golpe o empujón quita este múltiplo de equilibrio.
@export_range(1.0, 6.0, 0.25) var exposed_balance_multiplier: float = 4.0
@export_group("")

# --- CHOQUES ---
@export_group("Choques")
## Velocidad contra la superficie por debajo de la cual el golpe no cuenta.
@export_range(1.0, 20.0, 0.5, "suffix:m/s") var collision_min_speed: float = 4.0
## Un dash o una esquiva a toda velocidad se tratan como máximo a esta velocidad.
@export_range(5.0, 40.0, 0.5, "suffix:m/s") var collision_cap_speed: float = 16.0
@export_range(1.0, 30.0, 0.5, "suffix:m/s") var collision_trauma_min_speed: float = 8.0
@export var collision_trauma_per_speed: float = 5.0
@export_range(1.0, 30.0, 0.5, "suffix:m/s") var collision_wound_min_speed: float = 15.0
@export var collision_wounds_per_speed: float = 6.0
@export_range(0.0, 30.0, 0.5, "suffix:m/s") var collision_posture_min_speed: float = 3.5
@export var collision_posture_per_speed: float = 10.0
## Tiempo mínimo entre dos choques.
@export_range(0.0, 2.0, 0.05, "suffix:s") var collision_cooldown: float = 0.5
## Espera antes de confirmar un choque; un agarre o salto de pared lo anula.
@export_range(0.0, 0.5, 0.01, "suffix:s") var collision_grace: float = 0.1
@export_group("")

# --- TROPIEZO ---
@export_group("Tropiezo")
## Velocidad hacia el obstáculo desde la que se tropieza. Caminando no ocurre.
@export_range(2.0, 12.0, 0.1, "suffix:m/s") var trip_min_speed: float = 3.5
## Desde esta velocidad no hay forma de mantenerse en pie: se cae (ragdoll).
@export_range(4.0, 20.0, 0.1, "suffix:m/s") var trip_fall_speed: float = 7.5
## Alturas sobre los pies que enganchan. Más bajo se pisa; más alto es un choque.
@export_range(0.02, 0.3, 0.01, "suffix:m") var trip_min_height: float = 0.08
@export_range(0.2, 0.9, 0.01, "suffix:m") var trip_max_height: float = 0.5
@export_range(0.3, 2.0, 0.05, "suffix:s") var stumble_duration: float = 0.85
## Equilibrio perdido por cada m/s del tropiezo.
@export var trip_balance_per_speed: float = 7.0
@export_group("")

# --- EMPUJONES Y CHOQUES ---
@export_group("Empujones")
## Un empujón más lento que esto solo desplaza.
@export_range(0.3, 4.0, 0.1, "suffix:m/s") var push_min_speed: float = 0.8
## Velocidad máxima que cuenta: un solo empujón nunca agota el equilibrio entero.
@export_range(1.0, 8.0, 0.1, "suffix:m/s") var push_cap_speed: float = 3.5
@export var push_balance_per_speed: float = 11.0
## Cuánto se puede seguir caminando mientras te empujan (fracción de la marcha).
@export_range(0.0, 1.0, 0.05) var push_control: float = 0.45
## Chocar corriendo contra algo desde esta velocidad te deja en el suelo.
@export_range(5.0, 20.0, 0.5, "suffix:m/s") var crash_fall_speed: float = 11.0
@export_group("")

# --- OBJETOS QUE CAEN O GOLPEAN ---
@export_group("Objetos que golpean")
## Masa del cuerpo: cuánto lo mueve un golpe.
@export_range(30.0, 150.0, 1.0, "suffix:kg") var body_mass: float = 72.0
## Velocidad que tendría que darle un objeto para tirarlo, de lado y desde arriba.
@export_range(0.5, 8.0, 0.1, "suffix:m/s") var object_fall_speed: float = 2.4
@export_range(0.5, 8.0, 0.1, "suffix:m/s") var object_fall_speed_above: float = 1.4
## Peso que aguanta de pie sobre la cabeza. Con más, las piernas ceden.
@export_range(5.0, 200.0, 1.0, "suffix:kg") var overhead_limit: float = 40.0
## Por debajo de este impulso (kg × m/s) el golpe de un objeto no hace daño.
@export var crush_min_impulse: float = 90.0
@export var crush_trauma_per_impulse: float = 0.09
@export_group("")

# --- DAÑO POR CAÍDA ---
@export_group("Daño por caída")
## Por debajo de esta velocidad de impacto no hay trauma.
@export_range(5.0, 40.0, 0.5, "suffix:m/s") var fall_trauma_min_speed: float = 10.0
@export var fall_trauma_per_speed: float = 6.0
## Por encima de esta velocidad la caída también causa heridas.
@export_range(5.0, 40.0, 0.5, "suffix:m/s") var fall_wound_min_speed: float = 18.0
@export var fall_wounds_per_speed: float = 8.0
## La postura se pierde desde esta velocidad, en aterrizajes fuertes.
@export_range(0.0, 40.0, 0.5, "suffix:m/s") var fall_posture_min_speed: float = 6.0
@export var fall_posture_per_speed: float = 12.0
## Fracción de las consecuencias que quedan si se amortigua con una rodada.
@export_range(0.0, 1.0, 0.05) var rolled_landing_factor: float = 0.4
@export_group("")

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
## Desde esta velocidad el torso se inclina sin cambiar el ritmo de los apoyos.
@export_range(5.0, 40.0, 0.5, "suffix:m/s") var superhuman_speed: float = 12.5
## Inclinación adicional del pecho en el sprint sobrehumano, en grados. La pelvis pone un tercio.
@export_range(0.0, 45.0, 0.5, "suffix:°") var superhuman_lean: float = 34.0
@export_group("Animation Transitions")
@export_range(0.1, 0.5, 0.01, "suffix:s") var locomotion_blend_time: float = 0.24
## Tiempo para inclinarse al acelerar y enderezarse al frenar.
@export_range(0.1, 0.5, 0.01, "suffix:s") var jedi_blend_time: float = 0.25
@export_range(4.0, 20.0, 0.5) var stride_response: float = 8.0
@export_group("")
var is_jedi_sprinting: bool = false

# --- VARIABLES DE ESTADO ---
## Menú de inventario abierto: ver set_inventory_open.
var inventory_open := false
signal inventory_toggled(open: bool)
const INVENTORY_REACH := 2.5
var _inventory_weapon: StringName = &"unarmed"

var is_crouching: bool:
	get:
		return _stance.crouching
	set(value):
		_stance.crouching = value
var is_prone: bool:
	get:
		return _stance.prone
	set(value):
		_stance.prone = value
var default_height: float:
	get:
		return _stance.default_height
	set(value):
		_stance.default_height = value
var crouch_height: float:
	get:
		return _stance.crouch_height
	set(value):
		_stance.crouch_height = value
var prone_height: float:
	get:
		return _stance.prone_height
	set(value):
		_stance.prone_height = value
var is_sliding: bool:
	get:
		return _ground.sliding
var is_rolling: bool:
	get:
		return _ground.rolling
var is_air_flipping: bool:
	get:
		return _air.flipping
# El despegue habilita un solo giro. La dirección se fija al pulsar C.
var is_diving: bool:
	get:
		return _dive.is_diving
var is_tackling: bool:
	get:
		return _dive.is_tackling
var dive_cooldown: float:
	get:
		return _dive.dive_cooldown

var dash_timer: float:
	get:
		return _dash.timer
	set(value):
		_dash.timer = value
var dash_cooldown: float:
	get:
		return _dash.cooldown
	set(value):
		_dash.cooldown = value
var is_dashing: bool:
	get:
		return _dash.active
	set(value):
		_dash.active = value
var is_dodging: bool:
	get:
		return _dash.dodging

# Salto Prototype
var jump_charge: float:
	get:
		return _jump.charge
	set(value):
		_jump.charge = value
var max_jump_charge: float:
	get:
		return _jump.max_charge
	set(value):
		_jump.max_charge = value
var is_charging: bool:
	get:
		return _jump.charging
	set(value):
		_jump.charging = value
var jump_cooldown: float:
	get:
		return _jump.cooldown
	set(value):
		_jump.cooldown = value

# Agarre de bordes
var is_ledge_hanging: bool:
	get:
		return _ledge.is_ledge_hanging
var is_ledge_climbing: bool:
	get:
		return _ledge.is_ledge_climbing

var _wall_run := preload("res://scripts/player/wall_run.gd").new()
var is_wall_running: bool:
	get:
		return _wall_run.active

# Salto de pared
var _air_jump_requested: bool = false

var is_hard_landing: bool:
	get:
		return _landing.recovery_left > 0.0

# Tumbarse y levantarse desde boca abajo: sin desplazamiento mientras dura el clip.
var _prone_transition_left := 0.0
var _prone_transition_clip := ""
var _prone_transition_duration := 0.0
var is_rising_from_prone: bool:
	get:
		return _prone_transition_left > 0.0 and not _prone_transition_clip.begins_with("prone_get_down")
var is_lying_down: bool:
	get:
		return _prone_transition_left > 0.0 and _prone_transition_clip.begins_with("prone_get_down")

# Bunny Hop
var bhop_speed_bonus: float:
	get:
		return _bhop.bhop_speed_bonus
	set(value):
		_bhop.bhop_speed_bonus = value
var bhop_chain_count: int:
	get:
		return _bhop.bhop_chain_count
	set(value):
		_bhop.bhop_chain_count = value
var time_since_landed: float:
	get:
		return _bhop.time_since_landed
	set(value):
		_bhop.time_since_landed = value
var was_in_air: bool:
	get:
		return _bhop.was_in_air
	set(value):
		_bhop.was_in_air = value
var bhop_window_active: bool:
	get:
		return _bhop.bhop_window_active
	set(value):
		_bhop.bhop_window_active = value
var last_bhop_time: float:
	get:
		return _bhop.last_bhop_time
	set(value):
		_bhop.last_bhop_time = value
var _bhop_landing_queued: bool:
	get:
		return _bhop._bhop_landing_queued
	set(value):
		_bhop._bhop_landing_queued = value
# Espacio pulsado con Shift en la ventana del bhop: se decide al soltar (toque = bhop, mantener = salto cargado).

# El depurador y las acciones comparten un solo saldo por personaje.
var _stamina_pool := preload("res://scripts/player/stamina_pool.gd").new(max_stamina)
# Misma regla de gasto, espera y recuperación que la estamina, con su propio saldo.
var _concentration_pool := preload("res://scripts/player/stamina_pool.gd").new(max_concentration)
## Atributos y su efecto sobre costos y recursos. Se reemplaza en _ready con los niveles del perfil.
const CharacterStats = preload("res://scripts/stats/character_stats.gd")
var stats := CharacterStats.new()
var _base_max_stamina := 100.0
const VitalityPool = preload("res://scripts/stats/vitality_pool.gd")
## Trauma, heridas y conciencia. Reemplazado en _ready según el perfil.
var vitality := VitalityPool.new(100.0)
var _base_max_vitality := 100.0
const PosturePool = preload("res://scripts/stats/posture_pool.gd")
const FallImpact = preload("res://scripts/stats/fall_impact.gd")
## Defensa. Rota, el personaje queda expuesto. Reemplazado en _ready según el perfil.
var posture := PosturePool.new(100.0)
## Lo que lo mantiene en pie. Roto, se cae.
var balance := PosturePool.new(100.0)
const CollisionImpact = preload("res://scripts/player/collision_impact.gd")
const RagdollController = preload("res://scripts/ragdoll/ragdoll_controller.gd")
@onready var _ragdoll := RagdollController.new()
const LooseImpact = preload("res://scripts/player/loose_impact.gd")
const Grapple = preload("res://scripts/ragdoll/grapple.gd")
const BodyCore = preload("res://scripts/ragdoll/body_core.gd")
## Lo que tocan los ragdolls ajenos mientras está de pie.
@onready var _core := BodyCore.new()
## Objetos sueltos que lo golpean o le pesan encima.
var _loose := LooseImpact.new()
## Agarre del tackle, cuando es él quien se lanza.
var _grapple := Grapple.new()

## Derribo (pista de obstáculos): el cuerpo pasa a ragdoll activo y se levanta solo.
signal knocked_down
signal got_up
@export_group("Derribo")
## Fuerza de los músculos al caer (0 = muñeco de trapo, 1 = rígido).
@export_range(0.0, 1.0) var knockdown_muscles := 0.8
## Los músculos se relajan a esta fracción al poco de caer.
@export_range(0.0, 1.0) var knockdown_relaxed := 0.45
## Tiempo mínimo en el suelo y máximo antes de levantarse a la fuerza (s).
@export var knockdown_min_time := 1.2
@export var knockdown_max_time := 5.0
## Duración de la mezcla del cuerpo tirado a la animación de pie (s).
## Duración total de levantarse, desde que el cuerpo deja de ser ragdoll.
@export var knockdown_get_up_time := 1.5
## Del ragdoll a la primera pose de la animación, que mientras tanto espera quieta.
const GET_UP_BLEND := 0.35
const GET_UP_SETTLE := 0.25
## Avance de la cadera respecto del origen en el primer cuadro de cada clip (metros del
## rig, ver tools/build_character_poses.gd).
const GET_UP_HIPS := {"prone_get_up": -0.08, "supine_get_up": -0.32}
@export_group("")
## Mínimo en el suelo para quien cae por su propio tackle: se levanta antes que el otro.
const TACKLER_MIN_TIME := 0.7
## Los músculos ceden con el golpe y reaccionan enseguida (s), para no caer tiesos.
const IMPACT_SLACK := 0.25
const SLACK_TIME := 0.1
const REACT_TIME := 0.3
const RELAX_TIME := 1.0
## Desde esta masa (kg), un objeto encima impide levantarse. Consciente, empieza a
## apartarlo a los PUSH_OFF_DELAY s, cada vez con más fuerza (hasta PUSH_OFF m/s²).
const PIN_MASS := 15.0
const PUSH_OFF_DELAY := 0.8
const PUSH_OFF := 9.0
const PUSH_OFF_RAMP := 3.0
## Tope: pase lo que pase, no se queda atrapado para siempre (s).
const PINNED_MAX_TIME := 9.0
## Entre dos golpes de objetos que hacen daño (s).
const CRUSH_COOLDOWN := 0.6
## Tiempo extra en el suelo por cada kg × m/s del golpe (s).
const CRUSH_DAZE := 0.003
var is_knocked_down := false
## Hay algo pesado encima y no puede levantarse.
var is_pinned := false
var _pinned_time := 0.0
var _crush_wait := 0.0
var _knockdown_least := 0.0
## Cayó por lanzarse él.
var _own_tackle := false
## Velocidad que llevaba antes de chocar con otro personaje, y pasos que sigue valiendo.
var _momentum := Vector3.ZERO
var _momentum_left := 0
## Levantándose: sin control hasta que termina la mezcla.
var is_getting_up: bool:
	get:
		return _get_up_left > 0.0
## Suspendido por la telequinesis de otro personaje.
var is_lifted := false
## Rigidez del cuerpo suspendido: conserva la forma pero cuelga.
const LIFTED_MUSCLES := 0.3
## Pasos de física entre las dos velocidades que se comparan al estrellarse.
const FLIGHT_STEPS := 6
var _flying := false
var _flight: Array[Vector3] = []
var _knockdown_time := 0.0
var _knockdown_still := 0.0
var _get_up_left := 0.0
var _get_up_clip := ""
## Rumbo global del cuerpo al empezar a levantarse y su giro respecto del personaje.
var _get_up_heading := 0.0
var _get_up_offset := 0.0
var _knockdown_weapon := &"unarmed"
var _collision := CollisionImpact.new()
## Velocidad contra la pared del último choque confirmado (m/s).
var last_collision_speed := 0.0
## Un choque confirmado: velocidad contra la superficie (m/s).
signal collided(speed: float)
## El cuerpo de `other` salió despedido contra él y le hace daño.
signal struck_by(other: CharacterBody3D)
var _base_max_posture := 100.0
var _base_max_balance := 100.0
## Velocidad de impacto de la última caída con aterrizaje fuerte (m/s).
var last_fall_speed := 0.0
## Postura rota: sigue en pie, pero no ataca, no se cubre ni esquiva.
var is_exposed: bool:
	get:
		return posture.is_broken
var stamina: float:
	get:
		return _stamina_pool.current
	set(value):
		_stamina_pool.current = value
var stamina_recover_timer: float:
	get:
		return _stamina_pool.recovery_left
var concentration: float:
	get:
		return _concentration_pool.current
	set(value):
		_concentration_pool.current = value

# Crouch Jump
var is_crouch_jumping: bool:
	get:
		return _jump.crouch_jumping
	set(value):
		_jump.crouch_jumping = value
var wants_uncrouch: bool:
	get:
		return _stance.wants_uncrouch
	set(value):
		_stance.wants_uncrouch = value
@export var crouch_jump_boost = 2.5

## Costo efectivo: el costo base (nivel 0) reducido por el dominio de la acción y por la
## Resistencia.
func action_cost(base_cost: float, action: StringName = &"") -> float:
	return base_cost * stats.cost_factor(action) * stats.stamina_cost_factor() * load_effect(ItemCatalog.Effect.STAMINA_COST)


## Velocidad máxima del sprint: la del inspector (nivel 0) más lo que suma el Atleticismo.
func sprint_speed() -> float:
	return speed_run * stats.sprint_speed_multiplier()


## Factor de la carga sobre velocidad, salto o estamina (1 = sin efecto).
func load_effect(effect: int) -> float:
	return ItemCatalog.load_effect(load_ratio(), effect) if inventory else 1.0


## Peso en brazos: la caja, el balón o el objeto suelto que sostiene (kg).
func held_weight() -> float:
	return held_object.mass if is_instance_valid(held_object) else 0.0


## Peso que lleva encima: el inventario más lo que tiene en brazos (kg).
func carried_weight() -> float:
	return (inventory.total_weight() if inventory else 0.0) + held_weight()


## Fracción de la capacidad ocupada por todo lo que lleva; supera 1 con sobrecarga.
func load_ratio() -> float:
	if inventory == null:
		return 0.0
	return carried_weight() / maxf(inventory.total_capacity(), 0.001)


## Bunny hop: con Shift, de pie, sin sobrecarga y con estamina para el apoyo.
func _can_bunny_hop() -> bool:
	return (bhop_enabled and not is_overloaded() and movement_input.is_held(&"sprint")
		and not is_crouching and not is_prone and stamina >= action_cost(bhop_stamina_cost, &"bunny_hop"))


## Con sobrecarga no se puede esprintar.
func is_overloaded() -> bool:
	return inventory != null and ItemCatalog.load_level(load_ratio()) == ItemCatalog.Load.OVERLOADED

func _spend_stamina(cost: float, action: StringName = &"") -> bool:
	# Un personaje inconsciente o muerto no ejecuta acciones.
	if not vitality.is_conscious() or posture.is_broken:
		return false
	var delay := stamina_recover_delay
	if fluid_combat and action in [&"melee_punch", &"melee_kick", &"melee_weapon", &"melee_block"]:
		delay = maxf(melee_stamina_recover_delay, _stamina_pool.recovery_left)
	return _stamina_pool.try_spend(action_cost(cost, action), delay)

## Gasto de las habilidades. Sin conciencia o sin postura tampoco se puede concentrar.
func _spend_concentration(cost: float) -> bool:
	if not vitality.is_conscious() or posture.is_broken:
		return false
	return _concentration_pool.try_spend(cost, concentration_recover_delay)

## Conecta el combate cuerpo a cuerpo con los recursos de este personaje.
func _setup_melee() -> void:
	var context := MeleeController.Context.new()
	context.body = self
	context.stats = stats
	context.posture = posture
	context.posture_delay = posture_recovery_delay
	context.lose_balance = lose_balance
	context.spend_stamina = _spend_stamina
	context.refund_stamina = func(amount: float, action: StringName) -> void:
		stamina = minf(stamina + action_cost(amount, action), max_stamina)
	context.take_damage = func(trauma: float) -> void: take_damage(trauma)
	context.is_evading = func() -> bool: return is_dashing or has_queued_dodge()
	context.set_camera_side = _camera_controller.set_shoulder_side
	context.rod_grip = _weapons.pose.rod_grip
	_melee.setup(context)
	_melee.fluid = fluid_combat

func _apply_click_deflect() -> void:
	_melee.click_deflect = click_deflect and movement_input != null and movement_input.uses_device_input


## Lanza el arma desde la mano. Sigue el mismo costo y alcance que los objetos.
func _throw_weapon(weapon: StringName, from: Transform3D, power: float) -> void:
	if inventory.remove(weapon) == 0:
		return
	abilities.reveal()
	var item := ItemPickup.create(weapon)
	var cost := (5.0 + 0.7 * item.mass) * power
	# Con la estamina agotada aún se puede soltar el arma con un tiro corto.
	if cost > 0.0 and not _spend_stamina(cost, &"throw_object"):
		power = 0.0
	var speed := lerpf(6.0, 15.0, power) * (1.0 + 0.30 * stats.efficiency(&"fuerza"))
	speed /= sqrt(1.0 + 0.20 * maxf(item.mass - 0.6, 0.0))
	get_parent().add_child(item)
	item.global_transform = from.orthonormalized()
	var view := -player_camera.global_basis.z.normalized()
	var end := player_camera.global_position + view * 18.0
	var ray := PhysicsRayQueryParameters3D.create(player_camera.global_position, end, collision_mask | 2, [get_rid(), item.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty() and (hit.position - from.origin).dot(view) > 0.5:
		end = hit.position
	var aim := from.origin.direction_to(end)
	# Las varas giran de punta a punta; las armas de fuego, más despacio.
	var spin := global_basis.x.normalized() * (-11.0 if MeleeCatalog.is_weapon(weapon) else -6.0)
	item.launch(self, aim * speed + velocity, spin)

## Los objetos sueltos vuelven al inventario si queda sitio en su pila.
func _stow_item(body: RigidBody3D) -> bool:
	return body is ItemPickup and pick_up(body) > 0


# --- MENÚ DE INVENTARIO ---
## Abierto, el personaje se agacha, deja la mochila en el suelo y revisa el equipo
## sin moverse. Las armas se enfundan y la elegida vuelve a la mano al cerrar.

## Recoge lo que quepa de un objeto suelto. Devuelve cuántas unidades guardó.
func pick_up(item: Node) -> int:
	if not item is ItemPickup or not is_instance_valid(item) or item.is_queued_for_deletion():
		return 0
	var added := inventory.add(item.item_id, item.count)
	if added > 0:
		item.take(added)
	return added


## Suelta unidades de un objeto delante del personaje. Devuelve el objeto creado.
func drop_item(id: StringName, amount := 1) -> RigidBody3D:
	var removed := inventory.remove(id, amount)
	if removed == 0:
		return null
	if _inventory_weapon == id:
		_inventory_weapon = &"unarmed"
	var item: RigidBody3D = ItemPickup.create(id, removed)
	var forward := -global_basis.z.normalized()
	var side := global_basis.x.normalized() * randf_range(-0.3, 0.3)
	get_parent().add_child(item)
	item.global_position = global_position + forward * 0.85 + side + Vector3.UP * 0.35
	item.rotation.y = randf() * TAU
	return item


## Objetos sueltos al alcance, del más cercano al más lejano.
func nearby_items(radius := INVENTORY_REACH) -> Array[RigidBody3D]:
	var found: Array[RigidBody3D] = []
	for node in get_tree().get_nodes_in_group(ItemPickup.ITEMS):
		var item := node as RigidBody3D
		if item == null or item == held_object or item.is_queued_for_deletion():
			continue
		var offset := item.global_position - global_position
		if absf(offset.y) < 1.6 and Vector2(offset.x, offset.z).length() <= radius:
			found.append(item)
	found.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(global_position) < b.global_position.distance_squared_to(global_position))
	return found


## En el suelo, consciente, de pie o agachado y con las manos libres.
func can_open_inventory() -> bool:
	return is_on_floor() and _hands_free() and not is_charging


## Abre o cierra el menú. Devuelve false si ahora no se puede abrir.
func set_inventory_open(open: bool) -> bool:
	if open == inventory_open:
		return true
	if open:
		if not can_open_inventory():
			return false
		inventory_open = true
		_inventory_weapon = _weapons.equipped
		_weapons.select(&"unarmed")
		wants_uncrouch = false
		if not is_crouching:
			is_crouching = true
			apply_crouch(true)
	else:
		inventory_open = false
		# Se queda agachado solo si sigue manteniendo la tecla de agacharse.
		if is_crouching and not movement_input.is_held(&"crouch"):
			wants_uncrouch = true
		if _weapons.owns(_inventory_weapon):
			_weapons.select(_inventory_weapon)
		_inventory_weapon = &"unarmed"
	_gear.pack_out_target = inventory_open
	inventory_toggled.emit(inventory_open)
	return true


# --- MANOS ---
## La mano principal lleva el arma (0–4 o rueda hacia abajo). La secundaria, lo que se
## elige con la rueda hacia arriba: mano libre, pistola, botiquín, venda o una habilidad.
## La katana se toma con una o con las dos, y las armas cortas (daga y vara corta) pueden
## acompañar a otra de una mano. Rifle y vara larga ocupan las dos manos; la pistola usa las dos si la otra está libre.

## F: con la mano libre recoge e interactúa; con algo en ella, lo usa.
func _press_function() -> void:
	if is_ledge_hanging or is_ledge_climbing:
		return
	# Lo que se lleva en brazos se suelta con la misma tecla.
	if held_object:
		_carry.use_requested = true
		return
	# Lo que flota con telequinesis se suelta con F.
	if _tk.held:
		_tk.release()
		return
	# Agarrado de un asa, F la suelta; con la mano libre frente a una, la agarra.
	if _push.grabbing:
		_push.release()
		return
	if _off_hand.hand_free and is_on_floor() and not PushAction.find_handle(self).is_empty():
		_grab_requested = true
		return
	# Con una habilidad, F recoge si hay algo al alcance; si no, la lanza. Pedida al
	# final del gesto de la anterior, sale cuando acaba.
	if abilities.selected != &"" and _carry.find(collision_shape.shape.height, stats.efficiency(&"fuerza")) == null:
		abilities.press()
		return
	if _off_hand.busy:
		return
	match _off_hand.item:
		&"shield":
			_sync_combat_stance()
			if _off_hand_usable() or _melee.must_wait():
				_melee.press(&"shield_bash", movement_input.get_move_vector(), _melee_running())
		&"pistol":
			_off_hand_shot = true
		&"grenade":
			_grenade_requested = true
		&"medkit", &"bandage":
			if _off_hand_usable():
				_off_hand.start_use()
		&"knife", &"baton":
			_sync_combat_stance()
			if (_off_hand_usable() or _melee.must_wait()) and not _weapons.switching:
				_melee.press(&"offhand_strike", movement_input.get_move_vector(), _melee_running())
		_:
			_carry.use_requested = true
			_cast_requested = _off_hand.item == OffHand.TELEKINESIS


## Lo que hay en la mano principal, o lo que sacará al terminar el cambio.
func _main_hand() -> StringName:
	return _weapons._pending if _weapons._pending != &"" else _weapons.equipped


## El arma principal, aunque esté guardada un momento por el menú o una caída.
func _kept_main() -> StringName:
	if inventory_open:
		return _inventory_weapon
	return _knockdown_weapon if _knockdown_weapon != &"unarmed" else _main_hand()


## Con un arma de una mano y otra corta en el inventario, lleva una en cada mano.
func _pair_weapons(main: StringName) -> void:
	if OffHand.occupies(_off_hand.item):
		return
	var partner := _off_hand.partner_of(main, inventory)
	if partner != &"":
		_off_hand.choose(partner)


## Elegir un arma de dos manos vacía la secundaria; la única pistola no va en las dos.
func _make_room_for(weapon: StringName) -> void:
	if OffHand.occupies(_off_hand.item) and OffHand.two_handed(weapon):
		_off_hand.choose(OffHand.FREE)
	elif _off_hand.item == weapon and not _off_hand.available(weapon, weapon, inventory):
		_off_hand.choose(OffHand.FREE)
	_pair_weapons(weapon)


func _cycle_off_hand() -> void:
	if inventory_open or held_object:
		return
	var main := _main_hand()
	var next := _off_hand.next(main, inventory)
	_off_hand.choose(next)
	# Ocupar la segunda mano guarda un arma de dos manos.
	if OffHand.occupies(next) and OffHand.two_handed(main):
		_weapons.select(&"unarmed", true)


func _cycle_main_hand() -> void:
	if inventory_open or held_object or _melee.is_busy:
		return
	var slots: Array = _weapons.SLOTS
	var start := slots.find(_main_hand())
	for step in range(1, slots.size() + 1):
		var slot: StringName = slots[(start + step) % slots.size()]
		if not _weapons.owns(slot):
			continue
		# La única pistola ya está en la mano secundaria.
		if slot == _off_hand.item and slot not in OffHand.BLADES and not _off_hand.available(slot, slot, inventory):
			continue
		if slot != &"unarmed" and not _can_handle_weapons():
			return
		_make_room_for(slot)
		_weapons.select(slot, true)
		return


func has_shield() -> bool:
	return _off_hand.item == &"shield"


## Toma o guarda el escudo desde el menú de inventario.
func toggle_shield() -> void:
	if has_shield():
		_off_hand.choose(OffHand.FREE)
		return
	if not inventory.has(&"shield"):
		return
	if inventory_open:
		if OffHand.two_handed(_inventory_weapon):
			_inventory_weapon = &"unarmed"
	elif OffHand.two_handed(_main_hand()):
		_weapons.select(&"unarmed", true)
	_off_hand.choose(&"shield")


func _off_hand_usable() -> bool:
	return (_can_handle_weapons() or (_off_hand.item in [&"pistol", &"grenade"] and _can_shoot_sliding())) \
		and not inventory_open and not _push.active


func _update_off_hand(delta: float) -> void:
	var main := _kept_main()
	_off_hand.validate(main, inventory)
	if OffHand.occupies(_off_hand.item) and OffHand.two_handed(main):
		_off_hand.choose(OffHand.FREE)
	var usable := _off_hand_usable()
	if not usable:
		_off_hand.cancel_use()
	var finished := _off_hand.tick(delta)
	if finished != &"":
		_consume(finished)
	_update_telekinesis(delta, usable)
	var aim: Vector3
	if _weapons.equipped in _weapons.GUNS and _weapons.pose.gripping():
		aim = _weapons.pose.aim_point
	else:
		aim = to_local(_weapons.sight_point())
	_off_hand_pose.aim_point = aim
	_off_hand_pose.gun_beside = _weapons.equipped in _weapons.GUNS
	_off_hand_pose.side = -_melee.lead_side
	_off_hand_pose.allowed = usable or _off_hand.cast_left > 0.0 or _tk.held != null
	_melee.shield = has_shield()
	var paired: bool = _off_hand.item in OffHand.BLADES
	_melee.off_weapon = _off_hand.item if paired and _weapons.equipped == main else &""
	_melee.both_hands = _off_hand.item == OffHand.GRIP and _weapons.equipped in OffHand.GRIPPABLE and not held_object
	_weapons.pose.both_target = _melee.both_hands
	_weapons.pose.off_model = _off_hand_pose.model if paired else null
	# El escudo sigue cubriendo durante el paso defensivo.
	if _melee.shield and not inventory_open and _hands_free(true):
		_off_hand_pose.allowed = true
	# Arrastrándose, el brazo avanza con el cuerpo salvo mientras se usa.
	if _is_crawling() and not (_off_hand.busy or _off_hand.aim_left > 0.0 or _tk.held):
		_off_hand_pose.allowed = false
	_off_hand_pose.show_item = not inventory_open and not held_object and not is_on_ladder
	_weapons.pose.support_free = _off_hand.hand_free and not held_object
	_grenade_wait = maxf(0.0, _grenade_wait - delta)
	if _grenade_requested:
		_grenade_requested = false
		if usable and _off_hand.item == &"grenade" and throw_grenade():
			_off_hand.start_throw()
	if _off_hand_shot:
		_off_hand_shot = false
		if usable and _off_hand.shoot():
			var muzzle: Vector3 = _off_hand_pose.model.global_transform * _off_hand_pose.muzzle
			var chest := to_global(_weapons.pose.chest())
			abilities.reveal()
			_weapons.fire_line(muzzle, chest, to_global(aim), OffHand.GUN)


## Lanza una granada hacia donde mira la cámara. El jugador la lleva en la mano
## secundaria y la lanza con F; los bots la lanzan sin cambiar de arma.
func throw_grenade() -> bool:
	if _grenade_wait > 0.0 or inventory_open or held_object or _push.active \
			or not (_can_handle_weapons(true) or _can_shoot_sliding()) or inventory.remove(&"grenade") == 0:
		return false
	_grenade_wait = GRENADE_INTERVAL
	abilities.reveal()
	var chest := to_global(_weapons.pose.chest())
	var side := -_melee.lead_side
	var from := chest - global_basis.z.normalized() * 0.45 + global_basis.x.normalized() * 0.25 * side
	var mask: int = (collision_mask & ~preload("res://scripts/stairs.gd").RAMP_LAYER) | 2
	# Pegado a una pared, sale desde el pecho.
	var query := PhysicsRayQueryParameters3D.create(chest, from, 1, [get_rid()])
	if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		from = chest
	var grenade := Grenade.new()
	get_parent().add_child(grenade)
	grenade.toss(self, from, _weapons.sight_point(), mask, _weapons.shot_landed.emit)
	return true

## Golpe de algo lanzado, de `mass` kg a `speed` m/s hacia `direction`.
func receive_thrown(direction: Vector3, mass: float, speed: float) -> void:
	last_headshot = false
	if vitality.is_dead():
		return
	var momentum := mass * speed
	take_damage(clampf(6.0 + momentum * 1.3, 0.0, 45.0))
	if vitality.is_dead() or is_knocked_down:
		return
	_melee.react(direction, momentum * 0.1, 1)
	posture.lose(momentum * 2.0, posture_recovery_delay)
	# Lo pesado ya empuja por sí solo (loose_impact.gd).
	if mass < 5.0:
		lose_balance(momentum * 2.5)
		if balance.is_broken:
			knock_down(direction * minf(momentum * 0.3, 5.0))

## Aplica un consumible terminado y lo quita del inventario.
func _consume(id: StringName) -> void:
	if inventory and inventory.remove(id, 1) == 0:
		return
	vitality.bandage()
	if id == &"medkit":
		vitality.treat(OffHand.MEDKIT_HEAL)
	_off_hand.validate(_main_hand(), inventory)


## Telequinesis: levanta el objeto bajo la mira y lo sostiene flotando.
func _start_telekinesis() -> bool:
	if _off_hand.cooldown > 0.0 or not _off_hand_usable() or held_object:
		return false
	var target := Telekinesis.find(self, player_camera)
	if target == null:
		return false
	if target is CharacterBody3D:
		abilities.reveal()
		return _tk.grab_character(target, _tk_chest())
	_tk.grab(target, _tk_chest())
	return true


## Lanza el objeto sostenido hacia la mira, con el gesto de la mano.
func _throw_telekinesis() -> void:
	if not _spend_concentration(_tk.throw_cost()):
		_tk.release()
		return
	abilities.reveal()
	var from := player_camera.global_position
	var end := from - player_camera.global_basis.z * 60.0
	var query := PhysicsRayQueryParameters3D.create(from, end, collision_mask | 2, [get_rid(), _tk.held.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var item: RigidBody3D = _tk.held
	_tk.throw(hit.get("position", end))
	# Un cuerpo lanzado ya derriba por sí solo (loose_impact.gd).
	if not item.collision_layer & preload("res://scripts/ragdoll/ragdoll_controller.gd").RAGDOLL_LAYER:
		ThrownImpact.arm(item, self)
	_off_hand.start_cast()


func _tk_chest() -> Vector3:
	return global_position + Vector3.UP * 1.3


## Sostiene el objeto: cuesta concentración y se suelta si la mano deja de estar disponible.
func _update_telekinesis(delta: float, usable: bool) -> void:
	if _tk.held == null:
		_off_hand_pose.reach_point = Vector3.ZERO
		_off_hand_pose.reaching = false
		return
	var keep := usable and _off_hand.item == OffHand.TELEKINESIS and not held_object
	if keep:
		keep = _spend_concentration(_tk.hold_cost() * delta)
	if keep:
		var aim := -player_camera.global_basis.z.normalized()
		keep = _tk.tick(_tk_chest(), aim, delta)
	if not keep:
		_tk.release()
	_off_hand_pose.reaching = _tk.held != null
	if _tk.held:
		_off_hand_pose.reach_point = to_local(_tk.held.global_position)


## Elige el arma de la mano. Con el menú abierto, la saca al cerrarlo.
func equip(slot: StringName) -> void:
	if not _weapons.owns(slot):
		return
	if inventory_open:
		_inventory_weapon = slot
	else:
		_weapons.select(slot)


## Daga y escopeta, katana y subfusil, y mazo y lanzacohetes comparten tecla. Llevando
## las dos, cada pulsación pasa a la otra; con una sola, siempre sale esa.
func _pick_shared_weapon(actions: Array[StringName]) -> Array[StringName]:
	var owned: Array[StringName] = actions.filter(func(action: StringName) -> bool:
		return action in _weapons.SLOTS and _weapons.owns(action))
	if owned.size() < 2:
		return actions
	var chosen: StringName = owned[(owned.find(_weapons.selected()) + 1) % owned.size()]
	return actions.filter(func(action: StringName) -> bool: return action == chosen or action not in owned)


## El arma en la mano, o la que sacará al cerrar el menú.
func chosen_weapon() -> StringName:
	return _inventory_weapon if inventory_open else _weapons.equipped

## Puede golpear o guardar: en el suelo, consciente, sin estar expuesto y sin otra maniobra.
func _can_melee() -> bool:
	return is_on_floor() and _hands_free()

func _hands_free(keep_defense := false, lying_down := false, sliding := false) -> bool:
	if is_knocked_down or is_getting_up or is_stumbling or held_object or not vitality.is_conscious() or is_exposed:
		return false
	if is_dashing and not (keep_defense and _dash.stepping):
		return false
	return not ((is_prone and not lying_down) or is_rising_from_prone or is_diving or (is_sliding and not sliding) or is_rolling or is_air_flipping
		or is_hard_landing or is_ledge_hanging or is_ledge_climbing or is_wall_running or is_on_ladder)

## Tumbado se usan las armas a distancia y la mano secundaria, no los golpes.
func _can_use_lying() -> bool:
	return is_prone and is_on_floor() and _prone_transition_left <= 0.0 and _hands_free(false, true)

## Deslizándose se puede disparar, pero no golpear.
func _can_shoot_sliding() -> bool:
	return is_sliding and _hands_free(true, false, true)

## Con cualquiera de las dos manos.
func is_reloading() -> bool:
	return _weapons.reload_left > 0.0 or _off_hand.reload_left > 0.0

## Las manos pueden manejar armas: de pie, agachado o tumbado.
func _can_handle_weapons(keep_defense := false) -> bool:
	return _hands_free(keep_defense) or _can_use_lying()

func _is_crawling() -> bool:
	return is_prone and get_horizontal_speed() > 0.1

func _sync_combat_stance() -> void:
	_melee.shield = has_shield()
	var combat_ready := not inventory_open and _hands_free(true)
	_melee.set_stance(combat_ready and is_on_floor(), combat_ready and not is_on_floor(), is_crouching)


## Los golpes sin arma y las patadas de carrera requieren velocidad real.
func _melee_running() -> bool:
	return movement_input.is_held(&"sprint") and _gait_speed() > speed_base * 1.3

## Quieto, de pie y sin pelear. Apuntar y disparar se puede desde la pared.
func _can_wall_lean() -> bool:
	return _can_melee() and not (is_crouching or is_charging or inventory_open or _beam.active or _push.active
		or _melee.is_busy or _melee.guard.active) and movement_input.get_move_vector().is_zero_approx()


## Q apoya en la pared. Si ya estaba apoyado, se separa y Q cambia de hombro.
func _start_wall_lean() -> bool:
	if _wall_lean.active:
		_wall_lean.stop()
		return false
	if not _can_wall_lean() or get_horizontal_speed() > 0.5 or not _wall_lean.start(self, _traversal):
		return false
	_lead_away_from_wall()
	return true


## La cámara y la mano del arma quedan del lado libre.
func _lead_away_from_wall() -> void:
	if _wall_lean.side(self) == _melee.lead_side:
		_melee.press(&"bow", Vector2.ZERO, false)


func _update_wall_lean() -> void:
	_wall_lean.update(self, _traversal, _can_wall_lean())
	if _wall_lean.active:
		_lead_away_from_wall()


## El bloqueo de pie comparte el arrastre con puños y ambas varas.
func _standing_guard() -> bool:
	return _melee.guard.active and is_on_floor() \
		and not (is_crouching or is_charging or _beam.active or _push.active or is_dashing)

func _sprint_requested() -> bool:
	return movement_input.is_held(&"sprint") and not is_overloaded()

## Un atacante te golpea. Devuelve el resultado de la guardia (MeleeGuard.Result).
## Sin equilibrio se cae; con la postura recién rota, trastabilla y queda expuesto.
func receive_melee_hit(hit) -> int:
	var was_exposed := is_exposed
	var result := _melee.receive(hit)
	if balance.is_broken or (result == MeleeController.Guard.Result.HIT and not vitality.is_conscious()):
		# El empuje horizontal ya está en velocity. Se entrega una sola vez al ragdoll.
		# Lo que arrolla, además, levanta del suelo.
		knock_down(Vector3.UP * minf(lerpf(1.8, 4.0, hit.trample), hit.knockback * 0.35))
	elif is_exposed and not was_exposed:
		_reel(hit.direction, hit.knockback)
	return result


func _posture_recovery() -> float:
	return posture_recovery_rate * stats.posture_recovery_multiplier() * (exposed_recovery_multiplier if is_exposed else 1.0)


## Resta equilibrio; expuesto, bastante más. Quien llama derriba si `balance` se rompe.
func lose_balance(amount: float) -> void:
	balance.lose(amount * (exposed_balance_multiplier if is_exposed else 1.0), balance_recovery_delay)


## Se le rompe la postura en combate: se tambalea hacia `toward`, sin control, y se
## recompone a medida que vuelve la postura. Pasos cortos: el rival debe poder alcanzarlo.
func _reel(toward: Vector3, speed: float) -> void:
	var flat := toward.slide(up_direction)
	if flat.length_squared() < 0.01 or not is_on_floor() or not _can_lose_balance():
		return
	is_dashing = false
	var time := posture.recovery_left + posture.recover_ratio * posture.max_posture / maxf(_posture_recovery(), 1.0)
	_stumble.start(flat, clampf(speed * 0.6, 0.8, 1.6), 0.1, 0.8, time, Stumble.Kind.PUSH, 0.15)
	_interrupt_for_stumble(true)


## Equilibrio y postura que quita una bala por punto de impulso del arma.
const SHOT_BALANCE := 2.0
const SHOT_POSTURE := 3.0

## Punto débil: centro de la cabeza sobre su hueso, radio y cuánto más duele ahí.
const HEAD_LIFT := 0.09
const HEAD_RADIUS := 0.15
const HEAD_MULTIPLIER := 2.0

## Si la última bala recibida dio en la cabeza.
var last_headshot := false

## Devuelve el punto donde el escudo detuvo la bala, o null si llegó al cuerpo.
func receive_shot(direction: Vector3, point: Vector3, wound: float, impulse: float) -> Variant:
	last_headshot = false
	var cover: Variant = _shield_cover(direction, point)
	if cover != null and _melee.stop_shot(direction, impulse):
		MeleeAudio.shield(self)
		return cover
	last_headshot = _hits_head(direction, point)
	if last_headshot:
		wound *= HEAD_MULTIPLIER
	take_damage(0.0, absorb_damage(wound))
	if vitality.is_dead() or is_knocked_down:
		return null
	var side := 1 if to_local(point).x > 0.0 else -1
	_melee.react(direction, impulse * 0.19, side)
	# Antes que la postura: la bala que la rompe todavía no cuenta como remate.
	lose_balance(impulse * SHOT_BALANCE)
	posture.lose(impulse * SHOT_POSTURE, posture_recovery_delay)
	if balance.is_broken:
		knock_down(direction * impulse)
	return null

## Punto donde el escudo, en la mano o a la espalda, se cruza en la trayectoria antes
## que el cuerpo; null si la bala lo libra.
func _shield_cover(direction: Vector3, point: Vector3) -> Variant:
	if is_knocked_down:
		return null
	var shield: Node3D = null
	if has_shield() and _off_hand_pose.model.visible:
		shield = _off_hand_pose.model
	elif _gear.pieces.has(&"shield") and (_gear.pieces[&"shield"] as Node3D).visible:
		shield = _gear.pieces[&"shield"]
	if shield == null:
		return null
	var hit: Variant = ItemModels.shield_crossing(shield.global_transform,
		point - direction * 1.2, point + direction * 0.4)
	# Solo si está del lado por el que llega: si no, la bala ya atravesó el cuerpo.
	if hit == null or ((hit as Vector3) - global_position).slide(Vector3.UP).dot(direction) > 0.0:
		return null
	return hit


## Si la trayectoria pasa por la cabeza.
func _hits_head(direction: Vector3, point: Vector3) -> bool:
	var head := head_position()
	var closest := Geometry3D.get_closest_point_to_segment(head, point - direction * 0.2, point + direction * 0.45)
	return closest.distance_to(head) <= HEAD_RADIUS * global_basis.y.length()


func head_position() -> Vector3:
	var rig: Skeleton3D = $visuals/mixamo_base/Armature/Skeleton3D
	var bone := rig.global_transform * rig.get_bone_global_pose(rig.find_bone("mixamorig_Head"))
	return bone.origin + bone.basis.y.normalized() * HEAD_LIFT * global_basis.y.length()


## Blindaje: puntos que quedan y parte del daño de balas y explosiones que detiene.
var armor := 0.0
var armor_absorb := 0.0

## Devuelve el daño que atraviesa el blindaje, y lo gasta con lo que detiene.
func absorb_damage(damage: float) -> float:
	var stopped := minf(damage * armor_absorb, armor)
	armor -= stopped
	if armor <= 0.0:
		armor_absorb = 0.0
	return damage - stopped

## Explosión: hiere y, si es fuerte, derriba hacia `direction`.
func receive_blast(direction: Vector3, damage: float, impulse: float) -> void:
	last_headshot = false
	if vitality.is_dead():
		return
	take_damage(0.0, absorb_damage(damage))
	if vitality.is_dead() or is_knocked_down:
		return
	lose_balance(impulse * SHOT_BALANCE)
	posture.lose(impulse * SHOT_POSTURE, posture_recovery_delay)
	if impulse > 4.0 or balance.is_broken:
		knock_down(direction * impulse)

## Una habilidad ajena te alcanza: ni la guardia ni el escudo la paran.
func receive_spell(direction: Vector3, damage: float, posture_loss: float) -> void:
	last_headshot = false
	if vitality.is_dead():
		return
	take_damage(absorb_damage(damage))
	if vitality.is_dead() or is_knocked_down:
		return
	if not vitality.is_conscious():
		knock_down(direction * 2.0)
		return
	var was_exposed := is_exposed
	posture.lose(posture_loss, posture_recovery_delay)
	_melee.react(direction, damage * 0.04, 1)
	if is_exposed and not was_exposed:
		_reel(direction, 1.6)


## El truco mental le afecta: de pie, atento y con la postura entera o a medias.
func can_be_dazed() -> bool:
	return _can_lose_balance() and not is_exposed


## Deja en blanco `seconds` segundos: quieto y expuesto. Recibir un golpe no lo despierta.
func receive_daze(seconds: float) -> void:
	if not can_be_dazed():
		return
	last_headshot = false
	posture.lose(posture.max_posture, 0.0)
	# Rota, la postura tarda en volver a la mitad: la espera cubre lo que falte.
	posture.recovery_left = maxf(0.0, seconds - posture.recover_ratio * posture.max_posture / maxf(_posture_recovery(), 1.0))
	is_dazed = true


## Alguien te aparta a la carrera (Empuje). Como un empujón, pero sin su tope de velocidad
## y con su propia pérdida de equilibrio: la mitad en guardia y de frente.
func receive_shove(push: Vector3, balance_loss: float) -> void:
	var toward := push.normalized()
	lose_balance(balance_loss * (0.5 if _braced_against(toward) else 1.0))
	if balance.is_broken:
		velocity = push
		knock_down(Vector3.UP * 1.5)
		return
	_stumble.start(toward, push.length(), 0.4, 1.0, 1.0, Stumble.Kind.PUSH, push_control)
	_interrupt_for_stumble(true)


## Invisible y a más distancia de la que se le nota: `observer` no lo ve.
func is_hidden_from(observer: Node3D) -> bool:
	return abilities.invisible and global_position.distance_to(observer.global_position) \
		> float(abilities.values(AbilityController.Catalog.INVISIBILITY).notice)


## Daño recibido: trauma (golpes), heridas persistentes y sangrado por segundo.
func take_damage(trauma_amount: float, wound_amount := 0.0, bleed_rate := 0.0) -> void:
	vitality.take_damage(trauma_amount, wound_amount, bleed_rate)

## Los máximos parten del perfil y crecen con los atributos.
func _apply_stats() -> void:
	max_stamina = _base_max_stamina * stats.max_stamina_multiplier()
	stamina = minf(stamina, max_stamina)
	vitality.wake_ratio = stats.wake_ratio()
	vitality.set_max(_base_max_vitality * stats.vitality_multiplier())
	posture.set_max(_base_max_posture * stats.posture_max_multiplier())
	balance.set_max(_base_max_balance * stats.posture_max_multiplier())
	inventory.capacity = _base_carry_capacity * stats.carry_capacity_multiplier()

func _is_running_for_stamina_recovery() -> bool:
	if is_dashing or is_diving or is_prone or is_sliding or is_rolling or is_ledge_hanging or is_ledge_climbing or is_hard_landing:
		return false
	if is_jedi_sprinting:
		return true
	var gait_speed := _gait_speed() / maxf(_slope_speed_multiplier(), 0.1)
	return is_on_floor() and movement_input.get_move_vector().length_squared() > 0.01 and gait_speed > speed_base * 1.12

var _slide_under_with := {}

func _ready():
	add_to_group(&"characters")
	# Sin fuente de entrada asignada, el personaje se controla con el teclado.
	if movement_input == null:
		movement_input = PlayerInput.new()
		movement_input.name = "PlayerInput"
		add_child(movement_input)
	if movement_input is PlayerInput:
		movement_input.pick_shared = _pick_shared_weapon
	_apply_click_deflect()
	movement_input.action_pressed.connect(_on_action_pressed)
	movement_input.action_released.connect(_on_action_released)
	if movement_input.uses_device_input:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	_stance.setup(self, collision_shape, _camera_controller.animate_stance)
	# La cámara se acerca a obstáculos, pero no choca contra su propio personaje.
	_camera_controller.setup(self, camera_mount, camera_arm, player_camera, get_rid())
	floor_snap_length = slope_floor_snap
	PoseLibrary.install(animation_player, animation_tree)
	_model_animation.setup(animation_player, $visuals/mixamo_base/Armature/Skeleton3D)
	_traversal.setup(self, collision_shape)
	_ledge.setup(self, collision_shape, animation_player, _traversal, _reset_air_movement, _on_ledge_climb_finished)
	_turn_in_place.setup(self, $visuals/mixamo_base/Armature/Skeleton3D)
	_foot_ik.setup(self, $visuals/mixamo_base/Armature/Skeleton3D, _beam, _turn_in_place)
	# Antes de las poses de armas y del equipo, que siguen al torso inclinado.
	_stumble_pose.setup(self, $visuals/mixamo_base/Armature/Skeleton3D, _stumble)
	_edge_slip.setup(self, collision_shape)
	_tackle_pose.setup(visuals, $visuals/mixamo_base/Armature/Skeleton3D)
	_melee_pose.setup(visuals, $visuals/mixamo_base/Armature/Skeleton3D)
	_foot_ik.motion = _model_animation.motion
	_foot_ik.sprint = _model_animation.sprint
	_foot_ik.kicks = _melee_pose.kicks
	_carry.setup(self, player_camera, $visuals/mixamo_base/Armature/Skeleton3D, pickup_reach, throw_charge_time, pickup_mass_limit, quick_throw_power)
	posture.posture_broken.connect(_carry.drop)
	_weapons.setup(self, $visuals/mixamo_base/Armature/Skeleton3D, player_camera, camera_arm, _melee, inventory)
	_weapons.thrown.connect(_throw_weapon)
	# Después de las armas: lo que no está en la mano se ve sobre el cuerpo.
	_gear.setup(self, $visuals/mixamo_base/Armature/Skeleton3D, inventory, func() -> StringName: return &"" if is_on_ladder else _weapons.equipped)
	_weapons.pose.mount_of = _gear.mount_transform
	_weapons.pose.rod_pose = _melee_pose.rod
	_foot_ik.wall_lean.lean = _wall_lean
	_foot_ik.wall_lean.gear = _gear
	_push_pose.setup(self, $visuals/mixamo_base/Armature/Skeleton3D)
	_off_hand_pose.setup(self, $visuals/mixamo_base/Armature/Skeleton3D, _off_hand)
	_off_hand_pose.melee = _melee
	_off_hand_pose.weapon_pose = _weapons.pose
	_weapons.pose.shield_of = func() -> Variant:
		if not has_shield() or not _off_hand_pose.model.visible or _off_hand_pose.shield_raise <= 0.0:
			return null
		return [_off_hand_pose.model.transform, smoothstep(0.0, 1.0, _off_hand_pose.shield_raise)]
	_gear.off_held = func() -> StringName: return _off_hand.item if _off_hand_pose.model.visible else &""
	_carry.stow = _stow_item
	posture.posture_broken.connect(_dive.cancel_tackle)
	posture.posture_broken.connect(_melee.cancel)
	_melee.parried.connect(func() -> void:
		if is_exposed:
			_reel(global_basis.z, 1.6))
	posture.posture_broken.connect(_weapons.cancel)
	posture.posture_recovered.connect(func() -> void: is_dazed = false)
	abilities.setup(self)
	# Atacar te devuelve a la vista.
	_melee.strike_started.connect(func(_kind: int, _cut: int) -> void: abilities.reveal())
	_weapons.fired.connect(abilities.reveal)
	_carry.thrown.connect(abilities.reveal)
	abilities.shove.pushed.connect(func(other: CharacterBody3D) -> void:
		abilities.reveal()
		MeleeAudio.contact(other, MeleeCatalog.Kind.KICK, MeleeController.Guard.Result.HIT, true))
	if DisplayServer.get_name() != "headless":
		preload("res://scripts/player/animation/strike_trail.gd").new().setup(self, $visuals/mixamo_base/Armature/Skeleton3D, _melee, _weapons.pose.rod_grip)
	if movement_input.uses_device_input:
		_melee.hit_landed.connect(func(target: Node3D, result: int) -> void:
			if fluid_combat and hit_fov_pulse > 0.0 and target is CharacterBody3D and result == MeleeController.Guard.Result.HIT:
				_camera_controller.pulse(hit_fov_pulse))
		_melee.deflected.connect(func(_clicked: bool) -> void:
			if fluid_combat and hit_fov_pulse > 0.0:
				_camera_controller.pulse(hit_fov_pulse * 2.0))

	# DEBUG: Ver qué valores tiene REALMENTE al iniciar
	print("=== VALORES INICIALES ===")
	print("speed_base (script): ", speed_base)
	print("speed_run (script): ", speed_run)
	print("crouch_speed: ", crouch_speed)
	print("=========================")

	if profile:
		speed_base = profile.walk_speed
		print("PROFILE ACTIVO: walk_speed = ", profile.walk_speed)
		max_stamina = profile.max_stamina
		max_concentration = profile.max_concentration
		max_vitality = profile.max_vitality
		max_posture = profile.max_posture
		max_balance = profile.max_balance
		carry_capacity = profile.carry_capacity
		if not profile.starting_items.is_empty():
			starting_items = profile.starting_items
	_base_max_stamina = max_stamina
	_base_carry_capacity = carry_capacity
	for id in starting_items:
		inventory.add(id, int(starting_items[id]))
	_base_max_vitality = max_vitality
	_base_max_posture = max_posture
	_base_max_balance = max_balance
	stats = CharacterStats.new(profile.attribute_levels if profile else {})
	_setup_melee()
	stats.changed.connect(_apply_stats)
	_apply_stats()
	stamina = max_stamina
	concentration = max_concentration
	_core.setup(collision_shape)
	add_child(_core)
	_ragdoll.name = "Ragdoll"
	add_child(_ragdoll)
	_ragdoll.setup($visuals/mixamo_base/Armature/Skeleton3D, animation_player)
	vitality.state_changed.connect(_on_vitality_state_changed)

## Derribado o inconsciente ya no se actualiza la mira: la cámara vuelve de inmediato.
func _reset_carry_aim() -> void:
	_carry.reset_aim()
	_weapons.zoom(0.0)

## Al morir, el cuerpo pasa a ragdoll y el jugador deja de controlar al personaje.
func _on_vitality_state_changed(new_state: int) -> void:
	if new_state != VitalityPool.State.CONSCIOUS:
		_ladder.detach()
		_climb_requested = false
		_dive.cancel_tackle()
		_tackle_pose.reset_pose()
		_melee.cancel()
		_melee_pose.reset_pose()
		_stumble.stop()
		_stumble_pose.reset_pose()
		_weapons.select(&"unarmed")
		_foot_ik.reset_pose()
		_carry.drop()
		_reset_carry_aim()
		_tk.release()
		abilities.cancel()
		is_dazed = false
	if new_state != VitalityPool.State.DEAD:
		return
	_carry.finish_release()
	_wall_run.stop()
	print("[Ragdoll] muerte detectada")
	collision_shape.set_deferred("disabled", true)
	set_physics_process(false)
	set_process_input(false)
	_ragdoll.start(velocity)



## Derriba al personaje: suelta lo que lleva, pasa a ragdoll con músculos y recibe
## `hit_velocity` además de su propia velocidad. Con `at` (punto global) el golpe entra
## por ahí y el cuerpo gira alrededor de su centro de masas. `own_tackle`: cae por
## lanzarse él, así que no cuenta como derribo. Mientras se levanta solo vuelve a caer si
## pierde la conciencia. Devuelve false si no se puede.
func knock_down(hit_velocity: Vector3, at: Variant = null, own_tackle := false) -> bool:
	if is_knocked_down or (is_getting_up and vitality.is_conscious()) or vitality.is_dead() \
			or is_ledge_hanging or is_ledge_climbing:
		return false
	set_inventory_open(false)
	_clear_actions()
	if is_getting_up:
		# Su arma sigue siendo la que llevaba al caer la primera vez.
		_get_up_left = 0.0
		_get_up_clip = ""
	else:
		_knockdown_weapon = _weapons.equipped
	_weapons.select(&"unarmed")
	is_knocked_down = true
	_knockdown_time = 0.0
	_knockdown_still = 0.0
	_flight.clear()
	_flying = false
	_own_tackle = own_tackle
	_knockdown_least = TACKLER_MIN_TIME if own_tackle else knockdown_min_time
	is_pinned = false
	_pinned_time = 0.0
	collision_shape.set_deferred("disabled", true)
	_core.give_way()
	_loose.wake()
	_ragdoll.start(velocity if at != null else velocity + hit_velocity, Vector3.ZERO, "mixamorig_Hips", knockdown_muscles * IMPACT_SLACK)
	if at != null:
		_ragdoll.strike(hit_velocity, at)
	velocity = Vector3.ZERO
	if not own_tackle:
		knocked_down.emit()
	return true


## Corta la maniobra en curso, los golpes y lo que lleve en las manos.
func _clear_actions() -> void:
	_ladder.detach()
	_climb_requested = false
	_dive.cancel_tackle()
	_tackle_pose.reset_pose()
	_melee.cancel()
	_melee_pose.reset_pose()
	_foot_ik.reset_pose()
	_stumble.stop()
	_stumble_pose.reset_pose()
	# El choque que lo tiró ya está cobrado: si no, volvería a caer al levantarse.
	_collision.cancel()
	_carry.drop()
	_reset_carry_aim()
	_tk.release()
	abilities.cancel()
	_wall_run.stop()
	_prone_transition_left = 0.0
	_stop_slide()
	_stop_roll()
	_stop_air_flip()
	_dive.is_diving = false
	_dive._dive_lie_active = false
	_dive._prone_locked = false
	is_dashing = false
	is_charging = false
	jump_charge = 0.0
	bhop_chain_count = 0
	bhop_speed_bonus = 0.0


## Vuelve a ponerlo en pie, entero y con los cargadores llenos, en `at` (global) y
## mirando a `yaw`. Sirve tras un derribo, un desmayo o la muerte.
func respawn(at: Vector3, yaw: float) -> void:
	set_inventory_open(false)
	if not is_knocked_down:
		_knockdown_weapon = _weapons.equipped
	_clear_actions()
	_grapple.release()
	_ragdoll.stop()
	_loose.clear()
	is_knocked_down = false
	is_pinned = false
	is_lifted = false
	_flying = false
	_flight.clear()
	_get_up_left = 0.0
	_get_up_clip = ""
	_get_up_offset = 0.0
	_reset_air_movement()
	is_prone = false
	is_crouching = false
	wants_uncrouch = false
	apply_crouch(false)
	collision_shape.set_deferred("disabled", false)
	visuals.rotation.y = 0.0
	global_position = at
	rotation.y = yaw
	vitality.revive()
	posture.restore()
	balance.restore()
	stamina = max_stamina
	concentration = max_concentration
	for gun in _weapons.GUNS:
		_weapons.ammo[gun] = _weapons.magazine(gun)
	armor = 0.0
	armor_absorb = 0.0
	if _weapons.owns(_knockdown_weapon):
		_weapons.select(_knockdown_weapon)
	_knockdown_weapon = &"unarmed"
	set_physics_process(true)
	set_process_input(movement_input.uses_device_input)


## En el suelo: el personaje (y la cámara) siguen a la cadera; se levanta cuando el
## cuerpo se queda quieto o pasa el tiempo máximo.
func _update_knockdown(delta: float) -> void:
	_knockdown_time += delta
	if is_lifted:
		# En el aire no se levanta; la cuenta empieza al soltarlo.
		_knockdown_time = 0.0
		_knockdown_still = 0.0
	_ragdoll.muscle_strength = knockdown_muscles * _knockdown_tension() if not is_lifted else LIFTED_MUSCLES
	_grapple.tick(delta)
	_track_flight(delta)
	var hips := _ragdoll.body_for("mixamorig_Hips")
	if hips == null:
		_get_up()
		return
	var center := hips.global_position
	var contacts := _ragdoll.loose_contacts()
	var query := PhysicsRayQueryParameters3D.create(center + Vector3.UP * 0.3, center + Vector3.DOWN * 3.0, 1)
	# El suelo es el escenario, no la caja que tiene encima.
	query.exclude = contacts.keys().map(func(body: RigidBody3D) -> RID: return body.get_rid())
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	global_position = Vector3(center.x, hit.position.y if hit else center.y - 0.15, center.z)
	_update_crushed(contacts, center, delta)
	if _ragdoll.average_speed() < 0.35:
		_knockdown_still += delta
	else:
		_knockdown_still = 0.0
	if is_lifted or not vitality.is_conscious():
		return
	if is_pinned:
		return
	if (_knockdown_time >= _knockdown_least and _knockdown_still >= 0.35) or _knockdown_time >= knockdown_max_time:
		_get_up()


## 0..1 de la fuerza de los músculos: el golpe los afloja, reaccionan y se relajan.
func _knockdown_tension() -> float:
	if _knockdown_time < REACT_TIME:
		return lerpf(IMPACT_SLACK, 1.0, smoothstep(SLACK_TIME, REACT_TIME, _knockdown_time))
	return lerpf(1.0, knockdown_relaxed, smoothstep(REACT_TIME, RELAX_TIME, _knockdown_time))


# =============================================================================
# OBJETOS ENCIMA
# =============================================================================

## De pie: ¿algo suelto lo golpeó o le pesa encima? Verdadero si lo tiró. Desde ahí el
## objeto choca con el cuerpo de verdad, con la velocidad que traía.
func _update_loose_impact(delta: float) -> bool:
	_crush_wait = maxf(0.0, _crush_wait - delta)
	var own: RigidBody3D = _push.target if _push.active else null
	if _loose.scan(self, collision_shape, own, delta):
		var from_above := _loose.direction.y < -0.6
		var shove := _loose.impulse / body_mass
		if not from_above and _braced_against(_loose.direction):
			shove *= 0.5
		if from_above:
			lose_balance(shove * push_balance_per_speed * 2.0)
		else:
			# Lo lanzado a media altura empuja como un empujón cualquiera.
			receive_push(_loose.direction * shove)
		if not is_knocked_down and (balance.is_broken or shove >= (object_fall_speed_above if from_above else object_fall_speed)):
			knock_down(Vector3.ZERO)
		if is_knocked_down:
			_loose.resume()
		_crush(_loose.impulse)
	elif _loose.load_mass > 0.0:
		var limit := overhead_limit * (1.0 + stats.efficiency(&"fuerza"))
		if _loose.load_mass > limit:
			# Con el doble del límite, las piernas ceden en un cuarto de segundo.
			lose_balance(100.0 * pow(_loose.load_mass / limit, 2.0) * delta)
			if balance.is_broken:
				knock_down(Vector3.ZERO)
		if not is_knocked_down and get_horizontal_speed() > 0.1:
			_loose.wake()
	return is_knocked_down


## En el suelo: lo que cae sobre el cuerpo hace daño, y lo que queda encima lo atrapa.
func _update_crushed(contacts: Dictionary, center: Vector3, delta: float) -> void:
	_crush_wait = maxf(0.0, _crush_wait - delta)
	if _loose.scan_down(self, contacts, center, delta):
		_crush(_loose.impulse)
	var on_top: Array[RigidBody3D] = []
	for body: RigidBody3D in contacts:
		if contacts[body] and body.mass >= PIN_MASS:
			on_top.append(body)
	# Libre de peso, puede quedar igualmente algo donde tendría que ponerse en pie.
	if on_top.is_empty() and _knockdown_time > _knockdown_least:
		on_top = _loose.above(self, center, PIN_MASS)
	is_pinned = not on_top.is_empty() and _pinned_time < PINNED_MAX_TIME
	if on_top.is_empty():
		_pinned_time = maxf(0.0, _pinned_time - delta)
	else:
		_pinned_time += delta
	_push_off(on_top, center, delta)


## Con las manos contra lo que lo aplasta, lo aparta poco a poco hacia un lado.
func _push_off(on_top: Array[RigidBody3D], center: Vector3, delta: float) -> void:
	var effort := clampf((_pinned_time - PUSH_OFF_DELAY) / PUSH_OFF_RAMP, 0.0, 1.0)
	if on_top.is_empty() or effort <= 0.0 or is_lifted or not vitality.is_conscious():
		for bone in ["mixamorig_LeftArm", "mixamorig_LeftForeArm", "mixamorig_RightArm", "mixamorig_RightForeArm"]:
			if not _grapple.active:
				_ragdoll.aim_bone(bone, Vector3.ZERO)
		return
	for body in on_top:
		var away := (body.global_position - center).slide(Vector3.UP)
		away = away.normalized() if away.length() > 0.05 else -global_basis.z.normalized()
		body.sleeping = false
		body.apply_central_impulse((away + Vector3.UP * 0.6) * PUSH_OFF * effort * body.mass * delta)
	var target := on_top[0].global_position + Vector3.UP * 0.4
	for side in ["Left", "Right"]:
		var shoulder := _ragdoll.body_for("mixamorig_%sArm" % side)
		if shoulder:
			var toward := shoulder.global_position.direction_to(target)
			_ragdoll.aim_bone("mixamorig_%sArm" % side, toward)
			_ragdoll.aim_bone("mixamorig_%sForeArm" % side, toward)


## Daño del golpe de un objeto de `impulse` kg × m/s.
func _crush(impulse: float) -> void:
	if _crush_wait > 0.0 or impulse <= crush_min_impulse:
		return
	_crush_wait = CRUSH_COOLDOWN
	var other := Telekinesis._character_of(_loose.body)
	if other:
		struck_by.emit(other)
	# Cuesta más levantarse de debajo de algo pesado.
	_knockdown_least = minf(_knockdown_least + impulse * CRUSH_DAZE, knockdown_max_time - 1.0)
	take_damage((impulse - crush_min_impulse) * crush_trauma_per_impulse)


## Otro personaje puede levantarlo con telequinesis (también derribado o muerto).
func can_be_lifted() -> bool:
	return not (is_lifted or is_getting_up or is_ledge_hanging or is_ledge_climbing)


## Pasa a ragdoll y devuelve la cadera, de donde lo sostienen; null si no se puede.
func telekinesis_lift() -> RigidBody3D:
	if not can_be_lifted():
		return null
	if not _ragdoll.is_active and not knock_down(Vector3.ZERO):
		return null
	is_lifted = true
	return _ragdoll.body_for("mixamorig_Hips")


## Lo sueltan o lo lanzan: cae y se levanta como en cualquier derribo.
func telekinesis_drop() -> void:
	is_lifted = false
	_flight.clear()
	_flying = true


## Tras soltarlo, el primer frenazo contra el escenario hace daño como un choque.
## Un ragdoll frena por partes: comparar con la velocidad de unos pasos antes.
func _track_flight(delta: float) -> void:
	if not _flying:
		return
	var now := _ragdoll.center_velocity()
	_flight.append(now)
	if _flight.size() <= FLIGHT_STEPS:
		return
	var before: Vector3 = _flight.pop_front()
	var lost := (before + get_gravity() * delta * FLIGHT_STEPS - now).length()
	if lost < collision_min_speed:
		return
	_flying = false
	var speed := minf(maxf(lost, before.length()), collision_cap_speed)
	_apply_collision_impact(speed)


func _get_up() -> void:
	# La pose del ragdoll decide la animación y hacia dónde queda mirando el cuerpo.
	var lying := _lying_pose()
	is_knocked_down = false
	is_pinned = false
	_grapple.release()
	_loose.clear()
	_ragdoll.stop(GET_UP_BLEND)
	is_prone = false
	is_crouching = false
	wants_uncrouch = false
	apply_crouch(false)
	collision_shape.set_deferred("disabled", false)
	velocity = Vector3.ZERO
	# Vuelve a la pelea entero: caer ya fue el castigo. Lanzarse no lo es.
	if not _own_tackle:
		posture.restore()
		balance.restore()
	_get_up_left = knockdown_get_up_time
	_get_up_clip = lying["clip"]
	_get_up_heading = lying["heading"]
	_get_up_offset = wrapf(_get_up_heading - rotation.y, -PI, PI)
	visuals.rotation.y = _get_up_offset
	_place_over_body()
	update_animation_parameters(0.0)


## Boca arriba se levanta mirando hacia sus pies; boca abajo o de lado, hacia la cabeza.
func _lying_pose() -> Dictionary:
	var result := {"clip": "prone_get_up", "heading": rotation.y + visuals.rotation.y}
	var parts: Array[RigidBody3D] = []
	for bone in ["Hips", "Head", "LeftArm", "RightArm", "LeftUpLeg", "RightUpLeg"]:
		var body := _ragdoll.body_for("mixamorig_" + bone)
		if body == null:
			return result
		parts.append(body)
	var up := parts[1].global_position - parts[0].global_position
	var left := parts[2].global_position - parts[3].global_position + parts[4].global_position - parts[5].global_position
	var front := left.cross(up).normalized()
	var supine := front.y > 0.0
	if supine:
		result["clip"] = "supine_get_up"
	var toward := Vector3(up.x, 0.0, up.z) * (-1.0 if supine else 1.0)
	# Casi erguido (sentado contra una pared) no hay eje tumbado: conserva el rumbo.
	if toward.length() > 0.2:
		result["heading"] = atan2(-toward.x, -toward.z)
	return result


## El origen quedó bajo la cadera. Cada clip la empieza un poco atrás, así que el
## personaje avanza esa distancia; la cámara la recorre suavemente.
func _place_over_body() -> void:
	var forward := Vector3.FORWARD.rotated(Vector3.UP, _get_up_heading)
	var before := global_position
	move_and_collide(forward * -float(GET_UP_HIPS[_get_up_clip]) * global_basis.get_scale().z)
	var moved := global_position - before
	if moved.is_zero_approx():
		return
	var home := Vector2(camera_mount.position.x, camera_mount.position.z)
	camera_mount.global_position -= moved
	var tween := create_tween().set_trans(Tween.TRANS_SINE)
	tween.tween_property(camera_mount, "position:x", home.x, 0.5)
	tween.parallel().tween_property(camera_mount, "position:z", home.y, 0.5)


## 0..1 de la animación de levantarse; espera en 0 mientras se funde el ragdoll.
func _get_up_progress() -> float:
	var elapsed := knockdown_get_up_time - _get_up_left
	return clampf((elapsed - GET_UP_SETTLE) / maxf(knockdown_get_up_time - GET_UP_SETTLE, 0.05), 0.0, 1.0)


func _update_get_up(delta: float) -> void:
	_get_up_left = maxf(0.0, _get_up_left - delta)
	var progress := _get_up_progress()
	# Ya en pie entre paredes, la mano busca dónde apoyarse.
	_stumble_pose.probe(progress > 0.65, true)
	velocity.x = 0.0
	velocity.z = 0.0
	if not is_on_floor():
		velocity += get_gravity() * delta
	move_and_slide()
	update_animation_parameters(delta)
	# Mientras sube gira desde como cayó hasta donde mira el jugador.
	_get_up_offset += wrapf(_get_up_heading - rotation.y - _get_up_offset, -PI, PI)
	visuals.rotation.y = _get_up_offset * (1.0 - smoothstep(0.5, 0.95, progress))
	if _get_up_left <= 0.0:
		_get_up_clip = ""
		if _weapons.owns(_knockdown_weapon):
			_weapons.select(_knockdown_weapon)
		_knockdown_weapon = &"unarmed"
		got_up.emit()

func _exit_tree() -> void:
	_tk.release()
	_carry.drop()
	_carry.finish_release()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_carry.cancel_charge()
		_carry.aiming = false
		if _weapons.equipped != &"unarmed":
			_weapons.cancel()

func _input(event):
	# Compartir la pulsación con la cámara, sin consumir el evento.
	if movement_input.uses_device_input and event.is_action_pressed(&"bow"):
		_carry.switch_ball_hand()

	# DEBUG: K mata al personaje para probar el ragdoll.
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_K:
		print("[Ragdoll] K: matando (vitalidad máx. %.1f)" % vitality.max_vitality)
		vitality.take_damage(0.0, vitality.max_vitality)
		return
	if inventory_open and event is InputEventMouseMotion:
		return
	var yaw := _camera_controller.handle_input(event, movement_input.uses_device_input, mouse_sensitivity, not (is_ledge_hanging or is_ledge_climbing or is_on_ladder))
	if yaw != 0.0:
		rotate_y(yaw)
		_turn_in_place.add_yaw(yaw)

func _on_action_pressed(action: StringName) -> void:
	if is_hard_landing or is_rising_from_prone or inventory_open or is_knocked_down or is_getting_up or not vitality.is_conscious():
		return
	if action == &"use":
		_climb_requested = not is_ledge_climbing and not is_stumbling
		return
	# Tropezando no hay control: solo queda pedir la rodada de recuperación.
	if is_stumbling:
		if action == &"crouch":
			_stumble.roll_requested = true
		return
	if is_on_ladder:
		return
	if action == &"function":
		_press_function()
		return
	if action == &"offhand_next":
		_cycle_off_hand()
		return
	if action == &"mainhand_next":
		_cycle_main_hand()
		return
	if action == &"reload-grab":
		_off_hand.reload()
	if action in _weapons.SLOTS and _weapons.owns(action):
		_make_room_for(action)

	if is_ledge_hanging or is_ledge_climbing:
		if action == &"move_back" and not is_ledge_climbing:
			_ledge._ledge_drop_requested = true
		return

	# Con el balón, attack sigue preparando el pase incluso en el aire.
	if action == &"attack" and is_diving and not held_object:
		if vitality.is_conscious() and not is_exposed:
			_dive.start_tackle()
			abilities.reveal()
		return
	if action in [&"attack", &"block-aim", &"kick"]:
		_sync_combat_stance()
	# Con algo flotando, G o el clic izquierdo lo lanzan.
	if _tk.held and action in [&"throw_object", &"attack"]:
		_throw_telekinesis()
		return
	# Con el balón, el clic derecho apunta el pase en vez de subir la guardia.
	if action == &"block-aim" and _carry.holding_ball():
		_carry.press(action)
		return
	# La vara lee Shift al pulsar, incluso al arrancar o retomar un amague.
	# La velocidad de marcha todavía puede estar limitada por el golpe anterior.
	var sprint_attack := action == &"attack" and not is_crouching and not is_charging and _sprint_requested()
	var weapon_ready := _can_handle_weapons(action == &"block-aim") \
		or (_weapons.equipped in _weapons.GUNS and _can_shoot_sliding())
	# Con arma de fuego y escudo, el clic derecho apunta y cubre a la vez.
	if action == &"block-aim" and has_shield() and _weapons.equipped in _weapons.GUNS:
		_melee.press(action, movement_input.get_move_vector(), false)
	if _weapons.press(action, weapon_ready, movement_input.get_move_vector(), sprint_attack):
		return
	if _dash.stepping and not fluid_combat and action in [&"attack", &"kick"]:
		return
	if action == &"bow" and _start_wall_lean():
		return
	# Combate cuerpo a cuerpo. Con un objeto en las manos, attack sigue siendo el pase.
	if action in [&"bow", &"block-aim", &"kick"] or (action == &"attack" and not held_object):
		_melee.press(action, movement_input.get_move_vector(), _melee_running())
		return
	if action in [&"throw_object", &"attack"]:
		_carry.press(action)
		return

	# Una dirección sola no hace nada aquí: la esquiva sale con Espacio.
	if action in _dash.DIRECTIONS:
		return
	if action in [&"jump", &"prone", &"crouch"]:
		_dash.input.cancel()
		if action == &"jump":
			if is_dodging and _dash.sprint and dash_timer <= bhop_prelanding_window and _can_bunny_hop():
				# Pulsado justo antes de tocar el suelo: enlaza con el bunny hop.
				_bhop.queue_landing(dash_timer, bhop_prelanding_window)
				return
			if _can_dodge() and (is_dodging or (is_on_floor() and not is_dashing)):
				_dash.input.begin_jump(movement_input.get_move_vector())
			if is_dodging:
				return

	# Espacio + Z en cualquier orden, incluso si se pulsan con una breve separación.
	var jump_pressed: bool = action == &"jump"
	var prone_pressed: bool = action == &"prone"
	# Una pulsación de Z cambia la postura. Soltar la tecla no afecta el estado.
	if prone_pressed and is_prone:
		if not is_diving and is_on_floor():
			_stand_up_from_prone()
		return
	# Tumbado, Espacio levanta de un salto (sin ganar altura). Tras una zambullida no encadena otra;
	# en otro caso Z + Espacio sigue lanzándola.
	if jump_pressed and is_prone and not is_diving:
		if not _dive._prone_locked:
			var combo := _dive.register_combo(true, false, Time.get_ticks_msec(), true, movement_input.is_held(&"prone"))
			if combo and _start_dive():
				return
		if is_on_floor():
			_spring_up_from_prone()
		return
	if jump_pressed or prone_pressed:
		var combo_active := _dive.register_combo(jump_pressed, prone_pressed, Time.get_ticks_msec(), movement_input.is_held(&"jump"), movement_input.is_held(&"prone"))
		if combo_active and _start_dive():
			return
		# Z durante un salto (p. ej. corriendo y saltando): lanzarse sin exigir Espacio a la vez.
		if prone_pressed:
			if is_on_floor():
				_lie_down_from_floor()
			else:
				_start_dive()
			return

	# --- CROUCH ---
	if action == &"crouch" and not is_prone and not is_diving:
		wants_uncrouch = false
		if is_rolling:
			return
		var input_dir := movement_input.get_move_vector()
		if _try_sprint_roll(input_dir):
			return
		var keeps_sprinting_forward := movement_input.is_held(&"sprint") and input_dir.y < -0.3
		# El slide nace al pulsar C tras esprintar de pie y soltar Shift o el avance.
		# Con impulso de bunny hop activo el slide también nace con Shift y avance sostenidos.
		var has_bhop_momentum := bhop_speed_bonus > 0.0 and get_horizontal_speed() > speed_base * 1.3
		var can_slide := not is_crouching and is_on_floor() and not is_dashing and ((_ground.recent_sprint_time > 0.0 and not keeps_sprinting_forward) or has_bhop_momentum)
		is_crouching = true
		apply_crouch(true)
		if not is_on_floor():
			if velocity.y < 0.0:
				_landing.roll_time_left = landing_roll_window
			if _air.flip_takeoff != Vector2.ZERO:
				_air.flip_request = input_dir if input_dir.length() > 0.3 else _air.flip_takeoff
		elif can_slide:
			_start_slide()
			if is_sliding and has_bhop_momentum:
				# El slide consume la cadena: al terminar no queda impulso de bhop colgando.
				bhop_speed_bonus = 0.0
				bhop_chain_count = 0
				bhop_window_active = false

	# Los saltos en el aire se resuelven en física para consultar la pared.
	if action == &"jump" and not is_diving:
		if is_on_floor():
			try_bunny_hop()
		else:
			_air_jump_requested = true

func _on_action_released(action: StringName) -> void:
	if inventory_open and action == &"crouch":
		return
	_weapons.release(action)
	_carry.release(action)
	_melee.release(action)
	if is_hard_landing or is_ledge_hanging or is_ledge_climbing or is_on_ladder:
		return
	if action == &"jump":
		_finish_jump_tap()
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
	_camera_controller.toggle_orbit()

func _finish_jump_tap() -> void:
	var can_queue: bool = dash_timer <= dodge_buffer if is_dodging else is_on_floor() and not is_dashing
	if _dash.input.finish_jump(movement_input.get_move_vector(), sprint_jump_tap_max_time, can_queue, _defending(),
			# Un bunny hop a tiempo en diagonal sigue siendo un salto.
			not _jump.sprint_pending, _forward_tap_dodges()):
		# La esquiva se ejecuta en _update_dash y solo allí se cobra la estamina.
		is_charging = false
		jump_charge = 0.0
		_jump.sprint_pending = false

## Shift + W + toque de Espacio esquiva hacia delante; al bloquear o apuntar basta
## con W y es el paso corto. A tiempo tras aterrizar es un bunny hop, y junto a un
## muro es el salto que inicia la carrera por la pared.
func _forward_tap_dodges() -> bool:
	if _jump.sprint_pending or not _find_run_wall().is_empty():
		return false
	if _defending():
		return true
	return _sprint_requested() and not _beam.active and not (is_dodging and _dash.sprint)

func _can_dodge() -> bool:
	return not (is_crouching or is_prone or is_diving or is_rolling or is_sliding or is_charging
		or is_stumbling or is_air_flipping or is_ledge_hanging or is_ledge_climbing or is_on_ladder or is_hard_landing or is_rising_from_prone)

func has_queued_dodge() -> bool:
	return _dash.input.has_queued()

## La ventana de desvío que deja un toque no convierte la esquiva en un paso corto.
func _defending() -> bool:
	return (_melee.guard.active and _melee.guard.held) or _weapons.aiming(orbit_camera_active)

## Costo base de la próxima esquiva, sin atributos ni carga.
func next_dodge_cost(defensive := _defending()) -> float:
	return defensive_step_stamina_cost if defensive else dodge_stamina_cost

func _start_dodge(action: StringName, delta: float, queued_step := false, move := Vector2.ZERO) -> void:
	var defensive := queued_step or _defending()
	# En una viga el paso corto sigue la barra. Hacia el vacío no sale ni cuesta estamina.
	var step_direction: Vector3 = global_basis * (Vector3(move.x, 0, move.y) if move != Vector2.ZERO else _dash.DIRECTIONS[action])
	if defensive and _beam.active:
		if not _beam.leads(step_direction):
			return
		step_direction = _beam.along(step_direction)
	if not _spend_stamina(next_dodge_cost(defensive), &"dodge"):
		return
	if defensive:
		_dash.start_step(action, step_direction, defensive_step_distance, defensive_step_duration)
	var boost := 0.0
	if not defensive:
		var distance := dodge_distance
		if action == &"move_forward" and move == Vector2.ZERO and _sprint_requested() and bhop_enabled:
			boost = clampf(maxf(bhop_speed_bonus, sprint_dodge_boost), 0.0, maxf(bhop_max_speed - sprint_speed(), 0.0))
			# En pleno sprint, la esquiva no puede ser más lenta que la carrera.
			distance = maxf(distance, get_horizontal_speed() * dodge_duration * 1.1)
		velocity = _dash.start_dodge(action, global_basis, get_gravity(), distance, dodge_duration, delta, move)
		_dash.sprint = boost > 0.0
		if animation_player and active_model_animation == "runtime/dodge_" + _dash.action.trim_prefix("move_"):
			# Si se configura recuperación cero puede repetirse el mismo clip sin pasar por idle.
			animation_player.seek(0.0, false)
	_ground.recent_sprint_time = 0.0
	_ground.recent_sprint_input_time = 0.0
	_air.flip_takeoff = Vector2.ZERO
	_air.running_step = false
	_clear_bhop_for_dash()
	if boost > 0.0:
		# Cuenta como el primer salto de la cadena.
		bhop_speed_bonus = boost
		bhop_chain_count = 1

func _clear_bhop_for_dash() -> void:
	bhop_speed_bonus = 0.0
	bhop_chain_count = 0
	bhop_window_active = false
	_bhop_landing_queued = false
	_jump.sprint_pending = false
	_bhop._jedi_bound_started = false
	_model_animation._jedi_visual_hold = 0.0

## Velocidad de marcha con la que termina la esquiva: cero si no se pide moverse.
func _dodge_exit_speed() -> float:
	var move := movement_input.get_move_vector()
	if move.is_zero_approx():
		return 0.0
	if _dash.sprint and _sprint_requested() and -move.y > bhop_forward_threshold_partial:
		return sprint_speed() + bhop_speed_bonus
	return (sprint_speed() if movement_input.is_held(&"sprint") else speed_base) * _direction_speed_factor(move)

func _finish_dodge() -> void:
	# Evitar que el frenado gradual prolongue el impulso al caminar o correr.
	velocity = _dash.finish_dodge(velocity, _dodge_exit_speed(), dodge_recovery * stats.dodge_recovery_factor())

func _update_dash(delta: float) -> void:
	if _dash.tick(delta) or (_dash.stepping and not is_on_floor()):
		if is_dodging:
			_finish_dodge()
		is_dashing = false
	if not is_dashing and is_zero_approx(_dash.recovery_left):
		var queued_step := _dash.input.queued_step
		var queued_move := _dash.input.queued_move
		var action := _dash.input.take_queued()
		if action != &"" and is_on_floor() and _can_dodge():
			_start_dodge(action, delta, queued_step, queued_move)
	if _dash.stepping:
		velocity = _dash.step_velocity(delta)
		if _beam.active:
			velocity = _beam.constrain(self, velocity)
	elif is_dodging:
		velocity = _dash.dodge_velocity(velocity, _dodge_exit_speed(), delta)
	_dash.elapse_impulse(delta)

## Impulso recto a `dash_speed`. Ninguna tecla lo activa; se conserva para pruebas
## y otros usos.
func start_dash():
	# Guarda: si no estamos en el suelo, no hacemos nada
	if not is_on_floor() or is_prone or is_diving:
		return
	if _defending() or _dash.stepping:
		if not is_dashing and is_zero_approx(_dash.recovery_left) and _can_dodge():
			var move := movement_input.get_move_vector()
			var action := &"move_back" if move.y > 0.0 else &"move_forward"
			if absf(move.x) > absf(move.y):
				action = &"move_left" if move.x < 0.0 else &"move_right"
			_dash.input.clear_queue()
			_start_dodge(action, get_physics_process_delta_time())
		return
	if not _spend_stamina(dash_stamina_cost, &"dash"):
		return
	_stop_slide()
	_stop_roll()
	_stop_air_flip()
	_air.running_step = false

	velocity = _dash.start_forward(transform.basis, movement_input.get_move_vector(), dash_speed, dash_duration, dash_cooldown_max)
	_clear_bhop_for_dash()

func _start_dive() -> bool:
	if is_diving or dive_cooldown > 0.0 or is_sliding or is_rolling:
		return false
	var launch_velocity := _dive.launch(velocity, global_basis, rotation.y, movement_input.get_move_vector(), is_on_floor(), is_dodging, _dive_settings())
	# El salto lanzado también puede interrumpir el impulso de una esquiva.
	is_dashing = false
	dash_timer = 0.0
	_stop_air_flip()
	_air.running_step = false
	_landing.roll_time_left = 0.0
	is_prone = true
	is_crouching = false
	wants_uncrouch = false
	is_charging = false
	is_crouch_jumping = false
	jump_charge = 0.0
	bhop_speed_bonus = 0.0
	bhop_chain_count = 0
	_bhop_landing_queued = false
	_bhop._jedi_bound_started = false
	_model_animation._jedi_visual_hold = 0.0
	velocity = launch_velocity
	_apply_stance(prone_height, prone_height * 0.5, 0.9)
	return true

func _finish_dive() -> void:
	velocity = _dive.finish(velocity, prone_speed)
	is_prone = true
	_apply_stance(prone_height, prone_height * 0.5, 0.55)

func _update_dive_body_yaw(delta: float) -> void:
	if is_diving or (is_prone and _dive._dive_lie_active):
		var forward := is_on_floor() and movement_input.get_move_vector().y < -0.1
		_dive.update_lying_view(rotation.y, forward, _dive_settings())
	_dive.update_body_yaw(visuals, rotation.y, is_prone, is_on_floor(), is_crouching, _wall._wall_jump_animation_remaining, _wall._wall_jump_model_yaw, delta)

func _physics_process(delta):
	# Algunas fuentes de entrada solo informan que se soltó Espacio durante el paso de física.
	if movement_input.just_released(&"jump"):
		_finish_jump_tap()
	# Timers
	_carry.advance_release(delta)
	_update_dash(delta)
	_dive.tick_cooldown(delta)
	_jump.tick(delta)
	_update_recent_sprint(delta)

	var rate := (stamina_recover_rate if fluid_combat else 8.0) * stats.stamina_recovery_multiplier() * load_effect(ItemCatalog.Effect.STAMINA_RECOVERY)
	if stamina_recover_timer <= 0.0 and _is_running_for_stamina_recovery():
		rate *= running_stamina_recover_multiplier
	_stamina_pool.tick(delta, rate, max_stamina)
	_concentration_pool.tick(delta, concentration_recover_rate, max_concentration)
	abilities.tick(delta)
	if inventory_open and not can_open_inventory():
		set_inventory_open(false)
	vitality.tick(delta, trauma_recovery_rate * stats.trauma_recovery_multiplier())
	posture.tick(delta, _posture_recovery())
	balance.tick(delta, balance_recovery_rate * stats.posture_recovery_multiplier())
	if is_knocked_down:
		_update_knockdown(delta)
		return
	if is_getting_up:
		_update_get_up(delta)
		return
	if _update_loose_impact(delta):
		return
	_update_stumble(delta)
	_sync_combat_stance()
	_melee.tick(delta)
	var collision_speed := _collision.advance(delta)
	if collision_speed > 0.0:
		_apply_collision_impact(collision_speed)
		_recoil(collision_speed)
		if is_knocked_down:
			return

	if _update_hard_landing(delta):
		_carry.drop()
		update_animation_parameters(delta)
		return
	if _update_prone_transition(delta):
		update_animation_parameters(delta)
		return

	_wall.tick(delta)
	var air_jump_requested := _air_jump_requested
	_air_jump_requested = false
	var use := _climb_requested
	_climb_requested = false
	if _update_ladder(delta, use):
		update_animation_parameters(delta)
		return
	if _update_ledge_grab(delta, use):
		_carry.drop(0.65)
		update_animation_parameters(delta)
		return
	if air_jump_requested and is_wall_running and _wants_wall_step():
		_wall_run.request_step(get_wall_run_timing())
	elif air_jump_requested and not _try_wall_jump():
		# Conserva el salto anticipado de bunny hop si no hay pared disponible.
		try_bunny_hop()

	# Guardar el nivel de los pies, no el punto más alto del salto.
	if is_on_floor():
		_roll_takeoff_y = global_position.y
		_skip_low_roll = false
	# El contacto puede borrar la cadena o terminar el slide antes de decidir la rodada.
	var hopping := _bhop_landing_queued or bhop_chain_count > 0 or _bhop._jedi_bound_started
	if hopping or is_sliding or is_air_flipping:
		_skip_low_roll = true

	if _air.flip_request != Vector2.ZERO:
		_start_air_flip(_air.flip_request)
		_air.flip_request = Vector2.ZERO

	_update_wall_run(delta)
	# Gravedad
	if not is_on_floor() and not is_wall_running:
		velocity += get_gravity() * delta
	velocity = _dive.advance_flight(velocity, delta, dive_duration, dive_speed)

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
	handle_jump_charge(delta)
	if _melee.stagger_left > 0.0 and is_on_floor() and not (is_rolling or is_dashing or is_sliding):
		# El frenado normal depende de la velocidad de marcha. En un impacto
		# el empuje se disipa igual con y sin una tecla de movimiento pulsada.
		var recoil := Vector2(velocity.x, velocity.z).move_toward(Vector2.ZERO, MeleeController.RECOIL_BRAKE * delta)
		velocity.x = recoil.x
		velocity.z = recoil.y
	elif is_stumbling:
		# La inercia manda: ni girar ni frenar hasta recuperar el paso.
		var move := movement_input.get_move_vector()
		var carried: Vector3 = _stumble.direction * _stumble.speed() \
			+ global_basis.orthonormalized() * Vector3(move.x, 0.0, move.y) * speed_base * _stumble.control
		velocity.x = carried.x
		velocity.z = carried.z
	elif _melee.is_shoved and is_on_floor() and not is_dashing:
		# Arrollado en guardia: los pies resbalan hacia atrás hasta frenar.
		velocity.x = _melee.shove.x
		velocity.z = _melee.shove.z
	elif _melee.is_lunging and is_on_floor():
		# El puñetazo y la patada con carrera empujan hacia adelante.
		velocity.x = _melee.lunge_velocity.x
		velocity.z = _melee.lunge_velocity.z
		if _beam.active:
			velocity = _beam.constrain(self, velocity)
	elif not is_dashing and not is_diving and not is_wall_running and _wall._wall_jump_control_remaining <= 0.0:
		handle_movement_logic(delta)
	if _dash.stepping:
		# El paso en guardia no anula el arrastre: se suman.
		velocity += _melee.shove

	# Empujando, el paso lo marca el cuerpo empujado.
	if _push.active:
		var pushing_vel := Vector2(velocity.x, velocity.z).limit_length(_push.speed_limit)
		velocity.x = pushing_vel.x
		velocity.z = pushing_vel.y
	# Limitar velocidad horizontal máxima para evitar salir disparado (excepto durante dash)
	if not is_dashing and not is_diving:
		var h_vel = Vector2(velocity.x, velocity.z)
		if h_vel.length() > bhop_max_speed:
			h_vel = h_vel.normalized() * bhop_max_speed
			velocity.x = h_vel.x
			velocity.z = h_vel.y

	# move_and_slide borra la velocidad vertical al tocar el suelo.
	var falling_speed := -velocity.dot(up_direction) if not is_on_floor() else 0.0
	var pre_move_velocity := velocity
	# El paso de la vara mueve la cápsula en la misma pasada que la marcha.
	# No se hereda como velocidad para el siguiente cuadro, salto o esquiva.
	var can_step := _melee.staff_step.first_side != 0 and _can_melee() and velocity.y <= 0.0 \
		and not (is_crouching or is_charging or _beam.active or _push.active)
	var staff_velocity := _melee.staff_step.advance(_melee.strike, self, delta, can_step, speed_base)
	velocity += staff_velocity
	_update_slide_under()
	abilities.shove.update(self, abilities.rank(AbilityController.Catalog.SHOVE), delta)
	var was_on_floor := is_on_floor()
	move_and_slide()
	if not staff_velocity.is_zero_approx():
		velocity = _melee.staff_step.gait_after_slide(self, pre_move_velocity)
	if can_step and _melee.strike.is_rod_thrust():
		var step := _melee.staff_step
		var lead := step.stride_side
		if lead == 0:
			lead = _model_animation.stride_lead(float(_melee.strike.tech.active) * 0.60, _melee.strike.side)
		step.place_thrust(_melee.strike, self, delta, lead)
	_remember_momentum(pre_move_velocity)
	# Correr más rápido no vuelve choque lo que antes era un roce.
	_collision.scan(self, pre_move_velocity, collision_min_speed * stats.sprint_speed_multiplier(), collision_cap_speed, collision_cooldown, collision_grace)
	if was_on_floor and _check_trip(pre_move_velocity) and is_knocked_down:
		return
	# Al terminar el arco puede quedar el margen de colisión entre los pies y el suelo.
	# Resolver ese contacto ahora para que no abra una ventana de bhop un paso después.
	if is_dodging and is_zero_approx(dash_timer) and not is_on_floor() and velocity.y <= 0.0:
		apply_floor_snap()
		if is_on_floor():
			velocity.y = 0.0
	if is_on_floor():
		_ledge._ledge_reach_remaining = 0.0
		_wall_run.landed()
		_wall.landed()
	if is_tackling:
		var other := _dive.tackle_contact(self)
		if other:
			tackle_connected.emit(other)
			if other.has_method(&"receive_tackle"):
				other.receive_tackle(pre_move_velocity, self)
				# Cae con el otro, o rebota contra quien carga agachado. Si lo aguantan en
				# guardia, el cuerpo se estrella contra ella y cae a sus pies.
				if not is_knocked_down and other.vitality.is_conscious():
					velocity = pre_move_velocity
					knock_down(Vector3.ZERO, null, true)
				if is_knocked_down:
					return
	if is_diving and is_on_floor():
		_finish_dive()
	if is_dodging and _dash.sprint and is_on_floor() and is_zero_approx(dash_timer):
		# Terminar en el mismo paso del contacto, para que el timing del salto empiece aquí.
		_finish_dodge()
		is_dashing = false
	_bhop.advance_bound(delta, is_on_floor())
	if is_on_floor() and not was_on_floor and falling_speed < hard_landing_min_speed:
		_foot_ik.land(falling_speed)
	_air.advance_step(delta, is_on_floor())
	# Se usa el contacto de este mismo paso físico, no el del paso anterior.
	handle_landing_detection(delta)
	_apply_fall_impact(falling_speed)
	_try_hard_landing(falling_speed)
	_ground.advance_roll(delta)
	_landing.advance_roll_window(delta, is_on_floor())
	if _bhop_landing_queued and is_on_floor() and not (is_dodging and _dash.sprint):
		_bhop_landing_queued = false
		if bhop_window_active and not is_dashing and _can_bunny_hop():
			if movement_input.is_held(&"jump"):
				# Espacio sigue pulsado al aterrizar: puede ser una carga; se decide al soltar.
				_begin_sprint_jump_pending(_bhop._bhop_queued_timing)
			else:
				execute_bunny_hop(_bhop._bhop_queued_timing)
	handle_box_pushing()
	_update_push(delta, pre_move_velocity)
	if is_exposed or not vitality.is_conscious() or is_hard_landing:
		_carry.drop()
	else:
		if _cast_requested:
			# Con la telequinesis, F recoge si hay algo al alcance; si no, levanta
			# lo que hay bajo la mira.
			_cast_requested = false
			if _carry.find(collision_shape.shape.height, stats.efficiency(&"fuerza")) == null:
				_carry.use_requested = false
				_start_telekinesis()
		# Recoge con la mano libre: la derecha sin arma, si no la contraria al arma.
		_carry.reach_side = 1 if _weapons.equipped == &"unarmed" else -_melee.lead_side
		_carry.tick(delta, collision_shape.shape.height, stats.efficiency(&"fuerza"),
			_spend_stamina, movement_input.uses_device_input, is_air_flipping, is_rolling)
		if held_object:
			if is_tackling:
				_dive.cancel_tackle()
				_tackle_pose.reset_pose()
			_ledge._ledge_reach_remaining = 0.0
	_foot_ik.pickup_dip = maxf(_carry.gesture_dip(), _stumble_pose.crouch_dip())
	update_animation_parameters(delta)

# =============================================================================
# TROPIEZO
# =============================================================================

## Tras moverse desde el suelo: ¿el pie se enganchó en un obstáculo bajo?
func _check_trip(intended: Vector3) -> bool:
	if not _stumble.can_trip_again() or is_dashing or is_sliding or is_rolling or is_diving or is_prone \
			or is_crouching or is_air_flipping or is_wall_running or is_on_ladder or is_ledge_climbing \
			or _beam.active or _push.active or not vitality.is_conscious():
		return false
	# Un salto apurado, justo contra el obstáculo, todavía lo libra.
	if intended.dot(up_direction) > 0.5:
		return false
	var flat := intended.slide(up_direction)
	var speed := flat.length()
	# Sin equilibrio, cualquier enganche basta aunque ya vaya más lento.
	if speed < trip_min_speed * (0.5 if is_stumbling else 1.0):
		return false
	var obstacle := Stumble.find_obstacle(self, flat / speed, trip_min_height, trip_max_height)
	if obstacle.is_empty():
		return false
	# El golpe en la pierna es el tropiezo: no cuenta además como choque.
	_collision.cancel()
	trip(flat, obstacle.height)
	return true

## Tropezar con la velocidad `motion` (global). `height`: lo que hay que librar (m).
## A mucha velocidad, sin equilibrio o ya tropezando, termina en caída.
func trip(motion: Vector3, height := 0.2) -> void:
	if is_knocked_down or is_getting_up or not vitality.is_conscious():
		return
	var flat := motion.slide(up_direction)
	var speed := flat.length()
	if speed < 0.1:
		return
	var toward := flat / speed
	var again := is_stumbling
	lose_balance(speed * trip_balance_per_speed)
	stumbled.emit(speed)
	if again or balance.is_broken or speed >= trip_fall_speed:
		velocity = flat * 0.8
		if knock_down(Vector3.UP * 1.5):
			return
	var amount := inverse_lerp(trip_min_speed, trip_fall_speed, speed)
	_stumble.start(toward, speed * Stumble.SPEED_KEPT, speed_base, amount, stumble_duration * lerpf(0.8, 1.15, clampf(amount, 0.0, 1.0)))
	_interrupt_for_stumble(false)
	velocity = toward * _stumble.speed()
	# Un brinco justo para que el cuerpo pase por encima de lo que lo enganchó.
	velocity.y = sqrt(2.0 * get_gravity().length() * (height + 0.07) * global_basis.y.length())

## Algo te empuja a `push` m/s (una pared móvil, otro personaje). Se trastabilla
## hacia ahí; sin equilibrio, o aplastado por el lado contrario, se cae.
func receive_push(push: Vector3) -> bool:
	if not _can_lose_balance():
		return false
	var flat := push.slide(up_direction)
	var speed := flat.length()
	if speed < push_min_speed:
		return false
	var toward := flat / speed
	speed = minf(speed, push_cap_speed)
	if _braced_against(toward):
		speed *= 0.5
	if is_stumbling and _stumble.direction.dot(toward) > 0.5:
		_stumble.sustain(speed)
		return true
	var squeezed := is_stumbling and _stumble.direction.dot(toward) < -0.5
	lose_balance(speed * push_balance_per_speed)
	if balance.is_broken or (squeezed and balance.ratio() < 0.5):
		velocity = flat.limit_length(push_cap_speed)
		return knock_down(Vector3.UP * 1.5)
	var amount := inverse_lerp(push_min_speed, push_cap_speed, speed)
	_stumble.start(toward, speed, 0.4, amount, lerpf(0.65, 1.1, clampf(amount, 0.0, 1.0)), Stumble.Kind.PUSH, push_control)
	_interrupt_for_stumble(amount > 0.6)
	return true

## Empuje de un tackle contra una guardia, por cada m/s que trae.
const TACKLE_KNOCKBACK := 1.5
## Corriendo agachado y de frente se aguanta con el hombro: cuesta esta parte del
## equilibrio (en guardia, el arrollamiento quita 0,4), y el resto es del que se lanza.
const RAM_BALANCE := 0.6
const RAM_STUMBLE_TIME := 0.5
## Velocidad con la que sale despedido quien choca contra una carrera agachada (m/s).
const RAM_THROW := 5.0

## Un tackle de `from` a `motion` m/s. En guardia y de frente se aguanta en pie, pero
## arrolla. Corriendo agachado se atraviesa mientras quede equilibrio.
func receive_tackle(motion: Vector3, from: CharacterBody3D = null) -> bool:
	if is_knocked_down or is_getting_up or vitality.is_dead():
		return false
	var flat := motion.slide(up_direction)
	if flat.length() < 0.5:
		return false
	var toward := flat.normalized()
	_loose.ignore_bodies = 1.0
	if _braced_against(toward) and not is_stumbling and balance.ratio() > 0.5:
		_melee.trample(toward, flat.length() * TACKLE_KNOCKBACK, flat.length() * push_balance_per_speed, MeleeController.Catalog.TRAMPLE)
		return not balance.is_broken or knock_down(Vector3.UP * 1.5)
	var ramming := _is_ramming(toward)
	lose_balance(flat.length() * push_balance_per_speed * (RAM_BALANCE if ramming else 1.0))
	if ramming and not balance.is_broken:
		_ram_through(toward, from)
		return true
	# Cada uno llega con lo suyo: quien corría de frente se dobla, quien huía se va largo.
	velocity = _momentum if _momentum_left > 0 else velocity
	if not knock_down(Vector3.ZERO):
		return false
	if from == null or not from.has_method(&"tackle_into") or not from.tackle_into(self, motion):
		# Sin un cuerpo detrás, solo queda el empuje a la altura de la cintura.
		_ragdoll.strike(toward * flat.length() * 0.5, global_position + up_direction * 1.0)
	return true

## El tackle conecta y `other` cae: los dos cuerpos chocan pieza contra pieza, los
## brazos se cierran y van juntos al suelo. Falso si no venía por el aire.
func tackle_into(other: CharacterBody3D, motion: Vector3) -> bool:
	if not is_tackling or not other._ragdoll.is_active:
		return false
	velocity = motion
	if not knock_down(Vector3.ZERO, null, true):
		return false
	_grapple.start(_ragdoll, other._ragdoll, motion.slide(up_direction).normalized())
	return true

## Chocar con otro personaje frena la cápsula en seco antes de que el tackle se
## resuelva: guardar unos pasos la velocidad que de verdad llevaba.
func _remember_momentum(motion: Vector3) -> void:
	for i in get_slide_collision_count():
		if get_slide_collision(i).get_collider() is CharacterBody3D:
			_momentum_left = maxi(0, _momentum_left - 1)
			return
	_momentum = motion
	_momentum_left = 4

## Corre agachado hacia lo que llega. Trastabillando no hay hombro que valga.
func _is_ramming(toward: Vector3) -> bool:
	return _is_crouch_run_input_active() and not (is_stumbling or is_sliding or is_rolling or is_exposed) \
		and movement_input.get_move_vector().y < -0.3 and _faces(toward)

## Sigue adelante trastabillando y aparta a quien se lanzó.
func _ram_through(toward: Vector3, from: CharacterBody3D) -> void:
	# El encontronazo ya está cobrado: no cuenta además como choque.
	_collision.cancel()
	_collision.cooldown_left = collision_cooldown
	var pace: float = sprint_speed() * crouch_run_speed_factor
	# Con lo que suma la marcha pedida, arranca a su paso y acaba perdiendo casi un tercio.
	_stumble.start(-toward, pace * 0.7, pace * 0.4, 0.35, RAM_STUMBLE_TIME, Stumble.Kind.PUSH, push_control)
	_interrupt_for_stumble(false)
	if from == null:
		return
	# Cae hacia el lado en el que venía, fuera del camino.
	var aside := toward.cross(up_direction)
	if aside.dot(from.global_position - global_position) < 0.0:
		aside = -aside
	# El golpe le entra por los hombros: gira en el aire en vez de salir recto.
	if from.knock_down(-from.velocity):
		from._ragdoll.strike((aside * 0.8 - toward * 0.6) * RAM_THROW + up_direction * 2.0, from._ragdoll.tip_of("mixamorig_Spine2"), 0.6)
	tackle_resisted.emit(from)

## Rebote tras chocar corriendo: se sale despedido hacia atrás, o se cae.
func _recoil(speed: float) -> void:
	var other := _collision.other
	var away := _collision.normal_hit.slide(up_direction)
	if away.length_squared() < 0.01 or not _can_lose_balance() or not is_on_floor() \
			or _wall._wall_jump_control_remaining > 0.0 or _melee.is_busy or _melee.is_lunging:
		return
	away = away.normalized()
	# Dos que se cruzan corriendo rebotan; con el sprint mejorado, también.
	var pace: float = stats.sprint_speed_multiplier()
	if is_instance_valid(other) and other.has_method(&"receive_push"):
		other.receive_push(-away * speed * 0.6)
		pace = maxf(pace, other.stats.sprint_speed_multiplier())
	if speed >= crash_fall_speed * pace and not is_dashing:
		velocity = away * 3.0
		knock_down(Vector3.UP * 1.5)
		return
	var amount := inverse_lerp(collision_min_speed, crash_fall_speed, speed)
	var back := minf(speed * 0.35, 2.6)
	is_dashing = false
	_stumble.start(away, back, 0.2, amount, lerpf(0.45, 0.8, clampf(amount, 0.0, 1.0)), Stumble.Kind.RECOIL, 0.15)
	_interrupt_for_stumble(amount > 0.5)
	velocity.x = away.x * back
	velocity.z = away.z * back

func _can_lose_balance() -> bool:
	return not (is_knocked_down or is_getting_up or is_prone or is_diving or is_rolling or is_sliding
		or is_air_flipping or is_wall_running or is_on_ladder or is_ledge_hanging or is_ledge_climbing) \
		and vitality.is_conscious()

## En guardia y mirando hacia lo que empuja.
func _braced_against(toward: Vector3) -> bool:
	return _melee.guard.active and _faces(toward)

## Mira hacia lo que llega con dirección `toward`.
func _faces(toward: Vector3) -> bool:
	return toward.dot(-global_basis.z.normalized()) < -0.5

func _interrupt_for_stumble(drop_held: bool) -> void:
	is_charging = false
	is_crouch_jumping = false
	jump_charge = 0.0
	_jump.sprint_pending = false
	_air_jump_requested = false
	_bhop_landing_queued = false
	bhop_window_active = false
	bhop_speed_bonus = 0.0
	bhop_chain_count = 0
	_bhop._jedi_bound_started = false
	_model_animation._jedi_visual_hold = 0.0
	_air.running_step = false
	_air.flip_takeoff = Vector2.ZERO
	_ground.recent_sprint_time = 0.0
	_ground.recent_sprint_input_time = 0.0
	_dash.input.cancel()
	_wall_lean.stop()
	_melee.cancel()
	_tk.release()
	if drop_held:
		_carry.drop()

## Avanza el tropiezo y, si se pidió, lo convierte en rodada al apoyar.
func _update_stumble(delta: float) -> void:
	_stumble.tick(delta)
	_stumble_pose.probe(_can_lose_balance() and is_on_floor() and not (is_crouching or held_object), is_stumbling)
	if not is_stumbling or not _stumble.roll_requested or not is_on_floor() or not _stumble.can_trip_again():
		return
	_stumble.roll_requested = false
	if not _spend_stamina(dodge_stamina_cost, &"dodge"):
		return
	var local := global_basis.inverse() * _stumble.direction
	_stumble.stop()
	is_crouching = true
	wants_uncrouch = not movement_input.is_held(&"crouch")
	_start_roll(Vector2(local.x, local.z), sprint_speed() * crouch_run_speed_factor)
	velocity = _ground.roll_direction * _ground.roll_speed
	# Rodar salva parte del equilibrio.
	balance.current = minf(balance.max_posture, balance.current + trip_min_speed * trip_balance_per_speed)

# =============================================================================
# CARRERA Y SALTO DE PARED
# =============================================================================

func _find_run_wall() -> Dictionary:
	# Al entrar buscamos a ambos lados. Después seguimos la cara de apoyo aunque gire la cámara.
	var rays: Array[Vector3] = []
	if is_wall_running:
		rays.append(-_wall_run.normal)
	else:
		var right := global_basis.x.normalized()
		rays.assign([-right, right])
	return _find_wall_surface(rays)

func wall_run_debug() -> Dictionary:
	return {
		"steps": _wall_run.steps,
		"progress": minf(_wall_run.elapsed / wall_run_step_time, 1.0),
		"queued": _wall_run.queued != "",
		"last": _wall_run.last_timing,
		"bonus": maxf(0.0, _wall_run.speed - wall_run_speed),
	}

func get_wall_run_timing() -> String:
	return _wall_run.timing(wall_run_step_time, bhop_prelanding_window, bhop_window_perfect, bhop_window_good)

func _wants_wall_step() -> bool:
	var move := movement_input.get_move_vector()
	return movement_input.is_held(&"sprint") and move.y < -0.3 and move.x * _wall_run.side >= -0.3

func _update_wall_run(delta: float) -> void:
	if is_exposed or not vitality.is_conscious():
		_wall_run.stop()
		return
	if not _can_attempt_traversal() or is_rolling or is_sliding or _wall._wall_jump_control_remaining > 0.0:
		_wall_run.stop()
		return
	if not _wants_wall_step() or _wall_run.expired(wall_run_step_time, bhop_window_good):
		_wall_run.stop()
		return
	var hit := _find_run_wall()
	if not _wall_run.can_follow(hit, global_basis, velocity, movement_input.get_move_vector(), wall_run_min_speed):
		_wall_run.stop()
		return
	if not is_wall_running or _wall_run.ready_for_step(wall_run_step_time):
		if not _spend_stamina(wall_run_step_cost, &"wall_run"):
			_wall_run.stop()
			return
		if is_wall_running:
			_wall_run.step(bhop_speed_increment, bhop_perfect_timing_multiplier, bhop_max_speed)
		else:
			var incoming := velocity
			_reset_air_movement()
			_collision.cancel()
			_wall_run.start(hit, global_basis, incoming, wall_run_speed, bhop_max_speed)
	velocity = _wall_run.advance(hit.gap, wall_run_step_time, get_gravity().y * wall_run_gravity_scale, delta)

func _try_wall_jump() -> bool:
	if is_on_floor() or is_diving or is_prone or is_crouching or is_dashing or is_air_flipping:
		return false
	if _wall._wall_jump_control_remaining > 0.0 or (_stance.tween and _stance.tween.is_running()):
		return false
	var wall := _find_run_wall() if is_wall_running else _find_wall_surface()
	if wall.is_empty() or not _spend_stamina(jump_stamina_cost, &"jump"):
		return false
	var incoming := velocity
	var move := Vector2.ZERO if is_wall_running else movement_input.get_move_vector()
	_reset_air_movement()
	_ledge._ledge_reach_remaining = 0.0
	return _wall.launch(self, wall, move, incoming, wall_jump_up_speed, wall_jump_push_speed, animation_player)

func _find_wall_surface(rays: Array[Vector3] = []) -> Dictionary:
	return _traversal.find_wall(wall_jump_reach, _wall._last_wall_jump_normal, _wall._last_wall_jump_point, rays)

# =============================================================================
# ESCALERAS DE MANO Y AGARRE DE BORDES
# =============================================================================

func can_grab_ladder() -> bool:
	if is_on_ladder or is_ledge_hanging or is_ledge_climbing or inventory_open or is_knocked_down or is_getting_up:
		return false
	if is_crouching or is_prone or is_rolling or is_sliding or is_diving or is_dashing or is_air_flipping or is_charging:
		return false
	if _stance.tween and _stance.tween.is_running():
		return false
	return vitality.is_conscious() and not (is_exposed or is_hard_landing or is_rising_from_prone or _push.active or _melee.is_busy)

func _update_ladder(delta: float, use: bool) -> bool:
	if is_on_ladder:
		if use:
			_ladder.detach()
	else:
		if not use or not can_grab_ladder() or not _ladder.try_attach(self):
			return false
		_reset_air_movement()
		_dash.input.cancel()
		_ledge._ledge_reach_remaining = 0.0
		_wall_lean.stop()
		_melee.cancel()
		_tk.release()
		_carry.drop(0.65)
		_grab_requested = false
		_foot_ik.reset_pose()
		visuals.rotation.y = 0.0
	if is_on_ladder:
		var axis := -movement_input.get_move_vector().y
		var fast := movement_input.is_held(&"sprint")
		var speed := ladder_climb_speed * ladder_sprint_multiplier if fast and axis > 0.05 else ladder_climb_speed
		_ladder.update(self, delta, axis, speed, ladder_slide_speed if fast else 0.0)
	if not is_on_ladder:
		# Al soltar en el aire, la caída comienza en el último apoyo.
		apply_floor_snap()
		was_in_air = not is_on_floor()
		_roll_takeoff_y = global_position.y
		if is_on_floor():
			_wall_run.landed()
			_wall.landed()
	return true

func _update_ledge_grab(delta: float, use: bool) -> bool:
	var lateral_speed := movement_input.get_move_vector().x * ledge_shimmy_speed if is_ledge_hanging else 0.0
	var attempt := _can_attempt_traversal()
	_ledge._ledge_use_requested = use and (is_ledge_hanging or not is_on_floor())
	# En suelo, E sube a cajas y salta vallas. Recoger es con F.
	if is_on_floor() and use and not held_object:
		attempt = _can_melee() and not _melee.is_busy and not is_crouching and not is_charging \
			and not (_stance.tween and _stance.tween.is_running())
		_ledge._ledge_use_requested = attempt
	return _ledge.update(delta, attempt, ledge_grab_reach, lateral_speed, movement_input.is_held(&"sprint"))

func _can_attempt_traversal() -> bool:
	if is_on_floor() or is_dashing or is_diving or is_crouching or is_prone or is_air_flipping or is_stumbling:
		return false
	return not (_stance.tween and _stance.tween.is_running())

func _reset_air_movement() -> void:
	_wall_run.stop()
	velocity = Vector3.ZERO
	_landing.roll_time_left = 0.0
	_wall._wall_jump_control_remaining = 0.0
	_wall._wall_jump_animation_remaining = 0.0
	_model_animation._jedi_visual_hold = 0.0
	was_in_air = true
	is_charging = false
	jump_charge = 0.0
	is_crouch_jumping = false
	_jump.sprint_pending = false
	_bhop_landing_queued = false
	bhop_window_active = false
	bhop_speed_bonus = 0.0
	bhop_chain_count = 0
	_bhop._jedi_bound_started = false
	_stop_air_flip()
	_air.running_step = false
	_ground.recent_sprint_time = 0.0
	_ground.recent_sprint_input_time = 0.0

# =============================================================================
# BUNNY HOP SYSTEM
# =============================================================================

func handle_landing_detection(delta):
	if _bhop.detect_landing(delta, is_on_floor(), _dash.sprint or not is_dodging and _dash.recovery_left <= 0.0, _jump.sprint_pending, _bhop_settings()):
		_stop_air_flip()
		_air.running_step = false
	if is_on_floor() and velocity.y <= 0.0:
		_air.running_step = false
		_air.flip_takeoff = Vector2.ZERO

func try_bunny_hop():
	if is_diving or is_prone or movement_input.is_held(&"prone"):
		return
	# Bunny Hop requiere: Shift presionado + timing correcto + stamina + no agachado
	var is_sprint_held = movement_input.is_held(&"sprint")

	if not bhop_enabled or is_crouching or not is_sprint_held:
		# No intentamos bhop, salto normal/carga
		handle_normal_jump_start()
		return

	if stamina < action_cost(bhop_stamina_cost, &"bunny_hop"):
		# Sin stamina: salto normal sin boost
		handle_normal_jump_start()
		return
	# La pulsación en el último instante del vuelo queda preparada para el contacto.
	if not is_on_floor():
		var time_to_land := _time_until_landing(bhop_prelanding_window)
		if time_to_land <= bhop_prelanding_window:
			_bhop.queue_landing(time_to_land, bhop_prelanding_window)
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
	_jump.sprint_pending = true
	_jump.sprint_timing = timing
	handle_normal_jump_start()

func _time_until_landing(window: float, include_ascent: bool = false) -> float:
	return _landing.time_until(self, window, include_ascent)

func get_bhop_timing() -> String:
	return _bhop.timing(is_on_floor(), _bhop_settings())

func execute_bunny_hop(timing: String):
	if not _spend_stamina(bhop_stamina_cost, &"bunny_hop"):
		return
	var launch := _bhop.launch(timing, movement_input.get_move_vector(), movement_input.is_held(&"sprint"), transform.basis, get_gravity(), _bhop_settings(), velocity)
	velocity = _bhop.begin_boost(launch.velocity, velocity)
	velocity.y *= load_effect(ItemCatalog.Effect.JUMP)
	_air.flip_takeoff = launch.flip_takeoff
	if launch.running_step:
		_start_running_step_jump()
	else:
		_air.running_step = false
		if bhop_chain_count >= bhop_min_chain_for_boost:
			# Conservar el pie adelantado al entrar en la cadena de sprint.
			_model_animation.next_takeoff()
		else:
			# El clip genérico "jump" lleva la pierna izquierda adelante.
			_model_animation.last_takeoff = "left"
	if launch.feedback:
		play_bhop_feedback(timing)
	is_crouch_jumping = false

func play_bhop_feedback(timing: String):
	_camera_controller.play_bhop_feedback(timing, bhop_chain_count, is_crouching)

func handle_normal_jump_start():
	if is_diving or is_prone:
		return
	if is_on_floor() and stamina < action_cost(jump_stamina_cost, &"jump"):
		return
	_stop_slide()
	_stop_roll()
	_stop_air_flip()
	_air.running_step = false
	# Si estamos en el suelo, iniciar carga (Prototype)
	if is_on_floor():
		if is_crouching:
			# Crouch Jump: saltar agachado
			if not _spend_stamina(jump_stamina_cost, &"jump"):
				return
			is_crouch_jumping = true
			velocity.y = jump_base_force * 0.9
			return

		is_charging = true
		jump_charge = 0.0
		# La anticipación tiene su propio clip, sincronizado con la fuerza acumulada.

func handle_jump_charge(delta):
	_jump_coyote_left = jump_coyote_time if is_on_floor() else maxf(0.0, _jump_coyote_left - delta)
	if not is_charging:
		_jump.sprint_pending = false
		return

	if is_on_floor() and movement_input.is_held(&"jump"):
		_jump.advance_charge(delta)
		# Pasado el toque, es un salto cargado: se pierde el impulso del bunny hop.
		if _jump.sprint_pending and jump_charge / JUMP_CHARGE_RATE > sprint_jump_tap_max_time:
			_jump.sprint_pending = false
			bhop_speed_bonus = 0.0
			bhop_chain_count = 0
	elif movement_input.is_held(&"jump") and _jump_coyote_left > 0.0 and velocity.y <= 0.0:
		# Recién salido del borde: conservar la carga sin sumar más hasta que suelte.
		pass
	elif movement_input.just_released(&"jump") and is_charging:
		if _jump.sprint_pending:
			# Toque corto: ejecutar el salto de sprint / bunny hop.
			_jump.sprint_pending = false
			if _can_bunny_hop():
				is_charging = false
				jump_charge = 0.0
				execute_bunny_hop(_jump.sprint_timing)
				return
			bhop_speed_bonus = 0.0
			bhop_chain_count = 0
		release_jump_charge()
	else:
		# Si se cancela (ej: caída, stun)
		is_charging = false
		_jump.sprint_pending = false
		jump_charge = 0.0

func release_jump_charge():
	var released := _jump.release(velocity, transform.basis, movement_input.get_move_vector(), _stamina_pool, action_cost(jump_stamina_cost, &"jump"), action_cost(charged_jump_stamina_cost, &"charged_jump"), stamina_recover_delay, jump_base_force, speed_base, profile)
	if not released.accepted:
		return
	velocity = released.velocity
	velocity.y *= load_effect(ItemCatalog.Effect.JUMP)
	var charge_ratio := released.charge_ratio
	var used_long_jump := released.used_long_jump

	_air.flip_takeoff = _ground.recent_sprint_input if _ground.recent_sprint_input_time > 0.0 else Vector2.ZERO
	if _air.flip_takeoff.y < -0.3 and charge_ratio <= running_tap_jump_max_charge and not used_long_jump:
		_start_running_step_jump()
	else:
		_air.running_step = false
	jump_charge = 0.0

# =============================================================================
# MOVIMIENTO
# =============================================================================

func handle_movement_logic(delta):
	var input_dir = Vector2.ZERO if inventory_open or is_dazed else movement_input.get_move_vector()
	var direction = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	var forward_amount = -input_dir.y
	if is_sliding:
		velocity = _ground.slide_velocity(velocity, delta, crouch_speed, slide_deceleration)
		return
	if is_rolling:
		velocity = _ground.roll_velocity(velocity, delta, _is_crouch_run_input_active(), sprint_speed() * crouch_run_speed_factor, crouch_speed, ground_acceleration, roll_deceleration)
		return

	velocity = _bhop.apply_boost(velocity, delta)
	_bhop.decay_direction(forward_amount, delta, _bhop_settings())
	if bhop_speed_bonus > 0 and not is_on_floor():
		velocity = _bhop.air_velocity(velocity, direction, forward_amount, movement_input.is_held(&"sprint"), delta, _bhop_settings(), air_control * air_control_lerp_multiplier)
		return

	# --- MOVIMIENTO EN EL SUELO ---
	var current_speed = speed_base
	var top_speed := sprint_speed()
	var guarding := _standing_guard()
	_directional_speed = false

	if is_prone:
		current_speed = prone_speed
	elif _is_crouch_run_input_active():
		current_speed = top_speed * crouch_run_speed_factor
	elif is_crouching:
		current_speed = crouch_speed
	elif guarding:
		# Shift acelera el arrastre dentro de la guardia, sin entrar en carrera.
		current_speed = speed_base * (1.0 if _sprint_requested() else 0.5)
	elif is_on_floor() and _sprint_requested():
		current_speed = top_speed

	if is_on_floor():
		# El impulso del bunny hop se conserva al aterrizar y decae con bhop_momentum_decay,
		# en vez de caer de golpe a la del sprint en cuanto se toca el suelo.
		if not guarding and bhop_speed_bonus > 0.0 and current_speed >= top_speed and forward_amount > bhop_forward_threshold_partial:
			current_speed = minf(current_speed + bhop_speed_bonus, bhop_max_speed)
		elif not (guarding or is_crouching or is_prone or _beam.active):
			_directional_speed = true
			current_speed *= _direction_speed_factor(input_dir)
		current_speed *= _slope_speed_multiplier()
	current_speed *= load_effect(ItemCatalog.Effect.SPEED)
	if is_reloading():
		current_speed *= reload_speed_factor
	current_speed *= _melee.speed_factor() * (1.0 - 0.40 * maxf(_weapons.pose.aim, _carry.aim_blend))
	if not is_on_floor() and _sprint_requested() and not (is_crouching or is_prone or guarding):
		# Saltar corriendo conserva la carrera. En el aire no se gana velocidad.
		current_speed = maxf(current_speed, minf(get_horizontal_speed(), top_speed))
	_motion_speed = current_speed
	if _beam.active and is_on_floor() and velocity.y <= 0.0 and not is_prone:
		velocity = _beam.guide(self, direction, minf(beam_crouch_speed if is_crouching else beam_speed, current_speed), delta)
	else:
		var settings := _locomotion_settings()
		if guarding:
			# Frenar al entrar desde carrera y plantar al soltar la dirección.
			settings.speed_decay_rate = maxf(speed_decay_rate, ground_turn_acceleration)
			settings.ground_deceleration_multiplier = settings.speed_decay_rate / maxf(current_speed, 0.1)
		elif is_dazed:
			# Expuesto apenas frena: en blanco se detiene donde está.
			settings.ground_deceleration_multiplier = ground_acceleration / maxf(current_speed, 0.1)
		velocity = _locomotion.move(velocity, direction, current_speed, is_on_floor(), delta, settings)

# =============================================================================
# CROUCH, PRONE & CROUCH JUMP
# =============================================================================

## 1 hacia delante, y los factores laterales y de retroceso en sus ejes. Una elipse
## une los extremos para que girar la dirección no dé saltos de velocidad.
func _direction_speed_factor(move: Vector2) -> float:
	if move.is_zero_approx():
		return 1.0
	var dir := move.normalized()
	return 1.0 / Vector2(dir.x / strafe_speed_factor, dir.y / (backward_speed_factor if dir.y > 0.0 else 1.0)).length()

## Velocidad equivalente hacia delante: distingue andar de correr en cualquier dirección.
func _gait_speed() -> float:
	var speed := get_horizontal_speed()
	if not _directional_speed:
		return speed
	var local := global_basis.inverse() * velocity
	return speed / _direction_speed_factor(Vector2(local.x, local.z))

func _update_recent_sprint(delta: float) -> void:
	var eligible := not is_dodging and not is_crouching and is_on_floor() and movement_input.is_held(&"sprint") and _gait_speed() > speed_base * 1.3
	_ground.update_recent_sprint(delta, eligible, movement_input.get_move_vector(), velocity, global_basis, speed_base)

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
	if _ground.slide_expired(delta):
		_stop_slide()

## Quien se desliza pasa por debajo de quien vuela en zambullida o tackle, y al revés.
## La excepción de colisión solo vive mientras uno desliza y el otro está en el aire.
func _update_slide_under() -> void:
	for other in get_tree().get_nodes_in_group(&"characters"):
		if other == self or not other is CharacterBody3D:
			continue
		var passes: bool = (is_sliding and other.is_diving and not other.is_on_floor()) or (is_diving and not is_on_floor() and other.is_sliding)
		var known := _slide_under_with.has(other)
		if passes and not known:
			add_collision_exception_with(other)
			_slide_under_with[other] = true
		elif not passes and known:
			remove_collision_exception_with(other)
			_slide_under_with.erase(other)
	for other in _slide_under_with.keys():
		if not is_instance_valid(other):
			_slide_under_with.erase(other)

func _start_slide() -> void:
	if is_sliding or is_rolling or not is_crouching or not is_on_floor() or is_dashing or is_prone:
		return
	if _ground.start_slide(velocity, speed_base, slide_duration):
		_apply_stance(slide_height, slide_height * 0.5, 0.6)

func _stop_slide() -> void:
	if is_sliding and is_crouching and not is_prone:
		if _can_fit_height(crouch_height):
			apply_crouch(true)
		else:
			# Bajo un hueco bajo no se puede levantar: seguir a ras de suelo.
			_enter_prone()
			return
	_ground.stop_slide()

func _update_roll_state(delta: float) -> void:
	if not is_rolling:
		_check_roll_start(delta)
		return
	if not is_on_floor() or is_prone or is_dashing or is_zero_approx(_ground.roll_time_left):
		_stop_roll()

# Solo al pulsar C con velocidad lateral real. Desde reposo se conserva la rodada normal.
func _try_sprint_roll(input_dir: Vector2) -> bool:
	if not is_on_floor() or is_dashing or not _can_dodge() or velocity.y > 0.0:
		return false
	if not movement_input.is_held(&"sprint") or absf(input_dir.x) <= 0.6 or absf(input_dir.y) >= 0.3:
		return false
	var side_speed := velocity.dot(global_basis.x.normalized()) * signf(input_dir.x)
	if side_speed <= speed_base or not _spend_stamina(dodge_stamina_cost, &"dodge"):
		return false
	is_crouching = true
	_ground.recent_sprint_time = 0.0
	_ground.recent_sprint_input_time = 0.0
	_clear_bhop_for_dash()
	_start_roll(input_dir, sprint_roll_speed, true)
	return true

func _check_roll_start(delta: float) -> void:
	var eligible := is_on_floor() and not is_prone and not is_dashing and not is_sliding and not is_charging and velocity.y <= 0.0
	var crouch_sprint: bool = is_crouching and movement_input.is_held(&"crouch") and movement_input.is_held(&"sprint")
	if _ground.should_start_roll(delta, eligible, movement_input.get_move_vector(), get_horizontal_speed(), speed_base, crouch_sprint):
		_start_roll(movement_input.get_move_vector(), get_horizontal_speed())

func _start_roll(input_dir: Vector2, speed: float, sprint_roll := false) -> void:
	_ground.start_roll(input_dir, speed, global_basis, sprint_roll_duration if sprint_roll else roll_duration, sprint_roll)
	_apply_stance(crouch_height * 0.75, crouch_height * 0.375, 0.9)

func _stop_roll() -> void:
	if is_rolling and is_crouching and not is_prone:
		apply_crouch(true)
	_ground.stop_roll()

func _start_air_flip(direction: Vector2) -> void:
	if is_air_flipping or is_on_floor() or is_prone or is_diving or is_dashing or _air.flip_takeoff == Vector2.ZERO:
		return
	# Reservar C para la rodada si estamos por aterrizar en un nivel inferior.
	if _anticipates_landing_roll(_landing.roll_time_left):
		return
	if _time_until_landing(air_flip_min_time, true) < air_flip_min_time:
		return
	_air.start_flip(direction, air_flip_duration)
	is_jedi_sprinting = false
	_model_animation._jedi_visual_hold = 0.0

func _start_running_step_jump() -> void:
	_air.start_step(_model_animation._next_step_jump_clip(), velocity.y, get_gravity())

func _stop_air_flip() -> void:
	_air.stop_flip()

func _update_air_flip_state(delta: float) -> void:
	_air.update_flip(delta, is_on_floor() or is_prone or is_dashing or is_diving)

func apply_crouch(crouched: bool):
	_stance.apply_crouch(crouched)

func _apply_stance(height: float, center_y: float, camera_y: float) -> void:
	_stance.apply(height, center_y, camera_y)

func _enter_prone() -> void:
	is_prone = true
	_stop_slide()
	_stop_roll()
	_stop_air_flip()
	_air.running_step = false
	is_crouching = false
	wants_uncrouch = false
	is_dashing = false
	is_charging = false
	is_crouch_jumping = false
	jump_charge = 0.0
	bhop_speed_bonus = 0.0
	bhop_chain_count = 0
	var horizontal_velocity := Vector2(velocity.x, velocity.z).limit_length(prone_speed)
	velocity.x = horizontal_velocity.x
	velocity.z = horizontal_velocity.y
	_apply_stance(prone_height, prone_height * 0.5, 0.55)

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
		_dive._prone_locked = false
		# Empuja con las manos, apoya una rodilla y sube; termina agachado si queda en cuclillas.
		_start_prone_transition("prone_get_up", is_crouching, prone_get_up_crouch_duration if is_crouching else prone_get_up_duration)

# Empuja con los brazos y cae de pie recogiendo las piernas. Sin espacio o sin estamina, se levanta normal.
func _spring_up_from_prone() -> void:
	if not can_uncrouch() or not _spend_stamina(jump_stamina_cost, &"jump"):
		_stand_up_from_prone()
		return
	is_prone = false
	is_crouching = false
	wants_uncrouch = false
	apply_crouch(false)
	_dive._prone_locked = false
	_start_prone_transition("prone_spring_up", false, prone_spring_up_duration)

# Tumbarse con Z desde el suelo: retrasa un pie, apoya rodillas y manos y extiende las piernas.
func _lie_down_from_floor() -> void:
	var from_crouch := is_crouching
	_enter_prone()
	_start_prone_transition("prone_get_down", from_crouch, prone_get_down_crouch_duration if from_crouch else prone_get_down_duration)

func _start_prone_transition(clip: String, crouched: bool, duration: float) -> void:
	_prone_transition_clip = clip + ("_crouch" if crouched else "")
	_prone_transition_duration = duration
	_prone_transition_left = duration
	velocity.x = 0.0
	velocity.z = 0.0

func _update_prone_transition(delta: float) -> bool:
	if _prone_transition_left <= 0.0:
		return false
	# Se pierde el apoyo, empieza una zambullida o cambia la postura: la animación se corta.
	var lying := _prone_transition_clip.begins_with("prone_get_down")
	if not is_on_floor() or is_diving or is_prone != lying:
		_prone_transition_left = 0.0
		return false
	_prone_transition_left = maxf(0.0, _prone_transition_left - delta)
	velocity.x = 0.0
	velocity.z = 0.0
	velocity += get_gravity() * delta
	move_and_slide()
	return true

func can_uncrouch() -> bool:
	return _can_fit_height(default_height)

func _can_fit_height(height: float) -> bool:
	return _stance.can_fit(height)

func handle_box_pushing():
	for i in get_slide_collision_count():
		var collision = get_slide_collision(i)
		var collider = collision.get_collider()

		if collider is RigidBody3D and not collider.is_in_group(PushAction.GROUP):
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

## Empuje de cuerpos pesados: busca la cara contra la que camina, guarda el arma
## (con su gesto) antes de apoyar las manos y cobra estamina mientras lo mueve.
func _update_push(delta: float, intended: Vector3) -> void:
	var input := Vector2.ZERO if inventory_open else movement_input.get_move_vector()
	var direction := global_basis * Vector3(input.x, 0.0, input.y)
	var can_push := is_on_floor() and _hands_free() and not is_crouching and not is_charging \
		and not _melee.is_busy and not inventory_open and not _beam.active and stamina > 1.0
	if _push.grabbing:
		_update_grab(delta, intended, can_push)
		return
	if _grab_requested and can_push:
		var handle := PushAction.find_handle(self)
		if not handle.is_empty():
			if _weapons.equipped != &"unarmed" or _weapons.switching:
				_weapons.select(&"unarmed", true)
			_push.grab(handle, global_position)
			_update_grab(delta, intended, can_push)
			return
	_grab_requested = false
	var found := _push.find_contact(self, direction) if can_push else {}
	if not found.is_empty() and (_weapons.equipped != &"unarmed" or _weapons.switching):
		if not _weapons.switching:
			_weapons.select(&"unarmed", true)
		found = {}
	if not can_push:
		_push.release()
	var moved := _push.tick(found, intended, stats.efficiency(&"fuerza"), delta)
	if moved and not _spend_stamina(push_stamina_per_second * _push.effort() * delta):
		_push.release()
	# Al chocar con la cara, move_and_slide deja la marcha en cero y el paso
	# siguiente vuelve a acelerar: el personaje tartamudeaba y perdía el contacto.
	# Empujando, conserva la velocidad que llevaba.
	if _push.active and not found.is_empty():
		velocity.x = intended.x
		velocity.z = intended.z
	_sync_push_pose(1.0)


## Arrastre agarrado de un asa: el cuerpo sigue al personaje y se inclina hacia
## atrás al tirar.
func _update_grab(delta: float, intended: Vector3, can_hold: bool) -> void:
	_grab_requested = false
	var to_handle := _push.contact - global_position
	to_handle.y = 0.0
	var facing := to_handle.normalized().dot(-global_basis.z) > 0.0
	var keep := can_hold and facing \
		and _push.tick_grab(global_position, intended, stats.efficiency(&"fuerza"), delta)
	if keep and _push.grab_moving():
		keep = _spend_stamina(push_stamina_per_second * _push.effort() * delta)
	if not keep:
		_push.release()
		_sync_push_pose(1.0)
		return
	# Igual que al empujar: chocar con el cuerpo no debe dejar la marcha en cero.
	if _push.touching(self):
		velocity.x = intended.x
		velocity.z = intended.z
	var away := intended.dot(_push.normal)
	_sync_push_pose(-1.0 if away > 0.2 else (0.6 if away < -0.2 else 0.1))


func _sync_push_pose(lean: float) -> void:
	if _push.active:
		_push_pose.face_point = _push.contact
		_push_pose.face_normal = _push.normal
		_push_pose.face_top = _push.top_height()
		_push_pose.grip = _push.grabbing
		_push_pose.grip_points = _push.grip_points
		_push_pose.lean_target = lean
	_push_pose.target_weight = 1.0 if _push.active else 0.0

# Esta predicción solo elige la pose. El contacto real decide si se amortigua.

func _anticipates_hard_landing(window: float) -> bool:
	return _landing.anticipates(self, window, hard_landing_min_speed)

func _can_roll_from_drop(landing_y: float) -> bool:
	if _skip_low_roll or is_sliding or is_rolling or is_air_flipping or is_dashing or is_exposed:
		return false
	if is_prone or is_diving or is_wall_running or not vitality.is_conscious():
		return false
	return _roll_takeoff_y - landing_y >= landing_roll_min_drop - 0.001

# La predicción reserva la tecla para la rodada. Solo el contacto real puede iniciarla.
func _anticipates_landing_roll(window: float) -> bool:
	if window <= 0.0 or velocity.y >= 0.0:
		return false
	if _anticipates_hard_landing(window):
		return true
	if _skip_low_roll:
		return false
	var t: float = _time_until_landing(window)
	if t < 0.0 or t > window:
		return false
	var fall_delta := 0.5 * get_gravity().y * t * (t + get_physics_process_delta_time())
	var landing_y := global_position.y + velocity.y * t + fall_delta
	return _can_roll_from_drop(landing_y)

func _landing_roll_direction() -> Vector2:
	return _landing.roll_direction(movement_input.get_move_vector(), global_basis, velocity)

## La pelota puede tocar los pies antes del suelo, incluso si ya se soltó C.
func get_roll_direction() -> Vector3:
	if is_rolling:
		return _ground.roll_direction
	if is_air_flipping:
		return velocity.slide(Vector3.UP).normalized()
	if _anticipates_landing_roll(_landing.roll_time_left):
		var dir := _landing_roll_direction()
		return (global_basis * Vector3(dir.x, 0.0, dir.y)).normalized()
	return Vector3.ZERO

## Daño y pérdida de postura al chocar contra una pared u obstáculo. Un agarre de
## cornisa o un salto de pared durante la espera lo anulan: son contactos buscados.
func _apply_collision_impact(speed: float) -> void:
	if is_on_ladder or is_ledge_hanging or is_ledge_climbing or _wall._wall_jump_control_remaining > 0.0 or _wall._wall_jump_animation_remaining > 0.0:
		return
	last_collision_speed = speed
	var impact := FallImpact.evaluate(speed, collision_trauma_min_speed, collision_trauma_per_speed, collision_wound_min_speed, collision_wounds_per_speed, collision_posture_min_speed, collision_posture_per_speed)
	if impact.trauma > 0.0 or impact.wounds > 0.0:
		take_damage(impact.trauma, impact.wounds)
	posture.lose(impact.posture, posture_recovery_delay)
	collided.emit(speed)

## Daño y pérdida de postura al aterrizar. Debe evaluarse antes de _try_hard_landing,
## porque la rodada reinicia la ventana de amortiguación.
func _apply_fall_impact(falling_speed: float) -> void:
	if not is_on_floor() or falling_speed < hard_landing_min_speed:
		return
	last_fall_speed = falling_speed
	var factor := stats.fall_damage_factor()
	if not is_zero_approx(_landing.roll_time_left):
		factor *= rolled_landing_factor
	var impact := FallImpact.evaluate(falling_speed, fall_trauma_min_speed, fall_trauma_per_speed, fall_wound_min_speed, fall_wounds_per_speed, fall_posture_min_speed, fall_posture_per_speed, factor)
	if impact.trauma > 0.0 or impact.wounds > 0.0:
		take_damage(impact.trauma, impact.wounds)
	posture.lose(impact.posture, posture_recovery_delay)

func _try_hard_landing(falling_speed: float) -> void:
	if not is_on_floor() or falling_speed <= 0.0 or is_diving or is_prone:
		return

	var roll_requested := not is_zero_approx(_landing.roll_time_left)
	if falling_speed < hard_landing_min_speed:
		roll_requested = roll_requested or movement_input.is_held(&"crouch")
		if not roll_requested or not _can_roll_from_drop(global_position.y):
			return

	var roll_dir := _landing_roll_direction() if roll_requested else Vector2.ZERO
	_reset_air_movement()
	was_in_air = false
	_ledge._ledge_use_requested = false
	_air_jump_requested = false
	is_crouching = true
	if roll_dir != Vector2.ZERO:
		wants_uncrouch = not movement_input.is_held(&"crouch")
		_start_roll(roll_dir, sprint_speed() * crouch_run_speed_factor)
		velocity = _ground.roll_direction * _ground.roll_speed
		return

	wants_uncrouch = false
	_landing.recovery_left = hard_landing_duration
	apply_crouch(true)

func _update_hard_landing(delta: float) -> bool:
	if not is_hard_landing:
		return false
	if not _landing.advance_recovery(delta, is_on_floor()):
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

func _update_slope(delta: float) -> void:
	_locomotion.update_slope(self, movement_input.get_move_vector(), delta, slope_response, slope_min_angle)

func _slope_speed_multiplier() -> float:
	return _locomotion.slope_multiplier(slope_uphill_speed_factor, slope_downhill_speed_bonus)

func _update_slope_lean(h_speed: float, delta: float) -> void:
	var can_lean := is_on_floor() and not (is_sliding or is_rolling or is_diving or is_prone or is_dashing or is_ledge_hanging or is_ledge_climbing or is_on_ladder or is_hard_landing or is_charging)
	_locomotion.update_lean(self, visuals, can_lean, h_speed, delta, speed_base, slope_response, slope_min_angle, slope_lean_max)

func get_horizontal_speed() -> float:
	return Vector3(velocity.x, 0, velocity.z).length()

# =============================================================================
# ANIMACIÓN & TIMING JEDI SPRINT
# =============================================================================

## Un toque de Espacio con dirección es un salto en carrera, un bunny hop o una esquiva:
## la pose de carga solo aparece cuando ya no puede ser un toque.
func _charge_pose_visible() -> bool:
	return is_charging and (movement_input.get_move_vector().is_zero_approx()
		or jump_charge / JUMP_CHARGE_RATE > sprint_jump_tap_max_time + 0.001)

func update_animation_parameters(delta: float):
	var h_speed = get_horizontal_speed()
	_model_animation.update_direction(velocity, global_basis, h_speed)

	# Condición para Jedi Sprint:
	# Requiere cadena mínima de bhop y haber superado la velocidad de carrera estándar
	var should_jedi_sprint = bhop_chain_count >= bhop_min_chain_for_boost and h_speed > (sprint_speed() + 0.2) and (not is_on_floor() or time_since_landed <= JEDI_CONTACT_TIME or velocity.y > 0.0) and not is_crouching and not is_prone and not _charge_pose_visible() and not is_dashing and not is_air_flipping and not _model_animation._moving_backwards and _model_animation._strafe_direction == 0
	is_jedi_sprinting = should_jedi_sprint
	# Evitar un parpadeo de carrera normal durante el breve contacto entre bhops.
	# Esta tolerancia solo afecta a la pose; no altera velocidad, stamina ni timing.
	if is_jedi_sprinting:
		_model_animation._jedi_visual_hold = 0.12
	# En el suelo, pasado el apoyo, se sigue corriendo: retenerla la dejaba patinando.
	elif not is_on_floor() and bhop_chain_count >= bhop_min_chain_for_boost and bhop_speed_bonus > 0.5 and h_speed > speed_base and movement_input.is_held(&"sprint") and movement_input.get_strength(&"move_forward") > 0.3 and not _model_animation._moving_backwards and _model_animation._strafe_direction == 0 and not is_crouching and not is_prone and not is_charging and not is_dashing:
		_model_animation._jedi_visual_hold = maxf(0.0, _model_animation._jedi_visual_hold - delta)
	else:
		_model_animation._jedi_visual_hold = 0.0
	var was_balancing := _beam.active
	# Atacar y esquivar en guardia conservan el equilibrio. Un golpe recibido sí puede sacarlo.
	_beam.update(self, _traversal, _feet_can_plant() and not ((is_charging and not _defending())
		or (is_dashing and not _dash.stepping) or is_hard_landing or _melee.stagger_left > 0.0 or held_object),
		delta, _dash.stepping, is_crouching)
	if _beam.active and not was_balancing and movement_input.uses_device_input:
		rotate_y(_camera_controller.take_orbit_yaw())
	if is_wall_running:
		var local_dir := global_basis.inverse() * _wall_run.direction
		visuals.rotation.y = atan2(-local_dir.x, -local_dir.z)
	else:
		_update_dive_body_yaw(delta)
	if movement_input.uses_device_input:
		_camera_controller.update_shoulder(delta, _wall_run.side)
	_update_slope_lean(h_speed, delta)
	# Elegir el clip después de calcular el estado y la cadencia de este frame.
	var guarding := (_standing_guard() and h_speed <= speed_base) or (_dash.stepping and is_on_floor())
	_update_model_animation(h_speed, delta, guarding)
	_place_model(delta)
	if is_tackling or _tackle_pose.active:
		var landing_time := _time_until_landing(_tackle_pose.LANDING_WINDOW) if is_tackling else 0.0
		_tackle_pose.update_pose(delta, is_tackling, _dive.tackle_connected, landing_time)
	if held_object:
		_weapons.select(&"unarmed")
	var lying := StringName(_dive._dive_lying_clip) if _can_use_lying() else &""
	_weapons.pose.set_lying(lying, delta)
	_off_hand_pose.lying = lying
	_weapons.crawling = _is_crawling()
	_weapons.tick(delta, _can_handle_weapons(true) or (_weapons.equipped in _weapons.GUNS and _can_shoot_sliding()),
		orbit_camera_active, is_on_ladder)
	if _carry.update_aim(delta):
		_weapons.zoom(maxf(_weapons.pose.aim, _carry.aim_blend))
	_update_off_hand(delta)
	var staff_guard := _weapons.pose.staff_guard
	_melee_pose.update_pose(delta, _melee, staff_guard)
	_foot_ik.footwork = _melee_pose.footwork
	# Con dos manos la vara adelanta el hombro de apoyo. Con una mano
	# o a puño limpio se adelanta el hombro principal y su mismo pie.
	var two_handed := MeleeCatalog.is_long(_weapons.equipped)
	var guard_weight := staff_guard if two_handed else _melee_pose.standing_guard
	# También el escudo adelanta el lado contrario a la mano principal.
	var guard_lead := -_melee.lead_blend if two_handed or _melee.shield else _melee.lead_blend
	var guard_walk := guarding and (active_model_animation == "runtime/idle" and h_speed > 0.05 or _dash.stepping)
	var stepping := _melee.staff_step.first_side != 0 or guard_walk
	# El giro en guardia usa los mismos apoyos que el arrastre, incluso
	# cuando el ratón solo corrige la mirada sin llegar a dar un paso.
	var idle_guard := active_model_animation == "runtime/idle" and not _beam.active \
		and (guard_weight > 0.0 or stepping or not _turn_in_place.active)
	_foot_ik.combat_stance(delta, _melee.readiness if idle_guard else 0.0, _melee.lead_blend,
		_melee_pose.support_shift(), _melee.staff_step, guard_weight, guard_lead)
	_foot_ik.update_guard_steps(delta, guard_walk, guard_walk and _sprint_requested(), _dash.step_phase, defensive_step_distance)
	_update_wall_lean()
	var sprint := _model_animation.sprint
	sprint.update_lean(delta, h_speed >= superhuman_speed, deg_to_rad(superhuman_lean), jedi_blend_time)
	_foot_ik.min_toe = _foot_ik.SPRINT_TOE if sprint.active else 0.0
	# El suelo es la referencia para la IK. El modelo conserva una parte del arco.
	_foot_ik.update_ground(_feet_can_plant() or sprint.active, sprint.ground_drop)
	# Preparando un salto en la orilla, el borde no empuja: el salto sale desde ahí.
	_edge_slip.update(delta, is_on_floor() and not _beam.active and not is_charging and _foot_ik.probed and not _foot_ik.supported.has(true))
	# Con una rodilla en el suelo se pivota sin dar los pasos de pie.
	_turn_in_place.set_ground_pose(is_on_floor() and not stepping and active_model_animation in ["runtime/idle", "runtime/beam_idle", "runtime/beam_crouch_idle"],
		is_on_floor() and _model_animation.kneel_blend_left > 0.0, guard_weight)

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
		var blend_factor = clamp((h_speed - sprint_speed()) / max(0.1, bhop_max_speed - sprint_speed()), 0.0, 1.0)
		set_anim_param("parameters/blend_sprint", blend_factor)

func set_anim_param(param_path: String, value: Variant):
	if animation_tree and param_path in animation_tree:
		animation_tree.set(param_path, value)

# Las diagonales conservan la fase y el sentido del ciclo base, con su propia duración.

## Los pies se apoyan en el suelo salvo en maniobras que ya posan las piernas.
func _feet_can_plant() -> bool:
	if not is_on_floor() or not vitality.is_conscious():
		return false
	if _model_animation.kneel_blend_left > 0.0:
		return false
	return not (is_prone or is_rising_from_prone or is_getting_up or is_diving or is_sliding or is_rolling or is_air_flipping
		or is_ledge_hanging or is_ledge_climbing or is_wall_running or is_on_ladder)

## Distancia del cuerpo al suelo que tiene debajo, o INF.
func _ground_gap() -> float:
	if is_on_floor():
		return 0.0
	var reach := (_model_animation.sprint.MAX_GAP + 0.1) * global_basis.y.length()
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.1,
		global_position + Vector3.DOWN * reach, collision_mask, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return INF if hit.is_empty() else maxf(global_position.y - hit.position.y, 0.0)


## Solo elige la pose del bunny hop. La velocidad, el timing y la estamina no la consultan.
func _sprint_stride_visible(h_speed: float) -> bool:
	var sprint := _model_animation.sprint
	if is_on_floor():
		# Entre saltos, y también después del último, mientras dure el impulso.
		return (bhop_speed_bonus > 0.0 and h_speed > sprint_speed() + (0.3 if sprint.active else 0.6)
			and _feet_can_plant() and not is_crouching and not is_dashing and not is_hard_landing
			and not _charge_pose_visible() and not _defending() and not _push.active and not is_stumbling
			and _melee.stagger_left <= 0.0 and not is_knocked_down
			and not _model_animation._moving_backwards and _model_animation._strafe_direction == 0)
	if not is_jedi_sprinting and _model_animation._jedi_visual_hold <= 0.0 or _air.running_step:
		return false
	if _ground_gap() <= sprint.MAX_GAP * global_basis.y.length():
		return true
	if sprint.active:
		# Sin suelo cerca, el último paso se convierte en un salto largo.
		_start_running_step_jump()
	return false


## Altura del modelo respecto del cuerpo físico, y cuánto la acompaña la cámara.
func _place_model(delta: float) -> void:
	var sprint := _model_animation.sprint
	var gap := _ground_gap() if sprint.active or sprint.lower > 0.0 else 0.0
	sprint.settle(delta, _model_animation._local_velocity, gap, sprint.MAX_GAP * global_basis.y.length())
	visuals.position = _ledge.vault_offset + Vector3.DOWN * (sprint.lower / global_basis.y.length())
	if movement_input.uses_device_input:
		var drop: float = _ladder.camera_drop() if is_on_ladder else _ledge.camera_drop
		_camera_controller.follow_vault_height(drop - SPRINT_CAMERA_FOLLOW * sprint.ground_drop / global_basis.y.length())


func _update_model_animation(h_speed: float, delta: float, guarding: bool) -> void:
	var frame := ModelAnimation.Frame.new()
	frame.vertical_speed = velocity.y
	frame.speed_base = speed_base
	# Los clips de carrera se grabaron a la velocidad base: más rápido, más cadencia.
	frame.speed_run = speed_run
	frame.crouch_speed = crouch_speed
	frame.prone_speed = prone_speed
	frame.dive_duration = dive_duration
	frame.slide_duration = slide_duration
	frame.roll_duration = _ground.roll_duration
	frame.air_flip_duration = air_flip_duration
	frame.air_flip_min_time = air_flip_min_time
	frame.hard_landing_duration = hard_landing_duration
	frame.dash_duration = dash_duration
	frame.dodge_duration = dodge_duration
	frame.locomotion_blend_time = locomotion_blend_time
	frame.stride_response = stride_response
	frame.sprinting = _sprint_stride_visible(h_speed)
	frame.sprint_speed = h_speed / global_basis.y.length()
	if bhop_window_active:
		frame.sprint_window = maxf(0.0, bhop_window_good - time_since_landed)
	if frame.sprinting and not is_on_floor():
		frame.sprint_landing = _time_until_landing(0.5, true)
	frame.guard_steps = guarding
	frame.is_crouching = is_crouching
	frame.is_prone = is_prone
	frame.is_sliding = is_sliding
	frame.is_rolling = is_rolling
	frame._roll_clip = _ground.roll_clip
	frame.is_air_flipping = is_air_flipping
	frame._air_flip_clip = _air.flip_clip
	frame._is_running_step_jump = _air.running_step
	frame._running_step_clip = _air.step_clip
	frame._running_step_duration = _air.step_duration
	frame.is_diving = is_diving
	frame._dive_elapsed = _dive._dive_elapsed
	frame._dive_lie_active = _dive._dive_lie_active
	frame._dive_flight_clip = _dive._dive_flight_clip
	frame._dive_lying_clip = _dive._dive_lying_clip
	frame.is_dashing = is_dashing and not _dash.stepping
	frame._dodge_action = _dash.action
	frame.is_dodging = is_dodging
	frame.jump_charge = jump_charge
	frame.max_jump_charge = max_jump_charge
	frame.is_charging = _charge_pose_visible()
	frame.is_ledge_hanging = is_ledge_hanging
	frame.ladder_time = _ladder.time if is_on_ladder else -1.0
	frame.ladder_sliding = _ladder.sliding
	frame._ledge_reach_remaining = _ledge._ledge_reach_remaining
	frame.ledge_grabbing = _ledge.grab_remaining > 0.0
	frame.shimmy_rate = _ledge.shimmy_rate
	frame.shimmy_phase = _ledge.shimmy_phase
	frame.is_ledge_climbing = is_ledge_climbing
	frame.vault_clip = _ledge.vault_clip
	frame.balancing = _beam.active
	frame.beam_pace = _beam.pace
	frame._ledge_climb_duration = _ledge._ledge_climb_duration
	frame.wall_run_side = _wall_run.side
	if is_wall_running:
		frame.wall_run_phase = _wall_run.phase(wall_run_step_time, delta)
		frame.wall_run_step_time = wall_run_step_time
	frame._wall_jump_animation_remaining = _wall._wall_jump_animation_remaining
	frame._wall_jump_clip = _wall._wall_jump_clip
	frame.is_hard_landing = is_hard_landing
	frame.prone_transition_clip = _prone_transition_clip if _prone_transition_left > 0.0 else ""
	frame.prone_transition_duration = _prone_transition_duration
	if is_getting_up:
		frame.get_up_clip = _get_up_clip
		frame.get_up_progress = _get_up_progress()
	frame._jedi_bound_elapsed = _bhop._jedi_bound_elapsed
	frame._jedi_bound_air_duration = _bhop._jedi_bound_air_duration
	frame.grounded = (is_on_floor() or is_stumbling) and not is_on_ladder
	if motion_matching_enabled and frame.grounded and not (guarding or _defending() or _melee.strike.is_busy()
			or _push.active or is_stumbling or _melee.stagger_left > 0.0 or _melee.readiness > 0.0 or is_knocked_down or is_getting_up):
		frame.motion_settings = _locomotion_settings()
		frame.motion_direction = Vector2.ZERO if inventory_open else movement_input.get_move_vector().normalized()
		frame.motion_speed = _motion_speed
	frame.slope_multiplier = _slope_speed_multiplier()
	frame.direction_factor = h_speed / maxf(_gait_speed(), 0.001) if h_speed > 0.001 else 1.0
	frame.crouch_run = _is_crouch_run_input_active()
	frame.anticipates_landing = _anticipates_hard_landing(minf(_landing.roll_time_left, 0.1))
	frame.landing_time = _time_until_landing(air_flip_duration, true) if is_air_flipping else INF
	_model_animation.update(frame, h_speed, delta)

func _bhop_settings() -> BunnyHop.Settings:
	var settings := BunnyHop.Settings.new()
	settings.speed_base = speed_base
	settings.speed_run = sprint_speed()
	settings.jump_base_force = jump_base_force
	settings.bhop_window_perfect = bhop_window_perfect
	settings.bhop_window_good = bhop_window_good
	settings.bhop_momentum_decay = bhop_momentum_decay
	settings.bhop_speed_increment = bhop_speed_increment
	settings.bhop_max_speed = bhop_max_speed
	settings.bhop_perfect_timing_multiplier = bhop_perfect_timing_multiplier
	settings.bhop_forward_threshold_full = bhop_forward_threshold_full
	settings.bhop_forward_threshold_partial = bhop_forward_threshold_partial
	settings.bhop_partial_boost_factor = bhop_partial_boost_factor
	settings.bhop_min_chain_for_boost = bhop_min_chain_for_boost
	settings.bhop_backward_threshold = bhop_backward_threshold
	settings.bhop_penalty_decay_multiplier = bhop_penalty_decay_multiplier
	settings.bhop_partial_target_factor = bhop_partial_target_factor
	settings.bhop_partial_decay_multiplier = bhop_partial_decay_multiplier
	return settings

func _dive_settings() -> DiveAction.Settings:
	var settings := DiveAction.Settings.new()
	settings.dive_speed = dive_speed
	settings.dive_upward_force = dive_upward_force
	settings.dive_duration = dive_duration
	settings.dive_cooldown_max = dive_cooldown_max
	settings.dive_air_upward_force = dive_air_upward_force
	settings.dive_side_angle = dive_side_angle
	settings.dive_back_angle = dive_back_angle
	settings.dive_pose_hysteresis = dive_pose_hysteresis
	settings.speed_base = speed_base
	settings.bhop_max_speed = bhop_max_speed
	return settings

func _on_ledge_climb_finished() -> void:
	was_in_air = false
	apply_floor_snap()
	if is_on_floor():
		_wall_run.landed()
		_wall._last_wall_jump_normal = Vector3.ZERO

func _locomotion_settings() -> Locomotion.Settings:
	var settings := Locomotion.Settings.new()
	settings.speed_base = speed_base
	var traction := stats.traction_multiplier()
	settings.ground_acceleration = ground_acceleration * traction
	settings.sprint_acceleration = sprint_acceleration * traction
	settings.ground_turn_acceleration = ground_turn_acceleration * traction
	settings.speed_decay_rate = speed_decay_rate
	settings.ground_deceleration_multiplier = ground_deceleration_multiplier
	settings.air_control = air_control
	settings.air_control_lerp_multiplier = air_control_lerp_multiplier
	return settings
