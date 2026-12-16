extends "res://tests/test_case.gd"
## Confirms the GodotSteam GDExtension loads on the pinned Godot version.
## Skips when the addon is not installed (it is gitignored; see tools/).

const GDEXT: String = "res://addons/godotsteam/godotsteam.gdextension"


func test_godotsteam_loads() -> void:
	if not FileAccess.file_exists(GDEXT):
		skip("addons/godotsteam not installed (run tools/get_godotsteam.ps1)")
		return
	check(ClassDB.class_exists("Steam"), "Steam class missing")
	check(Engine.has_singleton("Steam"), "Steam singleton missing")
