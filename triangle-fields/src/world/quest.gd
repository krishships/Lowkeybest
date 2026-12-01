extends RefCounted
class_name QuestModel

## One NPC, one job: clear enemies, get a reward. Pure state so the flow is testable.

enum S { OFFERED, ACTIVE, DONE }

var state: int = S.OFFERED
var target_kills := 5
var kills := 0
var reward_health := 20.0
var title := "Clear the camp"

func state_name() -> String:
	return ["offered", "active", "done"][state]

func accept() -> bool:
	if state != S.OFFERED:
		return false
	state = S.ACTIVE
	kills = 0
	return true

func register_kill() -> void:
	if state != S.ACTIVE:
		return
	kills += 1

func done() -> bool:
	return state == S.ACTIVE and kills >= target_kills

func claim() -> bool:
	if not done():
		return false
	state = S.DONE
	return true

func progress_text() -> String:
	return "%s  %d/%d" % [title, mini(kills, target_kills), target_kills]
