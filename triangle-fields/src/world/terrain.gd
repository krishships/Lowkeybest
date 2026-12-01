extends RefCounted
class_name TerrainGen

## Heightfield generation.
## Composition: rolling fBm hills + ridged mountains masked by a low-frequency
## field + a bowl bias that lifts the map edges, so the interior reads as a
## valley basin ringed by peaks (the "gravity" shape the CEDEC notes describe).

const WORLD_SIZE := 512.0     # metres across
const GRID := 129             # samples per side (128 cells)
const MAX_HEIGHT := 120.0

var world_size: float = WORLD_SIZE
var grid: int = GRID
var cell: float
var heights := PackedFloat32Array()
var slopes := PackedFloat32Array()   # degrees, per cell
var normals := PackedVector3Array()
var water_level: float = 3.0

var _seed: int = 0

## Tunables — the shape of the world. Exposed so the generator can be swept.
var cfg := {
	"hills_amp": 11.0,
	"hills_freq": 0.0052,
	"ridge_amp": 78.0,
	"mask_lo": 0.34,
	"mask_hi": 0.80,
	"rim_boost": 0.55,
	"rim_start": 0.70,
	"basin_carve": 6.0,
	"rim_lift": 26.0,
}

func _init(p_world: float = WORLD_SIZE, p_grid: int = GRID) -> void:
	world_size = p_world
	grid = p_grid
	cell = world_size / float(grid - 1)

func generate(p_seed: int) -> void:
	_seed = p_seed
	var hills := FastNoiseLite.new()
	hills.seed = p_seed
	hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	hills.fractal_type = FastNoiseLite.FRACTAL_FBM
	hills.fractal_octaves = 5
	hills.frequency = float(cfg["hills_freq"])

	var ridges := FastNoiseLite.new()
	ridges.seed = p_seed + 977
	ridges.noise_type = FastNoiseLite.TYPE_SIMPLEX
	ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridges.fractal_octaves = 4
	ridges.frequency = 0.0031

	var mask := FastNoiseLite.new()
	mask.seed = p_seed + 4159
	mask.noise_type = FastNoiseLite.TYPE_SIMPLEX
	mask.fractal_type = FastNoiseLite.FRACTAL_FBM
	mask.fractal_octaves = 2
	mask.frequency = 0.0016

	var warp := FastNoiseLite.new()
	warp.seed = p_seed + 131
	warp.noise_type = FastNoiseLite.TYPE_SIMPLEX
	warp.fractal_type = FastNoiseLite.FRACTAL_FBM
	warp.fractal_octaves = 3
	warp.frequency = 0.0034

	var basins := FastNoiseLite.new()
	basins.seed = p_seed + 7331
	basins.noise_type = FastNoiseLite.TYPE_SIMPLEX
	basins.fractal_type = FastNoiseLite.FRACTAL_FBM
	basins.fractal_octaves = 2
	basins.frequency = 0.0022

	heights.resize(grid * grid)
	var half := world_size * 0.5
	var i := 0
	for z in range(grid):
		for x in range(grid):
			var wx := float(x) * cell - half
			var wz := float(z) * cell - half
			var r := clampf(Vector2(wx, wz).length() / half, 0.0, 1.0)
			# warp the radius so the basin edge and the rim are not a circle
			r = clampf(r + warp.get_noise_2d(wx, wz) * 0.17, 0.0, 1.0)

			var h := hills.get_noise_2d(wx, wz) * float(cfg["hills_amp"]) + 10.0
			# mountains live in the mask's high bands, and always near the rim
			var m := smoothstep(float(cfg["mask_lo"]), float(cfg["mask_hi"]), mask.get_noise_2d(wx, wz))
			m = clampf(m + smoothstep(float(cfg["rim_start"]), 1.0, r) * float(cfg["rim_boost"]), 0.0, 1.0)
			var ridge_h := (ridges.get_noise_2d(wx, wz) * 0.5 + 0.5)
			ridge_h = pow(ridge_h, 1.6)
			h += ridge_h * float(cfg["ridge_amp"]) * m

			# soft basins carved into the flats
			h -= clampf(basins.get_noise_2d(wx, wz), 0.0, 1.0) * float(cfg["basin_carve"])

			# rim lift keeps the horizon closed (bowl bias)
			h += smoothstep(0.72, 1.02, r) * float(cfg["rim_lift"])

			heights[i] = clampf(h, 0.0, MAX_HEIGHT)
			i += 1

	_compute_slopes()

func _compute_slopes() -> void:
	slopes.resize(grid * grid)
	normals.resize(grid * grid)
	for z in range(grid):
		for x in range(grid):
			var hl := heights[z * grid + maxi(x - 1, 0)]
			var hr := heights[z * grid + mini(x + 1, grid - 1)]
			var hd := heights[maxi(z - 1, 0) * grid + x]
			var hu := heights[mini(z + 1, grid - 1) * grid + x]
			var dx := (hr - hl) / (2.0 * cell)
			var dz := (hu - hd) / (2.0 * cell)
			var n := Vector3(-dx, 1.0, -dz).normalized()
			normals[z * grid + x] = n
			slopes[z * grid + x] = rad_to_deg(acos(clampf(n.y, -1.0, 1.0)))

func height_at(wx: float, wz: float) -> float:
	var half := world_size * 0.5
	var gx := (wx + half) / cell
	var gz := (wz + half) / cell
	var x0 := clampi(int(floor(gx)), 0, grid - 1)
	var z0 := clampi(int(floor(gz)), 0, grid - 1)
	var x1 := mini(x0 + 1, grid - 1)
	var z1 := mini(z0 + 1, grid - 1)
	var tx := clampf(gx - float(x0), 0.0, 1.0)
	var tz := clampf(gz - float(z0), 0.0, 1.0)
	var h00 := heights[z0 * grid + x0]
	var h10 := heights[z0 * grid + x1]
	var h01 := heights[z1 * grid + x0]
	var h11 := heights[z1 * grid + x1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)

func slope_at(wx: float, wz: float) -> float:
	var half := world_size * 0.5
	var gx := clampi(int(round((wx + half) / cell)), 0, grid - 1)
	var gz := clampi(int(round((wz + half) / cell)), 0, grid - 1)
	return slopes[gz * grid + gx]

func normal_at(wx: float, wz: float) -> Vector3:
	var half := world_size * 0.5
	var gx := clampi(int(round((wx + half) / cell)), 0, grid - 1)
	var gz := clampi(int(round((wz + half) / cell)), 0, grid - 1)
	return normals[gz * grid + gx]

func cell_of(wx: float, wz: float) -> Vector2i:
	var half := world_size * 0.5
	return Vector2i(
		clampi(int(round((wx + half) / cell)), 0, grid - 1),
		clampi(int(round((wz + half) / cell)), 0, grid - 1)
	)

func world_of(c: Vector2i) -> Vector2:
	var half := world_size * 0.5
	return Vector2(float(c.x) * cell - half, float(c.y) * cell - half)

## Heightfield line-of-sight: marches the segment and reports the first blocker.
func has_sight(a: Vector3, b: Vector3, eye: float = 1.7) -> bool:
	var from := Vector3(a.x, a.y + eye, a.z)
	var to := Vector3(b.x, b.y + eye, b.z)
	var dist := from.distance_to(to)
	if dist < 0.5:
		return true
	var steps := int(ceil(dist / (cell * 0.75)))
	for s in range(1, steps):
		var t := float(s) / float(steps)
		var p := from.lerp(to, t)
		if height_at(p.x, p.z) > p.y - 0.4:
			return false
	return true

func stats() -> Dictionary:
	var mn := 1e9
	var mx := -1e9
	var bands := {"flat": 0, "slope": 0, "cliff": 0}
	var total := grid * grid
	for i in range(total):
		var h := heights[i]
		mn = minf(mn, h)
		mx = maxf(mx, h)
		var s := slopes[i]
		if s > 35.0:
			bands["cliff"] += 1
		elif s >= 15.0:
			bands["slope"] += 1
		else:
			bands["flat"] += 1
	return {
		"min_height": snappedf(mn, 0.01),
		"max_height": snappedf(mx, 0.01),
		"flat_pct": snappedf(100.0 * bands["flat"] / total, 0.1),
		"slope_pct": snappedf(100.0 * bands["slope"] / total, 0.1),
		"cliff_pct": snappedf(100.0 * bands["cliff"] / total, 0.1),
	}
