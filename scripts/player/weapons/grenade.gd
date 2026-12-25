extends "res://scripts/player/weapons/rocket.gd"
## Granada: vuela en arco, rebota en lo que toca y estalla al acabarse la mecha.

const FUSE := 2.0
const BOUNCE := 0.42
const DATA := {"damage": 90.0, "impulse": 8.0, "radius": 4.5}
## Velocidad con la que se calcula el arco (m/s) y distancia máxima del tiro (m).
const PACE := 14.0
const REACH := 25.0

var _fuse := FUSE


## Sale de `from` para caer sobre `target`.
func toss(shooter: CharacterBody3D, from: Vector3, target: Vector3, mask: int, landed: Callable) -> void:
	_shooter = shooter
	_gun = DATA
	_mask = mask
	_landed = landed
	top_level = true
	global_position = from
	var flat := (target - from).limit_length(REACH)
	var time := clampf(flat.length() / PACE, 0.35, 1.6)
	_velocity = flat / time - shooter.get_gravity() * 0.5 * time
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
	var normal: Vector3 = hit.normal
	global_position = hit.position + normal * 0.09
	_velocity = _velocity.bounce(normal) * BOUNCE
