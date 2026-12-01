extends RefCounted
class_name ShrineTrial

## A shrine is dormant until you walk in, then it runs a trial: clear the spawned
## enemies and the shrine completes and pays out. Pure state, no nodes.

enum S { DORMANT, ACTIVE, COMPLETE }

var state: int = S.DORMANT
var pos := Vector2.ZERO
var trial_enemies := 3
var killed := 0
var reward_stamina := 10.0
var activated_at := 0.0
var radius := 9.0

func _init(p_pos: Vector2 = Vector2.ZERO, p_enemies: int = 3) -> void:
	pos = p_pos
	trial_enemies = p_enemies

func state_name() -> String:
	return ["dormant", "active", "complete"][state]

func in_range(player_pos: Vector3) -> bool:
	return Vector2(player_pos.x, player_pos.z).distance_to(pos) <= radius

## Returns true on the frame the trial starts.
func try_activate(player_pos: Vector3, now: float) -> bool:
	if state != S.DORMANT or not in_range(player_pos):
		return false
	state = S.ACTIVE
	activated_at = now
	killed = 0
	return true

func register_kill() -> void:
	if state != S.ACTIVE:
		return
	killed += 1
	if killed >= trial_enemies:
		state = S.COMPLETE

func completed() -> bool:
	return state == S.COMPLETE
