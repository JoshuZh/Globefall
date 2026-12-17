extends Camera3D
## Over-the-shoulder camera for the local player. Owns the aim (yaw/pitch)
## and turns device input into a PlayerInput each tick.

const Aim := preload("res://combat/aim.gd")
const MOUSE_SENSITIVITY: float = 0.0025
const STICK_SENSITIVITY: float = 3.0
const STICK_DEADZONE: float = 0.15
const BASE_FOV: float = 75.0
const SPEED_FOV: float = 14.0  # extra degrees at full sprint / slide speed
const SHAKE_MOVE: float = 0.22  # metres of jitter at full trauma
const SHAKE_ROLL: float = 0.05  # radians of roll at full trauma (roll keeps the crosshair true)

var yaw: float = 0.0
var pitch: float = -0.1
var local_id: int = 1
var players: Node3D = null
var ui_open: bool = false  # a menu (shop) owns the mouse
var override: Node3D = null  # photocard: hold this framing instead of following
var trauma: float = 0.0  # 0..1 screen shake, decays (add_trauma)
var _speed: float = 0.0
var _last_pos: Vector3 = Vector3.INF
var _last_vy: float = 0.0
var _dip: float = 0.0
var _noise_t: float = 0.0
var sprint_latch: bool = false  # Shift toggles sprint on; it stays on until you stop


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event
		yaw = wrapf(yaw - motion.relative.x * MOUSE_SENSITIVITY, -PI, PI)
		pitch = clampf(pitch - motion.relative.y * MOUSE_SENSITIVITY, -PlayerInput.MAX_PITCH, PlayerInput.MAX_PITCH)
	elif event is InputEventMouseButton and event.is_pressed() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not ui_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("release_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if stick.length() > STICK_DEADZONE:
		yaw = wrapf(yaw - stick.x * STICK_SENSITIVITY * delta, -PI, PI)
		pitch = clampf(pitch - stick.y * STICK_SENSITIVITY * delta, -PlayerInput.MAX_PITCH, PlayerInput.MAX_PITCH)
	if override != null:
		global_transform = override.global_transform
		return
	if players == null:
		return
	var me: Node3D = players.get_node_or_null(str(local_id))
	if me != null:
		var t: Transform3D = Aim.camera_transform(me.global_position, yaw, pitch)
		t.origin = _clear_of_walls(me, t.origin)
		_feel(me, delta)
		# Shake moves the camera and rolls it, but never turns it: the
		# crosshair stays exactly where shots go.
		_noise_t += delta * 40.0
		var s: float = trauma * trauma
		var jitter := Vector3(sin(_noise_t * 1.13), sin(_noise_t * 1.71 + 1.0), 0.0) * SHAKE_MOVE * s
		t.origin += t.basis * jitter + Vector3(0, -_dip, 0)
		t.basis = t.basis * Basis(Vector3.BACK, sin(_noise_t * 0.93 + 2.0) * SHAKE_ROLL * s)
		global_transform = t


## Screen shake: 0..1, adds up and decays.
func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


## Speed widens the view; a hard landing dips the camera.
func _feel(me: Node3D, delta: float) -> void:
	trauma = maxf(0.0, trauma - delta * 1.6)
	if delta <= 0.0:
		return
	if _last_pos == Vector3.INF:
		_last_pos = me.global_position
	var moved: Vector3 = me.global_position - _last_pos
	_last_pos = me.global_position
	var vy: float = moved.y / delta
	_speed = lerpf(_speed, Vector2(moved.x, moved.z).length() / delta, minf(1.0, delta * 8.0))
	if _last_vy < -8.0 and vy > -1.0:
		_dip = clampf(-_last_vy / 60.0, 0.0, 0.3)  # landed
		add_trauma(clampf(-_last_vy / 60.0, 0.0, 0.25))
	_last_vy = vy
	_dip = move_toward(_dip, 0.0, delta * 1.2)
	var base: float = float(me.get("base_speed")) if me.get("base_speed") != null else 7.0
	var over: float = clampf((_speed - base) / maxf(base, 1.0), 0.0, 1.0)
	fov = lerpf(fov, BASE_FOV + SPEED_FOV * over, minf(1.0, delta * 6.0))


## Pulls the camera in front of any wall between the player and the camera.
## The host does the same when it aims your shots (combat/aim.gd).
func _clear_of_walls(me: Node3D, wanted: Vector3) -> Vector3:
	return Aim.clear_of_walls(get_world_3d().direct_space_state, me, wanted)


func read_input() -> PlayerInput:
	var input := PlayerInput.new()
	input.move = Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	input.yaw = yaw
	input.pitch = pitch
	input.jump = Input.is_action_pressed("jump")
	if Input.is_action_just_pressed("sprint"):
		sprint_latch = not sprint_latch
	if input.move.length() < 0.2:
		sprint_latch = false  # stopping ends a sprint, like Risk of Rain 2
	input.sprint = sprint_latch or Input.is_action_pressed("sprint")
	input.crouch = Input.is_action_pressed("crouch")
	var aiming: bool = not ui_open and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or Input.get_connected_joypads().size() > 0)
	input.fire = aiming and Input.is_action_pressed("fire")
	input.interact = Input.is_action_pressed("interact")
	input.use_item = Input.is_action_pressed("use_item")
	input.secondary = aiming and Input.is_action_pressed("secondary")
	input.special = aiming and Input.is_action_pressed("special")
	input.dodge = aiming and Input.is_action_pressed("dodge")
	input.ult = aiming and Input.is_action_pressed("ult")
	input.ready = Input.is_action_pressed("ready_up")
	return input
