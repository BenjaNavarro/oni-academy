extends CanvasLayer

@onready var player_ref: Node = get_parent()

@onready var timing_bar: ProgressBar = $PanelContainer/MarginContainer/VBoxContainer/TimingBar
@onready var timing_label: Label = $PanelContainer/MarginContainer/VBoxContainer/TimingLabel
@onready var speed_label: Label = $PanelContainer/MarginContainer/VBoxContainer/HBoxContainer/SpeedLabel
@onready var stamina_label: Label = $PanelContainer/MarginContainer/VBoxContainer/StaminaLabel
@onready var stamina_bar: ProgressBar = $PanelContainer/MarginContainer/VBoxContainer/StaminaBar
@onready var state_air: Label = $PanelContainer/MarginContainer/VBoxContainer/HBoxContainer2/StateAir
@onready var state_ground: Label = $PanelContainer/MarginContainer/VBoxContainer/HBoxContainer2/StateGround
@onready var state_window: Label = $PanelContainer/MarginContainer/VBoxContainer/HBoxContainer2/StateWindow
@onready var state_bhop: Label = $PanelContainer/MarginContainer/VBoxContainer/HBoxContainer2/StateBhop
@onready var result_label: Label = $PanelContainer/MarginContainer/VBoxContainer/ResultLabel
@onready var real_speed_label: Label = $PanelContainer/MarginContainer/VBoxContainer/RealSpeedLabel

var concentration_label: Label
var concentration_bar: ProgressBar
var posture_label: Label
var posture_bar: ProgressBar
var balance_label: Label
var balance_bar: ProgressBar
var vitality_label: Label
var vitality_bar: ProgressBar

## Filas de concentración, postura, equilibrio y vitalidad, creadas en código para no tocar la escena.
func _add_resource_row(after: Node) -> Array:
	var box := after.get_parent()
	var label := Label.new()
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(240, 18)
	bar.show_percentage = false
	box.add_child(label)
	box.add_child(bar)
	box.move_child(label, after.get_index() + 1)
	box.move_child(bar, label.get_index() + 1)
	return [label, bar]

func _update_resources() -> void:
	concentration_bar.max_value = maxf(player_ref.max_concentration, 1.0)
	concentration_bar.value = player_ref.concentration
	concentration_label.text = "Concentración: %.0f / %.0f" % [player_ref.concentration, player_ref.max_concentration]
	var posture = player_ref.posture
	posture_bar.max_value = maxf(posture.max_posture, 1.0)
	posture_bar.value = posture.current
	posture_label.text = "Postura: %.0f / %.0f%s" % [posture.current, posture.max_posture, "  EXPUESTO" if posture.is_broken else ""]
	var balance = player_ref.balance
	balance_bar.max_value = balance.max_posture
	balance_bar.value = balance.current
	balance_label.text = "Equilibrio: %.0f / %.0f" % [balance.current, balance.max_posture]
	var vitality = player_ref.vitality
	vitality_bar.max_value = maxf(vitality.max_vitality, 1.0)
	vitality_bar.value = vitality.available()
	var status := ""
	if vitality.is_dead():
		status = "  MUERTO"
	elif not vitality.is_conscious():
		status = "  INCONSCIENTE"
	vitality_label.text = "Vitalidad: %.0f / %.0f (trauma %.0f, heridas %.0f)%s" % [vitality.available(), vitality.max_vitality, vitality.trauma, vitality.wounds, status]

func _ready():
	if not player_ref:
		push_error("BhopDebugger: No se encontró el player!")
		return
	var concentration_row := _add_resource_row(stamina_bar)
	concentration_label = concentration_row[0]
	concentration_bar = concentration_row[1]
	var posture_row := _add_resource_row(concentration_bar)
	posture_label = posture_row[0]
	posture_bar = posture_row[1]
	var balance_row := _add_resource_row(posture_bar)
	balance_label = balance_row[0]
	balance_bar = balance_row[1]
	var vitality_row := _add_resource_row(balance_bar)
	vitality_label = vitality_row[0]
	vitality_bar = vitality_row[1]

	timing_bar.min_value = 0
	timing_bar.max_value = 100
	timing_bar.value = 0

	stamina_bar.min_value = 0
	stamina_bar.max_value = maxf(player_ref.max_stamina, 1.0)
	stamina_bar.value = player_ref.stamina
	stamina_label.text = "Stamina: %.0f / %.0f" % [player_ref.stamina, player_ref.max_stamina]
	_update_resources()

	visible = false
	print("BhopDebugger cargado. Presiona F3 para mostrar/ocultar.")

func _input(event):
	if event is InputEventKey and event.pressed and event.keycode == KEY_F3:
		visible = !visible

func _process(_delta):
	if not player_ref or not visible:
		return

	# ---------- TIMING BAR ----------
	var prelanding_time: float = INF
	if not player_ref.is_wall_running and not player_ref.is_dodging and not player_ref.is_on_floor() and player_ref.movement_input.is_held(&"sprint"):
		prelanding_time = player_ref._time_until_landing(player_ref.bhop_prelanding_window)
	var wall: Dictionary = player_ref.wall_run_debug() if player_ref.is_wall_running else {}
	if player_ref.is_wall_running:
		var timing: String = player_ref.get_wall_run_timing()
		timing_bar.value = 100.0 * wall.progress
		timing_label.text = "ESPERA"
		timing_bar.modulate = Color(0.3, 0.67, 0.97)
		if player_ref.stamina < player_ref.action_cost(player_ref.wall_run_step_cost, &"wall_run"):
			timing_label.text = "ESTAMINA INSUFICIENTE"
			timing_bar.modulate = Color(1, 0.4, 0.3)
		elif wall.queued:
			timing_label.text = "PASO EN COLA"
		elif timing != "miss":
			timing_label.text = "ESPACIO · PERFECTO" if timing == "perfect" else "ESPACIO · BUENO"
			timing_bar.modulate = Color(0, 0.83, 0.67) if timing == "perfect" else Color(1, 0.8, 0)
		timing_label.modulate = timing_bar.modulate
	elif player_ref.is_dodging:
		var can_chain: bool = player_ref.dash_timer <= player_ref.dodge_buffer
		timing_bar.value = 100.0 * (1.0 - player_ref.dash_timer / player_ref.dodge_duration)
		timing_bar.modulate = Color(0, 0.83, 0.67) if can_chain else Color(0.3, 0.67, 0.97)
		timing_label.text = "ESPACIO + A, D O S" if can_chain else "ESQUIVA"
		if player_ref.stamina < player_ref.action_cost(player_ref.next_dodge_cost(), &"dodge"):
			timing_label.text = "ESTAMINA INSUFICIENTE"
			timing_bar.modulate = Color(1, 0.4, 0.3)
		elif player_ref.has_queued_dodge():
			timing_label.text = "ESQUIVA EN COLA"
		timing_label.modulate = timing_bar.modulate
	elif player_ref._bhop_landing_queued:
		timing_bar.value = 100
		timing_bar.modulate = Color(0, 0.83, 0.67)
		timing_label.text = "NEXT BOUND QUEUED"
		timing_label.modulate = Color(0, 0.83, 0.67)
	elif prelanding_time <= player_ref.bhop_prelanding_window:
		timing_bar.value = (1.0 - prelanding_time / player_ref.bhop_prelanding_window) * 100.0
		var perfect_prelanding: bool = prelanding_time <= player_ref.bhop_prelanding_window * 0.5
		timing_bar.modulate = Color(0, 0.83, 0.67) if perfect_prelanding else Color(1, 0.8, 0)
		timing_label.text = "LAND NOW" if perfect_prelanding else "LANDING SOON"
		timing_label.modulate = timing_bar.modulate
	elif player_ref.bhop_window_active:
		var ratio = player_ref.time_since_landed / player_ref.bhop_window_good
		timing_bar.value = ratio * 100

		if player_ref.time_since_landed <= player_ref.bhop_window_perfect:
			timing_bar.modulate = Color(0, 0.83, 0.67)
			timing_label.text = "PERFECT WINDOW"
			timing_label.modulate = Color(0, 0.83, 0.67)
		else:
			timing_bar.modulate = Color(1, 0.8, 0)
			timing_label.text = "GOOD WINDOW"
			timing_label.modulate = Color(1, 0.8, 0)
	else:
		timing_bar.value = 0
		if not player_ref.is_on_floor():
			timing_bar.modulate = Color(0.3, 0.67, 0.97)
			timing_label.text = "IN AIR"
			timing_label.modulate = Color(0.3, 0.67, 0.97)
		else:
			timing_bar.modulate = Color(0.33, 0.33, 0.33)
			timing_label.text = "WAITING..."
			timing_label.modulate = Color(0.5, 0.5, 0.5)

	# ---------- STATS ----------
	speed_label.text = "Speed: +%.1f" % player_ref.bhop_speed_bonus
	stamina_bar.max_value = maxf(player_ref.max_stamina, 1.0)
	stamina_bar.value = player_ref.stamina
	stamina_label.text = "Stamina: %.0f / %.0f" % [player_ref.stamina, player_ref.max_stamina]
	_update_resources()

	# ---------- ESTADOS ----------
	state_air.modulate = Color(0.3, 0.67, 0.97) if not player_ref.is_on_floor() else Color(0.2, 0.2, 0.2)
	state_ground.modulate = Color(0, 0.83, 0.67) if player_ref.is_on_floor() else Color(0.2, 0.2, 0.2)
	state_window.modulate = Color(1, 0.8, 0) if player_ref.bhop_window_active else Color(0.2, 0.2, 0.2)

	var is_jedi = "is_jedi_sprinting" in player_ref and player_ref.is_jedi_sprinting
	if player_ref.is_wall_running:
		state_bhop.text = "MURO"
		state_bhop.modulate = Color(0, 0.83, 0.67)
		speed_label.text = "Speed: +%.1f" % wall.bonus
	elif is_jedi:
		state_bhop.text = "JEDI"
		state_bhop.modulate = Color(0.2, 0.85, 1.0)
	elif player_ref.bhop_speed_bonus > 0:
		state_bhop.text = "BHOP"
		state_bhop.modulate = Color(1, 0.3, 0.3)
	else:
		state_bhop.text = "BHOP"
		state_bhop.modulate = Color(0.2, 0.2, 0.2)

	# ---------- RESULTADO ----------
	real_speed_label.text = "Velocidad: %.1f u/s" % player_ref.get_horizontal_speed()
	# Color según velocidad
	var real_speed = player_ref.get_horizontal_speed()
	if is_jedi:
		real_speed_label.modulate = Color(0.2, 0.85, 1.0)
	elif real_speed > player_ref.sprint_speed():
		real_speed_label.modulate = Color(1, 0.3, 0.3)  # Rojo = más rápido que sprint
	elif real_speed > player_ref.speed_base:
		real_speed_label.modulate = Color(1, 0.8, 0)    # Amarillo = entre caminar y sprint
	else:
		real_speed_label.modulate = Color(0.5, 0.5, 0.5) # Gris = caminando

	if player_ref.is_wall_running:
		var grade: String = {"": "Inicio", "good": "Bueno", "perfect": "Perfecto"}[wall.last]
		result_label.text = "Paso %d · %s" % [wall.steps, grade]
		result_label.modulate = Color(0, 0.83, 0.67)
	elif player_ref.is_dodging:
		result_label.text = "Esquiva · %.1f u/s" % real_speed
		result_label.modulate = Color(0, 0.83, 0.67)
	elif is_jedi:
		var anim_scale = player_ref.anim_speed_scale if "anim_speed_scale" in player_ref else 1.0
		result_label.text = "JEDI SPRINT! Chain: %d | +%.1f (x%.2f anim)" % [player_ref.bhop_chain_count, player_ref.bhop_speed_bonus, anim_scale]
		result_label.modulate = Color(0.2, 0.85, 1.0)
	elif player_ref.bhop_chain_count > 0:
		result_label.text = "Chain: %d | Bonus: +%.1f" % [player_ref.bhop_chain_count, player_ref.bhop_speed_bonus]
		result_label.modulate = Color(0, 0.83, 0.67)
	else:
		result_label.text = "SHIFT + SPACE with timing..."
		result_label.modulate = Color(0.5, 0.5, 0.5)
