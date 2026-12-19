extends StaticBody3D
## Blanco reutilizable. El cabezal reacciona a la fuerza del impacto y se rearma.

var hits := 0
var _bounce: Tween


func take_damage(trauma: float, wound := 0.0) -> void:
	hits += 1
	if _bounce:
		_bounce.kill()
	var angle := clampf((trauma + wound) * 0.023, 0.20, 0.78)
	_bounce = create_tween()
	_bounce.tween_property($Head, "rotation:x", -angle, 0.085).set_trans(Tween.TRANS_SINE)
	_bounce.tween_property($Head, "rotation:x", 0.0, 0.48).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func receive_melee_hit(hit) -> int:
	take_damage(hit.trauma)
	return preload("res://scripts/player/melee/melee_guard.gd").Result.HIT
