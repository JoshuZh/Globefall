extends RefCounted
## Applies the shared toon material. Imported (Blender) meshes use the shared
## palette; primitive meshes with a StandardMaterial3D keep its colour as a tint.

const TOON_SHADER := preload("res://assets/shaders/toon.gdshader")
const PALETTE := preload("res://assets/palette.png")

static var _palette_mat: ShaderMaterial = null
static var _tints: Dictionary = {}


static func palette_material() -> ShaderMaterial:
	if _palette_mat == null:
		_palette_mat = ShaderMaterial.new()
		_palette_mat.shader = TOON_SHADER
		_palette_mat.set_shader_parameter("palette", PALETTE)
		_palette_mat.set_shader_parameter("use_palette", true)
	return _palette_mat


static func tint_material(color: Color) -> ShaderMaterial:
	if not _tints.has(color):
		var mat := ShaderMaterial.new()
		mat.shader = TOON_SHADER
		mat.set_shader_parameter("use_palette", false)
		mat.set_shader_parameter("tint", color)
		_tints[color] = mat
	return _tints[color]


## Walks `root` and gives every mesh the toon look.
static func apply(root: Node) -> void:
	for node: Node in root.find_children("*", "", true, false):
		if node is MeshInstance3D:
			var mi: MeshInstance3D = node
			if mi.mesh == null or mi.mesh.get_surface_count() == 0:
				continue
			if not (mi.mesh is PrimitiveMesh):
				mi.material_override = palette_material()  # Blender model
				continue
			var m: Material = mi.get_active_material(0)
			if m is StandardMaterial3D:
				mi.material_override = tint_material((m as StandardMaterial3D).albedo_color)
		elif node is CSGShape3D and (node as CSGShape3D).material is StandardMaterial3D:
			var csg: CSGShape3D = node
			csg.material_override = tint_material((csg.material as StandardMaterial3D).albedo_color)
