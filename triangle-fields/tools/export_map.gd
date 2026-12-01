extends SceneTree

## Dumps one generated world as JSON so it can be drawn outside the engine
## (tools/render_map.py) — the cheap way to eyeball layout without a GPU.

func _init() -> void:
	call_deferred("_run")

func _xy(list: Array) -> Array:
	var out: Array = []
	for e in list:
		out.append([e["pos"].x, e["pos"].y, e.get("height", 0.0)])
	return out

func _run() -> void:
	var seed_value := 20261201
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		seed_value = int(args[0])
	var t := TerrainGen.new()
	t.generate(seed_value)
	var p := Placer.new()
	p.run(t, seed_value)

	var props: Array = []
	for pr in p.props:
		props.append([pr["kind"], pr["pos"].x, pr["pos"].z])

	var clusters: Array = []
	for c in p.clusters:
		var one: Array = [[c["parent"].x, c["parent"].z]]
		for ch in c["children"]:
			one.append([ch["pos"].x, ch["pos"].z])
		clusters.append(one)

	var roads: Array = []
	for c in p.road_cells.keys():
		roads.append([c.x, c.y])

	var out := {
		"seed": seed_value,
		"grid": t.grid,
		"world_size": t.world_size,
		"heights": Array(t.heights),
		"slopes": Array(t.slopes),
		"roads": roads,
		"hubs": _xy(p.hubs),
		"landmarks": _xy(p.landmarks),
		"blockers": _xy(p.blockers),
		"shrines": _xy(p.shrines),
		"towers": _xy(p.towers),
		"camps": _xy(p.camps),
		"clusters": clusters,
		"props": props,
		"report": p.report,
	}
	DirAccess.make_dir_recursive_absolute("res://logs")
	var f := FileAccess.open("res://logs/world.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("WROTE world.json props=", p.props.size(), " hubs=", p.hubs.size(), " roads=", roads.size())
	quit(0)
