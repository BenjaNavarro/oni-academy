extends Control
## Barra de carga del mapa de pruebas, en la esquina inferior izquierda. Incluye lo
## que lleva en brazos. Se oculta
## mientras el menú de inventario (Tab) está abierto, porque ahí ya se ve la carga.

const Catalog = preload("res://scripts/inventory/item_catalog.gd")
const INK := Color("102136")
const ACCENT := Color("7ff3de")
const LOAD_COLORS := {
	Catalog.Load.LIGHT: Color("7ff3de"),
	Catalog.Load.MEDIUM: Color("f3e27f"),
	Catalog.Load.HEAVY: Color("f3a35f"),
	Catalog.Load.OVERLOADED: Color("f36f6f"),
}

@onready var player = $"../../Player"


func _ready() -> void:
	player.inventory.changed.connect(queue_redraw)
	player.inventory_toggled.connect(func(open: bool) -> void: visible = not open)


var _shown := Vector2(-1.0, -1.0)


# Lo que lleva en brazos cambia sin avisar al inventario.
func _process(_delta: float) -> void:
	var now := Vector2(player.carried_weight(), player.inventory.total_capacity())
	if not now.is_equal_approx(_shown):
		_shown = now
		queue_redraw()


func _draw() -> void:
	if not player.movement_input.uses_device_input:
		return
	var inventory = player.inventory
	var font := ThemeDB.fallback_font
	var font_size := 15 if size.x > 790 else 12
	var width := 330.0
	var height := 52.0
	var panel := Rect2(16, size.y - 16 - height, width, height)
	draw_rect(panel, Color(INK, 0.88))
	draw_rect(Rect2(panel.position, Vector2(3, height)), ACCENT)

	var ratio: float = player.load_ratio()
	var level: int = Catalog.load_level(ratio)
	var color: Color = LOAD_COLORS[level]
	var left := panel.position.x + 15
	var y := panel.position.y + 8 + font_size
	var title := "Carga  %.1f / %.1f kg" % [player.carried_weight(), inventory.total_capacity()]
	if player.held_weight() > 0.0:
		title = "%.1f / %.1f kg · %.1f en brazos" % [player.carried_weight(), inventory.total_capacity(), player.held_weight()]
	draw_string(font, Vector2(left, y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
	draw_string(font, Vector2(left, y), Catalog.load_name(level), HORIZONTAL_ALIGNMENT_RIGHT, width - 30, font_size, color)
	var bar := Rect2(left, y + 9, width - 30, 6)
	draw_rect(bar, Color(1, 1, 1, 0.15))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * minf(ratio, 1.0), bar.size.y)), color)
	draw_string(font, Vector2(panel.position.x + 4, panel.position.y - 8), "Tab  Inventario", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size - 2, Color(1, 1, 1, 0.75))
