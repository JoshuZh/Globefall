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


## The camera position after pulling it in front of any wall between the
## player's eye and where the camera wants to be. Shared by the local camera
## and the host's shot, so both look from the same place.
static func clear_of_walls(space: PhysicsDirectSpaceState3D, me: Node3D, wanted: Vector3) -> Vector3:
	var eye: Vector3 = me.global_position + EYE
	var query := PhysicsRayQueryParameters3D.create(eye, wanted, 1 | 8)  # 8: the boss
	if me is CollisionObject3D:
		query.exclude = [(me as CollisionObject3D).get_rid()]
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return wanted
	var pos: Vector3 = hit["position"]
	return pos + (eye - pos).normalized() * 0.3


## The camera a player aims with: their transform with the wall pull applied.
static func shot_camera(space: PhysicsDirectSpaceState3D, me: Node3D, yaw: float, pitch: float) -> Transform3D:
	var t: Transform3D = camera_transform(me.global_position, yaw, pitch)
	t.origin = clear_of_walls(space, me, t.origin)
	return t
