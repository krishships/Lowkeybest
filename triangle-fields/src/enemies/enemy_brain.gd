extends RefCounted
class_name EnemyBrain

## Perception -> intent -> motion, split so the decision layer needs no engine:
## the body feeds it a context dictionary and reads back an intent.
##
## States follow the enemy-AI rulebook: named combat states, a telegraph
## (windup) before every damage frame, and no instant 180-degree snaps.

enum S { IDLE, INVESTIGATE, PURSUE, CIRCLE, WINDUP, ATTACK, RECOVER, STAGGER, RETREAT }

const STATE_NAMES := ["idle", "investigate", "pursue", "circle", "windup", "attack", "recover", "stagger", "retreat"]

## Four contrasting roles rather than one reskinned enemy.
const ARCH := {
	"rusher": {
		"hp": 30.0, "speed": 6.5, "range": 2.2, "windup": 0.45, "attack": 0.15,
		"recover": 0.5, "cooldown": 1.2, "vision": 22.0, "hearing": 8.0,
		"damage": 12.0, "retreat_at": 0.0, "ranged": false, "heal": 0.0, "color": Color(0.85, 0.35, 0.30)
	},
	"tank": {
		"hp": 70.0, "speed": 3.2, "range": 2.6, "windup": 0.7, "attack": 0.2,
		"recover": 0.9, "cooldown": 2.0, "vision": 18.0, "hearing": 7.0,
		"damage": 18.0, "retreat_at": 0.0, "ranged": false, "heal": 0.0, "color": Color(0.45, 0.48, 0.55)
	},
	"sniper": {
		"hp": 24.0, "speed": 3.8, "range": 18.0, "windup": 0.6, "attack": 0.1,
		"recover": 0.8, "cooldown": 2.2, "vision": 30.0, "hearing": 9.0,
		"damage": 10.0, "retreat_at": 6.0, "ranged": true, "heal": 0.0, "color": Color(0.55, 0.75, 0.40)
	},
	"support": {
		"hp": 28.0, "speed": 4.0, "range": 8.0, "windup": 0.5, "attack": 0.1,
		"recover": 0.6, "cooldown": 2.4, "vision": 20.0, "hearing": 10.0,
		"damage": 6.0, "retreat_at": 8.0, "ranged": false, "heal": 12.0, "color": Color(0.70, 0.60, 0.85)
	},
}

const VISION_COS := 0.819    # 35 degrees either side of facing
const TURN_RATE_DEG := 240.0 # never snap to face the player
const SEEN_MEMORY := 3.0
const INVESTIGATE_TIME := 2.5
const HEAL_INTERVAL := 4.0
const STAGGER_TIME := 0.55

var id := 0
var archetype := "rusher"
var p: Dictionary = ARCH["rusher"]

var hp := 30.0
var max_hp := 30.0
var state: int = S.IDLE
var state_time := 0.0
var cooldown := 0.0
var facing := Vector3(0, 0, -1)
var last_known := Vector3.ZERO
var has_last_known := false
var seen_timer := 0.0
var stagger_time := 0.0
var heal_timer := 0.0
var attack_pending := false     # true for exactly one update when damage lands
var holds_token := false
var alive := true

var pool: TokenPool
var rng := RandomNumberGenerator.new()

func _init(p_id: int = 0, p_arch: String = "rusher", p_pool: TokenPool = null, p_seed: int = 1) -> void:
	id = p_id
	archetype = p_arch if ARCH.has(p_arch) else "rusher"
	p = ARCH[archetype]
	max_hp = float(p["hp"])
	hp = max_hp
	pool = p_pool
	rng.seed = p_seed + p_id * 7919

func state_name() -> String:
	return STATE_NAMES[state]

## ctx keys: self_pos, player_pos, los (bool), heard (bool), allies (Array of EnemyBrain)
func update(dt: float, ctx: Dictionary) -> void:
	if not alive:
		return
	state_time += dt
	cooldown = maxf(0.0, cooldown - dt)
	heal_timer = maxf(0.0, heal_timer - dt)
	attack_pending = false

	var self_pos: Vector3 = ctx.get("self_pos", Vector3.ZERO)
	var player_pos: Vector3 = ctx.get("player_pos", Vector3.ZERO)
	var los: bool = ctx.get("los", false)
	var heard: bool = ctx.get("heard", false)
	var dist := Vector2(self_pos.x - player_pos.x, self_pos.z - player_pos.z).length()

	var to_player := Vector3(player_pos.x - self_pos.x, 0.0, player_pos.z - self_pos.z)
	var visible := false
	if los and dist <= float(p["vision"]) and dist > 0.001:
		var flat := to_player.normalized()
		visible = facing.dot(flat) >= VISION_COS
	if visible:
		seen_timer = SEEN_MEMORY
		last_known = player_pos
		has_last_known = true
	else:
		seen_timer = maxf(0.0, seen_timer - dt)

	# turning is rate-limited, so an enemy never snaps 180 degrees to hit you
	if dist > 0.001 and (visible or seen_timer > 0.0):
		_turn_toward(to_player, dt)

	if stagger_time > 0.0:
		stagger_time -= dt
		_release_token()
		_set_state(S.STAGGER)
		return

	if archetype == "support" and heal_timer <= 0.0:
		_heal_allies(ctx.get("allies", []))

	# role behaviours that override pursuit
	if float(p["retreat_at"]) > 0.0 and dist < float(p["retreat_at"]) and state != S.WINDUP and state != S.ATTACK:
		_set_state(S.RETREAT)

	match state:
		S.IDLE:
			if visible:
				_set_state(S.PURSUE)
			elif heard:
				last_known = player_pos
				has_last_known = true
				_set_state(S.INVESTIGATE)
		S.INVESTIGATE:
			if visible:
				_set_state(S.PURSUE)
			elif state_time > INVESTIGATE_TIME:
				_set_state(S.IDLE)
		S.PURSUE:
			if not visible and seen_timer <= 0.0 and has_last_known:
				_set_state(S.INVESTIGATE)
			elif dist <= float(p["range"]) and cooldown <= 0.0:
				if pool == null or pool.request(id):
					holds_token = true
					_set_state(S.WINDUP)
				else:
					_set_state(S.CIRCLE)
		S.CIRCLE:
			if visible and dist <= float(p["range"]) and cooldown <= 0.0:
				if pool == null or pool.request(id):
					holds_token = true
					_set_state(S.WINDUP)
			elif not visible and seen_timer <= 0.0:
				_set_state(S.INVESTIGATE)
		S.WINDUP:
			if state_time >= float(p["windup"]):
				attack_pending = true
				_set_state(S.ATTACK)
		S.ATTACK:
			if state_time >= float(p["attack"]):
				cooldown = float(p["cooldown"])
				_set_state(S.RECOVER)
		S.RECOVER:
			if state_time >= float(p["recover"]):
				_release_token()
				_set_state(S.PURSUE)
		S.STAGGER:
			_release_token()
			if stagger_time <= 0.0:
				_set_state(S.PURSUE)
		S.RETREAT:
			if dist >= float(p["retreat_at"]) * 1.6:
				_set_state(S.PURSUE)

## What the body should do this frame.
func intent(ctx: Dictionary) -> Dictionary:
	var self_pos: Vector3 = ctx.get("self_pos", Vector3.ZERO)
	var player_pos: Vector3 = ctx.get("player_pos", Vector3.ZERO)
	var to_player := Vector3(player_pos.x - self_pos.x, 0.0, player_pos.z - self_pos.z)
	var dir := to_player.normalized() if to_player.length() > 0.001 else Vector3.ZERO
	var move := Vector3.ZERO
	var speed := float(p["speed"])

	match state:
		S.PURSUE, S.WINDUP, S.ATTACK:
			move = dir
			if state != S.PURSUE:
				speed *= 0.15
		S.CIRCLE:
			# strafe around the player instead of piling on
			move = Vector3(-dir.z, 0.0, dir.x) * (1.0 if rng.randf() > 0.5 else -1.0)
			speed *= 0.8
		S.INVESTIGATE:
			if has_last_known:
				var to_goal := Vector3(last_known.x - self_pos.x, 0.0, last_known.z - self_pos.z)
				move = to_goal.normalized() if to_goal.length() > 0.5 else Vector3.ZERO
			speed *= 0.7
		S.RETREAT:
			move = -dir
		S.RECOVER, S.STAGGER:
			move = Vector3.ZERO
		_:
			move = Vector3.ZERO

	return {"move": move, "speed": speed, "state": state, "state_name": state_name()}

func take_hit(amount: float, from_dir: Vector3) -> float:
	if not alive:
		return 0.0
	var dmg := amount
	# the tank blocks what it is looking at, and is weak from behind
	if archetype == "tank" and facing.dot(from_dir.normalized()) > 0.35:
		dmg *= 0.35
	hp = maxf(0.0, hp - dmg)
	if hp <= 0.0:
		alive = false
		_release_token()
		state = S.STAGGER
	elif dmg >= 15.0:
		stagger_time = STAGGER_TIME
		state = S.STAGGER
		state_time = 0.0
	return dmg

func _heal_allies(allies: Array) -> void:
	var healed := false
	for a in allies:
		var other = a
		if other == null or other == self or not other.alive:
			continue
		if other.hp >= other.max_hp:
			continue
		other.hp = minf(other.max_hp, other.hp + float(p["heal"]))
		healed = true
	if healed:
		heal_timer = HEAL_INTERVAL

func _turn_toward(target: Vector3, dt: float) -> void:
	if target.length() < 0.001:
		return
	var want := target.normalized()
	var max_rad := deg_to_rad(TURN_RATE_DEG) * dt
	var ang := facing.angle_to(want)
	if ang <= max_rad:
		facing = want
	else:
		facing = facing.slerp(want, max_rad / maxf(ang, 0.0001)).normalized()

func _set_state(s: int) -> void:
	if state == s:
		return
	state = s
	state_time = 0.0
	if s == S.IDLE:
		_release_token()

func _release_token() -> void:
	if holds_token and pool != null:
		pool.release(id)
	holds_token = false
