extends SceneTree
## Renders the M2 contact sheet: every model from front, side and back, with
## the pixel filter on and off. Needs a GPU (run windowed, not --headless):
##   godot --path . -s res://tools/contact_sheet.gd -- <out.png> [model,model,...]

const Toon := preload("res://core/toon.gd")
const PostFx := preload("res://core/post_fx.gd")
const SKY := preload("res://assets/shaders/sky.gdshader")
const MODELS: Array[String] = ["courier", "grunt", "shooter", "brute", "shophouse", "apartment", "ministry"]
const VIEWS: Array[String] = ["front", "side", "back"]
const CELL: int = 300
const LABEL_W: int = 120
const HEADER_H: int = 40


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://contact_sheet.png"
	var vp: SubViewport = _make_stage()
	var cam: Camera3D = vp.get_node("Camera")
	var post: Node = cam.get_node("PostFX")
	var cells: Array[Image] = []
	var models: PackedStringArray = args[1].split(",") if args.size() > 1 else PackedStringArray(MODELS)
	for model_name: String in models:
		var model: Node3D = (load("res://assets/models/%s.glb" % model_name) as PackedScene).instantiate()
		vp.add_child(model)
		Toon.apply(model)
		var box: AABB = _bounds(model)
		for pixel: bool in [true, false]:
			post.set_pixel_size(3.0 if pixel else 1.0)
			for view: String in VIEWS:
				_aim(cam, box, view)
				for i: int in 4:
					await RenderingServer.frame_post_draw
				cells.append(vp.get_texture().get_image())
		model.queue_free()
		await process_frame
	var sheet: Image = await _compose(cells, models)
	sheet.save_png(out)
	print("contact sheet: ", ProjectSettings.globalize_path(out))
	quit(0)


func _make_stage() -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(CELL, CELL)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1, 0.79, 0.6)
	sun.shadow_enabled = true
	sun.rotation = Vector3(-0.7, 0.7, 0)
	vp.add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.33, 0.88, 0.82)
	rim.light_energy = 0.45
	rim.rotation = Vector3(-0.5, -2.4, 0)
	vp.add_child(rim)
	var cam := Camera3D.new()
	cam.name = "Camera"
	cam.fov = 32.0
	vp.add_child(cam)
	var post: MeshInstance3D = PostFx.new()
	post.name = "PostFX"
	cam.add_child(post)
	return vp


func _bounds(model: Node3D) -> AABB:
	var box := AABB()
	var first: bool = true
	for mi: Node in model.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func _aim(cam: Camera3D, box: AABB, view: String) -> void:
	var center: Vector3 = box.get_center()
	var radius: float = box.size.length() * 0.5
	var dist: float = radius / sin(deg_to_rad(cam.fov * 0.5)) * 1.02
	var dir: Vector3 = {"front": Vector3(0, 0.12, -1), "side": Vector3(1, 0.12, 0), "back": Vector3(0, 0.12, 1)}[view]
	cam.look_at_from_position(center + dir.normalized() * dist, center, Vector3.UP)


func _compose(cells: Array[Image], models: PackedStringArray) -> Image:
	var cols: int = VIEWS.size() * 2
	var size := Vector2i(LABEL_W + cols * CELL, HEADER_H + models.size() * CELL)
	var vp := SubViewport.new()
	vp.size = size
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var bg := ColorRect.new()
	bg.color = Color(0.11, 0.09, 0.19)
	bg.size = size
	vp.add_child(bg)
	for c: int in cols:
		var mode: String = "pixel ON" if c < VIEWS.size() else "pixel OFF"
		_label(vp, "%s, %s" % [VIEWS[c % VIEWS.size()], mode], Vector2(LABEL_W + c * CELL + 8, 8))
	for r: int in models.size():
		_label(vp, models[r], Vector2(8, HEADER_H + r * CELL + CELL / 2 - 12))
		for c: int in cols:
			var rect := TextureRect.new()
			rect.texture = ImageTexture.create_from_image(cells[r * cols + c])
			rect.position = Vector2(LABEL_W + c * CELL, HEADER_H + r * CELL)
			vp.add_child(rect)
	for i: int in 4:
		await RenderingServer.frame_post_draw
	return vp.get_texture().get_image()


func _label(parent: Node, text: String, pos: Vector2) -> void:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_size_override("font_size", 18)
	parent.add_child(l)
