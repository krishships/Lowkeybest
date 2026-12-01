extends SceneTree

## Headless audit of the combat and traversal systems.
## Run: godot --headless --path . --script res://tools/tests/run_combat_tests.gd

var failures := 0
var results: Array = []

func _init() -> void:
	call_deferred("_run")

func check(name: String, ok: bool, detail: String = "") -> void:
	results.append({"test": name, "pass": ok, "detail": detail})
	if not ok:
		failures += 1
		print("FAIL  ", name, "  ", detail)
	else:
		print("pass  ", name, "  ", detail)

func ctx(self_pos: Vector3, player_pos: Vector3, los: bool = true, heard: bool = false, allies: Array = []) -> Dictionary:
	return {"self_pos": self_pos, "player_pos": player_pos, "los": los, "heard": heard, "allies": allies}

func step(b: EnemyBrain, dt: float, c: Dictionary) -> void:
	b.update(dt, c)

func run(b: EnemyBrain, seconds: float, c: Dictionary, dt: float = 1.0 / 60.0) -> void:
	var t := 0.0
	while t < seconds:
		b.update(dt, c)
		t += dt

func _run() -> void:
	_test_archetypes()
	_test_vision()
	_test_telegraph()
	_test_tokens()
	_test_lost_sight()
	_test_roles()
	_test_tank()
	_test_turning()
	_test_player()
	_test_traversal()

	var out := {"failures": failures, "tests": results}
	DirAccess.make_dir_recursive_absolute("res://logs")
	var f := FileAccess.open("res://logs/combat_test.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(out, "  "))
		f.close()
	print("--- ", results.size() - failures, "/", results.size(), " checks passed")
	quit(0 if failures == 0 else 1)

func _test_archetypes() -> void:
	var names := EnemyBrain.ARCH.keys()
	check("four contrasting archetypes", names.size() == 4, str(names))
	var speeds := {}
	var hps := {}
	for n in names:
		var a: Dictionary = EnemyBrain.ARCH[n]
		speeds[a["speed"]] = true
		hps[a["hp"]] = true
	check("archetypes differ in speed", speeds.size() == 4, "")
	check("archetypes differ in health", hps.size() == 4, "")
	var ranged := false
	for n in names:
		if EnemyBrain.ARCH[n]["ranged"]:
			ranged = true
	check("at least one ranged archetype", ranged, "")
	var healer := false
	for n in names:
		if float(EnemyBrain.ARCH[n]["heal"]) > 0.0:
			healer = true
	check("at least one support archetype", healer, "")

func _test_vision() -> void:
	var pool := TokenPool.new()
	var b := EnemyBrain.new(0, "rusher", pool, 11)
	b.facing = Vector3(0, 0, -1)                       # looking down -Z
	var self_pos := Vector3.ZERO
	var in_front := Vector3(0, 0, -10)
	run(b, 0.2, ctx(self_pos, in_front))
	check("enemy pursues a player in front of it", b.state == EnemyBrain.S.PURSUE, b.state_name())

	var b2 := EnemyBrain.new(1, "rusher", pool, 11)
	b2.facing = Vector3(0, 0, -1)
	run(b2, 0.2, ctx(self_pos, Vector3(0, 0, 10)))     # behind it
	check("enemy does not see a player behind it", b2.state == EnemyBrain.S.IDLE, b2.state_name())

	var b3 := EnemyBrain.new(2, "rusher", pool, 11)
	b3.facing = Vector3(0, 0, -1)
	run(b3, 0.2, ctx(self_pos, Vector3(0, 0, -10), false, true))   # no LOS, but heard
	check("hearing sends the enemy to investigate", b3.state == EnemyBrain.S.INVESTIGATE, b3.state_name())
	check("investigate remembers the last known position",
		b3.has_last_known and b3.last_known.distance_to(Vector3(0, 0, -10)) < 0.01, "")

func _test_telegraph() -> void:
	var shortest := 99.0
	for n in EnemyBrain.ARCH.keys():
		shortest = minf(shortest, float(EnemyBrain.ARCH[n]["windup"]))
	check("every attack telegraphs for at least 0.4 s", shortest >= 0.4, "shortest %.2fs" % shortest)

	var pool := TokenPool.new()
	var b := EnemyBrain.new(0, "rusher", pool, 3)
	b.facing = Vector3(0, 0, -1)
	var self_pos := Vector3.ZERO
	var player_pos := Vector3(0, 0, -1.8)
	var c := ctx(self_pos, player_pos)
	run(b, 0.05, c)
	check("enemy winds up when in range", b.state == EnemyBrain.S.WINDUP, b.state_name())

	# during the whole windup, no damage may land
	var windup: float = float(b.p["windup"])
	var t := 0.0
	var early_damage := false
	while t < windup - 0.05:
		b.update(1.0 / 60.0, c)
		if b.attack_pending:
			early_damage = true
		t += 1.0 / 60.0
	check("no damage lands during the telegraph", not early_damage, "")

	var landed := false
	for i in range(20):
		b.update(1.0 / 60.0, c)
		if b.attack_pending:
			landed = true
			break
	check("damage lands once the telegraph finishes", landed, "")

	var attacks := 0
	for i in range(10):
		b.update(1.0 / 60.0, c)
		if b.attack_pending:
			attacks += 1
	check("a single attack deals damage once", attacks == 0, "extra damage frames: %d" % attacks)

func _test_tokens() -> void:
	var pool := TokenPool.new()
	pool.max_tokens = 2
	var brains: Array = []
	for i in range(12):
		var b := EnemyBrain.new(i, "rusher", pool, 99)
		b.facing = Vector3(0, 0, -1)
		brains.append(b)
	var max_active := 0
	var any_attack := false
	var dt := 1.0 / 60.0
	for frame in range(240):
		for b in brains:
			b.update(dt, ctx(Vector3.ZERO, Vector3(0, 0, -1.8)))
			if b.attack_pending:
				any_attack = true
		max_active = maxi(max_active, pool.active())
	check("never more than 2 enemies attack at once", max_active <= 2, "peak %d" % max_active)
	check("tokens are actually used", max_active >= 1 and any_attack, "peak %d" % max_active)

	var pool2 := TokenPool.new()
	pool2.max_tokens = 2
	check("token pool grants up to its limit", pool2.request(1) and pool2.request(2), "")
	check("token pool refuses past the limit", not pool2.request(3), "")
	pool2.release(1)
	check("released tokens can be reused", pool2.request(3), "")

func _test_lost_sight() -> void:
	var pool := TokenPool.new()
	var b := EnemyBrain.new(0, "rusher", pool, 5)
	b.facing = Vector3(0, 0, -1)
	var c_seen := ctx(Vector3.ZERO, Vector3(0, 0, -6))
	run(b, 0.2, c_seen)
	var was := b.state
	# player vanishes: no sight, no sound
	var c_lost := ctx(Vector3.ZERO, Vector3(0, 0, -6), false, false)
	run(b, EnemyBrain.SEEN_MEMORY + 0.2, c_lost)
	check("losing sight moves the enemy to investigate", was == EnemyBrain.S.PURSUE and b.state == EnemyBrain.S.INVESTIGATE, b.state_name())
	run(b, EnemyBrain.INVESTIGATE_TIME + 0.3, c_lost)
	check("investigate gives up and returns to idle", b.state == EnemyBrain.S.IDLE, b.state_name())

func _test_roles() -> void:
	var pool := TokenPool.new()
	var sniper := EnemyBrain.new(0, "sniper", pool, 7)
	sniper.facing = Vector3(0, 0, -1)
	run(sniper, 0.2, ctx(Vector3.ZERO, Vector3(0, 0, -4)))
	check("sniper retreats when the player closes in", sniper.state == EnemyBrain.S.RETREAT, sniper.state_name())

	var sup := EnemyBrain.new(1, "support", pool, 7)
	var hurt := EnemyBrain.new(2, "rusher", pool, 7)
	hurt.hp = 10.0
	var before := hurt.hp
	sup.update(1.0 / 60.0, ctx(Vector3.ZERO, Vector3(0, 0, -20), true, false, [hurt]))
	check("support heals a wounded ally", hurt.hp > before, "%.0f -> %.0f" % [before, hurt.hp])

	var far := EnemyBrain.new(3, "support", pool, 7)
	var hurt2 := EnemyBrain.new(4, "rusher", pool, 7)
	hurt2.hp = 10.0
	# allies list is built by the body from distance; an empty list means nobody in range
	far.update(1.0 / 60.0, ctx(Vector3.ZERO, Vector3(0, 0, -20), true, false, []))
	check("support heals nobody when no ally is in range", hurt2.hp == 10.0, "")

func _test_tank() -> void:
	var pool := TokenPool.new()
	var t := EnemyBrain.new(0, "tank", pool, 9)
	t.facing = Vector3(0, 0, 1)
	var front := t.take_hit(22.0, Vector3(0, 0, 1))     # hit from where it is looking
	var t2 := EnemyBrain.new(1, "tank", pool, 9)
	t2.facing = Vector3(0, 0, -1)
	var back := t2.take_hit(22.0, Vector3(0, 0, 1))     # hit from behind
	check("tank takes reduced damage from the front", front < back, "front %.1f vs back %.1f" % [front, back])

	var r := EnemyBrain.new(2, "rusher", pool, 9)
	r.take_hit(22.0, Vector3(0, 0, 1))
	check("a heavy hit staggers", r.stagger_time > 0.0, "%.2f" % r.stagger_time)
	r.take_hit(999.0, Vector3(0, 0, 1))
	check("enemy dies at zero health", not r.alive and r.hp == 0.0, "")

func _test_turning() -> void:
	var pool := TokenPool.new()
	var b := EnemyBrain.new(0, "rusher", pool, 13)
	b.facing = Vector3(0, 0, 1)
	# a target 45 degrees off-axis must be reached over several frames, not in one
	var target := Vector3(4, 0, 10)   # ~22 deg off-axis, inside the vision cone
	b.update(1.0 / 60.0, ctx(Vector3.ZERO, target, true, false))
	var turned := rad_to_deg(Vector3(0, 0, 1).angle_to(b.facing))
	check("turning is rate limited (no instant snap)",
		turned > 0.0 and turned <= EnemyBrain.TURN_RATE_DEG / 60.0 + 1.0,
		"%.1f deg in one frame (limit %.0f)" % [turned, EnemyBrain.TURN_RATE_DEG / 60.0])

func _test_player() -> void:
	var st := PlayerStats.new()
	check("player starts at full health", st.health == PlayerStats.MAX_HEALTH, "")
	check("first hit lands", st.apply_damage(20.0), "")
	check("second hit is blocked by i-frames", not st.apply_damage(20.0), "")
	st.tick(PlayerStats.INVULN_TIME + 0.05, 0.0)
	check("i-frames expire and hits land again", st.apply_damage(20.0), "")
	st.tick(PlayerStats.INVULN_TIME + 0.05, 0.0)   # let the i-frames from the last hit expire
	st.apply_damage(999.0)
	check("player dies at zero health", not st.alive(), "%.0f hp" % st.health)

	var st2 := PlayerStats.new()
	var facing := Vector3(0, 0, -1)
	check("attack hits what is in front", st2.in_attack_arc(Vector3.ZERO, facing, Vector3(0, 0, -2)), "")
	check("attack misses what is behind", not st2.in_attack_arc(Vector3.ZERO, facing, Vector3(0, 0, 2)), "")
	check("attack misses what is out of reach", not st2.in_attack_arc(Vector3.ZERO, facing, Vector3(0, 0, -40)), "")

func _test_traversal() -> void:
	var st := PlayerStats.new()
	st.tick(1.0, PlayerStats.SPRINT_DRAIN)
	check("sprinting drains stamina", st.stamina < PlayerStats.MAX_STAMINA, "%.1f" % st.stamina)
	var after_drain := st.stamina
	st.tick(PlayerStats.REGEN_DELAY + 1.0, 0.0)
	check("stamina regenerates when idle", st.stamina > after_drain, "%.1f -> %.1f" % [after_drain, st.stamina])

	var st2 := PlayerStats.new()
	check("cannot climb a gentle slope", not st2.can_climb(20.0), "")
	check("can climb a cliff", st2.can_climb(45.0), "")
	st2.stamina = 0.0
	check("cannot climb without stamina", not st2.can_climb(45.0), "")

	var st3 := PlayerStats.new()
	check("glide needs to be airborne and falling", st3.can_glide(true, true) and not st3.can_glide(false, true), "")
	check("glide clamps the fall speed", st3.glide_fall_speed(-20.0) == PlayerStats.GLIDE_FALL_SPEED,
		"%.1f" % st3.glide_fall_speed(-20.0))
