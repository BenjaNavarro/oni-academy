extends Control
## De dónde viene el daño: un arco rojo alrededor de la mira, hacia el lado del que
## llegó el golpe. Es más ancho cuanto más duele, gira con la cámara y se apaga solo. Lo
## que para la guardia o el escudo deja un arco fino y pálido. La herida que no viene de
## ningún lado (caída, sangrado) no marca nada. Lo crea status_panel.gd.

const HURT := Color("ff4238")
const STOPPED := Color("cfe6f2")
const EDGE := Color("102136")
## Tiempo que dura entero y tiempo en apagarse (s).
const HOLD_TIME := 0.7
const FADE_TIME := 0.9
const STOPPED_TIME := 0.25
## Distancia al centro, como fracción del alto de la pantalla.
const RADIUS := 0.21
## Medio ancho del arco (rad) y grosor (px) con el golpe más leve y el más fuerte.
const SPREAD := Vector2(0.22, 0.52)
const THICKNESS := Vector2(7.0, 18.0)
## Daño, como parte de la vitalidad, con el que el arco llega al máximo.
const FULL_DAMAGE := 0.35
## Golpes que llegan casi del mismo lado refuerzan el mismo arco (rad).
const MERGE := 0.35
const MAX_MARKS := 6

var player: CharacterBody3D
## Cada marca: `from` (mundo, horizontal, hacia el origen), `amount` (0..1), `stopped`, `age`.
var marks: Array[Dictionary] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	player.struck_from.connect(add)


## `toward`: hacia dónde empujaba el golpe. `damage` 0: lo pararon la guardia o el escudo.
func add(toward: Vector3, damage: float) -> void:
	var from := (-toward).slide(Vector3.UP)
	if from.length_squared() < 0.0001:
		return
	from = from.normalized()
	var stopped := damage <= 0.0
	var amount := clampf(damage / maxf(player.vitality.max_vitality * FULL_DAMAGE, 0.01), 0.0, 1.0)
	for mark in marks:
		if mark.stopped == stopped and (mark.from as Vector3).angle_to(from) < MERGE:
			mark.from = from
			mark.amount = minf(1.0, amount + mark.amount * strength(mark))
			mark.age = 0.0
			return
	if marks.size() >= MAX_MARKS:
		marks.pop_front()
	marks.append({"from": from, "amount": amount, "stopped": stopped, "age": 0.0})


## Cuánto se ve una marca (0..1).
func strength(mark: Dictionary) -> float:
	var hold := STOPPED_TIME if mark.stopped else HOLD_TIME
	return 1.0 - smoothstep(hold, hold + FADE_TIME * (0.5 if mark.stopped else 1.0), mark.age)


## Ángulo en pantalla de una marca: 0 = delante (arriba), positivo hacia la derecha.
func bearing(mark: Dictionary) -> float:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return 0.0
	var ahead := (-camera.global_basis.z).slide(Vector3.UP)
	if ahead.length_squared() < 0.0001:
		ahead = camera.global_basis.y.slide(Vector3.UP)
	return -ahead.signed_angle_to(mark.from, Vector3.UP)


func _process(delta: float) -> void:
	for mark in marks:
		mark.age += delta
	marks = marks.filter(func(mark: Dictionary) -> bool: return strength(mark) > 0.0)
	if player.vitality.is_dead():
		marks.clear()
	queue_redraw()


func _draw() -> void:
	if player.inventory_open:
		return
	var radius := size.y * RADIUS
	for mark in marks:
		var alpha := strength(mark)
		var angle := bearing(mark) - PI * 0.5
		# Aparece un poco más afuera y se asienta: el ojo lo caza por el movimiento.
		var pop := 1.0 - smoothstep(0.0, 0.12, mark.age)
		var at := radius * (1.0 + 0.12 * pop)
		if mark.stopped:
			_draw_wedge(at, angle, SPREAD.x, 4.0, Color(STOPPED, 0.75 * alpha), alpha)
			continue
		_draw_wedge(at, angle, lerpf(SPREAD.x, SPREAD.y, mark.amount), lerpf(THICKNESS.x, THICKNESS.y, mark.amount),
			Color(HURT, 0.92 * alpha), alpha)


## Arco que se afina hacia las puntas, con una flecha hacia fuera en el centro.
func _draw_wedge(radius: float, angle: float, spread: float, thickness: float, color: Color, alpha: float) -> void:
	var center := size * 0.5
	for pass_index in 2:
		var border := 2.0 if pass_index == 0 else 0.0
		var outer := PackedVector2Array()
		var inner := PackedVector2Array()
		for i in 25:
			var t := i / 24.0 * 2.0 - 1.0
			var way := Vector2.from_angle(angle + t * (spread + border / radius))
			var tip := maxf(0.0, 1.0 - absf(t) * 5.0) * thickness * 0.8
			outer.append(center + way * (radius + (1.0 - t * t) * thickness + tip + border))
			inner.append(center + way * (radius - border))
		inner.reverse()
		outer.append_array(inner)
		draw_colored_polygon(outer, Color(EDGE, 0.55 * alpha) if pass_index == 0 else color)
