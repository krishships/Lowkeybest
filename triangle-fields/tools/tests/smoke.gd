extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var t := TerrainGen.new()
	var t0 := Time.get_ticks_msec()
	t.generate(20261201)
	var ms := Time.get_ticks_msec() - t0
	print("TERRAIN_MS=", ms)
	print("STATS=", JSON.stringify(t.stats()))
	print("H_AT_CENTER=", snappedf(t.height_at(0.0, 0.0), 0.01))
	print("SLOPE_CENTER=", snappedf(t.slope_at(0.0, 0.0), 0.1))
	print("SIGHT_SELF=", t.has_sight(Vector3(0, t.height_at(0,0), 0), Vector3(20, t.height_at(20,20), 20)))
	quit(0)
