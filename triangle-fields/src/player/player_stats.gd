extends RefCounted
class_name PlayerStats

## Health, stamina and the traversal rules, kept free of the engine so they can
## be asserted headless. The body in player.gd only reads and writes through here.

const MAX_HEALTH := 100.0
const MAX_STAMINA := 100.0
const SPRINT_DRAIN := 12.0      # per second
const CLIMB_DRAIN := 15.0
const GLIDE_DRAIN := 8.0
const REGEN_RATE := 18.0
const REGEN_DELAY := 0.5
const INVULN_TIME := 0.8
const CLIMB_MIN_SLOPE := 35.0   # you can only climb what counts as a cliff
const GLIDE_FALL_SPEED := -2.5
const ATTACK_DAMAGE := 22.0
const ATTACK_RANGE := 3.0
const ATTACK_ARC_COS := 0.30    # ~72 degrees either side

var max_health := MAX_HEALTH
var max_stamina := MAX_STAMINA
var health := MAX_HEALTH
var stamina := MAX_STAMINA
var invuln := 0.0
var regen_delay := 0.0
var last_drain := 0.0

func reset() -> void:
	health = max_health
	stamina = max_stamina
	invuln = 0.0
	regen_delay = 0.0

func alive() -> bool:
	return health > 0.0

## Returns true when the hit actually landed (false when invulnerable or dead).
func apply_damage(amount: float) -> bool:
	if not alive() or invuln > 0.0:
		return false
	health = maxf(0.0, health - amount)
	invuln = INVULN_TIME
	return true

func can_spend(cost: float) -> bool:
	return stamina >= cost

func spend(cost: float) -> bool:
	if stamina < cost:
		return false
	stamina = maxf(0.0, stamina - cost)
	regen_delay = REGEN_DELAY
	last_drain = cost
	return true

## Call once per frame with what the player is doing.
func tick(dt: float, draining: float) -> void:
	invuln = maxf(0.0, invuln - dt)
	if draining > 0.0:
		if spend(draining * dt):
			regen_delay = REGEN_DELAY
	else:
		regen_delay = maxf(0.0, regen_delay - dt)
		if regen_delay <= 0.0:
			stamina = minf(max_stamina, stamina + REGEN_RATE * dt)

func can_climb(slope_deg: float) -> bool:
	return slope_deg >= CLIMB_MIN_SLOPE and stamina > 0.0

func can_glide(airborne: bool, falling: bool) -> bool:
	return airborne and falling and stamina > 0.0

## Clamped fall speed while gliding, so a glide is a slow descent.
func glide_fall_speed(base_fall: float) -> float:
	return maxf(base_fall, GLIDE_FALL_SPEED)

func in_attack_arc(from_pos: Vector3, facing: Vector3, target_pos: Vector3) -> bool:
	var to_target := Vector3(target_pos.x - from_pos.x, 0.0, target_pos.z - from_pos.z)
	if to_target.length() > ATTACK_RANGE:
		return false
	var flat := Vector3(facing.x, 0.0, facing.z).normalized()
	if flat.length() < 0.1:
		return true
	return flat.dot(to_target.normalized()) >= ATTACK_ARC_COS

func health_fraction() -> float:
	return health / maxf(1.0, max_health)

func stamina_fraction() -> float:
	return stamina / maxf(1.0, max_stamina)

func upgrade_health(amount: float) -> void:
	max_health += amount
	health = minf(max_health, health + amount)

func upgrade_stamina(amount: float) -> void:
	max_stamina += amount
	stamina = minf(max_stamina, stamina + amount)
