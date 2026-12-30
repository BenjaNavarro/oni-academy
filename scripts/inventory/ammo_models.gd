extends RefCounted
## Modelos de la munición, una por tipo de arma: se reconocen por la forma y el color.

const COLORS := {
	&"pistol_ammo": Color("2b2f36"), &"rifle_ammo": Color("3f4a33"), &"shells": Color("7a2a24"),
	&"cells": Color("24434a"), &"bombs": Color("4a5230"), &"belt": Color("3a3f2c"),
}
const WOOD := Color("8a5a36")
const FEATHER := Color("d9e2ea")
const STEEL := Color("9fb0bd")
const DARK := Color("20262e")
const RED := Color("c2402f")
const ORANGE := Color("ff7a2a")


static func build(id: StringName) -> Node3D:
	# load: item_models.gd también usa este archivo.
	var Models: GDScript = load("res://scripts/inventory/item_models.gd")
	var brass: Color = Models.WeaponModel.BRASS
	var root := Node3D.new()
	match id:
		&"pistol_ammo", &"rifle_ammo":
			# Caja con una franja; encima, balas cortas o largas.
			var big := id == &"rifle_ammo"
			var size := Vector3(0.17, 0.09, 0.1) if big else Vector3(0.11, 0.065, 0.075)
			Models.box(root, size, COLORS[id], Vector3.ZERO)
			Models.box(root, Vector3(size.x + 0.002, 0.016, size.z * 0.55), brass, Vector3(0, size.y * 0.15, 0))
			for i in 4:
				Models.tube(root, 0.007 if big else 0.006, 0.075 if big else 0.035, brass,
					Vector3((i - 1.5) * size.x * 0.21, size.y * 0.5 + 0.006, 0), Vector3.BACK)
		&"shells":
			Models.box(root, Vector3(0.15, 0.05, 0.1), COLORS[id], Vector3(0, -0.02, 0))
			for i in 5:
				for z in [-0.025, 0.025]:
					var at := Vector3((i - 2) * 0.027, 0.03, z)
					Models.tube(root, 0.011, 0.055, RED, at)
					Models.tube(root, 0.0115, 0.014, brass, at + Vector3(0, 0.03, 0))
		&"bolts", &"arrows":
			# Haz atado, con las plumas a un lado; los virotes son cortos y gruesos.
			var long := id == &"arrows"
			var length := 0.7 if long else 0.4
			for i in 5:
				var turn := TAU * i / 5.0
				var at := Vector3(cos(turn) * 0.022, sin(turn) * 0.022, 0)
				Models.tube(root, 0.005 if long else 0.008, length, WOOD if long else DARK, at, Vector3.BACK)
				Models.tube(root, 0.009 if long else 0.011, 0.035, STEEL, at + Vector3(0, 0, -length * 0.5), Vector3.BACK)
				Models.box(root, Vector3(0.026, 0.004, 0.08), FEATHER if long else ORANGE, at + Vector3(0, 0, length * 0.5 - 0.05))
			for z in [-0.09, 0.09]:
				Models.tube(root, 0.034, 0.018, Models.LEATHER, Vector3(0, 0, z), Vector3.BACK)
		&"cells":
			Models.box(root, Vector3(0.16, 0.03, 0.09), DARK, Vector3(0, -0.045, 0))
			for x in [-0.05, 0.0, 0.05]:
				Models.tube(root, 0.02, 0.09, COLORS[id], Vector3(x, 0, 0))
				Models.tube(root, 0.0215, 0.03, Models.WeaponModel.MINT, Vector3(x, 0, 0))
				Models.tube(root, 0.012, 0.012, brass, Vector3(x, 0.05, 0))
		&"bombs":
			Models.box(root, Vector3(0.2, 0.035, 0.13), DARK, Vector3(0, -0.045, 0))
			for x in [-0.06, 0.0, 0.06]:
				for z in [-0.032, 0.032]:
					Models.tube(root, 0.024, 0.075, COLORS[id], Vector3(x, 0.005, z))
					Models.tube(root, 0.017, 0.03, brass, Vector3(x, 0.055, z))
		&"belt":
			Models.box(root, Vector3(0.22, 0.17, 0.13), COLORS[id], Vector3.ZERO)
			Models.box(root, Vector3(0.1, 0.014, 0.02), DARK, Vector3(0, 0.098, 0))
			for i in 9:
				Models.tube(root, 0.006, 0.07, brass, Vector3(0.118, 0.07 - i * 0.017, 0), Vector3.BACK)
		&"missiles":
			Models.tube(root, 0.05, 0.27, Color("d8cdb4"), Vector3.ZERO, Vector3.BACK)
			Models.tube(root, 0.052, 0.03, ORANGE, Vector3(0, 0, -0.1), Vector3.BACK)
			Models.tube(root, 0.03, 0.07, ORANGE, Vector3(0, 0, -0.165), Vector3.BACK)
			for fin in [Vector3(0.112, 0.008, 0.06), Vector3(0.008, 0.112, 0.06)]:
				Models.box(root, fin, STEEL, Vector3(0, 0, 0.12))
	return root
