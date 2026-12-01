extends RefCounted
class_name ProjectileModel

## A travelling projectile, kept engine-free so the flight path can be asserted.
## The sniper fires these; you can see them coming and step out of the way.

var pos := Vector3.ZERO
var vel := Vector3.ZERO
var life := 0.0
var max_life := 3.0
var alive := true
var radius := 0.45

func launch(from: Vector3, at: Vector3, speed: float = 26.0) -> void:
	pos = from
	var dir := (at - from)
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.001 else Vector3.FORWARD
	vel = dir * speed
	life = 0.0
	alive = true

func update(dt: float) -> void:
	if not alive:
		return
	pos += vel * dt
	life += dt
	if life > max_life:
		alive = false

## Returns true when the projectile reaches the target this step.
func hits(target_pos: Vector3, target_radius: float = 0.7) -> bool:
	if not alive:
		return false
	var flat := Vector2(pos.x - target_pos.x, pos.z - target_pos.z).length()
	if flat <= radius + target_radius:
		alive = false
		return true
	return false

func travelled() -> float:
	return life
