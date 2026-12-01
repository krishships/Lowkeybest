extends Node3D

## Main scene. Generates the world, builds its meshes, drops the player in a hub
## and shows what the generator decided. Press R for a new world, F1 for help.

const DEFAULT_SEED := 20261201
const PlayerScript := preload("res://src/player/player.gd")

var terrain: TerrainGen
var placer: Placer
var world_seed := DEFAULT_SEED
var world_root: Node3D
var player: CharacterBody3D
var hud: CanvasLayer
var info: Label
var stats_label: Label
var hint: Label
var enemies: Array = []
var enemy_pool: TokenPool
var respawn_timer := 0.0
var gen_ms := 0

func _ready() -> void:
	_build_environment()
	world_root = Node3D.new()
	world_root.name = "GeneratedWorld"
	add_child(world_root)

	player = PlayerScript.new()
	player.name = "Player"
	add_child(player)

	_build_hud()
	generate(world_seed)

func _build_environment() -> void:
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.18, 0.30, 0.52)
	sky_mat.sky_horizon_color = Color(0.72, 0.74, 0.72)
	sky_mat.ground_bottom_color = Color(0.14, 0.15, 0.16)
	sky_mat.ground_horizon_color = Color(0.55, 0.56, 0.52)
	sky_mat.sun_angle_max = 22.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.fog_enabled = true
	env.fog_light_color = Color(0.68, 0.72, 0.76)
	env.fog_density = 0.0016
	env.fog_sky_affect = 0.4

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46, -38, 0)
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 220.0
	add_child(sun)

func _build_hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	var panel := ColorRect.new()
	panel.color = Color(0.04, 0.05, 0.07, 0.72)
	panel.position = Vector2(14, 14)
	panel.size = Vector2(430, 186)
	hud.add_child(panel)

	info = Label.new()
	info.position = Vector2(26, 22)
	info.add_theme_color_override("font_color", Color(0.92, 0.90, 0.82))
	hud.add_child(info)

	stats_label = Label.new()
	stats_label.position = Vector2(26, 214)
	stats_label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.55))
	hud.add_child(stats_label)

	hint = Label.new()
	hint.position = Vector2(26, 500)
	hint.add_theme_color_override("font_color", Color(0.80, 0.78, 0.70))
	hint.text = "WASD move   Shift sprint   Space jump/glide   push into cliffs to climb   J / click attack   R new world   F1 help"
	hud.add_child(hint)

func generate(s: int) -> void:
	world_seed = s
	var t0 := Time.get_ticks_msec()
	for c in world_root.get_children():
		c.queue_free()
		world_root.remove_child(c)

	terrain = TerrainGen.new()
	terrain.generate(s)
	placer = Placer.new()
	placer.run(terrain, s)

	_build_terrain_mesh()
	PropFactory.build_scatter(world_root, placer.props)
	PropFactory.build_hero(world_root, placer)
	_spawn_enemies()

	var hub: Dictionary = placer.hubs[0] if not placer.hubs.is_empty() else {"pos": Vector2.ZERO}
	var spawn := Vector3(hub["pos"].x, terrain.height_at(hub["pos"].x, hub["pos"].y) + 2.0, hub["pos"].y)
	player.terrain = terrain
	player.teleport_to(spawn)

	gen_ms = Time.get_ticks_msec() - t0
	_update_hud()

func _spawn_enemies() -> void:
	enemies.clear()
	enemy_pool = TokenPool.new()
	enemy_pool.max_tokens = 2
	var roles := ["rusher", "tank", "sniper", "support"]
	var eid := 0
	for camp in placer.camps:
		var count := 2 if eid % 2 == 0 else 1
		for k in range(count):
			var body := EnemyBody.new()
			var ang := float(eid) * 2.1 + float(k) * 1.7
			var ex: float = camp["pos"].x + cos(ang) * 3.0
			var ez: float = camp["pos"].y + sin(ang) * 3.0
			body.setup(eid, roles[eid % roles.size()], enemy_pool, terrain, player, world_seed)
			body.add_to_group("enemies")
			world_root.add_child(body)
			body.global_position = Vector3(ex, terrain.height_at(ex, ez) + 1.2, ez)
			enemies.append(body)
			eid += 1

func _process(delta: float) -> void:
	if stats_label == null or player == null:
		return
	var alive := 0
	for e in enemies:
		if is_instance_valid(e) and e.brain and e.brain.alive:
			alive += 1
	stats_label.text = "HEALTH %d/%d   STAMINA %d/%d   ENEMIES %d/%d   %s" % [
		int(player.stats.health), int(PlayerStats.MAX_HEALTH),
		int(player.stats.stamina), int(PlayerStats.MAX_STAMINA),
		alive, enemies.size(),
		"GLIDING" if player.gliding else ("CLIMBING" if player.climbing else ("SPRINT" if player.sprinting else ""))]
	if player.dead:
		respawn_timer += delta
		if respawn_timer > 2.0:
			respawn_timer = 0.0
			var hub: Dictionary = placer.hubs[0]
			player.teleport_to(Vector3(hub["pos"].x, terrain.height_at(hub["pos"].x, hub["pos"].y) + 2.0, hub["pos"].y))

func _update_hud() -> void:
	var r: Dictionary = placer.report
	var lines := [
		"TRIANGLE FIELDS — seed %d" % world_seed,
		"generated in %d ms" % gen_ms,
		"",
		"hubs (valley minima)  %d" % r["hubs"],
		"road paths            %d  (%d cells)" % [r["roads"], r["road_cells"]],
		"landmarks / blockers  %d / %d" % [r["landmarks"], r["blockers"]],
		"shrines / towers      %d / %d" % [r["shrines"], r["towers"]],
		"camps                 %d" % r["camps"],
		"scattered props       %d" % r["props"],
		"parent/child clusters %d" % r["clusters"],
		"",
		"slope violations %d   cluster %d   clear-zone %d" % [
			r["slope_violations"], r["cluster_violations"], r["clear_violations"]],
		"sightline-passing POIs  %d" % r["sight_ok"],
	]
	info.text = "\n".join(lines)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			generate(randi() % 1000000)
		elif event.keycode == KEY_F1:
			hint.visible = not hint.visible
		elif event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

# ------------------------------------------------------------------ meshes
func _build_terrain_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := terrain.world_size * 0.5
	var g := terrain.grid

	for z in range(g - 1):
		for x in range(g - 1):
			var i0 := z * g + x
			var i1 := z * g + x + 1
			var i2 := (z + 1) * g + x
			var i3 := (z + 1) * g + x + 1
			_tri(st, i0, i2, i1, half)
			_tri(st, i1, i2, i3, half)

	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.name = "Terrain"
	world_root.add_child(mi)

	# collision: a heightmap shape, scaled to the cell size
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = g
	hm.map_depth = g
	hm.map_data = terrain.heights
	cs.shape = hm
	cs.scale = Vector3(terrain.cell, 1.0, terrain.cell)
	body.add_child(cs)
	body.name = "TerrainBody"
	world_root.add_child(body)

func _tri(st: SurfaceTool, a: int, b: int, c: int, half: float) -> void:
	var g := terrain.grid
	var pts := [a, b, c]
	# flat-shaded triangles read better at this scale
	var va := _vert(a, half)
	var vb := _vert(b, half)
	var vc := _vert(c, half)
	var n := (vb - va).cross(vc - va).normalized()
	for p in pts:
		var v := _vert(p, half)
		st.set_color(_color_at(p))
		st.set_normal(n)
		st.add_vertex(v)

func _vert(i: int, half: float) -> Vector3:
	var g := terrain.grid
	var x := i % g
	var z := int(i / g)
	return Vector3(float(x) * terrain.cell - half, terrain.heights[i], float(z) * terrain.cell - half)

func _color_at(i: int) -> Color:
	var h := terrain.heights[i]
	var s := terrain.slopes[i]
	if h < terrain.water_level + 1.2:
		return Color(0.62, 0.58, 0.44)
	if s > 35.0:
		return Color(0.38, 0.37, 0.39) if h < 70.0 else Color(0.86, 0.88, 0.92)
	if s >= 15.0:
		return Color(0.42, 0.40, 0.34)
	if h > 82.0:
		return Color(0.78, 0.80, 0.84)
	return Color(0.30, 0.48, 0.26)
