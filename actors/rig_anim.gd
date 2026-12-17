extends Node
## Procedural run/idle cycle for any model with the shared joint names
## (body, hip_L/R, arm_L/R, head, flag). Speed comes from how far the model
## moved, so it works the same for host bodies and client replicas.

@export var run_speed: float = 7.0
## 0..1 attack wind-up: raises both arms (telegraph pose).
var action: float = 0.0
## Player poses (M5A), 0..1 targets that blend smoothly.
var crouch: float = 0.0
var slide: float = 0.0
var aim: float = 0.0  # gun arm points where you shoot
var pitch: float = 0.0
var _crouch: float = 0.0
var _slide: float = 0.0
var _aim: float = 0.0
var _kick: float = 0.0
var _air: float = 0.0  # legs tuck while off the ground
var _land: float = 0.0  # squash on a hard landing
var _vy: float = 0.0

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
	var vy: float = moved.y / delta
	if _vy < -5.0 and vy > -1.0:
		_land = clampf(-_vy / 14.0, 0.3, 1.0)
	_vy = lerpf(_vy, vy, minf(1.0, delta * 20.0))
	moved.y = 0.0
	_speed = lerpf(_speed, moved.length() / delta, minf(1.0, delta * 10.0))
	var run: float = clampf(_speed / run_speed, 0.0, 1.0)
	var sprint: float = clampf((_speed / run_speed - 1.0) / 0.4, 0.0, 1.0)
	var k: float = minf(1.0, delta * 12.0)
	_crouch = lerpf(_crouch, crouch, k)
	_slide = lerpf(_slide, slide, k)
	_aim = lerpf(_aim, aim, minf(1.0, delta * 18.0))
	_kick = maxf(0.0, _kick - delta * 6.0)
	_air = lerpf(_air, 1.0 if absf(_vy) > 2.0 else 0.0, minf(1.0, delta * 10.0)) * (1.0 - _slide)
	_land = maxf(0.0, _land - delta * 5.0)
	_time += delta
	# Stride: slower and longer when walking, quick when sprinting; a slide freezes it.
	_phase += delta * lerpf(2.4, 10.0 + 2.5 * sprint, run) * (1.0 - _slide)
	var swing: float = sin(_phase) * run * lerpf(1.0, 0.45, _crouch) * (1.0 - _slide)
	var bend: float = 0.9 * _crouch + 0.6 * _land
	swing *= 1.0 - _air
	_pose("hip_L", Vector3(swing * 0.8 + bend + 1.25 * _slide + 0.9 * _air, 0, 0), Vector3.ZERO)
	_pose("hip_R", Vector3(-swing * 0.8 + bend + 0.35 * _slide - 0.4 * _air, 0, 0), Vector3.ZERO)
	var raise: float = 2.2 * action  # +X swings a hanging arm forward and up (models face -Z)
	_pose("arm_L", Vector3(-swing * 0.9 + raise + 0.6 * _slide + 0.7 * _air, 0, -0.5 * _slide - 0.4 * _air), Vector3.ZERO)
	var idle_arm: float = swing * 0.9 + sin(_time * 2.4) * 0.05 * (1.0 - run) + raise
	var aimed: float = PI * 0.5 + pitch + 0.6 * _kick
	_pose("arm_R", Vector3(lerpf(idle_arm, aimed, _aim), 0, 0), Vector3.ZERO)
	var bob: float = lerpf(0.012 + sin(_time * 2.4) * 0.012, 0.05 + sin(_phase * 2.0) * 0.04, run) * (1.0 - _slide)
	var lean: float = -0.16 * run - 0.18 * sprint + 0.2 * _kick - 0.25 * _land
	var sway: float = cos(_phase) * 0.06 * run * (1.0 - _slide)
	var drop: float = -0.45 * _crouch - 0.7 * _slide - 0.22 * _land
	_pose("body", Vector3(lerpf(lean - 0.25 * _crouch, 0.55, _slide), 0, sway), Vector3(0, bob * 0.75 + drop, 0))
	_pose("flag", Vector3(0, sin(_time * 5.0) * 0.4, 0), Vector3.ZERO)


## A shot: the gun arm and body jolt back for a moment.
func kick() -> void:
	_kick = 1.0


func _pose(joint_name: String, rot: Vector3, offset: Vector3) -> void:
	if not _joints.has(joint_name):
		return
	var rest: Transform3D = _rest[joint_name]
	var n: Node3D = _joints[joint_name]
	n.transform = Transform3D(rest.basis * Basis.from_euler(rot), rest.origin + offset)
