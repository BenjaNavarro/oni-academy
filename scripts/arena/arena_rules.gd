extends RefCounted
## Reglas de la arena configurable: qué se puede elegir en el menú, las combinaciones ya
## hechas y lo último que se eligió, que se guarda entre partidas. Solo datos.

const Bots = preload("res://scripts/bots/bot_catalog.gd")

## Los valores se guardan: los mapas nuevos van al final.
enum Place { PATIO, TOWER, PAGODA, GORGE, CITADEL }
enum Weapons { ALL, GUNS, MELEE, FISTS }
## A derribos, una sola vida con la zona cerrándose (last_standing.gd), por equipos (teams.gd)
## o a robar la bandera (flags.gd). Cada modo tiene su entrada en el menú y guarda lo suyo.
enum Mode { FRAGS, LAST, TEAMS, FLAG }
## Quién es un ogro (scripts/player/ogre/).
enum Ogres { NONE, PLAYER, BOT }

const SCENES := {Place.PATIO: "res://scenes/arena_patio.tscn", Place.TOWER: "res://scenes/arena_tower.tscn",
	Place.PAGODA: "res://scenes/arena_pagoda.tscn", Place.GORGE: "res://scenes/arena_gorge.tscn",
	Place.CITADEL: "res://scenes/arena_citadel.tscn"}

## Lo que se elige, en el orden del menú. `values`: [valor, nombre, explicación].
const OPTIONS := [
	{"id": &"place", "name": "Mapa", "values": [
		[Place.PATIO, "Patio", "Abierto, con almacén y terraza."],
		[Place.TOWER, "Torre", "Una torre baja y líneas de tiro largas."],
		[Place.PAGODA, "Pagoda", "Cuatro alturas: pagoda, murallas y puentes entre ellas."],
		[Place.GORGE, "Barranco", "Terrazas y puentes sobre el vacío. Quien cae no vuelve."],
		[Place.CITADEL, "Ciudadela", "Enorme: aldea con azoteas, cantera, pagoda y un cauce seco."]]},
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
	{"id": &"ogre", "name": "Modo ogro", "values": [
		[Ogres.NONE, "No", ""],
		[Ogres.PLAYER, "Tú", "Todos contra ti: pegas como tres y giras despacio. Con armas de fuego, un juggernaut."],
		[Ogres.BOT, "Un bot", "Tú y los demás bots contra él. Con armas de fuego, un juggernaut acorazado."]]},
	{"id": &"armor", "name": "Armaduras", "values": [
		[true, "Por piezas", "Casco, torso, brazos y piernas, sueltos por el mapa. Cada pieza cubre lo suyo."],
		[false, "No", "Nadie lleva armadura."]]},
	{"id": &"bots", "name": "Bots", "values": [
		[1, "1", ""], [2, "2", ""], [3, "3", ""], [4, "4", ""], [5, "5", ""], [6, "6", ""], [7, "7", ""], [8, "8", ""]]},
	{"id": &"difficulty", "name": "Dificultad", "values": [
		[Bots.Level.EASY, "Fácil", "Atacan de a uno y casi no usan poderes."],
		[Bots.Level.NORMAL, "Normal", "Se cubren, esquivan y encadenan golpes."],
		[Bots.Level.HARD, "Difícil", "Desvían, agarran, rematan y aprovechan cada poder."]]},
	{"id": &"free_for_all", "name": "Rivales", "values": [
		[true, "Todos contra todos", ""],
		[false, "Todos contra ti", "Los bots son un equipo."]]},
	{"id": &"size", "name": "Equipos", "values": [
		[2, "2 contra 2", "Tú y un compañero."], [3, "3 contra 3", "Tú y dos compañeros."], [4, "4 contra 4", "Tú y tres compañeros."]]},
	{"id": &"command", "name": "Escuadras", "values": [
		[true, "Un capitán y su tropa", "El capitán aprende y da órdenes; la tropa las cumple con lo que lleva. Sin él, nadie las cambia."],
		[false, "Todos por igual", "Todos aprenden, mejoran y recogen lo que quieren."]]},
	{"id": &"captures", "name": "Gana quien llegue a", "values": [
		[1, "1 bandera", ""], [3, "3 banderas", ""], [5, "5 banderas", ""], [7, "7 banderas", ""]]},
	{"id": &"frags", "name": "Gana quien llegue a", "values": [
		[5, "5 derribos", ""], [10, "10 derribos", ""], [15, "15 derribos", ""], [20, "20 derribos", ""],
		[30, "30 derribos", ""], [50, "50 derribos", ""]]},
]

const DEFAULTS := {&"mode": Mode.FRAGS, &"place": Place.PATIO, &"weapons": Weapons.MELEE, &"powers": true, &"progression": true,
	&"realistic": false, &"ogre": Ogres.NONE, &"armor": true, &"bots": 5, &"difficulty": Bots.Level.NORMAL, &"free_for_all": true, &"frags": 30,
	&"size": 3, &"command": true, &"captures": 3}
const LAST_DEFAULTS := {&"mode": Mode.LAST, &"place": Place.CITADEL, &"weapons": Weapons.ALL, &"powers": false, &"progression": false,
	&"realistic": true, &"ogre": Ogres.NONE, &"armor": true, &"bots": 5, &"difficulty": Bots.Level.NORMAL, &"free_for_all": true, &"frags": 30,
	&"size": 3, &"command": true, &"captures": 3}
const TEAM_DEFAULTS := {&"mode": Mode.TEAMS, &"place": Place.TOWER, &"weapons": Weapons.ALL, &"powers": true, &"progression": true,
	&"realistic": false, &"ogre": Ogres.NONE, &"armor": true, &"bots": 7, &"difficulty": Bots.Level.NORMAL, &"free_for_all": false, &"frags": 30,
	&"size": 3, &"command": true, &"captures": 3}
const FLAG_DEFAULTS := {&"mode": Mode.FLAG, &"place": Place.GORGE, &"weapons": Weapons.ALL, &"powers": true, &"progression": true,
	&"realistic": false, &"ogre": Ogres.NONE, &"armor": true, &"bots": 7, &"difficulty": Bots.Level.NORMAL, &"free_for_all": false, &"frags": 30,
	&"size": 3, &"command": true, &"captures": 3}
## Lo que parte cada modo, y las reglas que en él no cuentan.
const MODE_DEFAULTS := {Mode.FRAGS: DEFAULTS, Mode.LAST: LAST_DEFAULTS, Mode.TEAMS: TEAM_DEFAULTS, Mode.FLAG: FLAG_DEFAULTS}
const UNUSED := {
	Mode.FRAGS: [&"size", &"command", &"captures"],
	# Nadie reaparece.
	Mode.LAST: [&"progression", &"frags", &"size", &"command", &"captures"],
	# Los bandos ya están hechos, y cuántos bots hay sale del tamaño de los equipos.
	Mode.TEAMS: [&"ogre", &"bots", &"free_for_all", &"captures"],
	Mode.FLAG: [&"ogre", &"bots", &"free_for_all", &"frags"],
}

## Combinaciones hechas. No tocan cuántos bots hay ni su dificultad.
const PRESETS := [
	{"name": "Academia", "rules": {&"place": Place.PATIO, &"weapons": Weapons.MELEE, &"powers": true, &"progression": true, &"realistic": false, &"frags": 30}},
	{"name": "Tiroteo", "rules": {&"place": Place.TOWER, &"weapons": Weapons.GUNS, &"powers": true, &"progression": true, &"realistic": false, &"frags": 20}},
	{"name": "Batalla total", "rules": {&"place": Place.TOWER, &"weapons": Weapons.ALL, &"powers": true, &"progression": false, &"realistic": false, &"frags": 20}},
	{"name": "Supervivencia", "rules": {&"place": Place.PATIO, &"weapons": Weapons.ALL, &"powers": false, &"progression": false, &"realistic": true, &"frags": 10}},
	{"name": "Puño limpio", "rules": {&"place": Place.PATIO, &"weapons": Weapons.FISTS, &"powers": false, &"progression": false, &"realistic": false, &"frags": 15}},
]
## Las de «Último en pie».
const LAST_PRESETS := [
	{"name": "Último en pie", "rules": {&"place": Place.CITADEL, &"weapons": Weapons.ALL, &"powers": false, &"realistic": true}},
	{"name": "Al borde", "rules": {&"place": Place.GORGE, &"weapons": Weapons.MELEE, &"powers": true, &"realistic": false}},
	{"name": "La cima", "rules": {&"place": Place.PAGODA, &"weapons": Weapons.GUNS, &"powers": true, &"realistic": false}},
]
const TEAM_PRESETS := [
	{"name": "Escaramuza", "rules": {&"place": Place.TOWER, &"weapons": Weapons.ALL, &"powers": true, &"realistic": false, &"command": true, &"frags": 30}},
	{"name": "Duelo de escuelas", "rules": {&"place": Place.PATIO, &"weapons": Weapons.MELEE, &"powers": true, &"realistic": false, &"command": false, &"frags": 20}},
	{"name": "Pelotones", "rules": {&"place": Place.CITADEL, &"weapons": Weapons.GUNS, &"powers": false, &"realistic": true, &"command": true, &"frags": 20}},
]
const FLAG_PRESETS := [
	{"name": "Puentes", "rules": {&"place": Place.GORGE, &"weapons": Weapons.ALL, &"powers": true, &"realistic": false, &"command": true, &"captures": 3}},
	{"name": "Robo a mano", "rules": {&"place": Place.PATIO, &"weapons": Weapons.MELEE, &"powers": true, &"realistic": false, &"command": true, &"captures": 3}},
	{"name": "Asalto a la ciudadela", "rules": {&"place": Place.CITADEL, &"weapons": Weapons.GUNS, &"powers": false, &"realistic": false, &"command": true, &"captures": 1}},
]
const MODE_PRESETS := {Mode.FRAGS: PRESETS, Mode.LAST: LAST_PRESETS, Mode.TEAMS: TEAM_PRESETS, Mode.FLAG: FLAG_PRESETS}
const CUSTOM := "A tu medida"
const SECTIONS := {Mode.FRAGS: "arena", Mode.LAST: "last_standing", Mode.TEAMS: "teams", Mode.FLAG: "flag"}

## Dónde se guarda lo elegido. Las pruebas lo cambian para no tocar lo del jugador.
static var path := "user://arena.cfg"
## Con qué se juega la próxima partida.
static var current := DEFAULTS.duplicate()


## Pasa a configurar `mode`, con lo último que se eligió en él.
static func use_mode(mode: Mode) -> void:
	if current.mode == mode:
		return
	current = MODE_DEFAULTS[mode].duplicate()
	load_saved()


static func presets() -> Array:
	return MODE_PRESETS[current.mode]


## ¿Cuenta esta regla con lo elegido ahora?
static func applies(id: StringName) -> bool:
	# Con un ogro, los bandos ya están hechos.
	if id == &"free_for_all" and current.ogre != Ogres.NONE:
		return false
	return id not in UNUSED[current.mode]


static func _section() -> String:
	return SECTIONS[current.mode]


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
	var all := presets()
	for i in all.size():
		var rules: Dictionary = all[i].rules
		if rules.keys().all(func(id: StringName) -> bool: return current[id] == rules[id]):
			return i
	return -1


static func step_preset(dir: int) -> void:
	var at := preset()
	# A la medida no es ninguna: hacia delante va a la primera y hacia atrás, a la última.
	var all := presets()
	var next := posmod(at + dir, all.size()) if at >= 0 else (0 if dir > 0 else all.size() - 1)
	current.merge(all[next].rules, true)


static func scene() -> String:
	return SCENES[current.place]


static func save() -> void:
	var file := ConfigFile.new()
	# Lo guardado del otro modo se conserva.
	file.load(path)
	for option: Dictionary in OPTIONS:
		file.set_value(_section(), option.id, current[option.id])
	file.save(path)


## Lo guardado, si sigue siendo una opción válida.
static func load_saved() -> void:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return
	for option: Dictionary in OPTIONS:
		var value: Variant = file.get_value(_section(), option.id, current[option.id])
		for row: Array in option.values:
			if typeof(row[0]) == typeof(value) and row[0] == value:
				current[option.id] = value
