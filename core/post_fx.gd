extends MeshInstance3D
## Full-screen outline + pixel filter quad. Add as a child of a Camera3D.

const POST_SHADER := preload("res://assets/shaders/post.gdshader")

var _mat: ShaderMaterial


func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	quad.flip_faces = true
	mesh = quad
	_mat = ShaderMaterial.new()
	_mat.shader = POST_SHADER
	_mat.render_priority = -128  # before other transparents, so labels stay crisp
	material_override = _mat
	extra_cull_margin = 16384.0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var visual: Node = get_node_or_null("/root/Visual")
	if visual != null:
		visual.changed.connect(_refresh)
	_refresh()


func set_pixel_size(size: float) -> void:
	_mat.set_shader_parameter("pixel_size", size)


func _refresh() -> void:
	var visual: Node = get_node_or_null("/root/Visual")
	set_pixel_size(visual.pixel_size() if visual != null else 3.0)
