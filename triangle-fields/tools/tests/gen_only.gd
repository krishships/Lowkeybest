extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var t := TerrainGen.new()
	t.generate(20261201)
	var p := Placer.new()
	p.run(t, 20261201)
	print("TOTAL_MS=", Time.get_ticks_msec() - t0)
	print("TERRAIN=", JSON.stringify(t.stats()))
	print("POI=", JSON.stringify(p.poi_stats))
	print("REPORT=", JSON.stringify(p.report))
	quit(0)
