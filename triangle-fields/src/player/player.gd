extends CharacterBody3D

## Third-person walker. WASD to move, Shift to sprint, Space to jump,
## mouse to look. Spawns on the terrain the generator hands it.

const SPEED := 7.5
const SPRINT := 14.0
const ACCEL := 11.0
const GRAVITY := 26.0
const JUMP := 8.5
const MOUSE_SENS := 0.0026

var camera: Camera3D
var yaw := 0.0
var pitch := -0.22
var _spawn := Vector3.ZERO

func _ready() -> void:
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.8
	shape.shape = cap
	shape.position.y = 0.9
	add_child(shape)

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

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * MOUSE_SENS
		pitch = clampf(pitch - event.relative.y * MOUSE_SENS, -1.25, 0.55)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _physics_process(delta: float) -> void:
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

	var basis := Basis(Vector3.UP, yaw)
	var dir := (basis * Vector3(input.x, 0, input.z)).normalized()
	var speed := SPRINT if Input.is_key_pressed(KEY_SHIFT) else SPEED
	var target := dir * speed
	velocity.x = move_toward(velocity.x, target.x, ACCEL * delta * 10.0)
	velocity.z = move_toward(velocity.z, target.z, ACCEL * delta * 10.0)

	if is_on_floor():
		velocity.y = maxf(velocity.y, -1.0)
		if Input.is_key_pressed(KEY_SPACE):
			velocity.y = JUMP
	else:
		velocity.y -= GRAVITY * delta

	move_and_slide()

	# keep the walker out of the void if it somehow leaves the heightfield
	if global_position.y < -20.0:
		teleport_to(_spawn)

	# camera rig
	if camera:
		var cam_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
		camera.global_transform.basis = cam_basis
		camera.global_position = global_position + Vector3(0, 1.7, 0) + cam_basis * Vector3(0, 0, 5.0)
		camera.look_at(global_position + Vector3(0, 1.4, 0), Vector3.UP)
