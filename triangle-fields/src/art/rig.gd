extends Node3D
class_name Rig

## A jointed, animated character built from primitives. Not a skinned mesh —
## every limb is a node with its own rotation, driven by named clips.
## Clips: idle, walk, run, attack, windup, death.

const JOINTS := ["hips", "spine", "head", "arm_l", "arm_r", "leg_l", "leg_r", "weapon"]

var joints := {}
var clip := "idle"
var clip_t := 0.0
var dead_t := -1.0
var tint := Color(0.4, 0.6, 0.9)
var scale_f := 1.0
var moving := false

var _tex_cloth: Texture2D
var _tex_metal: Texture2D

func build(p_tint: Color, p_scale: float = 1.0) -> void:
	tint = p_tint
	scale_f = p_scale
	_tex_cloth = _load_tex("cloth")
	_tex_metal = _load_tex("metal")

	var hips := Node3D.new()
	hips.name = "hips"
	hips.position.y = 0.92 * scale_f
	add_child(hips)
	joints["hips"] = hips

	var spine := Node3D.new()
	spine.name = "spine"
	spine.position.y = 0.1 * scale_f
	hips.add_child(spine)
	joints["spine"] = spine
	_box(spine, Vector3(0.44, 0.52, 0.28) * scale_f, Vector3(0, 0.2 * scale_f, 0), tint, _tex_cloth)

	var head := Node3D.new()
	head.name = "head"
	head.position.y = 0.46 * scale_f
	spine.add_child(head)
	joints["head"] = head
	_box(head, Vector3(0.26, 0.28, 0.26) * scale_f, Vector3.ZERO, tint.lightened(0.18), null)

	for side in [-1, 1]:
		var arm := Node3D.new()
		arm.name = "arm_l" if side < 0 else "arm_r"
		arm.position = Vector3(0.3 * side * scale_f, 0.34 * scale_f, 0)
		spine.add_child(arm)
		joints[arm.name] = arm
		_box(arm, Vector3(0.15, 0.48, 0.15) * scale_f, Vector3(0, -0.24 * scale_f, 0),
			tint.darkened(0.12), _tex_cloth)

	for side in [-1, 1]:
		var leg := Node3D.new()
		leg.name = "leg_l" if side < 0 else "leg_r"
		leg.position = Vector3(0.15 * side * scale_f, 0, 0)
		hips.add_child(leg)
		joints[leg.name] = leg
		_box(leg, Vector3(0.17, 0.52, 0.17) * scale_f, Vector3(0, -0.26 * scale_f, 0),
			tint.darkened(0.22), _tex_cloth)

	var weapon := Node3D.new()
	weapon.name = "weapon"
	weapon.position.y = -0.48 * scale_f
	joints["arm_r"].add_child(weapon)
	joints["weapon"] = weapon
	_box(weapon, Vector3(0.07, 0.66, 0.07) * scale_f, Vector3(0, -0.3 * scale_f, 0),
		Color(0.88, 0.9, 0.94), _tex_metal)

	play("idle")

func _load_tex(name: String) -> Texture2D:
	var path := "res://assets/textures/%s.png" % name
	if ResourceLoader.exists(path):
		return load(path)
	return null

func _box(parent: Node3D, size: Vector3, offset: Vector3, color: Color, tex: Texture2D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if tex != null:
		mat.albedo_texture = tex
		mat.uv1_scale = Vector3(1, 1, 1)
	mat.roughness = 0.85
	mi.material_override = mat
	mi.position = offset
	parent.add_child(mi)
	return mi

func play(name: String) -> void:
	if clip == name:
		return
	clip = name
	clip_t = 0.0
	if name == "death":
		dead_t = 0.0

func _process(delta: float) -> void:
	clip_t += delta
	match clip:
		"idle":
			_pose_idle(clip_t)
		"walk":
			_pose_walk(clip_t, 6.0, 0.55)
		"run":
			_pose_walk(clip_t, 10.0, 0.85)
		"attack":
			_pose_attack(clip_t)
		"windup":
			_pose_windup(clip_t)
		"death":
			_pose_death(delta)

func _reset() -> void:
	for k in ["spine", "head", "arm_l", "arm_r", "leg_l", "leg_r"]:
		if joints.has(k):
			joints[k].rotation = Vector3.ZERO
	position.y = 0.0
	rotation.z = 0.0

func _pose_idle(t: float) -> void:
	_reset()
	var breathe := sin(t * 2.0)
	joints["spine"].rotation.x = breathe * 0.03
	joints["head"].rotation.y = sin(t * 0.7) * 0.12
	joints["arm_l"].rotation.x = breathe * 0.07
	joints["arm_r"].rotation.x = -breathe * 0.07

func _pose_walk(t: float, rate: float, amp: float) -> void:
	_reset()
	var s := sin(t * rate)
	joints["leg_l"].rotation.x = s * amp
	joints["leg_r"].rotation.x = -s * amp
	joints["arm_l"].rotation.x = -s * amp * 0.8
	joints["arm_r"].rotation.x = s * amp * 0.8
	joints["spine"].rotation.x = 0.06
	position.y = absf(s) * 0.05

func _pose_attack(t: float) -> void:
	_reset()
	var k := clampf(t / 0.28, 0.0, 1.0)
	# overhead swing: arm goes from raised to forward-down
	if k < 0.35:
		joints["arm_r"].rotation.x = lerpf(0.0, -2.1, k / 0.35)
	else:
		joints["arm_r"].rotation.x = lerpf(-2.1, 0.9, (k - 0.35) / 0.65)
	joints["spine"].rotation.y = lerpf(0.0, -0.35, k)
	joints["weapon"].rotation.x = 0.2

func _pose_windup(t: float) -> void:
	_reset()
	var k := clampf(t / 0.5, 0.0, 1.0)
	joints["arm_l"].rotation.x = -1.5 * k
	joints["arm_r"].rotation.x = -1.5 * k
	joints["spine"].rotation.x = -0.18 * k
	joints["head"].rotation.x = -0.1 * k
	position.y = 0.05 * k

func _pose_death(delta: float) -> void:
	dead_t += delta
	rotation.z = minf(PI * 0.5, rotation.z + delta * 3.0)
	position.y = maxf(-0.6, position.y - delta * 0.5)

func is_playing(name: String) -> bool:
	return clip == name
