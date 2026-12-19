extends Control
## Vista del inventario exclusiva del mapa de pruebas. Muestra siempre la carga;
## Tab despliega la lista de objetos con su peso.

const Catalog = preload("res://scripts/inventory/item_catalog.gd")
const KEYS := {&"pistol": "1", &"rifle": "2", &"baton": "3", &"staff": "4"}
const INK := Color("102136")
const ACCENT := Color("7ff3de")
const LOAD_COLORS := {
	Catalog.Load.LIGHT: Color("7ff3de"),
	Catalog.Load.MEDIUM: Color("f3e27f"),
	Catalog.Load.HEAVY: Color("f3a35f"),
	Catalog.Load.OVERLOADED: Color("f36f6f"),
}

@onready var player = $"../../Player"

var expanded := false


func _ready() -> void:
	player.inventory.changed.connect(queue_redraw)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"inventory") and not event.is_echo():
		expanded = not expanded
		queue_redraw()


func _process(_delta: float) -> void:
	# El arma equipada se resalta en la lista.
	if expanded:
		queue_redraw()


func _draw() -> void:
	if not player.movement_input.uses_device_input:
		return
	var inventory = player.inventory
	var font := ThemeDB.fallback_font
	var font_size := 15 if size.x > 790 else 12
	var line := font_size + 9.0
	var width := 300.0
	var rows: Array = inventory.items() if expanded else []
	var height := 52.0 + (rows.size() * line + 14.0 if expanded else 0.0)
	var panel := Rect2(16, size.y - 16 - height, width, height)
	draw_rect(panel, Color(INK, 0.88))
	draw_rect(Rect2(panel.position, Vector2(3, height)), ACCENT)

	var level: int = inventory.load_level()
	var color: Color = LOAD_COLORS[level]
	var left := panel.position.x + 15
	var y := panel.position.y + 8 + font_size
	var title := "Carga  %.1f / %.1f kg" % [inventory.total_weight(), inventory.capacity]
	draw_string(font, Vector2(left, y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
	draw_string(font, Vector2(left, y), Catalog.load_name(level), HORIZONTAL_ALIGNMENT_RIGHT, width - 30, font_size, color)
	var bar := Rect2(left, y + 9, width - 30, 6)
	draw_rect(bar, Color(1, 1, 1, 0.15))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * minf(inventory.load_ratio(), 1.0), bar.size.y)), color)

	if not expanded:
		return
	y = bar.end.y + 14 + font_size
	for id in rows:
		var equipped: bool = player._weapons.equipped == id
		var name: String = Catalog.display_name(id)
		if KEYS.has(id):
			name = "%s   %s" % [KEYS[id], name]
		if inventory.count(id) > 1:
			name += "  ×%d" % inventory.count(id)
		var tint := ACCENT if equipped else Color.WHITE
		draw_string(font, Vector2(left, y), name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, tint)
		var kg := "%.1f kg" % (Catalog.weight(id) * inventory.count(id))
		draw_string(font, Vector2(left, y), kg, HORIZONTAL_ALIGNMENT_RIGHT, width - 30, font_size, Color(1, 1, 1, 0.7))
		y += line
