extends RefCounted
class_name Placer

## BotW-style world placement.
##
## The rules implemented here come from Nintendo's CEDEC 2017 field-design talk
## (triangle sightlines, "gravity" hubs) plus the constraint rules in the brief:
## slope biomes, Poisson macro-spacing, parent/child clusters, clear-zone buffers.
##
## Every rule is expressed as data first, then asserted by tools/tests/run_tests.gd.
## Nothing here needs the editor: it runs headless.

const SLOPE_CLIFF := 35.0      # above this: boulders and cliffs only
const SLOPE_SPARSE := 15.0     # between: scrub, rocks, climbing ledges
const CLEAR_ROAD := 4.0        # metres kept clear either side of a road
const CLEAR_CAMP := 6.0
const CLEAR_SHRINE := 8.0
const HUB_MIN_DIST := 110.0
const POI_MIN_DIST := 65.0
const LANDMARK_MIN_DIST := 120.0
const CLUSTER_RADIUS := Vector2(3.0, 8.0)
const MACRO_SPACING := 6.5     # Poisson-disc radius for scattered props

var terrain: TerrainGen
var rng := RandomNumberGenerator.new()

var hubs: Array = []
var road_cells := {}
var road_paths: Array = []
var landmarks: Array = []      # large triangles: peaks that act as visual markers
var blockers: Array = []       # medium triangles: ridges that hide what is behind
var shrines: Array = []
var towers: Array = []
var camps: Array = []
var props: Array = []
var clusters: Array = []
var report := {}

func run(t: TerrainGen, world_seed: int) -> void:
	terrain = t
	rng.seed = world_seed
	hubs.clear(); road_cells.clear(); road_paths.clear(); landmarks.clear()
	blockers.clear(); shrines.clear(); towers.clear(); camps.clear()
	props.clear(); clusters.clear()

	_find_hubs(5)
	_place_landmarks()   # landmarks first: spur roads need somewhere to lead
	_build_roads()
	_place_blockers()
	_place_pois()
	_place_camps()
	_scatter_poisson()
	_place_clusters()
	_enforce_clear_zones()
	report = _audit(world_seed)

# ---------------------------------------------------------------- hubs
## "Gravity" placement: safe hubs sit in local elevation minima, on flat ground,
## inside the valley basin, spaced far enough apart to read as separate places.
func _find_hubs(want: int) -> void:
	var half := terrain.world_size * 0.5
	var cands: Array = []
	var r := 7
	for z in range(r, terrain.grid - r):
		for x in range(r, terrain.grid - r):
			var s := terrain.slopes[z * terrain.grid + x]
			if s > 9.0:
				continue
			var w := terrain.world_of(Vector2i(x, z))
			if Vector2(w.x, w.y).length() > half * 0.62:
				continue
			var h := terrain.heights[z * terrain.grid + x]
			var is_min := true
			for dz in range(-r, r + 1, 3):
				for dx in range(-r, r + 1, 3):
					var zz := clampi(z + dz, 0, terrain.grid - 1)
					var xx := clampi(x + dx, 0, terrain.grid - 1)
					if terrain.heights[zz * terrain.grid + xx] < h - 0.5:
						is_min = false
						break
				if not is_min:
					break
			if is_min:
				cands.append({"cell": Vector2i(x, z), "h": h})
	cands.sort_custom(func(a, b): return a["h"] < b["h"])
	for c in cands:
		var w := terrain.world_of(c["cell"])
		var ok := true
		for h in hubs:
			if Vector2(w.x, w.y).distance_to(h["pos"]) < HUB_MIN_DIST:
				ok = false
				break
		if ok:
			hubs.append({
				"pos": Vector2(w.x, w.y),
				"cell": c["cell"],
				"height": c["h"],
				"name": "hub_%d" % hubs.size()
			})
		if hubs.size() >= want:
			break
	# the generator must always produce somewhere to stand
	if hubs.is_empty():
		hubs.append({"pos": Vector2.ZERO, "cell": terrain.cell_of(0, 0),
			"height": terrain.height_at(0, 0), "name": "hub_0"})

# ---------------------------------------------------------------- roads
## Roads run along low-slope contours between hubs (A* over a slope-weighted grid).
func _build_roads() -> void:
	if hubs.size() < 2:
		return
	var astar := AStarGrid2D.new()
	astar.region = Rect2i(0, 0, terrain.grid, terrain.grid)
	astar.cell_size = Vector2(1, 1)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	for z in range(terrain.grid):
		for x in range(terrain.grid):
			var s := terrain.slopes[z * terrain.grid + x]
			if s > 42.0:
				astar.set_point_solid(Vector2i(x, z), true)
			else:
				var w := 1.0
				if s > SLOPE_CLIFF:
					w = 45.0
				elif s > 20.0:
					w = 7.0
				elif s > 10.0:
					w = 2.0
				astar.set_point_weight_scale(Vector2i(x, z), w)

	# minimum spanning tree so every hub is reachable and roads are not duplicated
	var connected := [0]
	var remaining := []
	for i in range(1, hubs.size()):
		remaining.append(i)
	while not remaining.is_empty():
		var best := {"a": -1, "b": -1, "d": 1e12}
		for a in connected:
			for b in remaining:
				var d: float = hubs[a]["pos"].distance_to(hubs[b]["pos"])
				if d < best["d"]:
					best = {"a": a, "b": b, "d": d}
		var path := astar.get_id_path(hubs[best["a"]]["cell"], hubs[best["b"]]["cell"])
		if path.size() > 1:
			road_paths.append(path)
			for c in path:
				road_cells[c] = true
		connected.append(best["b"])
		remaining.erase(best["b"])

	# spur roads: every hub gets a road heading for its nearest landmark, so the
	# chain the CEDEC notes describe exists (hill -> road -> tower) 
	for hub in hubs:
		var nearest: Dictionary = {}
		var best_d := 1e12
		for l in landmarks:
			var d: float = hub["pos"].distance_to(l["pos"])
			if d < best_d:
				best_d = d
				nearest = l
		if nearest.is_empty() or best_d > 320.0:
			continue
		var start_c: Vector2i = hub["cell"]
		var goal_c: Vector2i = nearest["cell"]
		# stop short of the peak: roads do not climb the landmark
		var dir := (Vector2(goal_c) - Vector2(start_c)).normalized()
		var stop := Vector2i(Vector2(goal_c) - dir * 14.0)
		stop = Vector2i(clampi(stop.x, 1, terrain.grid - 2), clampi(stop.y, 1, terrain.grid - 2))
		if astar.is_point_solid(stop):
			continue
		var spur := astar.get_id_path(start_c, stop)
		if spur.size() > 1:
			road_paths.append(spur)
			for c in spur:
				road_cells[c] = true

func _near_road(cell: Vector2i, radius_cells: int) -> bool:
	for dz in range(-radius_cells, radius_cells + 1):
		for dx in range(-radius_cells, radius_cells + 1):
			if road_cells.has(Vector2i(cell.x + dx, cell.y + dz)):
				return true
	return false

func _dist_to_road(wx: float, wz: float) -> float:
	var c := terrain.cell_of(wx, wz)
	var best := 1e9
	for dz in range(-6, 7):
		for dx in range(-6, 7):
			var cc := Vector2i(c.x + dx, c.y + dz)
			if road_cells.has(cc):
				var w := terrain.world_of(cc)
				best = minf(best, Vector2(w.x, w.y).distance_to(Vector2(wx, wz)))
	return best

# ---------------------------------------------------------------- triangles
## The Triangle Rule at three scales: big peaks are landmarks (you steer by them),
## mid ridges block sight so the world reveals itself, small rocks set the tempo.
func _place_landmarks() -> void:
	var peaks: Array = []
	for z in range(4, terrain.grid - 4):
		for x in range(4, terrain.grid - 4):
			var h := terrain.heights[z * terrain.grid + x]
			if h < 52.0:
				continue
			var is_max := true
			for dz in range(-5, 6, 2):
				for dx in range(-5, 6, 2):
					var zz := clampi(z + dz, 0, terrain.grid - 1)
					var xx := clampi(x + dx, 0, terrain.grid - 1)
					if terrain.heights[zz * terrain.grid + xx] > h + 1.0:
						is_max = false
						break
				if not is_max:
					break
			if is_max:
				peaks.append({"cell": Vector2i(x, z), "h": h})
	peaks.sort_custom(func(a, b): return a["h"] > b["h"])
	for p in peaks:
		var w := terrain.world_of(p["cell"])
		var ok := true
		for l in landmarks:
			if Vector2(w.x, w.y).distance_to(l["pos"]) < LANDMARK_MIN_DIST:
				ok = false
				break
		if ok:
			landmarks.append({
				"pos": Vector2(w.x, w.y),
				"cell": p["cell"],
				"height": p["h"],
				"scale": "large",
				"kind": "peak_monolith"
			})
		if landmarks.size() >= 4:
			break

func _place_blockers() -> void:
	# mid-scale triangles: outcrops that stand beside the road and hide the next
	# valley until you walk around them
	var step := 3
	for z in range(step, terrain.grid - step, step):
		for x in range(step, terrain.grid - step, step):
			var s := terrain.slopes[z * terrain.grid + x]
			if s < 12.0 or s > 44.0:
				continue
			if not _near_road(Vector2i(x, z), 8):
				continue
			var w := terrain.world_of(Vector2i(x, z))
			blockers.append({
				"pos": Vector2(w.x, w.y),
				"cell": Vector2i(x, z),
				"height": terrain.heights[z * terrain.grid + x],
				"scale": "medium",
				"kind": "ridge_outcrop"
			})
			if blockers.size() >= 30:
				return

# ---------------------------------------------------------------- POIs
## Shrines and towers go on peaks and cliff edges that overlook the roads, and a
## candidate is only accepted when the sightline budget passes: at least one big
## landmark plus two or three smaller points of interest, and never a cluttered
## horizon.
func _place_pois() -> void:
	# 1. score every peak / cliff edge that overlooks a road near a hub
	var cands: Array = []
	for z in range(5, terrain.grid - 5, 2):
		for x in range(5, terrain.grid - 5, 2):
			var i := z * terrain.grid + x
			var s := terrain.slopes[i]
			var h := terrain.heights[i]
			if s < 12.0 or s > 48.0:
				continue
			var w := terrain.world_of(Vector2i(x, z))
			var near_hub := false
			for hub in hubs:
				var d: float = Vector2(w.x, w.y).distance_to(hub["pos"])
				if d > 60.0 and d < 240.0:
					near_hub = true
					break
			if not near_hub:
				continue
			if _dist_to_road(w.x, w.y) > 90.0:
				continue
			# it must overlook something: a drop, with the road visible below
			var best_drop := 0.0
			var overlooks := false
			for k in range(12):
				var ang := float(k) * TAU / 12.0
				var px: float = w.x + cos(ang) * 26.0
				var pz: float = w.y + sin(ang) * 26.0
				var drop: float = h - terrain.height_at(px, pz)
				if drop > best_drop:
					best_drop = drop
					var sees_road := _dist_to_road(px, pz) < 55.0
					var sees_hub := false
					for hub in hubs:
						if Vector2(px, pz).distance_to(hub["pos"]) < 70.0:
							sees_hub = true
							break
					overlooks = sees_road or sees_hub
			if best_drop < 4.0 or not overlooks:
				continue
			cands.append({
				"cell": Vector2i(x, z), "pos": Vector2(w.x, w.y), "h": h,
				"score": best_drop + (1.0 - _dist_to_road(w.x, w.y) / 90.0) * 12.0
			})
	cands.sort_custom(func(a, b): return a["score"] > b["score"])

	# 2. greedily take the best sites, checking the sightline budget as we go
	var rejected := 0
	for c in cands:
		if shrines.size() + towers.size() >= hubs.size() * 2:
			break
		var ok := true
		for p in shrines + towers:
			if c["pos"].distance_to(p["pos"]) < POI_MIN_DIST:
				ok = false
				break
		if not ok:
			continue
		var budget := _sightline_budget(c["pos"], c["h"])
		var minor_want := 2
		if int(budget["major"]) < 1 or int(budget["minor"]) < minor_want:
			rejected += 1
			continue
		var is_shrine := shrines.size() <= towers.size()
		var rec := {"pos": c["pos"], "cell": c["cell"], "height": c["h"],
			"kind": "shrine" if is_shrine else "tower", "sight": budget}
		if is_shrine:
			shrines.append(rec)
		else:
			towers.append(rec)
	poi_stats = {"candidates": cands.size(), "rejected_sightline": rejected,
		"top": cands.slice(0, 6).map(func(c): return [snappedf(c["pos"].x, 0.1), snappedf(c["pos"].y, 0.1), snappedf(c["score"], 0.1)])}

var poi_stats := {}

## What is actually visible from a point: big triangles vs smaller ones.
func _sightline_budget(pos: Vector2, h: float) -> Dictionary:
	var eye := Vector3(pos.x, h, pos.y)
	var major := 0
	var minor := 0
	for l in landmarks:
		var lp := Vector3(l["pos"].x, l["height"], l["pos"].y)
		if terrain.has_sight(eye, lp):
			major += 1
	for hub in hubs:
		var hp := Vector3(hub["pos"].x, hub["height"], hub["pos"].y)
		if terrain.has_sight(eye, hp):
			minor += 1
	for p in shrines + towers + camps:
		var pp := Vector3(p["pos"].x, p["height"], p["pos"].y)
		if terrain.has_sight(eye, pp):
			minor += 1
	return {"major": major, "minor": mini(minor, 9)}

# ---------------------------------------------------------------- camps
func _place_camps() -> void:
	var tries := 0
	while camps.size() < 6 and tries < 900:
		tries += 1
		var x := rng.randf_range(-terrain.world_size * 0.42, terrain.world_size * 0.42)
		var z := rng.randf_range(-terrain.world_size * 0.42, terrain.world_size * 0.42)
		if terrain.slope_at(x, z) > 9.0:
			continue
		var d_road := _dist_to_road(x, z)
		if d_road < 6.0 or d_road > 30.0:
			continue
		var ok := true
		for c in camps:
			if Vector2(x, z).distance_to(c["pos"]) < 70.0:
				ok = false
				break
		for s in shrines + towers:
			if Vector2(x, z).distance_to(s["pos"]) < 45.0:
				ok = false
				break
		if not ok:
			continue
		camps.append({"pos": Vector2(x, z), "height": terrain.height_at(x, z), "kind": "camp"})

# ---------------------------------------------------------------- scatter
## Poisson-disc macro spacing, then the slope biome decides what may exist there.
func _scatter_poisson() -> void:
	var forest := FastNoiseLite.new()
	forest.seed = int(rng.seed) + 21
	forest.noise_type = FastNoiseLite.TYPE_SIMPLEX
	forest.fractal_type = FastNoiseLite.FRACTAL_FBM
	forest.fractal_octaves = 3
	forest.frequency = 0.0055

	var samples := _poisson(Vector2(-terrain.world_size * 0.47, -terrain.world_size * 0.47),
		Vector2(terrain.world_size * 0.47, terrain.world_size * 0.47), MACRO_SPACING)
	for p in samples:
		var s := terrain.slope_at(p.x, p.y)
		var h := terrain.height_at(p.x, p.y)
		var n := terrain.normal_at(p.x, p.y)
		var kind := ""
		if s > SLOPE_CLIFF:
			# cliffs: boulders only — never trees, grass or structures
			kind = "boulder" if rng.randf() < 0.55 else "cliff_rock"
		elif s >= SLOPE_SPARSE:
			var r := rng.randf()
			kind = "scrub" if r < 0.55 else ("rock" if r < 0.9 else "ledge")
		else:
			var f := forest.get_noise_2d(p.x, p.y)
			var r := rng.randf()
			if f > 0.12:
				# woodland: trees dominate
				kind = "tree" if r < 0.62 else ("bush" if r < 0.84 else "grass")
			elif f > -0.06:
				kind = "tree" if r < 0.28 else ("grass" if r < 0.66 else ("bush" if r < 0.88 else "ruin"))
			else:
				# open meadow: grass and the odd ruin
				kind = "grass" if r < 0.62 else ("bush" if r < 0.82 else ("ruin" if r < 0.9 else "tree"))
		props.append({
			"kind": kind,
			"pos": Vector3(p.x, h, p.y),
			"normal": n,
			"slope": s,
			"scale": rng.randf_range(0.75, 1.35),
			"rot": rng.randf_range(0.0, TAU),
			"parent": null
		})

## Bridson's Poisson-disc sampling in world space.
func _poisson(min_c: Vector2, max_c: Vector2, radius: float) -> Array:
	var cell := radius / sqrt(2.0)
	var gw := int(ceil((max_c.x - min_c.x) / cell))
	var gh := int(ceil((max_c.y - min_c.y) / cell))
	var grid := {}
	var out: Array = []
	var active: Array = []
	var first := Vector2(rng.randf_range(min_c.x, max_c.x), rng.randf_range(min_c.y, max_c.y))
	active.append(first)
	grid[Vector2i(int((first.x - min_c.x) / cell), int((first.y - min_c.y) / cell))] = first
	out.append(first)
	var guard := 0
	while not active.is_empty() and guard < 60000:
		guard += 1
		var idx := rng.randi_range(0, active.size() - 1)
		var p: Vector2 = active[idx]
		var placed := false
		for k in range(14):
			var ang := rng.randf_range(0.0, TAU)
			var rad := rng.randf_range(radius, 2.0 * radius)
			var q := p + Vector2(cos(ang), sin(ang)) * rad
			if q.x < min_c.x or q.y < min_c.y or q.x > max_c.x or q.y > max_c.y:
				continue
			var gx := int((q.x - min_c.x) / cell)
			var gy := int((q.y - min_c.y) / cell)
			var ok := true
			for yy in range(maxi(gy - 2, 0), mini(gy + 3, gh)):
				for xx in range(maxi(gx - 2, 0), mini(gx + 3, gw)):
					if grid.has(Vector2i(xx, yy)):
						var o: Vector2 = grid[Vector2i(xx, yy)]
						if o.distance_to(q) < radius:
							ok = false
							break
				if not ok:
					break
			if ok:
				grid[Vector2i(gx, gy)] = q
				out.append(q)
				active.append(q)
				placed = true
				break
		if not placed:
			active.remove_at(idx)
	return out

# ---------------------------------------------------------------- clusters
## Parent/child clusters: one hero oak, then mushrooms, logs and a Korok-style
## rock circle within 3–8 m of the trunk, each sitting on the terrain normal.
func _place_clusters() -> void:
	var tries := 0
	var parents: Array = []
	while parents.size() < 16 and tries < 900:
		tries += 1
		var x := rng.randf_range(-terrain.world_size * 0.44, terrain.world_size * 0.44)
		var z := rng.randf_range(-terrain.world_size * 0.44, terrain.world_size * 0.44)
		if terrain.slope_at(x, z) > 12.0:
			continue
		if _dist_to_road(x, z) < CLEAR_ROAD + 4.0:
			continue
		var ok := true
		for p in parents:
			if Vector2(x, z).distance_to(p) < 30.0:
				ok = false
				break
		if not ok:
			continue
		parents.append(Vector2(x, z))
	for par in parents:
		var pv: Vector2 = par
		var hero := Vector3(pv.x, terrain.height_at(pv.x, pv.y), pv.y)
		var kinds := ["mushroom", "log", "korok_rock", "mushroom", "fern"]
		var children: Array = []
		var attempt := 0
		# retry the whole cluster until it has the 3-5 children the rule asks for
		while children.size() < 3 and attempt < 4:
			attempt += 1
			children.clear()
			var count := rng.randi_range(3, 5)
			for i in range(count):
				var placed_child := false
				for t in range(8):
					var ang := rng.randf_range(0.0, TAU)
					var rad := rng.randf_range(CLUSTER_RADIUS.x, CLUSTER_RADIUS.y)
					var cx: float = pv.x + cos(ang) * rad
					var cz: float = pv.y + sin(ang) * rad
					if terrain.slope_at(cx, cz) >= SLOPE_SPARSE:
						continue
					children.append({
						"kind": kinds[rng.randi_range(0, kinds.size() - 1)],
						"pos": Vector3(cx, terrain.height_at(cx, cz), cz),
						"normal": terrain.normal_at(cx, cz),
						"slope": terrain.slope_at(cx, cz),
						"scale": rng.randf_range(0.7, 1.2),
						"rot": rng.randf_range(0.0, TAU),
						"parent": hero
					})
					placed_child = true
					break
				if not placed_child:
					break
		if children.size() < 3:
			continue
		for ch in children:
			props.append(ch)
		clusters.append({"parent": hero, "children": children})

# ---------------------------------------------------------------- clear zones
## Nothing may block a road, a campfire or a shrine entrance.
func _enforce_clear_zones() -> void:
	var kept: Array = []
	for p in props:
		if p["slope"] > SLOPE_CLIFF:
			kept.append(p)   # boulders are allowed to line the cliffs
			continue
		var pos: Vector3 = p["pos"]
		if _dist_to_road(pos.x, pos.z) < CLEAR_ROAD:
			continue
		var blocked := false
		for c in camps:
			if Vector2(pos.x, pos.z).distance_to(c["pos"]) < CLEAR_CAMP:
				blocked = true
				break
		if blocked:
			continue
		for s in shrines + towers:
			if Vector2(pos.x, pos.z).distance_to(s["pos"]) < CLEAR_SHRINE:
				blocked = true
				break
		if blocked:
			continue
		kept.append(p)
	props = kept

# ---------------------------------------------------------------- audit
func _audit(world_seed: int) -> Dictionary:
	var counts := {}
	var slope_violations := 0
	var cluster_violations := 0
	var clear_violations := 0
	for p in props:
		counts[p["kind"]] = int(counts.get(p["kind"], 0)) + 1
		var s: float = p["slope"]
		if s > SLOPE_CLIFF and p["kind"] in ["tree", "grass", "bush", "ruin", "scrub", "fern", "mushroom", "log"]:
			slope_violations += 1
		if s >= SLOPE_SPARSE and s <= SLOPE_CLIFF and p["kind"] in ["tree", "grass", "ruin"]:
			slope_violations += 1
		var pos: Vector3 = p["pos"]
		if p["slope"] <= SLOPE_CLIFF and _dist_to_road(pos.x, pos.z) < CLEAR_ROAD:
			clear_violations += 1
	for c in clusters:
		var par: Vector3 = c["parent"]
		for ch in c["children"]:
			var cp: Vector3 = ch["pos"]
			var d := par.distance_to(cp)
			if d < CLUSTER_RADIUS.x - 0.01 or d > CLUSTER_RADIUS.y + 0.01:
				cluster_violations += 1
	var sight_ok := 0
	for s in shrines + towers:
		var b: Dictionary = s["sight"]
		if int(b["major"]) >= 1 and int(b["minor"]) >= 2:
			sight_ok += 1
	return {
		"seed": world_seed,
		"hubs": hubs.size(),
		"roads": road_paths.size(),
		"road_cells": road_cells.size(),
		"landmarks": landmarks.size(),
		"blockers": blockers.size(),
		"shrines": shrines.size(),
		"towers": towers.size(),
		"camps": camps.size(),
		"props": props.size(),
		"clusters": clusters.size(),
		"kinds": counts,
		"slope_violations": slope_violations,
		"cluster_violations": cluster_violations,
		"clear_violations": clear_violations,
		"sight_ok": sight_ok,
	}
