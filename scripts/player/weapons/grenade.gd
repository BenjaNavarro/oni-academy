extends "res://scripts/player/weapons/rocket.gd"
## Granada: vuela en arco, rebota en lo que toca y estalla al acabarse la mecha.

const FUSE := 2.0
const BOUNCE := 0.42
const DATA := {"damage": 90.0, "impulse": 8.0, "radius": 4.5}
## Velocidad con la que se calcula el arco (m/s) y distancia máxima del tiro (m).
const PACE := 14.0
const REACH := 25.0
## Rodando o tras rebotar va demasiado lenta para desviarla (m/s).
const DEFLECT_SPEED := 6.0

var _fuse := FUSE


## La de quien tiene esos atributos: con práctica llega más lejos y abarca más.
static func trained(stats: RefCounted) -> Dictionary:
	var data := DATA.duplicate()
	var reach: float = stats.grenade_reach_multiplier()
	data.radius *= stats.grenade_radius_multiplier()
	data.reach = REACH * reach
	data.pace = PACE * reach
	return data


## Sale de `from` para caer sobre `target`.
func toss(shooter: CharacterBody3D, from: Vector3, target: Vector3, mask: int, landed: Callable, data := DATA) -> void:
	_shooter = shooter
	_gun = data
	_mask = mask
	_landed = landed
	top_level = true
	global_position = from
	_velocity = _arc(target - from, shooter.get_gravity(), float(data.get("reach", REACH)), float(data.get("pace", PACE)))
	var body := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.09
	mesh.height = 0.18
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("3f5a34")
	material.emission_enabled = true
	material.emission = Color("ff5a2a")
	material.emission_energy_multiplier = 0.4
	mesh.material = material
	body.mesh = mesh
	add_child(body)


## Velocidad para recorrer `gap` en arco.
static func _arc(gap: Vector3, gravity: Vector3, reach := REACH, pace := PACE) -> Vector3:
	gap = gap.limit_length(reach)
	var time := _flight_time(gap.length(), pace)
	return gap / time - gravity * 0.5 * time


static func _flight_time(distance: float, pace := PACE) -> float:
	return clampf(distance / pace, 0.35, 1.6)


## Desviada, llega tan lejos como estaba quien la lanzó, y la mecha alcanza para el viaje.
func _turn(away: Vector3, source: CharacterBody3D) -> void:
	var distance := minf(global_position.distance_to(source.global_position), REACH) if source else REACH * 0.4
	_velocity = _arc(away * distance, Vector3.DOWN * 9.8)
	_fuse = maxf(_fuse, _flight_time(distance))


func _physics_process(delta: float) -> void:
	if _fuse <= 0.0:
		return
	_fuse -= delta
	if _fuse <= 0.0:
		_explode(global_position, null)
		return
	_velocity += Vector3.DOWN * 9.8 * delta
	var from := global_position
	var to := from + _velocity * delta
	var exclude: Array[RID] = []
	# Recién lanzada no rebota en quien la tira.
	if is_instance_valid(_shooter) and _fuse > FUSE - 0.3:
		exclude.append(_shooter.get_rid())
	var query := PhysicsRayQueryParameters3D.create(from, to, _mask, exclude)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		global_position = to
		return
	if _velocity.length() >= DEFLECT_SPEED and _deflected(hit.collider, hit.position):
		return
	# Las del lanzagranadas estallan al dar de lleno en alguien.
	if _gun.get("contact", false) and hit.collider is CharacterBody3D and hit.collider != _shooter:
		_fuse = 0.0
		_explode(hit.position - _velocity.normalized() * 0.08, hit.collider)
		return
	var normal: Vector3 = hit.normal
	global_position = hit.position + normal * 0.09
	_velocity = _velocity.bounce(normal) * BOUNCE
