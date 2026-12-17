extends Node
## Visual options. Autoloaded as `Visual`. The pixel filter is on by default;
## F3 (or the gamepad Back button) toggles it. A settings menu comes at M10.

signal changed

const PIXEL_SIZE: float = 3.0

var pixel_filter: bool = true


func _ready() -> void:
	preload("res://core/input_setup.gd").ensure_actions()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_pixel"):
		set_pixel_filter(not pixel_filter)


func set_pixel_filter(on: bool) -> void:
	pixel_filter = on
	changed.emit()


func pixel_size() -> float:
	return PIXEL_SIZE if pixel_filter else 1.0
