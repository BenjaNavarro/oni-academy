extends RefCounted
## Estado de carga y cálculo de impulso. Player resuelve prioridades con otras acciones.

const CHARGE_RATE := 1.5
var charge := 0.0
var max_charge := 1.0
var charging := false
var cooldown := 0.0
var crouch_jumping := false
var sprint_pending := false
var sprint_timing := "good"

class Release extends RefCounted:
	var accepted := false
	var velocity := Vector3.ZERO
	var charge_ratio := 0.0
	var used_long_jump := false

func tick(delta: float) -> void:
	if cooldown > 0.0:
		cooldown -= delta

## El tramo extra comparte la carga para que cualquier cancelación borre ambos.
func advance_charge(delta: float, extra_seconds := 0.0) -> void:
	charge = minf(charge + delta * CHARGE_RATE, max_charge + extra_seconds * CHARGE_RATE)


func extra_ratio(seconds: float) -> float:
	return clampf((charge - max_charge) / (seconds * CHARGE_RATE), 0.0, 1.0)

func release(velocity: Vector3, basis: Basis, move: Vector2, pool: RefCounted, base_cost: float, charged_cost: float, recovery_delay: float, base_force: float, walk_speed: float, profile: CharacterProfile) -> Release:
	charging = false
	var result := Release.new()
	result.velocity = velocity
	var ratio: float = clampf(charge / maxf(max_charge, 0.001), 0.0, 1.0)
	var extra_cost: float = maxf(charged_cost - base_cost, 0.0)
	var charge_cost: float = minf(extra_cost * ratio, maxf(pool.current - base_cost, 0.0))
	if extra_cost > 0.0:
		ratio = charge_cost / extra_cost
	if not pool.try_spend(base_cost + charge_cost, recovery_delay):
		charge = 0.0
		return result
	result.accepted = true
	result.charge_ratio = ratio
	var force := base_force + ratio * 3.0
	result.used_long_jump = profile != null and profile.can_long_jump and move.y < -0.5 and ratio > 0.5
	if result.used_long_jump:
		var horizontal := profile.long_jump_force * ratio
		var h_velocity := Vector3(velocity.x, 0, velocity.z)
		h_velocity += -basis.z * horizontal
		h_velocity = h_velocity.limit_length(walk_speed * 2.5)
		result.velocity.x = h_velocity.x
		result.velocity.z = h_velocity.z
		result.velocity.y = force * 0.6
	else:
		result.velocity.y = force
	charge = 0.0
	return result
