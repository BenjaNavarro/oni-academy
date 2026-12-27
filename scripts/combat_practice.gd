extends Node3D
## Rival opcional del mapa de prueba. Usa la misma entrada y reglas del jugador.

const Abilities = preload("res://scripts/player/abilities/ability_catalog.gd")
const Character = preload("res://scenes/player.tscn")
const Catalog = preload("res://scripts/player/melee/melee_catalog.gd")
const AbilityController = preload("res://scripts/player/abilities/ability_controller.gd")
const Guns = preload("res://scripts/player/weapons/gun_catalog.gd")
const TRAJECTORIES := {
	Catalog.Cut.STRAIGHT: "Recto", Catalog.Cut.THRUST: "Estocada",
	Catalog.Cut.UP: "Ascendente", Catalog.Cut.DOWN: "Descendente",
	Catalog.Cut.LEFT: "Hacia la izquierda", Catalog.Cut.RIGHT: "Hacia la derecha",
	Catalog.Cut.UP_LEFT: "Arriba a la izquierda", Catalog.Cut.UP_RIGHT: "Arriba a la derecha",
	Catalog.Cut.DOWN_LEFT: "Abajo a la izquierda", Catalog.Cut.DOWN_RIGHT: "Abajo a la derecha",
}
enum Mode { OFF, TARGET, GUARD, DUEL }
const TITLES := ["", "Práctica libre", "Guardia alta", "Duelo"]

class PartnerInput extends MovementInput:
	var move := Vector2.ZERO
	var guarding := false
	var _held_attack: StringName

	func get_move_vector() -> Vector2:
		return move

	func defend(value: bool) -> void:
		if value != guarding:
			guarding = value
			emit_action(&"block-aim", value)

	func attack(action: StringName, direction: Vector2) -> void:
		move = direction
		_held_attack = action
		emit_action(action, true)
		move = Vector2.ZERO

	func release_attack() -> void:
		if _held_attack != &"":
			emit_action(_held_attack, false)
			_held_attack = &""


## El rival se cubre tras golpear hasta que falta este tiempo para su siguiente ataque.
const GUARD_UNTIL := 0.45
## Dónde intenta ponerse el tirador (m delante), y cada cuánto dispara (s).
const SHOOTER_DISTANCES := [9.0, 7.0, 5.0]
const SHOT_INTERVAL := 1.2

## Nivel inicial de todos los poderes del jugador en el mapa de movimiento.
@export_range(0, Abilities.MAX_RANK) var ability_rank := Abilities.MAX_RANK

@onready var _player = $"../Player"
var mode := Mode.OFF
var partner
var _input_source: PartnerInput
var _advance := false
## Y: el rival lleva escudo.
var rival_shield := false
var _timer := 0.0
var _trajectory := ""
var _feedback := Label.new()
var _feedback_left := 0.0
var _deflect := ""
## Ataques del rival contra una guardia alta, para mezclar los que se pueden desviar.
var _against_guard := 0
## B: un tirador a distancia para probar el Superreflejo.
var shooter
var _shooter_input: PartnerInput
var _toggle_shooter := false
var _shot_left := 0.0
var _shooter_hint := Label.new()


func _ready() -> void:
	for id: StringName in Abilities.RANKS:
		_player.abilities.set_rank(id, ability_rank)

	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(_feedback)
	_feedback.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_feedback.offset_top = 30
	_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feedback.add_theme_font_size_override("font_size", 18)
	_feedback.add_theme_constant_override("outline_size", 6)
	layer.add_child(_shooter_hint)
	_shooter_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_shooter_hint.offset_top = 56
	_shooter_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_shooter_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shooter_hint.add_theme_font_size_override("font_size", 18)
	_shooter_hint.add_theme_constant_override("outline_size", 6)
	_player._melee.strike_started.connect(_show_direction)
	_player._melee.feinted.connect(_show_feint)
	_player._melee.hit_landed.connect(_report)
	_player._melee.deflected.connect(_show_deflect)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and not _player.inventory_open:
		if event.physical_keycode == KEY_T or event.keycode == KEY_T:
			_advance = true
		elif event.physical_keycode == KEY_B or event.keycode == KEY_B:
			_toggle_shooter = true
		elif mode != Mode.OFF and (event.physical_keycode == KEY_Y or event.keycode == KEY_Y):
			set_rival_shield(not rival_shield)
		elif event.physical_keycode == KEY_U or event.keycode == KEY_U:
			set_fluid(not _player.fluid_combat)


## U: compara el combate enlazado con las reglas anteriores, para los dos.
func set_fluid(value: bool) -> void:
	_player.fluid_combat = value
	if partner:
		partner.fluid_combat = value
	_feedback.text = "Combate enlazado" if value else "Combate anterior"
	_feedback_left = 1.6
	if mode == Mode.OFF:
		get_tree().create_timer(1.6).timeout.connect(_clear_hint)


func set_rival_shield(value: bool) -> void:
	rival_shield = value
	if partner:
		_equip_rival()
	_feedback.text = "%s    ·    Rival %s escudo" % [TITLES[mode], "con" if value else "sin"]
	_feedback_left = 1.2


func _equip_rival() -> void:
	if rival_shield:
		partner.inventory.add(&"shield", 1)
		if not partner.has_shield():
			partner.toggle_shield()
	elif partner.has_shield():
		partner.inventory.remove(&"shield", 1)


func _physics_process(delta: float) -> void:
	if _advance:
		_advance = false
		_next_mode()
	if _toggle_shooter:
		_toggle_shooter = false
		_switch_shooter()
	if shooter:
		_update_shooter(delta)
	if mode == Mode.OFF:
		return
	_feedback_left -= delta
	if _feedback_left <= 0.0:
		_feedback.text = TITLES[mode] + "    ·    T  " + ["", "Guardia", "Duelo", "Salir"][mode] \
			+ "    ·    Y  " + ("Quitar escudo" if rival_shield else "Rival con escudo") \
			+ "    ·    U  " + ("Combate anterior" if _player.fluid_combat else "Combate enlazado")
	_input_source.move = Vector2.ZERO
	if not partner._melee.strike.is_busy():
		_input_source.release_attack()
	if not partner.vitality.is_conscious():
		_feedback.text = "Fin del asalto    ·    T  Retirar rival"
		return
	if partner.is_knocked_down or partner.is_getting_up or partner.is_exposed or partner.is_in_takedown:
		_input_source.defend(false)
		return
	var toward: Vector3 = _player.global_position - partner.global_position
	toward.y = 0.0
	var distance := toward.length()
	if distance > 0.01 and not partner._melee.is_busy:
		partner.rotation.y = rotate_toward(partner.rotation.y, atan2(-toward.x, -toward.z), delta * minf(4.2, partner.turn_limit()))
	if mode != Mode.DUEL:
		_input_source.defend(mode == Mode.GUARD)
		return
	if distance > 6.0 or _player.inventory_open or not _player.vitality.is_conscious() \
			or _player.is_knocked_down or _player.is_getting_up:
		_input_source.defend(false)
		_timer = 0.9
		return
	_timer -= delta
	var fluid: bool = _player.fluid_combat
	_input_source.defend(_timer > (GUARD_UNTIL if fluid else 0.85) and not partner._melee.is_busy)
	if partner._melee.is_busy:
		return
	if distance > 1.49 or (distance > 1.27 and _timer > 0.0):
		_input_source.move = Vector2.UP
	elif _timer <= 0.0:
		var lateral: float = toward.dot(partner.global_basis.x.normalized())
		var high_guard: bool = _player._melee.guard.active and not _player._melee.guard.low
		if high_guard and fluid and _player.click_deflect:
			# Siempre por abajo no dejaría probar el desvío con clic: uno de cada tres.
			_against_guard += 1
			high_guard = _against_guard % 3 == 0
		var kick := distance > 1.27 or high_guard
		# Con escudo, de cerca intenta abrir la guardia empujando.
		if partner.has_shield() and _player._melee.guard.active and distance <= 1.27:
			_input_source.attack(&"function", Vector2.ZERO)
			_timer = 0.95 if fluid else 1.6
			return
		var direction := Vector2.ZERO
		if absf(lateral) > 0.25:
			direction.x = signf(lateral)
		if high_guard:
			direction.y = -1.0
		_input_source.attack(&"kick" if kick else &"attack", direction)
		if fluid:
			_timer = 1.0 if kick else 0.8
		else:
			_timer = 1.85 if kick else 1.45


func _next_mode() -> void:
	if mode == Mode.DUEL or (partner and not partner.vitality.is_conscious()):
		partner.queue_free()
		partner = null
		mode = Mode.OFF
		_feedback.text = ""
		return
	if mode == Mode.OFF and not _spawn():
		_feedback.text = "Busca suelo libre frente a ti y pulsa T"
		get_tree().create_timer(2.0).timeout.connect(_clear_hint)
		return
	mode = (mode + 1) as Mode
	_timer = 1.2
	_trajectory = ""
	_feedback_left = 0.0


func _clear_hint() -> void:
	if mode == Mode.OFF:
		_feedback.text = ""


func _spawn() -> bool:
	var at: Variant = _free_floor(1.22)
	if at == null:
		return false
	_input_source = PartnerInput.new()
	partner = _make_rival("Rival", at, _input_source, {})
	partner.fluid_combat = _player.fluid_combat
	_equip_rival()
	return true


## Suelo libre a `distance` m delante del jugador, a la vista, o null.
func _free_floor(distance: float) -> Variant:
	if not _player.is_on_floor() or _player.is_knocked_down or _player.is_getting_up:
		return null
	var space := get_world_3d().direct_space_state
	var chest: Vector3 = _player.global_position + Vector3.UP
	var ahead: Vector3 = chest - _player.global_basis.z.normalized() * distance
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, ahead, 1, [_player.get_rid()])).is_empty():
		return null
	var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(ahead, ahead + Vector3.DOWN * 1.3, 1))
	if floor_hit.is_empty() or floor_hit.normal.y < 0.92:
		return null
	var space_check := PhysicsShapeQueryParameters3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.51
	shape.height = 2.0
	space_check.shape = shape
	space_check.transform.origin = floor_hit.position + Vector3.UP * 1.03
	space_check.collision_mask = 1
	if not space.intersect_shape(space_check, 1).is_empty():
		return null
	return floor_hit.position


func _make_rival(rival_name: String, at: Vector3, input: PartnerInput, items: Dictionary) -> CharacterBody3D:
	var rival := Character.instantiate()
	rival.name = rival_name
	rival.scale = Vector3.ONE
	rival.position = to_local(at) + Vector3.UP * 0.01
	rival.rotation.y = _player.rotation.y + PI
	rival.starting_items = items
	rival.get_node("camera_mount/CameraArm/Camera3D").current = false
	rival.add_child(input)
	rival.movement_input = input
	add_child(rival)
	rival.set_process_input(false)
	rival.get_node("BhopDebugger").set_process_input(false)
	_player.player_camera.make_current()
	return rival


func _switch_shooter() -> void:
	if shooter:
		shooter.queue_free()
		shooter = null
		_shooter_hint.text = ""
		return
	for distance: float in SHOOTER_DISTANCES:
		var at: Variant = _free_floor(distance)
		if at == null:
			continue
		_shooter_input = PartnerInput.new()
		shooter = _make_rival("Shooter", at, _shooter_input, {&"pistol": 1})
		shooter.equip(&"pistol")
		_shot_left = SHOT_INTERVAL
		_shooter_hint.text = "Tirador    ·    mantén el clic derecho para desviar (puños o espada)    ·    B  Retirar"
		return
	_shooter_hint.text = "Busca un sitio despejado delante y pulsa B"
	get_tree().create_timer(2.0).timeout.connect(func() -> void:
		if not shooter:
			_shooter_hint.text = "")


func _update_shooter(delta: float) -> void:
	# Práctica: las balas duelen, pero no matan a ninguno.
	for body: CharacterBody3D in [shooter, _player]:
		var health: RefCounted = body.vitality
		if health.wounds > (0.0 if body == shooter else health.max_vitality * 0.5):
			health.treat(health.wounds)
	var toward: Vector3 = _player.global_position - shooter.global_position
	toward.y = 0.0
	if shooter.is_knocked_down or shooter.is_getting_up or shooter.is_exposed or not shooter.vitality.is_conscious():
		_shooter_input.defend(false)
		_shot_left = SHOT_INTERVAL
		return
	if toward.length() > 0.01:
		shooter.rotation.y = rotate_toward(shooter.rotation.y, atan2(-toward.x, -toward.z), delta * 4.2)
	# Con la pistola, el mismo botón de la guardia la encara.
	_shooter_input.defend(true)
	var weapons = shooter._weapons
	_shot_left -= delta
	if _shot_left > 0.0 or weapons.equipped != &"pistol" or weapons.pose.aim < 0.8 \
			or _player.inventory_open or not _player.vitality.is_conscious():
		return
	_shot_left = SHOT_INTERVAL
	var muzzle: Vector3 = shooter.to_global(weapons.pose.firearm_grip() * weapons.pose.model.muzzle)
	weapons.fire_line(muzzle, AbilityController.chest_of(shooter), AbilityController.chest_of(_player), Guns.GUNS[&"pistol"])


func _show_direction(kind: int, cut: int) -> void:
	if mode == Mode.OFF:
		return
	_trajectory = TRAJECTORIES[cut]
	if kind == Catalog.Kind.SHOVE:
		_trajectory = "Empujón"
	if kind == Catalog.Kind.BASH:
		_trajectory = "Carga con escudo" if cut == Catalog.Cut.THRUST else "Golpe de escudo"
	if kind == Catalog.Kind.KICK and cut == Catalog.Cut.DOWN:
		_trajectory = "Barrido" if _player._melee.strike.tech.crouched else "Patada baja"
	_feedback.text = "%s    ·    %s" % [TITLES[mode], _trajectory]
	_feedback_left = 0.8


func _show_feint() -> void:
	if mode != Mode.OFF:
		_feedback.text = "%s    ·    %s    ·    Amague" % [TITLES[mode], _trajectory]
		_feedback_left = 0.8


func _show_deflect(clicked: bool) -> void:
	if mode == Mode.OFF:
		return
	_deflect = "Desvío" if clicked else "Parry"
	_feedback.text = "%s    ·    %s" % [TITLES[mode], _deflect]
	_feedback_left = 0.8


func _report(target: Node3D, result: int) -> void:
	if target != partner:
		return
	var outcome := ["Impacto", "Bloqueo", "Desvío"][result] as String
	if outcome == "Bloqueo" and partner.has_shield():
		outcome = "Bloqueo con escudo"
	if partner._melee.is_shoved:
		outcome += " arrollado"
	if partner.is_knocked_down:
		outcome = "Derribo"
	if _player._melee.strike.riposte and _deflect != "":
		outcome = "%s    ·    Réplica: %s" % [_deflect, outcome.to_lower()]
		_deflect = ""
	_feedback.text = "%s    ·    %s    ·    %s" % [TITLES[mode], _trajectory, outcome]
	_feedback_left = 0.8
