extends RefCounted
## Cada toque válido encadena un apoyo en la misma cara. La física, el clip y
## el indicador de F3 usan el mismo reloj, independiente de los FPS de dibujo.

const MAX_FALL_SPEED := 3.5
const MIN_ALIGNMENT := 0.70
const APPROACH_SPEED := 2.5
const CLEARANCE := 0.012
const EPS := 0.00001

var side := 0 # -1 pared izquierda, +1 derecha
var active: bool:
	get:
		return side != 0
var normal := Vector3.ZERO
var point := Vector3.ZERO
var direction := Vector3.ZERO
var speed := 0.0
var elapsed := 0.0
var steps := 0
var queued := ""
var last_timing := ""

func stop() -> void:
	# Recordar el plano, incluso si está dividido en varios colliders.
	side = 0
	steps = 0
	queued = ""
	last_timing = ""

func landed() -> void:
	stop()
	normal = Vector3.ZERO

func can_follow(hit: Dictionary, basis: Basis, velocity: Vector3, move: Vector2, min_speed: float) -> bool:
	if hit.is_empty():
		return false
	var away: Vector3 = hit.normal.slide(Vector3.UP).normalized()
	var same_face := normal.dot(away) > 0.95 and absf(normal.dot(hit.position - point)) < 0.25
	var wall_side := -signf(away.dot(basis.x))
	var along := Vector3.UP.cross(away) * -wall_side
	if move.x * wall_side < -0.3 or along.dot(-basis.z.normalized()) < MIN_ALIGNMENT:
		return false
	if velocity.dot(along) < min_speed:
		return false
	if active:
		return same_face and along.dot(direction) > 0.95
	return not same_face and velocity.y >= -MAX_FALL_SPEED and velocity.dot(away) < 1.0

func start(hit: Dictionary, basis: Basis, incoming: Vector3, base_speed: float, cap: float) -> void:
	normal = hit.normal.slide(Vector3.UP).normalized()
	point = hit.position
	side = 1 if normal.dot(basis.x) < 0.0 else -1
	direction = Vector3.UP.cross(normal) * -side
	speed = minf(maxf(incoming.dot(direction), base_speed), cap)
	steps = 1
	elapsed = 0.0

# Igual que en el suelo: se acepta un toque anticipado y se ejecuta al apoyar.
func timing(period: float, anticipation: float, perfect: float, good: float) -> String:
	var offset := elapsed - period
	if not active or offset < -anticipation - EPS or offset > good + EPS:
		return "miss"
	if offset < 0.0:
		return "perfect" if -offset <= anticipation * 0.5 + EPS else "good"
	return "perfect" if offset <= perfect + EPS else "good"

func request_step(grade: String) -> void:
	if queued == "" and grade != "miss":
		queued = grade

func ready_for_step(period: float) -> bool:
	return queued != "" and elapsed + EPS >= period

func expired(period: float, grace: float) -> bool:
	return active and elapsed > period + grace + EPS

func step(increment: float, perfect_multiplier: float, cap: float) -> void:
	last_timing = queued
	queued = ""
	speed = minf(speed + increment * (perfect_multiplier if last_timing == "perfect" else 1.0), cap)
	steps += 1
	elapsed = 0.0

func advance(gap: float, period: float, gravity: float, delta: float) -> Vector3:
	# El primer impulso eleva los pies. Los siguientes describen arcos de
	# altura neta cero. Si el toque se retrasa, el personaje se desliza.
	var rise := -0.45
	if elapsed < period - EPS:
		var dt := minf(delta, period - elapsed)
		rise = gravity * (elapsed + 0.5 * dt - period * 0.5)
		if steps == 1:
			rise += 0.90
		# El último fotograma puede abarcar solo una fracción del paso.
		rise *= dt / delta
	elapsed += delta
	var correction := clampf((gap - CLEARANCE) / delta, -APPROACH_SPEED, APPROACH_SPEED)
	return direction * speed - normal * correction + Vector3.UP * rise

func phase(period: float, delta: float) -> float:
	# Un paso por medio ciclo. Mantener el pie apoyado durante la espera.
	var progress := clampf((elapsed - delta) / period, 0.0, 1.0)
	# El pie retrocede más deprisa durante el contacto y se recoge en el aire.
	progress += sin(TAU * progress) * 0.075
	return 0.5 * (float((steps - 1) % 2) + progress)
