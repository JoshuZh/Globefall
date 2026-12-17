extends Camera3D
## Over-the-shoulder camera for the local player. Owns the aim (yaw/pitch)
## and turns device input into a PlayerInput each tick.

const Aim := preload("res://combat/aim.gd")
const MOUSE_SENSITIVITY: float = 0.0025
const STICK_SENSITIVITY: float = 3.0
const STICK_DEADZONE: float = 0.15

var yaw: float = 0.0
var pitch: float = -0.1
var local_id: int = 1
var players: Node3D = null
var ui_open: bool = false  # a menu (shop) owns the mouse
var override: Node3D = null  # photocard: hold this framing instead of following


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
		global_transform = t


## Pulls the camera in front of any wall between the player and the camera.
func _clear_of_walls(me: Node3D, wanted: Vector3) -> Vector3:
	var eye: Vector3 = me.global_position + Aim.EYE
	var query := PhysicsRayQueryParameters3D.create(eye, wanted, 1 | 8)  # 8: the boss
	if me is CollisionObject3D:
		query.exclude = [(me as CollisionObject3D).get_rid()]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return wanted
	var pos: Vector3 = hit["position"]
	return pos + (eye - pos).normalized() * 0.3


func read_input() -> PlayerInput:
	var input := PlayerInput.new()
	input.move = Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	input.yaw = yaw
	input.pitch = pitch
	input.jump = Input.is_action_pressed("jump")
	input.sprint = Input.is_action_pressed("sprint")
	input.crouch = Input.is_action_pressed("crouch")
	var aiming: bool = not ui_open and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or Input.get_connected_joypads().size() > 0)
	input.fire = aiming and Input.is_action_pressed("fire")
	input.interact = Input.is_action_pressed("interact")
	input.use_item = Input.is_action_pressed("use_item")
	input.secondary = aiming and Input.is_action_pressed("secondary")
	input.special = aiming and Input.is_action_pressed("special")
	input.dodge = aiming and Input.is_action_pressed("dodge")
	input.ready = Input.is_action_pressed("ready_up")
	return input
