extends "res://scripts/bots/bot_arena.gd"
## Arena de armas: todos contra todos a tiros. Cada uno parte solo con la pistola;
## las armas, los blindajes y la salud están en el suelo. Gana el primero que llega
## al tope de bajas.

const Pickup = preload("res://scripts/shooter/shooter_pickup.gd")
const ShooterBrain = preload("res://scripts/shooter/shooter_brain.gd")
const ShooterCatalog = preload("res://scripts/shooter/shooter_catalog.gd")
const Guns = preload("res://scripts/player/weapons/gun_catalog.gd")
const VITALITY := 100.0
## Para que cargar con varias armas no frene.
const CARRY := 80.0
## Segundos que dura en el suelo el arma de un caído.
const DROP_TIME := 15.0
## Segundos entre que alguien gana y empieza la siguiente partida.
const RESTART_TIME := 8.0
const PLATE_BONE := "mixamorig_Spine2"

## El jugador recogió algo.
signal picked_up(text: String, color: Color)

@export_range(1, 99) var frag_limit := 20

var winner: CharacterBody3D
var restart_left := 0.0
## Luchador -> arma que llevaba antes de caer.
var _held := {}
## Luchador -> blindaje visible sobre el torso.
var _plates := {}


func _enter_tree() -> void:
	_prepare_bot($Player)


func _ready() -> void:
	super()
	$Instructions/Controls.text = "ARENA DE ARMAS  ·  primero a %d bajas\n1 pistola · 2 rifle · 5 escopeta · 6 subfusil · 7 lanzacohetes · 8 riel · rueda abajo cambia\nRueda arriba elige granada (F lanza) o escudo (clic derecho bloquea, F golpea)\nClic dispara · clic derecho apunta · R recarga la pistola · Esc pausa" % frag_limit
	for body in fighters:
		_reset_loadout(body)


func _bot_vitality() -> float:
	return VITALITY


func _prepare_bot(bot: CharacterBody3D) -> void:
	bot.starting_items = {&"pistol": 1}
	bot.carry_capacity = CARRY


func _make_brain() -> Brain:
	return ShooterBrain.new()


func _look(index: int, _data: Dictionary) -> Dictionary:
	return Catalog.COLORS[index % Catalog.COLORS.size()]


func _add_fighter(body: CharacterBody3D) -> void:
	body._weapons.pooled = true
	super(body)
	# Peto: una placa al pecho y otra a la espalda, con el mismo material.
	var plate := Node3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.24, 0.22, 0.045)
	mesh.material = StandardMaterial3D.new()
	for depth in [-0.11, 0.13]:
		var side := MeshInstance3D.new()
		side.mesh = mesh
		side.position.z = depth
		plate.add_child(side)
	plate.visible = false
	add_child(plate)
	_plates[body] = plate


## Solo la pistola, cargada y en la mano.
func _reset_loadout(body: CharacterBody3D) -> void:
	for id in Guns.GUNS:
		if id != &"pistol":
			body.inventory.remove(id)
			body._weapons.ammo[id] = 0
	body.inventory.add(&"pistol")
	body.inventory.remove(&"grenade", body.inventory.count(&"grenade"))
	body.inventory.remove(&"shield")
	body._weapons.ammo[&"pistol"] = body._weapons.magazine(&"pistol")
	body.armor = 0.0
	body.armor_absorb = 0.0
	body.equip(&"pistol")


func _physics_process(delta: float) -> void:
	super(delta)
	if winner:
		restart_left -= delta
		if restart_left <= 0.0:
			restart()
	var pickups := get_tree().get_nodes_in_group(Pickup.GROUP)
	for body in fighters:
		_show_plate(body)
		if not body.vitality.is_conscious() or body.is_knocked_down:
			continue
		_held[body] = body.chosen_weapon()
		for pickup: Pickup in pickups:
			if pickup.in_reach(body) and pickup.give(body) and body == player:
				picked_up.emit(pickup.data.name, pickup.data.color)


func _show_plate(body: CharacterBody3D) -> void:
	var plate: Node3D = _plates[body]
	plate.visible = body.armor > 0.0
	if not plate.visible:
		return
	var rig: Skeleton3D = body.get_node("visuals/mixamo_base/Armature/Skeleton3D")
	var pose := rig.global_transform * rig.get_bone_global_pose(rig.find_bone(PLATE_BONE))
	var basis := pose.basis.orthonormalized()
	# El hueso queda al fondo del pecho: el peto va un poco más arriba.
	plate.global_transform = Transform3D(basis, pose.origin + basis.y * 0.05)
	var color := Color("8fbf6a")
	if body.armor_absorb >= 1.0:
		color = Color("7a8cff")
	elif body.armor_absorb > 0.6:
		color = Color("d8a84a")
	var material := ((plate.get_child(0) as MeshInstance3D).mesh as BoxMesh).material as StandardMaterial3D
	material.albedo_color = color
	material.emission_enabled = body.armor_absorb >= 1.0
	material.emission = color


func _on_state_changed(state: int, body: CharacterBody3D) -> void:
	var falls_now: bool = state != body.vitality.State.CONSCIOUS and not _waiting.has(body)
	super(state, body)
	if falls_now:
		_drop_weapon.call_deferred(body)


## El arma que llevaba queda en el suelo un rato, con la munición que le sobraba.
func _drop_weapon(body: CharacterBody3D) -> void:
	var id: StringName = _held.get(body, &"unarmed")
	if not ShooterCatalog.ITEMS.has(id) or not body.inventory.has(id) or body._weapons.ammo[id] <= 0:
		return
	var query := PhysicsRayQueryParameters3D.create(body.global_position + Vector3.UP, body.global_position + Vector3.DOWN * 20.0, WORLD, _bodies)
	var floor_hit := get_world_3d().direct_space_state.intersect_ray(query)
	if floor_hit.is_empty():
		return
	var pickup := Pickup.new()
	pickup.item = String(id)
	pickup.dropped_ammo = body._weapons.ammo[id]
	pickup.position = to_local(floor_hit.position)
	add_child(pickup)
	pickup.expires = DROP_TIME
	body.inventory.remove(id)


## Los cohetes también hieren a quien los dispara: se anota para restarle la baja.
func _note_hit(target: Node3D, by: CharacterBody3D) -> void:
	if target == by:
		_last_hits[target] = [by, _clock]
	else:
		super(target, by)


func _credit(body: CharacterBody3D) -> void:
	if winner:
		return
	if attacker_of(body, CREDIT_TIME) == body:
		knockouts[body] -= 1
		_last_hits.erase(body)
		score_changed.emit()
		return
	super(body)
	for other in fighters:
		if knockouts[other] >= frag_limit:
			winner = other
			restart_left = RESTART_TIME
			score_changed.emit()
			return


func _revive(body: CharacterBody3D) -> void:
	# Antes de reaparecer: respawn vuelve a sacar el arma que todavía tenga.
	for id in Guns.GUNS:
		if id != &"pistol":
			body.inventory.remove(id)
	super(body)
	_reset_loadout(body)


## Marcador a cero y todos de vuelta.
func restart() -> void:
	winner = null
	for body in fighters:
		_revive(body)
		knockouts[body] = 0
		falls[body] = 0
	for pickup: Pickup in get_tree().get_nodes_in_group(Pickup.GROUP):
		if pickup.dropped_ammo >= 0:
			pickup.queue_free()
		else:
			pickup.restore()
	score_changed.emit()
