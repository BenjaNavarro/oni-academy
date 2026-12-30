extends SceneTree
## godot --headless --fixed-fps 60 --script tools/test_progression.gd
## Puntos y mejoras de las arenas: cuentas, menú al caer, compras de los bots, reinicio
## de la arena de armas, salirse del mapa y mapa sin mejoras. Con el nombre de una sección (cuentas, partida, textos,
## menu, bots, armas, vacio, apagado) solo se ejecuta esa: godot ... -- menu

const Melee = preload("res://scenes/bot_arena.tscn")
const Guns = preload("res://scenes/gun_arena.tscn")
const Keys = preload("res://scripts/bots/bot_input.gd")
const Catalog = preload("res://scripts/progression/progression_catalog.gd")
const Progress = preload("res://scripts/progression/arena_progress.gd")
const Abilities = preload("res://scripts/player/abilities/ability_catalog.gd")
const Brain = preload("res://scripts/bots/bot_brain.gd")
const Strikes = preload("res://scripts/player/melee/melee_catalog.gd")
const Grenade = preload("res://scripts/player/weapons/grenade.gd")
const Firearms = preload("res://scripts/player/weapons/gun_catalog.gd")
const Armor = preload("res://scripts/player/armor/armor_catalog.gd")

var failures := 0
var checks := 0
var arena
var player


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(int(OS.get_environment("BOT_SEED")) if OS.has_environment("BOT_SEED") else 11)
	# En headless la ventana mide 64 × 64 y las filas quedarían fuera.
	root.size = Vector2i(1152, 648)
	var sections := {"cuentas": _ledger, "partida": _weakened, "textos": _texts, "combate": _combat, "menu": _menu, "bots": _bots, "armas": _gun_arena, "vacio": _off_the_map, "apagado": _disabled}
	var chosen := OS.get_cmdline_user_args()
	for section in sections:
		if chosen.is_empty() or section in chosen:
			await sections[section].call()
	if arena:
		arena.free()
	await process_frame
	print("Progresión. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func drawn(n: int) -> void:
	for i in n:
		await process_frame


func until(condition: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


## `keyboard`: como si hubiera alguien al teclado; sin él, el menú no debe salir.
func open(scene: PackedScene, count: int, keyboard: bool, setup := Callable()) -> void:
	paused = false
	if arena:
		arena.free()
	arena = scene.instantiate()
	arena.bot_count = count
	if setup.is_valid():
		setup.call(arena)
	player = arena.get_node("Player")
	var keys := Keys.new()
	keys.uses_device_input = keyboard
	player.add_child(keys)
	player.movement_input = keys
	root.add_child(arena)
	check(await until(func() -> bool: return arena.is_ready, 3.0), "La malla de navegación queda lista")
	for id in Catalog.ABILITIES:
		check(player.abilities.rank(id) == 0, "La arena empieza sin %s" % id)
	for brain: Brain in arena.brains:
		brain.process_mode = Node.PROCESS_MODE_DISABLED
		brain.input.release_all()


func click(button: Control) -> void:
	await drawn(2)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = button.get_global_rect().get_center()
		event.global_position = event.position
		root.push_input(event)


func tap(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event)


## Los cuadros que el menú ignora la entrada al aparecer.
func grace() -> void:
	while arena.upgrades._grace > 0.0:
		await process_frame


# =============================================================================

func _ledger() -> void:
	check(Catalog.points_for(-3) == 0 and Catalog.points_for(0) == 0, "Con más caídas que derribos no hay puntos")
	check(Catalog.points_for(4) == 4 * Catalog.POINTS_PER_SCORE, "F = derribos − caídas")
	check(Catalog.ALL == Catalog.ATTRIBUTES + Catalog.COMBAT + Catalog.ABILITIES, "La lista completa son los atributos, el combate y las habilidades")
	await open(Melee, 1, false)
	var body: CharacterBody3D = player
	var book := Progress.new()
	check(book.available(body) == 0 and book.rank(body, &"fuerza") == 0 and book.total(body) == 0, "Quien no está apuntado no tiene nada")
	check(not book.buy(body, &"fuerza") and book.settle(body, 5) == 0, "Ni puede comprar o cobrar")
	book.add(body)
	check(book.settle(body, 0) == 0 and book.settle(body, -2) == 0, "Caer sin ventaja no da nada")
	check(book.expected(body, 3) == 3 and book.available(body) == 0, "Lo que cobraría todavía no lo tiene")
	check(book.settle(body, 3) == 3 and book.available(body) == 3, "Tres derribos de ventaja, tres puntos")
	check(book.settle(body, 3) == 0 and book.settle(body, 1) == 0 and book.available(body) == 3, "Dejarse caer no da más ni quita")
	check(book.settle(body, 5) == 2 and book.available(body) == 5, "Al mejorar su marca cobra solo la diferencia")
	check(book.buy(body, &"fuerza") and book.available(body) == 5 - Catalog.ATTRIBUTE_COST, "Un nivel de atributo")
	check(book.buy(body, Abilities.LIGHTNING) and book.available(body) == 5 - Catalog.ATTRIBUTE_COST - Catalog.ABILITY_COST, "Un nivel de habilidad")
	check(book.buy(body, Abilities.LIGHTNING) and book.available(body) == 0, "Y otro")
	check(not book.buy(body, &"fuerza") and book.rank(body, &"fuerza") == 1, "Sin puntos no se compra")
	check(book.total(body) == 3, "Tres mejoras")
	check(body.stats.level(&"fuerza") == 0.0 and body.abilities.rank(Abilities.LIGHTNING) == 0, "Comprar todavía no cambia al personaje")
	book.apply(body)
	check(body.stats.level(&"fuerza") == Catalog.LEVELS_PER_RANK and body.abilities.rank(Abilities.LIGHTNING) == 2, "Aplicarlas, sí")
	check(body._off_hand.learned == [Abilities.LIGHTNING], "La habilidad comprada se puede elegir en la mano secundaria")
	book.gift(body, 120)
	check(book.available(body) == 120, "Puntos de regalo")
	check(book.settle(body, 6) == 1, "El regalo no cuenta como marcador")
	for id in Catalog.ALL:
		while book.can_buy(body, id):
			book.buy(body, id)
		check(book.rank(body, id) == Catalog.max_rank(id), "%s llega al tope" % id)
		check(not book.buy(body, id), "Y de ahí no pasa (%s)" % id)
	var price := (4 + 4) * 5 * Catalog.ATTRIBUTE_COST + (10 * 3 + 4) * Catalog.ABILITY_COST
	check(Catalog.max_rank(Abilities.ACROBATICS) == 4 and Catalog.max_rank(Abilities.SUPER_JUMP) == 3, "Topes de movimiento")
	check(book.available(body) == 6 + 120 - price, "Todo cuesta %d puntos" % price)
	check(not book.can_buy_any(body, Catalog.ALL), "Con todo al máximo no queda nada que ofrecer")
	book.apply(body)
	check(is_equal_approx(body.stats.level(&"agilidad"), 50.0), "Cinco compras, nivel 50")
	check(absf(body.sprint_speed() - Catalog.BASE.speed_run * 1.2) < 0.001, "Sprint un 20 %% más rápido (%.2f m/s)" % body.sprint_speed())
	check(absf(body.stats.melee_power_multiplier() - 1.4) < 0.001 and absf(body.stats.stamina_cost_factor() - 0.7) < 0.001, "+40 % de daño y −30 % de estamina")
	check(body.max_stamina > Catalog.BASE.max_stamina and body.vitality.max_vitality > Catalog.BASE.max_vitality and body.posture.max_posture > 100.0, "Suben los máximos")
	check(body._tk.reach() == 20.0 and body._tk.throw_cost() < body._tk.THROW_COST, "Telequinesis mejorada")
	book.reset()
	check(book.available(body) == 0 and book.total(body) == 0, "Vuelta a empezar")
	book.apply(body)
	check(body.stats.level(&"fuerza") == 0.0 and body.abilities.owned().is_empty() and body._off_hand.learned.is_empty(), "Y el personaje, como al principio")
	check(is_equal_approx(body.max_stamina, Catalog.BASE.max_stamina) and is_equal_approx(body.vitality.max_vitality, Catalog.BASE.max_vitality) and is_equal_approx(body.sprint_speed(), body.speed_run), "Con sus máximos de siempre")
	check(body._tk.reach() == body._tk.RANGE and body._tk.throw_cost() == body._tk.THROW_COST, "Se eliminan las mejoras de telequinesis")
	# Quien ya traía niveles los conserva.
	body.stats.set_level(&"fuerza", 15.0)
	var trained := Progress.new()
	trained.add(body)
	trained.gift(body, 1)
	trained.buy(body, &"fuerza")
	trained.apply(body)
	check(is_equal_approx(body.stats.level(&"fuerza"), 25.0), "La mejora se suma al nivel que traía")
	trained.reset()
	trained.apply(body)
	check(is_equal_approx(body.stats.level(&"fuerza"), 15.0), "Y al quitarla vuelve a ese")
	body.stats.set_level(&"fuerza", 0.0)
	# Los bots reparten: lo que menos nivel tenga y, a igualdad, por orden.
	var share := Progress.new()
	share.add(body)
	share.gift(body, 6)
	share.buy_all(body, [&"resistencia", &"fuerza", &"agilidad", &"atleticismo"] as Array[StringName])
	check(share.available(body) == 0 and share.rank(body, &"resistencia") == 2 and share.rank(body, &"fuerza") == 2 \
		and share.rank(body, &"agilidad") == 1 and share.rank(body, &"atleticismo") == 1, "Reparten por turnos")


## En las dos arenas todos parten por debajo de los valores de player.gd, y llenos.
func _weakened() -> void:
	var usual: CharacterBody3D = load("res://scenes/player.tscn").instantiate()
	for field in Catalog.BASE:
		# Recuperarse de una esquiva es un tiempo: peor cuanto más dura.
		var worse: bool = Catalog.BASE[field] > usual.get(field) if field == "dodge_recovery" else Catalog.BASE[field] < usual.get(field)
		check(worse, "%s es peor que lo normal" % field)
	for scene: PackedScene in [Melee, Guns]:
		await open(scene, 2, false)
		for body: CharacterBody3D in arena.fighters:
			for field in Catalog.BASE:
				if field != "max_vitality":
					check(is_equal_approx(body.get(field), Catalog.BASE[field]), "%s: %s" % [body.name, field])
			check(is_equal_approx(body.stamina, body.max_stamina) and is_equal_approx(body.vitality.available(), body.vitality.max_vitality), "%s empieza lleno" % body.name)
			check(body.vitality.max_vitality < usual.max_vitality, "%s con menos vida (%.0f)" % [body.name, body.vitality.max_vitality])
	usual.free()


## Lo que hace cada rama de combate en el personaje, no solo en las cuentas.
func _combat() -> void:
	check(&"armas_de_fuego" not in Catalog.useful(false, true) and &"armaduras" not in Catalog.useful(true, false), "Lo que no se usa no se ofrece")
	await open(Guns, 1, false)
	for id in Catalog.COMBAT:
		check(id in arena.offered and id in arena.upgrades._offered, "La arena de armas ofrece %s" % id)
	var body: CharacterBody3D = player
	var gun = body._weapons
	# Antes y después de llegar al tope.
	var measure := func() -> Dictionary:
		var values := {}
		var swing := Strikes.technique(Strikes.Kind.PUNCH, Strikes.Cut.RIGHT, false, false, body.stats)
		values.posture = float(swing.posture)
		values.time = float(swing.windup) + float(swing.active) + float(swing.recover)
		body._melee.guard.lockout_left = 0.0
		body._melee.guard.press(true)
		values.parry = body._melee.guard.parry_left
		body._melee.guard.release()
		seed(5)
		var wide := 0.0
		for i in 200:
			wide = maxf(wide, Vector3.FORWARD.angle_to(gun.scatter(Vector3.ZERO, Vector3.FORWARD * 10.0, 0.05 * body.stats.gun_spread_factor())))
		values.spread = wide
		values.reload = gun.reload_time(Firearms.GUNS[&"rifle"])
		values.grenade = Grenade.trained(body.stats)
		body.body_armor.clear()
		body.body_armor.wear(&"plate")
		values.weight = body.worn_weight()
		values.passed = body.body_armor.absorb(40.0, Armor.Slot.CHEST)
		values.left = body.body_armor.points(Armor.Slot.CHEST)
		values.passed_all = body.body_armor.absorb(1000.0, Armor.Slot.CHEST)
		check(body.body_armor.piece(Armor.Slot.CHEST).is_empty(), "Sin puntos, la pieza se rompe")
		return values
	var before: Dictionary = measure.call()
	arena.progress.gift(body, 20)
	for id in Catalog.COMBAT:
		for i in 5:
			check(arena.progress.buy(body, id), "%s sube a %d" % [id, i + 1])
	arena.progress.apply(body)
	var after: Dictionary = measure.call()
	check(after.posture > before.posture * 1.25 and after.time < before.time * 0.95, "Cuerpo a cuerpo: más postura y más rápido")
	check(is_equal_approx(before.parry, 0.20) and is_equal_approx(after.parry, 0.25), "Parry de %.2f a %.2f s" % [before.parry, after.parry])
	check(after.spread < before.spread * 0.55, "Armas: la mitad de dispersión (%.4f → %.4f)" % [before.spread, after.spread])
	check(after.reload < before.reload * 0.7, "Recarga de %.2f a %.2f s" % [before.reload, after.reload])
	check(after.grenade.reach > 32.0 and after.grenade.radius > 5.3 and before.grenade.radius == Grenade.DATA.radius, "Granadas: llegan a %.0f m y abarcan %.1f m" % [after.grenade.reach, after.grenade.radius])
	check(is_equal_approx(after.weight, before.weight * 0.5), "Armaduras: pesan la mitad")
	check(is_equal_approx(after.passed, before.passed) and after.left > before.left + 10.0, "Paran lo mismo y se gastan menos (%.0f → %.0f)" % [before.left, after.left])
	check(after.passed_all < before.passed_all, "Y aguantan más antes de romperse")
	arena.progress.reset()
	arena.progress.apply(body)
	check(body.body_armor.wear_factor == 1.0 and body._melee.guard.practice == 1.0, "Sin mejoras, como al principio")


func _texts() -> void:
	for id in Catalog.ALL:
		check(Catalog.display_name(id).length() > 3 and Catalog.summary(id).ends_with("."), "%s tiene nombre y descripción" % id)
		var last := Catalog.summary(id)
		for rank in range(1, Catalog.max_rank(id) + 1):
			var text := Catalog.effect(id, rank)
			check(text != last and not "nan" in text and not "inf" in text, "El nivel %d de %s se distingue: %s" % [rank, id, text])
			# Lo que cabe en una fila del menú, a 13 px.
			check(ThemeDB.fallback_font.get_string_size("→  " + text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x < 488.0, "Cabe en su fila: %s" % text)
			last = text
	check("+40 %" in Catalog.effect(&"fuerza", 5), Catalog.effect(&"fuerza", 5))
	check("−30 %" in Catalog.effect(&"resistencia", 5), Catalog.effect(&"resistencia", 5))
	check("5,0 m/s" in Catalog.effect(&"atleticismo", 5), Catalog.effect(&"atleticismo", 5))
	check("+50 %" in Catalog.effect(&"agilidad", 5), Catalog.effect(&"agilidad", 5))
	check("+30 %" in Catalog.effect(&"cuerpo_a_cuerpo", 5), Catalog.effect(&"cuerpo_a_cuerpo", 5))
	check("−50 %" in Catalog.effect(&"armas_de_fuego", 5), Catalog.effect(&"armas_de_fuego", 5))
	check("−40 %" in Catalog.effect(&"armaduras", 5), Catalog.effect(&"armaduras", 5))
	for id in Catalog.ALL:
		print("  ", Catalog.display_name(id), ": ", Catalog.effect(id, 1), "  →  ", Catalog.effect(id, Catalog.max_rank(id)))


func _menu() -> void:
	await open(Melee, 1, true)
	var bot: CharacterBody3D = arena.brains[0].body
	bot.global_position = Vector3(8, 0, 12)
	var hud: CanvasLayer = arena.get_node("Instructions")
	# Sin ventaja no hay menú.
	player.take_damage(500.0)
	await until(func() -> bool: return arena.upgrades.is_open or not arena._waiting.has(player), arena.player_respawn_delay + 1.0)
	check(not arena.upgrades.is_open and arena.falls[player] == 1, "Sin puntos no sale el menú")
	check(await until(func() -> bool: return player.vitality.is_conscious(), 1.0), "Y reaparece como siempre")
	# Con ventaja, al rato de caer.
	arena.knockouts[player] = 5
	check(hud.get_node("BotHud").points_ahead() == 3, "El marcador anuncia los que darían: 5 − 2 = 3")
	player.take_damage(500.0)
	await frames(10)
	check(not arena.upgrades.is_open and not paused, "El menú espera a que se te vea caer")
	check(await until(func() -> bool: return arena.upgrades.is_open, 2.0), "Sale el menú")
	check(paused and arena.upgrades.visible and not hud.visible, "El juego queda en pausa y el marcador se esconde")
	check(arena.progress.available(player) == 3, "5 derribos − 2 caídas = 3 puntos")
	var waited: float = arena._waiting[player]
	check(waited < arena.player_respawn_delay - 1.0 and waited > arena.player_respawn_delay - 1.5, "A 1,2 s de caer (faltan %.2f)" % waited)
	var rows: Dictionary = arena.upgrades.rows
	# Con todo lo que se puede ofrecer y un perfil elegido, también cabe.
	player.look = {&"profile": &"shadow"}
	var full = arena.UpgradePanel.new()
	full.setup(arena.progress, player, arena.get_node("Instructions"))
	arena.add_child(full)
	full.visible = true
	await frames(3)
	for control in full.rows.values() + [full.continue_button, full.profile_button]:
		check(Rect2(Vector2.ZERO, Vector2(root.size)).encloses(control.get_global_rect()), "Todo ofrecido: cabe en la ventana")
	check(full.rows.size() == Catalog.ALL.size(), "Y no falta ninguna")
	full.free()
	player.look = {}
	check(rows.size() == arena.offered.size() and rows[&"fuerza"].has_focus(), "Una fila por mejora, con la primera marcada")
	await drawn(2)
	var frame: Rect2 = arena.upgrades.continue_button.get_parent().get_parent().get_parent().get_global_rect()
	check(Rect2(Vector2.ZERO, Vector2(1152, 648)).encloses(frame), "Cabe en la ventana: %s" % frame)
	# Al aparecer no hace caso: quien cae viene pulsando teclas.
	tap(KEY_ENTER)
	await click(rows[&"agilidad"])
	tap(KEY_ESCAPE)
	await drawn(1)
	check(arena.upgrades.is_open and arena.progress.available(player) == 3, "Lo que se pulsa al aparecer no compra ni cierra")
	await grace()
	await click(rows[&"agilidad"])
	await drawn(2)
	check(arena.progress.rank(player, &"agilidad") == 1 and arena.progress.available(player) == 2, "Un clic compra")
	check(player.stats.level(&"agilidad") == 0.0, "Pero no se nota hasta reaparecer")
	# Arriba, a la derecha y Enter: la habilidad de la fila de al lado.
	rows[&"fuerza"].grab_focus()
	tap(KEY_RIGHT)
	await drawn(2)
	check(rows[Abilities.LIGHTNING].has_focus(), "Las flechas pasan de una columna a otra")
	tap(KEY_ENTER)
	await drawn(2)
	check(arena.progress.rank(player, Abilities.LIGHTNING) == 1 and arena.progress.available(player) == 0, "Enter compra")
	check(arena.upgrades.continue_button.has_focus(), "Sin más que comprar, queda marcado Continuar")
	check(not arena.upgrades.buy(&"fuerza"), "Sin puntos no se compra")
	tap(KEY_ENTER)
	await drawn(2)
	check(not arena.upgrades.is_open and not paused and hud.visible, "Enter cierra y sigue la partida")
	check(player.stats.level(&"agilidad") == 0.0 and not player.vitality.is_conscious(), "Sigue en el suelo")
	await frames(90)
	check(not arena.upgrades.is_open, "No vuelve a salir por la misma caída")
	check(await until(func() -> bool: return player.vitality.is_conscious(), 4.0), "Reaparece")
	check(player.stats.level(&"agilidad") == 10.0 and player.abilities.rank(Abilities.LIGHTNING) == 1, "Con lo comprado")
	player._off_hand.choose(Abilities.LIGHTNING)
	await frames(2)
	check(player.abilities.selected == Abilities.LIGHTNING, "Y el relámpago listo para elegirlo")
	# Caer otra vez sin haber mejorado la marca.
	player.take_damage(500.0)
	await until(func() -> bool: return arena.upgrades.is_open or player.vitality.is_conscious(), 6.0)
	check(not arena.upgrades.is_open and arena.progress.available(player) == 0, "Repetir marca no da puntos")
	check(player.stats.level(&"agilidad") == 10.0 and arena.progress.total(player) == 2, "Caer no quita las mejoras")
	# Esc cierra el menú sin abrir la pausa, y lo que sobra se guarda.
	arena.knockouts[player] = 8
	player.take_damage(500.0)
	check(await until(func() -> bool: return arena.upgrades.is_open, 3.0), "Vuelve a salir")
	check(arena.progress.available(player) == 1, "8 − 4 = 4: uno más que los tres de antes")
	await grace()
	tap(KEY_ESCAPE)
	await drawn(2)
	check(not arena.upgrades.is_open and not paused, "Esc lo cierra y no abre la pausa")
	check(arena.progress.available(player) == 1, "El punto sin gastar se guarda")
	check(await until(func() -> bool: return player.vitality.is_conscious(), 4.0), "Reaparece")
	# La pausa y el menú no se pisan.
	player.take_damage(500.0)
	await frames(30)
	var pause: CanvasLayer = arena.get_node("PauseController")
	tap(KEY_ESCAPE)
	await drawn(2)
	check(paused and not arena.upgrades.is_open, "Esc en el suelo abre la pausa")
	await drawn(120)
	check(not arena.upgrades.is_open, "El menú no sale sobre la pausa")
	pause._set_frozen(false)
	check(await until(func() -> bool: return arena.upgrades.is_open, 3.0), "Sale al reanudar")
	arena.upgrades.close()
	# Reaparecer antes de tiempo (caída al vacío, partida nueva) cancela el ofrecimiento.
	await until(func() -> bool: return player.vitality.is_conscious(), 5.0)
	player.take_damage(500.0)
	await frames(20)
	arena._revive(player)
	await frames(120)
	check(not arena.upgrades.is_open and player.vitality.is_conscious(), "De pie ya no sale")
	# Dos que caen a la vez se cuentan las dos bajas.
	arena._note_hit(bot, player)
	arena._note_hit(player, bot)
	var before: int = arena.knockouts[player]
	player.take_damage(500.0)
	bot.take_damage(500.0)
	check(await until(func() -> bool: return arena.upgrades.is_open, 3.0), "Sale tras caer los dos")
	check(arena.knockouts[player] == before + 1 and arena.knockouts[bot] == 1, "Cada uno se lleva su baja")
	arena.upgrades.close()
	# Una baja que llega ya en el suelo (una granada): si da un punto más, vuelve a salir.
	await until(func() -> bool: return player.vitality.is_conscious() and bot.vitality.is_conscious(), 9.0)
	player.take_damage(500.0)
	await frames(100)
	if arena.upgrades.is_open:
		arena.upgrades.close()
	await frames(5)
	check(not arena.upgrades.is_open, "Ya se le ofreció")
	var due: int = arena.progress._records[player].earned
	arena.knockouts[player] = due + arena.falls[player]
	arena._note_hit(bot, player)
	bot.take_damage(500.0)
	check(await until(func() -> bool: return arena.upgrades.is_open, 0.5), "Con un punto nuevo se le ofrece otra vez")
	check(arena.progress._records[player].earned == due + 1, "Uno más")
	# Salir del mapa con el menú abierto no deja el juego en pausa.
	arena.free()
	arena = null
	await drawn(2)
	check(not paused, "Salir con el menú abierto reanuda el árbol")
	# Sin nadie al teclado.
	await open(Melee, 1, false)
	arena.knockouts[player] = 6
	player.take_damage(500.0)
	await until(func() -> bool: return arena.upgrades.is_open or player.vitality.is_conscious(), 6.0)
	check(not arena.upgrades.is_open and player.vitality.is_conscious(), "Un jugador sin teclado no ve el menú")
	check(arena.progress.available(player) == 5, "Aunque los puntos se apuntan")
	# Puntos de prueba.
	await open(Melee, 1, true, func(scene: Node) -> void: scene.test_points = 4)
	check(arena.progress.available(player) == 4, "Puntos de prueba")
	player.take_damage(500.0)
	check(await until(func() -> bool: return arena.upgrades.is_open, 3.0), "Con ellos el menú sale a la primera")
	arena.upgrades.close()


func _bots() -> void:
	await open(Melee, 5, false)
	var places := {}
	for i in arena.brains.size():
		places[arena.brains[i].body] = Vector3(-8 + i * 4, 0, 12)
		arena.brains[i].body.global_position = places[arena.brains[i].body]
	var bodies: Array = arena.brains.map(func(brain: Brain) -> CharacterBody3D: return brain.body)
	var base: float = bodies[0].vitality.max_vitality
	arena.knockouts[bodies[0]] = 4
	arena.knockouts[bodies[1]] = 2
	arena.knockouts[bodies[2]] = 2
	arena.knockouts[bodies[4]] = 1
	for body in bodies:
		body.take_damage(500.0)
	await frames(30)
	check(arena.progress.total(bodies[0]) == 0, "Mientras está en el suelo no ha comprado")
	check(await until(func() -> bool: return bodies.all(func(b: CharacterBody3D) -> bool: return b.vitality.is_conscious()), arena.bot_respawn_delay + 1.0), "Los bots reaparecen")
	check(arena.progress.total(bodies[0]) == 2 and arena.progress.available(bodies[0]) == 0, "4 − 1 = 3 puntos: un atributo y un poder")
	check(bodies[0].stats.level(&"fuerza") == 10.0 and bodies[0].abilities.owned() == [Abilities.LIGHTNING], "El primero, fuerza y relámpago")
	check(arena.progress.total(bodies[1]) == 0 and arena.progress.available(bodies[1]) == 1, "El segundo quiere un poder y ahorra")
	check(bodies[2].stats.level(&"resistencia") == 10.0 and arena.progress.total(bodies[2]) == 1, "El tercero, por la resistencia")
	check(arena.progress.total(bodies[4]) == 0 and bodies[4].stats.level(&"atleticismo") == 0.0, "1 − 1 = 0: nada")
	check(arena.progress.available(bodies[3]) == 0, "Con marcador negativo, tampoco")
	for body in bodies:
		check(is_equal_approx(body.vitality.available(), body.vitality.max_vitality) and is_equal_approx(body.stamina, body.max_stamina), "Reaparece entero")
	check(bodies[2].vitality.max_vitality > base and is_equal_approx(bodies[4].vitality.max_vitality, base), "La resistencia sube la vida")
	check(arena.brains[0]._last_health == bodies[0].vitality.available(), "El bot no confunde la vida nueva con un golpe")
	var orders := {}
	for i in 8:
		var order: Array[StringName] = arena._bot_upgrades(i)
		orders[order[0]] = true
		check(Catalog.ATTRIBUTES.all(func(id: StringName) -> bool: return id in order), "Cada bot pasa por los cuatro atributos")
		check(order.any(Catalog.is_ability) and Abilities.SUPER_JUMP not in order, "Y por los poderes que sabe usar")
	check(orders.size() == 8, "Ocho bots, ocho preferencias")
	# Cada perfil va primero a lo suyo.
	for id: StringName in Catalog.PROFILES:
		for wanted: StringName in Catalog.PROFILES[id].order:
			check(wanted in Catalog.ALL, "%s: %s existe" % [id, wanted])
	var book := Progress.new()
	book.add(bodies[0])
	book.gift(bodies[0], 13)
	var liked := Catalog.favorites(&"shadow", Catalog.ALL)
	book.buy_profile(bodies[0], liked, Catalog.BOT_MELEE)
	check(book.rank(bodies[0], &"sigilo") >= 2 and book.rank(bodies[0], Abilities.INVISIBILITY) >= 1 and book.rank(bodies[0], &"fuerza") == 0, "La sombra, primero sigilo e invisibilidad")
	check(Catalog.favorites(&"gunner", Catalog.useful(false, false)).find(&"armas_de_fuego") == -1, "Sin armas de fuego en el mapa, no las busca")
	book.gift(bodies[0], 200)
	book.buy_profile(bodies[0], liked, Catalog.BOT_MELEE)
	check(liked.all(func(id: StringName) -> bool: return book.rank(bodies[0], id) == Catalog.max_rank(id)) and book.rank(bodies[0], &"fuerza") > 0, "Con lo suyo al tope, lo demás")
	# El sprint mejorado necesita más sitio para frenar; sin mejorar, el de siempre.
	var runner: CharacterBody3D = bodies[4]
	var wall: CharacterBody3D = bodies[3]
	for body in bodies:
		body.global_position = Vector3(20, 0, 20)
	runner.global_position = Vector3.ZERO
	wall.global_position = Vector3(0, 0, -2.6)
	check(not arena.someone_ahead(runner, Vector3.FORWARD), "A 2,6 m todavía no frena")
	wall.global_position = Vector3(0, 0, -2.3)
	check(arena.someone_ahead(runner, Vector3.FORWARD), "A 2,3 m, sí")
	runner.stats.set_level(&"atleticismo", 50.0)
	wall.global_position = Vector3(0, 0, -2.9)
	check(arena.someone_ahead(runner, Vector3.FORWARD), "Con el sprint mejorado frena antes")


func _gun_arena() -> void:
	await open(Guns, 3, true)
	var bodies: Array = arena.brains.map(func(brain: Brain) -> CharacterBody3D: return brain.body)
	check(arena._upgrade_order() == Catalog.BOT_GUNS and not &"fuerza" in arena._bot_upgrades(1), "Con armas de fuego no compran fuerza")
	# Volarse a uno mismo resta una baja en el marcador, pero en las mejoras solo es una caída.
	arena.knockouts[player] = 3
	arena._note_hit(player, player)
	player.take_damage(0.0, 500.0)
	check(await until(func() -> bool: return arena.upgrades.is_open, 3.0), "Sale el menú")
	check(arena.knockouts[player] == 2 and arena.progress.available(player) == 2, "3 rivales − 1 caída = 2 puntos (%d)" % arena.progress.available(player))
	check("Derribos 3  −  caídas 1  =  2" in arena.upgrades._score.text, arena.upgrades._score.text)
	arena.upgrades.buy(&"resistencia")
	arena.upgrades.buy(&"resistencia")
	arena.upgrades.close()
	check(await until(func() -> bool: return player.vitality.is_conscious(), 5.0), "Reaparece")
	check(player.stats.level(&"resistencia") == 20.0 and is_equal_approx(player.vitality.available(), player.vitality.max_vitality), "Con dos niveles de resistencia y entero")
	check(player.inventory.items() == [&"pistol"] and player.armor == 0.0, "Y con la pistola de siempre")
	# Un bot mejorado y herido de casi toda la vida extra: al reiniciar no puede morir.
	arena.knockouts[bodies[2]] = 6
	bodies[2].take_damage(0.0, 500.0)
	check(await until(func() -> bool: return bodies[2].vitality.is_conscious() and arena.progress.total(bodies[2]) == 3, 8.0), "Un bot mejora: 5 puntos, dos atributos y un poder")
	check(bodies[2].vitality.max_vitality > Catalog.BASE.max_vitality, "También la vida")
	bodies[2].take_damage(0.0, bodies[2].vitality.max_vitality - 2.0)
	check(bodies[2].vitality.is_conscious(), "Le quedan 2 puntos de vida")
	# Con la partida decidida no se ofrece nada.
	arena.knockouts[player] = 19
	arena.falls[player] = 0
	arena._note_hit(bodies[0], player)
	bodies[0].take_damage(0.0, 500.0)
	await frames(3)
	check(arena.winner == player, "Gana el jugador")
	check(arena.progress.expected(player, arena.score_of(player) - 1) > 0 and arena.get_node("Instructions/BotHud").points_ahead() == 0, "El marcador ya no anuncia puntos que se van a borrar")
	player.take_damage(0.0, 500.0)
	await until(func() -> bool: return arena.upgrades.is_open or not arena._waiting.has(player), 5.0)
	check(not arena.upgrades.is_open, "Tras el final no sale el menú")
	check(await until(func() -> bool: return arena.winner == null, 10.0), "Empieza otra partida")
	await frames(3)
	for body: CharacterBody3D in arena.fighters:
		check(arena.progress.total(body) == 0 and arena.progress.available(body) == 0, "Sin mejoras ni puntos")
		check(body.vitality.is_conscious() and is_equal_approx(body.vitality.max_vitality, Catalog.BASE.max_vitality) and is_equal_approx(body.vitality.available(), Catalog.BASE.max_vitality), "Con la vida de partida")
		check(arena.falls[body] == 0 and arena.knockouts[body] == 0 and not arena._waiting.has(body), "Marcador a cero y nadie esperando")
		check(body.stats.level(&"resistencia") == 0.0 and is_equal_approx(body.stamina, body.max_stamina), "Y los atributos de siempre")


## Echar a alguien del mapa cuenta como derribarlo; salirse uno solo, no.
func _off_the_map() -> void:
	var below := Vector3(0, -9, 0)
	for scene in [Melee, Guns]:
		var tag := "patio" if scene == Melee else "armas"
		await open(scene, 2, true)
		var bot: CharacterBody3D = arena.brains[0].body
		var other: CharacterBody3D = arena.brains[1].body
		# Solo, o mucho después de que le dieran.
		for late in [false, true]:
			if late:
				arena._last_hits[bot] = [player, arena._clock - arena.CREDIT_TIME - 1.0]
			bot.global_position = below
			await frames(4)
			check(bot.vitality.is_conscious() and bot.global_position.y > -1.0, "Quien se sale solo vuelve en el acto (%s)" % tag)
			check(arena.falls[bot] == 0 and arena.knockouts[player] == 0, "Y no cuenta (%s)" % tag)
		if scene == Guns:
			arena._note_hit(player, player)
			player.global_position = below
			await frames(4)
			check(player.vitality.is_conscious() and arena.falls[player] == 0 and arena.knockouts[player] == 0, "Salirse con su propio cohete, tampoco")
		# Echado por otro.
		arena._note_hit(bot, player)
		bot.global_position = below
		await frames(4)
		check(not bot.vitality.is_conscious() and arena._waiting.has(bot), "Echado por otro queda fuera de combate (%s)" % tag)
		check(arena.falls[bot] == 1 and arena.knockouts[player] == 1, "Una caída y un derribo (%s)" % tag)
		check(arena.score_of(player) == 1, "Que vale para las mejoras (%s)" % tag)
		check(await until(func() -> bool: return bot.vitality.is_conscious(), arena.bot_respawn_delay + 1.0), "Reaparece tras la espera (%s)" % tag)
		await frames(20)
		check(bot.global_position.y > -1.0 and bot.is_on_floor() and not bot.is_knocked_down, "De pie en el mapa (%s)" % tag)
		check(arena.falls[bot] == 1 and arena.knockouts[player] == 1, "Contado una sola vez (%s)" % tag)
		# Quien ya había caído no cuenta dos veces por acabar fuera.
		arena._note_hit(bot, player)
		bot.take_damage(500.0, 500.0)
		await frames(4)
		bot.global_position = below
		await frames(30)
		check(arena.falls[bot] == 2 and arena.knockouts[player] == 2, "Ya derribado, no suma otra vez (%s)" % tag)
		# Al jugador le pasa lo mismo, y cobra sus puntos.
		arena._note_hit(player, other)
		player.global_position = below
		await frames(4)
		check(arena.falls[player] == 1 and arena.knockouts[other] == 1, "Un rival también puede echarte (%s)" % tag)
		check(await until(func() -> bool: return arena.upgrades.is_open, 3.0), "Y sale el menú (%s)" % tag)
		check(arena.progress.available(player) == 1, "2 − 1 = 1 punto (%s)" % tag)
		arena.upgrades.close()
		check(await until(func() -> bool: return player.vitality.is_conscious(), 5.0), "Vuelves (%s)" % tag)
		await frames(20)
		check(player.global_position.y > -1.0 and player.is_on_floor(), "Al mapa (%s)" % tag)
		if scene == Guns:
			arena.knockouts[player] = arena.frag_limit - 1
			await until(func() -> bool: return other.vitality.is_conscious(), 7.0)
			arena._note_hit(other, player)
			other.global_position = below
			await frames(4)
			check(arena.winner == player, "Echar a alguien también puede dar la partida")


func _disabled() -> void:
	await open(Melee, 2, true, func(scene: Node) -> void: scene.progression = false)
	var bot: CharacterBody3D = arena.brains[0].body
	arena.knockouts[player] = 9
	arena.knockouts[bot] = 9
	player.take_damage(500.0)
	bot.take_damage(500.0)
	await frames(8 * 60)
	check(player.vitality.is_conscious() and bot.vitality.is_conscious() and not paused and arena.upgrades == null, "Sin progresión no hay menú")
	check(arena.progress.total(bot) == 0 and arena.progress.available(player) == 0, "Ni puntos ni mejoras")
	check(not "mejoras" in arena.get_node("Instructions/Controls").text, "Ni se anuncia")
