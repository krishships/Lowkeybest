extends SceneTree

## Headless rule audit. Every BotW-style rule in the brief is asserted here.
## Run:  godot --headless --path . --script res://tools/tests/run_tests.gd

const SEED_A := 20261201
const SEED_B := 777001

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
	var t0 := Time.get_ticks_msec()
	var terrain := TerrainGen.new()
	terrain.generate(SEED_A)
	var p := Placer.new()
	p.run(terrain, SEED_A)
	var gen_ms := Time.get_ticks_msec() - t0
	print("--- generation: ", gen_ms, " ms")

	_test_terrain(terrain)
	_test_hubs(p, terrain)
	_test_roads(p)
	_test_slope_biomes(p)
	_test_clear_zones(p, terrain)
	_test_clusters(p)
	_test_pois(p, terrain)
	_test_landmarks(p)
	_test_determinism(terrain)

	var out := {"seed": SEED_A, "gen_ms": gen_ms, "failures": failures,
		"report": p.report, "tests": results}
	DirAccess.make_dir_recursive_absolute("res://logs")
	var f := FileAccess.open("res://logs/test.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(out, "  "))
		f.close()
	print("--- ", results.size() - failures, "/", results.size(), " checks passed")
	quit(0 if failures == 0 else 1)

func _test_terrain(t: TerrainGen) -> void:
	var st := t.stats()
	check("terrain has height range", st["max_height"] - st["min_height"] > 40.0, str(st))
	check("terrain is walkable (flat >= 30%)", st["flat_pct"] >= 30.0, "flat %s%%" % st["flat_pct"])
	check("terrain has real cliffs (>= 8%)", st["cliff_pct"] >= 8.0, "cliff %s%%" % st["cliff_pct"])
	check("all three slope bands exist",
		st["flat_pct"] > 0.0 and st["slope_pct"] > 0.0 and st["cliff_pct"] > 0.0, "")
	var in_bounds := true
	for h in t.heights:
		if h < 0.0 or h > TerrainGen.MAX_HEIGHT:
			in_bounds = false
			break
	check("heights within [0, MAX_HEIGHT]", in_bounds, "")

func _test_hubs(p: Placer, t: TerrainGen) -> void:
	check("at least 3 valley hubs", p.hubs.size() >= 3, "%d hubs" % p.hubs.size())
	var flat := true
	var spaced := true
	for i in range(p.hubs.size()):
		var h: Dictionary = p.hubs[i]
		if t.slope_at(h["pos"].x, h["pos"].y) > 9.0:
			flat = false
		for j in range(i + 1, p.hubs.size()):
			if h["pos"].distance_to(p.hubs[j]["pos"]) < 110.0 - 0.5:
				spaced = false
	check("hubs sit on flat ground (slope < 9 deg)", flat, "")
	check("hubs are at least 110 m apart", spaced, "")

func _test_roads(p: Placer) -> void:
	check("road network exists", p.road_paths.size() >= 2, "%d paths" % p.road_paths.size())
	# every hub must touch the road network
	var reached := {}
	var queue: Array = []
	if not p.road_cells.is_empty():
		queue.append(p.road_cells.keys()[0])
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		if reached.has(c):
			continue
		reached[c] = true
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
				Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var n: Vector2i = c + d
			if p.road_cells.has(n) and not reached.has(n):
				queue.append(n)
	var connected := true
	for hub in p.hubs:
		var hc: Vector2i = hub["cell"]
		var touching := false
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				if reached.has(Vector2i(hc.x + dx, hc.y + dz)):
					touching = true
		if not touching:
			connected = false
	check("every hub connects to the road graph", connected, "")

func _test_slope_biomes(p: Placer) -> void:
	var cliff_bad := 0
	var mid_bad := 0
	for pr in p.props:
		var s: float = pr["slope"]
		var k: String = pr["kind"]
		if s > Placer.SLOPE_CLIFF and not (k in ["boulder", "cliff_rock"]):
			cliff_bad += 1
		if s >= Placer.SLOPE_SPARSE and s <= Placer.SLOPE_CLIFF and (k in ["tree", "grass", "ruin"]):
			mid_bad += 1
	check("cliffs (>35 deg) hold boulders only", cliff_bad == 0, "%d violations" % cliff_bad)
	check("mid slopes (15-35 deg) hold no trees/grass/ruins", mid_bad == 0, "%d violations" % mid_bad)
	var has_tree := false
	var has_boulder := false
	for pr in p.props:
		if pr["kind"] == "tree":
			has_tree = true
		if pr["kind"] == "boulder":
			has_boulder = true
	check("flats grow trees and cliffs grow boulders", has_tree and has_boulder, "")

func _test_clear_zones(p: Placer, t: TerrainGen) -> void:
	var road_bad := 0
	var camp_bad := 0
	var shrine_bad := 0
	for pr in p.props:
		var pos: Vector3 = pr["pos"]
		if pr["slope"] > Placer.SLOPE_CLIFF:
			continue
		if p._dist_to_road(pos.x, pos.z) < Placer.CLEAR_ROAD - 0.01:
			road_bad += 1
		for c in p.camps:
			if Vector2(pos.x, pos.z).distance_to(c["pos"]) < Placer.CLEAR_CAMP - 0.01:
				camp_bad += 1
		for s in p.shrines + p.towers:
			if Vector2(pos.x, pos.z).distance_to(s["pos"]) < Placer.CLEAR_SHRINE - 0.01:
				shrine_bad += 1
	check("roads keep a 4 m clear buffer", road_bad == 0, "%d violations" % road_bad)
	check("camps keep a 6 m clear buffer", camp_bad == 0, "%d violations" % camp_bad)
	check("shrine entrances keep an 8 m clear buffer", shrine_bad == 0, "%d violations" % shrine_bad)

func _test_clusters(p: Placer) -> void:
	check("parent/child clusters exist", p.clusters.size() >= 8, "%d clusters" % p.clusters.size())
	var bad_count := 0
	var bad_dist := 0
	var bad_align := 0
	for c in p.clusters:
		var kids: Array = c["children"]
		if kids.size() < 3 or kids.size() > 5:
			bad_count += 1
		var par: Vector3 = c["parent"]
		for k in kids:
			var kp: Vector3 = k["pos"]
			var d := Vector2(par.x, par.z).distance_to(Vector2(kp.x, kp.z))
			if d < Placer.CLUSTER_RADIUS.x - 0.05 or d > Placer.CLUSTER_RADIUS.y + 0.05:
				bad_dist += 1
			var n: Vector3 = k["normal"]
			if n.dot(Vector3.UP) < 0.2:
				bad_align += 1
	check("each cluster has 3-5 children", bad_count == 0, "%d clusters out of range" % bad_count)
	check("children sit 3-8 m from the parent", bad_dist == 0, "%d out of range" % bad_dist)
	check("children are aligned to the terrain normal", bad_align == 0, "%d misaligned" % bad_align)

func _test_pois(p: Placer, t: TerrainGen) -> void:
	var pois: Array = p.shrines + p.towers
	check("shrines and towers were placed", pois.size() >= 2, "%d POIs" % pois.size())
	var spaced := true
	for i in range(pois.size()):
		for j in range(i + 1, pois.size()):
			if pois[i]["pos"].distance_to(pois[j]["pos"]) < Placer.POI_MIN_DIST - 0.5:
				spaced = false
	check("POIs are at least 65 m apart", spaced, "")
	var budget_ok := true
	var detail := ""
	for s in pois:
		var b: Dictionary = s["sight"]
		if int(b["major"]) < 1 or int(b["minor"]) < 2:
			budget_ok = false
			detail = "major %d minor %d" % [b["major"], b["minor"]]
	check("every POI sees 1+ landmark and 2+ smaller POIs", budget_ok, detail)
	# POIs must actually overlook something lower than themselves
	var overlooks := true
	for s in pois:
		var h: float = s["height"]
		var below := false
		for k in range(8):
			var ang := float(k) * TAU / 8.0
			var px: float = s["pos"].x + cos(ang) * 26.0
			var pz: float = s["pos"].y + sin(ang) * 26.0
			if h - t.height_at(px, pz) > 3.0:
				below = true
				break
		if not below:
			overlooks = false
	check("POIs sit above the ground they overlook", overlooks, "")

func _test_landmarks(p: Placer) -> void:
	check("large landmarks placed", p.landmarks.size() >= 3, "%d landmarks" % p.landmarks.size())
	var spaced := true
	for i in range(p.landmarks.size()):
		for j in range(i + 1, p.landmarks.size()):
			if p.landmarks[i]["pos"].distance_to(p.landmarks[j]["pos"]) < Placer.LANDMARK_MIN_DIST - 0.5:
				spaced = false
	check("landmarks are at least 120 m apart", spaced, "")
	check("medium ridge blockers placed", p.blockers.size() >= 5, "%d blockers" % p.blockers.size())

func _test_determinism(terrain: TerrainGen) -> void:
	var t2 := TerrainGen.new()
	t2.generate(SEED_A)
	var same_heights := true
	for i in range(0, terrain.heights.size(), 97):
		if absf(terrain.heights[i] - t2.heights[i]) > 0.0001:
			same_heights = false
			break
	check("same seed reproduces the same terrain", same_heights, "")

	var a := Placer.new()
	a.run(t2, SEED_A)
	var b := Placer.new()
	var t3 := TerrainGen.new()
	t3.generate(SEED_A)
	b.run(t3, SEED_A)
	var same_layout := a.props.size() == b.props.size() and a.hubs.size() == b.hubs.size() \
		and a.shrines.size() == b.shrines.size()
	if same_layout and not a.props.is_empty():
		for i in range(mini(40, a.props.size())):
			var pa: Vector3 = a.props[i]["pos"]
			var pb: Vector3 = b.props[i]["pos"]
			if pa.distance_to(pb) > 0.001:
				same_layout = false
				break
	check("same seed reproduces the same placement", same_layout,
		"%d vs %d props" % [a.props.size(), b.props.size()])

	var c := Placer.new()
	var t4 := TerrainGen.new()
	t4.generate(SEED_B)
	c.run(t4, SEED_B)
	var differs := c.hubs.size() != a.hubs.size() or c.props.size() != a.props.size()
	if not differs and not a.hubs.is_empty() and not c.hubs.is_empty():
		differs = a.hubs[0]["pos"].distance_to(c.hubs[0]["pos"]) > 1.0
	check("a different seed makes a different world", differs,
		"seed %d vs %d" % [SEED_A, SEED_B])
