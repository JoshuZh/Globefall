extends Node
## Procedural run/idle cycle for any model with the shared joint names
## (body, hip_L/R, arm_L/R, head, flag). Speed comes from how far the model
## moved, so it works the same for host bodies and client replicas.

@export var run_speed: float = 7.0
## 0..1 attack wind-up: raises both arms (telegraph pose).
var action: float = 0.0

var _joints: Dictionary = {}
var _rest: Dictionary = {}
var _last_pos: Vector3 = Vector3.ZERO
var _speed: float = 0.0
var _phase: float = 0.0
var _time: float = 0.0


func _ready() -> void:
	var model: Node3D = get_parent()
	for joint_name: String in ["body", "hip_L", "hip_R", "arm_L", "arm_R", "head", "flag"]:
		var n: Node3D = model.find_child(joint_name, true, false)
		if n != null:
			_joints[joint_name] = n
			_rest[joint_name] = n.transform
	_last_pos = model.global_position


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	var model: Node3D = get_parent()
	var moved: Vector3 = model.global_position - _last_pos
	_last_pos = model.global_position
	moved.y = 0.0
	_speed = lerpf(_speed, moved.length() / delta, minf(1.0, delta * 10.0))
	var run: float = clampf(_speed / run_speed, 0.0, 1.0)
	_time += delta
	_phase += delta * lerpf(2.4, 10.0, run)
	var swing: float = sin(_phase) * run
	_pose("hip_L", Vector3(swing * 0.8, 0, 0), Vector3.ZERO)
	_pose("hip_R", Vector3(-swing * 0.8, 0, 0), Vector3.ZERO)
	var raise: float = 2.2 * action  # +X swings a hanging arm forward and up (models face -Z)
	_pose("arm_L", Vector3(-swing * 0.9 + raise, 0, 0), Vector3.ZERO)
	_pose("arm_R", Vector3(swing * 0.9 + sin(_time * 2.4) * 0.05 * (1.0 - run) + raise, 0, 0), Vector3.ZERO)
	var bob: float = lerpf(0.012 + sin(_time * 2.4) * 0.012, 0.05 + sin(_phase * 2.0) * 0.04, run)
	_pose("body", Vector3(-0.16 * run, 0, 0), Vector3(0, bob * 0.75, 0))
	_pose("flag", Vector3(0, sin(_time * 5.0) * 0.4, 0), Vector3.ZERO)


func _pose(joint_name: String, rot: Vector3, offset: Vector3) -> void:
	if not _joints.has(joint_name):
		return
	var rest: Transform3D = _rest[joint_name]
	var n: Node3D = _joints[joint_name]
	n.transform = Transform3D(rest.basis * Basis.from_euler(rot), rest.origin + offset)
