extends CharacterBody3D

## Third-person walker with combat and traversal.
## WASD move, Shift sprint, Space jump/glide, J or left-click attack,
## mouse look. Climb by pushing into a cliff while you have stamina.

signal died
signal attacked
signal hurt

const SPEED := 7.5
const SPRINT := 14.0
const ACCEL := 11.0
const GRAVITY := 26.0
const JUMP := 8.5
const MOUSE_SENS := 0.0026
const CLIMB_SPEED := 2.4
const ATTACK_TIME := 0.28

var camera: Camera3D
var yaw := 0.0
var pitch := -0.22
var stats := PlayerStats.new()
var terrain: TerrainGen
var attack_timer := 0.0
var attack_cd := 0.0
var attack_hit_done := false
var swinging := false
var climbing := false
var gliding := false
var sprinting := false
var dead := false
var rig: Rig
var _spawn := Vector3.ZERO

func _ready() -> void:
	add_to_group("player")
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.8
	shape.shape = cap
	shape.position.y = 0.9
	add_child(shape)

	rig = Rig.new()
	rig.build(Color(0.42, 0.60, 0.92), 1.0)
	add_child(rig)

	camera = Camera3D.new()
	camera.fov = 72.0
	camera.far = 900.0
	camera.position = Vector3(0, 2.1, 5.0)
	camera.name = "Camera3D"
	add_child(camera)
	camera.current = true

func teleport_to(p: Vector3) -> void:
	_spawn = p
	global_position = p + Vector3(0, 2.2, 0)
	velocity = Vector3.ZERO
	stats.reset()
	dead = false

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * MOUSE_SENS
		pitch = clampf(pitch - event.relative.y * MOUSE_SENS, -1.25, 0.55)
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif event.button_index == MOUSE_BUTTON_LEFT:
			start_attack()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func start_attack() -> void:
	if dead or attack_cd > 0.0:
		return
	attack_cd = 0.45
	attack_timer = ATTACK_TIME
	attack_hit_done = false
	swinging = true
	attacked.emit()

func receive_hit(amount: float, from_dir: Vector3) -> bool:
	if dead:
		return false
	if not stats.apply_damage(amount):
		return false
	velocity += Vector3(from_dir.x, 0.0, from_dir.z).normalized() * 6.0
	velocity.y = maxf(velocity.y, 3.0)
	hurt.emit()
	if not stats.alive():
		dead = true
		emit_signal("died")
	return true

func _physics_process(delta: float) -> void:
	if dead:
		velocity = Vector3.ZERO
		return

	var input := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		input.z -= 1.0
	if Input.is_key_pressed(KEY_S):
		input.z += 1.0
	if Input.is_key_pressed(KEY_A):
		input.x -= 1.0
	if Input.is_key_pressed(KEY_D):
		input.x += 1.0
	input = input.normalized()
	if Input.is_key_pressed(KEY_J):
		start_attack()

	var basis := Basis(Vector3.UP, yaw)
	var dir := (basis * Vector3(input.x, 0, input.z)).normalized()

	sprinting = Input.is_key_pressed(KEY_SHIFT) and input.length() > 0.1 and stats.stamina > 1.0
	var speed := SPRINT if sprinting else SPEED
	var target := dir * speed
	velocity.x = move_toward(velocity.x, target.x, ACCEL * delta * 10.0)
	velocity.z = move_toward(velocity.z, target.z, ACCEL * delta * 10.0)

	var slope := 0.0
	if terrain:
		slope = terrain.slope_at(global_position.x, global_position.z)

	# climb: push into a cliff and you go up, while stamina lasts
	climbing = false
	if is_on_wall() and input.length() > 0.1 and stats.can_climb(slope) and not is_on_floor():
		velocity.y = CLIMB_SPEED
		climbing = true

	# glide: hold jump while falling
	gliding = false
	if not is_on_floor() and velocity.y < 0.0 and Input.is_key_pressed(KEY_SPACE) and stats.can_glide(true, true):
		velocity.y = stats.glide_fall_speed(velocity.y)
		gliding = true

	if is_on_floor():
		velocity.y = maxf(velocity.y, -1.0)
		if Input.is_key_pressed(KEY_SPACE) and not gliding:
			velocity.y = JUMP
	elif not climbing and not gliding:
		velocity.y -= GRAVITY * delta

	move_and_slide()

	var drain := 0.0
	if sprinting:
		drain += PlayerStats.SPRINT_DRAIN
	if climbing:
		drain += PlayerStats.CLIMB_DRAIN
	if gliding:
		drain += PlayerStats.GLIDE_DRAIN
	stats.tick(delta, drain)

	attack_cd = maxf(0.0, attack_cd - delta)
	if attack_timer > 0.0:
		attack_timer = maxf(0.0, attack_timer - delta)
		# the hit lands in the middle of the swing, not on the keypress
		if not attack_hit_done and attack_timer <= ATTACK_TIME * 0.6:
			attack_hit_done = true
			_resolve_attack()
		if attack_timer <= 0.0:
			swinging = false

	if global_position.y < -20.0:
		teleport_to(_spawn)

	if rig:
		if dead:
			rig.play("death")
		elif swinging:
			rig.play("attack")
		elif climbing:
			rig.play("walk")
		else:
			var planar := Vector2(velocity.x, velocity.z).length()
			if planar > 10.0:
				rig.play("run")
			elif planar > 1.0:
				rig.play("walk")
			else:
				rig.play("idle")
		rig.rotation.y = yaw + PI

	if camera:
		var cam_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
		camera.global_transform.basis = cam_basis
		camera.global_position = global_position + Vector3(0, 1.7, 0) + cam_basis * Vector3(0, 0, 5.0)
		camera.look_at(global_position + Vector3(0, 1.4, 0), Vector3.UP)

func facing_dir() -> Vector3:
	return Vector3(sin(yaw), 0.0, cos(yaw)) * -1.0

func _resolve_attack() -> void:
	var fwd := facing_dir()
	for e in get_tree().get_nodes_in_group("enemies"):
		var body = e
		if body.brain == null or not body.brain.alive:
			continue
		var target: Vector3 = body.global_position
		if not stats.in_attack_arc(global_position, fwd, target):
			continue
		var from_dir: Vector3 = (body.global_position - global_position).normalized()
		body.brain.take_hit(PlayerStats.ATTACK_DAMAGE, from_dir)
