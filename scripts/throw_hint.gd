extends Control
## Ayuda contextual exclusiva del mapa de pruebas. No instala HUD en Player.

@onready var player = $"../../Player"


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if not player.movement_input.uses_device_input:
		return
	var carry = player._carry
	var font := ThemeDB.fallback_font
	var ink := Color("102136")
	var accent := Color("7ff3de")
	var label := ""
	if is_instance_valid(carry.held):
		var center := size * 0.5
		var radius := 7.0
		draw_arc(center, radius, 0, TAU, 40, Color(ink, 0.7), 3.8, true)
		draw_arc(center, radius, 0, TAU, 40, Color.WHITE, 1.6, true)
		if carry.charge > 0.0:
			draw_arc(center, radius + 4.0, -PI / 2, -PI / 2 + TAU * carry.charge, 48, accent, 3.0, true)
		var key := "G o clic izquierdo" if carry.held.is_in_group(&"throwable_ball") else "G"
		label = "E   Soltar      ·      %s   Lanzar      ·      Mantén para cargar" % key
	elif is_instance_valid(carry.candidate):
		var target: Vector3 = carry.candidate.global_position
		var camera: Camera3D = player.player_camera
		if camera.is_position_behind(target):
			return
		var pos := camera.unproject_position(target)
		draw_circle(pos, 9, ink, true, -1.0, true)
		draw_circle(pos, 6, accent, false, 2.4, true)
		label = "E   Recoger balón" if carry.candidate.is_in_group(&"throwable_ball") else "E   Recoger objeto"
	else:
		return
	var font_size := 16 if size.x > 620 else 12
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var left := (size.x - width) * 0.5
	var y := size.y - 48.0
	var panel := Rect2(left - 15, y - 23, width + 30, 34)
	draw_rect(panel, Color(ink, 0.88))
	draw_rect(Rect2(panel.position, Vector2(3, 34)), accent)
	draw_string(font, Vector2(left, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
