extends Control
## The end-of-city photocard (docs/cities.md): the team poses in front of
## the ruler's building; the same scene gets its lighting and damage props
## swapped by grade (S sunshine, A light damage, B smoke and rubble, C
## burning ruins). The framed card is saved to the album on every machine.

const ALBUM: String = "user://album"
const CAPTURE_DELAY: float = 1.2
const GRADE_COLORS: Dictionary = {"S": Color(1.0, 0.85, 0.3), "A": Color(0.6, 0.9, 1.0), "B": Color(0.85, 0.75, 0.65), "C": Color(1.0, 0.45, 0.35)}

var saved_path: String = ""
var _match: Node
var _on: bool = false
var _t: float = 0.0
var _caption: Label
var _sub: Label
var _note: Label


func _ready() -> void:
	_match = get_parent().get_parent()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for edge: int in 4:
		var bar := ColorRect.new()
		bar.color = Color(0.95, 0.92, 0.85)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		match edge:
			0: bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE); bar.offset_bottom = 18
			1: bar.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE); bar.offset_right = 18
			2: bar.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE); bar.offset_left = -18
			3: bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE); bar.offset_top = -96
		add_child(bar)
	_caption = _label(34, -90)
	_sub = _label(17, -46)
	_note = _label(14, -22)
	visible = false


func _label(size: int, top: float) -> Label:
	var l := Label.new()
	l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_top = top
	l.offset_bottom = top + size + 8
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.12, 0.1, 0.16))
	add_child(l)
	return l


func _process(delta: float) -> void:
	var want: bool = _match.session.phase == "photocard"
	if want and not _on:
		_begin()
	elif not want and _on:
		_end()
	if not _on:
		return
	_t += delta
	if saved_path == "" and _t >= CAPTURE_DELAY:
		_save()


func _begin() -> void:
	_on = true
	_t = 0.0
	saved_path = ""
	var city: Node = _match.city
	var grade: String = city.grade if city.grade != "" else "C"
	var photo: Node3D = city.set_scene.get_node("Photo")
	var cam: Node3D = photo.get_node("Camera")
	cam.look_at(photo.global_position + Vector3(0, 1.3, 0))
	_match.camera.override = cam
	for prop: Node3D in city.set_scene.get_node("Damage").get_children():
		var g: String = str(prop.get_meta("grade", "B"))
		prop.visible = "SABC".find(grade) >= "SABC".find(g)  # A: light damage, B: + smoke, C: + fire
	_match.get_node("DoomSky").photo_grade = grade
	var desc: String = ""
	for g: Dictionary in city.data.get("grades", []):
		if g.get("grade") == grade:
			desc = str(g.get("scene", ""))
	_caption.text = "%s LIBERATED   Grade %s" % [str(city.data.get("name", "")).to_upper(), grade]
	_caption.add_theme_color_override("font_color", GRADE_COLORS.get(grade, Color.WHITE).darkened(0.45))
	var secs: int = int(city.clear_time)
	_sub.text = "%s defeated   |   %d:%02d   |   Doom %d%%   |   %s" % [city.display_name(), secs / 60, secs % 60, int(_match.session.doom.value), desc]
	_note.text = ""
	visible = true


func _save() -> void:
	DirAccess.make_dir_recursive_absolute(ALBUM)
	var name: String = "%s_%s_%s.png" % [_match.city.id, Time.get_datetime_string_from_system().replace(":", "-"), _match.city.grade]
	saved_path = ALBUM.path_join(name)
	var img: Image = null if DisplayServer.get_name() == "headless" else get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		saved_path = "(no renderer)"
		return
	img.save_png(saved_path)
	_note.text = "Saved to your album: %s" % ProjectSettings.globalize_path(saved_path)


func _end() -> void:
	_on = false
	visible = false
	_match.camera.override = null
	for prop: Node3D in _match.city.set_scene.get_node("Damage").get_children():
		prop.visible = false
	_match.get_node("DoomSky").photo_grade = ""
