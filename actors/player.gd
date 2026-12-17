extends CharacterBody3D
## A Courier. On the host it simulates from PlayerInput; on clients it is a
## replica that smooths towards the host's snapshots. Placeholder capsule art.

const GRAVITY: float = 20.0
const SMOOTHING: float = 15.0
const COLORS: Array[Color] = [Color(0.95, 0.55, 0.15), Color(0.2, 0.6, 0.95), Color(0.4, 0.85, 0.35), Color(0.85, 0.35, 0.8)]

var peer_id: int = 1
var max_hp: float = 100.0
var hp: float = 100.0
var speed: float = 7.0
var sprint_multiplier: float = 1.4
var jump_velocity: float = 7.5
var yaw: float = 0.0
var pitch: float = 0.0
var is_replica: bool = false
var _target_pos: Vector3 = Vector3.ZERO
var _has_target: bool = false


func setup(id: int, stats: Dictionary, color_index: int) -> void:
	peer_id = id
	name = str(id)
	max_hp = float(stats.get("max_hp", max_hp))
	hp = max_hp
	speed = float(stats.get("speed", speed))
	sprint_multiplier = float(stats.get("sprint_multiplier", sprint_multiplier))
	jump_velocity = float(stats.get("jump_velocity", jump_velocity))
	collision_layer = 2
	collision_mask = 1 | 4
	_build_placeholder(COLORS[color_index % COLORS.size()])


## Host only: advance one physics tick.
func simulate(input: PlayerInput, delta: float) -> void:
	yaw = input.yaw
	pitch = input.pitch
	rotation.y = yaw
	var dir: Vector3 = Basis(Vector3.UP, yaw) * Vector3(input.move.x, 0.0, -input.move.y)
	var move_speed: float = speed * (sprint_multiplier if input.sprint else 1.0)
	velocity.x = dir.x * move_speed
	velocity.z = dir.z * move_speed
	if is_on_floor():
		if input.jump:
			velocity.y = jump_velocity
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()


## Client only: take the host's latest state.
func apply_remote(pos: Vector3, p_yaw: float, p_pitch: float, p_hp: float) -> void:
	_target_pos = pos
	yaw = p_yaw
	pitch = p_pitch
	hp = p_hp
	if not _has_target:
		position = pos
		_has_target = true


func _process(delta: float) -> void:
	if not is_replica:
		return
	var t: float = minf(1.0, delta * SMOOTHING)
	position = position.lerp(_target_pos, t)
	rotation.y = lerp_angle(rotation.y, yaw, t)


func _build_placeholder(color: Color) -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	var body := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.4
	mesh.height = 1.8
	mesh.material = mat
	body.mesh = mesh
	body.position.y = 0.9
	add_child(body)
	var gun := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.12, 0.12, 0.5)
	gun.mesh = box
	gun.position = Vector3(0.35, 1.3, -0.35)
	add_child(gun)
	var tag := Label3D.new()
	tag.text = "P%d" % (color_index_from(color) + 1)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position.y = 2.2
	tag.modulate = color
	add_child(tag)


static func color_index_from(color: Color) -> int:
	return maxi(0, COLORS.find(color))
