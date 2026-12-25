extends Control
## Estado del personaje en los mapas: vitalidad, postura, equilibrio, estamina y
## concentración, abajo a la izquierda, encima de la barra de carga. Con la postura rota,
## su fila avisa que estás expuesto. Se oculta mientras el menú de inventario (Tab) está
## abierto.

const INK := Color("102136")
const ACCENT := Color("7ff3de")
const HEALTH := Color("f0605f")
const POSTURE := Color("f3c95f")
const BALANCE := Color("f08a4b")
## Barra de postura mientras está rota.
const EXPOSED := Color("ffffff")
const ROW := 22.0
const STAMINA := Color("7ff3de")
const CONCENTRATION := Color("a99bff")

@onready var player = $"../../Player"


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if not player.movement_input.uses_device_input or player.inventory_open:
		return
	var font := ThemeDB.fallback_font
	var rows := [
		["Vitalidad", player.vitality.available() / player.vitality.max_vitality, HEALTH],
		["Expuesto" if player.is_exposed else "Postura", player.posture.ratio(), EXPOSED if player.is_exposed else POSTURE],
		["Equilibrio", player.balance.ratio(), BALANCE],
		["Estamina", player.stamina / maxf(player.max_stamina, 1.0), STAMINA],
		["Concentración", player.concentration / maxf(player.max_concentration, 1.0), CONCENTRATION],
	]
	var height := 12.0 + rows.size() * ROW
	var panel := Rect2(16, size.y - 102 - height, 330, height)
	draw_rect(panel, Color(INK, 0.82))
	draw_rect(Rect2(panel.position, Vector2(3, panel.size.y)), ACCENT)
	for i in rows.size():
		var y := panel.position.y + 21 + i * ROW
		draw_string(font, Vector2(panel.position.x + 15, y), rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
		var bar := Rect2(panel.position.x + 120, y - 10, 195, 10)
		draw_rect(bar.grow(1.0), Color(INK, 0.75))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(rows[i][1], 0.0, 1.0), bar.size.y)), rows[i][2])
