extends "res://tools/test_object_carry.gd"
## godot --headless --fixed-fps 60 --script tools/test_weapon_wheel.gd
## Rueda de inventario: mantener el botón central, apuntar con el ratón y soltar.

const OffHand = preload("res://scripts/player/off_hand.gd")
const Wheel = preload("res://scripts/weapon_wheel.gd")

var wheel


func _run() -> void:
	await _open_and_cancel()
	await _main_hand()
	await _off_hand()
	await _powers()
	await _blocked()
	stage.free()
	await process_frame
	print("Rueda de inventario. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func _setup(items := {}) -> void:
	fixture()
	await frames(8)
	var inv = player.inventory
	for id in inv.items():
		inv.remove(id, inv.count(id))
	for id in items:
		inv.add(id, items[id])
	await frames(2)
	wheel = null
	for child in player.get_children():
		if child.get_script() == Wheel:
			wheel = child


func _button(index: int, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = down
	Input.parse_input_event(event)
	await frames(2)


## Mueve el ratón hacia el sector de `id` en la página abierta.
func _point_at(id: StringName) -> void:
	var index := -1
	for i in wheel.entries.size():
		if wheel.entries[i].id == id:
			index = i
	check(index >= 0, "La rueda muestra %s" % id)
	var event := InputEventMouseMotion.new()
	var target := Vector2.from_angle(-PI * 0.5 + TAU * index / wheel.entries.size()) * 90.0
	event.relative = target - wheel.pointer
	event.screen_relative = event.relative
	Input.parse_input_event(event)
	await frames(2)


func _choose(id: StringName) -> void:
	await _button(MOUSE_BUTTON_MIDDLE, true)
	await _point_at(id)
	await _button(MOUSE_BUTTON_MIDDLE, false)
	player._weapons.finish_switch()
	await frames(2)


func _open_and_cancel() -> void:
	await _setup({&"pistol": 1})
	check(wheel != null, "El jugador crea la rueda")
	await _button(MOUSE_BUTTON_MIDDLE, true)
	check(wheel.is_open and Engine.time_scale == 1.0, "Mantener el botón central la abre sin frenar el juego")
	var yaw: float = player.rotation.y
	await _point_at(&"pistol")
	check(is_equal_approx(player.rotation.y, yaw), "Apuntar en la rueda no gira la cámara")
	await _button(MOUSE_BUTTON_RIGHT, true)
	await _button(MOUSE_BUTTON_RIGHT, false)
	check(not wheel.is_open, "El clic derecho la cancela")
	await _button(MOUSE_BUTTON_MIDDLE, false)
	check(player._weapons.equipped == &"unarmed", "Cancelada no cambia nada")
	await _button(MOUSE_BUTTON_MIDDLE, true)
	await _button(MOUSE_BUTTON_MIDDLE, false)
	check(not wheel.is_open and player._weapons.equipped == &"unarmed", "Soltar sin apuntar no cambia nada")


func _main_hand() -> void:
	await _setup({&"pistol": 1, &"rifle": 1, &"medkit": 1})
	await _choose(&"rifle")
	check(player._weapons.equipped == &"rifle", "Soltar sobre el rifle lo saca (%s)" % player._weapons.equipped)
	await _choose(&"unarmed")
	check(player._weapons.equipped == &"unarmed", "Puños guarda el arma")


func _off_hand() -> void:
	await _setup({&"pistol": 1, &"rifle": 1, &"medkit": 2})
	await _choose(&"rifle")
	await _button(MOUSE_BUTTON_MIDDLE, true)
	await _button(MOUSE_BUTTON_WHEEL_DOWN, true)
	check(wheel.page == Wheel.Page.OFF and player._weapons.equipped == &"rifle", "La rueda del ratón pasa de página sin cambiar de arma")
	await _point_at(&"medkit")
	await _button(MOUSE_BUTTON_MIDDLE, false)
	await frames(40)
	check(player._off_hand.item == &"medkit" and player._weapons.equipped == &"unarmed", "El botiquín va a la otra mano y guarda el rifle (%s, %s)" % [player._off_hand.item, player._weapons.equipped])


func _powers() -> void:
	await _setup({&"pistol": 1})
	await _button(MOUSE_BUTTON_MIDDLE, true)
	check(Wheel.Page.POWERS not in wheel.pages(), "Sin poderes no hay página de poderes")
	await _button(MOUSE_BUTTON_MIDDLE, false)
	player.abilities.set_rank(OffHand.TELEKINESIS, 1)
	await _button(MOUSE_BUTTON_MIDDLE, true)
	while wheel.page != Wheel.Page.POWERS:
		await _button(MOUSE_BUTTON_WHEEL_DOWN, true)
	await _point_at(OffHand.TELEKINESIS)
	await _button(MOUSE_BUTTON_MIDDLE, false)
	check(player._off_hand.item == OffHand.TELEKINESIS, "Elige un poder (%s)" % player._off_hand.item)


func _blocked() -> void:
	await _setup({&"pistol": 1, &"knife": 1})
	await _button(MOUSE_BUTTON_MIDDLE, true)
	wheel.turn_page(Wheel.Page.OFF - wheel.page)
	await _point_at(&"knife")
	check(wheel.entries[wheel.hovered].reason != "", "A puños, la daga no puede ir sola en la otra mano")
	await _button(MOUSE_BUTTON_MIDDLE, false)
	check(player._off_hand.item == OffHand.FREE, "Soltar sobre una opción bloqueada no hace nada (%s)" % player._off_hand.item)
	check(player.set_inventory_open(true), "Abre el inventario")
	await _button(MOUSE_BUTTON_MIDDLE, true)
	check(not wheel.is_open, "Con el inventario abierto no hay rueda")
	await _button(MOUSE_BUTTON_MIDDLE, false)
