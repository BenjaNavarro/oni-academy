extends "res://tools/test_player_actions.gd"
## Ejecutar con --headless --fixed-fps 60 --script tools/test_foot_ik.gd.
## Escalón bajo un pie y orilla con ambos pies fuera del borde.

var _ik
var _rig: Skeleton3D
var _feet := {}


func _sample() -> void:
	_feet["left"] = _joint_position(_rig, "LeftFoot")
	_feet["right"] = _joint_position(_rig, "RightFoot")
	_feet["hips"] = _joint_position(_rig, "Hips")


func _settle(p, frames: int) -> void:
	for frame in frames:
		p.movement_input.move = Vector2.ZERO
		await physics_frame
	await process_frame
	await process_frame


func _attach(p) -> void:
	_ik = p._foot_ik
	_rig = _ik.get_parent()
	_ik.modification_processed.connect(_sample)


func _flat_ankle_height() -> float:
	var world := fixture()
	var p = world.get_node("Player")
	_attach(p)
	await _settle(p, 60)
	var height: float = minf(_feet["left"].y, _feet["right"].y) - p.global_position.y
	print("FOOTIK flat ankle=", height, " left=", _feet["left"], " right=", _feet["right"], " hips=", _feet["hips"])
	check(absf(_feet["left"].y - _feet["right"].y) < 0.03, "en suelo plano los pies quedan a la misma altura")
	await dispose(world)
	return height


func _run() -> void:
	var ankle := await _flat_ankle_height()

	# Al salir de una pendiente, ambos pies vuelven a la horizontal. Seguir
	# interpolando durante varios segundos solía producir un eje casi nulo.
	var slope := fixture(Vector3(0, 0.54, 0))
	var ramp := box(slope, Vector3(0, 0.3, 0), Vector3(5, 0.2, 5))
	ramp.rotation.x = -0.18
	var standing = slope.get_node("Player")
	_attach(standing)
	await _settle(standing, 70)
	check(standing.is_on_floor() and _ik._normal[0].z < -0.17 and _ik._normal[1].z < -0.17, "ambos pies se adaptan a la pendiente")
	ramp.rotation.x = 0.0
	await _settle(standing, 5)
	for i in 2:
		var normal: Vector3 = _ik._normal[i]
		check(normal.is_normalized() and normal.z < 0.0 and normal.z > -0.17, "el pie %d vuelve gradualmente" % i)
	await _settle(standing, 360)
	for i in 2:
		check(_ik._normal[i] == Vector3.UP, "el pie %d deja de girar en suelo plano" % i)
	await dispose(slope)

	# Escalón de 0,2 m que empieza entre ambos pies (en reposo quedan en x ≈ -0,2 y -0,03).
	var world := fixture(Vector3(0, 0.25, 0))
	box(world, Vector3(0.39, 0.1, 0), Vector3(1.0, 0.2, 2.0))
	var p = world.get_node("Player")
	_attach(p)
	await _settle(p, 90)
	var low: Vector3 = _feet["left"] if _feet["left"].x < _feet["right"].x else _feet["right"]
	var high: Vector3 = _feet["right"] if _feet["left"].x < _feet["right"].x else _feet["left"]
	print("FOOTIK step body=", p.global_position, " low=", low, " high=", high, " supported=", _ik.supported)
	check(p.global_position.y > 0.15, "el cuerpo descansa sobre el escalón")
	check(absf(low.y - ankle) < 0.05, "el pie bajo llega al piso bajo (%.3f vs %.3f)" % [low.y, ankle])
	check(absf(high.y - (0.2 + ankle)) < 0.05, "el pie alto queda sobre el escalón (%.3f)" % high.y)
	await dispose(world)

	# Orilla: la plataforma termina en x = 0; el cuerpo queda en x = 0,4 con
	# ambos pies sobre el vacío. Debe caer.
	world = fixture(Vector3(0.4, 2.01, 0))
	box(world, Vector3(-2.0, 1.5, 0), Vector3(4.0, 1.0, 4.0))
	p = world.get_node("Player")
	_attach(p)
	await _settle(p, 120)
	print("FOOTIK edge body=", p.global_position, " on_floor=", p.is_on_floor())
	check(p.global_position.y < 0.5 and p.global_position.x > 0.4, "con ambos pies sobre el vacío cae de la orilla")
	await dispose(world)

	# Borde entre los pies (en reposo quedan en x ≈ -0,2 y -0,03): un pie cuelga
	# y el personaje se queda.
	world = fixture(Vector3(0.11, 2.01, 0))
	box(world, Vector3(-2.0, 1.5, 0), Vector3(4.0, 1.0, 4.0))
	p = world.get_node("Player")
	_attach(p)
	await _settle(p, 120)
	print("FOOTIK inside body=", p.global_position, " left=", _feet["left"], " right=", _feet["right"], " supported=", _ik.supported, " slipping=", p._edge_slip.slipping)
	check(p.is_on_floor() and absf(p.global_position.x - 0.11) < 0.01, "con un pie apoyado no cae")
	check(_ik.supported.has(true) and _ik.supported.has(false), "un pie apoyado y el otro colgando")
	await dispose(world)

	print("FOOTIK checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)
