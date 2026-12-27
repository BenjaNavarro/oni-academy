extends SceneTree
# Bake skeletal keyframes for the existing Mixamo rig. No mesh scaling.
var model: Node3D
var skeleton: Skeleton3D
var player: AnimationPlayer
var source: Animation
var base_positions := {}
var base_rotations := {}
var base_pose := []

func _initialize():
	call_deferred("build")

func world_pos(bone_name: String) -> Vector3:
	return (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("mixamorig_" + bone_name))).origin

func world_rotation(bone_name: String) -> Quaternion:
	return (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("mixamorig_" + bone_name))).basis.orthonormalized().get_rotation_quaternion()

func set_world_rotation(bone_name: String, q: Quaternion):
	var i := skeleton.find_bone("mixamorig_" + bone_name)
	var parent := skeleton.get_bone_parent(i)
	var parent_basis := skeleton.global_basis
	if parent >= 0:
		parent_basis *= skeleton.get_bone_global_pose(parent).basis
	skeleton.set_bone_pose_rotation(i, (parent_basis.orthonormalized().get_rotation_quaternion().inverse() * q).normalized())

func rotate_world(bone_name: String, degrees: float):
	set_world_rotation(bone_name, Quaternion(Vector3.RIGHT, deg_to_rad(degrees)) * world_rotation(bone_name))

func rotate_world_axis(bone_name: String, axis: Vector3, degrees: float):
	set_world_rotation(bone_name, Quaternion(axis, deg_to_rad(degrees)) * world_rotation(bone_name))

func solve_limb(upper: String, lower: String, end: String, target: Vector3, pole: Vector3):
	var origin := world_pos(upper)
	var a := origin.distance_to(world_pos(lower))
	var b := world_pos(lower).distance_to(world_pos(end))
	var distance := clampf(origin.distance_to(target), absf(a - b) + 0.001, a + b - 0.001)
	var direction := origin.direction_to(target)
	var bend := (pole - direction * pole.dot(direction)).normalized()
	var along := (a * a + distance * distance - b * b) / (2.0 * distance)
	var knee := origin + direction * along + bend * sqrt(maxf(0.0, a * a - along * along))
	set_world_rotation(upper, Quaternion(origin.direction_to(world_pos(lower)), origin.direction_to(knee)) * world_rotation(upper))
	var lower_origin := world_pos(lower)
	set_world_rotation(lower, Quaternion(lower_origin.direction_to(world_pos(end)), lower_origin.direction_to(target)) * world_rotation(lower))
	if end.ends_with("Hand"):
		var index := skeleton.find_bone("mixamorig_" + end)
		skeleton.set_bone_pose_rotation(index, base_pose[index].basis.get_rotation_quaternion())
	else:
		set_world_rotation(end, base_rotations[end])

# Trayectoria del pie en un bound. x = avance local (+Z), y = altura. Contactos en 0 y 0.5.
# Cada paso aterriza ya en movimiento hacia atrás y despega de inmediato: el aterrizaje de
# un pie es el arranque del siguiente paso, sin frenar en los puntos clave.
const BOUND_TIMES: Array[float] = [0.0, 0.12, 0.30, 0.50, 0.75, 0.92]
const BOUND_KEYS: Array[Vector2] = [Vector2(0.22, 0.09), Vector2(-0.22, 0.10), Vector2(-0.36, 0.27), Vector2(0.12, 0.38), Vector2(0.46, 0.24), Vector2(0.34, 0.11)]
const BOUND_FLOOR := 0.09
# Antes del giro del modelo en player.tscn, el frente del rig es +Z y su izquierda es +X.
const AIR_FLIP_AXES := {
	"front_flip": Vector3.RIGHT,
	"back_flip": Vector3.LEFT,
	"left_flip": Vector3.FORWARD,
	"right_flip": Vector3.BACK,
}
# Postura boca abajo: altura de la cadera sobre el piso y fracción del largo de pierna que se extiende.
const PRONE_HIPS_HEIGHT := 0.18
# Slide estilo tackle de fútbol: sentado casi sobre el piso, torso reclinado, pierna guía extendida a ras de suelo.
const SLIDE_HIPS_HEIGHT := 0.30
const SLIDE_LEAN_DEGREES := 48.0
const SLIDE_LEAD_FOOT := Vector3(0.12, 0.09, 0.86)
const SLIDE_TRAIL_FOOT := Vector3(-0.20, 0.10, -0.12)
const PRONE_LEG_EXTENSION := 0.98
const PRONE_CRAWL_LEG_EXTENSION := 0.95
const PRONE_ARM_EXTENSION := 0.92
# Giro del pie sobre X desde la postura base: 180 = empeine plano con la punta hacia atrás.
const PRONE_FOOT_PLANTAR_DEGREES := 165.0
# Poses tumbadas tras la zambullida (de lado / boca arriba).
const LYING_HIP_CLEARANCE := 0.13
const LYING_SUPINE_HIP_CLEARANCE := 0.12
const LYING_SIDE_TORSO_LIFT := 10.0
const LYING_SUPINE_CURL := 40.0
const LYING_AIM_REACH := 0.50
const LYING_AIM_REACH_SUPINE := 0.465
const LYING_AIM_HEIGHT_SUPINE := 0.20

func bound_time(i: int) -> float:
	var n := BOUND_TIMES.size()
	return BOUND_TIMES[posmod(i, n)] + float(floori(float(i) / float(n)))

func bound_key(i: int) -> Vector2:
	return BOUND_KEYS[posmod(i, BOUND_KEYS.size())]

func bound_foot(phase: float) -> Vector2:
	# Spline Hermite periódica: la velocidad del pie es continua, también al tocar el suelo.
	var n := BOUND_TIMES.size()
	var p := fposmod(phase, 1.0)
	var i := n - 1
	for k in range(n - 1):
		if p < BOUND_TIMES[k + 1]:
			i = k
			break
	var t0 := bound_time(i)
	var span := bound_time(i + 1) - t0
	var u := (p - t0) / span
	var m0 := (bound_key(i + 1) - bound_key(i - 1)) / (bound_time(i + 1) - bound_time(i - 1)) * span
	var m1 := (bound_key(i + 2) - bound_key(i)) / (bound_time(i + 2) - bound_time(i)) * span
	var u2 := u * u
	var u3 := u2 * u
	var out := (2.0 * u3 - 3.0 * u2 + 1.0) * bound_key(i) + (u3 - 2.0 * u2 + u) * m0 + (-2.0 * u3 + 3.0 * u2) * bound_key(i + 1) + (u3 - u2) * m1
	out.y = maxf(out.y, BOUND_FLOOR)
	return out

# Poses tumbadas tras la zambullida. El cuerpo queda a lo largo de +Z (cabeza hacia la dirección del
# lanzamiento) y gira sobre ese eje hacia donde mira el jugador. Las manos apuntan a esa mirada.
# roll: 0 = boca abajo, 90 = sobre el hombro derecho (mira a su izquierda), -90 = hombro izquierdo, 180 = boca arriba.
const LYING_ROLLS := {"prone_side_right": 90.0, "prone_side_left": -90.0, "prone_supine": 180.0}

func pose_lying(kind: String, t: float, duration: float):
	for i in range(skeleton.get_bone_count()):
		skeleton.set_bone_pose_position(i, base_pose[i].origin)
		skeleton.set_bone_pose_rotation(i, base_pose[i].basis.get_rotation_quaternion())
	var pose_name := kind.trim_suffix("_crawl")
	var roll: float = LYING_ROLLS[pose_name]
	var supine := pose_name == "prone_supine"
	var crawling := kind.ends_with("_crawl")
	var phase := TAU * t / duration
	var breath := sin(phase) * 0.6
	var effort := sin(phase) if crawling else 0.0
	var push := effort * effort
	var hips := skeleton.find_bone("mixamorig_Hips")
	# Tumbar el cuerpo a lo largo de +Z y girarlo sobre ese eje.
	rotate_world("Hips", 90.0)
	rotate_world_axis("Hips", Vector3.BACK, roll)
	# Dirección hacia la que mira el personaje (y apunta con las manos).
	var look := Quaternion(Vector3.BACK, deg_to_rad(roll)) * Vector3.DOWN
	if supine:
		# Boca arriba: torso algo incorporado y mentón al pecho para mirar hacia los pies.
		rotate_world("Spine", -LYING_SUPINE_CURL * 0.45)
		rotate_world("Spine1", -LYING_SUPINE_CURL * 0.25 + breath)
		rotate_world("Spine2", -LYING_SUPINE_CURL * 0.15)
		rotate_world("Neck", -22.0)
		rotate_world("Head", -14.0)
	else:
		# De lado: la cabeza se despega un poco del piso y el torso queda recto.
		rotate_world_axis("Spine1", Vector3.BACK, -signf(roll) * LYING_SIDE_TORSO_LIFT + breath)
		rotate_world_axis("Neck", Vector3.BACK, -signf(roll) * 14.0)
		rotate_world_axis("Head", Vector3.BACK, -signf(roll) * 8.0)
	if crawling:
		# Contrapeso del torso cuando se recoge una pierna para el siguiente apoyo.
		rotate_world_axis("Spine1", Vector3.UP, 5.0 * effort)
		rotate_world_axis("Spine2", Vector3.BACK, 3.0 * effort)
		rotate_world_axis("Neck", Vector3.UP, -4.0 * effort)
	# Apoyar en el piso: la cadera del lado de abajo queda a LYING_HIP_CLEARANCE.
	var down_side := "Right" if roll > 0.0 else "Left"
	var support_y: float = world_pos(down_side + "UpLeg").y if not supine else (world_pos("LeftUpLeg").y + world_pos("RightUpLeg").y) * 0.5
	var hips_target := LYING_SUPINE_HIP_CLEARANCE if supine else LYING_HIP_CLEARANCE
	skeleton.set_bone_pose_position(hips, skeleton.get_bone_pose_position(hips) + skeleton.global_basis.inverse() * Vector3(0.0, hips_target - support_y, 0.0))
	if crawling:
		var sway := Vector3(0.018 * effort, 0.022 * push, 0.0) if supine else Vector3(0.0, 0.015 * push, 0.022 * effort)
		skeleton.set_bone_pose_position(hips, skeleton.get_bone_pose_position(hips) + skeleton.global_basis.inverse() * sway)
	var shoulders := (world_pos("LeftArm") + world_pos("RightArm")) * 0.5
	var aim: Vector3
	if supine:
		aim = shoulders + Vector3(0.0, LYING_AIM_HEIGHT_SUPINE, -LYING_AIM_REACH_SUPINE)
	else:
		aim = shoulders + look * LYING_AIM_REACH + Vector3(0.0, 0.0, 0.06)
	for side in ["Left", "Right"]:
		var side_sign := 1.0 if side == "Left" else -1.0
		var hip_joint := world_pos(side + "UpLeg")
		var leg_length := hip_joint.distance_to(world_pos(side + "Leg")) + world_pos(side + "Leg").distance_to(world_pos(side + "Foot"))
		var foot: Vector3
		var knee_pole: Vector3
		# Medio ciclo de apoyo y medio de recobro, en oposición entre ambos pies.
		var stride := side_sign * cos(phase) if crawling else 0.0
		var recovery := maxf(0.0, -side_sign * effort)
		if supine:
			# Al rotar 180 grados, la izquierda anatómica queda en -X del rig.
			var extension := 0.73 if crawling else 0.91
			foot = Vector3(-side_sign * 0.155, 0.078 + 0.065 * recovery, hip_joint.z - leg_length * extension - 0.17 * stride)
			knee_pole = Vector3(-side_sign * 0.12, 1.0, 0.0)
		elif side == down_side:
			# Pierna de abajo estirada.
			foot = Vector3(hip_joint.x, 0.12, hip_joint.z - leg_length * 0.96)
			knee_pole = look
		else:
			# Pierna de arriba flexionada, con la rodilla hacia el pecho y el pie apoyado por detrás.
			foot = Vector3(hip_joint.x + look.x * 0.10, 0.10, hip_joint.z - leg_length * 0.78)
			knee_pole = look + Vector3(0.0, 0.0, 0.3)
		if crawling and not supine:
			foot += look * (0.135 * stride) + Vector3(0.0, 0.045 * recovery, 0.07 * (1.0 - stride))
		solve_limb(side + "UpLeg", side + "Leg", side + "Foot", foot, knee_pole)
		# Cada mano sigue su hombro, también en decúbito supino.
		var hand: Vector3
		var elbow_pole: Vector3
		if supine:
			# Recoger la mano al levantar la rodilla de ese mismo lado.
			var tuck := 0.5 * (1.0 - stride) if crawling else 0.0
			hand = aim + Vector3(-side_sign * 0.135, 0.05 * tuck, 0.095 * tuck)
			elbow_pole = Vector3(-side_sign, -0.8, 0.0).normalized()
		else:
			hand = aim + Vector3(0.0, 0.07 if side != down_side else -0.07, 0.025 * side_sign)
			if crawling:
				hand += look * (-0.055 + 0.055 * stride) + Vector3.UP * (0.04 * recovery)
			elbow_pole = Vector3(0.0, -0.32, -0.9).normalized()
		solve_limb(side + "Arm", side + "ForeArm", side + "Hand", hand, elbow_pole)
		# Alinear los dedos con la mirada, sin que vuelvan a cruzarse al doblar el codo.
		var fingers := world_pos(side + "Hand").direction_to(world_pos(side + "HandMiddle3"))
		var pointing := Vector3(-0.1 * side_sign, 0.24, -1.0).normalized() if supine else look
		set_world_rotation(side + "Hand", (Quaternion(fingers, pointing) * world_rotation(side + "Hand")).normalized())
		# Pies: boca arriba con los dedos hacia arriba; de lado, empeine estirado y girado con el cuerpo.
		var foot_turn := Quaternion(Vector3.RIGHT, deg_to_rad(-80.0)) if supine else Quaternion(Vector3.BACK, deg_to_rad(roll)) * Quaternion(Vector3.RIGHT, deg_to_rad(PRONE_FOOT_PLANTAR_DEGREES))
		set_world_rotation(side + "Foot", (foot_turn * base_rotations[side + "Foot"]).normalized())

# --- Agarre y subida de bordes ---
# Medidas en unidades del rig, que coinciden con el espacio local del jugador (escala x2). Deben coincidir
# con player.gd: la cara superior del borde queda a LEDGE_TOP sobre los pies (LEDGE_HANG_DEPTH) y la pared
# a LEDGE_BODY_RADIUS delante del cuerpo (radio del cilindro 0.5 + LEDGE_CLEARANCE / 2).
const SHIMMY_STRIDE := preload("res://scripts/player/ledge_traversal.gd").SHIMMY_STRIDE
const LEDGE_TOP := 1.88
const LEDGE_BODY_RADIUS := 0.5225
# Las poses se escriben con la pared a LEDGE_WALL_Z del modelo (pecho casi contra ella); el modelo se
# adelanta LEDGE_MODEL_SHIFT respecto al cilindro, que es más ancho que el cuerpo.
const LEDGE_WALL_Z := 0.1625
const LEDGE_MODEL_SHIFT := Vector3(0.0, 0.0, LEDGE_BODY_RADIUS - LEDGE_WALL_Z)
# Recorrido real del cuerpo al subir: de colgar a pararse sobre el borde (y = borde + holgura).
const LEDGE_BODY_TRAVEL := Vector3(0.0, LEDGE_TOP + 0.0225, 2.0 * LEDGE_BODY_RADIUS)
# Destino final en el marco de las poses (el de la pared a LEDGE_WALL_Z).
const LEDGE_CLIMB_OFFSET := LEDGE_BODY_TRAVEL - LEDGE_MODEL_SHIFT

func pose_track(times: Array, keys: Array, p: float) -> Vector3:
	# Spline Hermite con tangentes nulas en los extremos.
	var n := times.size()
	if p <= times[0]:
		return keys[0]
	if p >= times[n - 1]:
		return keys[n - 1]
	var i := 0
	while p > float(times[i + 1]):
		i += 1
	var t0: float = times[i]
	var span: float = float(times[i + 1]) - t0
	var u := (p - t0) / span
	var m0: Vector3 = Vector3.ZERO if i == 0 else (keys[i + 1] - keys[i - 1]) / (float(times[i + 1]) - float(times[i - 1])) * span
	var m1: Vector3 = Vector3.ZERO if i + 1 == n - 1 else (keys[i + 2] - keys[i]) / (float(times[i + 2]) - float(times[i])) * span
	var u2 := u * u
	var u3 := u2 * u
	return (2.0 * u3 - 3.0 * u2 + 1.0) * keys[i] + (u3 - 2.0 * u2 + u) * m0 + (-2.0 * u3 + 3.0 * u2) * keys[i + 1] + (u3 - u2) * m1

# Recorrido del cuerpo (CharacterBody) durante la subida, como fracción de LEDGE_CLIMB_OFFSET.
# player.gd mueve el cuerpo con estas mismas curvas; el clip solo guarda lo que sobra respecto a él.
static func ledge_climb_body(p: float) -> Vector3:
	return Vector3(0.0, smoothstep(0.0, 0.8, p), smoothstep(0.45, 1.0, p))

func pose_ledge(kind: String, t: float, duration: float):
	for i in range(skeleton.get_bone_count()):
		skeleton.set_bone_pose_position(i, base_pose[i].origin)
		skeleton.set_bone_pose_rotation(i, base_pose[i].basis.get_rotation_quaternion())
	var p := clampf(t / duration, 0.0, 1.0)
	var cycle := TAU * t / duration
	var hips := skeleton.find_bone("mixamorig_Hips")
	var palm_hand_y := LEDGE_TOP + 0.025
	# Todo se define en el marco del cuerpo colgado y se pasa al del rig restando el recorrido del cuerpo.
	var body := Vector3.ZERO
	var hips_delta := Vector3(0.0, 0.0, -0.02)
	var torso := Vector3(4.0, 0.0, -10.0)
	var feet := {}
	var hands := {}
	var hand_release := {"Left": 0.0, "Right": 0.0}
	var elbow_poles := {}
	var knee_poles := {}
	for side in ["Left", "Right"]:
		var side_sign := 1.0 if side == "Left" else -1.0
		var sway := sin(cycle + (0.0 if side == "Left" else 0.6)) if kind == "ledge_hang" else 0.0
		hands[side] = Vector3(side_sign * 0.17, palm_hand_y, LEDGE_WALL_Z + 0.04)
		# Piernas casi estiradas y pies algo por detrás: las rodillas y las puntas no tocan la pared.
		feet[side] = Vector3(side_sign * 0.11, 0.11, 0.0 + 0.025 * sway)
		elbow_poles[side] = Vector3(side_sign, -0.3, -0.5).normalized()
		knee_poles[side] = Vector3.BACK
	if kind == "ledge_hang":
		hips_delta.z += 0.012 * sin(cycle)
		torso.x += 1.0 * sin(cycle)
	elif kind.begins_with("ledge_shimmy_"):
		# En el rig, +X apunta a la izquierda. El cuerpo ya se desplaza en física.
		var direction := 1.0 if kind.ends_with("_left") else -1.0
		var pull := sin(PI * p)
		var lift := sin(cycle)
		hips_delta += Vector3(-direction * 0.026 * lift, 0.055 * pull + 0.036 * lift * lift, -0.045 * pull)
		torso += Vector3(3.0, 1.0, -3.0) * pull
		rotate_world_axis("Spine2", Vector3.BACK, direction * 5.0 * lift)
		rotate_world_axis("Neck", Vector3.UP, direction * 13.0 * pull)
		for side in ["Left", "Right"]:
			var side_sign := 1.0 if side == "Left" else -1.0
			var start := 0.0 if side_sign == direction else 0.5
			# Una palma queda fija en el mundo mientras la otra se eleva y busca apoyo.
			var reach := smoothstep(start + 0.02, start + 0.48, p)
			var arc := sin(PI * reach)
			hands[side] += Vector3(direction * SHIMMY_STRIDE * (reach - p), 0.055 * arc, -0.048 * arc)
			var step := smoothstep(start, start + 0.5, p)
			var tuck := sin(PI * step)
			feet[side] += Vector3(direction * SHIMMY_STRIDE * (step - p), 0.15 * tuck + 0.045 * pull, -0.09 * tuck)
			knee_poles[side] = Vector3(side_sign * (1.4 * tuck + 0.85 * pull), 0.0, 1.0).normalized()
	elif kind == "ledge_grab":
		# Enganche: llega con las rodillas recogidas y los brazos absorben la caída hasta colgar.
		var g := smoothstep(0.0, 1.0, p)
		hips_delta = Vector3(0.0, 0.05, -0.06).lerp(hips_delta, g) + Vector3(0.0, -0.035 * sin(PI * p), 0.0)
		torso = Vector3(10.0, 2.0, -14.0).lerp(torso, g)
		for side in ["Left", "Right"]:
			var side_sign := 1.0 if side == "Left" else -1.0
			feet[side] = Vector3(side_sign * 0.13, 0.30, -0.04).lerp(feet[side], g)
			# Rodillas abiertas hacia los lados al llegar contra la pared.
			knee_poles[side] = Vector3(side_sign, 0.0, 0.2).normalized().lerp(Vector3.BACK, g).normalized()
	elif kind == "ledge_climb":
		body = ledge_climb_body(p) * LEDGE_BODY_TRAVEL
		var key_times := [0.0, 0.35, 0.55, 0.75, 1.0]
		# Cadera: tracción hasta el pecho en el borde, cuerpo sobre el borde, agachado arriba y de pie.
		hips_delta = pose_track(key_times, [Vector3(0.0, 0.0, -0.02), Vector3(0.0, 0.62, 0.04), Vector3(0.0, 1.08, 0.12), Vector3(0.0, 1.50, 0.40), LEDGE_CLIMB_OFFSET], p)
		# Torso: (Spine, Spine1, Neck). Se inclina sobre el borde al empujar y vuelve a la vertical.
		torso = pose_track(key_times, [torso, Vector3(14.0, 4.0, -14.0), Vector3(40.0, 12.0, -28.0), Vector3(24.0, 8.0, -16.0), Vector3.ZERO], p)
		var final_offset := LEDGE_CLIMB_OFFSET
		feet["Right"] = pose_track([0.0, 0.30, 0.45, 0.53, 0.62, 0.78, 1.0], [feet["Right"], Vector3(-0.12, 0.60, 0.05), Vector3(-0.14, 1.55, 0.04), Vector3(-0.14, LEDGE_TOP + 0.12, 0.05), Vector3(-0.13, LEDGE_TOP + 0.11, 0.26), Vector3(-0.13, LEDGE_TOP + 0.09, 0.50), base_positions["RightFoot"] + final_offset], p)
		feet["Left"] = pose_track([0.0, 0.30, 0.55, 0.70, 0.80, 0.90, 1.0], [feet["Left"], Vector3(0.12, 0.45, 0.05), Vector3(0.12, 0.85, 0.05), Vector3(0.13, 1.75, 0.04), Vector3(0.13, LEDGE_TOP + 0.18, 0.12), Vector3(0.14, LEDGE_TOP + 0.10, 0.48), base_positions["LeftFoot"] + final_offset], p)
		var push := smoothstep(0.30, 0.55, p)
		for side in ["Left", "Right"]:
			var side_sign := 1.0 if side == "Left" else -1.0
			var release := smoothstep(0.62, 0.85, p) if side == "Right" else smoothstep(0.70, 0.92, p)
			hand_release[side] = release
			var final_hand: Vector3 = base_positions[side + "Hand"] + final_offset
			hands[side] = hands[side].lerp(final_hand, release) + Vector3(0.0, 0.12 * sin(PI * release), 0.0)
			var pole: Vector3 = elbow_poles[side].lerp(Vector3(side_sign * 0.4, 0.0, -1.0).normalized(), push)
			elbow_poles[side] = pole.lerp(Vector3(side_sign * 0.35, -1.0, -0.3).normalized(), release).normalized()
			# Rodillas hacia afuera para no atravesar la pared mientras suben los pies.
			var climb_leg := smoothstep(0.15, 0.35, p) * (1.0 - smoothstep(0.85, 1.0, p))
			knee_poles[side] = Vector3.BACK.lerp(Vector3(side_sign, 0.0, 0.1).normalized(), climb_leg).normalized()
	# Del marco de las poses al del rig: adelantar el modelo hacia la pared y descontar lo que ya avanzó el cuerpo.
	body -= LEDGE_MODEL_SHIFT
	skeleton.set_bone_pose_position(hips, base_pose[hips].origin + skeleton.global_basis.inverse() * (hips_delta - body))
	rotate_world("Spine", torso.x)
	rotate_world("Spine1", torso.y)
	rotate_world("Neck", torso.z)
	rotate_world("Head", torso.z * 0.5)
	if kind == "ledge_climb" and p >= 1.0:
		return
	for side in ["Left", "Right"]:
		var side_sign := 1.0 if side == "Left" else -1.0
		solve_limb(side + "UpLeg", side + "Leg", side + "Foot", feet[side] - body, knee_poles[side])
		solve_limb(side + "Arm", side + "ForeArm", side + "Hand", hands[side] - body, elbow_poles[side])
		# Mano apoyada sobre el borde: palma abajo y dedos hacia la pared; al soltar vuelve a la postura base.
		var palm_down: Quaternion = (Quaternion(Vector3.BACK, deg_to_rad(side_sign * 90.0)) * Quaternion(Vector3.RIGHT, deg_to_rad(-90.0)) * base_rotations[side + "Hand"]).normalized()
		set_world_rotation(side + "Hand", palm_down.slerp(world_rotation(side + "Hand"), hand_release[side]))

const Traversal := preload("res://scripts/player/ledge_traversal.gd")
const Beam := preload("res://scripts/player/beam_balance.gd")
const Climb := preload("res://scripts/player/ladder_climb.gd")

func reset_traversal_pose() -> void:
	for i in range(skeleton.get_bone_count()):
		skeleton.set_bone_pose_position(i, base_pose[i].origin)
		skeleton.set_bone_pose_rotation(i, base_pose[i].basis.get_rotation_quaternion())

func move_hips(target: Vector3) -> void:
	var hips := skeleton.find_bone("mixamorig_Hips")
	skeleton.set_bone_pose_position(hips, base_pose[hips].origin + skeleton.global_basis.inverse() * (target - world_pos("Hips")))

func palm(side: String, fingers: Vector3, weight := 1.0) -> void:
	var y := fingers.normalized()
	var z := Vector3.DOWN.slide(y).normalized()
	var hand := side + "Hand"
	set_world_rotation(hand, world_rotation(hand).slerp(Basis(y.cross(z), y, z).get_rotation_quaternion(), weight))

func ladder_fingers(hand: String, grip: float, tension: float) -> void:
	for finger in ["Index", "Middle", "Ring", "Pinky"]:
		for joint in range(1, 4):
			var bone := skeleton.find_bone("mixamorig_" + hand + finger + str(joint))
			if bone < 0:
				continue
			var curl: float = [0.34, 0.62, 0.47][joint - 1]
			var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
			var flex := rest * Quaternion(Vector3.RIGHT, curl * tension)
			skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(flex, grip))

## El reloj retrocede al deslizarse. Las palmas envuelven los cantos exteriores,
## las puntas rozan el frente de los largueros y las rodillas absorben la llegada.
func pose_ladder_slide(t: float) -> void:
	reset_traversal_pose()
	var height := Climb.root_at(t).y
	var available := Climb.Ladder.HEIGHT - height
	var top := 1.0 - smoothstep(0.58, 1.42, available)
	var airborne := smoothstep(Climb.CLEARANCE, 0.50, height)
	var grip := smoothstep(0.055, Climb.GRIP * 0.84, t)
	var settle := smoothstep(0.0, Climb.GRIP, t)
	var rail_front := Climb.DISTANCE - Climb.Ladder.RAIL_SIZE.z * 0.5
	var outer := Climb.Ladder.RAIL_X + Climb.Ladder.RAIL_SIZE.x * 0.5
	var hips := Vector3(0.0, 0.81 + 0.085 * airborne - 0.25 * top, 0.098 + 0.105 * top)
	move_hips(world_pos("Hips").lerp(hips, settle))
	var lean := 14.0 + 21.0 * top + 9.0 * (1.0 - airborne)
	rotate_world("Spine", lean * 0.62 * settle)
	rotate_world("Spine1", lean * 0.38 * settle)
	rotate_world("Neck", (8.0 - 0.48 * lean) * settle)
	rotate_world("Head", 5.0 * settle)
	for side in ["Left", "Right"]:
		var s := 1.0 if side == "Left" else -1.0
		var hand: String = side + "Hand"
		var foot: String = side + "Foot"
		# No buscar el larguero por encima de la plataforma.
		var hand_y := minf(1.31 + s * 0.045 - 0.12 * (1.0 - airborne), available - 0.045)
		var wrist := Vector3(s * (outer - 0.006), hand_y, rail_front - 0.044)
		wrist = base_positions[hand].lerp(wrist, grip)
		rotate_world_axis(side + "Shoulder", Vector3.BACK, -s * top * 12.0 * grip)
		solve_limb(side + "Arm", side + "ForeArm", hand, wrist, Vector3(s * 0.7, -0.8, -0.72))
		var fingers := Vector3(s * 0.26, 0.08, 1.0).normalized()
		var inward := Vector3(-s, 0.0, 0.0).slide(fingers).normalized()
		var grasp := Basis(fingers.cross(inward), fingers, inward).get_rotation_quaternion()
		set_world_rotation(hand, world_rotation(hand).slerp(grasp, grip))
		ladder_fingers(hand, grip, 0.70)

		var ankle := Vector3(s * (Climb.Ladder.RAIL_X - 0.045), 0.091 - Climb.CLEARANCE,
			rail_front - 0.205)
		ankle.y += airborne * (0.105 + 0.026 * s)
		ankle.x *= lerpf(0.65, 1.0, airborne)
		ankle.z -= 0.11 * (1.0 - airborne)
		var plant := smoothstep(0.0, Climb.GRIP * 0.75, t)
		ankle = base_positions[foot].lerp(ankle, plant)
		ankle.y += 0.045 * sin(PI * plant)
		solve_limb(side + "UpLeg", side + "Leg", foot, ankle, Vector3(s * 0.82, 0.0, 1.0))
		var toe := Vector3(0.18 * s, -0.62 + 0.20 * airborne, 0.80).normalized()
		var align := Quaternion(base_rotations[foot] * Vector3.UP, toe)
		set_world_rotation(foot, Quaternion.IDENTITY.slerp(align, plant) * base_rotations[foot])
	ladder_blend_to_idle(smoothstep(0.0, 0.13, t))

## En el espacio del modelo +Z es hacia la escalera y +X es la izquierda.
## La mano y el pie opuestos avanzan dos travesaños mientras el otro par
## permanece fijo. El mismo recorrido, leído al revés, sirve para el descenso.
func pose_ladder(t: float) -> void:
	reset_traversal_pose()
	var rise := Climb.Ladder.SPACING
	var steps := clampf((t - Climb.GRIP) / Climb.STEP, 0.0, Climb.LAST_STEP)
	var k := floori(steps)
	var u := steps - k
	var lead := 1.0 if k % 2 == 0 else -1.0
	var enter := smoothstep(0.0, Climb.GRIP, t)
	var p := clampf((t - Climb.PULL) / (Climb.FINISH - Climb.PULL), 0.0, 1.0)
	var stand := smoothstep(0.64, 1.0, p)
	var hold := enter * (1.0 - stand)
	var reach := cos(PI * steps)
	var sway := -0.043 * sin(PI * steps)
	var brace := smoothstep(Climb.LAST_STEP - 3.0, Climb.LAST_STEP, steps)
	var crouch := smoothstep(Climb.LAST_STEP - 1.0, Climb.LAST_STEP, steps)
	var root := Climb.root_at(t)
	# Descontar el desplazamiento del cilindro para mantener los apoyos en el mundo.
	var origin := Vector3(0.0, root.y - Climb.Ladder.HEIGHT, -root.z)
	var idle_hips := world_pos("Hips")
	var hip := Vector3(sway, 0.934 + 0.023 * sin(PI * u) ** 2 - 0.052 * brace - 0.165 * crouch,
		0.20 + 0.026 * sin(PI * u) ** 2)
	var pitch := 14.0 + 10.0 * brace + 11.0 * crouch
	if p > 0.0:
		var start := Vector3(0, -2.0 * rise + Climb.CLEARANCE, -Climb.DISTANCE)
		hip = pose_track([0.0, 0.22, 0.44, 0.66, 0.86, 1.0], [
			start + hip, Vector3(0.032, 0.254, -0.31), Vector3(0.022, 0.46, -0.11),
			Vector3(-0.044, 0.64, 0.24), Vector3(-0.03, 0.87, 0.60), origin + idle_hips
		], p) - origin
		pitch += 18.0 * sin(PI * smoothstep(0.0, 0.81, p))
	move_hips(idle_hips.lerp(hip, enter))
	rotate_world_axis("Hips", Vector3.UP, 6.0 * reach * hold)
	rotate_world("Spine", pitch * 0.64 * hold)
	rotate_world("Spine1", pitch * 0.36 * hold)
	rotate_world_axis("Spine2", Vector3.UP, -12.0 * reach * hold)
	rotate_world_axis("Spine1", Vector3.BACK, 5.5 * reach * hold)
	rotate_world("Neck", -(pitch * 0.7 + 12.0 * (1.0 - brace)) * hold)
	rotate_world("Head", -6.0 * hold)
	for side in ["Left", "Right"]:
		var s := 1.0 if side == "Left" else -1.0
		var foot: String = side + "Foot"
		var hand: String = side + "Hand"
		var stepping := s == lead
		var stride := smoothstep(0.02, 0.98, u) if stepping else 0.0
		var lift := sin(PI * stride)
		var support := k + (2.0 * stride if stepping else 1.0)
		var ankle := Vector3(s * (0.145 + 0.026 * lift), (support - steps) * rise + 0.091 - Climb.CLEARANCE,
			Climb.DISTANCE - 0.112 - 0.15 * lift)
		# El pie inferior parte del piso, un poco por detrás del primero.
		ankle.z -= 0.25 * (1.0 - smoothstep(0.0, 0.8, support))
		var foot_weight := smoothstep(0.12, Climb.GRIP, t)
		ankle = base_positions[foot].lerp(ankle, foot_weight)
		ankle.y += 0.055 * sin(PI * foot_weight)
		var grab := smoothstep(0.0, 0.88, u)
		var low := mini(k + 5, Climb.Ladder.RUNGS)
		var high := mini(k + 7, Climb.Ladder.RUNGS)
		var bar := minf(k + 6, Climb.Ladder.RUNGS) if stepping else lerpf(low, high, grab)
		var arc := 0.0 if stepping or low == high else sin(PI * grab)
		var wrist := Vector3(s * (0.227 + 0.034 * arc), (bar - steps) * rise + 0.020 - Climb.CLEARANCE,
			Climb.DISTANCE - 0.058 - 0.102 * arc)
		var grip := smoothstep(0.0 if s > 0 else 0.05, 0.36 if s > 0 else Climb.GRIP, t)
		wrist = base_positions[hand].lerp(wrist, grip)
		wrist.x += 0.13 * s * sin(PI * grip)
		if p > 0.0:
			# La derecha pisa la plataforma, la izquierda impulsa y luego la sigue.
			var planted := Vector3(s * 0.145, 0.091 - (1.0 if s > 0 else 2.0) * rise, -0.112)
			var finish: Vector3 = base_positions[foot] + Vector3(0, Climb.CLEARANCE, Climb.LANDING)
			if s < 0:
				ankle = pose_track([0.0, 0.16, 0.31, 0.48, 0.68, 0.84, 1.0], [planted,
					Vector3(-0.16, -0.27, -0.23), Vector3(-0.17, 0.16, -0.15), Vector3(-0.15, 0.12, 0.32),
					Vector3(-0.15, 0.105, 0.32), Vector3(-0.12, 0.19, 0.57), finish], p) - origin
			else:
				ankle = pose_track([0.0, 0.36, 0.46, 0.57, 0.72, 0.86, 1.0], [planted, planted,
					Vector3(0.16, -0.13, -0.21), Vector3(0.16, 0.18, -0.13), Vector3(0.19, 0.18, 0.41), finish, finish], p) - origin
			grip = 1.0 - smoothstep(0.12 if s < 0 else 0.20, 0.58 if s < 0 else 0.70, p)
			wrist = Vector3(s * 0.227, 0.020, -0.058) - origin
			wrist = (base_positions[hand] + hip - idle_hips).lerp(wrist, grip)
			wrist += Vector3(s * 0.13, 0.13, 0.13) * sin(PI * grip)
		var knee := Vector3(s * (0.88 + 0.6 * brace), 0.0, 0.76).lerp(Vector3.BACK, smoothstep(0.25, 0.91, p))
		solve_limb(side + "UpLeg", side + "Leg", foot, ankle, knee)
		var flat := Vector3(0.06 * s, -0.62, 0.78).normalized()
		var align := Quaternion(base_rotations[foot] * Vector3.UP, flat)
		set_world_rotation(foot, Quaternion.IDENTITY.slerp(align, foot_weight * (1.0 - stand)) * base_rotations[foot])
		rotate_world(foot, 12.0 * lift)
		rotate_world_axis(side + "Shoulder", Vector3.BACK, s * grip * (11.0 - 23.0 * brace))
		var elbow := Vector3(s * 0.62, -0.55, -1.0)
		solve_limb(side + "Arm", side + "ForeArm", hand, wrist, elbow)
		palm(side, Vector3(0.0, -0.08, 1.0), grip)
		ladder_fingers(hand, grip, 1.0 - 0.78 * arc)
	ladder_blend_to_idle(smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.88, 1.0, p)))

func ladder_blend_to_idle(blend: float) -> void:
	# En los extremos recuperar el reposo exacto, sin cambiar de golpe los codos.
	if blend < 1.0:
		for i in skeleton.get_bone_count():
			var initial: Quaternion = base_pose[i].basis.get_rotation_quaternion()
			skeleton.set_bone_pose_rotation(i, initial.slerp(skeleton.get_bone_pose_rotation(i), blend))

func pose_beam(walk: bool, p: float) -> void:
	reset_traversal_pose()
	var swing := sin(TAU * p)
	var sway := (0.037 if walk else 0.015) * swing
	var bob := 0.018 * cos(TAU * 2.0 * p) if walk else 0.006 * swing
	move_hips(Vector3(sway, 0.965 - bob, -0.015))
	rotate_world("Spine", 6.0)
	rotate_world_axis("Spine1", Vector3.BACK, -sway * 90.0)
	rotate_world("Head", 6.0)
	for side in ["Left", "Right"]:
		var sign_x := 1.0 if side == "Left" else -1.0
		# La velocidad del apoyo cancela exactamente la traslación del cuerpo.
		var phase := fposmod(p + (0.0 if side == "Left" else 0.5), 1.0)
		var step := 0.105 * sign_x
		var lift := 0.0
		if walk:
			step = Beam.STRIDE * (0.25 - phase)
			if phase > 0.5:
				var u := (phase - 0.5) * 2.0
				step += Beam.STRIDE * smoothstep(0.0, 1.0, u)
				lift = 0.105 * sin(PI * u) ** 2
		var ankle := Vector3(sign_x * 0.042, 0.092 + lift, step - 0.045)
		solve_limb(side+"UpLeg", side+"Leg", side+"Foot", ankle, Vector3(0.14 * sign_x, 0, 1))
		rotate_world_axis(side+"Foot", Vector3.UP, -24.0 if side == "Left" else 7.0)
		var spread := Vector3(sign_x * 0.68, 1.32 + sign_x * (swing * 0.105 + 0.04), 0.11 - 0.30 * step)
		solve_limb(side+"Arm", side+"ForeArm", side+"Hand", spread, Vector3(sign_x * 0.3, -0.55, -1))
		palm(side, Vector3(sign_x, -0.18, 0.38))

## Misma línea de apoyos que pose_beam, con la cadera baja, el torso adelante y pasos más cortos.
func pose_beam_crouch(walk: bool, p: float) -> void:
	reset_traversal_pose()
	var swing := sin(TAU * p)
	var sway := (0.030 if walk else 0.012) * swing
	var bob := 0.014 * cos(TAU * 2.0 * p) if walk else 0.006 * swing
	move_hips(Vector3(sway, 0.56 - bob, -0.13))
	rotate_world("Spine", 24.0)
	rotate_world("Spine1", 12.0)
	rotate_world_axis("Spine1", Vector3.BACK, -sway * 110.0)
	rotate_world("Neck", -14.0)
	rotate_world("Head", -12.0)
	for side in ["Left", "Right"]:
		var sign_x := 1.0 if side == "Left" else -1.0
		var phase := fposmod(p + (0.0 if side == "Left" else 0.5), 1.0)
		var step := 0.13 * sign_x
		var lift := 0.0
		if walk:
			step = Beam.CROUCH_STRIDE * (0.25 - phase)
			if phase > 0.5:
				var u := (phase - 0.5) * 2.0
				step += Beam.CROUCH_STRIDE * smoothstep(0.0, 1.0, u)
				lift = 0.075 * sin(PI * u) ** 2
		var ankle := Vector3(sign_x * 0.042, 0.092 + lift, step - Beam.ANKLE_BIAS)
		solve_limb(side+"UpLeg", side+"Leg", side+"Foot", ankle, Vector3(0.30 * sign_x, 0, 1))
		rotate_world_axis(side+"Foot", Vector3.UP, -24.0 if side == "Left" else 7.0)
		# Brazos abiertos y bajos, un poco por delante del pecho.
		var spread := Vector3(sign_x * 0.60, 0.80 + sign_x * (swing * 0.085 + 0.03), 0.30 - 0.30 * step)
		solve_limb(side+"Arm", side+"ForeArm", side+"Hand", spread, Vector3(sign_x * 0.4, -0.5, -1))
		palm(side, Vector3(sign_x, -0.12, 0.45))

# Apoyo lateral. En el marco del labio (+Z hacia el destino) los pies suben
# antes de pasar la barra. El gesto de tracción parte de la pose de agarre.
func pose_vault(kind: String, p: float) -> void:
	reset_traversal_pose()
	var hanging := kind == "vault_hang"
	var start: Vector3 = Traversal.VAULT_START[kind]
	var height_delta := 1.0 + start.y
	var on_top := kind.begins_with("vault_box_")
	var finish := Traversal.BOX_END if on_top else Traversal.VAULT_END
	var root_motion := Traversal.vault_root(start, finish, p, hanging, on_top)
	# Mantener el apoyo lateral de la valla, frenar sobre la superficie y cargar
	# el peso en el pie derecho mientras se recoge el izquierdo.
	var plant := smoothstep(0.62, 0.92, p) if on_top else 0.0
	var stand := smoothstep(0.84, 1.0, p) if on_top else 0.0
	var times := [0.0, 0.22, 0.41, 0.56, 0.69, 0.84, 1.0]
	var initial := Vector3(0, -0.864, -0.185) if hanging else start + world_pos("Hips")
	var gather := Vector3(0, -0.46, -0.18) if hanging else Vector3(0, -0.075 + height_delta * 0.78, -0.44)
	var hips := pose_track(times, [initial, gather, Vector3(-0.04, 0.04 if hanging else 0.04 + height_delta * 0.21, -0.20),
		Vector3(-0.08, 0.33, -0.085), Vector3(-0.07, 0.52, 0.14),
		Vector3(-0.04, 0.76, 0.47), Vector3(0, 0.88, 0.80)], p)
	var lean := pose_track(times, [Vector3(4, 0, 0), Vector3(18 if hanging else 33 + height_delta * 38, 0, 0),
		Vector3(42, -12, 6), Vector3(49, -24, 21), Vector3(34, -30, 27),
		Vector3(20, -13, 13), Vector3(9, 0, 0)], p)
	if on_top:
		var settle := Vector3(-0.055, 0.80, 0.47)
		hips = hips.lerp(settle, plant).lerp(world_pos("Hips") + finish, stand)
		lean = lean.lerp(Vector3(23, -4, 3), plant).lerp(Vector3.ZERO, stand)
	move_hips(hips - root_motion)
	rotate_world_axis("Hips", Vector3.UP, lean.y)
	rotate_world("Spine", lean.x * 0.72)
	rotate_world("Spine1", lean.x * 0.28)
	rotate_world_axis("Spine", Vector3.BACK, -lean.z)
	rotate_world("Neck", -lean.x * 0.52)
	rotate_world_axis("Head", Vector3.UP, -lean.y * 0.6)
	for side in ["Left", "Right"]:
		var left: bool = side == "Left"
		var sx := 1.0 if left else -1.0
		var first := Vector3(sx * 0.11, -1.77, -0.1625) if hanging else start + Vector3(sx * 0.115, 0.09, sx * 0.12)
		var foot := pose_track(times, [first, Vector3(sx * 0.13, -1.34 if hanging else start.y + 0.105, -0.36 if hanging else -0.58),
			Vector3(-0.07 + sx * 0.17, (-0.69 if left else -0.50) + (0.0 if hanging else height_delta * 0.51), -0.45),
			Vector3(-0.30 + sx * 0.12, -0.13 if left else 0.18, -0.34 if left else -0.15),
			Vector3(-0.45 + sx * 0.12, 0.27 if left else 0.39, 0.045 if left else 0.40),
			Vector3(-0.26 + sx * 0.075, 0.32 if left else 0.36, 0.40 if left else 0.82),
			Vector3(sx * 0.12, 0.26 if left else 0.16, 0.48 if left else 0.97)], p)
		if on_top:
			# En el escalón de 35 cm se recogen las piernas antes de tocar el piso.
			foot.y = maxf(foot.y, start.y + 0.10 + 0.19 * smoothstep(0.21, 0.39, p))
			var ankle := Vector3(0.13, 0.095, 0.43) if left else Vector3(-0.13, 0.092, 0.60)
			var contact_phase := smoothstep(0.71, 0.94, p) if left else smoothstep(0.62, 0.82, p)
			foot = foot.lerp(ankle, contact_phase)
		var tuck := smoothstep(0.24, 0.50, p) * (1.0 - smoothstep(0.67 if on_top else 0.73, 0.88 if on_top else 1.0, p))
		var knee := Vector3.BACK.lerp(Vector3(-0.90, 0.55, 0.28), tuck)
		solve_limb(side+"UpLeg", side+"Leg", side+"Foot", foot - root_motion, knee)
		var flat := world_rotation(side+"Foot")
		rotate_world(side+"Foot", 24.0 * tuck)
		if on_top:
			set_world_rotation(side+"Foot", world_rotation(side+"Foot").slerp(flat, plant))
		var contact := 1.0 if hanging else smoothstep(0.0, 0.27, p)
		var release := smoothstep(0.57, 0.83, p) if left else smoothstep(0.35, 0.63, p)
		var grip := Vector3(sx * 0.20, 0.035, 0.02)
		var start_hand := start + Vector3(sx * 0.22, 0.91, 0.08)
		var wind := hips + Vector3(sx * 0.44, 0.22 if left else 0.43, -0.20 if left else 0.31)
		wind.y -= 0.20 * smoothstep(0.77, 1.0, p)
		if on_top:
			wind = wind.lerp(base_positions[side+"Hand"] + finish, smoothstep(0.74, 1.0, p))
		var hand := start_hand.lerp(grip, contact).lerp(wind, release)
		var pole := Vector3(sx, -0.25, -0.85)
		solve_limb(side+"Arm", side+"ForeArm", side+"Hand", hand - root_motion, pole)
		palm(side, Vector3(0.12 * sx, 0, 1), contact * (1.0 - release))

# Alargar la zancada evita una cadencia apurada a la misma velocidad.
const TURNED_WALK_STRETCH := 1.12
# En el paso lateral la cadera gira solo una parte y los pies cruzan de lado.
const STRAFE_HIPS_YAW := 42.0
const STRAFE_FOOT_YAW := 50.0

# El rig mira a +Z y su izquierda es +X. Al retroceder se invierte la
# zancada, por lo que también se invierte el giro que produce cada diagonal.
func pose_diagonal(kind: String, t: float, duration: float):
	var gait := kind.get_slice("_diagonal_", 0)
	var yaw := 45.0 if kind.ends_with("_left") else -45.0
	if gait.ends_with("_backwards"):
		yaw = -yaw
	pose_turned_gait(gait, t, duration, yaw, yaw, yaw, 0.50)

func pose_strafe(kind: String, t: float, duration: float):
	var side := 1.0 if kind.ends_with("_left") else -1.0
	var gait := "running" if kind.begins_with("running") else "walking"
	pose_turned_gait(gait, t, duration, side * 90.0, side * STRAFE_HIPS_YAW, side * STRAFE_FOOT_YAW, 0.70)

# Gira el recorrido de los apoyos, la pelvis y las puntas por separado.
# La trayectoria se toma del antepié para que no patine al levantar el talón.
func pose_turned_gait(gait: String, t: float, duration: float, path_yaw: float, hips_yaw: float, foot_yaw: float, chest_unwind: float):
	pose(gait, t, duration)
	var stretch := TURNED_WALK_STRETCH if gait.begins_with("walking") else 1.0
	var path := Quaternion(Vector3.UP, deg_to_rad(path_yaw))
	var foot_turn := Quaternion(Vector3.UP, deg_to_rad(foot_yaw))
	var ankles := {}
	var rotations := {}
	for side in ["Left", "Right"]:
		var toe := world_pos(side + "ToeBase")
		var ankle_offset := world_pos(side + "Foot") - toe
		toe.z *= stretch
		ankles[side] = path * toe + foot_turn * ankle_offset
		rotations[side] = foot_turn * world_rotation(side + "Foot")
	var hips := skeleton.find_bone("mixamorig_Hips")
	var offset := path * world_pos("Hips")
	# La zancada más abierta necesita la cadera algo más baja.
	offset.y -= 0.025 if stretch > 1.0 else 0.0
	skeleton.set_bone_pose_position(hips, skeleton.to_local(offset))
	rotate_world_axis("Hips", Vector3.UP, hips_yaw)
	# Los hombros acompañan parte del paso y la mirada sigue al frente.
	rotate_world_axis("Spine", Vector3.UP, -hips_yaw * chest_unwind * 0.3)
	rotate_world_axis("Spine1", Vector3.UP, -hips_yaw * chest_unwind * 0.4)
	rotate_world_axis("Spine2", Vector3.UP, -hips_yaw * chest_unwind * 0.3)
	rotate_world_axis("Neck", Vector3.UP, -hips_yaw * (1.0 - chest_unwind) * 0.6)
	rotate_world_axis("Head", Vector3.UP, -hips_yaw * (1.0 - chest_unwind) * 0.4)
	var knee := Quaternion(Vector3.UP, deg_to_rad((hips_yaw + foot_yaw) * 0.5)) * Vector3.BACK
	for side in ["Left", "Right"]:
		solve_limb(side + "UpLeg", side + "Leg", side + "Foot", ankles[side], knee)
		set_world_rotation(side + "Foot", rotations[side])

const MOVING_CHARGE_BASE_GAITS := {
	"jump_charge_walk": "walking",
	"jump_charge_run": "running",
	"jump_charge_walk_backwards": "walking_backwards",
	"jump_charge_run_backwards": "running_backwards",
	"jump_charge_strafe_left": "strafe_left",
	"jump_charge_strafe_right": "strafe_right",
}

func pose_moving_jump_charge(kind: String, t: float, duration: float):
	var base_gait: String = MOVING_CHARGE_BASE_GAITS[kind]
	var is_run := kind in ["jump_charge_run", "jump_charge_run_backwards"]
	var is_back := kind.ends_with("_backwards")
	pose(base_gait, t, duration)
	var foot_targets := {}
	for side in ["Left", "Right"]:
		foot_targets[side] = world_pos(side + "Foot")
	var hips_index := skeleton.find_bone("mixamorig_Hips")
	var hip_drop := -0.22 if is_run else -0.19
	skeleton.set_bone_pose_position(hips_index, skeleton.get_bone_pose_position(hips_index) + skeleton.global_basis.inverse() * Vector3(0.0, hip_drop, -0.04))
	rotate_world("Spine", 18.0 if is_back else (28.0 if is_run else 22.0))
	rotate_world("Spine1", 6.0 if is_back else (10.0 if is_run else 8.0))
	rotate_world("Neck", -12.0 if is_back else (-20.0 if is_run else -16.0))
	rotate_world("Head", -6.0 if is_back else (-10.0 if is_run else -8.0))
	var cycle := TAU * t / duration
	for side in ["Left", "Right"]:
		var side_sign := 1.0 if side == "Left" else -1.0
		var foot_target: Vector3 = foot_targets[side]
		foot_target.y = maxf(foot_target.y, base_positions[side + "Foot"].y)
		solve_limb(side + "UpLeg", side + "Leg", side + "Foot", foot_target, Vector3.BACK)
		var sway := sin(cycle + (0.0 if side == "Left" else PI))
		var shoulder := world_pos(side + "Arm")
		var hand := shoulder + Vector3(side_sign * 0.08, -0.32 + 0.02 * sway, -0.40 + 0.05 * sway)
		solve_limb(side + "Arm", side + "ForeArm", side + "Hand", hand, Vector3(side_sign * 0.35, 0.5, -0.6).normalized())

func pose_running_jump(lead_side: String, t: float, duration: float):
	for i in range(skeleton.get_bone_count()):
		skeleton.set_bone_pose_position(i, base_pose[i].origin)
		skeleton.set_bone_pose_rotation(i, base_pose[i].basis.get_rotation_quaternion())
	var p := clampf(t / duration, 0.0, 1.0)
	var stride := smoothstep(0.0, 0.45, p)
	var settle := smoothstep(0.55, 1.0, p)
	var hips_index := skeleton.find_bone("mixamorig_Hips")
	var hips_delta := Vector3(0.0, -0.05 + 0.04 * sin(PI * p), 0.02)
	skeleton.set_bone_pose_position(hips_index, base_pose[hips_index].origin + skeleton.global_basis.inverse() * hips_delta)
	rotate_world("Spine", 15.0 + 3.0 * sin(PI * p))
	rotate_world("Spine1", 5.0)
	rotate_world("Neck", -11.0)
	rotate_world("Head", -5.0)
	for side: String in ["Left", "Right"]:
		var side_sign := 1.0 if side == "Left" else -1.0
		var is_lead: bool = side == lead_side
		var foot_y_base: float = base_positions[side + "Foot"].y
		var foot: Vector3
		if is_lead:
			var foot_z := lerpf(-0.08, 0.36, stride) - 0.06 * settle
			var foot_y := foot_y_base + 0.06 + 0.20 * sin(PI * p) * (1.0 - 0.45 * settle)
			foot = Vector3(side_sign * 0.14, foot_y, foot_z)
		else:
			var foot_z := lerpf(-0.22, -0.32, smoothstep(0.0, 0.35, p)) + 0.18 * settle
			var foot_y := foot_y_base + 0.04 + 0.18 * sin(PI * p)
			foot = Vector3(side_sign * 0.14, foot_y, foot_z)
		solve_limb(side + "UpLeg", side + "Leg", side + "Foot", foot, Vector3.BACK)
		var swing := 1.0 if not is_lead else -1.0
		var shoulder := world_pos(side + "Arm")
		var hand_z := swing * (0.28 * stride - 0.06 * settle)
		var hand_y := -0.24 + (0.08 * stride if swing > 0.0 else -0.04 * stride)
		var hand := shoulder + Vector3(side_sign * 0.06, hand_y, hand_z)
		solve_limb(side + "Arm", side + "ForeArm", side + "Hand", hand, Vector3(side_sign * 0.35, -0.45, -0.75).normalized())

func pose_ledge_reach(t: float, duration: float) -> void:
	# Conserva la cadera y las piernas de la caída; el gesto sale del torso y los brazos.
	pose("fall", 0.0, 1.2)
	var p := clampf(t / duration, 0.0, 1.0)
	var stretch := smoothstep(0.0, 0.30, p) * (1.0 - smoothstep(0.46, 1.0, p))
	rotate_world("Spine2", 5.0 * stretch)
	rotate_world("Head", -8.0 * stretch)
	for side in ["Left", "Right"]:
		var side_sign := 1.0 if side == "Left" else -1.0
		var delay := 0.06 if side == "Left" else 0.0
		var reach := smoothstep(delay, 0.31 + delay, p) * (1.0 - smoothstep(0.45 + delay, 1.0, p))
		if reach <= 0.0:
			continue
		var hand := world_pos(side + "Hand")
		var target := world_pos(side + "Arm") + Vector3(side_sign * 0.07, 0.45, 0.34)
		var elbow_pole := Vector3(side_sign * 0.7, -0.4, -0.35).normalized()
		solve_limb(side + "Arm", side + "ForeArm", side + "Hand", hand.lerp(target, reach), elbow_pole)

# El arco vertical lo hace CharacterBody3D. El rig prepara el impulso, recoge el
# pie de apoyo y extiende el otro para recibir el peso mirando siempre al frente.
func pose_dodge(kind: String, p: float) -> void:
	# En el rig, +X es la izquierda del personaje y +Z es su frente.
	var back := kind.begins_with("dodge_back")
	var forward := kind.begins_with("dodge_forward")
	var lateral := 1.0 if kind.ends_with("_left") else (-1.0 if kind.ends_with("_right") else 0.0)
	var diagonal := (back or forward) and lateral != 0.0
	var lead_side := lateral
	if diagonal:
		lateral *= 0.7
	var push := 1.0 - smoothstep(0.0, 0.48, p)
	var flight := sin(PI * p)
	var land := smoothstep(0.60, 1.0, p)
	var hips := skeleton.find_bone("mixamorig_Hips")
	var offset := Vector3(lateral * (0.065 * push - 0.035 * land), -0.10 - 0.06 * (push + land), 0.0)
	skeleton.set_bone_pose_position(hips, base_pose[hips].origin + skeleton.global_basis.inverse() * offset)
	var bank := lateral * (-20.0 * push - 12.0 * flight + 9.0 * land)
	var pitch := (-12.0 * push + 15.0 * land) if back else 12.0
	if forward:
		# Se impulsa inclinado hacia delante y se endereza al recibir el peso.
		pitch = 24.0 * push + 14.0 * flight - 4.0 * land
	if diagonal:
		pitch = lerpf(12.0, pitch, 0.7)
	rotate_world("Spine", pitch)
	rotate_world_axis("Spine", Vector3.BACK, bank)
	rotate_world_axis("Neck", Vector3.BACK, -0.8 * bank)
	rotate_world("Neck", -0.75 * pitch)
	for side in ["Left", "Right"]:
		var sx := 1.0 if side == "Left" else -1.0
		var lead: bool = side == "Right" if lead_side == 0.0 else sx == lead_side
		var reach := (0.12 + 0.28 * smoothstep(0.05, 0.78, p)) if lead else (0.32 - 0.18 * land)
		var lift := 0.18 * flight * (1.0 - p) if lead else 0.16 * flight * p
		var foot := Vector3(sx * reach, BOUND_FLOOR + lift, 0.13 if lead else -0.12)
		var arm := Vector3(sx * (0.08 + 0.18 * flight), -0.32, 0.29 if not lead else -0.13)
		if diagonal:
			# Abre el pie del lado al que va, en la línea del desplazamiento, y el
			# otro empuja desde el extremo opuesto.
			var ahead := 1.0 if forward else -1.0
			foot.x = sx * (0.12 + (reach - 0.12) * (0.72 if lead else 0.45))
			foot.z = ahead * (reach * 0.72 if lead else -reach * 0.72)
			arm = arm.lerp(Vector3(sx * 0.14, -0.25 + 0.14 * flight, (-0.16 if lead else 0.26) if forward else (0.34 if lead else 0.18)), 0.5)
		elif back:
			foot.x = sx * 0.16
			foot.z = -reach if lead else reach
			arm = Vector3(sx * 0.13, -0.23 + 0.16 * flight, 0.34 if lead else 0.18)
		elif forward:
			# El pie derecho se adelanta a recibir; el izquierdo empuja desde atrás.
			foot.x = sx * 0.14
			foot.z = reach if lead else -reach
			arm = Vector3(sx * 0.14, -0.26 + 0.12 * flight, -0.16 if lead else 0.26)
		solve_limb(side + "UpLeg", side + "Leg", side + "Foot", foot, Vector3(sx * 0.24, 0.0, 1.0))
		solve_limb(side + "Arm", side + "ForeArm", side + "Hand", world_pos(side + "Arm") + arm, Vector3(sx * 0.45, -0.6, -0.7))

# Esquiva lateral en carrera: un salto abierto. La pierna de atrás queda estirada
# tras el impulso, la rodilla que guía sube hacia fuera y los brazos se abren.
func pose_dodge_run(kind: String, p: float) -> void:
	# En el rig, +X es la izquierda del personaje y +Z es su frente.
	var lateral := 1.0 if kind.ends_with("_left") else -1.0
	var air := smoothstep(0.0, 0.30, p) * (1.0 - smoothstep(0.66, 1.0, p))
	var land := smoothstep(0.66, 1.0, p)
	var hips := skeleton.find_bone("mixamorig_Hips")
	var offset := Vector3(lateral * 0.04 * air, -0.07 - 0.07 * land, 0.0)
	skeleton.set_bone_pose_position(hips, base_pose[hips].origin + skeleton.global_basis.inverse() * offset)
	# La cadera se vuelca hacia el salto y el pecho se endereza para seguir mirando al frente.
	var bank := lateral * (-16.0 * air + 6.0 * land)
	rotate_world_axis("Hips", Vector3.BACK, bank)
	rotate_world_axis("Spine", Vector3.BACK, -0.45 * bank)
	var pitch := 14.0 + 8.0 * air
	rotate_world("Spine", pitch)
	rotate_world_axis("Spine1", Vector3.UP, 14.0 * lateral * air)
	rotate_world_axis("Neck", Vector3.UP, -14.0 * lateral * air)
	rotate_world_axis("Neck", Vector3.BACK, -0.55 * bank)
	rotate_world("Neck", -0.7 * pitch)
	for side in ["Left", "Right"]:
		var sx := 1.0 if side == "Left" else -1.0
		var lead := sx == lateral
		var ground := Vector3(sx * (0.28 if lead else 0.20), BOUND_FLOOR, 0.10 if lead else -0.14)
		var flight := Vector3(sx * 0.42, 0.50, 0.24) if lead else Vector3(sx * 0.60, 0.20, -0.20)
		var foot := ground.lerp(flight, air)
		var knee := Vector3(sx * (0.65 if lead else 0.25), 0.0, 1.0)
		solve_limb(side + "UpLeg", side + "Leg", side + "Foot", foot, knee)
		# La punta del pie de impulso queda caída.
		if not lead:
			rotate_world(side + "Foot", 30.0 * air)
		var rest := Vector3(sx * 0.14, -0.34, 0.16 if lead else -0.04)
		var spread := Vector3(sx * 0.40, -0.06, 0.20) if lead else Vector3(sx * 0.36, -0.14, -0.22)
		solve_limb(side + "Arm", side + "ForeArm", side + "Hand", world_pos(side + "Arm") + rest.lerp(spread, air), Vector3(sx * 0.45, -0.6, -0.7))

# +X del rig es la izquierda. En apoyo la suela queda a 0,5 m del eje,
# y el tobillo retrocede a la velocidad de avance (3 m por ciclo).
func pose_wall_run(kind: String, phase: float) -> void:
	var wall := 1.0 if kind == "wall_run_left" else -1.0
	var hips := skeleton.find_bone("mixamorig_Hips")
	var sway := cos(TAU * phase * 2.0)
	var offset := Vector3(-wall * (0.025 + 0.018 * sway), -0.07 - 0.024 * sway, 0.0)
	skeleton.set_bone_pose_position(hips, base_pose[hips].origin + skeleton.global_basis.inverse() * offset)
	rotate_world_axis("Hips", Vector3.BACK, wall * 37.0)
	rotate_world_axis("Spine", Vector3.BACK, -wall * 17.0)
	rotate_world("Spine", 14.0)
	rotate_world_axis("Spine1", Vector3.UP, 10.0 * wall * sin(TAU * phase))
	rotate_world_axis("Neck", Vector3.BACK, -wall * 15.0)
	rotate_world("Neck", -11.0)
	for side in ["Left", "Right"]:
		var sx := 1.0 if side == "Left" else -1.0
		var inside := sx == wall
		var p := fposmod(phase + (0.0 if inside else 0.5), 1.0)
		var swing := sin(TAU * p)
		var lift := 1.0 - smoothstep(0.10, 0.46, absf(p - 0.5))
		var foot := Vector3(wall * (0.402 - lift * (0.24 if inside else 0.35)),
				(0.58 if inside else 0.45) + lift * (0.22 - 0.12 * swing), -0.48 * swing)
		var pole := Vector3(sx * 0.32, 0.25 if inside else -0.38, 1.0)
		solve_limb(side + "UpLeg", side + "Leg", side + "Foot", foot, pole)
		rotate_world_axis(side + "Foot", Vector3.BACK, wall * (83.0 - 47.0 * lift))
		rotate_world(side + "Foot", 24.0 * lift * maxf(swing, 0.0))

		# El brazo interior roza la pared. El exterior equilibra la zancada.
		var shoulder := world_pos(side + "Arm")
		var hand := shoulder + Vector3(sx * 0.24, -0.22 + 0.16 * swing, 0.15 + 0.32 * swing)
		if inside:
			hand = Vector3(wall * (0.345 + 0.02 * swing), shoulder.y + 0.06 * swing, shoulder.z + 0.22 + 0.16 * swing)
		solve_limb(side + "Arm", side + "ForeArm", side + "Hand", hand, Vector3(sx * 0.32, -0.72, -0.85))

func pose_wall_jump(kind: String, t: float, duration: float) -> void:
	pose("fall", 0.0, 1.2)
	# En el rig, +X es izquierda y +Z es hacia delante.
	var wall: Vector3 = {
		"wall_jump_left": Vector3.RIGHT,
		"wall_jump_right": Vector3.LEFT,
		"wall_jump_front": Vector3.BACK,
		"wall_jump_back": Vector3.FORWARD,
	}[kind]
	var p := clampf(t / duration, 0.0, 1.0)
	var contact := 1.0 - smoothstep(0.12, 0.48, p)
	var flight := smoothstep(0.14, 0.36, p) * (1.0 - smoothstep(0.55, 1.0, p))
	var lean := 9.0 * contact - 15.0 * flight
	rotate_world_axis("Spine", Vector3.UP.cross(wall), lean)
	rotate_world_axis("Head", Vector3.UP.cross(wall), -lean * 0.35)

	for side in ["Left", "Right"]:
		var sign_x := 1.0 if side == "Left" else -1.0
		var primary: bool = wall.x * sign_x > 0.0 or (wall.x == 0.0 and side == "Right")
		var foot := world_pos(side + "Foot")
		var plant := Vector3(sign_x * 0.17, 0.46 if primary else 0.30, 0.04)
		plant += wall * (0.39 if primary else 0.20)
		var lift := Vector3(sign_x * 0.20, 0.43 if primary else 0.28, 0.06)
		lift -= wall * (0.22 if primary else 0.32)
		var foot_target := foot.lerp(plant, contact).lerp(lift, flight)
		solve_limb(side + "UpLeg", side + "Leg", side + "Foot", foot_target, Vector3.BACK)

		var shoulder := world_pos(side + "Arm")
		var hand := world_pos(side + "Hand")
		var brace := shoulder + wall * (0.40 if primary else 0.26) + Vector3(sign_x * 0.10, 0.16, 0.05)
		var swing := shoulder - wall * 0.24 + Vector3(sign_x * 0.20, -0.10, 0.25)
		var hand_target := hand.lerp(brace, contact).lerp(swing, flight)
		var elbow_pole := Vector3(sign_x * 0.65, -0.70, -0.30).normalized()
		solve_limb(side + "Arm", side + "ForeArm", side + "Hand", hand_target, elbow_pole)

func pose_hard_landing(t: float, duration: float) -> void:
	pose("crouched", t, 2.4)
	var p := clampf(t / duration, 0.0, 1.0)
	var before_impact := 1.0 - smoothstep(0.0, 0.16, p)
	var compression := smoothstep(0.01, 0.16, p) * (1.0 - smoothstep(0.19, 0.43, p))
	if before_impact <= 0.0 and compression <= 0.0:
		return

	# Flexiona más las rodillas al hundir la cadera, conservando el apoyo de los pies.
	var feet := {"Left": world_pos("LeftFoot"), "Right": world_pos("RightFoot")}
	var hands := {"Left": world_pos("LeftHand"), "Right": world_pos("RightHand")}
	var hips := skeleton.find_bone("mixamorig_Hips")
	var displacement := Vector3(0.0, 0.19 * before_impact - 0.25 * compression, 0.04 * before_impact - 0.03 * compression)
	skeleton.set_bone_pose_position(hips, skeleton.get_bone_pose_position(hips) + skeleton.global_basis.inverse() * displacement)
	rotate_world("Spine", 16.0 * compression - 16.0 * before_impact)
	rotate_world("Neck", -8.0 * compression + 8.0 * before_impact)
	for side in ["Left", "Right"]:
		var sign_x := 1.0 if side == "Left" else -1.0
		solve_limb(side + "UpLeg", side + "Leg", side + "Foot", feet[side], Vector3.BACK)
		var hand: Vector3 = hands[side]
		hand += Vector3(0.10 * sign_x, 0.32, 0.12) * before_impact
		var knee := world_pos(side + "Leg")
		hand = hand.lerp(knee + Vector3(0.08 * sign_x, 0.12, 0.04), compression)
		var elbow_pole := Vector3(0.65 * sign_x, -0.5, -0.35).normalized()
		solve_limb(side + "Arm", side + "ForeArm", side + "Hand", hand, elbow_pole)

func roll_foot_floor_y(side: String) -> float:
	var toe_y := minf(world_pos(side + "ToeBase").y, world_pos(side + "Toe_End").y)
	return minf(world_pos(side + "Foot").y - 0.09, toe_y - 0.01)

func pose_longitudinal_roll(t: float, duration: float, backwards: bool) -> void:
	pose("crouched", 0.0, 2.4)
	var progress := clampf(t / duration, 0.0, 1.0)
	# Al retroceder, la espalda recibe el peso antes que el hombro y las palmas impulsan la salida.
	var p := 1.0 - progress if backwards else progress
	var turn := 360.0 * (p - 0.85 * sin(TAU * p) / TAU)
	var tuck := smoothstep(0.02, 0.33, p) * (1.0 - smoothstep(0.63, 0.96, p))
	var plant := smoothstep(0.12, 0.29, p) * (1.0 - smoothstep(0.40, 0.56, p))
	var leg_tuck := smoothstep(0.10, 0.34, progress) if backwards else 1.0 - smoothstep(0.74, 1.0, p)
	var knees := smoothstep(0.22, 0.45, p) * leg_tuck
	var shoulder := smoothstep(0.22, 0.40, p) * (1.0 - smoothstep(0.44, 0.61, p))
	var center := world_pos("Hips")
	# Redondear la espalda y recoger el mentón al pasar por el hombro izquierdo.
	rotate_world("Spine", 14.0 * tuck)
	rotate_world("Spine1", 12.0 * tuck)
	rotate_world("Spine2", 14.0 * tuck)
	rotate_world("Neck", 54.0 * tuck)
	rotate_world("Head", 25.0 * tuck)
	rotate_world_axis("Spine2", Vector3.BACK, 26.0 * shoulder)
	rotate_world_axis("Neck", Vector3.BACK, 18.0 * shoulder)
	for side in ["Left", "Right"]:
		var sx := 1.0 if side == "Left" else -1.0
		var foot := world_pos(side + "Foot")
		if backwards:
			# Dejar los pies delante de la cadera al sentarse y recogerlos antes de apoyar las manos.
			foot.z += 0.32 * smoothstep(0.0, 0.22, progress) * (1.0 - smoothstep(0.25, 0.50, progress))
		else:
			foot.z -= 0.16 * smoothstep(0.0, 0.23, p)
		foot = foot.lerp(center + Vector3(sx * 0.16, -0.30, -0.06), knees)
		solve_limb(side + "UpLeg", side + "Leg", side + "Foot", foot, Vector3(sx * 0.23 * knees, 0.0, 1.0))
		rotate_world(side + "Foot", 28.0 * knees)
	# El controlador se encarga del avance. Ajustar la altura al apoyo más bajo
	# de los pies, el hombro o la espalda y al empuje de las manos.
	rotate_world("Hips", turn)
	var floor_y := center.y - 0.60 * plant
	for bone in ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head", "HeadTop_End"]:
		floor_y = minf(floor_y, world_pos(bone).y - (0.03 if bone == "HeadTop_End" else 0.125))
	for side in ["Left", "Right"]:
		for bone in ["Arm", "Leg"]:
			floor_y = minf(floor_y, world_pos(side + bone).y - 0.09)
		floor_y = minf(floor_y, roll_foot_floor_y(side))
	var hips := skeleton.find_bone("mixamorig_Hips")
	skeleton.set_bone_pose_position(hips, skeleton.get_bone_pose_position(hips) - skeleton.global_basis.inverse() * Vector3.UP * floor_y)

	# Al soltar el piso, las manos pasan de estar fijas en el mundo a girar con el cuerpo.
	var angle := deg_to_rad(turn)
	var lift := maxf(angle - deg_to_rad(115.0), 0.0)
	var pivot := world_pos("Hips")
	# Recorrido a 3,5 m/s durante 0,8 s. Apoyo fijo al salir hacia atrás o entrar hacia delante.
	var travel := 2.8 * minf(p, 0.4)
	for side in ["Left", "Right"]:
		var sx := 1.0 if side == "Left" else -1.0
		var hand := Vector3(sx * 0.27, 0.54, 0.31) - center
		hand = hand.lerp(Vector3(sx * 0.29, -0.15, 0.33), tuck).rotated(Vector3.RIGHT, angle)
		var support := Vector3(sx * 0.28, 0.09 - maxf(pivot.y, 0.60), 1.24 - travel)
		hand = pivot + hand.lerp(support.rotated(Vector3.RIGHT, lift), plant)
		hand.y = maxf(hand.y, 0.09 + 0.18 * minf(lift, 1.0) * plant)
		if backwards and progress > 0.65:
			# Extender los codos de forma gradual al transferir el peso de las palmas a los pies.
			var arm := world_pos(side + "Arm")
			var push := smoothstep(0.65, 0.75, progress) * (1.0 - smoothstep(0.75, 0.87, progress))
			hand = arm + (hand - arm).limit_length(0.45 + 0.10 * push)
		var pole := Vector3(sx * 0.45, -1.0, -0.3).rotated(Vector3.RIGHT, angle)
		var elbow := Vector3(sx * 0.5, 0.30, -1.0).rotated(Vector3.RIGHT, lift)
		solve_limb(side + "Arm", side + "ForeArm", side + "Hand", hand, pole.lerp(elbow, plant))
		var palm := Quaternion(Vector3.RIGHT, lift) * Quaternion(Vector3.BACK, deg_to_rad(sx * 90.0)) * Quaternion(Vector3.RIGHT, deg_to_rad(-90.0))
		set_world_rotation(side + "Hand", world_rotation(side + "Hand").slerp(palm * base_rotations[side + "Hand"], plant))

	blend_roll_exit("crouch_run_backwards" if backwards else "crouch_run", progress)
	if backwards and progress > 0.76:
		# Mantener el pie de apoyo en el suelo mientras se estira la primera zancada.
		var gap := minf(roll_foot_floor_y("Left"), roll_foot_floor_y("Right"))
		gap *= 1.0 - smoothstep(0.90, 1.0, progress)
		skeleton.set_bone_pose_position(hips, skeleton.get_bone_pose_position(hips) - skeleton.global_basis.inverse() * Vector3.UP * gap)

func pose_side_roll(kind: String, t: float, duration: float) -> void:
	pose("crouched", 0.0, 2.4)
	var p := clampf(t / duration, 0.0, 1.0)
	var left := kind == "roll_left"
	var sign_x := 1.0 if left else -1.0
	var tuck := smoothstep(0.0, 0.32, p) * (1.0 - smoothstep(0.68, 1.0, p))
	var turn := -sign_x * 360.0 * (p - 0.75 * sin(TAU * p) / TAU)
	var center := world_pos("Hips")
	# La rotación se hace sobre el eje frontal del modelo. El torso se inclina
	# hacia el apoyo sin cambiar el rumbo del pecho ni el de la cámara.
	rotate_world("Neck", 45.0 * tuck)
	rotate_world("Head", 32.0 * tuck)
	rotate_world_axis("Spine", Vector3.BACK, -sign_x * 13.0 * sin(TAU * p))
	for side in ["Left", "Right"]:
		var sx := 1.0 if side == "Left" else -1.0
		var lead := sx == sign_x
		var foot := world_pos(side + "Foot")
		foot = foot.lerp(center + Vector3(sx * 0.16, -0.245, 0.02), tuck)
		solve_limb(side + "UpLeg", side + "Leg", side + "Foot", foot, Vector3(sx * 0.16 * tuck, 0.0, 1.0))
		rotate_world(side + "Foot", 18.0 * tuck)
		# El antebrazo del lado elegido recibe el peso y el opuesto impulsa la salida.
		var phase := p if lead else 1.0 - p
		var hand := pose_track([0.0, 0.17, 0.30, 0.41, 0.50, 0.65, 0.85, 1.0], [
			Vector3(0.27, -0.14, 0.35), Vector3(0.45, -0.07, 0.27),
			Vector3(0.41, 0.085, 0.28), Vector3(0.315, 0.245, 0.31),
			Vector3(0.185, 0.37, 0.34), Vector3(0.26, 0.15, 0.40),
			Vector3(0.27, 0.00, 0.38), Vector3(0.27, -0.14, 0.35)], phase)
		hand.x *= sx
		var support := smoothstep(0.07, 0.27, phase) * (1.0 - smoothstep(0.50, 0.68, phase))
		var pole := Vector3(sx * (0.35 + 0.45 * support), -1.0 + 2.0 * support, -0.30 - 0.60 * support)
		solve_limb(side + "Arm", side + "ForeArm", side + "Hand", center + hand, pole)
	rotate_world_axis("Hips", Vector3.BACK, turn)
	blend_roll_exit("crouch_strafe_left" if left else "crouch_strafe_right", p)
	# Ajustar la cadera según el apoyo más bajo sin mover la colisión ni la cámara.
	var floor_y := minf(world_pos("Head").y - 0.13, world_pos("HeadTop_End").y - 0.03)
	for side in ["Left", "Right"]:
		floor_y = minf(floor_y, world_pos(side + "ForeArm").y - 0.043)
		floor_y = minf(floor_y, world_pos(side + "Hand").y - 0.047)
		for bone in ["Arm", "Leg", "Foot"]:
			floor_y = minf(floor_y, world_pos(side + bone).y - 0.09)
		for bone in ["ToeBase", "Toe_End", "HandMiddle4"]:
			floor_y = minf(floor_y, world_pos(side + bone).y - 0.005)
	floor_y *= 1.0 - smoothstep(0.94, 1.0, p)
	var hips := skeleton.find_bone("mixamorig_Hips")
	skeleton.set_bone_pose_position(hips, skeleton.get_bone_pose_position(hips) - skeleton.global_basis.inverse() * Vector3.UP * floor_y)

func blend_roll_exit(gait: String, p: float) -> void:
	# Empalmar con el primer fotograma de la marcha en la dirección elegida.
	if p > 0.76:
		var rolled: Array[Transform3D] = []
		var exit_weight := smoothstep(0.76, 1.0, p)
		for i in skeleton.get_bone_count():
			rolled.append(skeleton.get_bone_pose(i))
		pose(gait, 0.0, 1.0)
		for i in skeleton.get_bone_count():
			skeleton.set_bone_pose(i, rolled[i].interpolate_with(skeleton.get_bone_pose(i), exit_weight))

# Reposo agachado. La espinilla derecha queda atrás y el pie izquierdo sostiene
# el peso delante. La respiración solo mueve el torso, sin desplazar los apoyos.
func pose_kneel(cycle: float) -> void:
	var hip := world_pos("RightUpLeg")
	var thigh := hip.distance_to(world_pos("RightLeg"))
	var shin := world_pos("RightLeg").distance_to(world_pos("RightFoot"))
	var knee := Vector3(-0.14, 0.0605, -0.045)
	var offset := Vector3(-0.015, 0.0, 0.0)
	var horizontal := (hip + offset - knee).slide(Vector3.UP)
	offset.y = knee.y + sqrt(thigh * thigh - horizontal.length_squared()) - hip.y
	var hips := skeleton.find_bone("mixamorig_Hips")
	skeleton.set_bone_pose_position(hips, base_pose[hips].origin + skeleton.global_basis.inverse() * offset)

	var ankle := Vector3(-0.185, 0.146, knee.z)
	ankle.z -= sqrt(shin * shin - ankle.distance_squared_to(knee))
	solve_limb("RightUpLeg", "RightLeg", "RightFoot", ankle, knee - world_pos("RightUpLeg"))
	rotate_world("RightFoot", 79.0)
	rotate_world("RightToeBase", -67.0)
	solve_limb("LeftUpLeg", "LeftLeg", "LeftFoot", Vector3(0.165, 0.0875, 0.335), Vector3(0.18, 0, 1))

	rotate_world("Spine", 18.0 + sin(cycle) * 0.9)
	rotate_world("Spine1", 7.0)
	rotate_world("Neck", -14.0)
	rotate_world("Head", -8.0)
	solve_limb("LeftArm", "LeftForeArm", "LeftHand", Vector3(0.20, 0.626, 0.475), Vector3(0.25, -1, -0.35))
	rotate_world("LeftHand", 32.0)
	solve_limb("RightArm", "RightForeArm", "RightHand", Vector3(-0.255, 0.48, 0.23), Vector3(-0.4, -1, -0.5))

# Levantarse desde boca abajo: empuja con las manos, apoya las rodillas, adelanta el pie izquierdo
# y sube en cuclillas hasta de pie (o se queda agachado). Claves interpoladas con Catmull-Rom.
const GET_UP_TIMES: Array[float] = [0.0, 0.26, 0.52, 0.78, 1.0]
# Alturas mínimas sobre el piso: centro de la rodilla y punta del pie.
const GET_UP_KNEE_FLOOR := 0.06
const GET_UP_TOE_FLOOR := 0.015
var _prone_start := {}

func _key_spline(times: Array[float], keys: Array, p: float):
	var i := 0
	while i < times.size() - 2 and p > times[i + 1]:
		i += 1
	var u := clampf((p - times[i]) / (times[i + 1] - times[i]), 0.0, 1.0)
	var p0 = keys[maxi(i - 1, 0)]
	var p1 = keys[i]
	var p2 = keys[i + 1]
	var p3 = keys[mini(i + 2, keys.size() - 1)]
	var u2 := u * u
	var u3 := u2 * u
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u3)

func _capture_prone_start() -> void:
	if not _prone_start.is_empty():
		return
	pose("prone", 0.0, 1.0)
	for name in ["LeftFoot", "RightFoot", "LeftHand", "RightHand"]:
		_prone_start[name] = world_pos(name)

func pose_prone_get_up(t: float, duration: float, to_crouch: bool) -> void:
	_capture_prone_start()
	_reset_to_base()
	var stand_y := world_pos("Hips").y
	var keys := {
		"times": GET_UP_TIMES,
		# Cadera: altura absoluta, avance e inclinación del tronco.
		"hips_y": [PRONE_HIPS_HEIGHT, 0.50, 0.54, stand_y - 0.36 if to_crouch else stand_y - 0.30, stand_y - 0.34 if to_crouch else stand_y],
		"hips_z": [-0.08, -0.14, -0.06, -0.04, -0.06 if to_crouch else 0.0],
		"pitch": [78.0, 58.0, 34.0, 14.0, 0.0],
		"spine": [-8.0, -4.0, 12.0, 20.0, 24.0 if to_crouch else 0.0],
		"spine1": [0.0, 0.0, 6.0, 8.0, 10.0 if to_crouch else 0.0],
		"neck": [-14.0, -28.0, -16.0, -12.0, -20.0 if to_crouch else 0.0],
		"head": [-8.0, -12.0, -8.0, -8.0, -10.0 if to_crouch else 0.0],
	}
	for side in ["Left", "Right"]:
		var s := 1.0 if side == "Left" else -1.0
		var lead: bool = side == "Left"
		var foot_floor: float = base_positions[side + "Foot"].y
		var end_foot: Vector3 = Vector3(s * 0.16, foot_floor, 0.04 + s * 0.10) if to_crouch else base_positions[side + "Foot"]
		var stand_pole := Vector3(s * 0.35, -1.0, -0.3).normalized()
		var push_pole := Vector3(s * 0.6, 0.0, -0.8).normalized()
		# Rodillas al piso; luego el pie guía (izquierdo) se planta adelante y el otro lo sigue.
		keys[side] = {
			"foot": [_prone_start[side + "Foot"], Vector3(s * 0.15, 0.09, -0.46),
				Vector3(s * 0.17, foot_floor, 0.18) if lead else Vector3(s * 0.16, 0.10, -0.40),
				Vector3(s * 0.17, foot_floor, 0.12) if lead else Vector3(s * 0.16, foot_floor, -0.04), end_foot],
			"knee_down": [1.0, 1.0, 0.0 if lead else 1.0, 0.0, 0.0],
			# Empeine al piso, dedos recogidos al arrodillarse y planta apoyada al pararse.
			"foot_pitch": [PRONE_FOOT_PLANTAR_DEGREES, 120.0, 0.0 if lead else 105.0, 0.0, 0.0],
			# Manos: del alcance tumbado bajo los hombros, empujan y suben a las rodillas.
			"hand": [_prone_start[side + "Hand"], Vector3(s * 0.25, 0.06, 0.42),
				Vector3(s * 0.22, 0.56, 0.36) if lead else Vector3(s * 0.26, 0.06, 0.30),
				Vector3(s * 0.25, 0.62, 0.30), Vector3(s * 0.27, 0.54, 0.31) if to_crouch else base_positions[side + "Hand"]],
			"arm_pole": [Vector3(s, 0.3, 0.0).normalized(), push_pole, stand_pole if lead else push_pole, stand_pole, stand_pole],
			"palm": [1.0, 1.0, 0.0 if lead else 1.0, 0.0, 0.0],
		}
	_pose_from_prone_keys(keys, clampf(t / duration, 0.0, 1.0))

# Levantarse de un salto: empuja con los brazos, recoge las dos piernas bajo el cuerpo en el aire
# y cae en cuclillas antes de erguirse. Ambos pies a la vez.
const SPRING_UP_TIMES: Array[float] = [0.0, 0.20, 0.34, 0.50, 0.72, 1.0]

func pose_prone_spring_up(t: float, duration: float) -> void:
	_capture_prone_start()
	_reset_to_base()
	var stand_y := world_pos("Hips").y
	# Plancha, la cadera salta con las manos aún apoyadas, piernas recogidas en el aire, cuclillas y de pie.
	var keys := {
		"times": SPRING_UP_TIMES,
		"hips_y": [PRONE_HIPS_HEIGHT, 0.46, 0.78, 0.90, stand_y - 0.30, stand_y],
		"hips_z": [-0.08, -0.12, -0.08, -0.03, -0.03, 0.0],
		"pitch": [78.0, 64.0, 50.0, 36.0, 16.0, 0.0],
		"spine": [-8.0, -10.0, 4.0, 14.0, 18.0, 0.0],
		"spine1": [0.0, 0.0, 4.0, 8.0, 8.0, 0.0],
		"neck": [-14.0, -30.0, -24.0, -18.0, -12.0, 0.0],
		"head": [-8.0, -12.0, -10.0, -8.0, -8.0, 0.0],
	}
	for side in ["Left", "Right"]:
		var s := 1.0 if side == "Left" else -1.0
		var foot_floor: float = base_positions[side + "Foot"].y
		var stand_pole := Vector3(s * 0.35, -1.0, -0.3).normalized()
		var push_pole := Vector3(s * 0.6, 0.0, -0.8).normalized()
		keys[side] = {
			# Puntas apoyadas atrás, despegan con la cadera, se recogen bajo el cuerpo y aterrizan separadas.
			"foot": [_prone_start[side + "Foot"], Vector3(s * 0.15, 0.10, -0.84), Vector3(s * 0.16, 0.34, -0.42),
				Vector3(s * 0.16, 0.40, 0.02), Vector3(s * 0.18, foot_floor, 0.06), base_positions[side + "Foot"]],
			# Piernas rectas en la plancha; al recogerlas las rodillas van hacia el pecho.
			"knee_down": [1.0, 0.0, 0.0, 0.0, 0.0, 0.0],
			"foot_pitch": [PRONE_FOOT_PLANTAR_DEGREES, 100.0, 60.0, 20.0, 0.0, 0.0],
			# Las manos empujan hasta que despega la cadera y se separan para equilibrar la caída.
			"hand": [_prone_start[side + "Hand"], Vector3(s * 0.25, 0.06, 0.40), Vector3(s * 0.25, 0.06, 0.38),
				Vector3(s * 0.30, 0.34, 0.42), Vector3(s * 0.30, 0.78, 0.30), base_positions[side + "Hand"]],
			"arm_pole": [Vector3(s, 0.3, 0.0).normalized(), push_pole, push_pole, push_pole.lerp(stand_pole, 0.5), stand_pole, stand_pole],
			"palm": [1.0, 1.0, 1.0, 0.3, 0.0, 0.0],
		}
	_pose_from_prone_keys(keys, clampf(t / duration, 0.0, 1.0))

# Levantarse desde boca arriba tras un derribo. La cabeza apunta a -Z y los pies a +Z, así que
# termina de pie mirando hacia donde quedaron los pies: se sienta, apoya una mano atrás, recoge
# las piernas, pasa el peso a los pies y sube.
const SUPINE_UP_TIMES: Array[float] = [0.0, 0.22, 0.45, 0.68, 1.0]
# Avance de la cadera tumbada respecto de donde queda de pie. player.gd usa el mismo valor.
const SUPINE_UP_HIPS_Z := -0.32

func pose_supine_get_up(t: float, duration: float) -> void:
	_reset_to_base()
	var stand_y := world_pos("Hips").y
	var keys := {
		"times": SUPINE_UP_TIMES,
		"hips_y": [LYING_SUPINE_HIP_CLEARANCE, 0.17, 0.24, stand_y - 0.46, stand_y],
		"hips_z": [SUPINE_UP_HIPS_Z, -0.32, -0.20, -0.05, 0.0],
		"pitch": [-86.0, -38.0, 2.0, 34.0, 0.0],
		"spine": [-4.0, 18.0, 26.0, 14.0, 0.0],
		"spine1": [0.0, 10.0, 14.0, 8.0, 0.0],
		"neck": [14.0, 6.0, -10.0, -20.0, 0.0],
		"head": [6.0, 4.0, -6.0, -10.0, 0.0],
	}
	for side in ["Left", "Right"]:
		var s := 1.0 if side == "Left" else -1.0
		var lead: bool = side == "Left"
		var foot_floor: float = base_positions[side + "Foot"].y
		var stand_pole := Vector3(s * 0.35, -1.0, -0.3).normalized()
		var back_pole := Vector3(s * 0.45, 0.1, -1.0).normalized()
		keys[side] = {
			# Piernas estiradas; el pie izquierdo se recoge primero y el derecho lo sigue.
			"foot": [Vector3(s * 0.17, 0.09, 0.52),
				Vector3(s * 0.18, foot_floor, 0.20) if lead else Vector3(s * 0.19, 0.09, 0.46),
				Vector3(s * 0.19, foot_floor, 0.06) if lead else Vector3(s * 0.19, foot_floor, 0.16),
				Vector3(s * 0.17, foot_floor, 0.05), base_positions[side + "Foot"]],
			"knee_down": [0.0, 0.0, 0.0, 0.0, 0.0],
			"knee_pole": [Vector3(s * 0.1, 1.0, 0.0), Vector3(s * 0.25, 1.0, 0.1), Vector3(s * 0.3, 0.8, 0.6),
				Vector3(s * 0.2, 0.2, 1.0), Vector3(0.0, 0.0, 1.0)],
			# Boca arriba los dedos miran al techo; al recogerse, la planta se apoya.
			"foot_pitch": [-72.0, -8.0 if lead else -55.0, 0.0, 0.0, 0.0],
			# Brazos abiertos en el piso, manos atrás para sentarse; la derecha sostiene mientras
			# la izquierda va al frente y ambas acompañan la subida.
			"hand": [Vector3(s * 0.46, 0.05, -0.50), Vector3(s * 0.34, 0.05, -0.62),
				Vector3(s * 0.22, 0.52, 0.30) if lead else Vector3(s * 0.36, 0.05, -0.50),
				Vector3(s * 0.25, 0.66, 0.42), base_positions[side + "Hand"]],
			"arm_pole": [Vector3(s, 0.4, 0.0), back_pole, stand_pole if lead else back_pole, stand_pole, stand_pole],
			"palm": [1.0, 1.0, 0.0 if lead else 1.0, 0.0, 0.0],
		}
	_pose_from_prone_keys(keys, clampf(t / duration, 0.0, 1.0))

func _reset_to_base() -> void:
	for i in range(skeleton.get_bone_count()):
		skeleton.set_bone_pose_position(i, base_pose[i].origin)
		skeleton.set_bone_pose_rotation(i, base_pose[i].basis.get_rotation_quaternion())

## Aplica claves de cadera, tronco y extremidades (interpoladas con Catmull-Rom) sobre la pose base.
func _pose_from_prone_keys(keys: Dictionary, p: float) -> void:
	var times: Array[float] = keys["times"]
	var hips := skeleton.find_bone("mixamorig_Hips")
	var hips_y: float = _key_spline(times, keys["hips_y"], p)
	var hips_z: float = _key_spline(times, keys["hips_z"], p)
	var delta := Vector3(0.0, hips_y - world_pos("Hips").y, hips_z)
	skeleton.set_bone_pose_position(hips, base_pose[hips].origin + skeleton.global_basis.inverse() * delta)
	rotate_world("Hips", _key_spline(times, keys["pitch"], p))
	rotate_world("Spine", _key_spline(times, keys["spine"], p))
	rotate_world("Spine1", _key_spline(times, keys["spine1"], p))
	rotate_world("Neck", _key_spline(times, keys["neck"], p))
	rotate_world("Head", _key_spline(times, keys["head"], p))
	var legs := {}
	for side in ["Left", "Right"]:
		var k: Dictionary = keys[side]
		var foot: Vector3 = _key_spline(times, k["foot"], p)
		foot.y = maxf(foot.y, 0.07)
		var down_weight := clampf(_key_spline(times, k["knee_down"], p), 0.0, 1.0)
		var pole: Vector3 = _key_spline(times, k["knee_pole"], p) if k.has("knee_pole") else Vector3.BACK.lerp(Vector3.DOWN, down_weight)
		legs[side] = {"foot": foot, "pole": pole.normalized(), "pitch": _key_spline(times, k["foot_pitch"], p)}
	# La rodilla no atraviesa el piso: si baja de GET_UP_KNEE_FLOOR, sube la cadera y vuelve a resolver.
	for _pass in 4:
		_solve_get_up_legs(legs)
		var knee_y := minf(world_pos("LeftLeg").y, world_pos("RightLeg").y)
		if knee_y >= GET_UP_KNEE_FLOOR - 0.002:
			break
		var lift := skeleton.global_basis.inverse() * Vector3(0.0, GET_UP_KNEE_FLOOR - knee_y, 0.0)
		skeleton.set_bone_pose_position(hips, skeleton.get_bone_pose_position(hips) + lift)
	for side in ["Left", "Right"]:
		var k: Dictionary = keys[side]
		var s := 1.0 if side == "Left" else -1.0
		var hand: Vector3 = _key_spline(times, k["hand"], p)
		hand.y = maxf(hand.y, 0.05)
		var arm_pole: Vector3 = _key_spline(times, k["arm_pole"], p)
		solve_limb(side + "Arm", side + "ForeArm", side + "Hand", hand, arm_pole.normalized())
		var palm_weight := clampf(_key_spline(times, k["palm"], p), 0.0, 1.0)
		var palm_down := Quaternion(Vector3.BACK, deg_to_rad(s * 90.0)) * Quaternion(Vector3.RIGHT, deg_to_rad(-90.0))
		var base_hand: Quaternion = base_rotations[side + "Hand"]
		set_world_rotation(side + "Hand", base_hand.slerp((palm_down * base_hand).normalized(), palm_weight))

# Resuelve ambas piernas; si la punta del pie se mete en el piso al girar, levanta el tobillo.
func _solve_get_up_legs(legs: Dictionary) -> void:
	for side in ["Left", "Right"]:
		var leg: Dictionary = legs[side]
		var foot: Vector3 = leg["foot"]
		for _pass in 3:
			solve_limb(side + "UpLeg", side + "Leg", side + "Foot", foot, leg["pole"])
			set_world_rotation(side + "Foot", (Quaternion(Vector3.RIGHT, deg_to_rad(leg["pitch"])) * base_rotations[side + "Foot"]).normalized())
			var toe_y := minf(world_pos(side + "ToeBase").y, world_pos(side + "Toe_End").y)
			if toe_y >= GET_UP_TOE_FLOOR - 0.002:
				break
			foot.y += GET_UP_TOE_FLOOR - toe_y

func pose(kind: String, t: float, duration: float):
	if kind == "ladder_slide":
		pose_ladder_slide(t)
		return
	if kind == "ladder_climb":
		pose_ladder(t)
		return
	if kind.begins_with("prone_get_up"):
		pose_prone_get_up(t, duration, kind.ends_with("_crouch"))
		return
	if kind == "supine_get_up":
		pose_supine_get_up(t, duration)
		return
	if kind == "prone_spring_up":
		pose_prone_spring_up(t, duration)
		return
	if kind.begins_with("prone_get_down"):
		# Tumbarse es el mismo gesto al revés: retrasa un pie, apoya las rodillas y las manos y extiende las piernas.
		pose_prone_get_up(duration - t, duration, kind.ends_with("_crouch"))
		return
	if kind in ["roll_forward", "roll_back"]:
		pose_longitudinal_roll(t, duration, kind == "roll_back")
		return
	if kind in ["roll_left", "roll_right"]:
		pose_side_roll(kind, t, duration)
		return
	if kind in ["walking", "running"]:
		player.play(kind)
		player.seek(fposmod(t / duration, 1.0) * player.get_animation(kind).length, true)
		player.pause()
		return
	if kind.contains("_diagonal_"):
		pose_diagonal(kind, t, duration)
		return
	if kind.trim_prefix("running_") in ["strafe_left", "strafe_right"]:
		pose_strafe(kind, t, duration)
		return
	if kind == "hard_landing":
		pose_hard_landing(t, duration)
		return
	if kind.begins_with("wall_jump_"):
		pose_wall_jump(kind, t, duration)
		return
	if kind.begins_with("beam_crouch_"):
		pose_beam_crouch(kind == "beam_crouch_walk", t / duration)
		return
	if kind.begins_with("beam_"):
		pose_beam(kind == "beam_walk", t / duration)
		return
	if kind.begins_with("vault_"):
		pose_vault(kind, t / duration)
		return
	if kind == "ledge_reach":
		pose_ledge_reach(t, duration)
		return
	if kind.begins_with("ledge_"):
		pose_ledge(kind, t, duration)
		return
	if kind == "running_jump_left":
		pose_running_jump("Left", t, duration)
		return
	if kind == "running_jump_right":
		pose_running_jump("Right", t, duration)
		return
	if MOVING_CHARGE_BASE_GAITS.has(kind):
		pose_moving_jump_charge(kind, t, duration)
		return
	if LYING_ROLLS.has(kind.trim_suffix("_crawl")):
		pose_lying(kind, t, duration)
		return
	if kind == "walking_backwards":
		# Reverse foot travel while keeping the character facing forward.
		player.play("walking")
		player.seek(fposmod(-t / duration, 1.0) * player.get_animation("walking").length, true)
		player.pause()
		rotate_world("Spine", -5.0)
		rotate_world("Neck", 4.0)
		return
	if kind == "running_backwards":
		# Trote hacia atrás invirtiendo la zancada de carrera y corrigiendo el torso hacia la vertical.
		player.play("running")
		player.seek(fposmod(-t / duration, 1.0) * player.get_animation("running").length, true)
		player.pause()
		rotate_world("Spine", -12.0)
		rotate_world("Spine1", -4.0)
		rotate_world("Neck", 8.0)
		rotate_world("Head", 4.0)
		return
	if kind == "crouch_run_backwards":
		pose("crouch_run", -t, duration)
		rotate_world("Spine", -8.0)
		rotate_world("Neck", 5.0)
		return
	if kind == "crouch_walk_backwards":
		pose("crouch_walk", fposmod(-t, duration), duration)
		return
	if kind == "jedi_sprint":
		# Cada mitad del ciclo es un bound: derecha planta en 0, izquierda en 0.5.
		for i in range(skeleton.get_bone_count()):
			skeleton.set_bone_pose_position(i, base_pose[i].origin)
			skeleton.set_bone_pose_rotation(i, base_pose[i].basis.get_rotation_quaternion())
		var cycle_phase := fposmod(t / duration, 1.0)
		var hips := skeleton.find_bone("mixamorig_Hips")
		var bob := 0.045 * pow(sin(TAU * cycle_phase), 2.0)
		skeleton.set_bone_pose_position(hips, skeleton.get_bone_pose_position(hips) + skeleton.global_basis.inverse() * Vector3(0.0, bob, 0.0))
		# Inclinación moderada con la cabeza casi a nivel: se lee como carrera, no como espalda encorvada.
		rotate_world("Spine", 24.0)
		rotate_world("Spine1", 8.0)
		rotate_world("Neck", -18.0)
		rotate_world("Head", -10.0)
		for side in ["Left", "Right"]:
			var side_sign := 1.0 if side == "Left" else -1.0
			var leg_phase := fposmod(cycle_phase + (0.5 if side == "Left" else 0.0), 1.0)
			var foot_path := bound_foot(leg_phase)
			# Separación lateral tomada de la postura base y algo más cerrada: las piernas no se abren en cada zancada.
			var foot_x := side_sign * absf(base_positions[side + "Foot"].x) * 0.85
			var foot := Vector3(foot_x, foot_path.y, foot_path.x)
			# El rig Mixamo mira hacia +Z: BACK mantiene la rodilla delante del muslo.
			solve_limb(side + "UpLeg", side + "Leg", side + "Foot", foot, Vector3.BACK)
			# El brazo acompaña a la pierna contraria, con una oscilación amplia.
			var opposite_phase := fposmod(leg_phase + 0.5, 1.0)
			var opposite_knee_up := 0.5 - 0.5 * cos(TAU * opposite_phase)
			# Manos medidas desde el hombro (no desde el piso): con el torso inclinado los brazos
			# siguen flexionados y activos en vez de colgar. swing: 0 = mano atrás, 1 = mano adelante.
			var swing := opposite_knee_up
			var shoulder := world_pos(side + "Arm")
			var hand := shoulder + Vector3(side_sign * 0.05, -0.30 + 0.10 * swing, -0.24 + 0.50 * swing)
			solve_limb(side + "Arm", side + "ForeArm", side + "Hand", hand, Vector3(side_sign * 0.35, -0.45, -0.75).normalized())
		return
	if kind == "crouch_run":
		# Conservar la zancada de carrera y flexionar las piernas al bajar la cadera.
		player.play("running")
		player.seek(fposmod(t / duration, 1.0) * player.get_animation("running").length, true)
		player.pause()
		var foot_targets := {}
		for side in ["Left", "Right"]:
			foot_targets[side] = world_pos(side + "Foot")
		var hips_index := skeleton.find_bone("mixamorig_Hips")
		skeleton.set_bone_pose_position(hips_index, skeleton.get_bone_pose_position(hips_index) + skeleton.global_basis.inverse() * Vector3(0.0, -0.18, 0.0))
		rotate_world("Spine", 26.0)
		rotate_world("Spine1", 5.0)
		rotate_world("Neck", -15.0)
		rotate_world("Head", -6.0)
		for side in ["Left", "Right"]:
			var foot_target: Vector3 = foot_targets[side]
			foot_target.y = maxf(foot_target.y, base_positions[side + "Foot"].y)
			solve_limb(side + "UpLeg", side + "Leg", side + "Foot", foot_target, Vector3.BACK)
		return
	for i in range(skeleton.get_bone_count()):
		skeleton.set_bone_pose_position(i, base_pose[i].origin)
		skeleton.set_bone_pose_rotation(i, base_pose[i].basis.get_rotation_quaternion())
	if kind == "crouch_kneel":
		pose_kneel(TAU * t / duration)
		return
	if kind.begins_with("wall_run_"):
		pose_wall_run(kind, t / duration)
		return
	if kind.begins_with("dodge_run_"):
		pose_dodge_run(kind, t / duration)
		return
	if kind.begins_with("dodge_"):
		pose_dodge(kind, t / duration)
		return
	var lateral := kind.contains("strafe")
	var crouched := kind == "crouched" or kind == "crouch_walk" or kind.begins_with("crouch_strafe")
	var crouch_air := kind == "crouch_jump" or kind == "crouch_fall"
	# Piernas recogidas: arranca ya medio flexionado (viene de "jump"/"fall") y se cierra hasta el máximo.
	var air_tuck := 1.0 if kind == "crouch_fall" else 0.4 + 0.6 * smoothstep(0.0, 0.7, clampf(t / duration, 0.0, 1.0))
	var sliding := kind == "slide"
	var air_flipping := AIR_FLIP_AXES.has(kind)
	var prone := kind == "prone" or kind == "prone_crawl"
	var cycle := TAU * t / duration
	var flip_progress := clampf(t / duration, 0.0, 1.0)
	var flip_tuck := smoothstep(0.0, 0.16, flip_progress) * (1.0 - smoothstep(0.76, 1.0, flip_progress))
	var slide_progress := clampf(t / duration, 0.0, 1.0)
	var slide_weight := smoothstep(0.0, 0.15, slide_progress) * (1.0 - smoothstep(0.78, 1.0, slide_progress))
	var charge_weight := smoothstep(0.0, 1.0, t / duration)
	var dash_strength := 0.85 + 0.15 * sin(PI * t / duration)
	var hips_delta := Vector3.ZERO
	if prone:
		# Lay the rig along its forward axis, keeping the chest and hips above the floor.
		# La cadera queda a una altura fija sobre el piso (PRONE_HIPS_HEIGHT), no a un desplazamiento fijo:
		# así el cuerpo se apoya en el suelo en vez de quedar suspendido como en un gateo.
		hips_delta = Vector3(0, PRONE_HIPS_HEIGHT - world_pos("Hips").y + (sin(cycle * 2.0) * 0.012 if kind == "prone_crawl" else 0.0), -0.08)
	elif sliding:
		# Desde la altura agachada (-0.34) hasta casi sentado sobre el piso.
		hips_delta = Vector3(0, lerpf(-0.34, SLIDE_HIPS_HEIGHT - world_pos("Hips").y, slide_weight), lerpf(-0.06, -0.22, slide_weight))
	elif crouched:
		hips_delta = Vector3(0, -0.34 + sin(cycle) * 0.006, -0.06)
	elif crouch_air:
		hips_delta = Vector3(0, -0.22 * air_tuck, -0.04 * air_tuck)
	elif air_flipping:
		hips_delta = Vector3(0, -0.22 + 0.10 * sin(PI * flip_progress), -0.04)
	elif kind == "fall":
		hips_delta.y = -0.03
	elif kind == "dash":
		hips_delta.y = -0.18 * dash_strength
	elif kind == "jump_charge":
		# A shallow countermovement with planted feet, distinct from the deep crouch.
		hips_delta = Vector3(0, -0.35, -0.06) * charge_weight
	elif lateral:
		hips_delta.y = -0.065 + cos(cycle * 2.0) * 0.008
	if lateral:
		hips_delta.x = sin(cycle) * 0.012
	var hips := skeleton.find_bone("mixamorig_Hips")
	skeleton.set_bone_pose_position(hips, base_pose[hips].origin + skeleton.global_basis.inverse() * hips_delta)
	if prone:
		rotate_world("Hips", 78.0)
		rotate_world("Spine", -8.0)
		rotate_world("Neck", -14.0)
		rotate_world("Head", -8.0)
	elif sliding:
		# La cadera se reclina hacia atrás; la columna compensa a medias y la cabeza mira al frente.
		rotate_world("Hips", -SLIDE_LEAN_DEGREES * slide_weight)
		rotate_world("Spine", lerpf(24.0, 16.0, slide_weight))
		rotate_world("Spine1", lerpf(10.0, 8.0, slide_weight))
		rotate_world("Neck", lerpf(-20.0, 8.0, slide_weight))
		rotate_world("Head", lerpf(-10.0, 6.0, slide_weight))
	elif crouched:
		rotate_world("Spine", 24.0 + sin(cycle) * 0.8)
		rotate_world("Spine1", 10.0)
		rotate_world("Neck", -20.0)
		rotate_world("Head", -10.0)
	elif crouch_air:
		rotate_world("Spine", 22.0 * air_tuck)
		rotate_world("Spine1", 8.0 * air_tuck)
		rotate_world("Neck", -14.0 * air_tuck)
		rotate_world("Head", -8.0 * air_tuck)
	elif air_flipping:
		rotate_world("Spine", 22.0 + 22.0 * flip_tuck)
		rotate_world("Spine1", 8.0 + 14.0 * flip_tuck)
		rotate_world("Neck", -14.0 + 20.0 * flip_tuck)
		rotate_world("Head", -8.0 + 12.0 * flip_tuck)
	elif kind == "dash":
		rotate_world("Spine", 32.0 * dash_strength)
		rotate_world("Spine1", 12.0 * dash_strength)
		rotate_world("Neck", -25.0 * dash_strength)
		rotate_world("Head", -12.0 * dash_strength)
	elif kind == "jump_charge":
		rotate_world("Spine", 20.0 * charge_weight)
		rotate_world("Spine1", 8.0 * charge_weight)
		rotate_world("Neck", -12.0 * charge_weight)
		rotate_world("Head", -8.0 * charge_weight)
	else:
		rotate_world("Spine", 8.0 if kind == "jump" else 5.0)
		rotate_world("Neck", -5.0)
	for side in ["Left", "Right"]:
		var side_sign := 1.0 if side == "Left" else -1.0
		var foot: Vector3 = base_positions[side + "Foot"]
		var hand: Vector3 = base_positions[side + "Hand"]
		if prone:
			var phase := cycle + (0.0 if side == "Left" else PI)
			var reach := sin(phase) if kind == "prone_crawl" else 0.0
			# Piernas casi extendidas hacia atrás: el pie se coloca a una fracción del largo de la pierna
			# medido desde la articulación de la cadera, así el resultado no depende de la escala del rig.
			var hip_joint := world_pos(side + "UpLeg")
			var leg_length := hip_joint.distance_to(world_pos(side + "Leg")) + world_pos(side + "Leg").distance_to(world_pos(side + "Foot"))
			var reach_length := leg_length * (PRONE_LEG_EXTENSION if kind == "prone" else PRONE_CRAWL_LEG_EXTENSION) - reach * 0.07
			var foot_x := side_sign * 0.15
			var foot_y := 0.10 + maxf(0.0, reach) * 0.035
			var offset_x := foot_x - hip_joint.x
			var offset_y := foot_y - hip_joint.y
			var offset_z := sqrt(maxf(reach_length * reach_length - offset_x * offset_x - offset_y * offset_y, 0.0))
			foot = Vector3(foot_x, foot_y, hip_joint.z - offset_z)
			# Brazos casi extendidos hacia adelante, con la mano apoyada plana en el piso. El alcance se mide
			# desde el hombro (largo del brazo), igual que con las piernas, y alterna en el avance.
			var shoulder_joint := world_pos(side + "Arm")
			var arm_length := shoulder_joint.distance_to(world_pos(side + "ForeArm")) + world_pos(side + "ForeArm").distance_to(world_pos(side + "Hand"))
			var arm_reach := arm_length * PRONE_ARM_EXTENSION + reach * 0.08
			var hand_x := side_sign * 0.24
			var hand_y := 0.08 + maxf(0.0, -reach) * 0.04
			var arm_dx := hand_x - shoulder_joint.x
			var arm_dy := hand_y - shoulder_joint.y
			hand = Vector3(hand_x, hand_y, shoulder_joint.z + sqrt(maxf(arm_reach * arm_reach - arm_dx * arm_dx - arm_dy * arm_dy, 0.0)))
		elif sliding:
			# Izquierda = pierna guía (extendida al frente); derecha = pierna recogida bajo el cuerpo.
			var crouch_foot := Vector3(side_sign * 0.17, base_positions[side + "Foot"].y, 0.04 + side_sign * 0.10)
			foot = crouch_foot.lerp(SLIDE_LEAD_FOOT if side == "Left" else SLIDE_TRAIL_FOOT, slide_weight)
			hand = Vector3(side_sign * 0.27, 0.54, 0.31)
			if side == "Left":
				# Brazo guía abierto para equilibrar.
				hand = hand.lerp(Vector3(0.58, 0.46, 0.12), slide_weight)
			else:
				# La mano de apoyo roza el piso detrás de la cadera.
				hand = hand.lerp(Vector3(-0.34, 0.12, -0.36), slide_weight)
		elif lateral:
			# The rig faces +Z: its left side is +X before the player model's yaw.
			var travel_sign := 1.0 if kind.ends_with("left") else -1.0
			var phase := cycle + (0.0 if side == "Left" else PI)
			foot = Vector3(side_sign * 0.19 + travel_sign * 0.12 * cos(phase), base_positions[side + "Foot"].y, 0.04)
			# Lift during recovery; the support foot travels opposite to the body.
			foot.y += maxf(0.0, -sin(phase)) * (0.05 if crouched else 0.075)
			hand = Vector3(side_sign * 0.25, 0.54 if crouched else 0.96, 0.30 if crouched else 0.10 + cos(phase) * 0.035)
		elif crouched:
			foot.x = side_sign * 0.16
			foot.z = 0.04 + (side_sign * 0.10 if kind == "crouched" else 0.0)
			if kind == "crouch_walk":
				var phase := cycle + (0.0 if side == "Left" else PI)
				foot.z += cos(phase) * 0.16
				foot.y += maxf(0, sin(phase)) * 0.065
			hand = Vector3(side_sign * 0.27, 0.54 + sin(cycle) * 0.006, 0.31)
		elif crouch_air:
			# Rodillas al pecho: el pie sube hasta la altura de la rodilla, bajo la cadera, y las manos bajan hacia las rodillas.
			foot = Vector3(side_sign * 0.15, base_positions[side + "Foot"].y + 0.50 * air_tuck, -0.02 * air_tuck)
			hand = base_positions[side + "Hand"].lerp(Vector3(side_sign * 0.27, 0.66, 0.30), air_tuck)
		elif air_flipping:
			foot = Vector3(side_sign * 0.15, base_positions[side + "Foot"].y + 0.50 + 0.06 * flip_tuck, -0.02 - 0.06 * flip_tuck)
			hand = Vector3(side_sign * 0.27, 0.66 - 0.04 * flip_tuck, 0.30 + 0.08 * flip_tuck)
		elif kind == "jump":
			# Early takeoff -> tucked flight. The last frame is held in the air.
			var tuck := smoothstep(0.0, 0.20, t)
			foot += Vector3(0, 0.23 * tuck, -0.11 * tuck)
			hand = hand.lerp(Vector3(side_sign * 0.28, 1.63, 0.28), 0.65 + 0.35 * tuck)
		elif kind == "jump_charge":
			# Hands sweep behind the hips as the stored jump force increases.
			hand = hand.lerp(Vector3(side_sign * 0.24, 0.78, -0.40), charge_weight)
		elif kind == "dash":
			foot = Vector3(side_sign * 0.14, base_positions[side + "Foot"].y, side_sign * 0.34 * dash_strength)
			hand = Vector3(side_sign * 0.26, 0.82, -0.32 * dash_strength)
		else:
			foot += Vector3(0, 0.025 + sin(cycle) * 0.004, 0.04)
			hand = Vector3(side_sign * 0.37, 1.26 + sin(cycle) * 0.008, 0.16)
		# Tumbado boca abajo la rodilla apunta al piso (el pie queda por encima de la línea cadera-pie).
		var leg_pole := Vector3.DOWN if prone else Vector3.FORWARD * -1
		if sliding:
			# Pierna guía casi recta; la recogida lleva la rodilla hacia arriba y afuera.
			leg_pole = Vector3(0.1, 1.0, 0.3) if side == "Left" else Vector3(-0.7, 1.0, 0.2)
		solve_limb(side + "UpLeg", side + "Leg", side + "Foot", foot, leg_pole)
		# Boca abajo los codos se abren hacia los lados y apenas suben, en vez de levantarse como en una flexión.
		var arm_pole := Vector3(side_sign * 1.0, 0.3, 0.0).normalized() if prone else (Vector3(side_sign * 0.7, 0.2, -0.6).normalized() if sliding else Vector3(side_sign * 0.35, -1, -0.3).normalized())
		solve_limb(side + "Arm", side + "ForeArm", side + "Hand", hand, arm_pole)
		if prone:
			# Orientaciones absolutas partiendo de la postura base (dedos hacia abajo / puntas hacia adelante).
			# Mano: dedos hacia adelante con la palma contra el piso. Pie: empeine apoyado, punta hacia atrás.
			var palm_down := Quaternion(Vector3.BACK, deg_to_rad(side_sign * 90.0)) * Quaternion(Vector3.RIGHT, deg_to_rad(-90.0))
			set_world_rotation(side + "Hand", (palm_down * base_rotations[side + "Hand"]).normalized())
			set_world_rotation(side + "Foot", (Quaternion(Vector3.RIGHT, deg_to_rad(PRONE_FOOT_PLANTAR_DEGREES)) * base_rotations[side + "Foot"]).normalized())
	if air_flipping:
		# Voltereta de 360°: acelera al agruparse invertido y abre suave hacia crouch_fall.
		var flip_angle := 360.0 * (flip_progress - 0.35 * sin(TAU * flip_progress) / TAU)
		rotate_world_axis("Hips", AIR_FLIP_AXES[kind], flip_angle)

func build():
	model = load("res://assets/models/mixamo_base.glb").instantiate()
	root.add_child(model)
	skeleton = model.get_node("Armature/Skeleton3D")
	player = model.get_node("AnimationPlayer")
	source = player.get_animation("idle")
	player.play("idle")
	player.advance(0.0)
	player.pause()
	for i in range(skeleton.get_bone_count()):
		base_pose.append(skeleton.get_bone_pose(i))
	for name in ["LeftFoot", "RightFoot", "LeftHand", "RightHand"]:
		base_positions[name] = world_pos(name)
		base_rotations[name] = world_rotation(name)
	var library := AnimationLibrary.new()
	var static_values := []
	for track in range(source.get_track_count()):
		static_values.append(source.track_get_key_value(track, 0))
	var args := OS.get_cmdline_user_args()
	var prone_only := args.has("--prone-only")
	var slide_only := args.has("--slide-only")
	var roll_only := args.has("--roll-only")
	var dodge_only := args.has("--dodge-only")
	var crouch_only := args.has("--crouch-only")
	var jedi_only := args.has("--jedi-only")
	var crouch_air_only := args.has("--crouch-air-only")
	var jump_charge_only := args.has("--jump-charge-only")
	var running_jump_only := args.has("--running-jump-only")
	var running_backwards_only := args.has("--running-backwards-only")
	var diagonal_only := args.has("--diagonal-only")
	var ledge_only := args.has("--ledge-only")
	var ladder_only := args.has("--ladder-only")
	var boxes_only := args.has("--boxes-only")
	var traversal_only := args.has("--traversal-only")
	var wall_run_only := args.has("--wall-run-only")
	var wall_jump_only := args.has("--wall-jump-only")
	var hard_landing_only := args.has("--hard-landing-only")
	var get_up_only := args.has("--get-up-only")
	var kinds: Array[String]
	if ladder_only:
		kinds = ["ladder_climb", "ladder_slide"]
	elif boxes_only:
		kinds = ["vault_box_step", "vault_box_hurdle", "vault_box_mid", "vault_box_low", "vault_box_fence"]
	elif traversal_only:
		kinds = ["vault_hurdle", "vault_low", "vault_fence", "vault_hang", "beam_idle", "beam_walk", "beam_crouch_idle", "beam_crouch_walk"]
	elif args.has("--_crouch_run_no_slide"):
		kinds = ["crouch_run_no_slide"]
	elif dodge_only:
		kinds = ["dodge_left", "dodge_right", "dodge_back", "dodge_forward", "dodge_forward_left", "dodge_forward_right", "dodge_back_left", "dodge_back_right", "dodge_run_left", "dodge_run_right"]
	elif hard_landing_only:
		kinds = ["hard_landing"]
	elif get_up_only:
		kinds = ["prone_get_up", "prone_get_up_crouch", "prone_get_down", "prone_get_down_crouch", "prone_spring_up", "supine_get_up"]
	elif wall_run_only:
		kinds = ["wall_run_left", "wall_run_right"]
	elif wall_jump_only:
		kinds = ["wall_jump_left", "wall_jump_right", "wall_jump_front", "wall_jump_back"]
	elif ledge_only:
		kinds = ["ledge_grab", "ledge_hang", "ledge_climb", "ledge_reach", "ledge_shimmy_left", "ledge_shimmy_right"]
	elif diagonal_only:
		for gait in ["walking", "running", "walking_backwards", "running_backwards"]:
			kinds.append(gait + "_diagonal_left")
			kinds.append(gait + "_diagonal_right")
		kinds.append_array(["strafe_left", "strafe_right", "running_strafe_left", "running_strafe_right"])
	elif running_backwards_only:
		kinds = ["running_backwards"]
	elif running_jump_only:
		kinds = ["running_jump_left", "running_jump_right"]
	elif jump_charge_only:
		kinds = ["jump_charge_walk", "jump_charge_run", "jump_charge_walk_backwards", "jump_charge_run_backwards", "jump_charge_strafe_left", "jump_charge_strafe_right"]
	elif crouch_air_only:
		kinds = ["crouch_jump", "crouch_fall"]
		kinds.append_array(AIR_FLIP_AXES.keys())
	elif jedi_only:
		kinds = ["jedi_sprint"]
	elif prone_only:
		kinds = ["prone", "prone_crawl"]
		for lying_pose in LYING_ROLLS:
			kinds.append(lying_pose)
			kinds.append(lying_pose + "_crawl")
	elif slide_only:
		kinds = ["crouch_run", "slide"]
	elif roll_only:
		kinds = ["roll_left", "roll_right", "roll_forward", "roll_back", "crouch_run_backwards"]
	elif crouch_only:
		kinds = ["crouched", "crouch_kneel", "crouch_walk", "crouch_walk_backwards", "crouch_strafe_left", "crouch_strafe_right"]
	else:
		kinds = ["crouched", "crouch_walk", "jump", "fall", "dash", "jedi_sprint", "walking_backwards", "crouch_walk_backwards", "crouch_strafe_left", "crouch_strafe_right", "jump_charge"]
	for kind in kinds:
		if roll_only:
			# Restablecer el esqueleto antes de cada rodada tras mezclar la pose de salida.
			skeleton.reset_bone_poses()
		var clip: Animation = source.duplicate()
		clip.resource_name = kind
		var lying_crawl := kind.begins_with("prone_s") and kind.ends_with("_crawl")
		var shimmy := kind.begins_with("ledge_shimmy_")
		var wall_jump := kind.begins_with("wall_jump_")
		var air_flip := AIR_FLIP_AXES.has(kind)
		if ladder_only:
			clip.length = Climb.PULL if kind == "ladder_slide" else Climb.FINISH
		elif boxes_only:
			clip.length = {"vault_box_step": 0.68, "vault_box_hurdle": 0.74, "vault_box_mid": 0.80, "vault_box_low": 0.86, "vault_box_fence": 0.96}[kind]
		elif traversal_only:
			clip.length = {"vault_hurdle": 0.70, "vault_low": 0.78, "vault_fence": 0.88, "vault_hang": 1.18, "beam_idle": 2.65, "beam_walk": 1.0, "beam_crouch_idle": 2.65, "beam_crouch_walk": 1.0}[kind]
		elif dodge_only:
			clip.length = 0.30
		elif get_up_only:
			clip.length = 0.8 if kind.ends_with("_crouch") or kind == "prone_spring_up" else (1.4 if kind == "supine_get_up" else 1.0)
		elif kind == "hard_landing" or kind.begins_with("roll_"):
			clip.length = 0.8
		elif kind == "crouch_kneel":
			clip.length = 2.8
		elif lying_crawl:
			clip.length = 1.0
		elif shimmy:
			clip.length = 0.60
		elif wall_run_only:
			clip.length = 0.50
		elif wall_jump:
			clip.length = 0.36
		elif air_flip:
			clip.length = 0.50
		elif diagonal_only:
			# Recorrido de los apoyos por ciclo: 1,85 m al caminar y 2,60 m al correr.
			# A 2,5 y 5 m/s respectivamente, el pie plantado queda sobre el suelo.
			clip.length = 0.52 if kind.begins_with("running") else 0.66 * TURNED_WALK_STRETCH
		elif kind in ["crouch_run", "crouch_run_backwards", "crouch_run_no_slide", "jump_charge_run", "running_backwards", "jump_charge_run_backwards"]:
			clip.length = player.get_animation("running").length
		elif kind == "jump_charge_walk":
			clip.length = player.get_animation("walking").length
		else:
			clip.length = {"crouched": 2.4, "crouch_walk": 1.1, "slide": 0.9, "prone": 1.0, "prone_crawl": 1.35, "prone_side_left": 2.4, "prone_side_right": 2.4, "prone_supine": 2.4, "jump": 0.32, "fall": 1.2, "crouch_jump": 0.32, "crouch_fall": 1.2, "running_jump_left": 0.50, "running_jump_right": 0.50, "dash": 0.20, "jedi_sprint": 0.65, "walking_backwards": 1.05, "crouch_walk_backwards": 1.1, "crouch_strafe_left": 1.15, "crouch_strafe_right": 1.15, "jump_charge": 1.0, "jump_charge_walk_backwards": 1.05, "jump_charge_strafe_left": 0.66 * TURNED_WALK_STRETCH, "jump_charge_strafe_right": 0.66 * TURNED_WALK_STRETCH, "crouch_run_no_slide": 1.0, "ledge_grab": 0.35, "ledge_hang": 2.0, "ledge_climb": 1.1, "ledge_reach": 0.32}[kind]
		clip.loop_mode = Animation.LOOP_NONE if ladder_only or kind.begins_with("vault_") or get_up_only or dodge_only or wall_jump or air_flip or kind.begins_with("roll_") or kind in ["hard_landing", "jump", "crouch_jump", "running_jump_left", "running_jump_right", "dash", "jump_charge", "slide", "ledge_grab", "ledge_climb", "ledge_reach"] else Animation.LOOP_LINEAR
		for track in range(clip.get_track_count()):
			clip.track_set_imported(track, false)
			while clip.track_get_key_count(track) > 0:
				clip.track_remove_key(track, 0)
		var steps := int(ceil(clip.length * (48.0 if diagonal_only or wall_jump or air_flip or kind in ["roll_forward", "hard_landing", "jedi_sprint", "ledge_reach"] else 24.0)))
		if ladder_only or boxes_only or traversal_only or dodge_only or get_up_only or wall_run_only or shimmy or lying_crawl or kind in ["roll_left", "roll_right", "roll_back"]:
			steps = roundi(clip.length * 60.0)
		for frame in range(steps + 1):
			var t := clip.length * float(frame) / steps
			pose(kind, t, clip.length)
			for track in range(clip.get_track_count()):
				var path := clip.track_get_path(track)
				var value = static_values[track]
				if path.get_subname_count() == 1 and str(path).begins_with("Armature/Skeleton3D:"):
					var bone := skeleton.find_bone(path.get_subname(0))
					if bone >= 0:
						match clip.track_get_type(track):
							Animation.TYPE_POSITION_3D: value = skeleton.get_bone_pose_position(bone)
							Animation.TYPE_ROTATION_3D: value = skeleton.get_bone_pose_rotation(bone)
							Animation.TYPE_SCALE_3D: value = skeleton.get_bone_pose_scale(bone)
				clip.track_insert_key(track, t, value)
		if ladder_only or boxes_only or traversal_only or diagonal_only or roll_only or dodge_only or get_up_only or wall_run_only or shimmy or kind == "crouch_kneel" or kind.begins_with("prone_s"):
			clip.optimize()
		library.add_animation(kind, clip)
		pose(kind, clip.length * 0.4, clip.length)
		print(kind, " head_top=", world_pos("HeadTop_End"), " foot=", world_pos("LeftFoot"))
	# Optional output argument lets us preview a new bake before replacing the library.
	var output := "res://assets/animations/character_poses.tres"
	if ladder_only:
		output = "res://assets/animations/ladder_poses.tres"
	elif boxes_only:
		output = "res://assets/animations/box_poses.tres"
	elif traversal_only:
		output = "res://assets/animations/traversal_poses.tres"
	elif dodge_only:
		output = "res://assets/animations/dodge_poses.tres"
	elif hard_landing_only:
		output = "res://assets/animations/hard_landing_poses.tres"
	elif get_up_only:
		output = "res://assets/animations/get_up_poses.tres"
	elif wall_run_only:
		output = "res://assets/animations/wall_run_poses.tres"
	elif wall_jump_only:
		output = "res://assets/animations/wall_jump_poses.tres"
	elif ledge_only:
		output = "res://assets/animations/ledge_poses.tres"
	elif diagonal_only:
		output = "res://assets/animations/diagonal_poses.tres"
	elif running_backwards_only:
		output = "res://assets/animations/running_backwards_poses.tres"
	elif running_jump_only:
		output = "res://assets/animations/running_jump_poses.tres"
	elif jump_charge_only:
		output = "res://assets/animations/jump_charge_poses.tres"
	elif crouch_air_only:
		output = "res://assets/animations/crouch_air_poses.tres"
	elif jedi_only:
		output = "res://assets/animations/jedi_poses.tres"
	elif prone_only:
		output = "res://assets/animations/prone_poses.tres"
	elif slide_only:
		output = "res://assets/animations/slide_poses.tres"
	elif roll_only:
		output = "res://assets/animations/roll_poses.tres"
	elif crouch_only:
		output = "res://assets/animations/crouch_poses.tres"
	if not args.is_empty() and args[0] not in ["--prone-only", "--slide-only", "--roll-only", "--dodge-only", "--crouch-only", "--jedi-only", "--crouch-air-only", "--jump-charge-only", "--running-jump-only", "--running-backwards-only", "--diagonal-only", "--ledge-only", "--ladder-only", "--traversal-only", "--boxes-only", "--wall-jump-only", "--wall-run-only", "--hard-landing-only", "--get-up-only"]:
		output = args[0]
	var err := ResourceSaver.save(library, output)
	print("SAVE ", err)
	model.free()
	quit(err)
