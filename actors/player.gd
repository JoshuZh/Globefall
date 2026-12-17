extends CharacterBody3D
## A Courier. On the host it simulates from PlayerInput; on clients it is a
## replica that smooths towards the host's snapshots. Model: assets/models/courier.glb.

const GRAVITY: float = 20.0
const SMOOTHING: float = 15.0
const COURIER_MODEL := preload("res://assets/models/courier.glb")
const Toon := preload("res://core/toon.gd")
const RigAnim := preload("res://actors/rig_anim.gd")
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
	_build_model(COLORS[color_index % COLORS.size()])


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


func _build_model(color: Color) -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)
	var model: Node3D = COURIER_MODEL.instantiate()
	model.name = "Model"
	add_child(model)
	Toon.apply(model)
	var anim: Node = RigAnim.new()
	anim.set("run_speed", speed)
	model.add_child(anim)
	var tag := Label3D.new()
	tag.text = "P%d" % (COLORS.find(color) + 1)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position.y = 2.5
	tag.modulate = color
	tag.outline_modulate = Color(0.08, 0.06, 0.12)
	add_child(tag)
