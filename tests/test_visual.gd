extends "res://tests/test_case.gd"
## Pixel filter setting: strength range, toggle memory, saving.

const VisualScript := preload("res://core/visual_settings.gd")
const PATH: String = "user://test_settings.cfg"


func _fresh() -> Node:
	var v: Node = VisualScript.new()
	v.settings_path = PATH
	return v


func test_defaults_and_clamp() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var v: Node = _fresh()
	check(v.pixel_filter, "filter should default on")
	check_eq(v.pixel_size(), 3.0, "default strength")
	v.set_pixel_strength(99)
	check_eq(v.pixel_strength, 5, "max clamp")
	v.set_pixel_strength(0)
	check_eq(v.pixel_strength, 2, "min clamp")
	v.free()


func test_toggle_keeps_strength() -> void:
	var v: Node = _fresh()
	v.set_pixel_strength(4)
	v.set_pixel_filter(false)
	check_eq(v.pixel_size(), 1.0, "off means 1x")
	check_eq(v.describe(), "Pixel filter off", "describe off")
	v.set_pixel_filter(true)
	check_eq(v.pixel_size(), 4.0, "strength remembered")
	v.set_pixel_filter(false)
	v.set_pixel_strength(2)
	check(v.pixel_filter, "changing strength turns the filter on")
	v.free()


func test_saved_between_sessions() -> void:
	var a: Node = _fresh()
	a.set_pixel_strength(5)
	a.set_pixel_filter(false)
	a.free()
	var b: Node = _fresh()
	b.load_settings()
	check_eq(b.pixel_strength, 5, "strength reloaded")
	check(not b.pixel_filter, "off reloaded")
	b.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
