extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var combos := [
		{"mask_lo":0.34,"mask_hi":0.80,"ridge_amp":78.0,"rim_boost":0.55,"rim_start":0.70},
		{"mask_lo":0.42,"mask_hi":0.86,"ridge_amp":74.0,"rim_boost":0.45,"rim_start":0.74},
		{"mask_lo":0.48,"mask_hi":0.90,"ridge_amp":70.0,"rim_boost":0.40,"rim_start":0.78},
		{"mask_lo":0.55,"mask_hi":0.94,"ridge_amp":66.0,"rim_boost":0.34,"rim_start":0.80},
	]
	for c in combos:
		var t := TerrainGen.new()
		for k in c.keys():
			t.cfg[k] = c[k]
		t.generate(20261201)
		var st := t.stats()
		print(JSON.stringify(c), " -> ", JSON.stringify(st))
	quit(0)
