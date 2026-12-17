extends RefCounted
## Short-lived bullet tracer line.

const LIFETIME: float = 0.06
const FLASH_LIFETIME: float = 0.05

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
	_flash(parent, from, 0.16, FLASH_LIFETIME)  # muzzle flash
	_flash(parent, to, 0.09, LIFETIME)  # impact spark


static func _flash(parent: Node3D, at: Vector3, radius: float, life: float) -> void:
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 8
	s.rings = 4
	s.material = _mat
	m.mesh = s
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	m.global_position = at
	parent.get_tree().create_timer(life).timeout.connect(m.queue_free)
