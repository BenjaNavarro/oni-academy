extends RefCounted
## Reglas de la arena configurable: qué se puede elegir en el menú, las combinaciones ya
## hechas y lo último que se eligió, que se guarda entre partidas. Solo datos.

const Bots = preload("res://scripts/bots/bot_catalog.gd")

enum Place { PATIO, TOWER }
enum Weapons { ALL, GUNS, MELEE, FISTS }

const SCENES := {Place.PATIO: "res://scenes/arena_patio.tscn", Place.TOWER: "res://scenes/arena_tower.tscn"}

## Lo que se elige, en el orden del menú. `values`: [valor, nombre, explicación].
const OPTIONS := [
	{"id": &"place", "name": "Mapa", "values": [
		[Place.PATIO, "Patio", "Abierto, con almacén y terraza."],
		[Place.TOWER, "Torre", "Varios pisos y líneas de tiro largas."]]},
	{"id": &"weapons", "name": "Armas", "values": [
		[Weapons.ALL, "Todas", "Partes con pistola. En el suelo hay de fuego y de mano."],
		[Weapons.GUNS, "Solo de fuego", "Partes con pistola. En el suelo solo hay armas de fuego."],
		[Weapons.MELEE, "Solo cuerpo a cuerpo", "Partes a puños. En el suelo hay armas de mano y escudos."],
		[Weapons.FISTS, "Solo puños", "Sin armas: puños, patadas y agarres."]]},
	{"id": &"powers", "name": "Poderes", "values": [
		[true, "Sí", "Relámpago, escudo de energía, invisibilidad y los demás. También los bots."],
		[false, "No", "Nadie tiene poderes. Solo acrobacias."]]},
	{"id": &"progression", "name": "Progresión", "values": [
		[true, "Sí", "Todos parten débiles y mejoran con derribos − caídas."],
		[false, "No", "Todos con su fuerza completa y lo mismo desde el principio."]]},
	{"id": &"realistic", "name": "Inventario", "values": [
		[false, "Libre", "Recoges al pasar y nada pesa."],
		[true, "Realista", "F recoge. Todo pesa y te frena; la mochila da espacio."]]},
	{"id": &"bots", "name": "Bots", "values": [
		[1, "1", ""], [2, "2", ""], [3, "3", ""], [4, "4", ""], [5, "5", ""], [6, "6", ""], [7, "7", ""], [8, "8", ""]]},
	{"id": &"difficulty", "name": "Dificultad", "values": [
		[Bots.Level.EASY, "Fácil", "Atacan de a uno y casi no usan poderes."],
		[Bots.Level.NORMAL, "Normal", "Se cubren, esquivan y encadenan golpes."],
		[Bots.Level.HARD, "Difícil", "Desvían, agarran, rematan y aprovechan cada poder."]]},
	{"id": &"free_for_all", "name": "Rivales", "values": [
		[true, "Todos contra todos", ""],
		[false, "Todos contra ti", "Los bots son un equipo."]]},
	{"id": &"frags", "name": "Gana quien llegue a", "values": [
		[5, "5 derribos", ""], [10, "10 derribos", ""], [15, "15 derribos", ""], [20, "20 derribos", ""],
		[30, "30 derribos", ""], [50, "50 derribos", ""]]},
]

const DEFAULTS := {&"place": Place.PATIO, &"weapons": Weapons.MELEE, &"powers": true, &"progression": true,
	&"realistic": false, &"bots": 5, &"difficulty": Bots.Level.NORMAL, &"free_for_all": true, &"frags": 30}

## Combinaciones hechas. No tocan cuántos bots hay ni su dificultad.
const PRESETS := [
	{"name": "Academia", "rules": {&"place": Place.PATIO, &"weapons": Weapons.MELEE, &"powers": true, &"progression": true, &"realistic": false, &"frags": 30}},
	{"name": "Tiroteo", "rules": {&"place": Place.TOWER, &"weapons": Weapons.GUNS, &"powers": true, &"progression": true, &"realistic": false, &"frags": 20}},
	{"name": "Batalla total", "rules": {&"place": Place.TOWER, &"weapons": Weapons.ALL, &"powers": true, &"progression": false, &"realistic": false, &"frags": 20}},
	{"name": "Supervivencia", "rules": {&"place": Place.PATIO, &"weapons": Weapons.ALL, &"powers": false, &"progression": false, &"realistic": true, &"frags": 10}},
	{"name": "Puño limpio", "rules": {&"place": Place.PATIO, &"weapons": Weapons.FISTS, &"powers": false, &"progression": false, &"realistic": false, &"frags": 15}},
]
const CUSTOM := "A tu medida"
const SECTION := "arena"

## Dónde se guarda lo elegido. Las pruebas lo cambian para no tocar lo del jugador.
static var path := "user://arena.cfg"
## Con qué se juega la próxima partida.
static var current := DEFAULTS.duplicate()


## [valor, nombre, explicación] que tiene ahora esa opción.
static func choice(option: Dictionary) -> Array:
	for row: Array in option.values:
		if row[0] == current[option.id]:
			return row
	return option.values[0]


## Pasa a la opción siguiente (dir = 1) o a la anterior (-1), dando la vuelta.
static func step(option: Dictionary, dir: int) -> void:
	var at: int = option.values.find(choice(option))
	current[option.id] = option.values[posmod(at + dir, option.values.size())][0]


## Qué combinación hecha coincide con lo elegido, o -1.
static func preset() -> int:
	for i in PRESETS.size():
		var rules: Dictionary = PRESETS[i].rules
		if rules.keys().all(func(id: StringName) -> bool: return current[id] == rules[id]):
			return i
	return -1


static func step_preset(dir: int) -> void:
	var at := preset()
	# A la medida no es ninguna: hacia delante va a la primera y hacia atrás, a la última.
	var next := posmod(at + dir, PRESETS.size()) if at >= 0 else (0 if dir > 0 else PRESETS.size() - 1)
	current.merge(PRESETS[next].rules, true)


static func scene() -> String:
	return SCENES[current.place]


static func save() -> void:
	var file := ConfigFile.new()
	for id: StringName in current:
		file.set_value(SECTION, id, current[id])
	file.save(path)


## Lo guardado, si sigue siendo una opción válida.
static func load_saved() -> void:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return
	for option: Dictionary in OPTIONS:
		var value: Variant = file.get_value(SECTION, option.id, current[option.id])
		for row: Array in option.values:
			if typeof(row[0]) == typeof(value) and row[0] == value:
				current[option.id] = value
