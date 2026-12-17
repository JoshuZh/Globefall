extends Node
## Visual options. Autoloaded as `Visual`, saved to user://settings.cfg.
## Pixel filter: on by default at 3x. F3 toggles it, F4 / F5 make it weaker /
## stronger (2x-5x). The gamepad Back button toggles it.

signal changed

const SETTINGS_PATH: String = "user://settings.cfg"
const MIN_STRENGTH: int = 2
const MAX_STRENGTH: int = 5
const DEFAULT_STRENGTH: int = 3

var pixel_filter: bool = true
var pixel_strength: int = DEFAULT_STRENGTH
var settings_path: String = SETTINGS_PATH


func _ready() -> void:
	preload("res://core/input_setup.gd").ensure_actions()
	load_settings()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_pixel"):
		set_pixel_filter(not pixel_filter)
	elif event.is_action_pressed("pixel_weaker"):
		set_pixel_strength(pixel_strength - 1)
	elif event.is_action_pressed("pixel_stronger"):
		set_pixel_strength(pixel_strength + 1)


func set_pixel_filter(on: bool) -> void:
	pixel_filter = on
	_changed()


## Also turns the filter on, so pressing "stronger" always shows an effect.
func set_pixel_strength(strength: int) -> void:
	pixel_strength = clampi(strength, MIN_STRENGTH, MAX_STRENGTH)
	pixel_filter = true
	_changed()


func pixel_size() -> float:
	return float(pixel_strength) if pixel_filter else 1.0


func describe() -> String:
	return "Pixel filter %dx" % pixel_strength if pixel_filter else "Pixel filter off"


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(settings_path)  # keep other sections
	cfg.set_value("visual", "pixel_filter", pixel_filter)
	cfg.set_value("visual", "pixel_strength", pixel_strength)
	cfg.save(settings_path)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) != OK:
		return
	pixel_filter = bool(cfg.get_value("visual", "pixel_filter", true))
	pixel_strength = clampi(int(cfg.get_value("visual", "pixel_strength", DEFAULT_STRENGTH)), MIN_STRENGTH, MAX_STRENGTH)
	changed.emit()


func _changed() -> void:
	save_settings()
	changed.emit()
