extends CharacterBody3D
class_name EnemyBody

## A body that runs an EnemyBrain. It owns perception (vision cone + heightfield
## line of sight + hearing) and motion; every decision lives in the brain.

const BRAIN := preload("res://src/enemies/enemy_brain.gd")

var brain
var terrain: TerrainGen
var player: CharacterBody3D
var mesh_node: MeshInstance3D
var telegraph: MeshInstance3D
var gravity := 24.0

func setup(p_id: int, p_arch: String, p_pool, p_terrain: TerrainGen, p_player: CharacterBody3D, p_seed: int) -> void:
	brain = BRAIN.new(p_id, p_arch, p_pool, p_seed)
	terrain = p_terrain
	player = p_player
	name = "Enemy_%s_%d" % [p_arch, p_id]

	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 1.7
	shape.shape = cap
	shape.position.y = 0.85
	add_child(shape)

	mesh_node = MeshInstance3D.new()
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.45
	body_mesh.height = 1.7
	mesh_node.mesh = body_mesh
	var mat := StandardMaterial3D.new()
	var col: Color = brain.p["color"]
	mat.albedo_color = col
	mesh_node.material_override = mat
	mesh_node.position.y = 0.85
	add_child(mesh_node)

	# the telegraph: a bright ring that appears during windup, never before damage
	telegraph = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.55
	ring.outer_radius = 0.75
	telegraph.mesh = ring
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color(1.0, 0.25, 0.2)
	tmat.emission_enabled = true
	tmat.emission = Color(1.0, 0.3, 0.2)
	telegraph.material_override = tmat
	telegraph.position.y = 1.9
	telegraph.visible = false
	add_child(telegraph)

func _physics_process(delta: float) -> void:
	if brain == null or not brain.alive:
		if mesh_node:
			mesh_node.visible = false
		if telegraph:
			telegraph.visible = false
		return

	var self_pos := global_position
	var player_pos := player.global_position if player else global_position
	var los := false
	var heard := false
	if player and terrain:
		los = terrain.has_sight(self_pos, player_pos, 1.5)
		var dist := Vector2(self_pos.x - player_pos.x, self_pos.z - player_pos.z).length()
		heard = dist <= float(brain.p["hearing"])   # hearing ignores walls

	# only nearby allies count, so a support cannot heal across the map
	var allies: Array = []
	for n in get_tree().get_nodes_in_group("enemies"):
		if n == self or n.brain == null:
			continue
		var d := Vector2(n.global_position.x - self_pos.x, n.global_position.z - self_pos.z).length()
		if d <= float(brain.p["range"]):
			allies.append(n.brain)

	var ctx := {
		"self_pos": self_pos,
		"player_pos": player_pos,
		"los": los,
		"heard": heard,
		"allies": allies
	}
	brain.update(delta, ctx)
	var it: Dictionary = brain.intent(ctx)

	var move: Vector3 = it["move"]
	var speed: float = it["speed"]
	velocity.x = move.x * speed
	velocity.z = move.z * speed
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = -0.5
	move_and_slide()

	# snap to the terrain if we walked off a lip
	if terrain and global_position.y < terrain.height_at(global_position.x, global_position.z) - 3.0:
		global_position.y = terrain.height_at(global_position.x, global_position.z) + 1.0

	if mesh_node and brain.facing.length() > 0.1:
		var look := Vector3(brain.facing.x, 0.0, brain.facing.z)
		if look.length() > 0.01:
			mesh_node.rotation.y = atan2(look.x, look.z)

	if telegraph:
		telegraph.visible = brain.state == BRAIN.S.WINDUP
		if telegraph.visible:
			var k: float = clampf(brain.state_time / maxf(float(brain.p["windup"]), 0.01), 0.0, 1.0)
			telegraph.scale = Vector3.ONE * lerpf(0.5, 1.4, k)

	# damage lands once, after the telegraph, and only if the player is still there
	if brain.attack_pending and player:
		var dmg: float = float(brain.p["damage"])
		var reach: float = float(brain.p["range"]) + 0.6
		var flat_dist := Vector2(global_position.x - player.global_position.x,
			global_position.z - player.global_position.z).length()
		if flat_dist <= reach:
			if player.has_method("receive_hit"):
				player.receive_hit(dmg, (player.global_position - global_position).normalized())
