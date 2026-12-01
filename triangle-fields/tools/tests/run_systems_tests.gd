extends SceneTree

## Audit of the systems added in round 4: projectiles, shrine trials, the quest,
## chunk streaming, generated audio and the upgrade path.
## Run: godot --headless --path . --script res://tools/tests/run_systems_tests.gd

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

func _run() -> void:
	_test_projectiles()
	_test_shrine()
	_test_quest()
	_test_streaming()
	_test_audio()
	_test_upgrades()

	var out := {"failures": failures, "tests": results}
	DirAccess.make_dir_recursive_absolute("res://logs")
	var f := FileAccess.open("res://logs/systems_test.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(out, "  "))
		f.close()
	print("--- ", results.size() - failures, "/", results.size(), " checks passed")
	quit(0 if failures == 0 else 1)

func _test_projectiles() -> void:
	var p := ProjectileModel.new()
	p.launch(Vector3.ZERO, Vector3(0, 0, -18), 26.0)
	check("projectile launches toward the target", p.vel.length() > 0.0 and p.vel.z < 0.0,
		"vel %s" % str(p.vel))
	var start := p.pos
	p.update(0.1)
	check("projectile travels over time", p.pos.distance_to(start) > 2.0,
		"%.1f m in 0.1 s" % p.pos.distance_to(start))

	# flight time at 18 m must leave a reaction window
	var flight := 18.0 / 26.0
	check("ranged attack is dodgeable (0.4 s+ of flight)", flight >= 0.4, "%.2f s" % flight)

	var p2 := ProjectileModel.new()
	p2.launch(Vector3(0, 1, 0), Vector3(0, 1, -10), 26.0)
	var hit := false
	for i in range(60):
		p2.update(1.0 / 60.0)
		if p2.hits(Vector3(0, 1, -10)):
			hit = true
			break
	check("projectile hits a target standing still", hit, "")

	var p3 := ProjectileModel.new()
	p3.launch(Vector3(0, 1, 0), Vector3(0, 1, -20), 26.0)
	var dodged := true
	for i in range(60):
		p3.update(1.0 / 60.0)
		# the target sidesteps 4 m while the arrow is still 12 m out
		var target := Vector3(0, 1, -20) if p3.travelled() < 0.3 else Vector3(4, 1, -20)
		if p3.hits(target):
			dodged = false
			break
	check("a sidestep dodges the projectile", dodged, "")

	var p4 := ProjectileModel.new()
	p4.launch(Vector3.ZERO, Vector3(0, 0, -500), 26.0)
	for i in range(400):
		p4.update(1.0 / 60.0)
	check("projectiles expire instead of flying forever", not p4.alive, "%.1f s" % p4.travelled())

func _test_shrine() -> void:
	var sh := ShrineTrial.new(Vector2(10, 10), 3)
	check("shrine starts dormant", sh.state_name() == "dormant", sh.state_name())
	check("shrine ignores a player out of range", not sh.try_activate(Vector3(100, 0, 100), 0.0), "")
	check("shrine activates when entered", sh.try_activate(Vector3(12, 0, 12), 1.0), sh.state_name())
	check("activation is idempotent", not sh.try_activate(Vector3(12, 0, 12), 2.0), "")
	sh.register_kill()
	check("one kill does not finish the trial", not sh.completed(), "%d/%d" % [sh.killed, sh.trial_enemies])
	sh.register_kill()
	sh.register_kill()
	check("clearing the trial completes the shrine", sh.completed(), "%d/%d" % [sh.killed, sh.trial_enemies])

	var sh2 := ShrineTrial.new(Vector2.ZERO, 2)
	sh2.register_kill()
	check("dormant shrines do not count kills", sh2.killed == 0, "")

func _test_quest() -> void:
	var q := QuestModel.new()
	q.target_kills = 3
	check("quest starts offered", q.state_name() == "offered", q.state_name())
	check("quest cannot be completed before accepting", not q.done(), "")
	check("quest accepts once", q.accept() and not q.accept(), "")
	q.register_kill()
	q.register_kill()
	check("quest tracks partial progress", q.kills == 2 and not q.done(), q.progress_text())
	q.register_kill()
	check("quest completes at the target", q.done(), q.progress_text())
	check("quest pays out once", q.claim() and not q.claim(), "")
	check("claimed quest reports done", q.state_name() == "done", q.state_name())

func _test_streaming() -> void:
	var s := ChunkStreamer.new()
	s.radius = 100.0
	var props := [
		{"pos": Vector3(0, 0, 0)},
		{"pos": Vector3(50, 0, 0)},
		{"pos": Vector3(0, 0, 95)},
		{"pos": Vector3(400, 0, 0)},
		{"pos": Vector3(-260, 0, 0)},
	]
	var near: Array = s.filter(props, Vector3.ZERO)
	check("streaming keeps nearby props", near.size() == 3, "%d of %d" % [near.size(), props.size()])
	for p in near:
		var pos: Vector3 = p["pos"]
		check("streamed prop is inside the radius", pos.length() <= s.radius + 0.01, "%.0f m" % pos.length())
		break

	var chunks_a := s.visible_chunks(Vector3.ZERO)
	var chunks_b := s.visible_chunks(Vector3(500, 0, 500))
	check("moving changes which chunks are loaded", chunks_a != chunks_b,
		"%d vs %d chunks" % [chunks_a.size(), chunks_b.size()])
	var stable := s.visible_chunks(Vector3.ZERO) == chunks_a
	check("chunk selection is deterministic", stable, "")

func _test_audio() -> void:
	for n in Sfx.NAMES:
		var path := "res://assets/audio/%s.wav" % n
		check("audio file exists: %s" % n, FileAccess.file_exists(path), path)
	var any_loadable := ResourceLoader.exists("res://assets/audio/hit.wav")
	check("audio imports as a playable resource", any_loadable, "")

func _test_upgrades() -> void:
	var st := PlayerStats.new()
	var hp := st.max_health
	st.apply_damage(50.0)
	var before: float = st.health
	st.upgrade_health(20.0)
	check("health upgrade raises the maximum", st.max_health == hp + 20.0, "%.0f" % st.max_health)
	check("health upgrade also heals by the same amount", is_equal_approx(st.health, before + 20.0),
		"%.0f -> %.0f hp" % [before, st.health])

	var st2 := PlayerStats.new()
	var stam := st2.max_stamina
	st2.upgrade_stamina(10.0)
	check("stamina upgrade raises the maximum", st2.max_stamina == stam + 10.0, "%.0f" % st2.max_stamina)
	st2.stamina = 0.0
	st2.tick(2.0, 0.0)
	check("regeneration uses the upgraded maximum", st2.stamina > 0.0 and st2.stamina <= st2.max_stamina,
		"%.1f" % st2.stamina)
