extends SceneTree
## godot --headless --script tools/build_neutral.gd -- /ruta/100STYLE.zip
## Añadir --crouched al final para generar la marcha y la carrera agachadas.
## También admite el directorio que contiene los ocho Neutral_*.bvh originales.
## The 100STYLE Dataset - Ian Mason, Sebastian Starke, Taku Komura (CC BY 4.0).
## https://www.ianxmason.com/100style/ — recorte, retarget y trayectoria local.

const OUTPUT := "res://assets/animations/neutral.res"
# Frame_Cuts.csv de 100STYLE v1. [inicio, fin exclusivo, reposo/marcha/carrera/transición].
const CUTS := {
	"ID": [655, 1555, 0], "FW": [327, 7445, 1], "BW": [380, 8235, 1],
	"SW": [354, 5730, 1], "FR": [357, 4227, 2], "BR": [338, 5481, 2],
	"SR": [340, 3066, 2], "TR1": [304, 6775, 3],
}
const CROUCHED_CUTS := {
	"FW": [430, 6762, 1], "BW": [441, 7526, 1], "SW": [503, 5153, 1],
	"FR": [410, 4432, 2], "BR": [374, 4800, 2], "SR": [377, 2442, 2],
}
const FPS := 30
const WIDTH := 28
const BVH_JOINTS := [
	"Hips", "Chest", "Chest2", "Chest3", "Chest4", "Neck", "Head",
	"RightCollar", "RightShoulder", "RightElbow", "RightWrist",
	"LeftCollar", "LeftShoulder", "LeftElbow", "LeftWrist",
	"RightHip", "RightKnee", "RightAnkle", "RightToe",
	"LeftHip", "LeftKnee", "LeftAnkle", "LeftToe",
]
const PARENTS := [-1, 0, 1, 2, 3, 4, 5, 4, 7, 8, 9, 4, 11, 12, 13, 0, 15, 16, 17, 0, 19, 20, 21]
# Se absorbe Chest3 en Spine2. Mixamo tiene un segmento menos en la columna.
const MIXAMO := [
	"Hips", "Spine", "Spine1", "", "Spine2", "Neck", "Head",
	"RightShoulder", "RightArm", "RightForeArm", "RightHand",
	"LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
	"RightUpLeg", "RightLeg", "RightFoot", "RightToeBase",
	"LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase",
]
const PREFIX := "Armature/Skeleton3D:mixamorig_"

var _crouched := false
var library := AnimationLibrary.new()
var rows := PackedFloat32Array()
var offsets := PackedInt32Array()
var names := PackedStringArray()
var pose_count := 0
var phases := PackedFloat32Array()
var rest: Array[Basis] = []
var local_offsets := PackedVector3Array()
var to_skeleton: Basis

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_crouched = args.size() == 2 and args[1] == "--crouched"
	var style := "Crouched" if _crouched else "Neutral"
	var cuts := CROUCHED_CUTS if _crouched else CUTS
	var output := "res://assets/animations/crouched.res" if _crouched else OUTPUT
	if args.size() != 1 and not _crouched:
		push_error("Indica el ZIP de 100STYLE o una carpeta con los BVH del estilo")
		quit(1)
		return
	var model := preload("res://assets/models/mixamo_base.glb").instantiate()
	_prepare_rig(model.get_node("Armature/Skeleton3D"))
	model.free()
	var source := args[0]
	var zip: ZIPReader
	if source.get_extension().to_lower() == "zip":
		zip = ZIPReader.new()
		if zip.open(source) != OK:
			push_error("No se pudo abrir " + source)
			quit(1)
			return
	for code: String in cuts:
		var filename := style + "_" + code + ".bvh"
		var content := zip.read_file("100STYLE/" + style + "/" + filename).get_string_from_utf8() if zip \
			else FileAccess.get_file_as_string(source.path_join(filename))
		if not bake(code, content, cuts[code]):
			push_error("Toma ausente, incompleta o incompatible: " + filename)
			quit(1)
			return
	library.set_meta("features", rows)
	library.set_meta("phases", phases)
	library.set_meta("offsets", offsets)
	library.set_meta("takes", names)
	library.set_meta("fps", FPS)
	library.set_meta("credit", "100STYLE — Ian Mason, Sebastian Starke, Taku Komura. https://www.ianxmason.com/100style/ · https://creativecommons.org/licenses/by/4.0/ · %s, recorte y adaptación a Mixamo a 30 Hz." % style)
	var err := ResourceSaver.save(library, output, ResourceSaver.FLAG_COMPRESS)
	print(output, " · ", pose_count, " poses · ", error_string(err))
	quit(0 if err == OK else 1)

func _prepare_rig(rig: Skeleton3D) -> void:
	# El GLB parte en reposo asimétrico. La piel conserva la T original
	# en espacio del modelo (+Z al frente), con los ejes propios de cada hueso.
	to_skeleton = rig.get_parent().basis.orthonormalized().inverse()
	var skin: Skin = rig.get_node("Beta_Surface").skin
	var bind := {}
	for i in skin.get_bind_count():
		bind[String(skin.get_bind_name(i))] = skin.get_bind_pose(i).basis.inverse().orthonormalized()
	for joint: String in MIXAMO:
		var bone := "mixamorig_" + joint
		rest.append(bind[bone] if not joint.is_empty() else Basis.IDENTITY)
		var idx := rig.find_bone(bone)
		local_offsets.append(rig.get_bone_rest(idx).origin * 0.01 if idx >= 0 else Vector3.ZERO)

func bake(code: String, text: String, cut: Array) -> bool:
	var lines := text.replace("\r", "").split("\n", false)
	var joints: Array[String] = []
	var start := 0
	for n in lines.size():
		var line := lines[n].strip_edges()
		if line.begins_with("ROOT ") or line.begins_with("JOINT "):
			joints.append(line.get_slice(" ", 1))
		if line.begins_with("CHANNELS") and not line.ends_with("Yrotation Xrotation Zrotation"):
			return false
		if line.begins_with("Frame Time:"):
			if absf(line.get_slice(":", 1).to_float() - 1.0 / 60.0) > 0.00001:
				return false
			start = n + 1
			break
	if joints != BVH_JOINTS or start == 0 or start + cut[1] > lines.size():
		return false
	var roots := PackedVector3Array()
	var headings := PackedVector3Array()
	var poses: Array = []
	for n in range(cut[0], cut[1], 2):
		var v := lines[start + n].split_floats(" ", false)
		if v.size() != 72:
			return false
		roots.append(Vector3(v[0], v[1], v[2]) * 0.01)
		var rotations: Array[Basis] = []
		for i in PARENTS.size():
			var k := 3 + i * 3
			var angles := Vector3(v[k+1], v[k], v[k+2]) * (PI / 180.0)
			var rot := Basis.from_euler(angles, EULER_ORDER_YXZ)
			if i:
				rot = rotations[PARENTS[i]] * rot
			rotations.append(rot)
		poses.append(rotations)
		var front := rotations[0].z + rotations[4].z
		headings.append(Vector3(front.x, 0.0, front.z).normalized())

	var count := roots.size()
	var anim := Animation.new()
	anim.length = (count - 1.0) / FPS
	anim.step = 1.0 / FPS
	anim.track_set_path(anim.add_track(Animation.TYPE_POSITION_3D), NodePath(PREFIX + "Hips"))
	for joint: String in MIXAMO:
		if not joint.is_empty():
			anim.track_set_path(anim.add_track(Animation.TYPE_ROTATION_3D), NodePath(PREFIX + joint))
	var path := PackedVector3Array()
	var facing := PackedVector3Array()
	var feet: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	var contacts := PackedFloat32Array()
	var speeds: Array[float] = []
	for n in count:
		# Separar el avance del balanceo de cadera sin trasladar el CharacterBody.
		var center := _smooth(roots, n, 5)
		center.y = 0.0
		path.append(center)
		var front := _smooth(headings, n, 5).normalized()
		facing.append(front)
		var remove_yaw := Basis(Vector3.UP, -atan2(front.x, front.z))
		var hip := remove_yaw * (roots[n] - center)
		contacts.append(_pose(anim, poses[n], hip, remove_yaw, feet, float(n) / FPS, code))
		if n >= 6:
			speeds.append(path[n].distance_to(path[n-6]) * FPS / 6.0)
	_bake_phases(contacts, code == "ID")
	speeds.sort()
	var typical := speeds[int(speeds.size() * 0.65)]
	var scale := float(cut[2]) / maxf(typical, 0.1) if cut[2] in [1, 2] else 0.67
	print(code, " · ", count, " poses · ", snappedf(typical, 0.01), " m/s")
	anim.set_meta("speed", typical)
	offsets.append(pose_count)
	pose_count += count
	names.append(code)
	for n in count:
		_features(n, path, facing, feet, scale, cut[2])
	library.add_animation(code, anim)
	return true

func _smooth(samples: PackedVector3Array, n: int, radius: int) -> Vector3:
	var sum := Vector3.ZERO
	for i in range(-radius, radius + 1):
		sum += samples[clampi(n+i, 0, samples.size()-1)]
	return sum / (2 * radius + 1)

## Dar una base de apoyo al reposo. En marcha conservamos el ángulo
## de los muslos de 100STYLE y adaptamos la zancada en la IK, una sola vez.
func _idle_stance(world: Array[Basis]) -> void:
	for thigh in [15, 19]:
		var left: bool = thigh == 19
		var spread := Basis(Vector3.BACK, 0.06 if left else -0.06)
		var step := spread * Basis(Vector3.RIGHT, -0.29 if left else -0.04)
		world[thigh] = step * world[thigh]
		world[thigh + 1] = step * Basis(Vector3.RIGHT, 0.21) * world[thigh + 1]

## La dirección de la mirada es el frente del jugador, también al retroceder.
## Trabajamos en el espacio del modelo (+Z hacia delante), antes de hornear
## las rotaciones locales. Así la guardia y el apuntado conservan sus ajustes.
func _steady_gaze(world: Array[Basis], hip: Vector3) -> void:
	var chest := world[4] * rest[4].transposed()
	var angles := chest.get_euler()
	# La columna absorbe parte del balanceo lateral. Girar la cadena superior
	# alrededor de su base conserva la longitud del cuello y el giro de hombros.
	var base := hip + world[0] * local_offsets[1]
	var spine := world[1] * local_offsets[2] + world[2] * local_offsets[4] + world[4] * local_offsets[5]
	var tilt := clampf(atan2(base.x + spine.x, spine.y) * 0.60, -0.10, 0.10)
	var balance := Basis(Vector3.BACK, tilt)
	for j in range(1, 15):
		world[j] = balance * world[j]
	# Repartir el contragiro con el cuello. La cabeza acompaña una fracción
	# del torso sin seguir al actor cuando mira por encima del hombro.
	var yaw := clampf(angles.y, -0.45, 0.45)
	var pitch := clampf(angles.x, -0.1, 0.48)
	var roll := clampf(angles.z + tilt, -0.18, 0.18)
	world[5] = Basis.from_euler(Vector3(0.09 + pitch * 0.55, yaw * 0.48, roll * 0.45)) * rest[5]
	world[6] = Basis.from_euler(Vector3(0.045 + pitch * 0.12, yaw * 0.13, roll * 0.14)) * rest[6]


## Bajar y retrasar la pelvis sin mover las plantas ni inclinar más la cabeza.
## La altura final la fija la planta inferior en _pose, como en Neutral.
func _lower_crouch(world: Array[Basis], source_height: float, code: String) -> void:
	var running := code.ends_with("R")
	if running:
		# Adelantar los hombros al acelerar, conservando la mirada y el giro del torso.
		var lean := Basis(Vector3.RIGHT, 0.16 if code == "FR" else 0.08)
		for j in [1, 2, 4, 7, 11]:
			world[j] = lean * world[j]
	var head := Vector3.ZERO
	for j in [1, 2, 4, 5, 6]:
		var parent: int = 2 if j == 4 else PARENTS[j]
		head += world[parent] * local_offsets[j]
	# Reservar espacio para la coronilla dentro de los 1,45 m de la postura.
	var height := minf(0.71 + clampf((source_height - 0.93) * 0.5, -0.03, 0.03), 1.26 - head.y)
	var floor_y := INF
	for j in [15, 19]:
		var ankle := world[0] * local_offsets[j] + world[j] * local_offsets[j+1] + world[j+1] * local_offsets[j+2]
		var toe := ankle + world[j+2] * local_offsets[j+3]
		floor_y = minf(floor_y, minf(ankle.y - 0.085, toe.y + minf(0.0, 0.092 * world[j+3].y.y) - 0.008))
	# Al flexionar las piernas, dejar las manos por delante y fuera de las rodillas.
	# Cada brazo acompaña el avance del muslo contrario.
	for j in [8, 12]:
		var thigh := 19 if j == 8 else 15
		var forward := (world[thigh] * local_offsets[thigh+1]).z
		var swing := clampf(forward * 1.25, -0.25, 0.25)
		var side := -1.0 if j == 8 else 1.0
		var flex := 1.04
		if running:
			# En carrera ambos muslos ya apuntan hacia delante. Su diferencia
			# permite que el codo de atrás pase junto a la cadera.
			var other := 15 if j == 8 else 19
			var lead := forward - (world[other] * local_offsets[other+1]).z
			swing = clampf(lead * 2.0, -0.42, 0.42)
			flex = 1.22 if code == "SR" else 0.72
		world[j] = Basis(Vector3.BACK, side * 0.12) * Basis(Vector3.RIGHT, -swing) * world[j]
		var bend := Basis(Vector3.RIGHT, -flex - swing)
		world[j+1] = bend * world[j+1]
		world[j+2] = bend * world[j+2]
	for j in [15, 19]:
		var upper := world[j] * local_offsets[j+1]
		var lower := world[j+1] * local_offsets[j+2]
		var target := upper + lower + Vector3(0.0, -floor_y - height, 0.075)
		var axis := target.normalized()
		var along := (upper.length_squared() - lower.length_squared() + target.length_squared()) / (2.0 * target.length())
		var pole := Vector3(0.22 if j == 19 else -0.22, 0, 1).slide(axis).normalized()
		var knee := along * axis + pole * sqrt(maxf(0.0, upper.length_squared() - along * along))
		world[j] = Basis(Quaternion(upper.normalized(), knee.normalized())) * world[j]
		world[j+1] = Basis(Quaternion(lower.normalized(), (target - knee).normalized())) * world[j+1]

func _pose(anim: Animation, source: Array, hip: Vector3, unyaw: Basis, feet: Array[PackedVector3Array],
		t: float, code: String) -> float:
	var world: Array[Basis] = []
	var pos := PackedVector3Array()
	var track := 1
	var low := INF
	for i in MIXAMO.size():
		world.append(unyaw * source[i] * rest[i])
	if code == "ID":
		world[6] = Basis(Vector3.RIGHT, -0.16) * world[6]
		_idle_stance(world)
	else:
		# Reducir la inclinación lateral de hombros y cabeza sin quitar el
		# contragiro natural del torso respecto de la pelvis.
		var chest: Basis = unyaw * source[4]
		var roll := asin(clampf(chest.x.y, -1.0, 1.0))
		var level := Basis(Vector3.BACK, -roll * 0.62)
		for j in range(2, 15):
			world[j] = level * world[j]
		_steady_gaze(world, hip)
	if _crouched:
		_lower_crouch(world, hip.y, code)
		hip.z -= 0.075
	for i in MIXAMO.size():
		var rot := world[i]
		var parent: int = 2 if i == 4 else PARENTS[i]
		var p := Vector3.ZERO if i == 0 else pos[parent] + world[parent] * local_offsets[i]
		pos.append(p)
		if MIXAMO[i].is_empty():
			continue
		var local := to_skeleton * rot if i == 0 else world[parent].transposed() * rot
		anim.rotation_track_insert_key(track, t, local.orthonormalized().get_rotation_quaternion())
		track += 1
		if i in [17, 21]:
			low = minf(low, p.y - 0.085)
		if i in [18, 22]:
			low = minf(low, minf(p.y, p.y + 0.092 * rot.y.y) - 0.008)
	# Conservar la fase de vuelo de la carrera, sin enterrar talones o puntas.
	hip.y = clampf(hip.y + 0.025, -low, -low + 0.045) if code.ends_with("R") and not _crouched else -low
	anim.position_track_insert_key(0, t, to_skeleton * hip * 100.0)
	for side in 2:
		feet[side].append((hip + pos[21 - 4 * side]) * Vector3(-1, 1, -1))

	# Altura relativa de las plantas. Ponderar talón y punta para distinguir
	# el aterrizaje del cambio de apoyo sobre la punta del otro pie.
	return (pos[21].y + pos[22].y - pos[17].y - pos[18].y) * 0.5

## Un ciclo va del contacto izquierdo (0) al siguiente, pasando por el derecho
## (0,5). Conservar la cadencia irregular de la captura en vez de imponer un reloj.
func _bake_phases(contacts: PackedFloat32Array, idle: bool) -> void:
	var n := contacts.size()
	var keys := PackedInt32Array()
	var left := contacts[0] < 0.0
	var first := 0.0
	for i in range(1, n - 1):
		var height := (contacts[i-1] + 2.0 * contacts[i] + contacts[i+1]) * 0.25
		if absf(height) < 0.006 or (height < 0.0) == left:
			continue
		if not keys.is_empty() and i - keys[-1] < 6:
			continue
		left = not left
		if keys.is_empty():
			first = 0.0 if left else 0.5
		keys.append(i)
	if idle or keys.size() < 2:
		phases.resize(phases.size() + n)
		return
	var k := 0
	for i in n:
		if k + 2 < keys.size() and i >= keys[k+1]:
			k += 1
		var t := float(i - keys[k]) / (keys[k+1] - keys[k])
		phases.append(first + 0.5 * (k + t))

func _features(n: int, path: PackedVector3Array, facing: PackedVector3Array,
		feet: Array[PackedVector3Array], scale: float, gait: int) -> void:
	var last := path.size() - 1
	var local := Basis(Vector3.UP, PI - atan2(facing[n].x, facing[n].z))
	var row := PackedFloat32Array()
	row.resize(WIDTH)
	for i in 3:
		var steps := 6 * (i + 1)
		var next := mini(n + steps, last)
		var v := local * (path[next] - path[n]) * (scale * FPS / steps)
		var d := local * facing[next]
		row[2*i] = v.x
		row[2*i+1] = v.z
		row[6+2*i] = d.x
		row[7+2*i] = d.z
	for i in 2:
		var p := feet[i][n]
		var v := (feet[i][mini(n+1, last)] - feet[i][maxi(n-1, 0)]) * (FPS * 0.5)
		for j in 3:
			row[12+3*i+j] = p[j]
			row[18+3*i+j] = v[j]
	var velocity := local * (path[mini(n+3, last)] - path[maxi(n-3, 0)]) * (scale * FPS / 6.0)
	row[24] = velocity.x
	row[25] = velocity.z
	row[26] = gait
	row[27] = float(last - n) / FPS if n >= 5 and n + 18 <= last else 0.0
	rows.append_array(row)
