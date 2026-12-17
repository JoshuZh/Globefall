extends RefCounted
## Shared aim maths. The host rebuilds each player's camera from yaw and pitch
## so shots go where that player's crosshair pointed.

const EYE: Vector3 = Vector3(0.0, 1.5, 0.0)
const CAMERA_OFFSET: Vector3 = Vector3(0.6, 0.4, 3.5)  # right, up, back


static func aim_basis(yaw: float, pitch: float) -> Basis:
	return Basis.from_euler(Vector3(pitch, yaw, 0.0))


static func camera_transform(body_pos: Vector3, yaw: float, pitch: float) -> Transform3D:
	var b: Basis = aim_basis(yaw, pitch)
	return Transform3D(b, body_pos + EYE + b * CAMERA_OFFSET)


## Yaw that faces from `from` towards `to` (forward is -Z).
static func yaw_to(from: Vector3, to: Vector3) -> float:
	var d: Vector3 = to - from
	return atan2(-d.x, -d.z)
