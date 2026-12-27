extends "res://scripts/foot_contact_body.gd"
## El balón puede rebotar contra el torso. Bajo los pies, el cilindro del
## personaje lo aplastaría contra el suelo, así que solo lo desviamos de lado.

const LAYER := 1 << 1


func at_feet(body: CharacterBody3D) -> bool:
	var diameter: float = 2.0 * _shape.shape.radius * _shape.global_basis.y.length()
	return global_position.y - body.global_position.y <= diameter
