extends "res://tools/test_traversal.gd"
## Trepar por los costados de una rampa, en la de acceso del circuito alto y en otras
## más y menos inclinadas. godot --headless --fixed-fps 60 --script tools/test_ramp_climb.gd
const EDGE_GAP := 0.42


func surface(ramp: Node3D, at: Vector3) -> float:
	var up := ramp.global_basis.y
	var top := ramp.global_position + up * 0.15
	return top.y - (up.x * (at.x - top.x) + up.z * (at.z - top.z)) / up.y


## Deja al personaje junto al costado `side` (-1 o 1) donde el borde queda a `height`.
func beside(ramp: Node3D, half_width: float, side: float, height: float) -> void:
	var slope := ramp.global_basis.y
	var at := ramp.global_position + Vector3(side * (half_width + EDGE_GAP), 0, 0)
	at.z += (height - surface(ramp, at)) / (-slope.z / slope.y)
	at.y = 0.01
	player.global_position = at
	player.rotation.y = PI * 0.5 * side
	player.velocity = Vector3.ZERO
	await frames(12)


func climb(ramp: Node3D, half_width: float, side: float, height: float, name: String) -> void:
	await beside(ramp, half_width, side, height)
	var hung := false
	if height > 1.4:
		player.velocity.y = player.jump_base_force
		for i in 30:
			tap(KEY_E)
			await frames(1)
			if player.is_ledge_hanging or player.is_ledge_climbing:
				break
	else:
		tap(KEY_E)
		await frames(4)
	hung = player.is_ledge_hanging
	check(hung or player.is_ledge_climbing, "%s: E agarra el costado" % name)
	if hung:
		await frames(40)
		tap(KEY_E)
	await frames(130)
	var over: float = player.global_position.y - surface(ramp, player.global_position)
	var inside: float = half_width - absf(player.global_position.x - ramp.global_position.x)
	print("  %s: colgado %s, dentro %.2f m, sobre la cara %.2f m" % [name, hung, inside, over])
	check(inside > 0.1 and over > -0.05 and over < 0.06 + 0.42 * tan(ramp.global_basis.y.angle_to(Vector3.UP)) and player.is_on_floor(), "%s: acaba de pie encima" % name)


func _tilted(degrees: float) -> Node3D:
	fixture()
	var ramp := box(Vector3(0, 1.4, 0), Vector3(3.8, 0.3, 9))
	ramp.rotation.x = -deg_to_rad(degrees)
	return ramp


## Colgado del costado, A y D recorren el borde y el cuerpo sube y baja con él.
func _shimmy(ramp: Node3D, side: float) -> void:
	await beside(ramp, 1.9, side, 2.15)
	player.velocity.y = player.jump_base_force
	for i in 30:
		tap(KEY_E)
		await frames(1)
		if player.is_ledge_hanging:
			break
	await frames(40)
	for code in [KEY_A, KEY_D]:
		var from: Vector3 = player.global_position
		key(code, true)
		await frames(20)
		key(code, false)
		await frames(4)
		var moved: Vector3 = player.global_position - from
		var expected := surface(ramp, player.global_position) - surface(ramp, from)
		print("  Lado %d, %s: %.2f m, sube %.2f" % [side, OS.get_keycode_string(code), Vector2(moved.x, moved.z).length(), moved.y])
		check(player.is_ledge_hanging and absf(moved.z) > 0.08, "Lado %d: %s lo mueve por el borde" % [side, OS.get_keycode_string(code)])
		check(absf(moved.y - expected) < 0.01, "Lado %d: el cuerpo sigue la inclinación" % side)
	tap(KEY_E)
	await frames(130)
	check(player.is_on_floor() and absf(player.global_position.x - ramp.global_position.x) < 1.8, "Lado %d: sube desde el nuevo punto" % side)


## Una cuña por su cara vertical: la de arriba baja o sube al alejarse del borde.
func _wedge(near: float, far: float) -> void:
	fixture()
	var wedge := box(Vector3.ZERO, Vector3.ONE)
	var shape := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for x in [-2.0, 2.0]:
		points.append_array([Vector3(x, 0, 0), Vector3(x, near, 0), Vector3(x, 0, -4), Vector3(x, far, -4)])
	shape.points = points
	(wedge.get_child(0) as CollisionShape3D).shape = shape
	player.global_position = Vector3(0, 0.01, 0.5)
	await frames(12)
	if near > 1.4:
		player.velocity.y = player.jump_base_force
	for i in 30:
		tap(KEY_E)
		await frames(1)
		if player.is_ledge_hanging or player.is_ledge_climbing:
			break
	if player.is_ledge_hanging:
		await frames(40)
		tap(KEY_E)
	await frames(130)
	var at: Vector3 = player.global_position
	print("  Cuña de %.1f a %.1f m: acaba en %s" % [near, far, at])
	check(player.is_on_floor() and at.z < -0.2 and at.y > lerpf(near, far, -at.z / 4.0) - 0.05, "Sube a la cuña de %.1f a %.1f m" % [near, far])


func _run() -> void:
	map_player(Vector3(0, 0.01, 0), 0.0)
	await frames(5)
	var ramp: Node3D = stage.find_child("AccessRamp", true, false)
	for side in [-1.0, 1.0]:
		for height in [0.6, 1.0, 1.35, 1.6, 1.9, 2.2]:
			await climb(ramp, 1.9, side, height, "Rampa del circuito, lado %d, a %.2f m" % [side, height])
	for side in [-1.0, 1.0]:
		await _shimmy(ramp, side)
	for degrees in [8, 15, 30, 40]:
		var slope := _tilted(degrees)
		for height in [1.0, 2.0]:
			await climb(slope, 1.9, 1.0, height, "Rampa de %d°, a %.1f m" % [degrees, height])
	var steep := _tilted(55)
	await beside(steep, 1.9, 1.0, 1.0)
	tap(KEY_E)
	await frames(6)
	check(not player.is_ledge_climbing, "Por una cara de 55° no se anda: tampoco se trepa")
	for near in [1.0, 2.0]:
		for far in [near - 0.9, near + 1.6]:
			await _wedge(near, far)
	print("RAMP_CLIMB ", checks, " pruebas. Fallos: ", failures)
	stage.free()
	quit(1 if failures else 0)
