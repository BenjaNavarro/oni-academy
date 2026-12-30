extends RefCounted
## Cómo es cada personaje: su cuerpo, su skin, la mano y el arma que prefiere y, si es un bot,
## cómo se comporta. Hay uno para ti y uno por bot. Qué se puede elegir, lo elegido y su
## archivo; lo aplican person.gd (aspecto), body_shape.gd (medidas) y bot_brain.gd
## (comportamiento).

const Skins = preload("res://scripts/character/skin_catalog.gd")
const Person = preload("res://scripts/character/person.gd")
const Floor = preload("res://scripts/shooter/shooter_catalog.gd")
const Upgrades = preload("res://scripts/progression/progression_catalog.gd")

## Páginas del menú.
enum Page { LOOK, BODY, SIZES, BEHAVIOR }
const PAGE_NAMES := {Page.LOOK: "Aspecto y preferencias", Page.BODY: "Cuerpo", Page.SIZES: "Medidas", Page.BEHAVIOR: "Comportamiento"}

const PLAYER := 0
const BOTS := 8
## Estatura (cm) y peso (kg) del modelo tal como viene.
const HEIGHT := 178
const WEIGHT := 72
const SEXES := [&"female", &"male"]
const SEX_NAMES := {&"female": "Mujer", &"male": "Hombre"}
const STYLES := [&"normal", &"aggressive", &"defensive", &"evasive", &"backstab"]
const STYLE_NAMES := {&"normal": "Normal", &"aggressive": "Agresivo", &"defensive": "Defensivo", &"evasive": "Escurridizo", &"backstab": "Por la espalda"}
const STYLE_HINTS := {
	&"normal": "Según su dificultad.",
	&"aggressive": "Ataca sin descanso y se cubre poco.",
	&"defensive": "Espera cubierto y responde.",
	&"evasive": "Esquiva casi todo y no se queda quieto.",
	&"backstab": "Busca la espalda de quien no lo mira.",
}

## Barras. [id, nombre, página, mínimo, máximo, paso, valor inicial, explicación].
const SLIDERS := [
	[&"height", "Altura", Page.BODY, 160, 196, 2, HEIGHT, "Más alto: llegas más lejos, pero eres un blanco mayor."],
	[&"weight", "Peso", Page.BODY, 50, 120, 2, WEIGHT, "Más peso: cuesta más tirarte y arrancas más lento."],
	[&"fat", "Gordura", Page.BODY, 0, 10, 1, 0, "Barriga, cadera y papada. Solo se ve."],
	[&"head_height", "Altura de la cabeza", Page.SIZES, -5, 5, 1, 0, ""],
	[&"head_width", "Anchura de la cabeza", Page.SIZES, -5, 5, 1, 0, ""],
	[&"neck_length", "Largo del cuello", Page.SIZES, -5, 5, 1, 0, ""],
	[&"neck_width", "Ancho del cuello", Page.SIZES, -5, 5, 1, 0, ""],
	[&"shoulder_height", "Alto de los hombros", Page.SIZES, -5, 5, 1, 0, ""],
	[&"shoulder_width", "Ancho de los hombros", Page.SIZES, -5, 5, 1, 0, ""],
	[&"chest", "Tamaño del pecho", Page.SIZES, -5, 5, 1, 0, ""],
	[&"waist", "Grosor de la cintura", Page.SIZES, -5, 5, 1, 0, ""],
	[&"arm_size", "Tamaño de los brazos", Page.SIZES, -5, 5, 1, 0, ""],
	[&"arm_length", "Largo de los brazos", Page.SIZES, -5, 5, 1, 0, ""],
	[&"leg_length", "Largo de las piernas", Page.SIZES, -5, 5, 1, 0, ""],
	[&"thigh", "Ancho de los muslos", Page.SIZES, -5, 5, 1, 0, ""],
	[&"calf", "Ancho de pantorrillas", Page.SIZES, -5, 5, 1, 0, ""],
	[&"skill", "Destreza", Page.BEHAVIOR, -5, 5, 1, 0, "Por encima o por debajo de la dificultad elegida."],
	[&"accuracy", "Puntería", Page.BEHAVIOR, 0, 10, 1, 5, "Cuánto se le van los tiros."],
	[&"alertness", "Atención", Page.BEHAVIOR, 0, 10, 1, 5, "Lo que tarda en verte y desde dónde te oye."],
	[&"camping", "Acampar", Page.BEHAVIOR, 0, 10, 1, 0, "Cuánto se queda quieto vigilando en vez de buscarte."],
	[&"strafing", "Desplazamiento lateral", Page.BEHAVIOR, 0, 10, 1, 5, "Cuánto se mueve de lado mientras pelea."],
]

## Tipos de cuerpo: ponen peso, gordura y medidas de una vez. La altura la dejan igual.
const BUILDS := [
	["Medio", {}],
	["Delgado", {&"weight": 60, &"shoulder_width": -2, &"chest": -2, &"waist": -2, &"arm_size": -3, &"thigh": -2, &"calf": -1, &"neck_width": -1}],
	["Atlético", {&"weight": 80, &"shoulder_width": 2, &"chest": 2, &"waist": -1, &"arm_size": 2, &"thigh": 1, &"calf": 1, &"neck_width": 1}],
	["Musculoso", {&"weight": 96, &"shoulder_width": 4, &"shoulder_height": 1, &"chest": 4, &"arm_size": 5, &"thigh": 3, &"calf": 2, &"neck_width": 4, &"neck_length": -1}],
	["Corpulento", {&"weight": 104, &"fat": 5, &"shoulder_width": 2, &"chest": 2, &"waist": 2, &"arm_size": 2, &"thigh": 2, &"calf": 1, &"neck_width": 3}],
	["Gordo", {&"weight": 118, &"fat": 10, &"waist": 3, &"chest": 1, &"arm_size": 2, &"thigh": 3, &"calf": 2, &"neck_width": 4, &"neck_length": -2, &"head_width": 1}],
	["Espigado", {&"weight": 66, &"neck_length": 3, &"arm_length": 3, &"leg_length": 4, &"shoulder_width": -1, &"arm_size": -2, &"thigh": -2, &"calf": -2}],
]
const CUSTOM_BUILD := "A medida"

## Dónde se guarda. Las pruebas lo cambian para no tocar lo del jugador.
static var path := "user://personajes.cfg"
## Personaje (0 = tú, 1..8 = los bots) -> lo elegido.
static var _roster := {}


## Con qué cara empieza cada uno (tú y los bots): sexo, piel, peinado y color de pelo.
const FACES := [
	[&"female", &"medium", &"ponytail01", &"black"], [&"male", &"light", &"short04", &"brown"], [&"female", &"dark", &"afro01", &"black"],
	[&"male", &"medium", &"short01", &"black"], [&"female", &"light", &"bob01", &"red"], [&"male", &"dark", &"none", &"black"],
	[&"female", &"tan", &"braid01", &"brown"], [&"male", &"tan", &"short02", &"black"], [&"female", &"light", &"short03", &"blond"],
]


static func defaults(who := PLAYER) -> Dictionary:
	var face: Array = FACES[who]
	var look := {&"skin": Skins.DEFAULT, &"cloth": &"", &"sex": face[0], &"tone": face[1], &"hair": face[2], &"hair_color": face[3], &"profile": Upgrades.BALANCED, &"left_handed": false, &"weapon": &"", &"style": &"normal", &"jumpy": false}
	for row in SLIDERS:
		look[row[0]] = row[6]
	return look


## Lo elegido para ese personaje. Es el de verdad: cambiarlo lo cambia.
static func of(who: int) -> Dictionary:
	if not _roster.has(who):
		_roster[who] = defaults(who)
	return _roster[who]


static func reset(who: int) -> void:
	_roster[who] = defaults(who)


static func forget() -> void:
	_roster.clear()


static func slider(id: StringName) -> Array:
	for row in SLIDERS:
		if row[0] == id:
			return row
	return []


static func step(who: int, id: StringName, dir: int) -> void:
	var row := slider(id)
	of(who)[id] = clampi(int(of(who)[id]) + dir * int(row[5]), row[3], row[4])


## Armas que pueden ser la favorita, sin las que solo salen en ocasiones.
static func weapons() -> Array[StringName]:
	var list: Array[StringName] = [&""]
	for id: StringName in Floor.ITEMS:
		if Floor.ITEMS[id].kind in [Floor.Kind.MELEE, Floor.Kind.WEAPON]:
			list.append(id)
	return list


static func weapon_name(id: StringName) -> String:
	return "Ninguna" if id == &"" else String(Floor.ITEMS[id].name)


## Qué tipo de cuerpo coincide con sus medidas, o -1.
static func build_of(look: Dictionary) -> int:
	for i in BUILDS.size():
		if _build_ids().all(func(id: StringName) -> bool: return look[id] == BUILDS[i][1].get(id, slider(id)[6])):
			return i
	return -1


static func use_build(look: Dictionary, index: int) -> void:
	for id in _build_ids():
		look[id] = BUILDS[index][1].get(id, slider(id)[6])


static func _build_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for row in SLIDERS:
		if row[2] in [Page.BODY, Page.SIZES] and row[0] != &"height":
			ids.append(row[0])
	return ids


# --- LO QUE CAMBIA EN EL PERSONAJE ---

## Tamaño del cuerpo entero.
static func size_of(look: Dictionary) -> float:
	return float(look.height) / HEIGHT


## Aguante del equilibrio y rapidez al arrancar, según el peso (1 = lo normal).
static func steadiness(look: Dictionary) -> float:
	return 1.0 + (float(look.weight) - WEIGHT) / WEIGHT * 0.35


static func briskness(look: Dictionary) -> float:
	return 1.0 / (1.0 + (float(look.weight) - WEIGHT) / WEIGHT * 0.25)


## Los valores del nivel de un bot con su comportamiento. `below` y `above`: los niveles
## vecinos, hacia los que lleva la destreza.
static func temper(level: Dictionary, below: Dictionary, above: Dictionary, look: Dictionary) -> Dictionary:
	var result := level.duplicate(true)
	var skill := float(look.skill) / 5.0
	if skill != 0.0:
		var toward := above if skill > 0.0 else below
		for key in level:
			if key in ["name", "vitality", "attackers"]:
				continue
			if level[key] is Array:
				for i in level[key].size():
					result[key][i] = lerpf(level[key][i], toward[key][i], absf(skill))
			elif level[key] is int:
				result[key] = roundi(lerpf(level[key], toward[key], absf(skill)))
			else:
				result[key] = lerpf(level[key], toward[key], absf(skill))
	# En el medio (5) no cambian nada.
	result.spread *= pow(3.0, 1.0 - float(look.accuracy) / 5.0)
	result.notice *= pow(2.5, 1.0 - float(look.alertness) / 5.0)
	match look.style:
		&"aggressive":
			result.pause = [result.pause[0] * 0.45, result.pause[1] * 0.45]
			result.guard *= 0.35
			result.charge = minf(1.0, result.charge + 0.35)
			result.combo += 1
		&"defensive":
			result.pause = [result.pause[0] * 1.4, result.pause[1] * 1.4]
			result.guard = minf(1.0, result.guard + 0.4)
			result.parry = minf(0.5, result.parry + 0.12)
			result.charge = 0.0
		&"evasive":
			result.dodge = minf(0.95, result.dodge + 0.35)
			result.guard *= 0.5
			result.leap = minf(1.0, result.leap + 0.2)
		&"backstab":
			result.sneak = 1.0
			result.flow = minf(1.0, result.flow + 0.3)
	return result


# --- ARCHIVO ---

static func save() -> void:
	var file := ConfigFile.new()
	for who: int in _roster:
		for id: StringName in _roster[who]:
			file.set_value(_section(who), id, _roster[who][id])
	file.save(path)


## Lo guardado, si sigue siendo válido.
static func load_saved() -> void:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return
	for who in BOTS + 1:
		if not file.has_section(_section(who)):
			continue
		var look := of(who)
		for id: StringName in look:
			var value: Variant = file.get_value(_section(who), id, look[id])
			if _is_valid(id, value):
				look[id] = StringName(value) if look[id] is StringName else value


static func _is_valid(id: StringName, value: Variant) -> bool:
	match id:
		&"skin":
			return (value is String or value is StringName) and StringName(value) in Skins.choices()
		&"weapon":
			return (value is String or value is StringName) and StringName(value) in weapons()
		&"style":
			return (value is String or value is StringName) and StringName(value) in STYLES
		&"sex":
			return (value is String or value is StringName) and StringName(value) in SEXES
		&"tone":
			return (value is String or value is StringName) and Person.TONES.has(StringName(value))
		&"hair":
			return (value is String or value is StringName) and Person.HAIRS.has(StringName(value))
		&"hair_color":
			return (value is String or value is StringName) and Person.HAIR_COLORS.has(StringName(value))
		&"cloth":
			return (value is String or value is StringName) and Person.CLOTHS.has(StringName(value))
		&"profile":
			return (value is String or value is StringName) and Upgrades.PROFILES.has(StringName(value))
		&"left_handed", &"jumpy":
			return value is bool
	var row := slider(id)
	return value is int and value >= row[3] and value <= row[4]


static func _section(who: int) -> String:
	return "tu" if who == PLAYER else "bot%d" % who
