class_name PlayerInput
extends RefCounted
## One tick of a player's intent. Clients send this to the host, which
## validates it on arrival (clients are not trusted).

const MAX_PITCH: float = 1.4

var move: Vector2 = Vector2.ZERO  # x = right, y = forward, relative to yaw
var yaw: float = 0.0
var pitch: float = 0.0
var jump: bool = false
var sprint: bool = false
var fire: bool = false
var interact: bool = false
var use_item: bool = false  # Q: active items (The Red Button)
var ready: bool = false  # G: ready for the next wave
var crouch: bool = false  # C / Ctrl: crouch; while sprinting, slide
var secondary: bool = false  # RMB: class secondary (M8)
var special: bool = false  # F: class special
var dodge: bool = false  # V: dodge
var ult: bool = false  # R: class ultimate


func to_array() -> Array:
	var flags: int = int(jump) | (int(sprint) << 1) | (int(fire) << 2) | (int(interact) << 3) | (int(use_item) << 4) | (int(ready) << 5) | (int(crouch) << 6) | (int(secondary) << 7) | (int(special) << 8) | (int(dodge) << 9) | (int(ult) << 10)
	return [move.x, move.y, yaw, pitch, flags]


static func from_array(data: Variant) -> PlayerInput:
	var input := PlayerInput.new()
	if not data is Array or (data as Array).size() != 5:
		return input
	var a: Array = data
	for i: int in 4:
		if not (a[i] is float or a[i] is int):
			return input
	if not a[4] is int:
		return input
	var mv := Vector2(float(a[0]), float(a[1]))
	input.move = mv.limit_length(1.0) if mv.is_finite() else Vector2.ZERO
	input.yaw = wrapf(float(a[2]), -PI, PI) if is_finite(float(a[2])) else 0.0
	input.pitch = clampf(float(a[3]), -MAX_PITCH, MAX_PITCH) if is_finite(float(a[3])) else 0.0
	var flags: int = a[4]
	input.jump = flags & 1 != 0
	input.sprint = flags & 2 != 0
	input.fire = flags & 4 != 0
	input.interact = flags & 8 != 0
	input.use_item = flags & 16 != 0
	input.ready = flags & 32 != 0
	input.crouch = flags & 64 != 0
	input.secondary = flags & 128 != 0
	input.special = flags & 256 != 0
	input.dodge = flags & 512 != 0
	input.ult = flags & 1024 != 0
	return input
