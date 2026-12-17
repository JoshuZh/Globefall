extends "res://tests/test_case.gd"
## Art rules from docs/art.md, checked on the exported models.

const MODELS: Dictionary = {
	"courier": "player", "grunt": "enemy", "shooter": "enemy", "brute": "enemy",
	"shophouse": "building", "apartment": "building", "ministry": "building",
}
const JOINTS: Array[String] = ["body", "hip_L", "hip_R", "arm_L", "arm_R", "head"]
const REPORT: String = "res://assets/models/art_report.json"


func _load(model_name: String) -> Node3D:
	var scene: PackedScene = load("res://assets/models/%s.glb" % model_name)
	return scene.instantiate() if scene != null else null


func _triangles(root: Node) -> int:
	var total: int = 0
	for mi: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		for s: int in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(s)
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			total += (idx.size() if idx.size() > 0 else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return total


func test_characters_under_budget_with_joints() -> void:
	for model_name: String in ["courier", "grunt", "shooter", "brute"]:
		var root: Node3D = _load(model_name)
		check(root != null, "%s.glb missing" % model_name)
		if root == null:
			continue
		var tris: int = _triangles(root)
		check(tris >= 300 and tris < 1000, "%s has %d triangles (want 300-999)" % [model_name, tris])
		for joint: String in JOINTS:
			check(root.find_child(joint, true, false) != null, "%s missing joint %s" % [model_name, joint])
		root.free()


func test_buildings_load() -> void:
	for model_name: String in ["shophouse", "apartment", "ministry"]:
		var root: Node3D = _load(model_name)
		check(root != null and _triangles(root) > 50, "%s.glb missing or empty" % model_name)
		if root != null:
			root.free()


func test_blender_checks_passed() -> void:
	var text: String = FileAccess.get_file_as_string(REPORT)
	var report: Variant = JSON.parse_string(text)
	check(report is Dictionary, "art_report.json missing; run tools\\build_art.bat")
	if not report is Dictionary:
		return
	for model_name: String in MODELS:
		var r: Dictionary = report.get(model_name, {})
		check(not r.is_empty(), "%s not in art report" % model_name)
		check((r.get("floating", ["?"]) as Array).is_empty(), "%s floating parts: %s" % [model_name, r.get("floating")])
		check((r.get("problems", ["?"]) as Array).is_empty(), "%s problems: %s" % [model_name, r.get("problems")])
		check_eq(r.get("kind"), MODELS[model_name], "%s kind" % model_name)


func test_models_use_palette_uvs() -> void:
	var root: Node3D = _load("courier")
	var mi: MeshInstance3D = root.find_children("*", "MeshInstance3D", true, false)[0]
	var uvs: PackedVector2Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	check(uvs.size() > 0, "courier has no UVs (palette lookup needs them)")
	for uv: Vector2 in uvs:
		if uv.y < 0.0 or uv.y > 1.0 or uv.x < 0.0 or uv.x > 1.0:
			check(false, "UV outside palette: %s" % uv)
			break
	root.free()


func test_palette_png_matches_source() -> void:
	var img: Image = (load("res://assets/palette.png") as Texture2D).get_image()
	check_eq(img.get_size(), Vector2i(32, 2), "palette size")
	check(img.get_pixel(0, 0).to_html(false) == "3f5873", "texel 0 is %s, want coat 3f5873" % img.get_pixel(0, 0).to_html(false))
	check(img.get_pixel(15, 1).to_html(false) == "ff4a3d", "glow row texel 15 is %s, want alarm ff4a3d" % img.get_pixel(15, 1).to_html(false))
