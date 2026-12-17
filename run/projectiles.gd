extends Node3D
## Enemy projectiles: slow, visible and dodgeable. The host moves them and
## checks hits; clients just draw them from snapshots.

const HIT_RADIUS: float = 0.6
const LIFETIME: float = 3.0

var damage_player: Callable  # (peer_id: int, amount: float)
var _shots: Dictionary = {}  # id -> {pos, vel, dmg, ttl}
var _nodes: Dictionary = {}  # id -> MeshInstance3D
var _spare: Array[MeshInstance3D] = []
var _next_id: int = 1
var _mesh: SphereMesh


func fire(from: Vector3, to: Vector3, speed: float, damage: float) -> void:
	var dir: Vector3 = (to - from).normalized()
	_shots[_next_id] = {"pos": from, "vel": dir * speed, "dmg": damage, "ttl": LIFETIME}
	_show(_next_id, from)
	_next_id += 1


func clear() -> void:
	for id: int in _shots.keys():
		_remove(id)


func count() -> int:
	return _shots.size()


## Host only.
func step(delta: float, standing: Array) -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for id: int in _shots.keys():
		var s: Dictionary = _shots[id]
		var from: Vector3 = s["pos"]
		var to: Vector3 = from + s["vel"] * delta
		s["ttl"] -= delta
		var wall: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
		var done: bool = s["ttl"] <= 0.0 or not wall.is_empty()
		for p: Node3D in standing:
			if not done and _segment_point_distance(from, to, p.global_position + Vector3(0, 0.9, 0)) < HIT_RADIUS:
				damage_player.call(p.get("peer_id"), s["dmg"])
				done = true
		if done:
			_remove(id)
		else:
			s["pos"] = to
			_nodes[id].global_position = to


func encode() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for id: int in _shots:
		var p: Vector3 = _shots[id]["pos"]
		out.append_array([id, p.x, p.y, p.z])
	return out


func apply_snapshot(data: PackedFloat32Array) -> void:
	var seen: Dictionary = {}
	for i: int in range(0, data.size() - 3, 4):
		var id: int = int(data[i])
		var pos := Vector3(data[i + 1], data[i + 2], data[i + 3])
		seen[id] = true
		if not _shots.has(id):
			_shots[id] = {"pos": pos}
			_show(id, pos)
		_shots[id]["pos"] = pos
		_nodes[id].global_position = pos
	for id: int in _shots.keys():
		if not seen.has(id):
			_remove(id)


func _show(id: int, pos: Vector3) -> void:
	var n: MeshInstance3D = _spare.pop_back() if not _spare.is_empty() else _make_node()
	n.visible = true
	_nodes[id] = n
	n.global_position = pos


func _remove(id: int) -> void:
	_shots.erase(id)
	var n: MeshInstance3D = _nodes.get(id)
	_nodes.erase(id)
	if n != null:
		n.visible = false
		_spare.append(n)


func _make_node() -> MeshInstance3D:
	if _mesh == null:
		_mesh = SphereMesh.new()
		_mesh.radius = 0.16
		_mesh.height = 0.32
		_mesh.radial_segments = 8
		_mesh.rings = 4
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.45, 0.2)
		_mesh.material = mat
	var n := MeshInstance3D.new()
	n.mesh = _mesh
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	return n


static func _segment_point_distance(a: Vector3, b: Vector3, p: Vector3) -> float:
	var ab: Vector3 = b - a
	var t: float = clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return (a + ab * t).distance_to(p)
