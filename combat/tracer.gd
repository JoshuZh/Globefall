extends RefCounted
## Short-lived bullet tracer line.

const LIFETIME: float = 0.06

static var _mat: StandardMaterial3D = null


static func spawn(parent: Node3D, from: Vector3, to: Vector3) -> void:
	var length: float = from.distance_to(to)
	if length < 0.05:
		return
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = Color(1.0, 0.9, 0.4)
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var tracer := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.04, 0.04, length)
	box.material = _mat
	tracer.mesh = box
	parent.add_child(tracer)
	var up: Vector3 = Vector3.FORWARD if absf((to - from).normalized().y) > 0.99 else Vector3.UP
	tracer.look_at_from_position((from + to) * 0.5, to, up)
	parent.get_tree().create_timer(LIFETIME).timeout.connect(tracer.queue_free)
