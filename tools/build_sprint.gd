extends "res://tools/build_neutral.gd"
## godot --headless --script tools/build_sprint.gd -- /ruta/100STYLE.zip
## Sprint del bunny hop. 100STYLE no trae ningún sprint: su carrera más rápida ronda
## los 3 m/s. De Rushed_FR salen la coordinación de pelvis, torso y hombros y las
## diferencias entre una zancada y la siguiente. El recorrido de piernas y brazos
## sigue los ángulos habituales de un sprint, y el pie de apoyo se resuelve con IK.
## The 100STYLE Dataset - Ian Mason, Sebastian Starke, Taku Komura (CC BY 4.0).

const SPRINT_OUTPUT := "res://assets/animations/sprint_poses.res"
const SOURCE := "Rushed"
## Un ciclo son dos pasos. Fase 0: contacto del pie izquierdo; 0,5: del derecho.
const KEYS := 32
const CYCLES := 4
const CYCLE_TIME := 0.44
## Parte del ciclo que cada pie pasa en el suelo.
const DUTY := 0.18
const MIN_SPEED := 2.3
## [fase de la pierna, grados]. Muslo desde la vertical (+ adelante), flexión de
## rodilla y pie respecto del suelo (+ punta hacia abajo).
const THIGH := [[0.0, 25.0], [0.10, 8.0], [0.22, -21.0], [0.30, -24.0], [0.42, -4.0], [0.56, 32.0], [0.70, 52.0], [0.80, 49.0], [0.92, 32.0]]
const KNEE := [[0.0, 23.0], [0.10, 40.0], [0.22, 22.0], [0.30, 41.0], [0.42, 90.0], [0.52, 110.0], [0.64, 98.0], [0.78, 65.0], [0.92, 28.0]]
const FOOT := [[0.0, 2.0], [0.07, 5.0], [0.14, 24.0], [0.22, 62.0], [0.30, 88.0], [0.42, 108.0], [0.54, 88.0], [0.68, 40.0], [0.82, 2.0], [0.93, -8.0]]
const TOE := [[0.0, -8.0], [0.07, 0.0], [0.14, 2.0], [0.22, 22.0], [0.30, 76.0], [0.42, 104.0], [0.54, 88.0], [0.68, 36.0], [0.82, -6.0], [0.93, -18.0]]
## Hombro desde la vertical y flexión de codo, según la fase de la pierna contraria.
const ARM := [[0.0, 10.0], [0.12, -20.0], [0.26, -43.0], [0.38, -40.0], [0.52, -16.0], [0.66, 10.0], [0.79, 32.0], [0.90, 28.0]]
const ELBOW := [[0.0, 92.0], [0.12, 80.0], [0.26, 84.0], [0.38, 92.0], [0.52, 92.0], [0.70, 101.0], [0.82, 107.0]]
## Inclinación hacia delante de cada segmento: pelvis, columna, cuello y cabeza.
const PITCH := {0: 10.0, 1: 12.0, 2: 15.0, 3: 17.0, 4: 18.0, 5: 12.0, 6: 4.0}
## Cuánto se amplía el vaivén capturado de cada segmento.
const SWAY := {0: 1.1, 1: 1.0, 2: 0.9, 3: 0.9, 4: 0.85, 5: 0.6, 6: 0.35}
## Diferencias reales entre zancadas que se conservan.
const VARIATION := 0.55
const HIP_LOW := 0.954
const HIP_HIGH := 0.986
## Metatarso en el contacto y en el despegue, delante y detrás de la pelvis (m).
const REACH := 0.31
const PUSH := -0.42

var _fingers := {}

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var zip := ZIPReader.new()
	if args.size() != 1 or zip.open(args[0]) != OK:
		push_error("Indica el ZIP de 100STYLE")
		quit(1)
		return
	var model := preload("res://assets/models/mixamo_base.glb").instantiate()
	_prepare_rig(model.get_node("Armature/Skeleton3D"))
	_read_fingers(model)
	model.free()
	var cut := _cut(zip.read_file("100STYLE/Frame_Cuts.csv").get_string_from_utf8())
	var text := zip.read_file("100STYLE/%s/%s_FR.bvh" % [SOURCE, SOURCE]).get_string_from_utf8()
	var cycles := _cycles(text, cut)
	if cycles.size() < CYCLES:
		push_error("La captura no tiene suficientes zancadas rápidas")
		quit(1)
		return
	var anim := _bake_sprint(cycles)
	var output := AnimationLibrary.new()
	output.add_animation("sprint", anim)
	output.set_meta("credit", "100STYLE — Ian Mason, Sebastian Starke, Taku Komura. https://www.ianxmason.com/100style/ · https://creativecommons.org/licenses/by/4.0/ · Rushed_FR, coordinación del torso y variación entre zancadas; piernas y brazos reconstruidos como sprint.")
	var err := ResourceSaver.save(output, SPRINT_OUTPUT, ResourceSaver.FLAG_COMPRESS)
	print(SPRINT_OUTPUT, " · ", cycles.size(), " zancadas de referencia · ", error_string(err))
	quit(0 if err == OK else 1)

func _cut(csv: String) -> Vector2i:
	var lines := csv.replace("\r", "").split("\n", false)
	var header := lines[0].split(",")
	for line in lines:
		var cells := line.split(",")
		if cells[0] == SOURCE:
			return Vector2i(int(cells[header.find("FR_START")]), int(cells[header.find("FR_STOP")]))
	return Vector2i.ZERO

## Las manos relajadas del clip de correr: la captura no tiene dedos.
func _read_fingers(model: Node) -> void:
	var player: AnimationPlayer = model.get_node("AnimationPlayer")
	var run := player.get_animation("running")
	for track in run.get_track_count():
		var path := String(run.track_get_path(track))
		if run.track_get_type(track) == Animation.TYPE_ROTATION_3D and "Hand" in path and not path.ends_with("Hand"):
			_fingers[path] = run.rotation_track_interpolate(track, 0.0)

static func curve(keys: Array, phase: float) -> float:
	var n := keys.size()
	var p := fposmod(phase, 1.0)
	var i := n - 1
	for k in n - 1:
		if p < keys[k + 1][0]:
			i = k
			break
	var at := func(k: int) -> Vector2:
		return Vector2(keys[posmod(k, n)][0] + floorf(float(k) / n), keys[posmod(k, n)][1])
	var a: Vector2 = at.call(i - 1)
	var b: Vector2 = at.call(i)
	var c: Vector2 = at.call(i + 1)
	var d: Vector2 = at.call(i + 2)
	var span := c.x - b.x
	var u := (p - b.x) / span
	var m0 := (c.y - a.y) / (c.x - a.x) * span
	var m1 := (d.y - b.y) / (d.x - b.x) * span
	return (2.0*u*u*u - 3.0*u*u + 1.0) * b.y + (u*u*u - 2.0*u*u + u) * m0 + (3.0*u*u - 2.0*u*u*u) * c.y + (u*u*u - u*u) * m1

## Zancadas rectas y rápidas, cada una remuestreada a KEYS poses. Rotaciones globales
## sin el rumbo, con +Z al frente.
func _cycles(text: String, cut: Vector2i) -> Array:
	var lines := text.replace("\r", "").split("\n", false)
	var start := 0
	while not lines[start].strip_edges().begins_with("Frame Time:"):
		start += 1
	start += 1
	var poses := []
	var roots := PackedVector3Array()
	var fronts := PackedVector3Array()
	for n in range(cut.x, cut.y):
		var v := lines[start + n].split_floats(" ", false)
		roots.append(Vector3(v[0], 0.0, v[2]) * 0.01)
		var world: Array[Basis] = []
		for i in PARENTS.size():
			var k := 3 + i * 3
			var rot := Basis.from_euler(Vector3(v[k+1], v[k], v[k+2]) * (PI / 180.0), EULER_ORDER_YXZ)
			world.append(rot if i == 0 else world[PARENTS[i]] * rot)
		poses.append(world)
		var front := world[0].z + world[4].z
		fronts.append(Vector3(front.x, 0.0, front.z).normalized())
	# Misma fase que la curva: cruce de los muslos con el izquierdo hacia delante.
	var cross := 0.0
	for i in 200:
		var p := i / 200.0
		if _split(p) <= 0.0 and _split(p + 0.005) > 0.0:
			cross = p
	var marks := PackedFloat32Array()
	var last := 0.0
	for n in poses.size():
		var split := _swing(poses[n][19], fronts[n]) - _swing(poses[n][15], fronts[n])
		if n > 0 and last <= 0.0 and split > 0.0:
			marks.append(n - 1 + last / (last - split))
		last = split
	var cycles := []
	for m in marks.size() - 1:
		var from := marks[m] - cross * (marks[m+1] - marks[m])
		var to := from + marks[m+1] - marks[m]
		if from < 20 or to > poses.size() - 21:
			continue
		var speed := roots[int(from)].distance_to(roots[int(to)]) * 60.0 / (to - from)
		var turn := rad_to_deg(_smooth(fronts, int(from), 15).angle_to(_smooth(fronts, int(to), 15)))
		if speed < MIN_SPEED or turn > 30.0 or to - from < 26 or to - from > 50:
			continue
		var cycle := []
		for k in KEYS + 1:
			var t := lerpf(from, to, float(k) / KEYS)
			var a := int(t)
			var front := _smooth(fronts, a, 15)
			var unyaw := Basis(Vector3.UP, -atan2(front.x, front.z))
			var pose: Array[Quaternion] = []
			for i in PARENTS.size():
				var q: Quaternion = poses[a][i].get_rotation_quaternion().slerp(poses[a+1][i].get_rotation_quaternion(), t - a)
				pose.append(unyaw.get_rotation_quaternion() * q)
			cycle.append(pose)
		_close(cycle)
		cycles.append({"speed": speed, "pose": cycle, "at": from})
	return cycles

## La captura gira y cambia de ritmo: repartir por toda la zancada la diferencia entre
## su principio y su final, para que el ciclo cierre sin salto.
func _close(cycle: Array) -> void:
	for i in PARENTS.size():
		var drift := _vector(cycle[KEYS][i] * cycle[0][i].inverse())
		for k in KEYS:
			cycle[k][i] = _rotation(drift * (0.5 - float(k) / KEYS)) * cycle[k][i]
	cycle.pop_back()

func _split(p: float) -> float:
	return curve(THIGH, p) - curve(THIGH, p + 0.5)

func _swing(basis: Basis, front: Vector3) -> float:
	return atan2(-basis.y.dot(front), basis.y.y)

static func _mirror(q: Quaternion) -> Quaternion:
	return Quaternion(q.x, -q.y, -q.z, q.w)

static func _vector(q: Quaternion) -> Vector3:
	if q.w < 0.0:
		q = -q
	var angle := q.get_angle()
	return q.get_axis() * angle if angle > 0.00001 else Vector3.ZERO

static func _rotation(v: Vector3) -> Quaternion:
	return Quaternion(v.normalized(), v.length()) if v.length() > 0.00001 else Quaternion.IDENTITY

func _bake_sprint(cycles: Array) -> Animation:
	# Desviación media de cada segmento respecto de su orientación media, simétrica.
	var count := PARENTS.size()
	var mean := []
	for k in KEYS:
		var pose: Array[Quaternion] = []
		for i in count:
			var sum := Vector4.ZERO
			for cycle in cycles:
				var q: Quaternion = cycle.pose[k][i]
				var w := Vector4(q.x, q.y, q.z, q.w)
				sum += w if sum.dot(w) >= 0.0 else -w
			sum = sum.normalized()
			pose.append(Quaternion(sum.x, sum.y, sum.z, sum.w))
		mean.append(pose)
	var even := []
	for k in KEYS:
		var pose: Array[Quaternion] = []
		for i in count:
			var pair := i
			if i >= 7:
				pair = i + 4 if i < 11 or (i >= 15 and i < 19) else i - 4
			pose.append(mean[k][i].slerp(_mirror(mean[(k + KEYS / 2) % KEYS][pair]), 0.5))
		even.append(pose)
	var rest_pose: Array[Quaternion] = []
	for i in count:
		var sum := Vector4.ZERO
		for k in KEYS:
			var q: Quaternion = even[k][i]
			var w := Vector4(q.x, q.y, q.z, q.w)
			sum += w if sum.dot(w) >= 0.0 else -w
		sum = sum.normalized()
		rest_pose.append(Quaternion(sum.x, sum.y, sum.z, sum.w))
	# Las CYCLES zancadas seguidas más rápidas aportan la variación.
	var best := 0
	var fastest := 0.0
	for c in cycles.size() - CYCLES + 1:
		var speed := 0.0
		for k in CYCLES:
			speed += cycles[c + k].speed
		if speed > fastest:
			fastest = speed
			best = c
	print("Referencia: %.2f m/s" % (fastest / CYCLES))
	var total := KEYS * CYCLES
	var residual := []
	for i in count:
		var row := PackedVector3Array()
		for n in total:
			var q: Quaternion = cycles[best + n / KEYS].pose[n % KEYS][i]
			row.append(_vector(q * mean[n % KEYS][i].inverse()))
		var smooth := PackedVector3Array()
		for n in total:
			var sum := Vector3.ZERO
			for j in range(-8, 9):
				sum += row[posmod(n + j, total)]
			smooth.append(sum / 17.0)
		residual.append(smooth)

	var anim := Animation.new()
	anim.length = CYCLE_TIME * CYCLES
	anim.loop_mode = Animation.LOOP_LINEAR
	anim.track_set_path(anim.add_track(Animation.TYPE_POSITION_3D), NodePath(PREFIX + "Hips"))
	for joint: String in MIXAMO:
		if not joint.is_empty():
			anim.track_set_path(anim.add_track(Animation.TYPE_ROTATION_3D), NodePath(PREFIX + joint))
	for path: String in _fingers:
		var track := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track, NodePath(path))
		anim.rotation_track_insert_key(track, 0.0, _fingers[path])
	for n in total + 1:
		_key(anim, n, total, even, rest_pose, residual)
	anim.set_meta("cycles", CYCLES)
	anim.set_meta("duty", DUTY)
	# Lo que el pie de apoyo retrocede bajo el cuerpo (m).
	anim.set_meta("sweep", REACH - PUSH)
	return anim

func _limb(direction: Vector3, hinge: Vector3) -> Basis:
	# Segmento que en reposo apunta hacia abajo, con la rodilla sobre X.
	var y := -direction.normalized()
	var z := hinge.cross(y).normalized()
	return Basis(y.cross(z), y, z)

func _key(anim: Animation, n: int, total: int, even: Array, rest_pose: Array[Quaternion], residual: Array) -> void:
	var k := n % KEYS
	var phase := float(k) / KEYS
	var time := anim.length * n / total
	var world: Array[Basis] = []
	for i in PARENTS.size():
		var noise := _rotation(residual[i][n % total] * VARIATION)
		var sway: Quaternion = even[k][i] * rest_pose[i].inverse()
		if i in PITCH:
			sway = _rotation(_vector(sway) * SWAY[i])
			world.append(Basis(noise * sway) * Basis(Vector3.RIGHT, deg_to_rad(PITCH[i])))
		else:
			world.append(Basis(noise * even[k][i]))
	for side in 2:
		var left := side == 0
		var s := 1.0 if left else -1.0
		var p := phase if left else phase + 0.5
		_pose_arm(world, 11 if left else 7, s, p + 0.5, residual, n % total)
	# Alturas y apoyos, con los largos del rig.
	var bob := 0.5 - 0.5 * cos(TAU * 2.0 * (phase - 0.09))
	var hip := Vector3(0.0, lerpf(HIP_LOW, HIP_HIGH, bob), 0.0)
	hip.x = 0.012 * sin(TAU * (phase - 0.10 + 0.25))
	for side in 2:
		var left := side == 0
		var s := 1.0 if left else -1.0
		var root := 19 if left else 15
		var p := fposmod(phase if left else phase + 0.5, 1.0)
		_pose_leg(world, root, s, p, hip, residual, n % total)
	for i in world.size():
		world[i] = world[i] * rest[i]
	_steady_gaze(world, hip)
	anim.position_track_insert_key(0, time, to_skeleton * hip * 100.0)
	var track := 1
	for i in MIXAMO.size():
		if MIXAMO[i].is_empty():
			continue
		var rot := world[i]
		var parent: int = 2 if i == 4 else PARENTS[i]
		var local := to_skeleton * rot if i == 0 else world[parent].transposed() * rot
		anim.rotation_track_insert_key(track, time, local.orthonormalized().get_rotation_quaternion())
		track += 1

func _pose_leg(world: Array[Basis], root: int, s: float, p: float, hip: Vector3, residual: Array, n: int) -> void:
	var joint := hip + world[0] * rest[0] * local_offsets[root]
	var thigh: float = deg_to_rad(curve(THIGH, p)) - residual[root][n].x * VARIATION * 0.6
	var shank: float = thigh - deg_to_rad(curve(KNEE, p)) - residual[root + 1][n].x * VARIATION * 0.4
	# Los pies caen cerca de la línea media; la rodilla sale apenas hacia fuera.
	var inward := -0.045 * s
	var a := Vector3(inward, -cos(thigh), sin(thigh)).normalized()
	var b := Vector3(inward, -cos(shank), sin(shank)).normalized()
	var out := Basis(Vector3.UP, 0.06 * s)
	var foot := out * Basis(Vector3.RIGHT, deg_to_rad(curve(FOOT, p)))
	var upper := local_offsets[root + 1].length()
	var lower := local_offsets[root + 2].length()
	var ankle := joint + a * upper + b * lower
	# Apoyo: el metatarso retrocede a velocidad constante, pegado al suelo.
	var plant := 1.0
	if p > DUTY:
		plant = maxf(1.0 - smoothstep(DUTY, DUTY + 0.07, p), smoothstep(0.93, 1.0, p))
	if plant > 0.0:
		var t := p - 1.0 if p > 0.6 else p
		var ball := foot * rest[root + 2] * local_offsets[root + 3]
		var target := Vector3(0.055 * s, 0.022 + 0.9 * maxf(0.0, -t) + 0.5 * maxf(0.0, t - DUTY), lerpf(REACH, PUSH, t / DUTY)) - ball
		ankle = ankle.lerp(target, plant)
	# En vuelo la punta debe pasar libre, particularmente al extender la
	# pierna delantera. Con un solo paso por salto, rozar el suelo aquí
	# aparentaría un segundo contacto antes del aterrizaje.
	if p > DUTY:
		var lift := minf(smoothstep(DUTY, DUTY + 0.06, p), smoothstep(0.0, 0.10, 1.0 - p))
		var toe_offset := foot * rest[root + 2] * local_offsets[root + 3]
		ankle.y = maxf(ankle.y, 0.022 + 0.135 * lift - toe_offset.y)
	var reach := ankle - joint
	var length := minf(reach.length(), (upper + lower) * 0.994)
	var dir := reach.normalized()
	ankle = joint + dir * length
	var along := (upper * upper - lower * lower + length * length) / (2.0 * length)
	var pole := Vector3(0.05 * s, 0.0, 1.0)
	pole = (pole - dir * pole.dot(dir)).normalized()
	if dir.z > 0.5:
		pole = (Vector3.UP + Vector3(0.05 * s, 0.0, 0.6))
		pole = (pole - dir * pole.dot(dir)).normalized()
	var knee := joint + dir * along + pole * sqrt(maxf(upper * upper - along * along, 0.0))
	var hinge := (Vector3(1.0, 0.0, -0.05 * s)).normalized()
	world[root] = _limb(knee - joint, hinge)
	world[root + 1] = _limb(ankle - knee, hinge)
	world[root + 2] = foot
	world[root + 3] = out * Basis(Vector3.RIGHT, deg_to_rad(curve(TOE, p)))

func _pose_arm(world: Array[Basis], collar: int, s: float, p: float, residual: Array, n: int) -> void:
	var swing: float = deg_to_rad(curve(ARM, p)) - residual[collar + 1][n].x * VARIATION * 0.5
	var bend: float = deg_to_rad(curve(ELBOW, p)) + residual[collar + 2][n].x * VARIATION * 0.3
	var ahead := smoothstep(-0.9, 0.6, swing)
	# El hombro acompaña al brazo; la mano cruza hacia el esternón al frente.
	world[collar] = world[4] * Basis(Vector3.UP, -s * 0.16 * (2.0 * ahead - 1.0)) * Basis(Vector3.BACK, -s * 0.05)
	var chest := Basis(Vector3.UP, atan2(world[4].z.x, world[4].z.z) * 0.5)
	var a := chest * Vector3(s * lerpf(0.30, 0.16, ahead), -cos(swing), sin(swing)).normalized()
	var f := chest * Vector3(s * lerpf(0.04, -0.42, ahead), -cos(swing + bend), sin(swing + bend)).normalized()
	var b := (f - a * f.dot(a)).normalized()
	var hinge := a.cross(b)
	var from := Basis(Vector3(s, 0, 0), Vector3.BACK, Vector3(s, 0, 0).cross(Vector3.BACK)).transposed()
	world[collar + 1] = Basis(a, b, hinge) * from
	var fore := Basis(f, hinge.cross(f), hinge) * from
	world[collar + 2] = fore
	world[collar + 3] = fore * Basis(Vector3.BACK, -s * 0.10)
