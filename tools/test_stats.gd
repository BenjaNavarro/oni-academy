extends SceneTree
## Sistema de estadísticas: curvas, memoria, costos y su integración con el jugador.

const Catalog = preload("res://scripts/stats/stats_catalog.gd")
const Stats = preload("res://scripts/stats/character_stats.gd")
const AttrState = preload("res://scripts/stats/attribute_state.gd")
const Vitality = preload("res://scripts/stats/vitality_pool.gd")
const Posture = preload("res://scripts/stats/posture_pool.gd")
const FallImpact = preload("res://scripts/stats/fall_impact.gd")
const Melee = preload("res://scripts/player/melee/melee_catalog.gd")

var failures := 0
var checks := 0

class BotInput extends MovementInput:
	var move := Vector2.ZERO
	var held: Array[StringName] = []
	func get_move_vector() -> Vector2:
		return move
	func is_held(action: StringName) -> bool:
		return action in held
	func just_released(_action: StringName) -> bool:
		return false
	func get_strength(action: StringName) -> float:
		return 1.0 if action in held else 0.0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func near(a: float, b: float, eps := 0.001) -> bool:
	return absf(a - b) <= eps

func _run() -> void:
	_test_curves()
	_test_memory()
	_test_stats()
	_test_attribute_effects()
	_test_vitality()
	_test_posture()
	await _test_player()
	await _test_player_vitality()
	await _test_falls()
	await _test_collisions()
	print("Pruebas de estadísticas. Comprobaciones: ", checks, ". Fallos: ", failures)
	quit(1 if failures else 0)

func _def(id: StringName) -> Resource:
	return Catalog.attribute_definitions()[id]

func _test_curves() -> void:
	var def := _def(&"agilidad") # K = 50
	check(near(def.get_required_xp(0), 100.0) and near(def.get_required_xp(50), 400.0) and near(def.get_required_xp(100), 900.0), "XP necesaria 100/400/900")
	check(near(def.get_required_xp(1000), 44100.0), "XP necesaria nivel 1000")
	check(near(def.get_efficiency(0), 0.0) and near(def.get_efficiency(50), 0.5) and near(def.get_efficiency(200), 0.8), "Aprovechamiento N/(N+K)")
	check(def.get_efficiency(1000000.0) < 1.0, "Sin tope: nunca llega al 100 %")
	var gain_a: float = def.get_efficiency(101.0) - def.get_efficiency(100.0)
	var gain_b: float = def.get_efficiency(1001.0) - def.get_efficiency(1000.0)
	check(gain_a > 40.0 * gain_b, "Rendimientos decrecientes")
	var s := AttrState.new(def, 0.0)
	check(near(s.add_xp(100.0), 1.0, 0.0001) and near(s.level, 1.0, 0.0001), "100 XP = un nivel desde 0")
	var many := AttrState.new(def, 0.0)
	many.add_xp(100.0 + def.get_required_xp(1.0) + def.get_required_xp(2.0) * 0.5)
	check(near(many.level, 2.5, 0.0001), "XP repartida en varios niveles")
	check(near(AttrState.new(def, 0.0).add_xp(-50.0), 0.0) and near(AttrState.new(def, 0.0).add_xp(50.0, -1.0), 0.0), "XP negativa se ignora")
	check(near(Catalog.attribute_definitions()[&"atleticismo"].get_efficiency(25), 0.5), "Atleticismo K=25")

func _test_memory() -> void:
	var def := _def(&"fuerza")
	var s := AttrState.new(def, 30.0)
	s.level = 80.0
	s.historical_peak = 80.0
	check(near(s.retained_value(), 50.0), "Consolidado: 30 + 0,4 × 50")
	check(near(s.detrain(10.0), 10.0) and near(s.level, 70.0), "Pérdida por inactividad")
	check(near(s.detrain(1000.0), 20.0) and near(s.level, 50.0), "No baja del nivel consolidado")
	check(near(s.detrain(5.0), 0.0), "Sin más pérdida en el consolidado")
	var req: float = def.get_required_xp(50.0)
	var relearn := AttrState.new(def, 30.0)
	relearn.level = 50.0
	relearn.historical_peak = 80.0
	var fresh := AttrState.new(def, 50.0)
	check(near(relearn.add_xp(req / 3.0), 1.0, 0.0001), "Recuperar es ×3 más rápido")
	check(near(fresh.add_xp(req / 3.0), 1.0 / 3.0, 0.0001), "Sin historial: dificultad normal")
	var cross := AttrState.new(def, 30.0)
	cross.level = 79.5
	cross.historical_peak = 80.0
	cross.add_xp(0.5 * def.get_required_xp(79.0) / 3.0 + 0.5 * def.get_required_xp(80.0))
	check(near(cross.level, 80.5, 0.0001), "Al superar el máximo vuelve la dificultad normal")
	check(near(cross.historical_peak, 80.5, 0.0001), "Nuevo máximo histórico")
	var boosted := AttrState.new(def, 0.0)
	boosted.add_xp(100.0, 2.0)
	check(near(boosted.level, 1.0 + 100.0 / def.get_required_xp(1.0), 0.0001), "Multiplicador de aprendizaje acelera")

func _test_stats() -> void:
	var stats := Stats.new()
	for action in [&"jump", &"charged_jump", &"bunny_hop", &"dodge", &"dash", &"wall_jump", &"climb"]:
		check(stats.cost_factor(action) == 1.0, "Nivel 0 no cambia el costo de " + str(action))
	check(stats.cost_factor(&"inventada") == 1.0, "Acción sin definición")
	check(stats.max_stamina_multiplier() == 1.0 and stats.stamina_recovery_multiplier() == 1.0, "Recursos sin cambio a nivel 0")
	check(stats.efficiency(&"no_existe") == 0.0 and stats.level(&"no_existe") == 0.0, "Atributo desconocido")
	var trained := Stats.new({&"acrobacias": 100.0, &"agilidad": 100.0, &"resistencia": 100.0})
	var blended := 0.7 * (100.0 / 160.0) + 0.3 * (100.0 / 150.0)
	check(near(trained.cost_factor(&"dodge"), 1.0 - 0.30 * blended, 0.0001), "Costo de esquiva con dominio")
	check(trained.cost_factor(&"dodge") < 1.0 and trained.cost_factor(&"dodge") > 0.7, "Reducción acotada al máximo")
	check(near(trained.cost_factor(&"air_flip"), 1.0 - 0.30 * (100.0 / 160.0), 0.0001), "Acción sin secundario")
	check(near(trained.max_stamina_multiplier(), 1.0 + 0.5 * (100.0 / 140.0), 0.0001), "Estamina máxima por Resistencia")
	var huge := Stats.new({&"acrobacias": 1.0e9, &"agilidad": 1.0e9})
	check(huge.cost_factor(&"dodge") >= 0.70, "Nunca supera la reducción máxima")
	var a := Stats.new()
	var b := Stats.new()
	a.train(&"fuerza", 500.0)
	check(a.level(&"fuerza") > 0.0 and b.level(&"fuerza") == 0.0, "Instancias independientes")
	var events := [0]
	b.changed.connect(func(): events[0] += 1)
	b.train(&"fuerza", 100.0)
	check(events[0] == 1, "Entrenar emite changed")
	b.train(&"fuerza", 0.0)
	b.train(&"inventado", 100.0)
	check(events[0] == 1, "Sin cambios no emite")
	var trivial := Stats.new()
	trivial.train(&"fuerza", 100.0, Catalog.Difficulty.TRIVIAL)
	check(near(trivial.level(&"fuerza"), 0.01, 0.0001), "Actividad trivial: 1 % de XP")
	var reg := Stats.new()
	reg.register_action(&"dodge")
	check(near(reg.level(&"acrobacias"), 0.01, 0.0001) and near(reg.level(&"agilidad"), 0.005, 0.0001), "Acción da 100 % y 50 % de XP")
	reg.register_action(&"nada")
	b.detrain(&"fuerza", 10.0)
	check(Catalog.describe_level(0.0) == "Deficiente" and Catalog.describe_level(45.0) == "Decente" and Catalog.describe_level(999.0) == "Prodigiosa" and Catalog.describe_level(1200.0) == "Legendaria", "Descripciones cualitativas")

## Lo que aporta cada atributo a golpear, correr, girar y gastar. En el nivel 0 no cambia
## nada; en el 50, lo que prometen las arenas (ver progression_catalog.gd).
func _test_attribute_effects() -> void:
	var none := Stats.new()
	check(none.melee_power_multiplier() == 1.0 and none.weapon_load_relief() == 1.0 and none.stamina_cost_factor() == 1.0
		and none.sprint_speed_multiplier() == 1.0 and none.traction_multiplier() == 1.0 and none.dodge_recovery_factor() == 1.0,
		"Nivel 0: ningún efecto")
	var top := Stats.new({&"fuerza": 50.0, &"resistencia": 50.0, &"atleticismo": 50.0, &"agilidad": 50.0})
	check(near(top.melee_power_multiplier(), 1.4), "Fuerza 50: +40 % de daño y empuje")
	check(near(top.stamina_cost_factor(), 0.7), "Resistencia 50: −30 % de estamina")
	check(near(top.sprint_speed_multiplier(), 1.2), "Atleticismo 50: +20 % de sprint")
	check(near(top.traction_multiplier(), 1.5) and near(top.dodge_recovery_factor(), 0.5), "Agilidad 50: tracción y recuperación")
	var limit := Stats.new({&"fuerza": 1.0e9, &"resistencia": 1.0e9, &"atleticismo": 1.0e9, &"agilidad": 1.0e9})
	check(limit.stamina_cost_factor() > 0.4 and limit.dodge_recovery_factor() >= 0.0, "Ni en el límite sale gratis")

	# Fuerza en los golpes: daño y empuje suben igual en todos; la postura y el alcance, no.
	var strong := Stats.new({&"fuerza": 50.0})
	for kind in Melee.Kind.values():
		for aerial in [false, true]:
			var plain := Melee.technique(kind, Melee.Cut.STRAIGHT, false, aerial, none)
			var bare := Melee.technique(kind, Melee.Cut.STRAIGHT, false, aerial)
			var boosted := Melee.technique(kind, Melee.Cut.STRAIGHT, false, aerial, strong)
			var label := "%s%s" % [Melee.Kind.keys()[kind], " aérea" if aerial else ""]
			check(plain == bare, "%s: sin atributos no cambia nada" % label)
			check(near(boosted.trauma, plain.trauma * 1.4) and near(boosted.knockback, plain.knockback * 1.4), "%s: +40 %% de daño y empuje" % label)
			check(boosted.posture == plain.posture and boosted.topple == plain.topple and boosted.reach == plain.reach and boosted.stamina == plain.stamina,
				"%s: postura, equilibrio, alcance y costo, iguales" % label)
	# Y en el ritmo de las armas: ganan más las que más pesan.
	var saved := {}
	for weapon in Melee.WEAPONS:
		var kind: int = Melee.WEAPONS[weapon].kind
		var before := _strike_time(Melee.technique(kind, Melee.Cut.LEFT, false, false, none, weapon))
		var after := _strike_time(Melee.technique(kind, Melee.Cut.LEFT, false, false, strong, weapon))
		saved[weapon] = 1.0 - after / before
	check(saved[&"hammer"] > saved[&"staff"] and saved[&"staff"] > saved[&"katana"] and saved[&"katana"] > saved[&"baton"] and saved[&"baton"] > saved[&"knife"],
		"Cuanto más pesa el arma, más tiempo ahorra la Fuerza: %s" % saved)
	check(saved[&"hammer"] > 0.30 and saved[&"hammer"] < 0.33 and saved[&"knife"] < 0.06, "El martillo gana casi un tercio; la daga, apenas: %s" % saved)
	var heavy := Melee.technique(Melee.Kind.STAFF, Melee.Cut.LEFT, false, false, none, &"hammer")
	var quick := Melee.technique(Melee.Kind.STAFF, Melee.Cut.LEFT, false, false, strong, &"hammer")
	check(quick.windup < heavy.windup and quick.active < heavy.active and quick.recover < heavy.recover, "Prepara, golpea y se recupera antes")

	# Fijar niveles: exacto, sin memoria y avisando solo si cambia.
	var body := Stats.new({&"fuerza": 5.0})
	var events := [0]
	body.changed.connect(func(): events[0] += 1)
	body.set_level(&"fuerza", 25.0)
	body.set_level(&"fuerza", 25.0)
	body.set_level(&"inventado", 10.0)
	check(body.level(&"fuerza") == 25.0 and events[0] == 1, "Fija el nivel y avisa una vez")
	body.set_level(&"fuerza", 0.0)
	check(body.level(&"fuerza") == 0.0 and events[0] == 2, "Vuelve a cero")
	check(near(body.train(&"fuerza", 100.0), 1.0, 0.0001), "Sin memoria de lo que tuvo: 100 XP vuelven a ser un nivel")
	body.set_level(&"fuerza", -3.0)
	check(body.level(&"fuerza") == 0.0, "Nunca baja de cero")

func _strike_time(tech: Dictionary) -> float:
	return tech.windup + tech.active + tech.recover

func _make_player(profile: CharacterProfile) -> Array:
	var scene := preload("res://scenes/movement_test.tscn").instantiate()
	var p = scene.get_node("Player")
	var bot := BotInput.new()
	p.movement_input = bot
	p.add_child(bot)
	p.profile = profile
	root.add_child(scene)
	return [scene, p, bot]

## Dirección + toque de salto, como los bots.
func _dodge_left(bot) -> void:
	bot.move = Vector2.LEFT
	bot.emit_action(&"jump", true)
	bot.emit_action(&"jump", false)
	bot.move = Vector2.ZERO

func _test_player() -> void:
	# Perfil sin atributos: comportamiento idéntico al anterior.
	var base := _make_player(CharacterProfile.new())
	var p = base[1]
	for frame in 4:
		await physics_frame
	check(p.max_stamina == 100.0 and p.stamina == 100.0, "Estamina base intacta")
	check(p.action_cost(p.dodge_stamina_cost, &"dodge") == p.dodge_stamina_cost, "Costo base intacto")
	_dodge_left(base[2])
	await physics_frame
	check(p.is_dodging and p.stamina == 100.0 - p.dodge_stamina_cost, "Esquiva cuesta lo mismo sin atributos")
	var base_stats = p.stats
	var base_max: float = p.max_stamina
	base[0].queue_free()
	await process_frame

	# Personaje entrenado: costos menores y más estamina.
	var profile := CharacterProfile.new()
	profile.attribute_levels = {&"acrobacias": 100.0, &"agilidad": 100.0, &"resistencia": 100.0}
	var trained := _make_player(profile)
	var q = trained[1]
	for frame in 4:
		await physics_frame
	var expected_max := 100.0 * (1.0 + 0.5 * (100.0 / 140.0))
	# Dominio de la esquiva y, aparte, lo que abarata la Resistencia cualquier acción.
	var expected_cost: float = q.dodge_stamina_cost * (1.0 - 0.30 * (0.7 * (100.0 / 160.0) + 0.3 * (100.0 / 150.0))) * (1.0 - 0.54 * (100.0 / 140.0))
	check(near(q.max_stamina, expected_max) and near(q.stamina, expected_max), "Estamina máxima por Resistencia")
	_dodge_left(trained[2])
	await physics_frame
	check(q.is_dodging and near(q.stamina, expected_max - expected_cost), "Esquiva entrenada cuesta menos")
	check(q.dodge_stamina_cost == 8.0, "Costo base del inspector no se modifica")
	# Un personaje no afecta al otro.
	check(base_max == 100.0 and base_stats != q.stats, "Estadísticas por personaje")
	# Entrenar en juego actualiza el máximo.
	var before: float = q.max_stamina
	q.stats.train(&"resistencia", 200000.0)
	check(q.max_stamina > before, "Entrenar Resistencia sube la estamina máxima")
	q.stamina = 5.0
	var recover_before: float = q.stats.stamina_recovery_multiplier()
	check(recover_before > 1.0, "Recuperación mejorada")
	trained[0].queue_free()
	await process_frame

func _test_vitality() -> void:
	var v := Vitality.new(100.0)
	var changes := []
	v.state_changed.connect(func(new_state): changes.append(new_state))
	check(v.available() == 100.0 and v.is_conscious(), "Parte saludable")
	v.take_damage(25.0)
	check(v.available() == 75.0 and v.is_conscious(), "Impacto: trauma, sigue consciente")
	v.take_damage(0.0, 30.0)
	check(v.available() == 45.0 and v.wounds == 30.0 and v.trauma == 25.0, "Herida reduce lo disponible")
	v.take_damage(45.0)
	check(v.trauma == 70.0 and v.available() == 0.0 and v.state == Vitality.State.UNCONSCIOUS, "Trauma máximo: inconsciente")
	check(changes == [Vitality.State.UNCONSCIOUS], "Una sola notificación")
	v.take_damage(10.0)
	check(v.trauma == 70.0 and changes.size() == 1, "El trauma no excede lo no herido")
	v.tick(2.0, 10.0)
	check(near(v.trauma, 50.0) and v.state == Vitality.State.UNCONSCIOUS, "Sigue inconsciente sobre el umbral")
	v.tick(1.0, 10.0)
	check(near(v.trauma, 40.0) and v.is_conscious() and near(v.available(), 30.0), "Despierta debilitado con la herida")
	check(changes == [Vitality.State.UNCONSCIOUS, Vitality.State.CONSCIOUS], "Notifica el despertar")
	v.tick(10.0, 10.0)
	check(v.trauma == 0.0 and v.wounds == 30.0 and v.available() == 70.0, "Descansar no cura heridas")
	v.treat(30.0)
	check(v.wounds == 0.0 and v.available() == 100.0, "Tratamiento cura heridas")
	var w := Vitality.new(100.0)
	w.take_damage(0.0, 0.0, 2.0)
	w.tick(1.0, 0.0)
	check(near(w.wounds, 2.0), "Sangrado agrega heridas")
	w.bandage()
	w.tick(5.0, 0.0)
	check(near(w.wounds, 2.0), "Vendaje detiene el sangrado")
	var h := Vitality.new(100.0)
	h.take_damage(0.0, 60.0)
	h.take_damage(40.0)
	check(h.state == Vitality.State.UNCONSCIOUS, "Herido, el trauma restante basta para desmayar")
	h.tick(100.0, 1.0)
	check(h.state == Vitality.State.CONSCIOUS and h.wounds == 60.0, "Se recupera con la herida")
	var d := Vitality.new(50.0)
	var deaths := []
	d.state_changed.connect(func(new_state): deaths.append(new_state))
	d.take_damage(0.0, 50.0)
	check(d.is_dead() and deaths == [Vitality.State.DEAD], "Heridas al máximo: muerte")
	d.treat(50.0)
	d.take_damage(10.0)
	d.tick(10.0, 5.0)
	check(d.is_dead() and d.wounds == 50.0 and deaths.size() == 1, "Un muerto no revive ni recibe más")
	var shrink := Vitality.new(100.0)
	shrink.take_damage(0.0, 40.0)
	shrink.set_max(30.0)
	check(shrink.is_dead(), "Reducir el máximo bajo las heridas mata")
	var stats := Stats.new()
	check(stats.vitality_multiplier() == 1.0 and stats.trauma_recovery_multiplier() == 1.0 and stats.wake_ratio() == 0.6, "Vitalidad base sin atributos")
	var strong := Stats.new({&"resistencia": 100.0, &"mentalidad": 100.0})
	check(near(strong.vitality_multiplier(), 1.0 + 0.3 * (100.0 / 140.0), 0.0001) and near(strong.wake_ratio(), 0.6 + 0.3 * (100.0 / 180.0), 0.0001), "Resistencia y Mentalidad")
	var tough := Vitality.new(100.0)
	tough.wake_ratio = strong.wake_ratio()
	tough.take_damage(100.0)
	tough.tick(1.0, 38.0)
	var frail := Vitality.new(100.0)
	frail.take_damage(100.0)
	frail.tick(1.0, 38.0)
	check(tough.is_conscious() and not frail.is_conscious(), "Mentalidad adelanta el despertar")

func _test_player_vitality() -> void:
	var profile := CharacterProfile.new()
	profile.max_vitality = 80.0
	var base := _make_player(profile)
	var p = base[1]
	for frame in 4:
		await physics_frame
	check(p.vitality.max_vitality == 80.0 and p.vitality.available() == 80.0, "Vitalidad máxima desde el perfil")
	p.take_damage(80.0)
	check(p.vitality.state == Vitality.State.UNCONSCIOUS, "Daño llega al jugador")
	_dodge_left(base[2])
	await physics_frame
	check(not p.is_dodging and p.stamina == p.max_stamina, "Inconsciente no esquiva ni gasta estamina")
	for frame in 60 * 100:
		await physics_frame
		if p.vitality.is_conscious():
			break
	check(p.vitality.is_conscious() and p.vitality.trauma < 80.0, "Recupera la conciencia con el tiempo")
	base[0].queue_free()
	await process_frame
	var strong := CharacterProfile.new()
	strong.attribute_levels = {&"resistencia": 100.0}
	var trained := _make_player(strong)
	var q = trained[1]
	for frame in 4:
		await physics_frame
	check(near(q.vitality.max_vitality, 100.0 * (1.0 + 0.3 * (100.0 / 140.0)), 0.0001), "Resistencia sube la vitalidad máxima")
	trained[0].queue_free()
	await process_frame

func _test_posture() -> void:
	var p := Posture.new(100.0)
	var events := []
	p.posture_broken.connect(func(): events.append("rota"))
	p.posture_recovered.connect(func(): events.append("recuperada"))
	check(p.current == 100.0 and p.ratio() == 1.0 and not p.is_broken, "Parte completa")
	check(not p.lose(30.0, 1.0) and p.current == 70.0, "Pérdida parcial")
	p.tick(0.5, 20.0)
	check(p.current == 70.0 and near(p.recovery_left, 0.5), "Espera antes de recuperar")
	p.tick(0.5, 20.0)
	p.tick(1.0, 20.0)
	check(near(p.current, 90.0), "Recupera tras la espera")
	p.tick(5.0, 20.0)
	check(p.current == 100.0, "No supera el máximo")
	check(not p.lose(0.0, 1.0) and not p.lose(-5.0, 1.0) and p.recovery_left == 0.0, "Pérdida nula no reinicia la espera")
	check(p.lose(150.0, 1.0) and p.current == 0.0 and p.is_broken and events == ["rota"], "Se rompe una vez")
	check(not p.lose(10.0, 1.0) and events == ["rota"], "No se rompe dos veces")
	var wait := p.recovery_left
	p.lose(10.0, 9.0)
	check(p.recovery_left == wait, "Rota, los golpes no alargan la espera")
	check(p.recovery_left >= p.break_delay, "Espera extra al romperse")
	p.tick(1.0, 20.0)
	p.tick(1.0, 20.0)
	check(near(p.current, 20.0) and p.is_broken, "Sigue roto bajo el umbral")
	p.tick(1.5, 20.0)
	check(near(p.current, 50.0) and not p.is_broken and events == ["rota", "recuperada"], "Vuelve a servir al 50 %")
	p.set_max(40.0)
	check(p.current == 40.0 and p.max_posture == 40.0, "Reducir el máximo recorta la postura")
	var impact := FallImpact.evaluate(9.0, 10.0, 6.0, 18.0, 8.0, 6.0, 12.0)
	check(impact.trauma == 0.0 and impact.wounds == 0.0 and near(impact.posture, 36.0), "Caída leve: solo postura")
	impact = FallImpact.evaluate(14.0, 10.0, 6.0, 18.0, 8.0, 6.0, 12.0)
	check(near(impact.trauma, 24.0) and impact.wounds == 0.0 and near(impact.posture, 96.0), "Caída media: trauma")
	impact = FallImpact.evaluate(20.0, 10.0, 6.0, 18.0, 8.0, 6.0, 12.0)
	check(near(impact.trauma, 60.0) and near(impact.wounds, 16.0), "Caída alta: trauma y heridas")
	var halved := FallImpact.evaluate(20.0, 10.0, 6.0, 18.0, 8.0, 6.0, 12.0, 0.5)
	check(near(halved.trauma, 30.0) and near(halved.wounds, 8.0) and near(halved.posture, 84.0), "Factor escala todo")
	check(FallImpact.evaluate(20.0, 10.0, 6.0, 18.0, 8.0, 6.0, 12.0, -1.0).trauma == 0.0, "Factor negativo se acota")
	var stats := Stats.new()
	check(stats.posture_max_multiplier() == 1.0 and stats.posture_recovery_multiplier() == 1.0 and stats.fall_damage_factor() == 1.0, "Sin atributos no hay cambios")
	var fit := Stats.new({&"fuerza": 100.0, &"agilidad": 100.0, &"acrobacias": 100.0})
	check(near(fit.posture_max_multiplier(), 1.0 + 0.3 * (100.0 / 140.0), 0.0001) and near(fit.posture_recovery_multiplier(), 1.0 + 0.5 * (100.0 / 150.0), 0.0001) and near(fit.fall_damage_factor(), 1.0 - 0.5 * (100.0 / 160.0), 0.0001), "Fuerza, Agilidad y Acrobacias")

## Deja caer un personaje desde `height` metros (con velocidad inicial hacia abajo) y espera el impacto.
func _drop(height: float, profile: CharacterProfile, roll: bool, initial_speed := 0.0) -> Array:
	var world := Node3D.new()
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(100, 1, 100)
	floor_shape.shape = box
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0, -0.5, 0)
	world.add_child(floor_body)
	var p = preload("res://scenes/player.tscn").instantiate()
	p.get_node("CollisionShape3D").shape = p.get_node("CollisionShape3D").shape.duplicate()
	p.position = Vector3(0, height, 0)
	var bot := BotInput.new()
	p.movement_input = bot
	p.add_child(bot)
	if profile:
		p.profile = profile
	world.add_child(p)
	root.add_child(world)
	if roll:
		p.abilities.set_rank(&"acrobatics", 1)
	p.velocity.y = -initial_speed
	var pressed := false
	for frame in 600:
		if roll and not pressed and p._time_until_landing(p.landing_roll_window) <= p.landing_roll_window:
			bot.action_pressed.emit(&"crouch")
			pressed = true
		await physics_frame
		if p.is_on_floor() and frame > 2:
			break
	await physics_frame
	return [world, p]

func _test_falls() -> void:
	var small := await _drop(1.5, null, false)
	var p = small[1]
	check(p.last_fall_speed == 0.0 and p.posture.current == p.posture.max_posture and p.vitality.trauma == 0.0, "Caída corta no daña")
	small[0].queue_free()
	await process_frame

	var high := await _drop(20.0, null, false)
	p = high[1]
	var speed: float = p.last_fall_speed
	var expected := FallImpact.evaluate(speed, p.fall_trauma_min_speed, p.fall_trauma_per_speed, p.fall_wound_min_speed, p.fall_wounds_per_speed, p.fall_posture_min_speed, p.fall_posture_per_speed)
	check(speed > 18.0 and speed < 21.0, "Velocidad de impacto razonable: " + str(speed))
	check(near(p.vitality.trauma, expected.trauma, 0.5) and near(p.vitality.wounds, expected.wounds, 0.01), "Daño de una caída alta")
	check(p.vitality.wounds > 0.0 and p.vitality.trauma > 0.0, "Trauma y heridas")
	check(p.is_exposed, "Queda expuesto")
	var hud = p.get_node("BhopDebugger")
	hud._update_resources()
	check(hud.posture_label.text.contains("EXPUESTO") and hud.vitality_label.text.contains("heridas"), "Panel F3 muestra postura y vitalidad")
	check(not p._spend_stamina(8.0, &"dodge") and p.stamina == p.max_stamina, "Expuesto no ejecuta acciones")
	var unrolled_trauma: float = p.vitality.trauma
	for frame in 400:
		await physics_frame
	check(not p.is_exposed and p._spend_stamina(8.0, &"dodge"), "Recupera la postura y vuelve a actuar")
	high[0].queue_free()
	await process_frame

	# Cada caída ocurre sola: dos personajes en el mismo punto chocarían entre sí.
	var medium := await _drop(8.0, null, false, 10.0)
	var normal_trauma: float = medium[1].vitality.trauma
	var normal_posture: float = medium[1].posture.current
	medium[0].queue_free()
	await process_frame
	var rolled := await _drop(8.0, null, true, 10.0)
	var rolled_trauma: float = rolled[1].vitality.trauma
	check(normal_trauma > 0.0 and near(rolled_trauma, normal_trauma * 0.4, 0.5), "La rodada amortigua al 40 por ciento: " + str(rolled_trauma) + " frente a " + str(normal_trauma))
	check(rolled[1].posture.current > normal_posture, "La rodada conserva postura")
	rolled[0].queue_free()
	await process_frame

	var acrobat := CharacterProfile.new()
	acrobat.attribute_levels = {&"acrobacias": 100.0}
	var trained := await _drop(8.0, acrobat, false, 10.0)
	check(near(trained[1].vitality.trauma, normal_trauma * (1.0 - 0.5 * (100.0 / 160.0)), 0.5), "Acrobacias reducen el daño")
	trained[0].queue_free()
	await process_frame

## Piso, una pared a `wall_distance` metros al frente (-Z) y, opcional, una caja física delante.
func _wall_world(wall_distance: float, with_box := false) -> Array:
	var world := Node3D.new()
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(100, 1, 100)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0, -0.5, 0)
	world.add_child(floor_body)
	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(20, 6, 1)
	wall_shape.shape = wall_box
	wall.add_child(wall_shape)
	wall.position = Vector3(0, 3, -wall_distance - 0.5)
	world.add_child(wall)
	if with_box:
		var crate: RigidBody3D = preload("res://scenes/PhysicsBox.tscn").instantiate()
		crate.position = Vector3(0, 0.5, -1.5)
		world.add_child(crate)
	var p = preload("res://scenes/player.tscn").instantiate()
	p.get_node("CollisionShape3D").shape = p.get_node("CollisionShape3D").shape.duplicate()
	p.position = Vector3(0, 0.01, 0)
	var bot := BotInput.new()
	p.movement_input = bot
	p.add_child(bot)
	world.add_child(p)
	root.add_child(world)
	return [world, p, bot]

func _run_into_wall(frames: int, forward: bool, sprint: bool, launch := 0.0, with_box := false, distance := 12.0) -> Array:
	var w := _wall_world(distance, with_box)
	var p = w[1]
	var bot = w[2]
	var hits := []
	p.collided.connect(func(speed): hits.append(speed))
	for frame in 3:
		await physics_frame
	if forward:
		bot.move = Vector2(0, -1)
	if sprint:
		bot.held.append(&"sprint")
	if launch > 0.0:
		p.velocity.z = -launch
	for frame in frames:
		await physics_frame
	return [w[0], p, hits]

func _test_collisions() -> void:
	# Caminar contra una pared no hace daño.
	var walk := await _run_into_wall(240, true, false)
	check(walk[2].is_empty() and walk[1].posture.current == walk[1].posture.max_posture, "Caminar contra la pared no daña")
	walk[0].queue_free()
	await process_frame

	# Correr: un golpe leve de postura, y mantener la tecla no lo repite.
	var run := await _run_into_wall(480, true, true)
	var rp = run[1]
	var run_expected := FallImpact.evaluate(rp.last_collision_speed, rp.collision_trauma_min_speed, rp.collision_trauma_per_speed, rp.collision_wound_min_speed, rp.collision_wounds_per_speed, rp.collision_posture_min_speed, rp.collision_posture_per_speed)
	check(run[2].size() == 1, "Un solo golpe aunque se siga corriendo contra la pared: " + str(run[2]))
	check(rp.last_collision_speed >= 4.0 and rp.last_collision_speed < 8.0, "Velocidad de choque al correr: " + str(rp.last_collision_speed))
	check(run_expected.posture > 0.0 and rp.vitality.trauma == 0.0 and rp.vitality.wounds == 0.0, "Correr contra la pared solo cuesta postura")
	run[0].queue_free()
	await process_frame

	# Un golpe fuerte (esquiva, bunny hop, etc.): trauma y postura, sin heridas.
	var hard := await _run_into_wall(20, false, false, 12.0, false, 1.2)
	var hp = hard[1]
	var hard_expected := FallImpact.evaluate(hp.last_collision_speed, hp.collision_trauma_min_speed, hp.collision_trauma_per_speed, hp.collision_wound_min_speed, hp.collision_wounds_per_speed, hp.collision_posture_min_speed, hp.collision_posture_per_speed)
	check(hard[2].size() == 1 and hp.last_collision_speed > 8.0 and hp.last_collision_speed <= 12.0, "Choque fuerte registrado: " + str(hard[2]))
	check(near(hp.vitality.trauma, hard_expected.trauma, 0.5) and hp.vitality.trauma > 0.0 and hp.vitality.wounds == 0.0, "Choque fuerte: trauma")
	check(near(hp.posture.max_posture - hp.posture.current, hard_expected.posture, 0.5), "Choque fuerte: postura")
	hard[0].queue_free()
	await process_frame

	# Un dash a toda velocidad se acota y rompe el equilibrio sin matar.
	var dash_world := _wall_world(3.0)
	var dp = dash_world[1]
	for frame in 20:
		await physics_frame
	dp.start_dash()
	check(dp.is_dashing, "El dash arranca")
	for frame in 40:
		await physics_frame
	check(near(dp.last_collision_speed, dp.collision_cap_speed, 0.001) and dp.is_exposed, "Dash contra la pared: velocidad acotada " + str(dp.last_collision_speed))
	check(dp.vitality.is_conscious() and dp.vitality.wounds > 0.0 and dp.vitality.wounds < 20.0, "El dash hiere pero no mata: " + str(dp.vitality.wounds))
	dash_world[0].queue_free()
	await process_frame

	# Empujar una caja física no es un choque.
	var box := await _run_into_wall(120, true, true, 0.0, true)
	check(box[2].is_empty() and box[1].posture.current == box[1].posture.max_posture, "Empujar cajas no daña")
	box[0].queue_free()
	await process_frame

	# Un agarre o salto de pared durante la espera anula el choque.
	var grab := _wall_world(12.0)
	var gp = grab[1]
	for frame in 3:
		await physics_frame
	gp._wall._wall_jump_control_remaining = 0.5
	gp._apply_collision_impact(10.0)
	check(gp.last_collision_speed == 0.0 and gp.posture.current == gp.posture.max_posture, "Salto de pared anula el choque")
	gp._wall._wall_jump_control_remaining = 0.0
	gp._apply_collision_impact(10.0)
	check(gp.last_collision_speed == 10.0 and gp.posture.current < gp.posture.max_posture, "Sin contacto buscado, el choque cuenta")
	grab[0].queue_free()
	await process_frame
